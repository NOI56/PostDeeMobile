import { randomUUID } from 'node:crypto';
import { PrismaClient } from '@prisma/client';
import { afterAll, describe, expect, it } from 'vitest';

import { createPrismaPostStatsRepository, type PrismaPostStatsClient } from './prismaPostStatsRepository.js';

// Synthetic local fixtures only. Refuse app databases and external hosts.
const databaseUrl = process.env.POSTDEE_POSTPROXY_DB_TEST_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.protocol !== 'postgresql:' || url.hostname !== '127.0.0.1' || url.port !== '55483' ||
      url.pathname !== '/postdee_postproxy_test') {
    throw new Error('Post stats DB tests require the dedicated loopback fixture on port 55483');
  }
}

const hourMs = 60 * 60_000;

// Post stats (POST_STATS_SYNC) against real PostgreSQL: the due listing, the
// day rows, owner scope, and the cascade when a post or an account goes.
describe.skipIf(!databaseUrl).sequential('post stats on real PostgreSQL', () => {
  const prisma = new PrismaClient({
    datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55483/postdee_postproxy_test' } }
  });
  const store = createPrismaPostStatsRepository({ prisma: prisma as unknown as PrismaPostStatsClient });
  const userIds: string[] = [];
  const now = new Date();

  const member = async () => {
    const userId = `post-stats-fixture-${randomUUID()}`;
    userIds.push(userId);
    await prisma.user.create({ data: { id: userId, firebaseUid: userId, email: `${userId}@example.test` } });
    return userId;
  };
  const publishedRow = async (userId: string, overrides: {
    deliveryProvider?: string; publishProvider?: string; accountSet?: number; thumbnailS3Key?: string;
  } = {}) => {
    const post = await prisma.post.create({ data: {
      userId, caption: 'Stats fixture', videoS3Key: `uploads/${userId}/v.mp4`, selectedPlatforms: ['TIKTOK'],
      status: 'PUBLISHED', publishProvider: overrides.publishProvider ?? 'POSTPROXY',
      ...(overrides.accountSet !== undefined ? { accountSet: overrides.accountSet } : {}),
      ...(overrides.thumbnailS3Key ? { thumbnailS3Key: overrides.thumbnailS3Key } : {})
    } });
    return prisma.platformPublish.create({ data: {
      postId: post.id, platform: 'TIKTOK', status: 'PUBLISHED', providerPostId: `pp-${randomUUID()}`,
      publishedAt: new Date(now.getTime() - 3 * hourMs),
      ...(overrides.deliveryProvider ? { deliveryProvider: overrides.deliveryProvider } : {})
    } });
  };

  afterAll(async () => {
    await prisma.user.deleteMany({ where: { id: { in: userIds } } });
    await prisma.managedUploadOwner.deleteMany({ where: { ownerId: { in: userIds } } });
    await prisma.$disconnect();
  });

  it('lists due counted rows, records day rows and reads them for the owner only', async () => {
    const userId = await member();
    const other = await member();
    const counted = await publishedRow(userId, { accountSet: 2, thumbnailS3Key: `uploads/${userId}/post-thumbnail/still.jpg` });
    const direct = await publishedRow(userId, { deliveryProvider: 'TIKTOK' });
    const postPeer = await publishedRow(userId, { publishProvider: 'POSTPEER' });
    const foreign = await publishedRow(other);

    const due = (await store.listDueRows({ now: now.toISOString(), limit: 10_000 })).map((row) => row.id);
    expect(due).toContain(counted.id);
    expect(due).toContain(foreign.id);
    expect(due).not.toContain(direct.id);
    expect(due).not.toContain(postPeer.id);

    const today = now.toISOString().slice(0, 10);
    await expect(store.recordStats({
      id: counted.id, checkedAt: now.toISOString(),
      latest: { totals: { views: 50, likes: 5, comments: 1, shares: 2 }, recordedAt: now.toISOString() },
      days: [{ day: today, totals: { views: 50, likes: 5, comments: 1, shares: 2 } }]
    })).resolves.toBe(true);
    // The same day again replaces its totals.
    await store.recordStats({
      id: counted.id, checkedAt: now.toISOString(),
      latest: { totals: { views: 60, likes: 6, comments: 1, shares: 2 }, recordedAt: now.toISOString() },
      days: [{ day: today, totals: { views: 60, likes: 6, comments: 1, shares: 2 } }]
    });

    expect(await store.listDayRows({ userId, fromDay: today, toDay: today })).toEqual([
      { platformPublishId: counted.id, postId: counted.postId, platform: 'TIKTOK', accountSet: 2, day: today,
        totals: { views: 60, likes: 6, comments: 1, shares: 2 } }
    ]);
    expect(await store.listPostInfo({ userId, postIds: [counted.postId] })).toEqual([
      expect.objectContaining({ postId: counted.postId, accountSet: 2, thumbnailS3Key: `uploads/${userId}/post-thumbnail/still.jpg` })
    ]);
    expect(await store.listDayRows({ userId: other, fromDay: today, toDay: today })).toEqual([]);
    expect(await store.readLatestUpdate({ userId })).toBe(now.toISOString());
    expect(await store.readPostPlatformStats({ userId: other, postId: counted.postId })).toEqual([]);
    expect((await store.listDueRows({ now: now.toISOString(), limit: 10_000 })).map((row) => row.id)).not.toContain(counted.id);
  });

  it('removes day rows with the post and with the account (cascade)', async () => {
    const userId = await member();
    const first = await publishedRow(userId);
    const second = await publishedRow(userId);
    const today = now.toISOString().slice(0, 10);
    for (const row of [first, second]) {
      await store.recordStats({
        id: row.id, checkedAt: now.toISOString(),
        latest: { totals: { views: 1, likes: 0, comments: 0, shares: 0 }, recordedAt: now.toISOString() },
        days: [{ day: today, totals: { views: 1, likes: 0, comments: 0, shares: 0 } }]
      });
    }
    await prisma.post.delete({ where: { id: first.postId } });
    expect(await prisma.platformPublishStatsDay.count({ where: { platformPublishId: first.id } })).toBe(0);
    await expect(store.recordStats({
      id: first.id, checkedAt: now.toISOString(),
      latest: { totals: { views: 2, likes: 0, comments: 0, shares: 0 }, recordedAt: now.toISOString() },
      days: [{ day: today, totals: { views: 2, likes: 0, comments: 0, shares: 0 } }]
    })).resolves.toBe(false);

    await prisma.user.delete({ where: { id: userId } });
    expect(await prisma.platformPublishStatsDay.count({ where: { platformPublishId: second.id } })).toBe(0);
  });
});
