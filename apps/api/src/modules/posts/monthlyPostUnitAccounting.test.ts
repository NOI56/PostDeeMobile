// Monthly post units (2026-12-10): a unit returned because the post never
// reached a platform counts in the month it was returned, and posts paid for
// by the free plan's welcome grant never count against a paid month.
import { Prisma } from '@prisma/client';
import { afterEach, describe, expect, it, vi } from 'vitest';

import { withPostRepositoryFixture } from '../../../test/repositoryFixtures.js';
import { createPostStore, type CreatePostWithinMonthlyLimitInput, type Platform } from './postStore.js';
import { createPrismaPostRepository } from './prismaPostRepository.js';

const nov28 = '2026-11-28T10:00:00.000Z';
const dec2 = '2026-12-02T10:00:00.000Z';
const dec3 = '2026-12-03T09:00:00.000Z';
const dec5 = '2026-12-05T00:00:00.000Z';

let sequence = 0;
const postInput = (platforms: Platform[], now: string, overrides: Partial<CreatePostWithinMonthlyLimitInput> = {}):
  CreatePostWithinMonthlyLimitInput => {
  sequence += 1;
  return { userId: 'seller', caption: `Post ${sequence}`, videoS3Key: `uploads/seller/clip-${sequence}.mp4`, platforms,
    monthlyPostUnitLimit: 3, now, ...overrides };
};
// The memory store stamps a refund with the clock.
const refundAt = async (store: ReturnType<typeof createPostStore>, time: string, postId: string, platform: Platform) => {
  vi.useFakeTimers({ toFake: ['Date'] });
  vi.setSystemTime(new Date(time));
  try {
    return await store.refundProviderPlatform!({ postId, userId: 'seller', platform });
  } finally {
    vi.useRealTimers();
  }
};
const created = async (store: ReturnType<typeof createPostStore>, input: CreatePostWithinMonthlyLimitInput) => {
  const result = await store.createWithinMonthlyLimit(input);
  if (!result.ok) throw new Error('Expected a post');
  return result.post;
};

afterEach(() => { vi.useRealTimers(); });

describe('memory store: a returned unit counts in the month it was returned', () => {
  it('gives December the unit of a November post that failed in December, and lets the member post with it', async () => {
    const store = createPostStore();
    // Scheduled on Nov 28 for Dec 3.
    const november = await created(store, postInput(['TIKTOK', 'YOUTUBE_SHORTS'], nov28, { scheduledAt: dec3 }));
    await created(store, postInput(['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'], dec2));
    await expect(store.countMonthlyPostUnits({ userId: 'seller', now: dec5 })).resolves.toBe(3);
    // December's 3 units are used up.
    await expect(store.createWithinMonthlyLimit(postInput(['TIKTOK'], dec5))).resolves.toEqual({ ok: false });

    await expect(refundAt(store, dec3, november.id, 'TIKTOK')).resolves.toBe(true);
    await expect(store.countMonthlyPostUnits({ userId: 'seller', now: dec5 })).resolves.toBe(2);
    await expect(store.createWithinMonthlyLimit(postInput(['TIKTOK'], dec5))).resolves.toMatchObject({ ok: true });
    await expect(store.createWithinMonthlyLimit(postInput(['TIKTOK'], dec5))).resolves.toEqual({ ok: false });
    // January starts fresh: nothing carries over.
    await expect(store.countMonthlyPostUnits({ userId: 'seller', now: '2027-01-02T00:00:00.000Z' })).resolves.toBe(0);
  });

  it('keeps a return in the post’s own month exactly as before', async () => {
    const store = createPostStore();
    const post = await created(store, postInput(['TIKTOK', 'YOUTUBE_SHORTS'], dec2));
    await refundAt(store, dec3, post.id, 'TIKTOK');
    await expect(store.countMonthlyPostUnits({ userId: 'seller', now: dec5 })).resolves.toBe(1);
  });

  it('returns an add-on unit first: only a later monthly unit moves to the month of return', async () => {
    const store = createPostStore({ monthlyAddonStore: { readCredits: async () => ({ postUnits: 5, aiCaptions: 0 }) } });
    // One monthly unit left in November: the second platform uses an add-on unit.
    await created(store, postInput(['INSTAGRAM_REELS', 'FACEBOOK_REELS'], '2026-11-20T00:00:00.000Z',
      { includeMonthlyAddons: true }));
    const november = await created(store, postInput(['TIKTOK', 'YOUTUBE_SHORTS'], nov28,
      { includeMonthlyAddons: true, scheduledAt: dec3 }));
    expect(november.addonPostUnits).toBe(1);
    await created(store, postInput(['TIKTOK', 'YOUTUBE_SHORTS'], dec2, { includeMonthlyAddons: true }));
    const usage = async () => ({ monthly: await store.countMonthlyPostUnits({ userId: 'seller', now: dec5 }),
      addon: await store.countAddonPostUnits({ userId: 'seller' }) });
    await expect(usage()).resolves.toEqual({ monthly: 2, addon: 1 });

    await refundAt(store, dec3, november.id, 'TIKTOK');
    await expect(usage()).resolves.toEqual({ monthly: 2, addon: 0 });
    await refundAt(store, dec3, november.id, 'YOUTUBE_SHORTS');
    await expect(usage()).resolves.toEqual({ monthly: 1, addon: 0 });
  });

  it('keeps the returned unit when the post is cancelled afterwards, and drops it with the account', async () => {
    const store = createPostStore();
    const november = await created(store, postInput(['TIKTOK', 'YOUTUBE_SHORTS'], nov28, { scheduledAt: dec3 }));
    await created(store, postInput(['TIKTOK', 'YOUTUBE_SHORTS'], dec2));
    await refundAt(store, dec3, november.id, 'TIKTOK');
    await expect(store.remove({ postId: november.id, userId: 'seller' })).resolves.toBe(true);
    await expect(store.countMonthlyPostUnits({ userId: 'seller', now: dec5 })).resolves.toBe(1);
    await store.deleteAllForUser!('seller');
    await expect(store.countMonthlyPostUnits({ userId: 'seller', now: dec5 })).resolves.toBe(0);
  });

  it('leaves the welcome-grant window counting by creation time', async () => {
    const store = createPostStore();
    const quotaWindow = { start: '2026-11-20T00:00:00.000Z', end: '2026-12-20T00:00:00.000Z' };
    const november = await created(store, postInput(['TIKTOK', 'YOUTUBE_SHORTS'], nov28,
      { monthlyPostUnitLimit: 5, quotaWindow }));
    await refundAt(store, dec3, november.id, 'TIKTOK');
    await expect(store.countMonthlyPostUnits({ userId: 'seller', now: dec5, quotaWindow })).resolves.toBe(1);
  });
});

describe('memory store: welcome-grant posts never count against a paid month', () => {
  it('gives a member who used the welcome credits and then bought a plan the whole month', async () => {
    const store = createPostStore();
    const quotaWindow = { start: '2026-12-01T00:00:00.000Z', end: '2026-12-31T00:00:00.000Z' };
    const welcome = await created(store, postInput(['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'], '2026-12-03T00:00:00.000Z',
      { monthlyPostUnitLimit: 5, quotaWindow }));
    await created(store, postInput(['TIKTOK', 'YOUTUBE_SHORTS'], '2026-12-03T01:00:00.000Z', { monthlyPostUnitLimit: 5, quotaWindow }));
    // Bought Starter on Dec 4: the paid month starts at zero.
    await expect(store.countMonthlyPostUnits({ userId: 'seller', now: '2026-12-04T00:00:00.000Z' })).resolves.toBe(0);
    await created(store, postInput(['TIKTOK', 'YOUTUBE_SHORTS'], '2026-12-04T01:00:00.000Z'));
    await expect(store.countMonthlyPostUnits({ userId: 'seller', now: '2026-12-04T02:00:00.000Z' })).resolves.toBe(2);
    // A paid limit of 3 still has one unit left.
    await expect(store.createWithinMonthlyLimit(postInput(['TIKTOK'], '2026-12-04T03:00:00.000Z'))).resolves.toMatchObject({ ok: true });
    await expect(store.createWithinMonthlyLimit(postInput(['TIKTOK'], '2026-12-04T03:00:00.000Z'))).resolves.toEqual({ ok: false });
    // The window still counts every post created inside it, as before.
    await expect(store.countMonthlyPostUnits({ userId: 'seller', now: '2026-12-04T04:00:00.000Z', quotaWindow })).resolves.toBe(8);
    // A failed welcome post returns its unit to the window only.
    await refundAt(store, '2026-12-04T05:00:00.000Z', welcome.id, 'TIKTOK');
    await expect(store.countMonthlyPostUnits({ userId: 'seller', now: '2026-12-04T06:00:00.000Z', quotaWindow })).resolves.toBe(7);
    await expect(store.countMonthlyPostUnits({ userId: 'seller', now: '2026-12-04T06:00:00.000Z' })).resolves.toBe(3);
    // The next month is unchanged.
    await expect(store.countMonthlyPostUnits({ userId: 'seller', now: '2027-01-04T00:00:00.000Z' })).resolves.toBe(0);
  });
});

describe('Prisma store: returned units and welcome-grant posts', () => {
  const monthRows = [
    { createdAt: new Date(dec2), selectedPlatforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'], addonPostUnits: 0,
      refundedPlatforms: [] }
  ];

  it('records a monthly unit return in the same statement as the refund, never an add-on or welcome one', async () => {
    const $queryRaw = vi.fn().mockResolvedValueOnce([{ id: 'post-1' }]);
    const prisma = withPostRepositoryFixture({ post: {}, $queryRaw,
      $transaction: vi.fn(async (operation: (client: unknown) => Promise<unknown>) => operation({ $queryRaw })) });
    const repository = createPrismaPostRepository({ prisma });
    await expect(repository.refundProviderPlatform!({ postId: 'post-1', userId: 'seller', platform: 'TIKTOK' })).resolves.toBe(true);
    expect($queryRaw).toHaveBeenCalledTimes(1);
    const sql = $queryRaw.mock.calls[0]![0] as Prisma.Sql;
    expect(sql.sql).toContain('INSERT INTO "MonthlyPostUnitReturn"');
    expect(sql.sql).toContain('"addonUnitsBefore" = 0');
    expect(sql.sql).toContain('NOT "freeWelcomeBefore"');
    expect(sql.sql).toContain("timezone('UTC', now())");
    expect(sql.sql).not.toContain('updatedAt');
    expect(sql.values).toEqual(expect.arrayContaining(['post-1', 'seller', 'TIKTOK']));
  });

  it('takes units returned this month by older posts off the month, never off a welcome window', async () => {
    const findMany = vi.fn().mockResolvedValue(monthRows);
    const $queryRaw = vi.fn().mockResolvedValue([{ returned: 1 }]);
    const repository = createPrismaPostRepository({ prisma: withPostRepositoryFixture({ post: { findMany }, $queryRaw }) });
    await expect(repository.countMonthlyPostUnits({ userId: 'seller', now: dec5 })).resolves.toBe(2);
    expect(findMany).toHaveBeenCalledWith({
      where: { userId: 'seller', createdAt: { gte: new Date('2026-12-01T00:00:00.000Z'), lt: new Date('2027-01-01T00:00:00.000Z') }, unitFree: false,
        freeWelcome: false },
      select: { createdAt: true, selectedPlatforms: true, addonPostUnits: true, refundedPlatforms: true }
    });
    const sql = $queryRaw.mock.calls[0]![0] as Prisma.Sql;
    expect(sql.sql).toContain('FROM "MonthlyPostUnitReturn"');
    expect(sql.sql).toContain('"postCreatedAt" <');
    expect(sql.values).toEqual(['seller', '2026-12-01T00:00:00.000Z', '2027-01-01T00:00:00.000Z', '2026-12-01T00:00:00.000Z']);

    // Legacy refunds have no return row: the count is today's.
    $queryRaw.mockResolvedValue([{ returned: 0 }]);
    await expect(repository.countMonthlyPostUnits({ userId: 'seller', now: dec5 })).resolves.toBe(3);
    // More returns than units used: never below zero.
    $queryRaw.mockResolvedValue([{ returned: 7 }]);
    await expect(repository.countMonthlyPostUnits({ userId: 'seller', now: dec5 })).resolves.toBe(0);

    $queryRaw.mockClear();
    const quotaWindow = { start: '2026-11-20T00:00:00.000Z', end: '2026-12-20T00:00:00.000Z' };
    await expect(repository.countMonthlyPostUnits({ userId: 'seller', now: dec5, quotaWindow })).resolves.toBe(3);
    expect($queryRaw).not.toHaveBeenCalled();
    expect(findMany).toHaveBeenLastCalledWith(expect.objectContaining({
      where: { userId: 'seller', createdAt: { gte: new Date(quotaWindow.start), lt: new Date(quotaWindow.end) }, unitFree: false }
    }));
  });

  it('lets the member post with a returned unit and marks posts made with the welcome grant', async () => {
    const transactionPost = {
      findFirst: vi.fn().mockResolvedValue(null),
      findMany: vi.fn().mockResolvedValue(monthRows),
      create: vi.fn().mockImplementation(async ({ data }: { data: { selectedPlatforms: Platform[] } }) => ({
        id: 'post-new', userId: 'seller', caption: 'c', videoS3Key: 'uploads/seller/new.mp4',
        selectedPlatforms: data.selectedPlatforms, scheduledAt: null, status: 'QUEUED' as const, publishedAt: null,
        createdAt: new Date(dec5) }))
    };
    let returned = 0;
    const $queryRaw = vi.fn().mockImplementation(async (query: Prisma.Sql) =>
      query.sql.includes('MonthlyPostUnitReturn') ? [{ returned }] : []);
    const prisma = withPostRepositoryFixture({ post: transactionPost, $queryRaw,
      $transaction: vi.fn(async (operation: (client: unknown) => Promise<unknown>) => operation({ post: transactionPost, $queryRaw })) });
    const repository = createPrismaPostRepository({ prisma });
    const input = { userId: 'seller', caption: 'c', videoS3Key: 'uploads/seller/new.mp4', platforms: ['TIKTOK'] as Platform[],
      monthlyPostUnitLimit: 3, now: dec5 };

    await expect(repository.createWithinMonthlyLimit(input)).resolves.toEqual({ ok: false });
    returned = 1;
    await expect(repository.createWithinMonthlyLimit(input)).resolves.toMatchObject({ ok: true, created: true });
    expect(transactionPost.create.mock.calls[0]![0].data).not.toHaveProperty('freeWelcome');

    const quotaWindow = { start: '2026-12-01T00:00:00.000Z', end: '2026-12-31T00:00:00.000Z' };
    transactionPost.findMany.mockResolvedValue([]);
    await expect(repository.createWithinMonthlyLimit({ ...input, monthlyPostUnitLimit: 5, quotaWindow }))
      .resolves.toMatchObject({ ok: true, created: true });
    expect(transactionPost.create.mock.calls[1]![0].data).toMatchObject({ freeWelcome: true });
  });
});
