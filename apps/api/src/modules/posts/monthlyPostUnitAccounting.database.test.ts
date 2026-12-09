import { randomUUID } from 'node:crypto';
import { PrismaClient } from '@prisma/client';
import { afterAll, describe, expect, it } from 'vitest';

import type { Platform } from './postStore.js';
import { createPrismaPostRepository, type PrismaPostClient } from './prismaPostRepository.js';
import { readUtcMonthBounds } from './postUsage.js';

// Synthetic local fixtures only. Refuse app databases and external hosts.
// Shares the PostProxy publishing fixture: refunds come from publishing.
const databaseUrl = process.env.POSTDEE_POSTPROXY_DB_TEST_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.protocol !== 'postgresql:' || url.hostname !== '127.0.0.1' || url.port !== '55483' ||
      url.pathname !== '/postdee_postproxy_test') {
    throw new Error('Monthly post unit DB tests require the dedicated loopback fixture on port 55483');
  }
}

// Monthly post units on real PostgreSQL (2026-12-10): the refund statement
// records a monthly unit with the database's time, the monthly count takes a
// unit an older post returned this month off this month, and welcome-grant
// posts never count against a paid month.
describe.skipIf(!databaseUrl).sequential('monthly post units on real PostgreSQL', () => {
  const prisma = new PrismaClient({
    datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55483/postdee_postproxy_test' } }
  });
  const posts = createPrismaPostRepository({ prisma: prisma as unknown as PrismaPostClient });
  const userIds: string[] = [];
  const nowIso = () => new Date().toISOString();
  // A time inside the previous UTC month.
  const lastMonth = () => new Date(readUtcMonthBounds(new Date()).start.getTime() - 5 * 24 * 60 * 60 * 1000);

  const member = async () => {
    const userId = `unit-return-${randomUUID()}`;
    userIds.push(userId);
    await prisma.user.create({ data: { id: userId, firebaseUid: userId, email: `${userId}@example.test` } });
    return userId;
  };
  const createPost = async (userId: string, platforms: Platform[], options: {
    createdAt?: Date; quotaWindow?: { start: string; end: string }; addonPostUnits?: number;
  } = {}) => {
    const result = await posts.createWithinMonthlyLimit({ userId, caption: 'Unit fixture',
      videoS3Key: `uploads/${userId}/${randomUUID()}/clip.mp4`, platforms, monthlyPostUnitLimit: 50,
      ...(options.quotaWindow ? { quotaWindow: options.quotaWindow } : {}), now: nowIso() });
    if (!result.ok) throw new Error('Expected a post');
    if (options.createdAt || options.addonPostUnits) {
      await prisma.post.update({ where: { id: result.post.id }, data: {
        ...(options.createdAt ? { createdAt: options.createdAt } : {}),
        ...(options.addonPostUnits ? { addonPostUnits: options.addonPostUnits } : {})
      } });
    }
    return result.post.id;
  };
  const used = (userId: string, quotaWindow?: { start: string; end: string }) =>
    posts.countMonthlyPostUnits({ userId, now: nowIso(), ...(quotaWindow ? { quotaWindow } : {}) });
  const returns = (userId: string) => prisma.monthlyPostUnitReturn.findMany({ where: { userId }, orderBy: { returnedAt: 'asc' } });

  afterAll(async () => {
    await prisma.user.deleteMany({ where: { id: { in: userIds } } });
    await prisma.managedUploadOwner.deleteMany({ where: { ownerId: { in: userIds } } });
    await prisma.$disconnect();
  });

  it('gives this month the unit of a last-month post that failed now, and keeps it after a cancel', async () => {
    const userId = await member();
    const createdAt = lastMonth();
    const older = await createPost(userId, ['TIKTOK', 'YOUTUBE_SHORTS'], { createdAt });
    await createPost(userId, ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS']);
    await expect(used(userId)).resolves.toBe(3);

    await expect(posts.refundProviderPlatform!({ postId: older, userId, platform: 'TIKTOK' })).resolves.toBe(true);
    await expect(posts.refundProviderPlatform!({ postId: older, userId, platform: 'TIKTOK' })).resolves.toBe(false);
    const rows = await returns(userId);
    expect(rows).toHaveLength(1);
    expect(rows[0]).toMatchObject({ postId: older, platform: 'TIKTOK', postCreatedAt: createdAt });
    expect(Math.abs(rows[0]!.returnedAt.getTime() - Date.now())).toBeLessThan(60_000);
    await expect(used(userId)).resolves.toBe(2);

    await expect(posts.remove({ postId: older, userId })).resolves.toBe(true);
    await expect(used(userId)).resolves.toBe(2);
  });

  it('returns a same-month unit as before and records nothing for an add-on unit', async () => {
    const userId = await member();
    const current = await createPost(userId, ['TIKTOK', 'YOUTUBE_SHORTS']);
    await posts.refundProviderPlatform!({ postId: current, userId, platform: 'TIKTOK' });
    await expect(used(userId)).resolves.toBe(1);

    const withAddon = await createPost(userId, ['TIKTOK', 'YOUTUBE_SHORTS'], { createdAt: lastMonth(), addonPostUnits: 1 });
    await posts.refundProviderPlatform!({ postId: withAddon, userId, platform: 'TIKTOK' });
    expect(await prisma.post.findUniqueOrThrow({ where: { id: withAddon } })).toMatchObject({ addonPostUnits: 0 });
    // Only the same-month return was recorded; it never counts twice.
    expect((await returns(userId)).map((row) => row.postId)).toEqual([current]);
    await expect(used(userId)).resolves.toBe(1);
    await posts.refundProviderPlatform!({ postId: withAddon, userId, platform: 'YOUTUBE_SHORTS' });
    await expect(used(userId)).resolves.toBe(0);
  });

  it('marks welcome-grant posts and never counts them, or their returns, against a paid month', async () => {
    const userId = await member();
    const { start } = readUtcMonthBounds(new Date());
    const quotaWindow = { start: start.toISOString(), end: new Date(Date.now() + 24 * 60 * 60 * 1000).toISOString() };
    const welcome = await createPost(userId, ['TIKTOK', 'YOUTUBE_SHORTS'], { quotaWindow });
    expect(await prisma.post.findUniqueOrThrow({ where: { id: welcome } })).toMatchObject({ freeWelcome: true });
    await createPost(userId, ['TIKTOK']);
    await expect(used(userId)).resolves.toBe(1);
    await expect(used(userId, quotaWindow)).resolves.toBe(3);
    await posts.refundProviderPlatform!({ postId: welcome, userId, platform: 'TIKTOK' });
    await expect(returns(userId)).resolves.toEqual([]);
    await expect(used(userId, quotaWindow)).resolves.toBe(2);
    await expect(used(userId)).resolves.toBe(1);
  });

  it('removes the returns with the account', async () => {
    const userId = await member();
    const older = await createPost(userId, ['TIKTOK'], { createdAt: lastMonth() });
    await posts.refundProviderPlatform!({ postId: older, userId, platform: 'TIKTOK' });
    expect(await returns(userId)).toHaveLength(1);
    await prisma.user.delete({ where: { id: userId } });
    await expect(returns(userId)).resolves.toEqual([]);
  });
});
