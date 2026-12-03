import { randomUUID } from 'node:crypto';
import { PrismaClient } from '@prisma/client';
import { afterAll, describe, expect, it } from 'vitest';

import {
  createPrismaSocialConnectionRepository,
  type PrismaSocialConnectionClient
} from '../socialConnections/prismaSocialConnectionRepository.js';
import type { SocialConnectionPlatform } from '../socialConnections/socialConnectionStore.js';
import { createPrismaUserRepository, type PrismaUserClient } from '../users/prismaUserRepository.js';
import { createPaidAccessEndReader } from './paidAccessEnd.js';
import { createPrismaPostProxyGroupCleanupState } from './postProxyGroupCleanupState.js';
import {
  createPrismaExtraAccountSetRepository,
  type PrismaExtraAccountSetClient
} from '../billing/prismaExtraAccountSetRepository.js';
import { createExtraAccountSetRefresher } from '../billing/extraAccountSetReconcile.js';
import type { RevenueCatSubscriptionRecord } from '../billing/revenueCatSubscriberClient.js';
import { readServerConfig } from '../../config/env.js';
import { createFakePostProxyClient } from './fakePostProxyClient.js';
import { createPostProxyGroupCleanupSweeper } from './postProxyGroupCleanup.js';

// Synthetic local fixtures only. Refuse app databases and external hosts.
const databaseUrl = process.env.POSTDEE_POSTPROXY_DB_TEST_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.protocol !== 'postgresql:' || url.hostname !== '127.0.0.1' || url.port !== '55483' ||
      url.pathname !== '/postdee_postproxy_test') {
    throw new Error('PostProxy group cleanup DB tests require the dedicated loopback fixture on port 55483');
  }
}

const hourMs = 60 * 60_000;

// Automatic PostProxy group cleanup (SOCIAL_GROUP_CLEANUP) against real
// PostgreSQL: the cleanup listing, its state writes, removing a set's group
// with its PostProxy rows, and the activity read. The listing without an
// owner is global, so checks look only at this fixture's owners.
describe.skipIf(!databaseUrl).sequential('PostProxy group cleanup on real PostgreSQL', () => {
  const prisma = new PrismaClient({
    datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55483/postdee_postproxy_test' } }
  });
  const store = createPrismaSocialConnectionRepository({ prisma: prisma as unknown as PrismaSocialConnectionClient });
  const users = createPrismaUserRepository({ prisma: prisma as unknown as PrismaUserClient });
  const userIds: string[] = [];
  // A shared prefix keeps this run's owners together in userId order.
  const runPrefix = `cleanup-fixture-${randomUUID()}`;

  const member = async (suffix: string = randomUUID()) => {
    const userId = `${runPrefix}-${suffix}`;
    userIds.push(userId);
    await prisma.user.create({ data: { id: userId, firebaseUid: userId, email: `${userId}@example.test` } });
    return userId;
  };
  const group = async (userId: string, setNumber: number) =>
    store.savePostProxyGroup!({ userId, setNumber, groupId: `grp-${randomUUID()}` });
  const connection = (userId: string, setNumber: number, platform: SocialConnectionPlatform, provider: 'POSTPROXY' | 'POSTPEER') =>
    prisma.socialConnection.create({ data: {
      userId, setNumber, platform, provider, postPeerAccountId: `${provider.toLowerCase()}-${randomUUID()}`,
      externalAccountId: `${platform.toLowerCase()}-${randomUUID()}`
    } });
  const attempt = (userId: string, setNumber: number, platform: SocialConnectionPlatform, profileId: string,
    provider: 'POSTPROXY' | 'POSTPEER' = 'POSTPROXY') => prisma.socialConnectAttempt.create({ data: {
    userId, setNumber, platform, profileId, provider, nonceHash: `nonce-${randomUUID()}`, baselineIntegrationIds: [],
    expiresAt: new Date(Date.now() + hourMs),
    ...(provider === 'POSTPROXY' ? { returnTokenHash: `return-${randomUUID()}`, returnTarget: 'android-staging' } : {})
  } });
  const mine = <T extends { userId: string }>(rows: T[]) => rows.filter((row) => row.userId.startsWith(runPrefix));

  afterAll(async () => {
    await prisma.user.deleteMany({ where: { id: { in: userIds } } });
    await prisma.managedUploadOwner.deleteMany({ where: { ownerId: { in: userIds } } });
    await prisma.$disconnect();
  });

  it('lists groups by owner then set, one owner at a time or page by page after an owner', async () => {
    const [first, second, third] = [await member('a'), await member('b'), await member('c')];
    const created = {
      first3: await group(first, 3), first1: await group(first, 1), second2: await group(second, 2),
      third1: await group(third, 1), third2: await group(third, 2)
    };

    const all = mine(await store.listPostProxyGroupsForCleanup!({ limit: 1000 }));
    expect(all.map((row) => [row.userId, row.setNumber])).toEqual([
      [first, 1], [first, 3], [second, 2], [third, 1], [third, 2]
    ]);
    // Nothing pending on a fresh group: only the identity fields are set.
    expect(all[0]).toEqual({
      userId: first, setNumber: 1, groupId: created.first1.groupId, createdAt: created.first1.createdAt
    });

    expect((await store.listPostProxyGroupsForCleanup!({ userId: second, limit: 10 })).map((row) => row.groupId))
      .toEqual([created.second2.groupId]);
    // A limit cuts through an owner's sets; the owner filter wins over a cursor.
    expect((await store.listPostProxyGroupsForCleanup!({ userId: third, limit: 1 })).map((row) => row.setNumber)).toEqual([1]);
    expect((await store.listPostProxyGroupsForCleanup!({ userId: first, afterUserId: third, limit: 10 })).map((row) => row.setNumber))
      .toEqual([1, 3]);
    expect(await store.listPostProxyGroupsForCleanup!({ userId: first, limit: 0 })).toEqual([]);

    const afterFirst = mine(await store.listPostProxyGroupsForCleanup!({ afterUserId: first, limit: 1000 }));
    expect(afterFirst.map((row) => [row.userId, row.setNumber])).toEqual([[second, 2], [third, 1], [third, 2]]);
    expect(mine(await store.listPostProxyGroupsForCleanup!({ afterUserId: third, limit: 1000 }))).toEqual([]);
    // Paging with a small limit visits every owner in order.
    const visited: string[] = [];
    let cursor: string | undefined = `${runPrefix}-`;
    for (let page = 0; page < 10 && cursor !== undefined; page += 1) {
      const rows: Array<{ userId: string; setNumber: number }> = mine(
        await store.listPostProxyGroupsForCleanup!({ afterUserId: cursor, limit: 2 }));
      visited.push(...rows.map((row) => `${row.userId}:${row.setNumber}`));
      cursor = rows.length >= 2 ? rows.at(-1)!.userId : undefined;
    }
    expect(new Set(visited.map((entry) => entry.split(':')[0]))).toEqual(new Set([first, second, third]));
  });

  it('writes, keeps and clears cleanup state only while the set still names the group', async () => {
    const userId = await member();
    const saved = await group(userId, 1);
    const key = { userId, setNumber: 1, groupId: saved.groupId };
    const read = async () => (await store.listPostProxyGroupsForCleanup!({ userId, limit: 10 }))[0]!;
    const lockedSince = '2026-11-01T01:02:03.456Z';
    const warnedAt = '2026-11-05T00:00:00.000Z';

    await expect(store.updatePostProxyGroupCleanup!({ ...key, patch: { lockedSince } })).resolves.toBe(true);
    expect(await read()).toMatchObject({ lockedSince });
    expect(await read()).not.toHaveProperty('unhealthySince');

    // A missing key keeps a field; every field round-trips exactly.
    await expect(store.updatePostProxyGroupCleanup!({ ...key, patch: {
      unhealthySince: '2026-11-02T00:00:00.000Z', cleanupWarnedAt: warnedAt, cleanupWarnReason: 'SET_LOCKED'
    } })).resolves.toBe(true);
    expect(await read()).toEqual({
      userId, setNumber: 1, groupId: saved.groupId, createdAt: saved.createdAt, lockedSince,
      unhealthySince: '2026-11-02T00:00:00.000Z', cleanupWarnedAt: warnedAt, cleanupWarnReason: 'SET_LOCKED'
    });
    const stored = await prisma.postProxyProfileGroup.findUniqueOrThrow({ where: { userId_setNumber: { userId, setNumber: 1 } } });
    expect(stored.lockedSince?.toISOString()).toBe(lockedSince);

    // null clears a field. (The sweeper never sends an empty patch.)
    await expect(store.updatePostProxyGroupCleanup!({ ...key, patch: { cleanupWarnedAt: null, cleanupWarnReason: null } }))
      .resolves.toBe(true);
    expect(await read()).toEqual({
      userId, setNumber: 1, groupId: saved.groupId, createdAt: saved.createdAt, lockedSince,
      unhealthySince: '2026-11-02T00:00:00.000Z'
    });
    await expect(store.updatePostProxyGroupCleanup!({ ...key, patch: { lockedSince: null, unhealthySince: null } }))
      .resolves.toBe(true);
    expect(await read()).toEqual({ userId, setNumber: 1, groupId: saved.groupId, createdAt: saved.createdAt });

    // A reason without a warning time, or an unknown stored reason, reads as not warned.
    await prisma.postProxyProfileGroup.update({
      where: { userId_setNumber: { userId, setNumber: 1 } }, data: { cleanupWarnReason: 'SET_LOCKED' }
    });
    expect(await read()).not.toHaveProperty('cleanupWarnReason');
    await prisma.postProxyProfileGroup.update({
      where: { userId_setNumber: { userId, setNumber: 1 } }, data: { cleanupWarnedAt: new Date(warnedAt), cleanupWarnReason: 'LEGACY' }
    });
    expect(await read()).toMatchObject({ cleanupWarnedAt: warnedAt });
    expect(await read()).not.toHaveProperty('cleanupWarnReason');

    // Another group id, set or owner: nothing written.
    await expect(store.updatePostProxyGroupCleanup!({ ...key, groupId: 'grp-other', patch: { lockedSince } })).resolves.toBe(false);
    await expect(store.updatePostProxyGroupCleanup!({ ...key, setNumber: 2, patch: { lockedSince } })).resolves.toBe(false);
    await expect(store.updatePostProxyGroupCleanup!({ ...key, userId: 'someone-else', patch: { lockedSince } })).resolves.toBe(false);
    expect(await read()).not.toHaveProperty('lockedSince');
  });

  it('removes only the set group with its PostProxy connections and attempts, keeping PostPeer rows and other sets', async () => {
    const userId = await member();
    const other = await member();
    const set1 = await group(userId, 1);
    const set2 = await group(userId, 2);
    const otherSet1 = await group(other, 1);
    await connection(userId, 1, 'TIKTOK', 'POSTPROXY');
    await connection(userId, 1, 'YOUTUBE_SHORTS', 'POSTPROXY');
    const postPeerInSet = await connection(userId, 1, 'INSTAGRAM_REELS', 'POSTPEER');
    const set2Connection = await connection(userId, 2, 'TIKTOK', 'POSTPROXY');
    const otherConnection = await connection(other, 1, 'TIKTOK', 'POSTPROXY');
    await attempt(userId, 1, 'FACEBOOK_REELS', set1.groupId);
    const set2Attempt = await attempt(userId, 2, 'INSTAGRAM_REELS', set2.groupId);
    const postPeerAttempt = await attempt(userId, 1, 'TIKTOK', `postpeer-profile-${randomUUID()}`, 'POSTPEER');
    const otherAttempt = await attempt(other, 1, 'FACEBOOK_REELS', otherSet1.groupId);
    await prisma.socialAccountSet.create({ data: { userId, setNumber: 1, name: 'Shop' } });

    // A stale group id removes nothing.
    await expect(store.removePostProxyGroupSet!({ userId, setNumber: 1, groupId: set2.groupId })).resolves.toBe(false);
    await expect(store.removePostProxyGroupSet!({ userId: other, setNumber: 1, groupId: set1.groupId })).resolves.toBe(false);
    expect(await prisma.socialConnection.count({ where: { userId, setNumber: 1 } })).toBe(3);

    await expect(store.removePostProxyGroupSet!({ userId, setNumber: 1, groupId: set1.groupId })).resolves.toBe(true);
    await expect(store.removePostProxyGroupSet!({ userId, setNumber: 1, groupId: set1.groupId })).resolves.toBe(false);

    expect((await store.listPostProxyGroups!(userId)).map((row) => row.groupId)).toEqual([set2.groupId]);
    expect((await prisma.socialConnection.findMany({ where: { userId }, orderBy: { setNumber: 'asc' } })).map((row) => row.id))
      .toEqual([postPeerInSet.id, set2Connection.id]);
    expect((await prisma.socialConnectAttempt.findMany({ where: { userId } })).map((row) => row.nonceHash).sort())
      .toEqual([set2Attempt.nonceHash, postPeerAttempt.nonceHash].sort());
    // The set's name stays.
    expect(await prisma.socialAccountSet.findUnique({ where: { userId_setNumber: { userId, setNumber: 1 } } }))
      .toMatchObject({ name: 'Shop' });
    // Another member is untouched.
    expect(await store.listPostProxyGroups!(other)).toHaveLength(1);
    expect(await prisma.socialConnection.findUnique({ where: { id: otherConnection.id } })).not.toBeNull();
    expect(await prisma.socialConnectAttempt.findUnique({ where: { nonceHash: otherAttempt.nonceHash } })).not.toBeNull();

    // A new group can be saved for the set afterwards.
    const replacement = await group(userId, 1);
    expect(replacement.groupId).not.toBe(set1.groupId);
  });

  it('never leaves a reconnect that raced the removal in a set without a group', async () => {
    const userId = await member();
    const outcomes: string[] = [];
    for (let round = 0; round < 6; round += 1) {
      const saved = await group(userId, 1);
      const nonceHash = `nonce-${randomUUID()}`;
      await store.beginConnectAttempt({
        userId, platform: 'TIKTOK', setNumber: 1, profileId: saved.groupId, nonceHash, baselineIntegrationIds: [],
        expiresAt: new Date(Date.now() + hourMs).toISOString(), provider: 'POSTPROXY',
        returnTokenHash: `return-${randomUUID()}`, returnTarget: 'android-staging'
      });
      const complete = () => store.completeConnectAttempt({
        userId, platform: 'TIKTOK', setNumber: 1, profileId: saved.groupId, nonceHash, now: new Date().toISOString(),
        integration: { postPeerAccountId: `prof-${randomUUID()}`, externalAccountId: `tiktok-${randomUUID()}`, provider: 'POSTPROXY' }
      });
      const remove = () => store.removePostProxyGroupSet!({ userId, setNumber: 1, groupId: saved.groupId });
      const [completed, removed] = round % 2 === 0
        ? await Promise.all([complete(), remove()])
        : (await Promise.all([remove(), complete()])).reverse() as [Awaited<ReturnType<typeof complete>>, boolean];

      expect(removed).toBe(true);
      outcomes.push(completed ? 'completed-then-removed' : 'removed-first');
      // Whichever ran first, the set holds no group, PostProxy connection or attempt.
      expect(await prisma.postProxyProfileGroup.count({ where: { userId } })).toBe(0);
      expect(await prisma.socialConnection.count({ where: { userId, provider: 'POSTPROXY' } })).toBe(0);
      expect(await prisma.socialConnectAttempt.count({ where: { userId } })).toBe(0);
    }
    expect(outcomes).toHaveLength(6);
  });

  it('stores a warning once (compare-and-set) with its delete time, and tells live connect attempts', async () => {
    const userId = await member();
    const saved = await group(userId, 1);
    const key = { userId, setNumber: 1, groupId: saved.groupId };
    const warning = {
      cleanupWarnedAt: '2026-11-05T00:00:00.000Z', cleanupWarnReason: 'SET_LOCKED' as const,
      cleanupDeleteAfter: '2026-11-08T00:00:00.000Z'
    };
    await expect(store.updatePostProxyGroupCleanup!({ ...key, patch: { emptySeenAt: '2026-11-04T00:00:00.000Z' } })).resolves.toBe(true);
    // Two instances race to store the same warning: one wins.
    const results = await Promise.all([
      store.updatePostProxyGroupCleanup!({ ...key, onlyIfNotWarned: true, patch: warning }),
      store.updatePostProxyGroupCleanup!({ ...key, onlyIfNotWarned: true, patch: { ...warning, cleanupWarnedAt: '2026-11-05T00:00:01.000Z' } })
    ]);
    expect(results.filter(Boolean)).toHaveLength(1);
    expect((await store.listPostProxyGroupsForCleanup!({ userId, limit: 10 }))[0]).toMatchObject({
      emptySeenAt: '2026-11-04T00:00:00.000Z', cleanupWarnReason: 'SET_LOCKED', cleanupDeleteAfter: '2026-11-08T00:00:00.000Z'
    });

    const now = new Date().toISOString();
    await expect(store.hasLivePostProxyConnectAttempt!({ userId, groupId: saved.groupId, now })).resolves.toBe(false);
    await attempt(userId, 1, 'YOUTUBE_SHORTS', saved.groupId);
    await expect(store.hasLivePostProxyConnectAttempt!({ userId, groupId: saved.groupId, now })).resolves.toBe(true);
    await expect(store.hasLivePostProxyConnectAttempt!({
      userId, groupId: saved.groupId, now: new Date(Date.now() + 2 * hourMs).toISOString()
    })).resolves.toBe(false);
  });

  it('keeps the cleanup cursor and admin records, and account deletion removes the records', async () => {
    const userId = await member();
    const state = createPrismaPostProxyGroupCleanupState(prisma);
    const previous = await state.readCursor();
    try {
      await state.writeCursor(userId);
      await expect(state.readCursor()).resolves.toBe(userId);
      await state.writeCursor(undefined);
      await expect(state.readCursor()).resolves.toBeUndefined();
    } finally {
      await state.writeCursor(previous);
    }
    await state.recordEvent({
      userId, setNumber: 2, action: 'WARNED', reason: 'SET_LOCKED',
      deleteAfter: '2026-11-08T00:00:00.000Z', createdAt: '2026-11-05T00:00:00.000Z'
    });
    expect(await prisma.socialGroupCleanupEvent.findMany({ where: { userId }, select: { setNumber: true, action: true, deleteAfter: true } }))
      .toEqual([{ setNumber: 2, action: 'WARNED', deleteAfter: new Date('2026-11-08T00:00:00.000Z') }]);
    await prisma.user.delete({ where: { id: userId } });
    expect(await prisma.socialGroupCleanupEvent.count({ where: { userId } })).toBe(0);
  });

  it('reads when paid access ended from the stored subscription', async () => {
    const userId = await member();
    const read = createPaidAccessEndReader({ subscriptions: prisma.subscription });
    await expect(read(userId)).resolves.toBeUndefined();
    await prisma.subscription.create({ data: {
      userId, plan: 'PRO', status: 'PAST_DUE', currentPeriodEnd: new Date('2030-01-01T00:00:00.000Z')
    } });
    await expect(read(userId)).resolves.toBe('2030-01-01T00:00:00.000Z');
  });

  it('reads activity as stored, in UTC, and nothing for a missing member', async () => {
    const userId = await member();
    const fresh = await users.readActivity!(userId);
    expect(fresh).not.toHaveProperty('lastActiveAt');
    expect(Math.abs(Date.parse(fresh!.updatedAt) - Date.now())).toBeLessThan(60_000);

    const at = new Date('2026-11-20T10:11:12.345Z');
    await expect(users.recordActivity!(userId, at)).resolves.toBe(true);
    const activity = await users.readActivity!(userId);
    expect(activity?.lastActiveAt).toBe(at.toISOString());
    expect(activity?.updatedAt).toBe((await prisma.user.findUniqueOrThrow({ where: { id: userId } })).updatedAt.toISOString());

    await expect(users.readActivity!('missing-member')).resolves.toBeUndefined();
  });

  it('rule 4: re-reads RevenueCat, then warns and deletes a bought extra set that is not renewed, with the stored reason and records', async () => {
    const userId = await member();
    const startedAt = Date.parse('2026-11-24T10:00:00.000Z');
    let current = startedAt;
    const now = () => new Date(current);
    const fake = createFakePostProxyClient({ now });
    const extraSets = createPrismaExtraAccountSetRepository({ prisma: prisma as unknown as PrismaExtraAccountSetClient });
    const periodEnd = startedAt + 2 * 24 * hourMs;
    // What RevenueCat reports; every cleanup read goes through the Prisma store.
    const remote: RevenueCatSubscriptionRecord = { productId: 'postdee_extra_sets_1_monthly',
      expiresAt: new Date(periodEnd).toISOString(), willRenew: false, billingIssue: false, refunded: false,
      isSandbox: true, store: 'TEST_STORE' };
    const loadSubscriber = async () => ({ observedAtMs: current, activeEntitlements: [], subscriptions: [remote] });
    const refresh = createExtraAccountSetRefresher({ store: extraSets, subscriberClient: { loadSubscriber },
      config: readServerConfig({ REVENUECAT_SUBSCRIPTION_ENVIRONMENT: 'SANDBOX' }) });
    current = startedAt - hourMs;
    await refresh(userId);
    current = startedAt;
    // Account sets are buy-only (2026-11-24): the plan covers set 1, so the
    // one bought extra set is set 2.
    for (const setNumber of [1, 2]) {
      const remote = await fake.createProfileGroup({ name: `${userId}:${setNumber}`, idempotencyKey: `${userId}:${setNumber}` });
      await store.savePostProxyGroup!({ userId, setNumber, groupId: remote.id });
      const profile = fake.simulateConnection({ groupId: remote.id, platform: 'tiktok', platformId: `tiktok-${setNumber}-${randomUUID()}` });
      await store.upsert({ userId, platform: 'TIKTOK', setNumber, provider: 'POSTPROXY', postPeerAccountId: profile.id,
        externalAccountId: profile.platformId ?? `tiktok-${setNumber}` });
    }
    const notices: Array<{ stage: string; reason: string; setNumber: number }> = [];
    const sweeper = createPostProxyGroupCleanupSweeper({
      mode: 'on',
      client: fake,
      store: {
        // Only this fixture's owner: the listing without an owner is global.
        listPostProxyGroupsForCleanup: (input) => store.listPostProxyGroupsForCleanup!({ ...input, userId }),
        updatePostProxyGroupCleanup: store.updatePostProxyGroupCleanup!,
        removePostProxyGroupSet: store.removePostProxyGroupSet!,
        hasLivePostProxyConnectAttempt: store.hasLivePostProxyConnectAttempt!,
        listConnections: store.listConnections,
        listAccountSets: store.listAccountSets
      },
      userStore: users,
      postStore: { list: async () => [] },
      cancelPendingPlatformPosts: async () => ({ removedPosts: 0, trimmedPosts: 0 }),
      notify: async (notice) => { notices.push(notice); },
      readOwnerPlan: async () => 'PRO',
      readExtraAccountSets: extraSets.read,
      refreshExtraAccountSets: refresh,
      state: createPrismaPostProxyGroupCleanupState(prisma as never),
      multiAccountEnabled: true,
      assertOwnerActive: async () => undefined,
      runWithOwnerLifetime: async (_ownerId, operation) => operation(),
      now,
      log: () => undefined
    });

    await sweeper.runOnce();
    const warned = await store.listPostProxyGroupsForCleanup!({ userId, limit: 10 });
    expect(warned.map((row) => [row.setNumber, row.cleanupWarnReason ?? null])).toEqual([[1, null], [2, 'EXTRA_SET_ENDED']]);
    expect(warned[1]).toMatchObject({ cleanupDeleteAfter: new Date(periodEnd).toISOString() });
    expect(notices).toEqual([expect.objectContaining({ stage: 'warning', reason: 'EXTRA_SET_ENDED', setNumber: 2 })]);

    current = periodEnd + hourMs;
    await sweeper.runOnce();
    // The stored row passed its end without a webhook: the fresh read wrote the end.
    expect(await extraSets.read(userId)).toMatchObject({ status: 'EXPIRED', lapsedFromSets: 1,
      lapsedAt: new Date(periodEnd).toISOString() });
    expect((await store.listPostProxyGroupsForCleanup!({ userId, limit: 10 })).map((row) => row.setNumber)).toEqual([1]);
    expect(await prisma.socialConnection.count({ where: { userId, setNumber: 2 } })).toBe(0);
    expect((await prisma.socialGroupCleanupEvent.findMany({ where: { userId }, orderBy: { createdAt: 'asc' },
      select: { setNumber: true, action: true, reason: true } }))).toEqual([
      { setNumber: 2, action: 'WARNED', reason: 'EXTRA_SET_ENDED' },
      { setNumber: 2, action: 'REMOVED', reason: 'EXTRA_SET_ENDED' }
    ]);
    expect(notices.at(-1)).toMatchObject({ stage: 'removed', reason: 'EXTRA_SET_ENDED', setNumber: 2 });
  });
});
