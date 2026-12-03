import { randomUUID } from 'node:crypto';
import { Prisma, PrismaClient } from '@prisma/client';
import { afterAll, describe, expect, it } from 'vitest';
import { createPrismaCapacityAlertSource, createPrismaCapacityAlertStore } from './capacityAlertSource.js';
import { capacityPlatforms, type CapacityMeasures } from './capacityAlerts.js';

// This opt-in suite owns synthetic fixtures only. Never accept an app/staging database.
const databaseUrl = process.env.POSTDEE_CAPACITY_TEST_DATABASE_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.protocol !== 'postgresql:' || url.hostname !== '127.0.0.1' ||
      url.port !== '55491' || url.pathname !== '/postdee_capacity_test') {
    throw new Error('Capacity DB tests require the dedicated loopback fixture database on port 55491');
  }
}

type Platform = 'TIKTOK' | 'YOUTUBE_SHORTS' | 'INSTAGRAM_REELS' | 'FACEBOOK_REELS' | 'THREADS' | 'SHOPEE_VIDEO';
const t = (iso: string) => new Date(iso);
const minus = (a: CapacityMeasures, b: CapacityMeasures) => ({
  freeDeliveriesThisMonth: a.freeDeliveriesThisMonth - b.freeDeliveriesThisMonth,
  platforms: Object.fromEntries(capacityPlatforms.map(p => [p, {
    published: a.platforms[p].published - b.platforms[p].published, failed: a.platforms[p].failed - b.platforms[p].failed,
    paid: a.platforms[p].paid - b.platforms[p].paid, free: a.platforms[p].free - b.platforms[p].free,
    limitFailures: a.platforms[p].limitFailures - b.platforms[p].limitFailures
  }]))
});

describe.skipIf(!databaseUrl).sequential('capacity alert numbers and pushes on isolated PostgreSQL', () => {
  const prisma = new PrismaClient({ datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55491/postdee_capacity_test' } } });
  const prefix = `capacity-alerts-${randomUUID()}`;
  const userId = `${prefix}-user`;
  const checkIds = [`${prefix}:posts`, `${prefix}:failures`];
  const now = t('2026-12-04T12:00:00.000Z');
  let posts = 0;
  const delivery = async (provider: string | null, platform: Platform,
    row: { status: 'PUBLISHED' | 'FAILED' | 'PENDING'; publishedAt?: Date | null; updatedAt: Date; errorMessage?: string; providerLastError?: string }) => {
    posts += 1;
    const post = await prisma.post.create({ data: { userId, caption: 'fixture', videoS3Key: `${prefix}/video-${posts}.mp4`, selectedPlatforms: [platform], status: 'PUBLISHED',
      ...(provider ? { publishProvider: provider } : {}) } });
    const created = await prisma.platformPublish.create({ data: { postId: post.id, platform, status: row.status,
      publishedAt: row.publishedAt ?? null, errorMessage: row.errorMessage ?? null, providerLastError: row.providerLastError ?? null } });
    // updatedAt is written by Prisma on every change; the fixture sets it
    // directly, as UTC like Prisma writes it (the column has no zone).
    await prisma.$executeRaw(Prisma.sql`UPDATE "PlatformPublish" SET "updatedAt" = timezone('UTC', ${row.updatedAt}::timestamptz)
      WHERE id = ${created.id}`);
  };

  afterAll(async () => {
    try {
      await prisma.user.deleteMany({ where: { id: userId } });
      await prisma.adminCapacityAlert.deleteMany({ where: { checkId: { in: checkIds } } });
    } finally { await prisma.$disconnect(); }
  });

  it('counts finished deliveries like the health page, split by the post\'s publishing provider', async () => {
    const source = createPrismaCapacityAlertSource(prisma);
    const before = await source.read(now);
    await prisma.user.create({ data: { id: userId, firebaseUid: userId, email: `${prefix}@example.test`, createdAt: t('2026-11-01T00:00:00.000Z') } });
    const hour = 60 * 60_000;
    const ago = (ms: number) => new Date(now.getTime() - ms);
    // YouTube: paid published, free published (publishedAt and its updatedAt fallback), paid failed on a quota.
    await delivery('POSTPROXY', 'YOUTUBE_SHORTS', { status: 'PUBLISHED', publishedAt: ago(hour), updatedAt: ago(hour) });
    await delivery(null, 'YOUTUBE_SHORTS', { status: 'PUBLISHED', publishedAt: ago(2 * hour), updatedAt: ago(hour) });
    await delivery('POSTPEER', 'YOUTUBE_SHORTS', { status: 'PUBLISHED', publishedAt: null, updatedAt: ago(3 * hour) });
    await delivery('POSTPROXY', 'YOUTUBE_SHORTS', { status: 'FAILED', updatedAt: ago(hour), providerLastError: 'platform | quotaExceeded' });
    // Published 30 hours ago but updated since (a stats read): counted by publishedAt, so outside 24 hours.
    await delivery('POSTPROXY', 'YOUTUBE_SHORTS', { status: 'PUBLISHED', publishedAt: ago(30 * hour), updatedAt: ago(hour) });
    // TikTok: another provider counts only in the all-provider numbers; a free failure 25 hours ago counts for the month only.
    await delivery('OTHER', 'TIKTOK', { status: 'PUBLISHED', publishedAt: ago(hour), updatedAt: ago(hour) });
    await delivery(null, 'TIKTOK', { status: 'FAILED', updatedAt: ago(25 * hour), providerLastError: 'rate_limited 429' });
    // Instagram: a free failure on a rate limit, inside 24 hours.
    await delivery(null, 'INSTAGRAM_REELS', { status: 'FAILED', updatedAt: ago(2 * hour),
      errorMessage: 'Publishing to this platform failed. Please try again later.', providerLastError: 'rate_limited 429 | slow down' });
    // Facebook: the SQL first pass sees "limit", the matcher does not.
    await delivery('POSTPROXY', 'FACEBOOK_REELS', { status: 'FAILED', updatedAt: ago(hour), providerLastError: 'platform | unlimited plan required' });
    // Not counted: last month, after now, still waiting, and a future platform.
    await delivery(null, 'THREADS', { status: 'PUBLISHED', publishedAt: t('2026-11-30T23:59:59.000Z'), updatedAt: ago(hour) });
    await delivery('POSTPROXY', 'THREADS', { status: 'PUBLISHED', publishedAt: new Date(now.getTime() + hour), updatedAt: now });
    await delivery(null, 'THREADS', { status: 'PENDING', updatedAt: ago(hour) });
    await delivery(null, 'SHOPEE_VIDEO', { status: 'PUBLISHED', publishedAt: ago(hour), updatedAt: ago(hour) });
    // Free and finished on the first second of the month counts for the month.
    await delivery(null, 'THREADS', { status: 'FAILED', updatedAt: t('2026-12-01T00:00:00.000Z') });
    expect(posts).toBe(14);

    const after = await source.read(now);
    expect(minus(after, before)).toEqual({
      freeDeliveriesThisMonth: 5,
      platforms: {
        YOUTUBE_SHORTS: { published: 3, failed: 1, paid: 2, free: 2, limitFailures: 1 },
        TIKTOK: { published: 1, failed: 0, paid: 0, free: 0, limitFailures: 0 },
        INSTAGRAM_REELS: { published: 0, failed: 1, paid: 0, free: 1, limitFailures: 1 },
        FACEBOOK_REELS: { published: 0, failed: 1, paid: 1, free: 0, limitFailures: 0 },
        THREADS: { published: 0, failed: 0, paid: 0, free: 0, limitFailures: 0 }
      }
    });
  });

  it('claims each push once, even when two claims race', async () => {
    const store = createPrismaCapacityAlertStore(prisma, () => now);
    const [postsId, failuresId] = checkIds;
    const first = await Promise.all([
      store.claim({ checkId: postsId, level: 'WATCH', value: 1000, sentAt: now, previous: null }),
      store.claim({ checkId: postsId, level: 'WATCH', value: 1001, sentAt: now, previous: null })
    ]);
    expect(first.filter(Boolean)).toHaveLength(1);
    const previous = { level: 'WATCH' as const, lastSentAt: now.toISOString() };
    const later = t('2026-12-04T13:00:00.000Z');
    const second = await Promise.all([
      store.claim({ checkId: postsId, level: 'PROBLEM', value: 3000, sentAt: later, previous }),
      store.claim({ checkId: postsId, level: 'PROBLEM', value: 3000, sentAt: later, previous })
    ]);
    expect(second.filter(Boolean)).toHaveLength(1);
    await store.claim({ checkId: failuresId, level: 'PROBLEM', value: 5_000_000_000, sentAt: later, previous: null });
    const rows = (await store.list()).filter(row => checkIds.includes(row.checkId));
    expect(rows).toEqual([
      { checkId: failuresId, level: 'PROBLEM', value: 2_147_483_647, lastSentAt: later.toISOString(), updatedAt: now.toISOString() },
      { checkId: postsId, level: 'PROBLEM', value: 3000, lastSentAt: later.toISOString(), updatedAt: now.toISOString() }
    ].sort((a, b) => a.checkId.localeCompare(b.checkId)));
    // The table refuses any other level.
    await expect(prisma.adminCapacityAlert.create({ data: { checkId: `${prefix}:bad`, level: 'OK', value: 0, lastSentAt: now, updatedAt: now } }))
      .rejects.toThrow();
  });
});
