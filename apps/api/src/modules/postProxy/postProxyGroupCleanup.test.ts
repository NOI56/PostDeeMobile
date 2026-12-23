import { describe, expect, it, vi } from 'vitest';
import type { AutomaticPlatform } from '../reminders/reminderChannels.js';

import type { ExtraAccountSetSubscription } from '../billing/extraAccountSetStore.js';
import type { NotifySocialAccountSetCleanup } from '../notifications/postProxyGroupCleanupNotifier.js';
import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import { createPendingPlatformPostCanceller, type CancelPendingPlatformPosts } from '../posts/pendingPlatformPostCanceller.js';
import { buildPlatformTarget } from '../posts/platformTargets.js';
import { createPostStore, type Platform, type QueuedPost } from '../posts/postStore.js';
import {
  createInMemorySocialConnectionStore,
  type SocialConnectionPlatform
} from '../socialConnections/socialConnectionStore.js';
import type { SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { createUserStore } from '../users/userStore.js';
import { createFakePostProxyClient } from './fakePostProxyClient.js';
import { PostProxyApiError, PostProxyRequestError, type PostProxyClient, type PostProxyPlatform } from './postProxyClient.js';
import {
  createPostProxyGroupCleanupSweeper,
  hashCleanupOwner,
  type PaidPlanEndCleanupScope
} from './postProxyGroupCleanup.js';
import { createInMemoryPostProxyGroupCleanupState } from './postProxyGroupCleanupState.js';
import { createPostProxyPostSync } from './postProxyPostSync.js';
import { createPostProxyPublishing } from './postProxyPublishing.js';

const startedAt = Date.parse('2026-11-22T10:00:00.000Z');
const day = 24 * 60 * 60 * 1000;
const hour = 60 * 60 * 1000;
// Automatic platforms only.
const slugs = {
  TIKTOK: 'tiktok', YOUTUBE_SHORTS: 'youtube', INSTAGRAM_REELS: 'instagram', FACEBOOK_REELS: 'facebook',
  THREADS: 'threads'
} as Record<SocialConnectionPlatform, PostProxyPlatform>;

type CleanupClient = Pick<PostProxyClient, 'listProfiles' | 'getProfileGroup' | 'deleteProfileGroup'>;

const createHarness = async ({
  plan = 'PRO' as SubscriptionPlan,
  multiAccountEnabled = true,
  mode = 'on' as 'on' | 'dry_run',
  scope,
  paidAccessEnd,
  client,
  state = createInMemoryPostProxyGroupCleanupState(),
  batchSize
}: {
  plan?: SubscriptionPlan;
  multiAccountEnabled?: boolean;
  mode?: 'on' | 'dry_run';
  scope?: PaidPlanEndCleanupScope;
  // When paid access ended (readPaidAccessEnd); missing = never paid.
  paidAccessEnd?: number;
  client?: (fake: ReturnType<typeof createFakePostProxyClient>) => CleanupClient;
  state?: ReturnType<typeof createInMemoryPostProxyGroupCleanupState>;
  batchSize?: number;
} = {}) => {
  let current = startedAt;
  const now = () => new Date(current);
  const fake = createFakePostProxyClient({ now });
  const store = createInMemorySocialConnectionStore({ now: () => now().toISOString() });
  const userStore = createUserStore({ now: () => now().toISOString() });
  const posts: QueuedPost[] = [];
  const postStore = { list: vi.fn(async (filter?: { userId?: string }) => posts.filter((post) => post.userId === filter?.userId)) };
  const plans = new Map<string, SubscriptionPlan>();
  const paidEnds = new Map<string, number>();
  // Bought extra account sets per member: every plan includes one set since
  // 2026-11-24, so a second usable set is a bought one.
  const extraSets = new Map<string, ExtraAccountSetSubscription>();
  const notify = vi.fn<NotifySocialAccountSetCleanup>(async () => undefined);
  const cancel = vi.fn<CancelPendingPlatformPosts>(async () => ({ removedPosts: 0, trimmedPosts: 0 }));
  const log = vi.fn();
  const createSweeper = (overrides: Partial<Parameters<typeof createPostProxyGroupCleanupSweeper>[0]> = {}) =>
    createPostProxyGroupCleanupSweeper({
      mode,
      client: client ? client(fake) : fake,
      store: store as Parameters<typeof createPostProxyGroupCleanupSweeper>[0]['store'],
      userStore,
      postStore,
      cancelPendingPlatformPosts: cancel,
      notify,
      readOwnerPlan: async (userId) => plans.get(userId) ?? plan,
      readExtraAccountSets: async (userId) => extraSets.get(userId),
      readPaidAccessEnd: async (userId) => {
        const ended = paidEnds.get(userId) ?? paidAccessEnd;
        return ended === undefined ? undefined : new Date(ended).toISOString();
      },
      state,
      multiAccountEnabled,
      assertOwnerActive: async () => undefined,
      runWithOwnerLifetime: async (_ownerId, operation) => operation(),
      now,
      log,
      ...(scope ? { scope } : {}),
      ...(batchSize ? { batchSize } : {}),
      ...overrides
    });
  const sweeper = createSweeper();

  const groupIds = new Map<string, string>();
  const ensureGroup = async (setNumber: number, userId = 'seller') => {
    const key = `${userId}:${setNumber}`;
    let groupId = groupIds.get(key);
    if (!groupId) {
      await userStore.ensure({ id: userId, provider: 'mock' });
      groupId = (await fake.createProfileGroup({ name: key, idempotencyKey: key })).id;
      groupIds.set(key, groupId);
      await store.savePostProxyGroup!({ userId, setNumber, groupId });
    }
    return groupId;
  };
  const connect = async (platform: SocialConnectionPlatform, setNumber = 1, userId = 'seller') => {
    const groupId = await ensureGroup(setNumber, userId);
    const profile = fake.simulateConnection({ groupId, platform: slugs[platform], platformId: `${slugs[platform]}-${userId}-${setNumber}` });
    await store.upsert({
      userId, platform, setNumber, provider: 'POSTPROXY', postPeerAccountId: profile.id,
      externalAccountId: `${slugs[platform]}-${userId}-${setNumber}`
    });
    return profile;
  };
  const groupsOf = (userId = 'seller') => store.listPostProxyGroupsForCleanup!({ userId, limit: 50 });
  const remoteGroupExists = async (groupId: string) =>
    fake.getProfileGroup(groupId).then(() => true, () => false);
  const at = async (offsetMs: number) => {
    current = startedAt + offsetMs;
    await sweeper.runOnce();
  };
  return {
    fake, store, userStore, posts, plans, notify, cancel, log, sweeper, connect, ensureGroup, groupIds, groupsOf,
    remoteGroupExists, at, state, createSweeper, now,
    setTime: (offsetMs: number) => { current = startedAt + offsetMs; },
    setPlan: (userId: string, next: SubscriptionPlan) => plans.set(userId, next),
    setBoughtSets: (userId: string, boughtSets: number) => {
      if (boughtSets === 0) {
        extraSets.delete(userId);
        return;
      }
      extraSets.set(userId, {
        userId, productId: `postdee_extra_sets_${boughtSets}_monthly`, boughtSets, status: 'ACTIVE',
        periodEnd: new Date(startedAt + 365 * day).toISOString(), willRenew: true, billingIssue: false,
        continuingSets: 0, store: 'TEST_STORE', environment: 'SANDBOX', lapsedFromSets: null, lapsedAt: null,
        updatedAt: new Date(startedAt).toISOString()
      });
    },
    setPaidAccessEnd: (userId: string, endedAt: number) => paidEnds.set(userId, endedAt)
  };
};

describe('PostProxy group cleanup, rule 2 (set locked by the plan)', () => {
  it('warns on day 4 and deletes a locked set on day 7, keeping the main set', async () => {
    const harness = await createHarness();
    const main = await harness.connect('TIKTOK', 1);
    const extra = await harness.connect('TIKTOK', 2);
    await harness.store.renameAccountSet!({ userId: 'seller', setNumber: 2, name: 'Shop B' });
    harness.setPlan('seller', 'BASIC');

    await harness.at(0);
    const set2 = (await harness.groupsOf()).find((group) => group.setNumber === 2)!;
    expect(set2.lockedSince).toBe(new Date(startedAt).toISOString());
    expect((await harness.groupsOf()).find((group) => group.setNumber === 1)!.lockedSince).toBeUndefined();

    await harness.at(4 * day - 1);
    expect(harness.notify).not.toHaveBeenCalled();

    await harness.at(4 * day);
    expect(harness.notify).toHaveBeenCalledTimes(1);
    expect(harness.notify).toHaveBeenCalledWith({
      userId: 'seller', stage: 'warning', reason: 'SET_LOCKED', setNumber: 2, setName: 'Shop B'
    });
    expect((await harness.groupsOf()).find((group) => group.setNumber === 2)).toMatchObject({
      cleanupWarnReason: 'SET_LOCKED', cleanupWarnedAt: new Date(startedAt + 4 * day).toISOString(),
      cleanupDeleteAfter: new Date(startedAt + 7 * day).toISOString()
    });
    // A later run before the deadline sends nothing again.
    await harness.at(6 * day);
    expect(harness.notify).toHaveBeenCalledTimes(1);
    expect(await harness.remoteGroupExists(set2.groupId)).toBe(true);

    await harness.at(7 * day);
    expect(await harness.remoteGroupExists(set2.groupId)).toBe(false);
    expect(harness.cancel).toHaveBeenCalledWith({
      userId: 'seller', platform: 'TIKTOK', accountId: extra.id, externalAccountId: 'tiktok-seller-2', mode: 'fail'
    });
    expect(harness.notify).toHaveBeenLastCalledWith({
      userId: 'seller', stage: 'removed', reason: 'SET_LOCKED', setNumber: 2, setName: 'Shop B'
    });
    expect((await harness.groupsOf()).map((group) => group.setNumber)).toEqual([1]);
    const connections = await harness.store.listConnections({ userId: 'seller' });
    expect(connections.map((connection) => [connection.setNumber, connection.postPeerAccountId])).toEqual([[1, main.id]]);
    // The set keeps its name for a later connect.
    expect(await harness.store.listAccountSets('seller')).toContainEqual(expect.objectContaining({ setNumber: 2, name: 'Shop B' }));
    expect(await harness.remoteGroupExists(harness.groupIds.get('seller:1')!)).toBe(true);
    // The admin console sees the warning and the removal.
    expect(harness.state.events).toEqual([
      {
        userId: 'seller', setNumber: 2, action: 'WARNED', reason: 'SET_LOCKED',
        createdAt: new Date(startedAt + 4 * day).toISOString(), deleteAfter: new Date(startedAt + 7 * day).toISOString()
      },
      { userId: 'seller', setNumber: 2, action: 'REMOVED', reason: 'SET_LOCKED', createdAt: new Date(startedAt + 7 * day).toISOString() }
    ]);
  });

  it('withdraws the warning when the set is usable again, and starts over if it ends again', async () => {
    const harness = await createHarness();
    await harness.connect('TIKTOK', 1);
    await harness.connect('INSTAGRAM_REELS', 2);
    harness.setPlan('seller', 'BASIC');
    await harness.at(0);
    await harness.at(4 * day);
    expect(harness.notify).toHaveBeenCalledTimes(1);

    // A paid plan with one bought set makes set 2 usable again.
    harness.setPlan('seller', 'PRO');
    harness.setBoughtSets('seller', 1);
    await harness.at(5 * day);
    expect((await harness.groupsOf()).find((group) => group.setNumber === 2)).toEqual(expect.not.objectContaining({
      lockedSince: expect.anything(), cleanupWarnedAt: expect.anything()
    }));
    await harness.at(8 * day);
    expect(await harness.groupsOf()).toHaveLength(2);

    harness.setPlan('seller', 'BASIC');
    harness.setBoughtSets('seller', 0);
    await harness.at(9 * day);
    await harness.at(12 * day);
    expect(harness.notify).toHaveBeenCalledTimes(1);
    await harness.at(13 * day);
    expect(harness.notify).toHaveBeenCalledTimes(2);
    await harness.at(16 * day);
    expect((await harness.groupsOf()).map((group) => group.setNumber)).toEqual([1]);
  });

  it('locks a Pro member\'s set 2 without a bought set, now that every plan includes one set', async () => {
    const harness = await createHarness({ plan: 'PRO' });
    await harness.connect('TIKTOK', 1);
    await harness.connect('TIKTOK', 2);
    await harness.at(0);
    expect((await harness.groupsOf()).find((group) => group.setNumber === 2)!.lockedSince)
      .toBe(new Date(startedAt).toISOString());
    expect((await harness.groupsOf()).find((group) => group.setNumber === 1)!.lockedSince).toBeUndefined();
    await harness.at(4 * day);
    expect(harness.notify).toHaveBeenCalledWith(expect.objectContaining({ stage: 'warning', reason: 'SET_LOCKED', setNumber: 2 }));
    // A bought set keeps it.
    const kept = await createHarness({ plan: 'PRO' });
    kept.setBoughtSets('seller', 1);
    await kept.connect('TIKTOK', 1);
    await kept.connect('TIKTOK', 2);
    await kept.at(0);
    await kept.at(8 * day);
    expect((await kept.groupsOf()).every((group) => group.lockedSince === undefined)).toBe(true);
    expect(kept.notify).not.toHaveBeenCalled();
  });

  it('never deletes without a warning that is at least 48 hours old, even after downtime', async () => {
    const harness = await createHarness();
    await harness.connect('TIKTOK', 1);
    await harness.connect('TIKTOK', 2);
    harness.setPlan('seller', 'BASIC');
    await harness.at(0);

    // No run between day 0 and day 10: the deadline passed unannounced.
    await harness.at(10 * day);
    expect(harness.notify).toHaveBeenCalledWith(expect.objectContaining({ stage: 'warning', reason: 'SET_LOCKED' }));
    expect(await harness.groupsOf()).toHaveLength(2);
    await harness.at(10 * day + 47 * hour);
    expect(await harness.groupsOf()).toHaveLength(2);
    await harness.at(10 * day + 48 * hour);
    expect((await harness.groupsOf()).map((group) => group.setNumber)).toEqual([1]);
  });

  it('treats no set as locked while multiple accounts are switched off', async () => {
    const harness = await createHarness({ multiAccountEnabled: false });
    await harness.connect('TIKTOK', 1);
    await harness.connect('TIKTOK', 2);
    await harness.at(0);
    await harness.at(8 * day);
    expect((await harness.groupsOf()).every((group) => group.lockedSince === undefined)).toBe(true);
    expect(harness.notify).not.toHaveBeenCalled();
  });

  it("deletes every set after a paid plan ends only under the 'every_set' scope", async () => {
    for (const scope of ['sets_above_plan_limit', 'every_set'] as const) {
      const harness = await createHarness({
        plan: 'BASIC', multiAccountEnabled: false, paidAccessEnd: startedAt - 30 * day, scope
      });
      await harness.connect('TIKTOK', 1);
      // Fresh activity keeps rule 3 out of the way.
      for (const offset of [0, 4 * day, 7 * day]) {
        await harness.userStore.recordActivity!('seller', new Date(startedAt + offset));
        await harness.at(offset);
      }
      expect(await harness.groupsOf()).toHaveLength(scope === 'every_set' ? 0 : 1);
    }
  });
});

describe('PostProxy group cleanup, rule 3 (inactive free account)', () => {
  it('warns once on day 27 and deletes every group on day 30', async () => {
    const harness = await createHarness({ plan: 'BASIC', multiAccountEnabled: false });
    await harness.connect('TIKTOK', 1);
    await harness.connect('YOUTUBE_SHORTS', 2);
    // lastActiveAt is unset: the user row's updatedAt (day 0) counts.
    await harness.at(0);
    await harness.at(27 * day - 1);
    expect(harness.notify).not.toHaveBeenCalled();

    await harness.at(27 * day);
    expect(harness.notify).toHaveBeenCalledTimes(1);
    expect(harness.notify).toHaveBeenCalledWith({ userId: 'seller', stage: 'warning', reason: 'INACTIVE_FREE_ACCOUNT', setNumber: 1 });
    expect((await harness.groupsOf()).map((group) => group.cleanupWarnReason))
      .toEqual(['INACTIVE_FREE_ACCOUNT', 'INACTIVE_FREE_ACCOUNT']);

    await harness.at(30 * day - 1);
    expect(await harness.groupsOf()).toHaveLength(2);
    await harness.at(30 * day);
    expect(await harness.groupsOf()).toEqual([]);
    expect(await harness.store.listConnections({ userId: 'seller' })).toEqual([]);
    expect(harness.notify).toHaveBeenCalledTimes(2);
    expect(harness.notify).toHaveBeenLastCalledWith({ userId: 'seller', stage: 'removed', reason: 'INACTIVE_FREE_ACCOUNT', setNumber: 1 });
  });

  it('counts app activity and new posts, and withdraws the warning on return', async () => {
    const harness = await createHarness({ plan: 'BASIC', multiAccountEnabled: false });
    await harness.connect('TIKTOK', 1);
    await harness.userStore.recordActivity!('seller', new Date(startedAt));
    // lastActiveAt keeps the first request of the day: one day of slack.
    await harness.at(28 * day);
    expect(harness.notify).toHaveBeenCalledTimes(1);

    await harness.userStore.recordActivity!('seller', new Date(startedAt + 29 * day));
    await harness.at(29 * day);
    expect((await harness.groupsOf())[0]!.cleanupWarnedAt).toBeUndefined();
    await harness.at(32 * day);
    expect(await harness.groupsOf()).toHaveLength(1);

    // A post made on day 50 moves the deadline to day 80.
    harness.posts.push({ userId: 'seller', createdAt: new Date(startedAt + 50 * day).toISOString() } as QueuedPost);
    await harness.at(58 * day);
    expect(harness.notify).toHaveBeenCalledTimes(1);
    await harness.at(77 * day);
    expect(harness.notify).toHaveBeenCalledTimes(2);
  });

  it('never applies to paid plans', async () => {
    const harness = await createHarness({ plan: 'PRO', multiAccountEnabled: false });
    await harness.connect('TIKTOK', 1);
    await harness.at(0);
    await harness.at(40 * day);
    expect(await harness.groupsOf()).toHaveLength(1);
    expect(harness.notify).not.toHaveBeenCalled();
  });

  it('does not fire a day early: one day of slack on lastActiveAt', async () => {
    const harness = await createHarness({ plan: 'BASIC', multiAccountEnabled: false });
    await harness.connect('TIKTOK', 1);
    await harness.userStore.recordActivity!('seller', new Date(startedAt));
    await harness.at(27 * day);
    expect(harness.notify).not.toHaveBeenCalled();
    await harness.at(28 * day - 1);
    expect(harness.notify).not.toHaveBeenCalled();
    await harness.at(28 * day);
    expect(harness.notify).toHaveBeenCalledTimes(1);
  });

  it('starts the clock 7 days after a paid plan ends, even for a member idle the whole paid period', async () => {
    const harness = await createHarness({ plan: 'BASIC', multiAccountEnabled: false, paidAccessEnd: startedAt });
    await harness.connect('TIKTOK', 1);
    // Idle for 40 days while paying; the plan reads BASIC from day 0.
    await harness.userStore.recordActivity!('seller', new Date(startedAt - 40 * day));
    await harness.at(0);
    expect(harness.notify).not.toHaveBeenCalled();
    await harness.at(34 * day - 1);
    expect(harness.notify).not.toHaveBeenCalled();
    // Day 7 + 30 = day 37; warned 3 days before.
    await harness.at(34 * day);
    expect(harness.notify).toHaveBeenCalledWith(expect.objectContaining({ stage: 'warning', reason: 'INACTIVE_FREE_ACCOUNT' }));
    expect((await harness.groupsOf())[0]!.cleanupDeleteAfter).toBe(new Date(startedAt + 37 * day).toISOString());
    await harness.at(37 * day - 1);
    expect(await harness.groupsOf()).toHaveLength(1);
    await harness.at(37 * day);
    expect(await harness.groupsOf()).toEqual([]);
  });

  it('leaves an idle paid member alone through a card hold that recovers on day 4', async () => {
    const harness = await createHarness({ plan: 'BASIC', multiAccountEnabled: false, paidAccessEnd: startedAt });
    await harness.connect('TIKTOK', 1);
    await harness.userStore.recordActivity!('seller', new Date(startedAt - 40 * day));
    // PAST_DUE reads BASIC for three days.
    for (const offset of [0, day, 2 * day, 3 * day]) await harness.at(offset);
    harness.setPlan('seller', 'PRO');
    for (const offset of [4 * day, 20 * day, 40 * day]) await harness.at(offset);
    expect(harness.notify).not.toHaveBeenCalled();
    expect(await harness.groupsOf()).toHaveLength(1);
    expect(harness.state.events).toEqual([]);
  });
});

describe('PostProxy group cleanup, rule 5 (no working connection)', () => {
  it('warns on day 11 and deletes only after more than 14 days', async () => {
    const harness = await createHarness();
    const profile = await harness.connect('TIKTOK', 1);
    harness.fake.setProfileStatus(profile.id, 'expired');
    await harness.at(0);
    expect((await harness.groupsOf())[0]!.unhealthySince).toBe(new Date(startedAt).toISOString());

    // The deadline is one millisecond after day 14, so the warning comes then minus 3 days.
    await harness.at(11 * day);
    expect(harness.notify).not.toHaveBeenCalled();
    await harness.at(11 * day + 1);
    expect(harness.notify).toHaveBeenCalledWith({
      userId: 'seller', stage: 'warning', reason: 'CONNECTIONS_UNHEALTHY', setNumber: 1
    });
    await harness.at(14 * day);
    expect(await harness.groupsOf()).toHaveLength(1);
    await harness.at(14 * day + 1);
    expect(await harness.groupsOf()).toEqual([]);
    expect(harness.notify).toHaveBeenLastCalledWith({
      userId: 'seller', stage: 'removed', reason: 'CONNECTIONS_UNHEALTHY', setNumber: 1
    });
  });

  it('clears the condition and the warning when the member reconnects', async () => {
    const harness = await createHarness();
    const profile = await harness.connect('TIKTOK', 1);
    harness.fake.setProfileStatus(profile.id, 'inactive');
    await harness.at(0);
    await harness.at(11 * day + 1);
    expect(harness.notify).toHaveBeenCalledTimes(1);

    harness.fake.setProfileStatus(profile.id, 'active');
    await harness.at(12 * day);
    expect((await harness.groupsOf())[0]).toEqual(expect.not.objectContaining({
      unhealthySince: expect.anything(), cleanupWarnedAt: expect.anything()
    }));
    await harness.at(16 * day);
    expect(await harness.groupsOf()).toHaveLength(1);
  });

  // PostProxy bills a group for its whole lifetime, also while it is empty
  // (PostProxy support, 2026-12-01), so an unused one must not wait 14 days.
  it('deletes a set\'s empty group with no saved account once a later run confirms it, with no push', async () => {
    const harness = await createHarness();
    await harness.connect('TIKTOK', 1);
    // A connect into set 2 was started and abandoned.
    const emptyGroup = await harness.ensureGroup(2);
    await harness.at(0);
    await harness.at(29 * 60_000);
    expect(await harness.remoteGroupExists(emptyGroup)).toBe(true);
    await harness.at(30 * 60_000);
    expect(await harness.remoteGroupExists(emptyGroup)).toBe(false);
    expect((await harness.groupsOf()).map((group) => group.setNumber)).toEqual([1]);
    expect(harness.notify).not.toHaveBeenCalled();
    expect(harness.cancel).not.toHaveBeenCalled();
    expect(harness.state.events).toEqual([
      expect.objectContaining({ userId: 'seller', setNumber: 2, action: 'REMOVED', reason: 'CONNECTIONS_UNHEALTHY' })
    ]);
  });

  it('deletes the group soon after the member disconnected every account of the set', async () => {
    const harness = await createHarness();
    await harness.connect('TIKTOK', 1);
    const profile = await harness.connect('YOUTUBE_SHORTS', 2);
    const groupId = harness.groupIds.get('seller:2')!;
    // A disconnect removes the PostProxy profile and the saved account.
    await harness.fake.deleteProfile(profile.id);
    const saved = (await harness.store.listConnections({ userId: 'seller' }))
      .find((connection) => connection.setNumber === 2)!;
    await harness.store.disconnect({ userId: 'seller', platform: 'YOUTUBE_SHORTS', connectionId: saved.id! });
    await harness.at(0);
    await harness.at(hour);
    expect(await harness.remoteGroupExists(groupId)).toBe(false);
    expect((await harness.groupsOf()).map((group) => group.setNumber)).toEqual([1]);
    expect(harness.notify).not.toHaveBeenCalled();
  });

  it('waits for a live connect attempt before deleting an empty group', async () => {
    const harness = await createHarness();
    const groupId = await harness.ensureGroup(1);
    await harness.store.beginConnectAttempt({
      userId: 'seller', platform: 'TIKTOK', setNumber: 1, profileId: groupId, nonceHash: 'hash-first',
      expiresAt: new Date(startedAt + 2 * hour).toISOString(), baselineIntegrationIds: [], provider: 'POSTPROXY'
    });
    await harness.at(0);
    await harness.at(hour);
    expect(await harness.remoteGroupExists(groupId)).toBe(true);
    // The attempt expired unused: read empty, then confirmed by a later run.
    await harness.at(2 * hour + 1);
    expect(await harness.remoteGroupExists(groupId)).toBe(true);
    await harness.at(3 * hour);
    expect(await harness.remoteGroupExists(groupId)).toBe(false);
  });

  it('keeps the 14-day wait when PostProxy lost the profiles of a set that still has a saved account', async () => {
    const harness = await createHarness();
    const profile = await harness.connect('TIKTOK', 1);
    const groupId = harness.groupIds.get('seller:1')!;
    await harness.fake.deleteProfile(profile.id);
    await harness.at(0);
    await harness.at(hour);
    await harness.at(14 * day);
    expect(await harness.remoteGroupExists(groupId)).toBe(true);
    expect(await harness.store.listConnections({ userId: 'seller' })).toHaveLength(1);
    await harness.at(14 * day + 1);
    expect(await harness.remoteGroupExists(groupId)).toBe(false);
    expect(harness.notify).not.toHaveBeenCalled();
  });

  it('only logs the deletion of an empty group in dry_run', async () => {
    const harness = await createHarness({ mode: 'dry_run' });
    const groupId = await harness.ensureGroup(1);
    await harness.at(0);
    await harness.at(hour);
    expect(await harness.remoteGroupExists(groupId)).toBe(true);
    expect(harness.log).toHaveBeenCalledWith('PostProxy group cleanup dry run', expect.objectContaining({
      action: 'delete', rule: 5, reason: 'CONNECTIONS_UNHEALTHY', setNumber: 1, profiles: 0
    }));
  });

  it('counts an active profile as healthy even before the member\'s connection is saved', async () => {
    const harness = await createHarness();
    const groupId = await harness.ensureGroup(1);
    // A reconnect finished at PostProxy; the app has not saved it yet.
    harness.fake.simulateConnection({ groupId, platform: 'tiktok', platformId: 'tiktok-new' });
    await harness.at(0);
    await harness.at(20 * day);
    expect((await harness.groupsOf())[0]!.unhealthySince).toBeUndefined();
    expect(await harness.remoteGroupExists(groupId)).toBe(true);
  });

  it('leaves a group alone while the member is connecting into it, even at the deadline', async () => {
    const harness = await createHarness();
    const profile = await harness.connect('TIKTOK', 1);
    harness.fake.setProfileStatus(profile.id, 'expired');
    const groupId = harness.groupIds.get('seller:1')!;
    await harness.at(0);
    await harness.at(11 * day + 1);
    expect(harness.notify).toHaveBeenCalledTimes(1);

    // The warning made the member reconnect; the attempt is live at the deadline.
    harness.setTime(14 * day);
    await harness.store.beginConnectAttempt({
      userId: 'seller', platform: 'TIKTOK', setNumber: 1, profileId: groupId, nonceHash: 'hash-reconnect',
      expiresAt: new Date(startedAt + 14 * day + 10 * 60_000).toISOString(), baselineIntegrationIds: [], provider: 'POSTPROXY'
    });
    await harness.at(14 * day + 1);
    expect(await harness.remoteGroupExists(groupId)).toBe(true);
    expect(await harness.store.getConnectAttempt({ userId: 'seller', nonceHash: 'hash-reconnect' })).toBeDefined();
    expect(harness.cancel).not.toHaveBeenCalled();

    // Once the attempt expired unused, the cleanup goes ahead.
    await harness.at(14 * day + 11 * 60_000);
    expect(await harness.remoteGroupExists(groupId)).toBe(false);
  });

  it('never deletes a warned set at once on a passing empty read', async () => {
    let emptyReads = 0;
    const harness = await createHarness({
      client: (fake) => ({
        ...fake,
        listProfiles: async (input) => emptyReads > 0 ? (emptyReads -= 1, []) : fake.listProfiles(input)
      })
    });
    await harness.connect('TIKTOK', 1);
    await harness.connect('TIKTOK', 2);
    harness.setPlan('seller', 'BASIC');
    await harness.at(0);
    // Downtime: the set is overdue when the warning finally goes out.
    await harness.at(10 * day);
    expect(harness.notify).toHaveBeenCalledWith(expect.objectContaining({ stage: 'warning', setNumber: 2 }));

    // PostProxy answers with an empty list for a while.
    emptyReads = 4;
    await harness.at(10 * day + hour);
    await harness.at(10 * day + 2 * hour);
    expect((await harness.groupsOf()).map((group) => group.setNumber)).toEqual([1, 2]);
    await harness.at(10 * day + 47 * hour);
    expect((await harness.groupsOf()).map((group) => group.setNumber)).toEqual([1, 2]);
    await harness.at(10 * day + 48 * hour);
    expect((await harness.groupsOf()).map((group) => group.setNumber)).toEqual([1]);
  });

  it('counts an empty read only when a later run reads the group empty again', async () => {
    const harness = await createHarness({ plan: 'BASIC', multiAccountEnabled: false });
    // A free member idle for 40 days with a group that holds no profile.
    await harness.ensureGroup(1);
    await harness.userStore.recordActivity!('seller', new Date(startedAt - 40 * day));
    await harness.at(0);
    expect(await harness.groupsOf()).toHaveLength(1);
    expect((await harness.groupsOf())[0]!.emptySeenAt).toBe(new Date(startedAt).toISOString());
    await harness.at(29 * 60_000);
    expect(await harness.groupsOf()).toHaveLength(1);
    await harness.at(30 * 60_000);
    expect(await harness.groupsOf()).toEqual([]);
    expect(harness.notify).not.toHaveBeenCalled();
  });

  it('skips a group whose list is missing while a direct lookup still finds its profiles', async () => {
    const harness = await createHarness({
      client: (fake) => ({
        ...fake,
        listProfiles: async () => { throw new PostProxyApiError({ operation: 'listProfiles', status: 404, kind: 'not_found' }); }
      })
    });
    await harness.connect('TIKTOK', 1);
    const warnings = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    await harness.at(0);
    await harness.at(20 * day);
    warnings.mockRestore();
    expect((await harness.groupsOf())[0]).toEqual(expect.not.objectContaining({
      emptySeenAt: expect.anything(), unhealthySince: expect.anything()
    }));
    expect(await harness.store.listConnections({ userId: 'seller' })).toHaveLength(1);
  });

  it('keeps the local rows when PostProxy says the group is missing but a lookup still finds it', async () => {
    const harness = await createHarness({
      client: (fake) => ({ ...fake, deleteProfileGroup: async () => 'not_found' as const })
    });
    const groupId = await harness.ensureGroup(1);
    const warnings = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    await harness.at(0);
    await harness.at(14 * day + 1);
    warnings.mockRestore();
    expect(await harness.remoteGroupExists(groupId)).toBe(true);
    expect(await harness.groupsOf()).toHaveLength(1);
    expect(harness.state.events).toEqual([]);
  });

  it('reads a group PostProxy no longer has as empty and removes the stale rows', async () => {
    const harness = await createHarness();
    await harness.connect('TIKTOK', 1);
    await harness.fake.deleteProfileGroup(harness.groupIds.get('seller:1')!);
    await harness.at(0);
    await harness.at(14 * day + 1);
    expect(await harness.groupsOf()).toEqual([]);
    expect(await harness.store.listConnections({ userId: 'seller' })).toEqual([]);
  });
});

describe('PostProxy group cleanup modes and failures', () => {
  it('dry_run keeps the condition times and logs what it would do, without pushes or deletes', async () => {
    const harness = await createHarness({ mode: 'dry_run' });
    // Set 2 is a usable (bought) set, so only its emptiness counts.
    harness.setBoughtSets('seller', 1);
    const profile = await harness.connect('TIKTOK', 1);
    harness.fake.setProfileStatus(profile.id, 'expired');
    const emptyGroup = await harness.ensureGroup(2);
    await harness.at(0);
    await harness.at(11 * day + 1);
    expect(harness.log).toHaveBeenCalledWith('PostProxy group cleanup dry run', {
      code: 'SOCIAL_GROUP_CLEANUP_DRY_RUN', action: 'warn', rule: 5, reason: 'CONNECTIONS_UNHEALTHY',
      owner: hashCleanupOwner('seller'), setNumber: 1, days: 11, profiles: 1
    });
    await harness.at(15 * day);
    expect(harness.log).toHaveBeenCalledWith('PostProxy group cleanup dry run', expect.objectContaining({
      action: 'delete', rule: 5, setNumber: 2, profiles: 0
    }));
    expect(harness.log).toHaveBeenCalledWith('PostProxy group cleanup dry run', expect.objectContaining({
      action: 'warn', setNumber: 1, overdue: true
    }));
    expect(JSON.stringify(harness.log.mock.calls)).not.toContain('"seller"');
    expect(harness.notify).not.toHaveBeenCalled();
    expect(harness.cancel).not.toHaveBeenCalled();
    expect(await harness.remoteGroupExists(emptyGroup)).toBe(true);
    const groups = await harness.groupsOf();
    expect(groups).toHaveLength(2);
    expect(groups.every((group) => group.cleanupWarnedAt === undefined && group.unhealthySince !== undefined)).toBe(true);
  });

  it('keeps every local row and stops the run when PostProxy cannot delete the group', async () => {
    const deleteProfileGroup = vi.fn(async (_id: string) => undefined);
    const harness = await createHarness({
      client: (fake) => ({
        listProfiles: fake.listProfiles,
        getProfileGroup: fake.getProfileGroup,
        deleteProfileGroup: async (id) => {
          await deleteProfileGroup(id);
          return fake.deleteProfileGroup(id);
        }
      })
    });
    await harness.ensureGroup(1, 'owner-a');
    await harness.ensureGroup(1, 'owner-b');
    await harness.at(0);
    deleteProfileGroup.mockRejectedValueOnce(new PostProxyApiError({ operation: 'deleteProfileGroup', status: 503, kind: 'unavailable' }));
    const errors = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    await harness.at(14 * day + 1);
    errors.mockRestore();
    // owner-a failed and owner-b was not reached in the same run.
    expect(deleteProfileGroup).toHaveBeenCalledTimes(1);
    expect(await harness.groupsOf('owner-a')).toHaveLength(1);
    expect(await harness.groupsOf('owner-b')).toHaveLength(1);
    expect(harness.cancel).not.toHaveBeenCalled();

    await harness.at(14 * day + 2);
    expect(await harness.groupsOf('owner-a')).toEqual([]);
    expect(await harness.groupsOf('owner-b')).toEqual([]);
  });

  it('changes nothing when PostProxy refuses to list profiles', async () => {
    const harness = await createHarness({
      client: (fake) => ({
        listProfiles: async () => { throw new PostProxyRequestError({ operation: 'listProfiles', kind: 'timeout' }); },
        getProfileGroup: fake.getProfileGroup,
        deleteProfileGroup: fake.deleteProfileGroup
      })
    });
    await harness.connect('TIKTOK', 1);
    const errors = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    await harness.at(0);
    errors.mockRestore();
    expect((await harness.groupsOf())[0]).toEqual(expect.not.objectContaining({ unhealthySince: expect.anything() }));
  });

  it.each([
    ['rate limited', new PostProxyApiError({ operation: 'listProfiles', status: 429, kind: 'rate_limited' })],
    ['refusing the key', new PostProxyApiError({ operation: 'listProfiles', status: 401, kind: 'unauthorized' })]
  ])('stops the whole run while PostProxy is %s', async (_label, failure) => {
    const listProfiles = vi.fn(async () => { throw failure; });
    const harness = await createHarness({ client: (fake) => ({ ...fake, listProfiles }) });
    await harness.ensureGroup(1, 'owner-a');
    await harness.ensureGroup(1, 'owner-b');
    const errors = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    await harness.at(0);
    errors.mockRestore();
    // owner-b is not tried: PostProxy would refuse it the same way.
    expect(listProfiles).toHaveBeenCalledTimes(1);
    expect((await harness.groupsOf('owner-b'))[0]!.unhealthySince).toBeUndefined();
  });

  it('skips one group PostProxy cannot list, and goes on with every later owner', async () => {
    const badGroups = new Set<string>();
    const harness = await createHarness({
      client: (fake) => ({
        ...fake,
        listProfiles: async (input) => {
          if (badGroups.has(input.groupId)) throw new PostProxyApiError({ operation: 'listProfiles', status: 422, kind: 'validation' });
          return fake.listProfiles(input);
        }
      })
    });
    for (const owner of ['owner-a', 'owner-b']) {
      const profile = await harness.connect('TIKTOK', 1, owner);
      harness.fake.setProfileStatus(profile.id, 'expired');
    }
    badGroups.add(harness.groupIds.get('owner-a:1')!);
    const warnings = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    await harness.at(0);
    // Every later run too: owner-a never blocks owner-b.
    await harness.at(11 * day + 1);
    await harness.at(14 * day + 1);
    warnings.mockRestore();
    expect((await harness.groupsOf('owner-a'))[0]!.unhealthySince).toBeUndefined();
    expect(await harness.groupsOf('owner-b')).toEqual([]);
  });

  it('skips one group PostProxy cannot delete, and goes on with every later owner', async () => {
    const badGroups = new Set<string>();
    const harness = await createHarness({
      client: (fake) => ({
        ...fake,
        deleteProfileGroup: async (id) => {
          if (badGroups.has(id)) throw new PostProxyApiError({ operation: 'deleteProfileGroup', kind: 'bad_response' });
          return fake.deleteProfileGroup(id);
        }
      })
    });
    await harness.ensureGroup(1, 'owner-a');
    await harness.ensureGroup(1, 'owner-b');
    badGroups.add(harness.groupIds.get('owner-a:1')!);
    const warnings = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    await harness.at(0);
    await harness.at(14 * day + 1);
    warnings.mockRestore();
    expect(await harness.groupsOf('owner-a')).toHaveLength(1);
    expect(await harness.groupsOf('owner-b')).toEqual([]);
  });

  // Production 2026-12-17: one unused group was refused every hour, stayed
  // billed, and neither the log nor Sentry said why.
  it.each([
    ['a refusal with a text', new PostProxyApiError({
      operation: 'deleteProfileGroup', status: 422, kind: 'validation', messages: ['Group still has scheduled posts']
    }), 'validation 422 | Group still has scheduled posts'],
    ['a refusal without a text', new PostProxyApiError({
      operation: 'deleteProfileGroup', kind: 'bad_response'
    }), 'bad_response'],
    ['a group it calls missing but still lists', 'not_found' as const, 'answered not found, but the group still exists']
  ])('logs why PostProxy did not delete a group: %s', async (_label, answer, reason) => {
    const harness = await createHarness({
      client: (fake) => ({
        ...fake,
        deleteProfileGroup: async () => {
          if (typeof answer === 'string') return answer;
          throw answer;
        }
      })
    });
    const groupId = await harness.ensureGroup(2);
    const warnings = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    await harness.at(0);
    await harness.at(14 * day + 1);
    const lines = [...warnings.mock.calls];
    warnings.mockRestore();
    expect(lines).toContainEqual(['PostProxy group cleanup skipped a group', {
      code: 'SOCIAL_GROUP_CLEANUP_GROUP_SKIPPED', operation: 'deleteProfileGroup',
      // The group to look up at PostProxy; the member only as a one-way hash.
      groupId, owner: hashCleanupOwner('seller'), setNumber: 2, reason
    }]);
    expect(JSON.stringify(lines)).not.toContain('"seller"');
    expect(await harness.groupsOf()).toHaveLength(1);
  });

  it('resumes after the stored cursor when the API restarts', async () => {
    const state = createInMemoryPostProxyGroupCleanupState();
    const harness = await createHarness({ state, batchSize: 2 });
    for (const userId of ['owner-a', 'owner-b', 'owner-c']) await harness.ensureGroup(1, userId);
    await harness.at(0);
    await expect(state.readCursor()).resolves.toBe('owner-b');
    expect((await harness.groupsOf('owner-c'))[0]!.unhealthySince).toBeUndefined();

    // A deploy: a new sweeper with the same stored state.
    const restarted = harness.createSweeper();
    harness.setTime(hour);
    await restarted.runOnce();
    expect((await harness.groupsOf('owner-c'))[0]!.unhealthySince).toBe(new Date(startedAt + hour).toISOString());
    // The short batch ended the cycle.
    await expect(state.readCursor()).resolves.toBeUndefined();
  });

  it('sends a warning once when two API instances decide on the same group', async () => {
    const harness = await createHarness();
    await harness.connect('TIKTOK', 1);
    await harness.connect('TIKTOK', 2);
    harness.setPlan('seller', 'BASIC');
    await harness.at(0);
    harness.setTime(4 * day);
    // The second instance read the group before the first stored its warning.
    const stale = await harness.groupsOf();
    const other = harness.createSweeper({
      store: {
        ...(harness.store as Parameters<typeof createPostProxyGroupCleanupSweeper>[0]['store']),
        listPostProxyGroupsForCleanup: async () => stale.map((group) => ({ ...group }))
      }
    });
    await harness.sweeper.runOnce();
    await other.runOnce();
    expect(harness.notify).toHaveBeenCalledTimes(1);
    expect(harness.state.events.filter((event) => event.action === 'WARNED')).toHaveLength(1);
  });

  it('keeps the warning stored and listed when the push fails', async () => {
    const harness = await createHarness();
    const profile = await harness.connect('TIKTOK', 1);
    harness.fake.setProfileStatus(profile.id, 'expired');
    harness.notify.mockRejectedValue(new Error('push down'));
    await harness.at(0);
    await harness.at(11 * day + 1);
    expect((await harness.groupsOf())[0]).toMatchObject({ cleanupWarnReason: 'CONNECTIONS_UNHEALTHY' });
    await harness.at(14 * day + 1);
    expect(await harness.groupsOf()).toEqual([]);
  });

  it('skips owners being deleted', async () => {
    const harness = await createHarness();
    await harness.ensureGroup(1);
    const sweeper = createPostProxyGroupCleanupSweeper({
      mode: 'on', client: harness.fake,
      store: harness.store as Parameters<typeof createPostProxyGroupCleanupSweeper>[0]['store'],
      userStore: harness.userStore, postStore: { list: async () => [] },
      cancelPendingPlatformPosts: harness.cancel, notify: harness.notify,
      assertOwnerActive: async () => {
        const { UploadSessionConflictError } = await import('../uploads/uploadSessionStore.js');
        throw new UploadSessionConflictError('ACCOUNT_DELETION_IN_PROGRESS', 'Account deletion is in progress');
      },
      runWithOwnerLifetime: async (_ownerId, operation) => operation(),
      now: () => new Date(startedAt + 20 * day)
    });
    await sweeper.runOnce();
    expect((await harness.groupsOf())[0]!.unhealthySince).toBeUndefined();
  });

  it('pages through owners in bounded batches', async () => {
    const harness = await createHarness();
    for (const userId of ['owner-a', 'owner-b', 'owner-c']) await harness.ensureGroup(1, userId);
    const sweeper = createPostProxyGroupCleanupSweeper({
      mode: 'on', client: harness.fake,
      store: harness.store as Parameters<typeof createPostProxyGroupCleanupSweeper>[0]['store'],
      userStore: harness.userStore, postStore: { list: async () => [] },
      cancelPendingPlatformPosts: harness.cancel,
      assertOwnerActive: async () => undefined,
      runWithOwnerLifetime: async (_ownerId, operation) => operation(),
      now: () => new Date(startedAt), batchSize: 2
    });
    await sweeper.runOnce();
    expect((await harness.groupsOf('owner-c'))[0]!.unhealthySince).toBeUndefined();
    await sweeper.runOnce();
    expect((await harness.groupsOf('owner-c'))[0]!.unhealthySince).toBeDefined();
  });
});

describe('PostProxy group cleanup with waiting posts', () => {
  it('fails the set\'s waiting PostProxy posts like a disconnected account and pushes once per post', async () => {
    let current = startedAt;
    const now = () => new Date(current);
    const fake = createFakePostProxyClient({ now });
    const postStore = createPostStore();
    const platformPublishStore = createInMemoryPlatformPublishStore();
    const store = createInMemorySocialConnectionStore();
    const userStore = createUserStore({ now: () => now().toISOString() });
    const notifier = { notifyPublishResult: vi.fn(async () => undefined) };
    const lifetime = async <T>(_ownerId: string, operation: () => Promise<T>) => operation();
    const publishing = createPostProxyPublishing({
      client: fake, postStore, platformPublishStore, socialConnectionStore: store,
      resolveMediaUrl: async (key) => `https://r2.example/${key}`, notifier,
      assertOwnerActive: async () => undefined, runWithOwnerLifetime: lifetime, now
    });
    const sync = createPostProxyPostSync({ client: fake, platformPublishStore, settlePost: publishing.settlePost, now });
    const canceller = createPendingPlatformPostCanceller({
      postStore, publishQueue: { remove: vi.fn(async () => undefined) }, postProxyPostSync: sync
    });
    const notify = vi.fn<NotifySocialAccountSetCleanup>(async () => undefined);
    const sweeper = createPostProxyGroupCleanupSweeper({
      mode: 'on', client: fake,
      store: store as Parameters<typeof createPostProxyGroupCleanupSweeper>[0]['store'],
      userStore, postStore, cancelPendingPlatformPosts: canceller, notify,
      readOwnerPlan: async () => 'PRO', multiAccountEnabled: true,
      assertOwnerActive: async () => undefined, runWithOwnerLifetime: lifetime, now
    });

    await userStore.ensure({ id: 'seller', provider: 'mock' });
    const groupId = (await fake.createProfileGroup({ name: 'g', idempotencyKey: 'g' })).id;
    await store.savePostProxyGroup!({ userId: 'seller', setNumber: 1, groupId });
    const profile = fake.simulateConnection({ groupId, platform: 'tiktok', platformId: 'tiktok-1' });
    const connection = await store.upsert({
      userId: 'seller', platform: 'TIKTOK', setNumber: 1, provider: 'POSTPROXY',
      postPeerAccountId: profile.id, externalAccountId: 'tiktok-1'
    });
    const platforms: Platform[] = ['TIKTOK'];
    const created = await postStore.createWithinMonthlyLimit({
      userId: 'seller', caption: 'Launch day', videoS3Key: 'uploads/seller/clip/video.mp4', platforms,
      platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } },
      platformTargets: { TIKTOK: buildPlatformTarget(connection) },
      scheduledAt: new Date(startedAt + 30 * day).toISOString(),
      publishProvider: 'POSTPROXY', monthlyPostUnitLimit: 100, now: now().toISOString()
    });
    if (!created.ok) throw new Error('not created');
    await platformPublishStore.provider!.ensurePending({
      postId: created.post.id, userId: 'seller', platforms, nextAttemptAt: now().toISOString()
    });
    await publishing.sendOutboxOnce();
    fake.setProfileStatus(profile.id, 'expired');

    current = startedAt;
    await sweeper.runOnce();
    current = startedAt + 11 * day + 1;
    await sweeper.runOnce();
    current = startedAt + 14 * day + 1;
    await sweeper.runOnce();

    const [result] = await platformPublishStore.listForPostIds([created.post.id]);
    expect(result).toMatchObject({ status: 'FAILED' });
    expect(result!.errorMessage).not.toMatch(/postproxy/i);
    expect((await postStore.findOwned({ postId: created.post.id, userId: 'seller' }))?.status).toBe('FAILED');
    expect(notifier.notifyPublishResult).toHaveBeenCalledTimes(1);
    expect(await store.listPostProxyGroups!('seller')).toEqual([]);
    expect(notify).toHaveBeenLastCalledWith(expect.objectContaining({ stage: 'removed' }));
  });
});
