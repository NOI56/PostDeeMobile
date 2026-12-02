import { describe, expect, it, vi } from 'vitest';

import { canViewPostStats } from '../subscriptions/subscriptionEntitlements.js';
import { createPrismaPostStatsRepository, type PrismaPostStatsClient } from './prismaPostStatsRepository.js';

const hourMs = 60 * 60 * 1000;
const dayMs = 24 * hourMs;
const now = '2026-12-01T12:00:00.000Z';
const at = (ms: number) => new Date(Date.parse(now) - ms);

const client = () => {
  const tx = {
    platformPublish: { updateMany: vi.fn(async () => ({ count: 1 })) },
    platformPublishStatsDay: { upsert: vi.fn(async () => ({})) }
  };
  const prisma = {
    platformPublish: {
      findMany: vi.fn(async (): Promise<unknown[]> => []),
      updateMany: vi.fn(async () => ({ count: 0 })),
      findFirst: vi.fn(async (): Promise<unknown> => null)
    },
    platformPublishStatsDay: { findMany: vi.fn(async (): Promise<unknown[]> => []) },
    post: { findMany: vi.fn(async (): Promise<unknown[]> => []) },
    $transaction: vi.fn(async (run: (transaction: typeof tx) => Promise<unknown>) => run(tx))
  };
  return { prisma, tx, store: createPrismaPostStatsRepository({ prisma: prisma as unknown as PrismaPostStatsClient }) };
};

describe('Prisma post stats repository', () => {
  it('lists only counted PostProxy rows, due by the rhythm, never TikTok direct rows', async () => {
    const { prisma, store } = client();
    prisma.platformPublish.findMany.mockResolvedValueOnce([
      { id: 'r1', postId: 'p1', platform: 'TIKTOK', providerPostId: 'pp1', publishedAt: at(3 * hourMs), statsUpdatedAt: null, post: { userId: 'u1' } },
      { id: 'r2', postId: 'p2', platform: 'YOUTUBE_SHORTS', providerPostId: null, publishedAt: at(3 * hourMs), statsUpdatedAt: null, post: { userId: 'u1' } }
    ]);
    await expect(store.listDueRows({ now, limit: 1000 })).resolves.toEqual([
      { id: 'r1', postId: 'p1', userId: 'u1', platform: 'TIKTOK', providerPostId: 'pp1', publishedAt: at(3 * hourMs).toISOString() }
    ]);
    const [args] = prisma.platformPublish.findMany.mock.calls[0] as unknown as [Record<string, any>];
    expect(args.where).toMatchObject({
      status: 'PUBLISHED', providerPostId: { not: null }, deliveryProvider: null,
      post: { publishProvider: 'POSTPROXY' },
      publishedAt: { gt: at(30 * dayMs), lte: at(hourMs) }
    });
    const slack = 10 * 60_000;
    expect(args.where.OR).toEqual([
      { statsCheckedAt: null },
      { publishedAt: { gt: at(48 * hourMs) }, statsCheckedAt: { lte: at(2 * hourMs - slack) } },
      { publishedAt: { lte: at(48 * hourMs), gt: at(7 * dayMs) }, statsCheckedAt: { lte: at(6 * hourMs - slack) } },
      { publishedAt: { lte: at(7 * dayMs) }, statsCheckedAt: { lte: at(dayMs - slack) } }
    ]);
    expect(args.orderBy[0]).toEqual({ statsCheckedAt: { sort: 'asc', nulls: 'first' } });
    expect(args.take).toBe(1000);
  });

  it('writes the totals and upserts each UTC day in one transaction; false when the row is gone', async () => {
    const { tx, store } = client();
    const latest = { totals: { views: 9, likes: 2, comments: 1, shares: 0 }, recordedAt: '2026-12-01T11:00:00.000Z' };
    await expect(store.recordStats({
      id: 'r1', checkedAt: now, latest,
      days: [{ day: '2026-11-30', totals: { views: 4, likes: 1, comments: 0, shares: 0 } }, { day: '2026-12-01', totals: latest.totals }]
    })).resolves.toBe(true);
    expect(tx.platformPublish.updateMany).toHaveBeenCalledWith({
      where: { id: 'r1' },
      data: { views: 9, likes: 2, comments: 1, shares: 0, statsUpdatedAt: new Date(latest.recordedAt), statsCheckedAt: new Date(now) }
    });
    expect(tx.platformPublishStatsDay.upsert).toHaveBeenNthCalledWith(1, {
      where: { platformPublishId_day: { platformPublishId: 'r1', day: new Date('2026-11-30T00:00:00.000Z') } },
      create: { platformPublishId: 'r1', day: new Date('2026-11-30T00:00:00.000Z'), views: 4, likes: 1, comments: 0, shares: 0 },
      update: { views: 4, likes: 1, comments: 0, shares: 0 }
    });

    tx.platformPublish.updateMany.mockResolvedValueOnce({ count: 0 });
    tx.platformPublishStatsDay.upsert.mockClear();
    await expect(store.recordStats({ id: 'gone', checkedAt: now, latest, days: [{ day: '2026-12-01', totals: latest.totals }] }))
      .resolves.toBe(false);
    expect(tx.platformPublishStatsDay.upsert).not.toHaveBeenCalled();
  });

  it('scopes every member read to the owner', async () => {
    const { prisma, store } = client();
    prisma.platformPublishStatsDay.findMany.mockResolvedValueOnce([{
      platformPublishId: 'r1', day: new Date('2026-12-01T00:00:00.000Z'), views: 3, likes: 0, comments: 0, shares: 0,
      platformPublish: { postId: 'p1', platform: 'TIKTOK', post: { accountSet: null } }
    }, {
      platformPublishId: 'r2', day: new Date('2026-12-01T00:00:00.000Z'), views: 5, likes: 1, comments: 0, shares: 0,
      platformPublish: { postId: 'p2', platform: 'YOUTUBE_SHORTS', post: { accountSet: 2 } }
    }]);
    await expect(store.listDayRows({ userId: 'u1', fromDay: '2026-10-20', toDay: '2026-12-01' })).resolves.toEqual([
      { platformPublishId: 'r1', postId: 'p1', platform: 'TIKTOK', day: '2026-12-01', totals: { views: 3, likes: 0, comments: 0, shares: 0 } },
      {
        platformPublishId: 'r2', postId: 'p2', platform: 'YOUTUBE_SHORTS', accountSet: 2, day: '2026-12-01',
        totals: { views: 5, likes: 1, comments: 0, shares: 0 }
      }
    ]);
    const dayArgs = (prisma.platformPublishStatsDay.findMany.mock.calls[0] as unknown as [Record<string, any>])[0];
    expect(dayArgs.where).toEqual({
      day: { gte: new Date('2026-10-20T00:00:00.000Z'), lte: new Date('2026-12-01T00:00:00.000Z') },
      platformPublish: { post: { userId: 'u1' } }
    });
    expect(dayArgs.select.platformPublish).toEqual({
      select: { postId: true, platform: true, post: { select: { accountSet: true } } }
    });

    await store.readLatestUpdate({ userId: 'u1' });
    expect((prisma.platformPublish.findFirst.mock.calls[0] as unknown as [Record<string, any>])[0].where)
      .toEqual({ statsUpdatedAt: { not: null }, post: { userId: 'u1' } });

    prisma.post.findMany.mockResolvedValueOnce([
      { id: 'p1', caption: 'c', publishedAt: null, accountSet: null, thumbnailS3Key: null, platformPublishes: [{ publishedAt: new Date('2026-11-30T02:00:00Z') }, { publishedAt: new Date('2026-11-30T01:00:00Z') }] },
      { id: 'p2', caption: 'd', publishedAt: new Date('2026-11-29T00:00:00Z'), accountSet: 3, thumbnailS3Key: 'uploads/u1/post-thumbnail/p2.jpg', platformPublishes: [] }
    ]);
    await expect(store.listPostInfo({ userId: 'u1', postIds: ['p1', 'p2'] })).resolves.toEqual([
      { postId: 'p1', caption: 'c', publishedAt: '2026-11-30T01:00:00.000Z' },
      { postId: 'p2', caption: 'd', publishedAt: '2026-11-29T00:00:00.000Z', accountSet: 3, thumbnailS3Key: 'uploads/u1/post-thumbnail/p2.jpg' }
    ]);
    expect((prisma.post.findMany.mock.calls[0] as unknown as [Record<string, any>])[0].select)
      .toMatchObject({ accountSet: true, thumbnailS3Key: true });
    expect((prisma.post.findMany.mock.calls[0] as unknown as [Record<string, any>])[0].where).toEqual({ id: { in: ['p1', 'p2'] }, userId: 'u1' });
    await expect(store.listPostInfo({ userId: 'u1', postIds: [] })).resolves.toEqual([]);

    await store.readPostPlatformStats({ userId: 'u1', postId: 'p1' });
    expect((prisma.platformPublish.findMany.mock.calls[0] as unknown as [Record<string, any>])[0].where)
      .toEqual({ postId: 'p1', statsUpdatedAt: { not: null }, post: { userId: 'u1' } });
  });

  it('marks checks in one update and skips an empty list', async () => {
    const { prisma, store } = client();
    await store.markChecked({ ids: [], checkedAt: now });
    expect(prisma.platformPublish.updateMany).not.toHaveBeenCalled();
    await store.markChecked({ ids: ['a', 'b'], checkedAt: now });
    expect(prisma.platformPublish.updateMany).toHaveBeenCalledWith({ where: { id: { in: ['a', 'b'] } }, data: { statsCheckedAt: new Date(now) } });
  });
});

describe('post stats entitlement', () => {
  it('covers the paid plans (purchase or trial: the effective plan) and not BASIC', () => {
    expect(canViewPostStats('BASIC')).toBe(false);
    expect(canViewPostStats(undefined)).toBe(false);
    expect(canViewPostStats('STARTER')).toBe(true);
    expect(canViewPostStats('PRO')).toBe(true);
    expect(canViewPostStats('BUSINESS')).toBe(true);
  });
});
