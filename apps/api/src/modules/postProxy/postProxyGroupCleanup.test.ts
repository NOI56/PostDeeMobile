import { describe, expect, it, vi } from 'vitest';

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
import { createPostProxyPostSync } from './postProxyPostSync.js';
import { createPostProxyPublishing } from './postProxyPublishing.js';

const startedAt = Date.parse('2026-11-22T10:00:00.000Z');
const day = 24 * 60 * 60 * 1000;
const hour = 60 * 60 * 1000;
const slugs: Record<SocialConnectionPlatform, PostProxyPlatform> = {
  TIKTOK: 'tiktok', YOUTUBE_SHORTS: 'youtube', INSTAGRAM_REELS: 'instagram', FACEBOOK_REELS: 'facebook'
};

const createHarness = async ({
  plan = 'PRO' as SubscriptionPlan,
  multiAccountEnabled = true,
  mode = 'on' as 'on' | 'dry_run',
  scope,
  endedPaidPlan = false,
  client
}: {
  plan?: SubscriptionPlan;
  multiAccountEnabled?: boolean;
  mode?: 'on' | 'dry_run';
  scope?: PaidPlanEndCleanupScope;
  endedPaidPlan?: boolean;
  client?: (fake: ReturnType<typeof createFakePostProxyClient>) => Pick<PostProxyClient, 'listProfiles' | 'deleteProfileGroup'>;
} = {}) => {
  let current = startedAt;
  const now = () => new Date(current);
  const fake = createFakePostProxyClient({ now });
  const store = createInMemorySocialConnectionStore({ now: () => now().toISOString() });
  const userStore = createUserStore({ now: () => now().toISOString() });
  const posts: QueuedPost[] = [];
  const postStore = { list: vi.fn(async (filter?: { userId?: string }) => posts.filter((post) => post.userId === filter?.userId)) };
  const plans = new Map<string, SubscriptionPlan>();
  const notify = vi.fn<NotifySocialAccountSetCleanup>(async () => undefined);
  const cancel = vi.fn<CancelPendingPlatformPosts>(async () => ({ removedPosts: 0, trimmedPosts: 0 }));
  const log = vi.fn();
  const sweeper = createPostProxyGroupCleanupSweeper({
    mode,
    client: client ? client(fake) : fake,
    store: store as Parameters<typeof createPostProxyGroupCleanupSweeper>[0]['store'],
    userStore,
    postStore,
    cancelPendingPlatformPosts: cancel,
    notify,
    readOwnerPlan: async (userId) => plans.get(userId) ?? plan,
    readEndedPaidPlan: async () => endedPaidPlan,
    multiAccountEnabled,
    assertOwnerActive: async () => undefined,
    runWithOwnerLifetime: async (_ownerId, operation) => operation(),
    now,
    log,
    ...(scope ? { scope } : {})
  });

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
    remoteGroupExists, at, setPlan: (userId: string, next: SubscriptionPlan) => plans.set(userId, next)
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
      cleanupWarnReason: 'SET_LOCKED', cleanupWarnedAt: new Date(startedAt + 4 * day).toISOString()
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
  });

  it('withdraws the warning when the plan is renewed, and starts over if it ends again', async () => {
    const harness = await createHarness();
    await harness.connect('TIKTOK', 1);
    await harness.connect('INSTAGRAM_REELS', 2);
    harness.setPlan('seller', 'BASIC');
    await harness.at(0);
    await harness.at(4 * day);
    expect(harness.notify).toHaveBeenCalledTimes(1);

    harness.setPlan('seller', 'PRO');
    await harness.at(5 * day);
    expect((await harness.groupsOf()).find((group) => group.setNumber === 2)).toEqual(expect.not.objectContaining({
      lockedSince: expect.anything(), cleanupWarnedAt: expect.anything()
    }));
    await harness.at(8 * day);
    expect(await harness.groupsOf()).toHaveLength(2);

    harness.setPlan('seller', 'BASIC');
    await harness.at(9 * day);
    await harness.at(12 * day);
    expect(harness.notify).toHaveBeenCalledTimes(1);
    await harness.at(13 * day);
    expect(harness.notify).toHaveBeenCalledTimes(2);
    await harness.at(16 * day);
    expect((await harness.groupsOf()).map((group) => group.setNumber)).toEqual([1]);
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
      const harness = await createHarness({ plan: 'BASIC', multiAccountEnabled: false, endedPaidPlan: true, scope });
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
    await harness.at(27 * day);
    expect(harness.notify).toHaveBeenCalledTimes(1);

    await harness.userStore.recordActivity!('seller', new Date(startedAt + 28 * day));
    await harness.at(28 * day);
    expect((await harness.groupsOf())[0]!.cleanupWarnedAt).toBeUndefined();
    await harness.at(31 * day);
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

  it('deletes a group without any profile after 14 days with no push at all', async () => {
    const harness = await createHarness();
    await harness.connect('TIKTOK', 1);
    const emptyGroup = await harness.ensureGroup(2);
    await harness.at(0);
    await harness.at(14 * day + 1);
    expect(await harness.remoteGroupExists(emptyGroup)).toBe(false);
    expect((await harness.groupsOf()).map((group) => group.setNumber)).toEqual([1]);
    expect(harness.notify).not.toHaveBeenCalled();
    expect(harness.cancel).not.toHaveBeenCalled();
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
        deleteProfileGroup: fake.deleteProfileGroup
      })
    });
    await harness.connect('TIKTOK', 1);
    const errors = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    await harness.at(0);
    errors.mockRestore();
    expect((await harness.groupsOf())[0]).toEqual(expect.not.objectContaining({ unhealthySince: expect.anything() }));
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
