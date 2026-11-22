import { randomUUID } from 'node:crypto';
import { PrismaClient } from '@prisma/client';
import { afterAll, describe, expect, it, vi } from 'vitest';

import {
  createPrismaPlatformPublishRepository,
  type PrismaPlatformPublishClient
} from '../platformPublishes/prismaPlatformPublishRepository.js';
import type { Platform } from '../posts/postStore.js';
import { createPrismaPostRepository, type PrismaPostClient } from '../posts/prismaPostRepository.js';
import {
  createPrismaSocialConnectionRepository,
  type PrismaSocialConnectionClient
} from '../socialConnections/prismaSocialConnectionRepository.js';
import { createPostProxyPostSync } from './postProxyPostSync.js';
import {
  createPrismaProviderWebhookEventRepository,
  type PrismaProviderWebhookEventClient
} from './prismaProviderWebhookEventRepository.js';

// Synthetic local fixtures only. Refuse app databases and external hosts.
const databaseUrl = process.env.POSTDEE_POSTPROXY_DB_TEST_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.protocol !== 'postgresql:' || url.hostname !== '127.0.0.1' || url.port !== '55483' ||
      url.pathname !== '/postdee_postproxy_test') {
    throw new Error('PostProxy publishing DB tests require the dedicated loopback fixture on port 55483');
  }
}

const minuteMs = 60_000;
const hourMs = 60 * minuteMs;

// PostProxy publishing (SOCIAL_PUBLISHER=postproxy) against real PostgreSQL:
// post creation with its outbox rows, the outbox/reconciler queries, the
// compare-and-set transitions, post finalization, removal, webhook delivery
// records and the account cascade. Reads that are global are filtered to
// this fixture's owners.
describe.skipIf(!databaseUrl).sequential('PostProxy publishing on real PostgreSQL', () => {
  const prisma = new PrismaClient({
    datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55483/postdee_postproxy_test' } }
  });
  const posts = createPrismaPostRepository({ prisma: prisma as unknown as PrismaPostClient });
  const platformPublishes = createPrismaPlatformPublishRepository({
    prisma: prisma as unknown as PrismaPlatformPublishClient
  });
  const provider = platformPublishes.provider!;
  const connections = createPrismaSocialConnectionRepository({
    prisma: prisma as unknown as PrismaSocialConnectionClient
  });
  const webhookEvents = createPrismaProviderWebhookEventRepository({
    prisma: prisma as unknown as PrismaProviderWebhookEventClient
  });
  const userIds: string[] = [];
  const deliveryIds: string[] = [];

  const member = async (prefix = 'postproxy-fixture') => {
    const userId = `${prefix}-${randomUUID()}`;
    userIds.push(userId);
    await prisma.user.create({ data: { id: userId, firebaseUid: userId, email: `${userId}@example.test` } });
    return userId;
  };

  const createPostProxyPost = async (userId: string, options: {
    platforms?: Platform[]; scheduledAt?: string; clientRequestId?: string; monthlyPostUnitLimit?: number;
    publishProvider?: 'POSTPROXY' | null; now?: string; videoS3Key?: string;
  } = {}) => posts.createWithinMonthlyLimit({
    userId,
    caption: 'PostProxy fixture',
    videoS3Key: options.videoS3Key ?? `uploads/${userId}/${randomUUID()}/clip.mp4`,
    platforms: options.platforms ?? ['TIKTOK', 'YOUTUBE_SHORTS'],
    ...(options.scheduledAt ? { scheduledAt: options.scheduledAt } : {}),
    ...(options.clientRequestId ? { clientRequestId: options.clientRequestId } : {}),
    ...(options.publishProvider === null ? {} : { publishProvider: 'POSTPROXY' as const }),
    monthlyPostUnitLimit: options.monthlyPostUnitLimit ?? 100,
    now: options.now ?? new Date().toISOString()
  });

  const postProxyPostId = async (userId: string, options: Parameters<typeof createPostProxyPost>[1] = {}) => {
    const result = await createPostProxyPost(userId, options);
    if (!result.ok) throw new Error('Fixture post was refused');
    return result.post.id;
  };

  const rowsOf = (postId: string) => prisma.platformPublish.findMany({
    where: { postId }, orderBy: { platform: 'asc' }
  });
  const rowOf = (postId: string, platform: Platform) => prisma.platformPublish.findUniqueOrThrow({
    where: { postId_platform: { postId, platform } }
  });
  const mineOnly = <T extends { postId: string }>(rows: T[], postIds: string[]) =>
    rows.filter((row) => postIds.includes(row.postId));

  afterAll(async () => {
    await prisma.providerWebhookEvent.deleteMany({ where: { deliveryId: { in: deliveryIds } } });
    await prisma.user.deleteMany({ where: { id: { in: userIds } } });
    await prisma.managedUploadOwner.deleteMany({ where: { ownerId: { in: userIds } } });
    await prisma.$disconnect();
  });

  describe('post creation', () => {
    it('writes the post as POSTPROXY with one waiting row per platform, charging the quota once', async () => {
      const userId = await member();
      const now = new Date().toISOString();
      const input = {
        platforms: ['TIKTOK', 'YOUTUBE_SHORTS'] as Platform[], clientRequestId: 'create-once', now,
        videoS3Key: `uploads/${userId}/replayed/clip.mp4`
      };

      const created = await createPostProxyPost(userId, input);
      expect(created).toMatchObject({ ok: true, created: true, post: { publishProvider: 'POSTPROXY', status: 'QUEUED' } });
      if (!created.ok) throw new Error('unreachable');
      const postId = created.post.id;

      expect(await prisma.post.findUniqueOrThrow({ where: { id: postId } })).toMatchObject({ publishProvider: 'POSTPROXY' });
      const rows = await rowsOf(postId);
      expect(rows).toHaveLength(2);
      for (const row of rows) {
        expect(row).toMatchObject({
          status: 'PENDING', providerPostId: null, providerAttempts: 0, providerGeneration: 0,
          providerAcceptedAt: null, providerLastError: null, externalPostId: null
        });
        // Due at once: the outbox hands it over on its next pass.
        expect(row.providerNextAttemptAt?.toISOString()).toBe(now);
      }
      expect(rows.map((row) => row.platform)).toEqual(['TIKTOK', 'YOUTUBE_SHORTS']);
      expect(await posts.countMonthlyPostUnits({ userId, now })).toBe(2);

      // A replay of the same request returns the stored post and adds nothing.
      const replayed = await createPostProxyPost(userId, input);
      expect(replayed).toMatchObject({ ok: true, created: false, post: { id: postId, publishProvider: 'POSTPROXY' } });
      expect(await rowsOf(postId)).toHaveLength(2);
      expect(await posts.countMonthlyPostUnits({ userId, now })).toBe(2);

      // Concurrent replays of a new request create one post with one row set.
      const concurrent = await Promise.all([1, 2, 3].map(() =>
        createPostProxyPost(userId, { ...input, clientRequestId: 'create-concurrent' })));
      expect(concurrent.filter((result) => result.ok && result.created)).toHaveLength(1);
      expect(concurrent.every((result) => result.ok)).toBe(true);
      const concurrentIds = new Set(concurrent.map((result) => (result.ok ? result.post.id : '')));
      expect(concurrentIds.size).toBe(1);
      expect(await rowsOf([...concurrentIds][0]!)).toHaveLength(2);
      expect(await posts.countMonthlyPostUnits({ userId, now })).toBe(4);
      expect(await prisma.post.count({ where: { userId } })).toBe(2);
      expect(await prisma.platformPublish.count({ where: { post: { userId } } })).toBe(4);
    });

    it('writes nothing when the quota refuses the post', async () => {
      const userId = await member();
      await postProxyPostId(userId, { monthlyPostUnitLimit: 2 });
      expect(await createPostProxyPost(userId, { monthlyPostUnitLimit: 2, clientRequestId: 'over-limit' }))
        .toEqual({ ok: false });
      expect(await prisma.post.count({ where: { userId } })).toBe(1);
      expect(await prisma.platformPublish.count({ where: { post: { userId } } })).toBe(2);
    });

    it('keeps legacy posts without provider or outbox rows, and ensurePending heals only missing rows', async () => {
      const userId = await member();
      const legacy = await postProxyPostId(userId, { publishProvider: null });
      expect(await prisma.post.findUniqueOrThrow({ where: { id: legacy } })).toMatchObject({ publishProvider: null });
      expect(await rowsOf(legacy)).toEqual([]);
      expect((await posts.findOwned({ postId: legacy, userId }))?.publishProvider).toBeUndefined();

      const postId = await postProxyPostId(userId);
      await provider.markAccepted({
        postId, platform: 'TIKTOK', generation: 0, providerPostId: `pp-${randomUUID()}`,
        acceptedAt: new Date().toISOString(), nextCheckAt: new Date(Date.now() + hourMs).toISOString()
      });
      await prisma.platformPublish.delete({ where: { postId_platform: { postId, platform: 'YOUTUBE_SHORTS' } } });
      const later = new Date(Date.now() + minuteMs).toISOString();
      await provider.ensurePending({ postId, userId, platforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'TIKTOK'], nextAttemptAt: later });
      const [tiktok, youtube] = await rowsOf(postId);
      // The accepted row is untouched; the missing one is written again.
      expect(tiktok!.providerPostId).not.toBeNull();
      expect(youtube).toMatchObject({ status: 'PENDING', providerPostId: null, providerGeneration: 0 });
      expect(youtube!.providerNextAttemptAt?.toISOString()).toBe(later);
    });
  });

  it('listDue never returns PostProxy posts, on either read or after a cursor', async () => {
    const userId = await member();
    const past = (minutes: number) => new Date(Date.now() - minutes * minuteMs).toISOString();
    const legacyNow = await postProxyPostId(userId, { publishProvider: null });
    const legacyEarly = await postProxyPostId(userId, { publishProvider: null });
    const legacyScheduled = await postProxyPostId(userId, { publishProvider: null });
    const postProxyNow = await postProxyPostId(userId);
    const postProxyScheduled = await postProxyPostId(userId);
    // The create route refuses past times; set them directly.
    const earlyAt = past(20);
    await prisma.post.update({ where: { id: legacyEarly }, data: { scheduledAt: new Date(earlyAt) } });
    await prisma.post.update({ where: { id: legacyScheduled }, data: { scheduledAt: new Date(past(10)) } });
    await prisma.post.update({ where: { id: postProxyScheduled }, data: { scheduledAt: new Date(past(15)) } });
    const now = new Date().toISOString();
    const mine = (due: Array<{ id: string; userId: string }>) => due.filter((post) => post.userId === userId).map((post) => post.id);

    const due = mine(await posts.listDue({ now, limit: 500 }));
    expect(due).toEqual(expect.arrayContaining([legacyNow, legacyEarly, legacyScheduled]));
    expect(due).not.toContain(postProxyNow);
    expect(due).not.toContain(postProxyScheduled);

    const afterCursor = mine(await posts.listDue({ now, limit: 500, after: { id: legacyEarly, scheduledAt: earlyAt } }));
    expect(afterCursor).toContain(legacyScheduled);
    expect(afterCursor).not.toContain(postProxyScheduled);
  });

  describe('provider outbox state', () => {
    it('lists only due, not-yet-accepted rows of QUEUED PostProxy posts, earliest first', async () => {
      const userId = await member();
      const now = Date.now();
      const at = (offsetMinutes: number) => new Date(now + offsetMinutes * minuteMs);
      const earlier = await postProxyPostId(userId, { platforms: ['TIKTOK'] });
      const later = await postProxyPostId(userId, { platforms: ['INSTAGRAM_REELS'] });
      const future = await postProxyPostId(userId, { platforms: ['TIKTOK'] });
      const accepted = await postProxyPostId(userId, { platforms: ['TIKTOK'] });
      const finished = await postProxyPostId(userId, { platforms: ['TIKTOK'] });
      const legacy = await postProxyPostId(userId, { platforms: ['TIKTOK'], publishProvider: null });
      await prisma.platformPublish.update({ where: { postId_platform: { postId: earlier, platform: 'TIKTOK' } }, data: { providerNextAttemptAt: at(-5) } });
      await prisma.platformPublish.update({ where: { postId_platform: { postId: later, platform: 'INSTAGRAM_REELS' } }, data: { providerNextAttemptAt: at(-1) } });
      await prisma.platformPublish.update({ where: { postId_platform: { postId: future, platform: 'TIKTOK' } }, data: { providerNextAttemptAt: at(5) } });
      await prisma.platformPublish.update({
        where: { postId_platform: { postId: accepted, platform: 'TIKTOK' } },
        data: { providerPostId: `pp-${randomUUID()}`, providerNextAttemptAt: at(-3) }
      });
      await prisma.post.update({ where: { id: finished }, data: { status: 'PUBLISHED' } });
      // A legacy post never has outbox rows; one written by hand is still ignored.
      await prisma.platformPublish.create({ data: { postId: legacy, platform: 'TIKTOK', status: 'PENDING', providerNextAttemptAt: at(-10) } });
      const all = [earlier, later, future, accepted, finished, legacy];

      const outbox = mineOnly(await provider.listOutbox({ now: new Date(now).toISOString(), limit: 500 }), all);
      expect(outbox.map((row) => row.postId)).toEqual([earlier, later]);
      expect(outbox[0]).toEqual({
        postId: earlier, userId, platform: 'TIKTOK', status: 'PENDING', providerAttempts: 0,
        providerNextAttemptAt: at(-5).toISOString(), providerGeneration: 0
      });
      expect(mineOnly(await provider.listOutbox({ now: new Date(now).toISOString(), limit: 1 }), all).length).toBeLessThanOrEqual(1);

      const checks = mineOnly(await provider.listResultChecks({ now: new Date(now).toISOString(), limit: 500 }), all);
      expect(checks.map((row) => row.postId)).toEqual([accepted]);
    });

    it('accepts, retries, checks, completes and requeues only through compare-and-set', async () => {
      const userId = await member();
      const postId = await postProxyPostId(userId, { platforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'FACEBOOK_REELS'] });
      const now = Date.now();
      const iso = (offsetMinutes: number) => new Date(now + offsetMinutes * minuteMs).toISOString();
      const key = { postId, platform: 'TIKTOK' as const };
      const firstId = `pp-${randomUUID()}`;

      // Retry before acceptance: counts the attempt and keeps a one-line error.
      await expect(provider.scheduleRetry({ ...key, generation: 1, attempts: 1, nextAttemptAt: iso(1) })).resolves.toBe(false);
      await expect(provider.scheduleRetry({
        ...key, generation: 0, attempts: 1, nextAttemptAt: iso(1), lastError: ' PostProxy\n\u0007 said\tno '
      })).resolves.toBe(true);
      expect(await rowOf(postId, 'TIKTOK')).toMatchObject({ providerAttempts: 1, providerLastError: 'PostProxy said no' });
      expect((await rowOf(postId, 'TIKTOK')).providerNextAttemptAt?.toISOString()).toBe(iso(1));

      // Accept: wrong generation loses, the right one wins once.
      const accept = { ...key, providerPostId: firstId, acceptedAt: iso(0), nextCheckAt: iso(30) };
      await expect(provider.markAccepted({ ...accept, generation: 1 })).resolves.toBe(false);
      await expect(provider.markAccepted({ ...accept, generation: 0 })).resolves.toBe(true);
      await expect(provider.markAccepted({ ...accept, providerPostId: 'pp-other', generation: 0 })).resolves.toBe(false);
      expect(await rowOf(postId, 'TIKTOK')).toMatchObject({ providerPostId: firstId, providerLastError: null });
      expect((await rowOf(postId, 'TIKTOK')).providerAcceptedAt?.toISOString()).toBe(iso(0));
      // An accepted row no longer takes create retries.
      await expect(provider.scheduleRetry({ ...key, generation: 0, attempts: 2, nextAttemptAt: iso(2) })).resolves.toBe(false);

      await expect(provider.findByProviderPostId(firstId)).resolves.toMatchObject({ ...key, userId, providerPostId: firstId });

      // Result checks need the stored PostProxy id; without a time only the error changes.
      await expect(provider.scheduleResultCheck({ ...key, providerPostId: 'pp-other', nextCheckAt: iso(40) })).resolves.toBe(false);
      await expect(provider.scheduleResultCheck({ ...key, providerPostId: firstId, nextCheckAt: iso(40) })).resolves.toBe(true);
      await expect(provider.scheduleResultCheck({ ...key, providerPostId: firstId, lastError: 'still processing' })).resolves.toBe(true);
      expect(await rowOf(postId, 'TIKTOK')).toMatchObject({ providerLastError: 'still processing' });
      expect((await rowOf(postId, 'TIKTOK')).providerNextAttemptAt?.toISOString()).toBe(iso(40));

      // Requeue after PostProxy lost the post: next generation, accepted state cleared.
      await expect(provider.requeue({ ...key, expectedProviderPostId: 'pp-other', nextAttemptAt: iso(1) })).resolves.toBe(false);
      await expect(provider.requeue({ ...key, expectedProviderPostId: null, nextAttemptAt: iso(1) })).resolves.toBe(false);
      await expect(provider.requeue({ ...key, expectedProviderPostId: firstId, nextAttemptAt: iso(1) })).resolves.toBe(true);
      expect(await rowOf(postId, 'TIKTOK')).toMatchObject({
        status: 'PENDING', providerPostId: null, providerAcceptedAt: null, providerAttempts: 0, providerGeneration: 1
      });
      await expect(provider.findByProviderPostId(firstId)).resolves.toBeUndefined();
      // A create still in flight with generation 0 can no longer be recorded.
      await expect(provider.markAccepted({ ...accept, generation: 0 })).resolves.toBe(false);
      // A not-yet-accepted row moves to the next generation with null.
      await expect(provider.requeue({ ...key, expectedProviderPostId: null, nextAttemptAt: iso(1) })).resolves.toBe(true);
      expect((await rowOf(postId, 'TIKTOK')).providerGeneration).toBe(2);

      const secondId = `pp-${randomUUID()}`;
      await expect(provider.markAccepted({ ...accept, providerPostId: secondId, generation: 2 })).resolves.toBe(true);

      // Complete: the expected id must match (null means not accepted).
      const published = { status: 'PUBLISHED' as const, externalPostId: 'tiktok-video-1', deliveryOutcome: 'LIVE' as const, publishedAt: iso(31) };
      await expect(provider.complete({ ...key, expectedProviderPostId: null, outcome: published })).resolves.toBe(false);
      await expect(provider.complete({ ...key, expectedProviderPostId: firstId, outcome: published })).resolves.toBe(false);
      await expect(provider.complete({ ...key, expectedProviderPostId: secondId, outcome: published, lastError: 'ok' })).resolves.toBe(true);
      const done = await rowOf(postId, 'TIKTOK');
      expect(done).toMatchObject({
        status: 'PUBLISHED', externalPostId: 'tiktok-video-1', deliveryOutcome: 'LIVE', errorMessage: null,
        providerPostId: secondId, providerNextAttemptAt: null, providerLastError: 'ok'
      });
      expect(done.publishedAt?.toISOString()).toBe(iso(31));
      // A final row never changes again.
      await expect(provider.complete({ ...key, outcome: { status: 'FAILED', errorMessage: 'late' } })).resolves.toBe(false);
      await expect(provider.scheduleResultCheck({ ...key, providerPostId: secondId, nextCheckAt: iso(50) })).resolves.toBe(false);
      await expect(provider.requeue({ ...key, expectedProviderPostId: secondId, nextAttemptAt: iso(1) })).resolves.toBe(false);
      await expect(provider.deletePending({ ...key })).resolves.toBe(false);
      expect(await rowOf(postId, 'TIKTOK')).toMatchObject({ status: 'PUBLISHED' });

      // FAILED without acceptance, with expectedProviderPostId null.
      await expect(provider.complete({
        postId, platform: 'YOUTUBE_SHORTS', expectedProviderPostId: null,
        outcome: { status: 'FAILED', errorMessage: 'SOCIAL_ACCOUNT_RECONNECT_REQUIRED' }
      })).resolves.toBe(true);
      expect(await rowOf(postId, 'YOUTUBE_SHORTS')).toMatchObject({
        status: 'FAILED', errorMessage: 'SOCIAL_ACCOUNT_RECONNECT_REQUIRED', providerNextAttemptAt: null, publishedAt: null
      });

      // deletePending: expected id must match, undefined accepts either.
      const facebookId = `pp-${randomUUID()}`;
      await provider.markAccepted({ postId, platform: 'FACEBOOK_REELS', generation: 0, providerPostId: facebookId, acceptedAt: iso(0), nextCheckAt: iso(30) });
      await expect(provider.deletePending({ postId, platform: 'FACEBOOK_REELS', expectedProviderPostId: null })).resolves.toBe(false);
      await expect(provider.deletePending({ postId, platform: 'FACEBOOK_REELS', expectedProviderPostId: 'pp-other' })).resolves.toBe(false);
      await expect(provider.deletePending({ postId, platform: 'FACEBOOK_REELS', expectedProviderPostId: facebookId })).resolves.toBe(true);
      await expect(provider.deletePending({ postId, platform: 'FACEBOOK_REELS' })).resolves.toBe(false);

      const listed = await provider.listForPost(postId);
      expect(listed.map((row) => [row.platform, row.status, row.userId])).toEqual(
        expect.arrayContaining([['TIKTOK', 'PUBLISHED', userId], ['YOUTUBE_SHORTS', 'FAILED', userId]]));
      expect(listed).toHaveLength(2);
      // Members read results without any outbox fields.
      expect(await platformPublishes.listForPostIds([postId])).toEqual([
        { postId, platform: 'TIKTOK', status: 'PUBLISHED', externalPostId: 'tiktok-video-1', providerPostId: secondId,
          deliveryOutcome: 'LIVE', publishedAt: iso(31), views: 0, likes: 0 },
        { postId, platform: 'YOUTUBE_SHORTS', status: 'FAILED', errorMessage: 'SOCIAL_ACCOUNT_RECONNECT_REQUIRED', views: 0, likes: 0 }
      ]);
    });

    it('never matches a PostPeer row by provider post id', async () => {
      const userId = await member();
      const legacy = await postProxyPostId(userId, { platforms: ['TIKTOK'], publishProvider: null });
      const shared = `pp-${randomUUID()}`;
      await prisma.platformPublish.create({ data: { postId: legacy, platform: 'TIKTOK', status: 'PENDING', providerPostId: shared } });
      await expect(provider.findByProviderPostId(shared)).resolves.toBeUndefined();
    });

    it('lets only one of concurrent transitions win', async () => {
      const userId = await member();
      const postId = await postProxyPostId(userId, { platforms: ['TIKTOK'] });
      const key = { postId, platform: 'TIKTOK' as const };
      const now = new Date().toISOString();

      const ids = [1, 2, 3, 4].map(() => `pp-${randomUUID()}`);
      const accepts = await Promise.all(ids.map((providerPostId) => provider.markAccepted({
        ...key, generation: 0, providerPostId, acceptedAt: now, nextCheckAt: now
      })));
      expect(accepts.filter(Boolean)).toHaveLength(1);
      const winner = ids[accepts.indexOf(true)]!;
      expect((await rowOf(postId, 'TIKTOK')).providerPostId).toBe(winner);

      const completes = await Promise.all([
        provider.complete({ ...key, expectedProviderPostId: winner, outcome: { status: 'PUBLISHED', deliveryOutcome: 'LIVE', publishedAt: now } }),
        provider.complete({ ...key, expectedProviderPostId: winner, outcome: { status: 'FAILED', errorMessage: 'lost' } }),
        provider.requeue({ ...key, expectedProviderPostId: winner, nextAttemptAt: now }),
        provider.deletePending({ ...key, expectedProviderPostId: winner })
      ]);
      expect(completes.filter(Boolean)).toHaveLength(1);
    });

    it('lists waiting rows of future PostProxy posts by owner, page by page', async () => {
      const owners = [await member('postproxy-sched-a'), await member('postproxy-sched-b')].sort();
      const future = new Date(Date.now() + 2 * hourMs).toISOString();
      const firstOwnerPost = await postProxyPostId(owners[0]!, { scheduledAt: future });
      const secondOwnerPost = await postProxyPostId(owners[1]!, { scheduledAt: future, platforms: ['TIKTOK'] });
      // Not listed: publish now, a time already passed, a final row, a legacy post, a finished post.
      const postNow = await postProxyPostId(owners[0]!);
      const passed = await postProxyPostId(owners[0]!, { scheduledAt: future });
      await prisma.post.update({ where: { id: passed }, data: { scheduledAt: new Date(Date.now() - minuteMs) } });
      await prisma.platformPublish.update({
        where: { postId_platform: { postId: firstOwnerPost, platform: 'YOUTUBE_SHORTS' } }, data: { status: 'FAILED' }
      });
      const legacy = await postProxyPostId(owners[0]!, { scheduledAt: future, publishProvider: null });
      await prisma.platformPublish.create({ data: { postId: legacy, platform: 'TIKTOK', status: 'PENDING' } });
      const finished = await postProxyPostId(owners[1]!, { scheduledAt: future });
      await prisma.post.update({ where: { id: finished }, data: { status: 'FAILED' } });
      const all = [firstOwnerPost, secondOwnerPost, postNow, passed, legacy, finished];
      const now = new Date().toISOString();

      const scheduled = mineOnly(await provider.listScheduledRows({ now, limit: 500 }), all);
      expect(scheduled.map((row) => [row.userId, row.postId, row.platform])).toEqual([
        [owners[0], firstOwnerPost, 'TIKTOK'], [owners[1], secondOwnerPost, 'TIKTOK']
      ]);
      const afterFirst = mineOnly(await provider.listScheduledRows({ now, limit: 500, afterUserId: owners[0] }), all);
      expect(afterFirst.map((row) => row.postId)).toEqual([secondOwnerPost]);
    });
  });

  describe('post finalization', () => {
    it('writes the final status once, only for waiting PostProxy posts, in UTC', async () => {
      const userId = await member();
      const postId = await postProxyPostId(userId);
      const legacy = await postProxyPostId(userId, { publishProvider: null });
      const publishing = await postProxyPostId(userId);
      await prisma.post.update({ where: { id: publishing }, data: { status: 'PUBLISHING' } });
      const publishedAt = new Date(Date.now() - 5 * minuteMs).toISOString();

      await expect(posts.finalizeProviderPublish!({ postId: legacy, status: 'PUBLISHED', publishedAt })).resolves.toBe(false);
      expect((await prisma.post.findUniqueOrThrow({ where: { id: legacy } })).status).toBe('QUEUED');
      await expect(posts.finalizeProviderPublish!({ postId: 'missing-post', status: 'FAILED' })).resolves.toBe(false);

      const before = Date.now();
      await expect(posts.finalizeProviderPublish!({ postId, status: 'PARTIAL_PUBLISHED', publishedAt })).resolves.toBe(true);
      const finalized = await prisma.post.findUniqueOrThrow({ where: { id: postId } });
      expect(finalized.status).toBe('PARTIAL_PUBLISHED');
      expect(finalized.publishedAt?.toISOString()).toBe(publishedAt);
      // updatedAt is UTC like Prisma's own writes (the cluster runs in another zone).
      expect(Math.abs(finalized.updatedAt.getTime() - before)).toBeLessThan(minuteMs);
      await expect(posts.finalizeProviderPublish!({ postId, status: 'FAILED' })).resolves.toBe(false);
      expect((await prisma.post.findUniqueOrThrow({ where: { id: postId } })).status).toBe('PARTIAL_PUBLISHED');

      // Concurrent finalizations: one wins.
      const results = await Promise.all([
        posts.finalizeProviderPublish!({ postId: publishing, status: 'FAILED' }),
        posts.finalizeProviderPublish!({ postId: publishing, status: 'PUBLISHED', publishedAt })
      ]);
      expect(results.filter(Boolean)).toHaveLength(1);
      expect((await prisma.post.findUniqueOrThrow({ where: { id: publishing } })).publishedAt === null)
        .toBe(results[0] === true);

      // Media retention counts from the finish time the same way.
      const expired = async (finishedBefore: number) => (await posts.listExpiredMedia!({
        finishedBefore: new Date(finishedBefore).toISOString(), limit: 500
      })).filter((media) => media.userId === userId).map((media) => media.postId);
      expect(await expired(before - 10 * minuteMs)).not.toContain(postId);
      expect(await expired(Date.now() + 10 * minuteMs)).toContain(postId);
    });

    it('lists exactly the waiting PostProxy posts whose every selected platform is final', async () => {
      const userId = await member();
      const finalRow = (postId: string, platform: Platform, status: 'PUBLISHED' | 'FAILED') =>
        prisma.platformPublish.update({ where: { postId_platform: { postId, platform } }, data: { status } });

      const settleable = await postProxyPostId(userId);
      await finalRow(settleable, 'TIKTOK', 'PUBLISHED');
      await finalRow(settleable, 'YOUTUBE_SHORTS', 'FAILED');
      const oneWaiting = await postProxyPostId(userId);
      await finalRow(oneWaiting, 'TIKTOK', 'PUBLISHED');
      const rowMissing = await postProxyPostId(userId);
      await finalRow(rowMissing, 'TIKTOK', 'FAILED');
      await prisma.platformPublish.delete({ where: { postId_platform: { postId: rowMissing, platform: 'YOUTUBE_SHORTS' } } });
      // A platform that left the post keeps no say: only selected platforms count.
      const trimmed = await postProxyPostId(userId, { platforms: ['TIKTOK'] });
      await finalRow(trimmed, 'TIKTOK', 'PUBLISHED');
      await prisma.platformPublish.create({ data: { postId: trimmed, platform: 'INSTAGRAM_REELS', status: 'PENDING' } });
      const alreadyFinal = await postProxyPostId(userId);
      await finalRow(alreadyFinal, 'TIKTOK', 'PUBLISHED');
      await finalRow(alreadyFinal, 'YOUTUBE_SHORTS', 'PUBLISHED');
      await prisma.post.update({ where: { id: alreadyFinal }, data: { status: 'PUBLISHED' } });
      const legacy = await postProxyPostId(userId, { platforms: ['TIKTOK'], publishProvider: null });
      await prisma.platformPublish.create({ data: { postId: legacy, platform: 'TIKTOK', status: 'PUBLISHED' } });
      const all = [settleable, oneWaiting, rowMissing, trimmed, alreadyFinal, legacy];

      const listed = mineOnly(await provider.listSettleablePosts({ limit: 500 }), all);
      expect(listed.sort((left, right) => left.postId.localeCompare(right.postId)))
        .toEqual([{ postId: settleable, userId }, { postId: trimmed, userId }]
          .sort((left, right) => left.postId.localeCompare(right.postId)));

      await posts.finalizeProviderPublish!({ postId: settleable, status: 'PARTIAL_PUBLISHED' });
      expect(mineOnly(await provider.listSettleablePosts({ limit: 500 }), all).map((post) => post.postId)).toEqual([trimmed]);
    });
  });

  describe('removal', () => {
    const syncWith = () => {
      const client = { deletePost: vi.fn(async () => undefined), updatePost: vi.fn(async () => { throw new Error('unused'); }) };
      const sync = createPostProxyPostSync({
        client: client as never, platformPublishStore: platformPublishes
      });
      return { client, sync };
    };

    it('removes a platform at PostProxy and locally, refunding its unit', async () => {
      const userId = await member();
      const now = new Date().toISOString();
      const scheduledAt = new Date(Date.now() + 2 * hourMs).toISOString();
      const postId = await postProxyPostId(userId, { platforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'], scheduledAt });
      const tiktokId = `pp-${randomUUID()}`;
      await provider.markAccepted({ postId, platform: 'TIKTOK', generation: 0, providerPostId: tiktokId, acceptedAt: now, nextCheckAt: scheduledAt });
      expect(await posts.countMonthlyPostUnits({ userId, now })).toBe(3);
      const { client, sync } = syncWith();
      const post = (await posts.findOwned({ postId, userId }))!;

      const updated = await sync.removePlatform({
        post, platform: 'TIKTOK', remove: () => posts.removePlatform!({ postId, userId, platform: 'TIKTOK' })
      });
      expect(updated?.platforms).toEqual(['YOUTUBE_SHORTS', 'INSTAGRAM_REELS']);
      expect(client.deletePost).toHaveBeenCalledWith(tiktokId);
      expect((await rowsOf(postId)).map((row) => row.platform)).toEqual(['YOUTUBE_SHORTS', 'INSTAGRAM_REELS']);
      expect(await posts.countMonthlyPostUnits({ userId, now })).toBe(2);

      // A row only in the outbox is removed without a PostProxy call.
      const next = (await posts.findOwned({ postId, userId }))!;
      await sync.removePlatform({
        post: next, platform: 'YOUTUBE_SHORTS', remove: () => posts.removePlatform!({ postId, userId, platform: 'YOUTUBE_SHORTS' })
      });
      expect(client.deletePost).toHaveBeenCalledTimes(1);
      expect((await rowsOf(postId)).map((row) => row.platform)).toEqual(['INSTAGRAM_REELS']);
      expect(await posts.countMonthlyPostUnits({ userId, now })).toBe(1);
      expect((await prisma.post.findUniqueOrThrow({ where: { id: postId } })).selectedPlatforms).toEqual(['INSTAGRAM_REELS']);
    });

    it('cancels a waiting post at PostProxy, deletes it with its rows, releases its files and refunds', async () => {
      const userId = await member();
      const now = new Date().toISOString();
      const scheduledAt = new Date(Date.now() + 2 * hourMs).toISOString();
      const postId = await postProxyPostId(userId, { scheduledAt });
      const accepted = `pp-${randomUUID()}`;
      await provider.markAccepted({ postId, platform: 'YOUTUBE_SHORTS', generation: 0, providerPostId: accepted, acceptedAt: now, nextCheckAt: scheduledAt });
      const post = (await posts.findOwned({ postId, userId }))!;
      const { client, sync } = syncWith();
      expect(await posts.countMonthlyPostUnits({ userId, now })).toBe(2);

      await expect(sync.cancelPost({ post, remove: () => posts.remove({ postId, userId }) })).resolves.toBe(true);
      expect(client.deletePost).toHaveBeenCalledWith(accepted);
      expect(await prisma.post.findUnique({ where: { id: postId } })).toBeNull();
      expect(await rowsOf(postId)).toEqual([]);
      expect((await prisma.releasedPostMedia.findMany({ where: { userId } })).map((file) => file.storageKey))
        .toEqual([post.videoS3Key]);
      expect(await posts.countMonthlyPostUnits({ userId, now })).toBe(0);

      // A finished PostProxy post is never removed.
      const finished = await postProxyPostId(userId);
      await posts.finalizeProviderPublish!({ postId: finished, status: 'FAILED' });
      const finishedPost = (await posts.findOwned({ postId: finished, userId }))!;
      await expect(sync.cancelPost({ post: finishedPost, remove: () => posts.remove({ postId: finished, userId }) })).resolves.toBe(false);
      expect(await rowsOf(finished)).toHaveLength(2);
    });
  });

  describe('webhook delivery records', () => {
    const delivery = () => {
      const deliveryId = `delivery-${randomUUID()}`;
      deliveryIds.push(deliveryId);
      return deliveryId;
    };

    it('records a delivery once, retries it until processed, and keeps the first processing time', async () => {
      const deliveryId = delivery();
      const event = { provider: 'POSTPROXY' as const, deliveryId, type: 'platform_post.published', receivedAt: new Date() };
      await expect(webhookEvents.begin(event)).resolves.toBe('new');
      await expect(webhookEvents.begin(event)).resolves.toBe('retry');
      const firstProcessedAt = new Date(Date.now() - minuteMs);
      await webhookEvents.markProcessed({ deliveryId, processedAt: firstProcessedAt });
      await webhookEvents.markProcessed({ deliveryId, processedAt: new Date() });
      await expect(webhookEvents.begin(event)).resolves.toBe('processed');
      expect((await prisma.providerWebhookEvent.findUniqueOrThrow({ where: { deliveryId } })).processedAt?.toISOString())
        .toBe(firstProcessedAt.toISOString());

      const concurrentId = delivery();
      const states = await Promise.all([1, 2, 3, 4].map(() =>
        webhookEvents.begin({ ...event, deliveryId: concurrentId })));
      expect(states.filter((state) => state === 'new')).toHaveLength(1);
      expect(states.filter((state) => state === 'retry')).toHaveLength(3);
    });

    it('purges only processed deliveries received before the cutoff', async () => {
      const old = new Date(Date.now() - 4 * hourMs);
      const [processedOld, unprocessedOld, processedRecent] = [delivery(), delivery(), delivery()];
      await webhookEvents.begin({ provider: 'POSTPROXY', deliveryId: processedOld, type: 'post.processed', receivedAt: old });
      await webhookEvents.begin({ provider: 'POSTPROXY', deliveryId: unprocessedOld, type: 'post.processed', receivedAt: old });
      await webhookEvents.begin({ provider: 'POSTPROXY', deliveryId: processedRecent, type: 'post.processed', receivedAt: new Date() });
      await webhookEvents.markProcessed({ deliveryId: processedOld, processedAt: new Date() });
      await webhookEvents.markProcessed({ deliveryId: processedRecent, processedAt: new Date() });

      const purged = await webhookEvents.purgeProcessed({ receivedBefore: new Date(Date.now() - 3 * hourMs) });
      expect(purged).toBeGreaterThanOrEqual(1);
      const left = (await prisma.providerWebhookEvent.findMany({
        where: { deliveryId: { in: [processedOld, unprocessedOld, processedRecent] } }
      })).map((event) => event.deliveryId).sort();
      expect(left).toEqual([unprocessedOld, processedRecent].sort());
    });
  });

  it('account deletion cascades every PostProxy row of the member and nothing of another', async () => {
    const userId = await member();
    const other = await member();
    const make = async (owner: string) => {
      const postId = await postProxyPostId(owner);
      await provider.markAccepted({
        postId, platform: 'TIKTOK', generation: 0, providerPostId: `pp-${randomUUID()}`,
        acceptedAt: new Date().toISOString(), nextCheckAt: new Date().toISOString()
      });
      // A same-set race keeps the first stored group.
      const groups = await Promise.all([`grp-${randomUUID()}`, `grp-${randomUUID()}`].map((groupId) =>
        connections.savePostProxyGroup!({ userId: owner, setNumber: 1, groupId })));
      expect(new Set(groups.map((group) => group.groupId)).size).toBe(1);
      await prisma.socialConnection.create({ data: {
        userId: owner, platform: 'TIKTOK', postPeerAccountId: `prof-${randomUUID()}`, provider: 'POSTPROXY',
        externalAccountId: `tiktok-${randomUUID()}`
      } });
      await prisma.socialConnectAttempt.create({ data: {
        userId: owner, platform: 'YOUTUBE_SHORTS', profileId: groups[0]!.groupId, nonceHash: `nonce-${randomUUID()}`,
        baselineIntegrationIds: [], expiresAt: new Date(Date.now() + hourMs), provider: 'POSTPROXY',
        returnTokenHash: `return-${randomUUID()}`, returnTarget: 'android-staging', providerResult: { status: 'success' }
      } });
      return postId;
    };
    const postId = await make(userId);
    const otherPostId = await make(other);
    expect((await connections.listPostProxyGroups!(userId))).toHaveLength(1);

    const counts = async (owner: string, ownerPostId: string) => ({
      posts: await prisma.post.count({ where: { userId: owner } }),
      rows: await prisma.platformPublish.count({ where: { postId: ownerPostId } }),
      groups: await prisma.postProxyProfileGroup.count({ where: { userId: owner } }),
      connections: await prisma.socialConnection.count({ where: { userId: owner } }),
      attempts: await prisma.socialConnectAttempt.count({ where: { userId: owner } })
    });
    expect(await counts(userId, postId)).toEqual({ posts: 1, rows: 2, groups: 1, connections: 1, attempts: 1 });

    // As the account route does once provider cleanup succeeded.
    await prisma.user.deleteMany({ where: { id: userId } });
    expect(await counts(userId, postId)).toEqual({ posts: 0, rows: 0, groups: 0, connections: 0, attempts: 0 });
    expect(await counts(other, otherPostId)).toEqual({ posts: 1, rows: 2, groups: 1, connections: 1, attempts: 1 });
  });
});
