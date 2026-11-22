import { Prisma } from '@prisma/client';
import { describe, expect, it, vi } from 'vitest';

import { withPostRepositoryFixture } from '../../../test/repositoryFixtures.js';
import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import { createPrismaPlatformPublishRepository } from '../platformPublishes/prismaPlatformPublishRepository.js';
import { createPostStore } from '../posts/postStore.js';
import { createPrismaPostRepository } from '../posts/prismaPostRepository.js';

const now = '2026-11-22T10:00:00.000Z';

describe('post stores with PostProxy posts', () => {
  it('memory: keeps PostProxy posts out of the due list and finalizes them once', async () => {
    const store = createPostStore();
    const legacy = await store.create({ userId: 'owner', caption: 'old', videoS3Key: 'uploads/owner/a.mp4', platforms: ['TIKTOK'] });
    const result = await store.createWithinMonthlyLimit({
      userId: 'owner', caption: 'new', videoS3Key: 'uploads/owner/b.mp4', platforms: ['TIKTOK'],
      publishProvider: 'POSTPROXY', monthlyPostUnitLimit: 10, now
    });
    if (!result.ok) throw new Error('not created');
    expect(result.post.publishProvider).toBe('POSTPROXY');

    expect((await store.listDue({ now: '2026-11-23T00:00:00.000Z' })).map((post) => post.id)).toEqual([legacy.id]);
    await expect(store.finalizeProviderPublish!({ postId: legacy.id, status: 'FAILED' })).resolves.toBe(false);
    await expect(store.finalizeProviderPublish!({
      postId: result.post.id, status: 'PUBLISHED', publishedAt: '2026-11-22T10:05:00.000Z'
    })).resolves.toBe(true);
    await expect(store.finalizeProviderPublish!({ postId: result.post.id, status: 'FAILED' })).resolves.toBe(false);
    expect(await store.findOwned({ postId: result.post.id, userId: 'owner' }))
      .toMatchObject({ status: 'PUBLISHED', publishedAt: '2026-11-22T10:05:00.000Z' });
  });

  it('Prisma: writes the post and its waiting rows in the quota transaction and maps the provider', async () => {
    const createdPost = {
      id: 'post-proxy', userId: 'owner', caption: 'new', videoS3Key: 'uploads/owner/b.mp4',
      selectedPlatforms: ['TIKTOK', 'INSTAGRAM_REELS'] as const, scheduledAt: null, status: 'QUEUED' as const,
      publishedAt: null, createdAt: new Date(now), publishProvider: 'POSTPROXY'
    };
    const transactionPost = {
      findFirst: vi.fn().mockResolvedValue(null),
      findMany: vi.fn().mockResolvedValue([]),
      create: vi.fn().mockResolvedValue(createdPost)
    };
    const prisma = {
      post: transactionPost,
      $transaction: vi.fn(async (operation: (client: unknown) => Promise<unknown>) => operation({ post: transactionPost }))
    };
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture(prisma) });

    const result = await repository.createWithinMonthlyLimit({
      userId: 'owner', caption: 'new', videoS3Key: 'uploads/owner/b.mp4', platforms: ['TIKTOK', 'INSTAGRAM_REELS'],
      publishProvider: 'POSTPROXY', monthlyPostUnitLimit: 10, now
    });

    expect(result).toMatchObject({ ok: true, post: { id: 'post-proxy', publishProvider: 'POSTPROXY' } });
    expect(transactionPost.create).toHaveBeenCalledWith({
      data: expect.objectContaining({
        publishProvider: 'POSTPROXY',
        platformPublishes: {
          create: [
            { platform: 'TIKTOK', status: 'PENDING', providerNextAttemptAt: new Date(now) },
            { platform: 'INSTAGRAM_REELS', status: 'PENDING', providerNextAttemptAt: new Date(now) }
          ]
        }
      })
    });
  });

  it('Prisma: legacy posts are created without waiting rows', async () => {
    const create = vi.fn().mockResolvedValue({
      id: 'post-legacy', userId: 'owner', caption: 'old', videoS3Key: 'uploads/owner/a.mp4',
      selectedPlatforms: ['TIKTOK'], scheduledAt: null, status: 'QUEUED', publishedAt: null, createdAt: new Date(now)
    });
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture({ post: { create } }) });
    const post = await repository.create({ userId: 'owner', caption: 'old', videoS3Key: 'uploads/owner/a.mp4', platforms: ['TIKTOK'] });
    expect(post.publishProvider).toBeUndefined();
    expect(create.mock.calls[0]![0].data).not.toHaveProperty('platformPublishes');
    expect(create.mock.calls[0]![0].data).not.toHaveProperty('publishProvider');
  });

  it('Prisma: finalizes a PostProxy post with one compare-and-set', async () => {
    const $queryRaw = vi.fn().mockResolvedValueOnce([{ id: 'post-proxy' }]).mockResolvedValueOnce([]);
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture({ post: {}, $queryRaw }) });

    await expect(repository.finalizeProviderPublish!({
      postId: 'post-proxy', status: 'PARTIAL_PUBLISHED', publishedAt: '2026-11-22T10:05:00.000Z'
    })).resolves.toBe(true);
    await expect(repository.finalizeProviderPublish!({ postId: 'post-proxy', status: 'FAILED' })).resolves.toBe(false);
    const sql = ($queryRaw.mock.calls[0]![0] as Prisma.Sql).sql;
    expect(sql).toContain(`"publishProvider" = 'POSTPROXY'`);
    expect(sql).toContain(`"status" IN ('QUEUED', 'PUBLISHING')`);
    expect(sql).toContain('"publishedAt"');
    expect(($queryRaw.mock.calls[1]![0] as Prisma.Sql).sql).not.toContain('"publishedAt"');
  });
});

describe('platform publish stores with PostProxy state', () => {
  it('memory: compare-and-set writes from PENDING, generations, and no provider state in member reads', async () => {
    const store = createInMemoryPlatformPublishStore();
    const provider = store.provider;
    await provider.ensurePending({ postId: 'p1', userId: 'owner', platforms: ['TIKTOK', 'TIKTOK', 'YOUTUBE_SHORTS'], nextAttemptAt: now });
    await provider.ensurePending({ postId: 'p1', userId: 'owner', platforms: ['TIKTOK'], nextAttemptAt: '2026-11-23T00:00:00.000Z' });

    expect((await provider.listOutbox({ now, limit: 10 })).map((row) => row.platform)).toEqual(['TIKTOK', 'YOUTUBE_SHORTS']);
    await expect(provider.markAccepted({
      postId: 'p1', platform: 'TIKTOK', generation: 1, providerPostId: 'post_x', acceptedAt: now, nextCheckAt: now
    })).resolves.toBe(false);
    await expect(provider.markAccepted({
      postId: 'p1', platform: 'TIKTOK', generation: 0, providerPostId: 'post_1', acceptedAt: now,
      nextCheckAt: '2026-11-22T10:15:00.000Z'
    })).resolves.toBe(true);
    expect((await provider.listOutbox({ now, limit: 10 })).map((row) => row.platform)).toEqual(['YOUTUBE_SHORTS']);
    expect(await provider.listResultChecks({ now, limit: 10 })).toEqual([]);
    expect((await provider.listResultChecks({ now: '2026-11-22T10:15:00.000Z', limit: 10 }))[0])
      .toMatchObject({ platform: 'TIKTOK', providerPostId: 'post_1', userId: 'owner', providerAcceptedAt: now });
    expect(await provider.findByProviderPostId('post_1')).toMatchObject({ postId: 'p1', platform: 'TIKTOK' });

    await expect(provider.complete({
      postId: 'p1', platform: 'TIKTOK', expectedProviderPostId: 'post_other',
      outcome: { status: 'FAILED', errorMessage: 'x' }
    })).resolves.toBe(false);
    await expect(provider.complete({
      postId: 'p1', platform: 'TIKTOK', expectedProviderPostId: 'post_1',
      outcome: { status: 'PUBLISHED', deliveryOutcome: 'DRAFT', publishedAt: now }, lastError: 'secret provider text'
    })).resolves.toBe(true);
    await expect(provider.complete({
      postId: 'p1', platform: 'TIKTOK', outcome: { status: 'FAILED', errorMessage: 'late' }
    })).resolves.toBe(false);

    const memberRows = await store.listForPostIds(['p1']);
    expect(memberRows.find((row) => row.platform === 'TIKTOK')).toMatchObject({ status: 'PUBLISHED', deliveryOutcome: 'DRAFT' });
    expect(JSON.stringify(memberRows)).not.toMatch(/secret provider text|providerAttempts|providerGeneration/);

    await expect(provider.requeue({ postId: 'p1', platform: 'TIKTOK', expectedProviderPostId: 'post_1', nextAttemptAt: now }))
      .resolves.toBe(false);
    await provider.markAccepted({
      postId: 'p1', platform: 'YOUTUBE_SHORTS', generation: 0, providerPostId: 'post_2', acceptedAt: now, nextCheckAt: now
    });
    await expect(provider.requeue({ postId: 'p1', platform: 'YOUTUBE_SHORTS', expectedProviderPostId: 'post_2', nextAttemptAt: now }))
      .resolves.toBe(true);
    expect((await provider.listOutbox({ now, limit: 10 }))[0]).toMatchObject({
      platform: 'YOUTUBE_SHORTS', providerGeneration: 1, providerAttempts: 0
    });
    await expect(provider.deletePending({ postId: 'p1', platform: 'YOUTUBE_SHORTS', expectedProviderPostId: null }))
      .resolves.toBe(true);
    await store.deleteAllForPosts!(['p1']);
    expect(await provider.listForPost('p1')).toEqual([]);
  });

  it('Prisma: reads due rows with the post filter and writes compare-and-set updates', async () => {
    const row = {
      postId: 'p1', platform: 'TIKTOK', status: 'PENDING', providerPostId: null, providerAttempts: 2,
      providerNextAttemptAt: new Date(now), providerAcceptedAt: null, providerGeneration: 0, post: { userId: 'owner' }
    };
    const platformPublish = {
      upsert: vi.fn(),
      findMany: vi.fn().mockResolvedValue([row]),
      createMany: vi.fn().mockResolvedValue({ count: 1 }),
      findFirst: vi.fn().mockResolvedValue(null),
      updateMany: vi.fn().mockResolvedValue({ count: 1 }),
      deleteMany: vi.fn().mockResolvedValue({ count: 0 })
    };
    const $queryRaw = vi.fn().mockResolvedValue([{ postId: 'p9', userId: 'owner' }]);
    const provider = createPrismaPlatformPublishRepository({ prisma: { platformPublish, $queryRaw } as never }).provider!;

    await provider.ensurePending({ postId: 'p1', userId: 'owner', platforms: ['TIKTOK'], nextAttemptAt: now });
    expect(platformPublish.createMany).toHaveBeenCalledWith({
      data: [{ postId: 'p1', platform: 'TIKTOK', status: 'PENDING', providerNextAttemptAt: new Date(now) }],
      skipDuplicates: true
    });

    await expect(provider.listOutbox({ now, limit: 50 })).resolves.toEqual([{
      postId: 'p1', userId: 'owner', platform: 'TIKTOK', status: 'PENDING', providerAttempts: 2,
      providerNextAttemptAt: now, providerGeneration: 0
    }]);
    expect(platformPublish.findMany).toHaveBeenCalledWith(expect.objectContaining({
      where: {
        status: 'PENDING', providerPostId: null, providerNextAttemptAt: { lte: new Date(now) },
        post: { status: 'QUEUED', publishProvider: 'POSTPROXY' }
      },
      orderBy: { providerNextAttemptAt: 'asc' },
      take: 50
    }));
    await provider.listResultChecks({ now, limit: 5 });
    expect(platformPublish.findMany).toHaveBeenLastCalledWith(expect.objectContaining({
      where: expect.objectContaining({ providerPostId: { not: null }, post: { publishProvider: 'POSTPROXY' } })
    }));

    await expect(provider.markAccepted({
      postId: 'p1', platform: 'TIKTOK', generation: 0, providerPostId: 'post_1', acceptedAt: now, nextCheckAt: now
    })).resolves.toBe(true);
    expect(platformPublish.updateMany).toHaveBeenLastCalledWith({
      where: { postId: 'p1', platform: 'TIKTOK', status: 'PENDING', providerPostId: null, providerGeneration: 0 },
      data: { providerPostId: 'post_1', providerAcceptedAt: new Date(now), providerNextAttemptAt: new Date(now), providerLastError: null }
    });

    await provider.complete({
      postId: 'p1', platform: 'TIKTOK', expectedProviderPostId: 'post_1',
      outcome: { status: 'FAILED', errorMessage: 'Fixed message' }, lastError: 'line one\nline two'
    });
    expect(platformPublish.updateMany).toHaveBeenLastCalledWith({
      where: { postId: 'p1', platform: 'TIKTOK', status: 'PENDING', providerPostId: 'post_1' },
      data: { status: 'FAILED', errorMessage: 'Fixed message', providerNextAttemptAt: null, providerLastError: 'line one line two' }
    });

    await provider.requeue({ postId: 'p1', platform: 'TIKTOK', expectedProviderPostId: 'post_1', nextAttemptAt: now });
    expect(platformPublish.updateMany).toHaveBeenLastCalledWith(expect.objectContaining({
      data: expect.objectContaining({ providerPostId: null, providerGeneration: { increment: 1 } })
    }));
    await expect(provider.deletePending({ postId: 'p1', platform: 'TIKTOK' })).resolves.toBe(false);

    await expect(provider.listSettleablePosts({ limit: 50 })).resolves.toEqual([{ postId: 'p9', userId: 'owner' }]);
    expect(($queryRaw.mock.calls[0]![0] as Prisma.Sql).sql).toContain('unnest(p."selectedPlatforms")');

    // A row still in the outbox moves to the next generation.
    await provider.requeue({ postId: 'p1', platform: 'TIKTOK', expectedProviderPostId: null, nextAttemptAt: now });
    expect(platformPublish.updateMany).toHaveBeenLastCalledWith({
      where: { postId: 'p1', platform: 'TIKTOK', status: 'PENDING', providerPostId: null },
      data: {
        providerPostId: null, providerAcceptedAt: null, providerAttempts: 0,
        providerNextAttemptAt: new Date(now), providerGeneration: { increment: 1 }
      }
    });

    await provider.listScheduledRows({ now, limit: 20, afterUserId: 'owner-a' });
    expect(platformPublish.findMany).toHaveBeenLastCalledWith({
      where: {
        status: 'PENDING',
        post: { status: 'QUEUED', publishProvider: 'POSTPROXY', scheduledAt: { gt: new Date(now) }, userId: { gt: 'owner-a' } }
      },
      orderBy: { post: { userId: 'asc' } },
      take: 20,
      select: expect.objectContaining({ post: { select: { userId: true } } })
    });
  });

  it('memory: lists waiting rows by owner for the schedule guard and moves an outbox row to the next generation', async () => {
    const store = createInMemoryPlatformPublishStore();
    for (const [postId, userId] of [['p1', 'owner-b'], ['p2', 'owner-a'], ['p3', 'owner-c']] as const) {
      await store.provider.ensurePending({ postId, userId, platforms: ['TIKTOK'], nextAttemptAt: now });
    }
    await store.provider.complete({ postId: 'p3', platform: 'TIKTOK', outcome: { status: 'FAILED', errorMessage: 'x' } });

    expect((await store.provider.listScheduledRows({ now, limit: 10 })).map((row) => row.userId)).toEqual(['owner-a', 'owner-b']);
    expect((await store.provider.listScheduledRows({ now, limit: 10, afterUserId: 'owner-a' })).map((row) => row.userId))
      .toEqual(['owner-b']);

    await expect(store.provider.requeue({ postId: 'p1', platform: 'TIKTOK', expectedProviderPostId: null, nextAttemptAt: now }))
      .resolves.toBe(true);
    expect((await store.provider.listForPost('p1'))[0]).toMatchObject({ providerGeneration: 1 });
    await store.provider.markAccepted({
      postId: 'p1', platform: 'TIKTOK', generation: 1, providerPostId: 'post_1', acceptedAt: now, nextCheckAt: now
    });
    await expect(store.provider.requeue({ postId: 'p1', platform: 'TIKTOK', expectedProviderPostId: null, nextAttemptAt: now }))
      .resolves.toBe(false);
  });
});
