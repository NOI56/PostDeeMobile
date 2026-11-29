import { Prisma } from '@prisma/client';
import { describe, expect, it, vi } from 'vitest';

import { withPostRepositoryFixture } from '../../../test/repositoryFixtures.js';
import { createPrismaPostRepository } from '../posts/prismaPostRepository.js';
import { createInMemoryPlatformPublishStore } from './platformPublishStore.js';
import { createPrismaPlatformPublishRepository } from './prismaPlatformPublishRepository.js';

// Direct TikTok rows (deliveryProvider 'TIKTOK', TIKTOK_PUBLISHER=direct):
// only the TikTok runner reads them; PostProxy's lists skip them except the
// 24-hour give-up.
const now = '2026-11-29T10:00:00.000Z';
const later = '2026-11-29T12:00:00.000Z';

describe('direct TikTok rows in the platform publish stores', () => {
  it('memory: marks the TikTok row, keeps it for its time and out of PostProxy reads', async () => {
    const { provider } = createInMemoryPlatformPublishStore();
    await provider.ensurePending({
      postId: 'p1', userId: 'owner', platforms: ['TIKTOK', 'YOUTUBE_SHORTS'], nextAttemptAt: now, dueAt: later,
      tikTokDirect: true
    });
    const rows = await provider.listForPost('p1');
    expect(rows.find((row) => row.platform === 'TIKTOK')).toMatchObject({
      deliveryProvider: 'TIKTOK', providerNextAttemptAt: later, providerDueAt: later
    });
    expect(rows.find((row) => row.platform === 'YOUTUBE_SHORTS')).not.toHaveProperty('deliveryProvider');

    // PostProxy's outbox sees YouTube only; the TikTok runner sees TikTok when due.
    expect((await provider.listOutbox({ now: later, limit: 10 })).map((row) => row.platform)).toEqual(['YOUTUBE_SHORTS']);
    expect(await provider.listTikTokOutbox({ now, limit: 10 })).toEqual([]);
    expect((await provider.listTikTokOutbox({ now: later, limit: 10 })).map((row) => row.platform)).toEqual(['TIKTOK']);

    await provider.markAccepted({
      postId: 'p1', platform: 'TIKTOK', generation: 0, providerPostId: 'v_pub_1', acceptedAt: later, nextCheckAt: later, dueAt: later
    });
    await provider.markAccepted({
      postId: 'p1', platform: 'YOUTUBE_SHORTS', generation: 0, providerPostId: 'post_1', acceptedAt: later, nextCheckAt: later, dueAt: later
    });
    expect((await provider.listResultChecks({ now: later, limit: 10 })).map((row) => row.platform)).toEqual(['YOUTUBE_SHORTS']);
    expect((await provider.listTikTokResultChecks({ now: later, limit: 10 })).map((row) => row.platform)).toEqual(['TIKTOK']);
    // PostProxy webhooks never find a TikTok publish id.
    expect(await provider.findByProviderPostId('v_pub_1')).toBeUndefined();
    expect(await provider.findByProviderPostId('post_1')).toMatchObject({ platform: 'YOUTUBE_SHORTS' });

    // A requeue keeps the marker.
    await provider.requeue({ postId: 'p1', platform: 'TIKTOK', expectedProviderPostId: 'v_pub_1', nextAttemptAt: later });
    expect((await provider.listForPost('p1')).find((row) => row.platform === 'TIKTOK'))
      .toMatchObject({ deliveryProvider: 'TIKTOK', providerGeneration: 1 });

    // The schedule guard skips TikTok rows; the 24-hour give-up does not.
    await provider.ensurePending({ postId: 'p2', userId: 'tiktok-only', platforms: ['TIKTOK'], nextAttemptAt: now, tikTokDirect: true });
    expect(await provider.listGuardOwners({ now, dueBefore: later, limit: 10 })).toEqual(['owner']);
    expect(await provider.listOwnerWaitingRows({ userId: 'tiktok-only' })).toEqual([]);
    expect((await provider.listOverdueOutbox({ dueBefore: later, limit: 10 })).map((row) => `${row.postId}:${row.platform}`))
      .toEqual(['p2:TIKTOK', 'p1:TIKTOK']);
  });

  it('Prisma: writes the marker and filters every PostProxy read by it', async () => {
    const platformPublish = {
      upsert: vi.fn(),
      findMany: vi.fn().mockResolvedValue([{
        postId: 'p1', platform: 'TIKTOK', status: 'PENDING', providerPostId: null, providerAttempts: 0,
        providerNextAttemptAt: new Date(later), providerAcceptedAt: null, providerDueAt: new Date(later),
        providerGeneration: 0, providerRefundable: false, deliveryProvider: 'TIKTOK', post: { userId: 'owner' }
      }]),
      createMany: vi.fn().mockResolvedValue({ count: 2 }),
      findFirst: vi.fn().mockResolvedValue(null),
      updateMany: vi.fn().mockResolvedValue({ count: 1 }),
      deleteMany: vi.fn().mockResolvedValue({ count: 0 })
    };
    const $queryRaw = vi.fn().mockResolvedValue([]);
    const provider = createPrismaPlatformPublishRepository({ prisma: { platformPublish, $queryRaw } as never }).provider!;

    await provider.ensurePending({
      postId: 'p1', userId: 'owner', platforms: ['TIKTOK', 'YOUTUBE_SHORTS'], nextAttemptAt: now, dueAt: later, tikTokDirect: true
    });
    expect(platformPublish.createMany).toHaveBeenCalledWith({
      data: [
        { postId: 'p1', platform: 'TIKTOK', status: 'PENDING', providerNextAttemptAt: new Date(later),
          providerDueAt: new Date(later), deliveryProvider: 'TIKTOK' },
        { postId: 'p1', platform: 'YOUTUBE_SHORTS', status: 'PENDING', providerNextAttemptAt: new Date(now),
          providerDueAt: new Date(later) }
      ],
      skipDuplicates: true
    });

    await expect(provider.listTikTokOutbox({ now: later, limit: 20 })).resolves.toEqual([expect.objectContaining({
      postId: 'p1', platform: 'TIKTOK', deliveryProvider: 'TIKTOK'
    })]);
    expect(platformPublish.findMany).toHaveBeenLastCalledWith(expect.objectContaining({
      where: {
        status: 'PENDING', providerPostId: null, providerNextAttemptAt: { lte: new Date(later) }, deliveryProvider: 'TIKTOK',
        post: { status: 'QUEUED', publishProvider: 'POSTPROXY' }
      },
      orderBy: { providerNextAttemptAt: 'asc' },
      take: 20,
      select: expect.objectContaining({ deliveryProvider: true })
    }));
    await provider.listTikTokResultChecks({ now: later, limit: 20 });
    expect(platformPublish.findMany).toHaveBeenLastCalledWith(expect.objectContaining({
      where: expect.objectContaining({ providerPostId: { not: null }, deliveryProvider: 'TIKTOK', post: { publishProvider: 'POSTPROXY' } })
    }));
    await provider.listResultChecks({ now: later, limit: 20 });
    expect(platformPublish.findMany).toHaveBeenLastCalledWith(expect.objectContaining({
      where: expect.objectContaining({ providerPostId: { not: null }, deliveryProvider: null })
    }));

    await provider.findByProviderPostId('post_1');
    expect(platformPublish.findFirst).toHaveBeenLastCalledWith(expect.objectContaining({
      where: { providerPostId: 'post_1', deliveryProvider: null, post: { publishProvider: 'POSTPROXY' } }
    }));

    await provider.listGuardOwners({ now, dueBefore: later, limit: 10 });
    expect(($queryRaw.mock.calls.at(-1)![0] as Prisma.Sql).sql).toContain('pp."deliveryProvider" IS NULL');

    // The 24-hour give-up keeps reading TikTok rows (no marker filter).
    await provider.listOverdueOutbox({ dueBefore: later, limit: 10 });
    expect(platformPublish.findMany.mock.calls.at(-1)![0].where).not.toHaveProperty('deliveryProvider');
  });

  it('Prisma: a direct TikTok post writes its TikTok row due at the post time', async () => {
    const scheduledAt = '2026-11-30T08:00:00.000Z';
    const transactionPost = {
      findFirst: vi.fn().mockResolvedValue(null),
      findMany: vi.fn().mockResolvedValue([]),
      create: vi.fn().mockResolvedValue({
        id: 'post-direct', userId: 'owner', caption: 'new', videoS3Key: 'uploads/owner/b.mp4',
        selectedPlatforms: ['TIKTOK', 'YOUTUBE_SHORTS'], scheduledAt: new Date(scheduledAt), status: 'QUEUED',
        publishedAt: null, createdAt: new Date(now), publishProvider: 'POSTPROXY'
      })
    };
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture({
      post: transactionPost,
      $transaction: vi.fn(async (operation: (client: unknown) => Promise<unknown>) => operation({ post: transactionPost }))
    }) });
    await repository.createWithinMonthlyLimit({
      userId: 'owner', caption: 'new', videoS3Key: 'uploads/owner/b.mp4', platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
      scheduledAt, publishProvider: 'POSTPROXY', tikTokDirectDelivery: true, monthlyPostUnitLimit: 10, now
    });
    expect(transactionPost.create.mock.calls[0]![0].data.platformPublishes.create).toEqual([
      { platform: 'TIKTOK', status: 'PENDING', providerNextAttemptAt: new Date(scheduledAt),
        providerDueAt: new Date(scheduledAt), deliveryProvider: 'TIKTOK' },
      { platform: 'YOUTUBE_SHORTS', status: 'PENDING', providerNextAttemptAt: new Date(now), providerDueAt: new Date(scheduledAt) }
    ]);
    // The flag is not stored on the post.
    expect(transactionPost.create.mock.calls[0]![0].data).not.toHaveProperty('tikTokDirectDelivery');
  });
});
