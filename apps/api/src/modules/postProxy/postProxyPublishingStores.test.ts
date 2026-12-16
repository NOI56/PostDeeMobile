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
            { platform: 'TIKTOK', status: 'PENDING', providerNextAttemptAt: new Date(now), providerDueAt: new Date(now) },
            { platform: 'INSTAGRAM_REELS', status: 'PENDING', providerNextAttemptAt: new Date(now), providerDueAt: new Date(now) }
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
    // Reminder posts settle through the same compare-and-set.
    expect(sql).toContain(`"publishProvider" IN ('POSTPROXY', 'REMINDER')`);
    expect(sql).toContain(`"status" IN ('QUEUED', 'PUBLISHING')`);
    expect(sql).toContain('"publishedAt"');
    expect(($queryRaw.mock.calls[1]![0] as Prisma.Sql).sql).not.toContain('"publishedAt"');
  });

  it('Prisma: a scheduled PostProxy post\'s waiting rows are due at its time', async () => {
    const scheduledAt = '2026-11-25T08:00:00.000Z';
    const transactionPost = {
      findFirst: vi.fn().mockResolvedValue(null),
      findMany: vi.fn().mockResolvedValue([]),
      create: vi.fn().mockResolvedValue({
        id: 'post-proxy', userId: 'owner', caption: 'new', videoS3Key: 'uploads/owner/b.mp4',
        selectedPlatforms: ['TIKTOK'], scheduledAt: new Date(scheduledAt), status: 'QUEUED',
        publishedAt: null, createdAt: new Date(now), publishProvider: 'POSTPROXY'
      })
    };
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture({
      post: transactionPost,
      $transaction: vi.fn(async (operation: (client: unknown) => Promise<unknown>) => operation({ post: transactionPost }))
    }) });
    await repository.createWithinMonthlyLimit({
      userId: 'owner', caption: 'new', videoS3Key: 'uploads/owner/b.mp4', platforms: ['TIKTOK'], scheduledAt,
      publishProvider: 'POSTPROXY', monthlyPostUnitLimit: 10, now
    });
    expect(transactionPost.create.mock.calls[0]![0].data.platformPublishes.create).toEqual([
      { platform: 'TIKTOK', status: 'PENDING', providerNextAttemptAt: new Date(now), providerDueAt: new Date(scheduledAt) }
    ]);
  });
});

describe('post unit refunds (PostProxy publishing)', () => {
  const createPostProxyPost = async (store: ReturnType<typeof createPostStore>, monthlyPostUnitLimit: number,
    platforms: Array<'TIKTOK' | 'YOUTUBE_SHORTS' | 'INSTAGRAM_REELS'>) => {
    const result = await store.createWithinMonthlyLimit({
      userId: 'owner', caption: 'c', videoS3Key: `uploads/owner/${platforms.length}-${monthlyPostUnitLimit}.mp4`, platforms,
      publishProvider: 'POSTPROXY', monthlyPostUnitLimit, includeMonthlyAddons: true, now
    });
    if (!result.ok) throw new Error('not created');
    return result.post;
  };

  it('memory: returns each platform once, add-on units first, and a later removal returns nothing again', async () => {
    const store = createPostStore({ monthlyAddonStore: { readCredits: async () => ({ postUnits: 5, aiCaptions: 0 }) } });
    // One monthly unit left: two of the three platforms use add-on units.
    const post = await createPostProxyPost(store, 1, ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS']);
    expect(post.addonPostUnits).toBe(2);
    const usage = async () => ({
      monthly: await store.countMonthlyPostUnits({ userId: 'owner', now }),
      addon: await store.countAddonPostUnits({ userId: 'owner' })
    });
    await expect(usage()).resolves.toEqual({ monthly: 1, addon: 2 });

    await expect(store.refundProviderPlatform!({ postId: post.id, userId: 'owner', platform: 'TIKTOK' })).resolves.toBe(true);
    await expect(store.refundProviderPlatform!({ postId: post.id, userId: 'owner', platform: 'TIKTOK' })).resolves.toBe(false);
    await expect(usage()).resolves.toEqual({ monthly: 1, addon: 1 });
    // Another owner, or a platform not on the post, returns nothing.
    await expect(store.refundProviderPlatform!({ postId: post.id, userId: 'other', platform: 'YOUTUBE_SHORTS' })).resolves.toBe(false);
    await expect(store.refundProviderPlatform!({ postId: post.id, userId: 'owner', platform: 'FACEBOOK_REELS' })).resolves.toBe(false);

    // Removing the refunded platform returns nothing a second time.
    const trimmed = await store.removePlatform!({ postId: post.id, userId: 'owner', platform: 'TIKTOK' });
    expect(trimmed).toMatchObject({ platforms: ['YOUTUBE_SHORTS', 'INSTAGRAM_REELS'], addonPostUnits: 1 });
    expect(trimmed?.refundedPlatforms).toBeUndefined();
    await expect(usage()).resolves.toEqual({ monthly: 1, addon: 1 });
    // Removing a platform that was not refunded returns its unit as before.
    await store.removePlatform!({ postId: post.id, userId: 'owner', platform: 'INSTAGRAM_REELS' });
    await expect(usage()).resolves.toEqual({ monthly: 1, addon: 0 });

    await expect(store.refundProviderPlatform!({ postId: post.id, userId: 'owner', platform: 'YOUTUBE_SHORTS' })).resolves.toBe(true);
    await expect(usage()).resolves.toEqual({ monthly: 0, addon: 0 });
    // Cancelling the post afterwards returns nothing more.
    await store.remove({ postId: post.id, userId: 'owner' });
    await expect(usage()).resolves.toEqual({ monthly: 0, addon: 0 });
  });

  it('Prisma: one owner-locked statement that adds the platform once and leaves updatedAt alone', async () => {
    const $queryRaw = vi.fn().mockResolvedValueOnce([{ id: 'post-proxy' }]).mockResolvedValueOnce([]);
    const transaction = { $queryRaw };
    const prisma = withPostRepositoryFixture({
      post: {}, $queryRaw,
      $transaction: vi.fn(async (operation: (client: unknown) => Promise<unknown>) => operation(transaction))
    });
    const repository = createPrismaPostRepository({ prisma });

    await expect(repository.refundProviderPlatform!({ postId: 'post-proxy', userId: 'owner', platform: 'TIKTOK' }))
      .resolves.toBe(true);
    await expect(repository.refundProviderPlatform!({ postId: 'post-proxy', userId: 'owner', platform: 'TIKTOK' }))
      .resolves.toBe(false);
    const sql = $queryRaw.mock.calls[0]![0] as Prisma.Sql;
    expect(sql.sql).toContain('array_append');
    expect(sql.sql).toContain('GREATEST("addonPostUnits" - 1, 0)');
    expect(sql.sql).toContain('= ANY("selectedPlatforms")');
    expect(sql.sql).toContain('NOT (');
    expect(sql.sql).not.toContain('updatedAt');
    expect(sql.values).toEqual(expect.arrayContaining(['post-proxy', 'owner', 'TIKTOK']));
    expect(prisma.$transaction).toHaveBeenCalledTimes(2);
  });

  it('Prisma: counts refunded platforms out of the monthly units', async () => {
    const findMany = vi.fn().mockResolvedValue([
      { createdAt: new Date(now), selectedPlatforms: ['TIKTOK', 'YOUTUBE_SHORTS'], addonPostUnits: 0, refundedPlatforms: ['TIKTOK'] },
      { createdAt: new Date(now), selectedPlatforms: ['TIKTOK'], addonPostUnits: 0, refundedPlatforms: null }
    ]);
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture({ post: { findMany } }) });
    await expect(repository.countMonthlyPostUnits({ userId: 'owner', now })).resolves.toBe(2);
    expect(findMany.mock.calls[0]![0].select).toEqual({
      createdAt: true, selectedPlatforms: true, addonPostUnits: true, refundedPlatforms: true
    });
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
      postId: 'p1', platform: 'TIKTOK', generation: 1, providerPostId: 'post_x', acceptedAt: now, nextCheckAt: now, dueAt: now
    })).resolves.toBe(false);
    await expect(provider.markAccepted({
      postId: 'p1', platform: 'TIKTOK', generation: 0, providerPostId: 'post_1', acceptedAt: now,
      nextCheckAt: '2026-11-22T10:15:00.000Z', dueAt: now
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
      postId: 'p1', platform: 'YOUTUBE_SHORTS', generation: 0, providerPostId: 'post_2', acceptedAt: now, nextCheckAt: now, dueAt: now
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
      providerNextAttemptAt: new Date(now), providerAcceptedAt: null, providerDueAt: new Date(now), providerGeneration: 0,
      providerRefundable: false, post: { userId: 'owner' }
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
      data: [{
        postId: 'p1', platform: 'TIKTOK', status: 'PENDING', providerNextAttemptAt: new Date(now), providerDueAt: new Date(now)
      }],
      skipDuplicates: true
    });
    await provider.ensurePending({
      postId: 'p1', userId: 'owner', platforms: ['TIKTOK'], nextAttemptAt: now, dueAt: '2026-11-25T08:00:00.000Z'
    });
    expect(platformPublish.createMany).toHaveBeenLastCalledWith({
      data: [expect.objectContaining({ providerDueAt: new Date('2026-11-25T08:00:00.000Z') })],
      skipDuplicates: true
    });

    await expect(provider.listOutbox({ now, limit: 50 })).resolves.toEqual([{
      postId: 'p1', userId: 'owner', platform: 'TIKTOK', status: 'PENDING', providerAttempts: 2,
      providerNextAttemptAt: now, providerDueAt: now, providerGeneration: 0, refundable: false
    }]);
    expect(platformPublish.findMany).toHaveBeenCalledWith(expect.objectContaining({
      where: {
        status: 'PENDING', providerPostId: null, providerNextAttemptAt: { lte: new Date(now) }, deliveryProvider: null,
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
      postId: 'p1', platform: 'TIKTOK', generation: 0, providerPostId: 'post_1', acceptedAt: now, nextCheckAt: now, dueAt: now
    })).resolves.toBe(true);
    expect(platformPublish.updateMany).toHaveBeenLastCalledWith({
      where: { postId: 'p1', platform: 'TIKTOK', status: 'PENDING', providerPostId: null, providerGeneration: 0 },
      data: {
        providerPostId: 'post_1', providerAcceptedAt: new Date(now), providerNextAttemptAt: new Date(now),
        providerDueAt: new Date(now), providerLastError: null
      }
    });

    await provider.complete({
      postId: 'p1', platform: 'TIKTOK', expectedProviderPostId: 'post_1',
      outcome: { status: 'FAILED', errorMessage: 'Fixed message' }, lastError: 'line one\nline two'
    });
    expect(platformPublish.updateMany).toHaveBeenLastCalledWith({
      where: { postId: 'p1', platform: 'TIKTOK', status: 'PENDING', providerPostId: 'post_1' },
      data: { status: 'FAILED', errorMessage: 'Fixed message', providerNextAttemptAt: null, providerLastError: 'line one line two' }
    });
    // A failure that never reached the platform is marked for its refund.
    await provider.complete({
      postId: 'p1', platform: 'TIKTOK', expectedProviderPostId: null,
      outcome: { status: 'FAILED', errorMessage: 'Fixed message' }, refundable: true
    });
    expect(platformPublish.updateMany).toHaveBeenLastCalledWith({
      where: { postId: 'p1', platform: 'TIKTOK', status: 'PENDING', providerPostId: null },
      data: { status: 'FAILED', errorMessage: 'Fixed message', providerRefundable: true, providerNextAttemptAt: null }
    });
    await provider.scheduleResultCheck({
      postId: 'p1', platform: 'TIKTOK', providerPostId: 'post_1', nextCheckAt: now, dueAt: '2026-11-25T08:00:00.000Z'
    });
    expect(platformPublish.updateMany).toHaveBeenLastCalledWith({
      where: { postId: 'p1', platform: 'TIKTOK', status: 'PENDING', providerPostId: 'post_1' },
      data: { providerNextAttemptAt: new Date(now), providerDueAt: new Date('2026-11-25T08:00:00.000Z') }
    });

    await provider.requeue({ postId: 'p1', platform: 'TIKTOK', expectedProviderPostId: 'post_1', nextAttemptAt: now, dueAt: now });
    expect(platformPublish.updateMany).toHaveBeenLastCalledWith(expect.objectContaining({
      data: expect.objectContaining({ providerPostId: null, providerGeneration: { increment: 1 }, providerDueAt: new Date(now) })
    }));
    await expect(provider.deletePending({ postId: 'p1', platform: 'TIKTOK' })).resolves.toBe(false);

    await expect(provider.listSettleablePosts({
      now, finishedSince: '2026-11-22T04:00:00.000Z', limit: 50
    })).resolves.toEqual([{ postId: 'p9', userId: 'owner' }]);
    const settleSql = ($queryRaw.mock.calls[0]![0] as Prisma.Sql);
    expect(settleSql.sql).toContain('unnest(p."selectedPlatforms")');
    // Bounded: posts already due (or publish now) and rows finished recently.
    expect(settleSql.sql).toContain('p."scheduledAt" IS NULL');
    expect(settleSql.sql).toContain('pp."updatedAt" >=');
    expect(settleSql.values).toEqual(expect.arrayContaining([now, '2026-11-22T04:00:00.000Z', 50]));

    // A row still in the outbox moves to the next generation.
    await provider.requeue({ postId: 'p1', platform: 'TIKTOK', expectedProviderPostId: null, nextAttemptAt: now });
    expect(platformPublish.updateMany).toHaveBeenLastCalledWith({
      where: { postId: 'p1', platform: 'TIKTOK', status: 'PENDING', providerPostId: null },
      data: {
        providerPostId: null, providerAcceptedAt: null, providerAttempts: 0,
        providerNextAttemptAt: new Date(now), providerGeneration: { increment: 1 }
      }
    });

    // The schedule guard: owners with rows due within the window, then one
    // owner's waiting rows.
    $queryRaw.mockResolvedValueOnce([{ userId: 'owner-b' }]);
    await expect(provider.listGuardOwners({
      now, dueBefore: '2026-11-22T10:30:00.000Z', limit: 20, afterUserId: 'owner-a'
    })).resolves.toEqual(['owner-b']);
    const guardSql = $queryRaw.mock.calls.at(-1)![0] as Prisma.Sql;
    expect(guardSql.sql).toContain('pp."providerDueAt" <=');
    expect(guardSql.sql).toContain('pp."providerPostId" IS NULL OR pp."providerDueAt" >');
    expect(guardSql.sql).toContain('p."userId" >');
    expect(guardSql.values).toEqual(expect.arrayContaining(['2026-11-22T10:30:00.000Z', now, 'owner-a', 20]));

    await provider.listOwnerWaitingRows({ userId: 'owner-b' });
    expect(platformPublish.findMany).toHaveBeenLastCalledWith({
      where: { status: 'PENDING', deliveryProvider: null, post: { userId: 'owner-b', status: 'QUEUED', publishProvider: 'POSTPROXY' } },
      select: expect.objectContaining({ providerDueAt: true, providerRefundable: true, post: { select: { userId: true } } })
    });

    // The 24-hour give-up reads only rows past the cap.
    await provider.listOverdueOutbox({ dueBefore: '2026-11-21T10:00:00.000Z', limit: 50 });
    expect(platformPublish.findMany).toHaveBeenLastCalledWith(expect.objectContaining({
      where: {
        status: 'PENDING', providerPostId: null, providerDueAt: { lte: new Date('2026-11-21T10:00:00.000Z') },
        // Reminder rows never: an explicit OR, since a bare `not` drops NULL.
        OR: [{ deliveryProvider: null }, { deliveryProvider: { not: 'REMINDER' } }],
        post: { status: 'QUEUED', publishProvider: 'POSTPROXY' }
      },
      orderBy: { providerDueAt: 'asc' },
      take: 50
    }));
  });

  it('memory: lists waiting rows by owner for the schedule guard and moves an outbox row to the next generation', async () => {
    const store = createInMemoryPlatformPublishStore();
    for (const [postId, userId] of [['p1', 'owner-b'], ['p2', 'owner-a'], ['p3', 'owner-c']] as const) {
      await store.provider.ensurePending({ postId, userId, platforms: ['TIKTOK'], nextAttemptAt: now });
    }
    await store.provider.complete({
      postId: 'p3', platform: 'TIKTOK', outcome: { status: 'FAILED', errorMessage: 'x' }, refundable: true
    });
    expect((await store.provider.listForPost('p3'))[0]).toMatchObject({ status: 'FAILED', refundable: true });

    expect(await store.provider.listGuardOwners({ now, dueBefore: now, limit: 10 })).toEqual(['owner-a', 'owner-b']);
    expect(await store.provider.listGuardOwners({ now, dueBefore: now, limit: 10, afterUserId: 'owner-a' }))
      .toEqual(['owner-b']);
    expect((await store.provider.listOwnerWaitingRows({ userId: 'owner-b' })).map((row) => row.postId)).toEqual(['p1']);
    // Due at creation (no dueAt given): past the cap only a day later.
    expect(await store.provider.listOverdueOutbox({ dueBefore: '2026-11-21T10:00:00.000Z', limit: 10 })).toEqual([]);
    expect((await store.provider.listOverdueOutbox({ dueBefore: now, limit: 10 })).map((row) => row.postId).sort())
      .toEqual(['p1', 'p2']);

    await expect(store.provider.requeue({ postId: 'p1', platform: 'TIKTOK', expectedProviderPostId: null, nextAttemptAt: now }))
      .resolves.toBe(true);
    expect((await store.provider.listForPost('p1'))[0]).toMatchObject({ providerGeneration: 1 });
    await store.provider.markAccepted({
      postId: 'p1', platform: 'TIKTOK', generation: 1, providerPostId: 'post_1', acceptedAt: now, nextCheckAt: now, dueAt: now
    });
    await expect(store.provider.requeue({ postId: 'p1', platform: 'TIKTOK', expectedProviderPostId: null, nextAttemptAt: now }))
      .resolves.toBe(false);
  });
});
