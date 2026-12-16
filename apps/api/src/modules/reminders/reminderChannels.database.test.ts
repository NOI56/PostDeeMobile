import { randomUUID } from 'node:crypto';
import { PrismaClient } from '@prisma/client';
import { afterAll, describe, expect, it, vi } from 'vitest';

import {
  createPrismaDeviceTokenRepository,
  type PrismaDeviceTokenClient
} from '../devices/prismaDeviceTokenRepository.js';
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
import { createReminderPostSettler, createReminderPublishing } from './reminderPublishing.js';

// Synthetic local fixtures only. Refuse app databases and external hosts.
const databaseUrl = process.env.POSTDEE_TEST_DATABASE_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.protocol !== 'postgresql:' || url.hostname !== '127.0.0.1' || url.port !== '55441' || url.pathname !== '/postdee_addon_test') {
    throw new Error('Reminder channel DB tests require the dedicated loopback fixture on port 55441');
  }
}

const minuteMs = 60_000;
const dayMs = 24 * 60 * minuteMs;

// Reminder channels (2026-12-16) on real PostgreSQL: the REMINDER
// connection slot, reminder posts with and without a counted unit, the
// push claim compare-and-set, the settle sweep, the refund statement, and
// the posting workers' queries that must never take a reminder post or row.
// Global reads are filtered to this fixture's owners.
describe.skipIf(!databaseUrl).sequential('reminder channels on real PostgreSQL', () => {
  const prisma = new PrismaClient({
    datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55441/postdee_addon_test' } }
  });
  const posts = createPrismaPostRepository({ prisma: prisma as unknown as PrismaPostClient });
  const publishes = createPrismaPlatformPublishRepository({ prisma: prisma as unknown as PrismaPlatformPublishClient });
  const reminder = publishes.reminder!;
  const provider = publishes.provider!;
  const connections = createPrismaSocialConnectionRepository({ prisma: prisma as unknown as PrismaSocialConnectionClient });
  const devices = createPrismaDeviceTokenRepository({ prisma: prisma as unknown as PrismaDeviceTokenClient });
  const userIds: string[] = [];

  const member = async () => {
    const userId = `reminder-fixture-${randomUUID()}`;
    userIds.push(userId);
    await prisma.user.create({ data: { id: userId, firebaseUid: userId, email: `${userId}@example.test` } });
    return userId;
  };
  const reminderPost = async (userId: string, options: {
    platforms?: Platform[]; unitFree?: boolean; scheduledAt?: string; monthlyPostUnitLimit?: number;
  } = {}) => {
    const platforms = options.platforms ?? ['INSTAGRAM_REELS', 'FACEBOOK_REELS'];
    const now = new Date().toISOString();
    return posts.createWithinMonthlyLimit({
      userId, caption: 'Reminder fixture', videoS3Key: `uploads/${userId}/${randomUUID()}/clip.mp4`, platforms,
      platformTargets: Object.fromEntries(platforms.map((platform) => [platform, { accountId: `reminder:${randomUUID()}`, connectedAt: now }])),
      publishProvider: 'REMINDER',
      ...(options.unitFree ? { unitFree: true } : {}),
      ...(options.scheduledAt ? { scheduledAt: options.scheduledAt } : {}),
      monthlyPostUnitLimit: options.monthlyPostUnitLimit ?? 50, now
    });
  };
  const reminderPostId = async (userId: string, options: Parameters<typeof reminderPost>[1] = {}) => {
    const result = await reminderPost(userId, options);
    if (!result.ok) throw new Error('Fixture post was refused');
    return result.post.id;
  };
  const rowOf = (postId: string, platform: Platform) => prisma.platformPublish.findUniqueOrThrow({
    where: { postId_platform: { postId, platform } }
  });
  const used = (userId: string) => posts.countMonthlyPostUnits({ userId, now: new Date().toISOString() });
  const mineOnly = <T extends { postId?: string; id?: string }>(rows: T[], ids: string[]) =>
    rows.filter((row) => ids.includes(row.postId ?? row.id ?? ''));
  const later = (ms: number) => new Date(Date.now() + ms).toISOString();

  afterAll(async () => {
    await prisma.user.deleteMany({ where: { id: { in: userIds } } });
    await prisma.managedUploadOwner.deleteMany({ where: { ownerId: { in: userIds } } });
    await prisma.$disconnect();
  });

  describe('reminder connections', () => {
    it('creates, renames and removes a reminder channel, and reads it back as REMINDER', async () => {
      const userId = await member();
      const created = await connections.saveReminderConnection!({
        userId, platform: 'INSTAGRAM_REELS', setNumber: 1, displayName: 'Shop IG', accountKind: 'PERSONAL', mode: 'create'
      });
      expect(created).toMatchObject({ status: 'saved', created: true, connection: {
        userId, platform: 'INSTAGRAM_REELS', setNumber: 1, provider: 'REMINDER', displayName: 'Shop IG', accountKind: 'PERSONAL'
      } });
      if (created.status !== 'saved') throw new Error('Expected a saved channel');
      expect(created.connection.postPeerAccountId).toMatch(/^reminder:[0-9a-f-]{36}$/);
      expect(created.connection.externalAccountId).toBeUndefined();
      expect(await prisma.socialConnection.findUniqueOrThrow({ where: { id: created.connection.id! } })).toMatchObject({
        provider: 'REMINDER', accountKind: 'PERSONAL', externalAccountId: null, displayName: 'Shop IG'
      });
      // The repository's own reads map the provider and kind back.
      expect(await connections.getConnection({ userId, platform: 'INSTAGRAM_REELS' })).toMatchObject({
        provider: 'REMINDER', accountKind: 'PERSONAL', postPeerAccountId: created.connection.postPeerAccountId
      });
      expect(await connections.listConnections({ userId, platform: 'INSTAGRAM_REELS' })).toEqual([
        expect.objectContaining({ id: created.connection.id, provider: 'REMINDER', accountKind: 'PERSONAL' })
      ]);

      const renamed = await connections.saveReminderConnection!({
        userId, platform: 'INSTAGRAM_REELS', setNumber: 1, displayName: 'Shop IG 2', accountKind: 'PERSONAL', mode: 'update'
      });
      expect(renamed).toMatchObject({ status: 'saved', created: false, connection: {
        id: created.connection.id, postPeerAccountId: created.connection.postPeerAccountId, displayName: 'Shop IG 2'
      } });
      expect(await prisma.socialConnection.count({ where: { userId } })).toBe(1);

      // Removal as DELETE /social-connections/:platform does it: the row only.
      await connections.reconcileExistingConnection({
        userId, platform: 'INSTAGRAM_REELS', expectedPostPeerAccountId: created.connection.postPeerAccountId,
        expectedExternalAccountId: undefined
      });
      expect(await prisma.socialConnection.count({ where: { userId } })).toBe(0);
      await expect(connections.saveReminderConnection!({
        userId, platform: 'INSTAGRAM_REELS', setNumber: 1, displayName: 'Gone', accountKind: 'PERSONAL', mode: 'update'
      })).resolves.toEqual({ status: 'not_found' });
      expect(await prisma.socialConnection.count({ where: { userId } })).toBe(0);
    });

    it('refuses a slot that holds an automatic account and leaves that account alone', async () => {
      const userId = await member();
      const automatic = await connections.upsert({
        userId, platform: 'FACEBOOK_REELS', postPeerAccountId: `integration-${randomUUID()}`, externalAccountId: `page-${randomUUID()}`
      });
      await expect(connections.saveReminderConnection!({
        userId, platform: 'FACEBOOK_REELS', setNumber: 1, displayName: 'My profile', accountKind: 'PROFILE', mode: 'create'
      })).resolves.toEqual({ status: 'occupied' });
      await expect(connections.saveReminderConnection!({
        userId, platform: 'FACEBOOK_REELS', setNumber: 1, displayName: 'My profile', accountKind: 'PROFILE', mode: 'update'
      })).resolves.toEqual({ status: 'occupied' });
      expect(await prisma.socialConnection.findMany({ where: { userId } })).toEqual([expect.objectContaining({
        id: automatic.id, provider: 'POSTPEER', accountKind: null, postPeerAccountId: automatic.postPeerAccountId
      })]);
    });

    it('creates one channel when two creates for the same slot race', async () => {
      const userId = await member();
      const results = await Promise.all(['Group A', 'Group B'].map((displayName) => connections.saveReminderConnection!({
        userId, platform: 'FACEBOOK_REELS', setNumber: 2, displayName, accountKind: 'GROUP', mode: 'create'
      })));
      expect(results.map((result) => result.status)).toEqual(['saved', 'saved']);
      expect(results.filter((result) => result.status === 'saved' && result.created)).toHaveLength(1);
      const rows = await prisma.socialConnection.findMany({ where: { userId } });
      expect(rows).toHaveLength(1);
      expect(rows[0]).toMatchObject({ platform: 'FACEBOOK_REELS', setNumber: 2, provider: 'REMINDER', accountKind: 'GROUP' });
    });
  });

  describe('reminder posts and units', () => {
    it('writes a reminder post with one waiting row per platform and counts only a counted post', async () => {
      const userId = await member();
      // A unit-free post needs no allowance at all.
      const free = await reminderPost(userId, { unitFree: true, monthlyPostUnitLimit: 0 });
      expect(free).toMatchObject({ ok: true, created: true, post: { publishProvider: 'REMINDER', status: 'QUEUED' } });
      if (!free.ok) throw new Error('Expected a post');
      expect(await prisma.post.findUniqueOrThrow({ where: { id: free.post.id } })).toMatchObject({
        publishProvider: 'REMINDER', unitFree: true, addonPostUnits: 0, freeWelcome: false
      });
      // Sorted by name here: PostgreSQL sorts an enum in declaration order.
      const rows = (await prisma.platformPublish.findMany({ where: { postId: free.post.id } }))
        .sort((a, b) => a.platform.localeCompare(b.platform));
      expect(rows.map((row) => [row.platform, row.status, row.deliveryProvider, row.providerNextAttemptAt, row.memberNotifiedAt]))
        .toEqual([['FACEBOOK_REELS', 'PENDING', 'REMINDER', null, null], ['INSTAGRAM_REELS', 'PENDING', 'REMINDER', null, null]]);
      expect(await used(userId)).toBe(0);

      const counted = await reminderPostId(userId, { platforms: ['INSTAGRAM_REELS'], monthlyPostUnitLimit: 1 });
      expect(await prisma.post.findUniqueOrThrow({ where: { id: counted } })).toMatchObject({ unitFree: false });
      expect(await used(userId)).toBe(1);
      // The allowance of 1 is used: a counted post is refused, a unit-free one is not.
      await expect(reminderPost(userId, { platforms: ['FACEBOOK_REELS'], monthlyPostUnitLimit: 1 })).resolves.toEqual({ ok: false });
      await expect(reminderPost(userId, { platforms: ['FACEBOOK_REELS'], unitFree: true, monthlyPostUnitLimit: 1 }))
        .resolves.toMatchObject({ ok: true });
      expect(await used(userId)).toBe(1);
    });

    it('never refunds a unit-free post and refunds a refundable failure of a counted post once', async () => {
      const userId = await member();
      const free = await reminderPostId(userId, { unitFree: true });
      await expect(reminder.failUnsent({ postId: free, platform: 'INSTAGRAM_REELS', errorMessage: 'REMINDER_NOT_SENT' }))
        .resolves.toBe(true);
      await expect(posts.refundProviderPlatform!({ postId: free, userId, platform: 'INSTAGRAM_REELS' })).resolves.toBe(false);
      expect(await prisma.post.findUniqueOrThrow({ where: { id: free } })).toMatchObject({ refundedPlatforms: [] });

      const counted = await reminderPostId(userId);
      expect(await used(userId)).toBe(2);
      await expect(reminder.failUnsent({
        postId: counted, platform: 'FACEBOOK_REELS', errorMessage: 'REMINDER_CHANNEL_REMOVED', lastError: 'channel removed'
      })).resolves.toBe(true);
      // Compare-and-set: the row is final now.
      await expect(reminder.failUnsent({ postId: counted, platform: 'FACEBOOK_REELS', errorMessage: 'again' })).resolves.toBe(false);
      expect(await rowOf(counted, 'FACEBOOK_REELS')).toMatchObject({
        status: 'FAILED', errorMessage: 'REMINDER_CHANNEL_REMOVED', providerRefundable: true
      });
      await expect(posts.refundProviderPlatform!({ postId: counted, userId, platform: 'FACEBOOK_REELS' })).resolves.toBe(true);
      await expect(posts.refundProviderPlatform!({ postId: counted, userId, platform: 'FACEBOOK_REELS' })).resolves.toBe(false);
      expect(await prisma.post.findUniqueOrThrow({ where: { id: counted } })).toMatchObject({ refundedPlatforms: ['FACEBOOK_REELS'] });
      expect(await prisma.monthlyPostUnitReturn.findMany({ where: { userId } })).toEqual([
        expect.objectContaining({ postId: counted, platform: 'FACEBOOK_REELS' })
      ]);
      expect(await used(userId)).toBe(1);
    });
  });

  describe('push claim, results and settling', () => {
    it('lets exactly one of two concurrent push claims mark the rows', async () => {
      const userId = await member();
      const postId = await reminderPostId(userId);
      const now = new Date().toISOString();
      const expiresAt = new Date(Date.parse(now) + 7 * dayMs).toISOString();
      expect(mineOnly(await reminder.listDue({ now: later(minuteMs), limit: 500 }), [postId]).map((row) => row.platform).sort())
        .toEqual(['FACEBOOK_REELS', 'INSTAGRAM_REELS']);

      const claims = await Promise.all([
        reminder.markNotified({ postId, userId, now, expiresAt }),
        reminder.markNotified({ postId, userId, now, expiresAt })
      ]);
      expect(claims.map((platforms) => platforms.length).sort()).toEqual([0, 2]);
      expect(claims.flat().sort()).toEqual(['FACEBOOK_REELS', 'INSTAGRAM_REELS']);
      expect(await prisma.post.findUniqueOrThrow({ where: { id: postId } })).toMatchObject({ status: 'PUBLISHING' });
      const row = await rowOf(postId, 'INSTAGRAM_REELS');
      expect(row.memberNotifiedAt?.toISOString()).toBe(now);
      expect(row.providerNextAttemptAt?.toISOString()).toBe(expiresAt);
      expect(mineOnly(await reminder.listDue({ now: later(minuteMs), limit: 500 }), [postId])).toEqual([]);
      expect(mineOnly(await reminder.listExpired({ now, limit: 500 }), [postId])).toEqual([]);
      expect(mineOnly(await reminder.listExpired({ now: new Date(Date.parse(expiresAt) + 1).toISOString(), limit: 500 }), [postId])
        .map((expired) => ({ platform: expired.platform, userId: expired.userId, expiresAt: expired.expiresAt })).sort((a, b) => a.platform.localeCompare(b.platform)))
        .toEqual([
          { platform: 'FACEBOOK_REELS', userId, expiresAt },
          { platform: 'INSTAGRAM_REELS', userId, expiresAt }
        ]);
      // A row already pushed is not failed as unsent.
      await expect(reminder.failUnsent({ postId, platform: 'INSTAGRAM_REELS', errorMessage: 'late' })).resolves.toBe(false);
    });

    it('claims a scheduled reminder post only at its own time', async () => {
      const userId = await member();
      const scheduledAt = new Date(Math.ceil((Date.now() + 10 * minuteMs) / 1000) * 1000).toISOString();
      const postId = await reminderPostId(userId, { scheduledAt });
      expect(mineOnly(await reminder.listDue({ now: new Date().toISOString(), limit: 500 }), [postId])).toEqual([]);
      const expiresAt = later(8 * dayMs);
      // Not due yet, then a time the post no longer has.
      await expect(reminder.markNotified({ postId, userId, expectedScheduledAt: scheduledAt, now: new Date().toISOString(), expiresAt }))
        .resolves.toEqual([]);
      const afterTime = new Date(Date.parse(scheduledAt) + minuteMs).toISOString();
      await expect(reminder.markNotified({ postId, userId, expectedScheduledAt: later(dayMs), now: afterTime, expiresAt }))
        .resolves.toEqual([]);
      await expect(reminder.markNotified({ postId, userId, now: afterTime, expiresAt })).resolves.toEqual([]);
      await expect(reminder.markNotified({ postId, userId: 'someone-else', expectedScheduledAt: scheduledAt, now: afterTime, expiresAt }))
        .resolves.toEqual([]);
      expect(await prisma.post.findUniqueOrThrow({ where: { id: postId } })).toMatchObject({ status: 'QUEUED' });
      expect(mineOnly(await reminder.listDue({ now: afterTime, limit: 500 }), [postId])).toHaveLength(2);
      expect((await reminder.markNotified({ postId, userId, expectedScheduledAt: scheduledAt, now: afterTime, expiresAt })).sort())
        .toEqual(['FACEBOOK_REELS', 'INSTAGRAM_REELS']);
    });

    it('records member results once, lists a post to settle, and finalizes it once', async () => {
      const userId = await member();
      const before = new Date(Date.now() - minuteMs).toISOString();
      const postId = await reminderPostId(userId);
      const waitingId = await reminderPostId(userId);
      const now = new Date().toISOString();
      for (const id of [postId, waitingId]) {
        await reminder.markNotified({ postId: id, userId, now, expiresAt: later(7 * dayMs) });
      }
      const at = new Date().toISOString();
      await expect(reminder.finish({ postId, platform: 'INSTAGRAM_REELS', result: 'POSTED', at })).resolves.toBe(true);
      await expect(reminder.finish({ postId, platform: 'INSTAGRAM_REELS', result: 'NOT_POSTED', at })).resolves.toBe(false);
      await expect(reminder.finish({ postId, platform: 'FACEBOOK_REELS', result: 'EXPIRED', at, errorMessage: 'REMINDER_EXPIRED' }))
        .resolves.toBe(true);
      // The other post has one platform answered only.
      await expect(reminder.finish({ postId: waitingId, platform: 'INSTAGRAM_REELS', result: 'NOT_POSTED', at, errorMessage: 'REMINDER_NOT_POSTED' }))
        .resolves.toBe(true);

      const posted = await rowOf(postId, 'INSTAGRAM_REELS');
      expect(posted).toMatchObject({ status: 'PUBLISHED', deliveryOutcome: 'LIVE', memberResult: 'POSTED', errorMessage: null,
        providerNextAttemptAt: null, providerRefundable: false });
      expect(posted.memberConfirmedAt?.toISOString()).toBe(at);
      expect(posted.publishedAt?.toISOString()).toBe(at);
      expect(await rowOf(postId, 'FACEBOOK_REELS')).toMatchObject({ status: 'FAILED', memberResult: 'EXPIRED',
        memberConfirmedAt: null, errorMessage: 'REMINDER_EXPIRED', providerRefundable: false });
      expect(await rowOf(waitingId, 'INSTAGRAM_REELS')).toMatchObject({ status: 'FAILED', memberResult: 'NOT_POSTED',
        errorMessage: 'REMINDER_NOT_POSTED', providerRefundable: false });
      expect((await reminder.listForPost(postId)).map((row) => [row.platform, row.result]).sort())
        .toEqual([['FACEBOOK_REELS', 'EXPIRED'], ['INSTAGRAM_REELS', 'POSTED']]);

      expect(mineOnly(await reminder.listSettleablePosts({ finishedSince: before, limit: 500 }), [postId, waitingId]))
        .toEqual([{ postId, userId }]);
      // Nothing finished after `finishedSince`.
      expect(mineOnly(await reminder.listSettleablePosts({ finishedSince: later(dayMs), limit: 500 }), [postId])).toEqual([]);

      await expect(posts.finalizeProviderPublish!({ postId, status: 'PARTIAL_PUBLISHED', publishedAt: at })).resolves.toBe(true);
      await expect(posts.finalizeProviderPublish!({ postId, status: 'FAILED' })).resolves.toBe(false);
      const finished = await prisma.post.findUniqueOrThrow({ where: { id: postId } });
      expect(finished.status).toBe('PARTIAL_PUBLISHED');
      expect(finished.publishedAt?.toISOString()).toBe(at);
      expect(mineOnly(await reminder.listSettleablePosts({ finishedSince: before, limit: 500 }), [postId, waitingId])).toEqual([]);
    });

    it('removes a waiting row not pushed yet', async () => {
      const userId = await member();
      const postId = await reminderPostId(userId);
      await expect(reminder.deletePending({ postId, platform: 'FACEBOOK_REELS' })).resolves.toBe(true);
      await expect(reminder.deletePending({ postId, platform: 'FACEBOOK_REELS' })).resolves.toBe(false);
      expect((await reminder.listForPost(postId)).map((row) => row.platform)).toEqual(['INSTAGRAM_REELS']);
      await reminder.ensurePending({ postId, userId, platforms: ['INSTAGRAM_REELS', 'FACEBOOK_REELS'], dueAt: new Date().toISOString() });
      expect((await reminder.listForPost(postId)).map((row) => row.platform).sort()).toEqual(['FACEBOOK_REELS', 'INSTAGRAM_REELS']);
    });
  });

  describe('posting workers never take a reminder post', () => {
    it('refuses both publish claims and leaves reminder posts out of the due, publishing and recovery reads', async () => {
      const userId = await member();
      const queued = await reminderPostId(userId);
      const runAt = new Date().toISOString();
      await expect(posts.claimForPublish({ postId: queued, expectedRunAt: runAt })).resolves.toBe(false);
      await expect(posts.claimForPublishWithSchedule({ postId: queued, expectedRunAt: runAt })).resolves.toBeUndefined();
      expect(await prisma.post.findUniqueOrThrow({ where: { id: queued } })).toMatchObject({ status: 'QUEUED' });
      expect(mineOnly(await posts.listDue({ now: later(minuteMs), limit: 500 }), [queued])).toEqual([]);

      // A legacy post (no publishProvider) is still claimed.
      const legacy = await prisma.post.create({ data: {
        userId, caption: 'Legacy fixture', videoS3Key: `uploads/${userId}/legacy.mp4`, selectedPlatforms: ['TIKTOK'], status: 'QUEUED'
      } });
      await expect(posts.claimForPublish({ postId: legacy.id, expectedRunAt: runAt })).resolves.toBe(true);

      const pushed = await reminderPostId(userId);
      await reminder.markNotified({ postId: pushed, userId, now: runAt, expiresAt: later(7 * dayMs) });
      // updatedAt is the claim time; ask for claims made before a later time.
      const ids = (await posts.listPublishing()).map((post) => post.id);
      expect(ids).toContain(legacy.id);
      expect(ids).not.toContain(pushed);
      const interrupted = await posts.listInterruptedPublishes!({ claimedBefore: later(dayMs), limit: 500 });
      expect(mineOnly(interrupted, [pushed, legacy.id]).map((post) => post.id)).toEqual([legacy.id]);
      // Finalizing is for provider posts only; a legacy post is left alone.
      await expect(posts.finalizeProviderPublish!({ postId: legacy.id, status: 'FAILED' })).resolves.toBe(false);
    });

    it('keeps NULL-provider and direct TikTok rows in the overdue outbox and leaves reminder rows out', async () => {
      const userId = await member();
      const past = new Date(Date.now() - dayMs);
      const postProxy = await prisma.post.create({ data: {
        userId, caption: 'Outbox fixture', videoS3Key: `uploads/${userId}/outbox.mp4`, status: 'QUEUED', publishProvider: 'POSTPROXY',
        selectedPlatforms: ['YOUTUBE_SHORTS', 'TIKTOK', 'INSTAGRAM_REELS'],
        platformPublishes: { create: [
          { platform: 'YOUTUBE_SHORTS', status: 'PENDING', providerDueAt: past, providerNextAttemptAt: past },
          { platform: 'TIKTOK', status: 'PENDING', providerDueAt: past, providerNextAttemptAt: past, deliveryProvider: 'TIKTOK' },
          // Never written by the app on a POSTPROXY post: proves the row filter itself.
          { platform: 'INSTAGRAM_REELS', status: 'PENDING', providerDueAt: past, deliveryProvider: 'REMINDER' }
        ] }
      } });
      const reminderId = await reminderPostId(userId);
      await prisma.platformPublish.updateMany({ where: { postId: reminderId }, data: { providerDueAt: past } });

      const overdue = mineOnly(await provider.listOverdueOutbox({ dueBefore: new Date().toISOString(), limit: 500 }), [postProxy.id, reminderId]);
      expect(overdue.map((row) => [row.postId, row.platform]).sort()).toEqual([
        [postProxy.id, 'TIKTOK'], [postProxy.id, 'YOUTUBE_SHORTS']
      ].sort());
    });
  });

  describe('runner on real PostgreSQL', () => {
    it('pushes a bound channel, fails a removed one with its unit back, and settles after the member answers', async () => {
      const userId = await member();
      const saved = await connections.saveReminderConnection!({
        userId, platform: 'INSTAGRAM_REELS', setNumber: 1, displayName: 'Shop IG', accountKind: 'PERSONAL', mode: 'create'
      });
      if (saved.status !== 'saved') throw new Error('Expected a saved channel');
      const now = new Date().toISOString();
      const created = await posts.createWithinMonthlyLimit({
        userId, caption: 'Runner fixture', videoS3Key: `uploads/${userId}/${randomUUID()}/clip.mp4`,
        platforms: ['INSTAGRAM_REELS', 'FACEBOOK_REELS'], publishProvider: 'REMINDER', monthlyPostUnitLimit: 50, now,
        platformTargets: {
          INSTAGRAM_REELS: { accountId: saved.connection.postPeerAccountId, connectedAt: now },
          // A channel removed before the post time.
          FACEBOOK_REELS: { accountId: `reminder:${randomUUID()}`, connectedAt: now }
        }
      });
      if (!created.ok) throw new Error('Expected a post');
      const postId = created.post.id;
      expect(await used(userId)).toBe(2);

      const notify = vi.fn(async (_input: { userId: string; postId: string; platforms: readonly Platform[] }) => {});
      const settlePost = createReminderPostSettler({ postStore: posts, reminderStore: reminder });
      const runner = createReminderPublishing({
        postStore: posts, reminderStore: reminder, socialConnectionStore: connections, notify, settlePost,
        assertOwnerActive: async () => {}, runWithOwnerLifetime: async (_ownerId, operation) => operation(),
        batchSize: 500
      });
      await runner.notifyDueOnce();

      expect(notify.mock.calls.map(([input]) => input).filter((input) => input.postId === postId))
        .toEqual([{ userId, postId, platforms: ['INSTAGRAM_REELS'] }]);
      expect(await rowOf(postId, 'FACEBOOK_REELS')).toMatchObject({
        status: 'FAILED', errorMessage: 'REMINDER_CHANNEL_REMOVED', providerRefundable: true, memberNotifiedAt: null
      });
      expect((await rowOf(postId, 'INSTAGRAM_REELS')).memberNotifiedAt).not.toBeNull();
      // Waiting for the member: not settled, nothing refunded yet.
      expect(await prisma.post.findUniqueOrThrow({ where: { id: postId } })).toMatchObject({ status: 'PUBLISHING', refundedPlatforms: [] });

      await expect(reminder.finish({ postId, platform: 'INSTAGRAM_REELS', result: 'NOT_POSTED', at: new Date().toISOString(),
        errorMessage: 'REMINDER_NOT_POSTED' })).resolves.toBe(true);
      await settlePost(postId, userId);
      await settlePost(postId, userId);

      expect(await prisma.post.findUniqueOrThrow({ where: { id: postId } })).toMatchObject({
        status: 'FAILED', refundedPlatforms: ['FACEBOOK_REELS']
      });
      // The undelivered channel's unit came back; NOT_POSTED keeps its unit.
      expect(await used(userId)).toBe(1);
      expect(await prisma.monthlyPostUnitReturn.count({ where: { userId } })).toBe(1);
    });
  });

  describe('device capabilities', () => {
    it('saves, replaces and reads the capabilities of a device token', async () => {
      const userId = await member();
      const token = `reminder-device-${randomUUID()}`;
      expect(await devices.register({ userId, token, platform: 'ANDROID', language: 'th', capabilities: ['reminders'] }))
        .toMatchObject({ capabilities: ['reminders'] });
      expect(await devices.listForUser(userId)).toEqual([expect.objectContaining({ token, capabilities: ['reminders'] })]);
      expect(await prisma.deviceToken.findUniqueOrThrow({ where: { token } })).toMatchObject({ capabilities: ['reminders'] });

      // An older app registers the same token without capabilities.
      expect(await devices.register({ userId, token, platform: 'ANDROID', language: 'th' })).toMatchObject({ capabilities: [] });
      expect(await prisma.deviceToken.findUniqueOrThrow({ where: { token } })).toMatchObject({ capabilities: [] });

      // A row written without the column (rows from before the migration get its default).
      const oldToken = `reminder-device-old-${randomUUID()}`;
      await prisma.$executeRaw`INSERT INTO "DeviceToken" ("id", "userId", "token", "updatedAt")
        VALUES (${randomUUID()}, ${userId}, ${oldToken}, timezone('UTC', now()))`;
      expect((await devices.listForUser(userId)).find((device) => device.token === oldToken)).toMatchObject({ capabilities: [] });
    });
  });
});
