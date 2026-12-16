import type { Prisma } from '@prisma/client';
import { describe, expect, it, vi } from 'vitest';

import { withPostRepositoryFixture } from '../../../test/repositoryFixtures.js';
import { createPrismaPlatformPublishRepository } from '../platformPublishes/prismaPlatformPublishRepository.js';
import { createPrismaPostRepository } from '../posts/prismaPostRepository.js';

// The Prisma side of reminder posts: rows written with the post, a claim that
// moves the post and marks its rows in one statement, and every posting
// worker's read leaving reminder posts and rows out.
const now = '2026-12-16T10:00:00.000Z';
const later = '2026-12-16T12:00:00.000Z';

const reminderRow = (overrides: Record<string, unknown> = {}) => ({
  postId: 'p1', platform: 'INSTAGRAM_REELS', status: 'PENDING', memberNotifiedAt: null, memberConfirmedAt: null,
  memberResult: null, providerNextAttemptAt: null, providerRefundable: false, post: { userId: 'owner' }, ...overrides
});

const createReminderStore = () => {
  const platformPublish = {
    createMany: vi.fn().mockResolvedValue({ count: 1 }),
    findMany: vi.fn().mockResolvedValue([reminderRow()]),
    updateMany: vi.fn().mockResolvedValue({ count: 1 }),
    deleteMany: vi.fn().mockResolvedValue({ count: 1 }),
    upsert: vi.fn(),
    findFirst: vi.fn()
  };
  const $queryRaw = vi.fn().mockResolvedValue([{ platform: 'INSTAGRAM_REELS' }]);
  const repository = createPrismaPlatformPublishRepository({ prisma: { platformPublish, $queryRaw } as never });
  return { platformPublish, $queryRaw, reminder: repository.reminder!, repository };
};

describe('reminder posts in the Prisma stores', () => {
  it('writes the post unit-free with waiting reminder rows and skips the month count', async () => {
    const transactionPost = {
      findFirst: vi.fn().mockResolvedValue(null),
      findMany: vi.fn().mockResolvedValue([]),
      create: vi.fn().mockResolvedValue({
        id: 'post-reminder', userId: 'owner', caption: 'new', videoS3Key: 'uploads/owner/a.mp4',
        selectedPlatforms: ['INSTAGRAM_REELS', 'FACEBOOK_REELS'], scheduledAt: new Date(later), status: 'QUEUED',
        publishedAt: null, createdAt: new Date(now), publishProvider: 'REMINDER', unitFree: true
      })
    };
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture({
      post: transactionPost,
      $transaction: vi.fn(async (operation: (client: unknown) => Promise<unknown>) => operation({ post: transactionPost }))
    }) });
    const result = await repository.createWithinMonthlyLimit({
      userId: 'owner', caption: 'new', videoS3Key: 'uploads/owner/a.mp4', platforms: ['INSTAGRAM_REELS', 'FACEBOOK_REELS'],
      scheduledAt: later, publishProvider: 'REMINDER', unitFree: true, monthlyPostUnitLimit: 0, now
    });
    expect(result).toMatchObject({ ok: true, post: { publishProvider: 'REMINDER' } });
    const data = transactionPost.create.mock.calls[0]![0].data;
    expect(data).toMatchObject({ publishProvider: 'REMINDER', unitFree: true });
    expect(data).not.toHaveProperty('addonPostUnits');
    expect(data.platformPublishes.create).toEqual([
      { platform: 'INSTAGRAM_REELS', status: 'PENDING', providerDueAt: new Date(later), deliveryProvider: 'REMINDER' },
      { platform: 'FACEBOOK_REELS', status: 'PENDING', providerDueAt: new Date(later), deliveryProvider: 'REMINDER' }
    ]);
    // Unit-free: no allowance to check.
    expect(transactionPost.findMany).not.toHaveBeenCalled();
  });

  it('never claims a reminder post for publishing and returns no unit for one', async () => {
    const $queryRaw = vi.fn().mockResolvedValue([]);
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture({ post: {}, $queryRaw }) });
    await repository.claimForPublishWithSchedule?.({ postId: 'p1', expectedRunAt: now });
    const sql = ($queryRaw.mock.calls[0]![0] as Prisma.Sql).sql;
    expect(sql).toContain(`"publishProvider" IS DISTINCT FROM 'REMINDER'`);
    $queryRaw.mockClear();
    await repository.refundProviderPlatform?.({ postId: 'p1', userId: 'owner', platform: 'INSTAGRAM_REELS' });
    expect(($queryRaw.mock.calls[0]![0] as Prisma.Sql).sql).toContain('AND NOT "unitFree"');
  });

  it('lists due rows of due reminder posts only and expired rows by their expiry', async () => {
    const { platformPublish, reminder } = createReminderStore();
    expect(await reminder.listDue({ now, limit: 20 })).toEqual([
      { postId: 'p1', userId: 'owner', platform: 'INSTAGRAM_REELS', status: 'PENDING', refundable: false }
    ]);
    expect(platformPublish.findMany).toHaveBeenLastCalledWith(expect.objectContaining({
      where: {
        status: 'PENDING', deliveryProvider: 'REMINDER', memberNotifiedAt: null, providerNextAttemptAt: null,
        post: { status: 'QUEUED', publishProvider: 'REMINDER', OR: [{ scheduledAt: null }, { scheduledAt: { lte: new Date(now) } }] }
      },
      take: 20
    }));
    platformPublish.findMany.mockResolvedValueOnce([reminderRow({
      memberNotifiedAt: new Date(now), providerNextAttemptAt: new Date(later)
    })]);
    expect(await reminder.listExpired({ now: later, limit: 5 })).toEqual([{
      postId: 'p1', userId: 'owner', platform: 'INSTAGRAM_REELS', status: 'PENDING', notifiedAt: now, expiresAt: later, refundable: false
    }]);
    expect(platformPublish.findMany).toHaveBeenLastCalledWith(expect.objectContaining({
      where: {
        status: 'PENDING', deliveryProvider: 'REMINDER', memberNotifiedAt: { not: null },
        providerNextAttemptAt: { lte: new Date(later) }
      }
    }));
  });

  it('claims the post and marks its rows in one statement', async () => {
    const { $queryRaw, reminder } = createReminderStore();
    expect(await reminder.markNotified({ postId: 'p1', userId: 'owner', expectedScheduledAt: now, now, expiresAt: later }))
      .toEqual(['INSTAGRAM_REELS']);
    const sql = ($queryRaw.mock.calls[0]![0] as Prisma.Sql).sql;
    expect(sql).toMatch(/WITH claimed AS \(\s*UPDATE "Post" SET "status" = 'PUBLISHING'/);
    expect(sql).toContain(`"status" = 'QUEUED'`);
    expect(sql).toContain(`"publishProvider" = 'REMINDER'`);
    expect(sql).toContain(`"scheduledAt" = `);
    expect(sql).toContain(`"memberNotifiedAt" IS NULL`);
    expect(sql).toContain(`pp."deliveryProvider" = 'REMINDER'`);
    await reminder.markNotified({ postId: 'p1', userId: 'owner', now, expiresAt: later });
    expect(($queryRaw.mock.calls[1]![0] as Prisma.Sql).sql).toContain(`"scheduledAt" IS NULL`);
  });

  it('writes results as compare-and-sets: unsent refundable, answers and expiry not', async () => {
    const { platformPublish, reminder } = createReminderStore();
    await reminder.failUnsent({ postId: 'p1', platform: 'INSTAGRAM_REELS', errorMessage: 'REMINDER_CHANNEL_REMOVED' });
    expect(platformPublish.updateMany).toHaveBeenLastCalledWith({
      where: { postId: 'p1', platform: 'INSTAGRAM_REELS', status: 'PENDING', deliveryProvider: 'REMINDER', memberNotifiedAt: null },
      data: { status: 'FAILED', errorMessage: 'REMINDER_CHANNEL_REMOVED', providerRefundable: true }
    });
    await reminder.finish({ postId: 'p1', platform: 'INSTAGRAM_REELS', result: 'POSTED', at: later });
    expect(platformPublish.updateMany).toHaveBeenLastCalledWith({
      where: { postId: 'p1', platform: 'INSTAGRAM_REELS', status: 'PENDING', deliveryProvider: 'REMINDER', memberNotifiedAt: { not: null } },
      data: {
        status: 'PUBLISHED', deliveryOutcome: 'LIVE', publishedAt: new Date(later), errorMessage: null,
        memberConfirmedAt: new Date(later), memberResult: 'POSTED', providerNextAttemptAt: null
      }
    });
    await reminder.finish({ postId: 'p1', platform: 'INSTAGRAM_REELS', result: 'EXPIRED', at: later, errorMessage: 'REMINDER_EXPIRED' });
    expect(platformPublish.updateMany).toHaveBeenLastCalledWith(expect.objectContaining({
      data: { status: 'FAILED', errorMessage: 'REMINDER_EXPIRED', memberResult: 'EXPIRED', providerNextAttemptAt: null }
    }));
    platformPublish.updateMany.mockResolvedValueOnce({ count: 0 });
    expect(await reminder.finish({ postId: 'p1', platform: 'INSTAGRAM_REELS', result: 'NOT_POSTED', at: later })).toBe(false);
  });

  it('settles only reminder posts whose every platform is final', async () => {
    const { $queryRaw, reminder } = createReminderStore();
    $queryRaw.mockResolvedValueOnce([{ postId: 'p1', userId: 'owner' }]);
    expect(await reminder.listSettleablePosts({ finishedSince: now, limit: 10 })).toEqual([{ postId: 'p1', userId: 'owner' }]);
    const sql = ($queryRaw.mock.calls[0]![0] as Prisma.Sql).sql;
    expect(sql).toContain(`pp."deliveryProvider" = 'REMINDER'`);
    expect(sql).toContain(`p."publishProvider" = 'REMINDER'`);
  });

  it('reads reminder fields into the platform results', async () => {
    const platformPublish = {
      findMany: vi.fn().mockResolvedValue([{
        postId: 'p1', platform: 'INSTAGRAM_REELS', status: 'PENDING', externalPostId: null, providerPostId: null,
        deliveryOutcome: null, errorMessage: null, publishedAt: null, views: 0, likes: 0,
        deliveryProvider: 'REMINDER', memberNotifiedAt: new Date(now), memberConfirmedAt: null, memberResult: null
      }, {
        postId: 'p1', platform: 'TIKTOK', status: 'PENDING', externalPostId: null, providerPostId: null,
        deliveryOutcome: null, errorMessage: null, publishedAt: null, views: 0, likes: 0, deliveryProvider: null
      }])
    };
    const repository = createPrismaPlatformPublishRepository({ prisma: { platformPublish } as never });
    const records = await repository.listForPostIds!(['p1']);
    expect(records[0]).toMatchObject({ platform: 'INSTAGRAM_REELS', reminder: { notifiedAt: now } });
    expect(records[1]).not.toHaveProperty('reminder');
  });
});
