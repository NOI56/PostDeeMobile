import { describe, expect, it, vi } from 'vitest';
import type { AutomaticPlatform } from '../reminders/reminderChannels.js';

import type { ExtraAccountSetSubscription } from '../billing/extraAccountSetStore.js';
import {
  socialAccountSetCleanupMessage,
  socialAccountSetCleanupReasonCodes,
  type NotifySocialAccountSetCleanup
} from '../notifications/postProxyGroupCleanupNotifier.js';
import type { CancelPendingPlatformPosts } from '../posts/pendingPlatformPostCanceller.js';
import { createInMemorySocialConnectionStore, type SocialConnectionPlatform } from '../socialConnections/socialConnectionStore.js';
import type { SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { createUserStore } from '../users/userStore.js';
import { createFakePostProxyClient } from './fakePostProxyClient.js';
import type { PostProxyPlatform } from './postProxyClient.js';
import { createPostProxyGroupCleanupSweeper } from './postProxyGroupCleanup.js';
import { createInMemoryPostProxyGroupCleanupState } from './postProxyGroupCleanupState.js';

// Rule 4 (EXTRA_SET_ENDED): a bought extra set that is not renewed loses its
// PostProxy group at the add-on's access end, with a warning 3 days before.
// Nothing is warned or deleted for a member who bought sets without a fresh
// RevenueCat read first (the refresher); a failed read skips the member.

const startedAt = Date.parse('2026-11-24T10:00:00.000Z');
const day = 24 * 60 * 60 * 1000;
const hour = 60 * 60 * 1000;
const iso = (ms: number) => new Date(ms).toISOString();
// Automatic platforms only.
const slugs = {
  TIKTOK: 'tiktok', YOUTUBE_SHORTS: 'youtube', INSTAGRAM_REELS: 'instagram', FACEBOOK_REELS: 'facebook',
  THREADS: 'threads'
} as Record<SocialConnectionPlatform, PostProxyPlatform>;

const subscriptionOf = (overrides: Partial<ExtraAccountSetSubscription>): ExtraAccountSetSubscription => ({
  userId: 'seller', productId: 'postdee_extra_sets_2_monthly', boughtSets: 2, status: 'ACTIVE',
  periodEnd: iso(startedAt + 30 * day), willRenew: true, billingIssue: false, continuingSets: 0,
  store: 'TEST_STORE', environment: 'SANDBOX', lapsedFromSets: null, lapsedAt: null, updatedAt: iso(startedAt), ...overrides
});

const createHarness = ({ plan = 'PRO' as SubscriptionPlan, withRefresher = true, multiAccountEnabled = true } = {}) => {
  let current = startedAt;
  const now = () => new Date(current);
  const fake = createFakePostProxyClient({ now });
  const store = createInMemorySocialConnectionStore({ now: () => now().toISOString() });
  const userStore = createUserStore({ now: () => now().toISOString() });
  const notify = vi.fn<NotifySocialAccountSetCleanup>(async () => undefined);
  const cancel = vi.fn<CancelPendingPlatformPosts>(async () => ({ removedPosts: 0, trimmedPosts: 0 }));
  // `stored` is the local row; `remote` is what a fresh RevenueCat read writes
  // ('fail' throws, undefined keeps the stored row).
  const subscription: { stored?: ExtraAccountSetSubscription; remote?: ExtraAccountSetSubscription | 'fail' } = {};
  const refresh = vi.fn(async () => {
    if (subscription.remote === 'fail') throw new Error('RevenueCat unavailable');
    if (subscription.remote) subscription.stored = subscription.remote;
    return subscription.stored;
  });
  const plans = { value: plan };
  const sweeper = createPostProxyGroupCleanupSweeper({
    mode: 'on',
    client: fake,
    store: store as Parameters<typeof createPostProxyGroupCleanupSweeper>[0]['store'],
    userStore,
    postStore: { list: async () => [] },
    cancelPendingPlatformPosts: cancel,
    notify,
    readOwnerPlan: async () => plans.value,
    readExtraAccountSets: async () => subscription.stored,
    ...(withRefresher ? { refreshExtraAccountSets: refresh } : {}),
    state: createInMemoryPostProxyGroupCleanupState(),
    multiAccountEnabled,
    assertOwnerActive: async () => undefined,
    runWithOwnerLifetime: async (_ownerId, operation) => operation(),
    now,
    log: vi.fn()
  });
  const connect = async (setNumber: number, platform: SocialConnectionPlatform = 'TIKTOK') => {
    await userStore.ensure({ id: 'seller', provider: 'mock' });
    const existing = (await store.listPostProxyGroups!('seller')).find((group) => group.setNumber === setNumber);
    const groupId = existing?.groupId ??
      (await fake.createProfileGroup({ name: `seller:${setNumber}`, idempotencyKey: `seller:${setNumber}` })).id;
    if (!existing) await store.savePostProxyGroup!({ userId: 'seller', setNumber, groupId });
    const profile = fake.simulateConnection({ groupId, platform: slugs[platform], platformId: `${slugs[platform]}-${setNumber}` });
    await store.upsert({ userId: 'seller', platform, setNumber, provider: 'POSTPROXY', postPeerAccountId: profile.id,
      externalAccountId: `${slugs[platform]}-${setNumber}` });
  };
  const groups = () => store.listPostProxyGroupsForCleanup!({ userId: 'seller', limit: 50 });
  const setNumbers = async () => (await groups()).map((group) => group.setNumber);
  const groupOf = async (setNumber: number) => (await groups()).find((group) => group.setNumber === setNumber);
  const warnedSets = async () => (await groups()).filter((group) => group.cleanupWarnedAt)
    .map((group) => [group.setNumber, group.cleanupWarnReason]);
  const at = async (offsetMs: number) => {
    current = startedAt + offsetMs;
    await sweeper.runOnce();
  };
  return { store, notify, cancel, subscription, refresh, plans, connect, groups, setNumbers, groupOf, warnedSets, at };
};

describe('PostProxy group cleanup, rule 4 (bought extra set not renewed)', () => {
  it('warns 3 days before the access end when renewal is off and deletes once a fresh read confirms the end', async () => {
    const harness = createHarness();
    for (const setNumber of [1, 2, 3]) await harness.connect(setNumber);
    const periodEnd = startedAt + 10 * day;
    harness.subscription.stored = subscriptionOf({ willRenew: false, periodEnd: iso(periodEnd) });

    await harness.at(0);
    expect(harness.notify).not.toHaveBeenCalled();
    expect(harness.refresh).not.toHaveBeenCalled();
    expect((await harness.groups()).every((group) => !group.lockedSince && !group.cleanupWarnedAt)).toBe(true);

    // The warning itself is preceded by a fresh read.
    await harness.at(7 * day);
    expect(harness.refresh).toHaveBeenCalledTimes(1);
    expect(await harness.warnedSets()).toEqual([[2, 'EXTRA_SET_ENDED'], [3, 'EXTRA_SET_ENDED']]);
    expect(await harness.groupOf(2)).toMatchObject({ cleanupDeleteAfter: iso(periodEnd) });
    expect(harness.notify).toHaveBeenCalledWith(expect.objectContaining({ stage: 'warning', reason: 'EXTRA_SET_ENDED', setNumber: 2 }));

    // After the end the fresh read reports the add-on ended: the sets go.
    harness.subscription.remote = subscriptionOf({ status: 'EXPIRED', willRenew: false, periodEnd: iso(periodEnd),
      lapsedFromSets: 2, lapsedAt: iso(periodEnd) });
    await harness.at(10 * day + hour);
    expect(harness.refresh).toHaveBeenCalledTimes(2);
    expect(await harness.setNumbers()).toEqual([1]);
    expect(harness.notify).toHaveBeenCalledWith(expect.objectContaining({ stage: 'removed', reason: 'EXTRA_SET_ENDED', setNumber: 3 }));
    expect(harness.cancel).toHaveBeenCalledTimes(2);
  });

  it('keeps the sets when the fresh read shows renewal turned back on before its webhook was processed', async () => {
    const harness = createHarness();
    for (const setNumber of [1, 2, 3]) await harness.connect(setNumber);
    const periodEnd = startedAt + 3 * day;
    harness.subscription.stored = subscriptionOf({ willRenew: false, periodEnd: iso(periodEnd) });
    await harness.at(0);
    expect(await harness.warnedSets()).toEqual([[2, 'EXTRA_SET_ENDED'], [3, 'EXTRA_SET_ENDED']]);

    // UNCANCELLATION and the renewal reached RevenueCat, not us.
    harness.subscription.remote = subscriptionOf({ willRenew: true, periodEnd: iso(periodEnd + 30 * day) });
    await harness.at(3 * day + hour);
    expect(await harness.setNumbers()).toEqual([1, 2, 3]);
    expect(await harness.warnedSets()).toEqual([]);
    expect(harness.subscription.stored?.periodEnd).toBe(iso(periodEnd + 30 * day));
  });

  it('never acts on a stored access end alone: a missed renewal webhook or a failed read skips the member', async () => {
    const harness = createHarness();
    for (const setNumber of [1, 2, 3]) await harness.connect(setNumber);
    // The renewal webhook never landed: the stored row still names last period's end.
    harness.subscription.stored = subscriptionOf({ periodEnd: iso(startedAt - hour) });
    harness.subscription.remote = 'fail';
    for (const offset of [0, hour, 3 * day, 5 * day, 8 * day]) await harness.at(offset);
    expect(harness.refresh).toHaveBeenCalled();
    expect(harness.notify).not.toHaveBeenCalled();
    expect(await harness.setNumbers()).toEqual([1, 2, 3]);
    expect((await harness.groups()).every((group) => !group.lockedSince && !group.cleanupWarnedAt)).toBe(true);

    // Once RevenueCat answers, the row heals and nothing is warned.
    harness.subscription.remote = subscriptionOf({ periodEnd: iso(startedAt + 30 * day) });
    await harness.at(9 * day);
    expect(harness.subscription.stored?.periodEnd).toBe(iso(startedAt + 30 * day));
    expect(await harness.warnedSets()).toEqual([]);
  });

  it('skips a member who bought sets when no fresh read is configured', async () => {
    const harness = createHarness({ withRefresher: false });
    for (const setNumber of [1, 2, 3]) await harness.connect(setNumber);
    harness.subscription.stored = subscriptionOf({ willRenew: false, periodEnd: iso(startedAt + day) });
    for (const offset of [0, 2 * day, 5 * day, 10 * day]) await harness.at(offset);
    expect(harness.notify).not.toHaveBeenCalled();
    expect(await harness.setNumbers()).toEqual([1, 2, 3]);
  });

  it('deletes sets above a lower quantity seen at renewal no sooner than 48 hours after the warning', async () => {
    const harness = createHarness();
    for (const setNumber of [1, 2, 3, 4]) await harness.connect(setNumber);
    harness.subscription.stored = subscriptionOf({ boughtSets: 1, productId: 'postdee_extra_sets_1_monthly',
      lapsedFromSets: 3, lapsedAt: iso(startedAt - hour) });

    await harness.at(0);
    expect(await harness.warnedSets()).toEqual([[3, 'EXTRA_SET_ENDED'], [4, 'EXTRA_SET_ENDED']]);
    expect(await harness.groupOf(3)).toMatchObject({ cleanupDeleteAfter: iso(startedAt + 48 * hour) });

    await harness.at(47 * hour);
    expect(await harness.setNumbers()).toEqual([1, 2, 3, 4]);
    await harness.at(48 * hour);
    expect(await harness.setNumbers()).toEqual([1, 2]);
  });

  it('keeps the sets of a second extra-sets product that still renews', async () => {
    const harness = createHarness();
    for (const setNumber of [1, 2, 3, 4]) await harness.connect(setNumber);
    const periodEnd = startedAt + 2 * day;
    // Product 3 does not renew; product 2 (side by side on the Test Store) does.
    harness.subscription.stored = subscriptionOf({ productId: 'postdee_extra_sets_3_monthly', boughtSets: 3,
      willRenew: false, continuingSets: 2, periodEnd: iso(periodEnd) });

    await harness.at(0);
    expect(await harness.warnedSets()).toEqual([[4, 'EXTRA_SET_ENDED']]);

    harness.subscription.remote = subscriptionOf({ boughtSets: 2, periodEnd: iso(periodEnd + 30 * day),
      lapsedFromSets: 3, lapsedAt: iso(periodEnd) });
    await harness.at(2 * day + hour);
    expect(await harness.setNumbers()).toEqual([1, 2, 3]);
  });

  it('gives a billing problem (billing retry, account hold) 7 days after the access end', async () => {
    const harness = createHarness();
    for (const setNumber of [1, 2, 3]) await harness.connect(setNumber);
    const endedAt = startedAt - hour;
    harness.subscription.stored = subscriptionOf({ status: 'EXPIRED', willRenew: false, billingIssue: true,
      periodEnd: iso(endedAt), lapsedFromSets: 2, lapsedAt: iso(endedAt) });

    await harness.at(0);
    await harness.at(3 * day);
    expect(await harness.warnedSets()).toEqual([]);
    expect(await harness.setNumbers()).toEqual([1, 2, 3]);

    await harness.at(4 * day);
    expect(await harness.warnedSets()).toEqual([[2, 'EXTRA_SET_ENDED'], [3, 'EXTRA_SET_ENDED']]);
    expect(await harness.groupOf(2)).toMatchObject({ cleanupDeleteAfter: iso(endedAt + 7 * day) });
    await harness.at(6 * day);
    expect(await harness.setNumbers()).toEqual([1, 2, 3]);
    await harness.at(7 * day);
    expect(await harness.setNumbers()).toEqual([1]);
  });

  it('keeps every billed set of a member whose plan dropped to BASIC, and never treats them as an inactive free account', async () => {
    const harness = createHarness({ plan: 'BASIC' });
    for (const setNumber of [1, 2, 3]) await harness.connect(setNumber);
    harness.subscription.stored = subscriptionOf({ periodEnd: iso(startedAt + 60 * day) });
    for (const offset of [0, 5 * day, 9 * day, 31 * day, 40 * day]) await harness.at(offset);
    expect(harness.notify).not.toHaveBeenCalled();
    expect((await harness.groups()).every((group) => !group.lockedSince && !group.cleanupWarnedAt)).toBe(true);
    expect(await harness.setNumbers()).toEqual([1, 2, 3]);
  });

  it('leaves a BASIC member who still pays for sets alone with multiple accounts switched off too', async () => {
    const harness = createHarness({ plan: 'BASIC', multiAccountEnabled: false });
    for (const setNumber of [1, 2]) await harness.connect(setNumber);
    harness.subscription.stored = subscriptionOf({ periodEnd: iso(startedAt + 60 * day) });
    for (const offset of [0, 31 * day, 40 * day]) await harness.at(offset);
    expect(harness.notify).not.toHaveBeenCalled();
    expect(await harness.setNumbers()).toEqual([1, 2]);
  });

  it('follows rule 2 for a drop older than 7 days and for a member without bought sets', async () => {
    const old = createHarness();
    for (const setNumber of [1, 2]) await old.connect(setNumber);
    old.subscription.stored = subscriptionOf({ boughtSets: 1, status: 'EXPIRED', willRenew: false,
      periodEnd: iso(startedAt - 8 * day), lapsedFromSets: 1, lapsedAt: iso(startedAt - 8 * day) });
    await old.at(0);
    expect(await old.groupOf(2)).toMatchObject({ lockedSince: iso(startedAt) });
    await old.at(4 * day);
    expect(await old.warnedSets()).toEqual([[2, 'SET_LOCKED']]);
    expect(old.refresh).toHaveBeenCalled();

    // A Pro member without bought sets keeps only set 1 (every plan
    // includes one set since 2026-11-24).
    const none = createHarness();
    for (const setNumber of [1, 2, 3]) await none.connect(setNumber);
    await none.at(0);
    await none.at(4 * day);
    expect(await none.warnedSets()).toEqual([[2, 'SET_LOCKED'], [3, 'SET_LOCKED']]);
    expect(none.refresh).not.toHaveBeenCalled();
  });

  it('has push copy in every language and the app reason code', () => {
    expect(socialAccountSetCleanupReasonCodes.EXTRA_SET_ENDED).toBe('extra_set_ended');
    for (const language of ['th', 'en', 'vi', 'tl'] as const) {
      const warning = socialAccountSetCleanupMessage(language, { stage: 'warning', reason: 'EXTRA_SET_ENDED', setNumber: 4 });
      expect(warning.body).not.toBe(socialAccountSetCleanupMessage(language, { stage: 'warning', reason: 'SET_LOCKED', setNumber: 4 }).body);
      expect(`${warning.title} ${warning.body}`).not.toMatch(/postproxy|revenuecat|postpeer/i);
    }
  });
});
