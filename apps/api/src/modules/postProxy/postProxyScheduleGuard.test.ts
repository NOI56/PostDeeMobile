import { describe, expect, it, vi } from 'vitest';
import type { AutomaticPlatform } from '../reminders/reminderChannels.js';

import { readServerConfig } from '../../config/env.js';
import { createScheduledPublishPlanReader } from '../../workers/scheduledPublishPlan.js';
import { createInMemoryExtraAccountSetStore, type ExtraAccountSetState } from '../billing/extraAccountSetStore.js';
import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import { createPendingPlatformPostCanceller } from '../posts/pendingPlatformPostCanceller.js';
import type { PlatformSettings } from '../posts/platformSettings.js';
import { buildPlatformTarget } from '../posts/platformTargets.js';
import { createPostStore, type Platform } from '../posts/postStore.js';
import { createInMemorySocialConnectionStore, readConnectionSetNumber } from '../socialConnections/socialConnectionStore.js';
import { createSocialAccountSetAllowanceReader } from '../subscriptions/socialAccountSetLimit.js';
import {
  createSubscriptionStore,
  scheduledPublishRenewalGraceMs,
  type SubscriptionPlan,
  type SubscriptionStatus
} from '../subscriptions/subscriptionStore.js';
import { createFakePostProxyClient } from './fakePostProxyClient.js';
import { PostProxyRequestError, type PostProxyPlatform } from './postProxyClient.js';
import { createInMemoryPostProxyPendingDeleteStore } from './postProxyPendingDeleteStore.js';
import { createPostProxyPostSync } from './postProxyPostSync.js';
import { createPostProxyPublishing } from './postProxyPublishing.js';
import {
  createPostProxyScheduleGuard,
  postProxyScheduleGuardBatchPauseMs,
  postProxyScheduleGuardIntervalMs
} from './postProxyScheduleGuard.js';

const startedAt = '2026-11-22T10:00:00.000Z';
const seller = 'seller';
// Automatic platforms only.
const slugs = {
  TIKTOK: 'tiktok', YOUTUBE_SHORTS: 'youtube', INSTAGRAM_REELS: 'instagram', FACEBOOK_REELS: 'facebook',
  THREADS: 'threads'
} as Record<Platform, PostProxyPlatform>;
const settings = {
  TIKTOK: { publishMode: 'INBOX_DRAFT' as const },
  INSTAGRAM_REELS: { shareToFeed: true }
};
const genericFailure = 'Publishing to this platform failed. Please try again later.';
const tikTokDirect: PlatformSettings['TIKTOK'] = {
  publishMode: 'DIRECT_POST', privacyLevel: 'PUBLIC_TO_EVERYONE', disableComment: false, disableDuet: false,
  disableStitch: false, brandContentToggle: false, brandOrganicToggle: false, isAigc: false,
  videoDurationSeconds: 30, musicUsageConfirmed: true, brandedContentPolicyConfirmed: false,
  creatorInfoRevision: 'a'.repeat(64)
};
const tikTokDirectClosedMessage =
  'TikTok Direct Post is not available right now. No video was sent to TikTok. Send it to TikTok as a draft instead.';

const createHarness = async ({
  plan = 'PRO' as SubscriptionPlan,
  multiAccountEnabled = false,
  tikTokSettings = settings.TIKTOK as PlatformSettings['TIKTOK'],
  // The outbox and the guard read TIKTOK_DIRECT_POST_ENABLED separately, so
  // a test can switch it off after PostProxy took a Direct Post.
  outboxDirectPostEnabled = false,
  guardDirectPostEnabled = undefined as boolean | undefined,
  readAccountSetLimit = undefined as
    ((userId: string, plan: SubscriptionPlan | undefined) => Promise<number>) | undefined,
  // Replaces `plan` (a real reader, e.g. with the renewal grace).
  ownerPlanReader = undefined as ((userId: string) => Promise<SubscriptionPlan>) | undefined
} = {}) => {
  let current = new Date(startedAt);
  const now = () => current;
  const fake = createFakePostProxyClient({ now });
  const postStore = createPostStore();
  const platformPublishStore = createInMemoryPlatformPublishStore();
  const socialConnectionStore = createInMemorySocialConnectionStore();
  const notifier = { notifyPublishResult: vi.fn(async () => undefined) };
  const owner = { plan };
  const readOwnerPlan = vi.fn(ownerPlanReader ?? (async (_userId: string) => owner.plan));
  const lifetime = async <T>(_ownerId: string, operation: () => Promise<T>) => operation();
  const pendingDeletes = createInMemoryPostProxyPendingDeleteStore();
  const publishing = createPostProxyPublishing({
    client: fake, postStore, platformPublishStore, socialConnectionStore,
    resolveMediaUrl: async (key) => `https://r2.example/${key}`, notifier,
    assertOwnerActive: async () => undefined, runWithOwnerLifetime: lifetime, pendingDeletes, now,
    tikTokDirectPostEnabled: outboxDirectPostEnabled
  });
  const sync = createPostProxyPostSync({ client: fake, platformPublishStore, settlePost: publishing.settlePost, pendingDeletes, now });
  const guard = createPostProxyScheduleGuard({
    postStore, platformPublishStore, socialConnectionStore, sync, readOwnerPlan, multiAccountEnabled,
    ...(readAccountSetLimit ? { readAccountSetLimit } : {}),
    assertOwnerActive: async () => undefined, runWithOwnerLifetime: lifetime, now, batchSize: 2,
    ...(guardDirectPostEnabled !== undefined ? { tikTokDirectPostEnabled: guardDirectPostEnabled } : {})
  });
  const canceller = createPendingPlatformPostCanceller({
    postStore, publishQueue: { remove: vi.fn(async () => undefined) }, postProxyPostSync: sync
  });

  const groups = new Map<string, string>();
  // The account set each platform of a new post is bound to (default 1).
  const postSets = new Map<Platform, number>();
  const connect = async (platform: Platform, setNumber = 1, userId = seller) => {
    let groupId = groups.get(`${userId}:${setNumber}`);
    if (!groupId) {
      groupId = (await fake.createProfileGroup({ name: `${userId} ${setNumber}`, idempotencyKey: `${userId}-${setNumber}` })).id;
      groups.set(`${userId}:${setNumber}`, groupId);
      await socialConnectionStore.savePostProxyGroup!({ userId, setNumber, groupId });
    }
    const profile = fake.simulateConnection({ groupId, platform: slugs[platform], platformId: `${slugs[platform]}-${userId}-${setNumber}` });
    return socialConnectionStore.upsert({
      userId, platform: platform as never, provider: 'POSTPROXY', postPeerAccountId: profile.id,
      externalAccountId: `${slugs[platform]}-${userId}-${setNumber}`, setNumber
    });
  };

  const createPost = async (platforms: Platform[], scheduledAt?: string, userId = seller) => {
    const connections = await socialConnectionStore.listConnections({ userId });
    const targetSet = 1;
    const platformTargets = Object.fromEntries(platforms.map((platform) => [platform, buildPlatformTarget(
      connections.find((connection) => connection.platform === platform &&
        readConnectionSetNumber(connection) === (postSets.get(platform) ?? targetSet))!
    )]));
    const result = await postStore.createWithinMonthlyLimit({
      userId, caption: 'Launch day', videoS3Key: `uploads/${userId}/clip/video.mp4`, platforms,
      platformSettings: Object.fromEntries(platforms.map((platform) => [
        platform, platform === 'TIKTOK' ? tikTokSettings : settings[platform as keyof typeof settings]
      ])),
      platformTargets, ...(scheduledAt ? { scheduledAt } : {}),
      publishProvider: 'POSTPROXY', monthlyPostUnitLimit: 100, now: now().toISOString()
    });
    if (!result.ok) throw new Error('not created');
    await platformPublishStore.provider.ensurePending({
      postId: result.post.id, userId, platforms, nextAttemptAt: now().toISOString()
    });
    return result.post;
  };
  const resultsOf = (postId: string) => platformPublishStore.listForPostIds([postId]);
  const remoteIdOf = async (postId: string, platform: Platform) =>
    (await platformPublishStore.provider.listForPost(postId)).find((row) => row.platform === platform)?.providerPostId;
  const statusOf = async (postId: string, userId = seller) => (await postStore.findOwned({ postId, userId }))?.status;
  return {
    fake, postStore, platformPublishStore, socialConnectionStore, notifier, owner, readOwnerPlan, publishing, sync, guard,
    canceller, connect, createPost, postSets, resultsOf, remoteIdOf, statusOf, pendingDeletes, now,
    advance: (ms: number) => { current = new Date(current.getTime() + ms); }
  };
};

const later = '2026-11-23T10:00:00.000Z';

describe('PostProxy schedule guard', () => {
  it('cancels waiting future posts at PostProxy as PAID_PLAN_REQUIRED once the plan ends, and pushes once', async () => {
    const harness = await createHarness();
    await harness.connect('TIKTOK');
    await harness.connect('INSTAGRAM_REELS');
    const scheduled = await harness.createPost(['TIKTOK', 'INSTAGRAM_REELS'], later);
    const postNow = await harness.createPost(['TIKTOK']);
    const outboxOnly = await harness.createPost(['TIKTOK'], later);
    await harness.publishing.sendOutboxOnce();
    // The last row stays in our outbox.
    const outboxRow = (await harness.platformPublishStore.provider.listForPost(outboxOnly.id))[0]!;
    await harness.platformPublishStore.provider.requeue({
      postId: outboxOnly.id, platform: 'TIKTOK', expectedProviderPostId: outboxRow.providerPostId!, nextAttemptAt: later
    });
    await harness.fake.deletePost(outboxRow.providerPostId!);
    const remoteIds = [await harness.remoteIdOf(scheduled.id, 'TIKTOK'), await harness.remoteIdOf(scheduled.id, 'INSTAGRAM_REELS')];

    await harness.guard.sweepOnce();
    expect((await harness.resultsOf(scheduled.id)).map((result) => result.status)).toEqual(['PENDING', 'PENDING']);
    expect(await harness.statusOf(scheduled.id)).toBe('QUEUED');

    harness.owner.plan = 'BASIC';
    // The first sweep's batch was full (batchSize 2), so the next one resumes
    // after this owner and finds nobody; the one after starts again.
    await harness.guard.sweepOnce();
    await harness.guard.sweepOnce();
    await harness.guard.sweepOnce();

    for (const id of remoteIds) await expect(harness.fake.getPost(id!)).rejects.toMatchObject({ kind: 'not_found' });
    expect((await harness.resultsOf(scheduled.id)).map((result) => [result.status, result.errorMessage]))
      .toEqual([['FAILED', 'PAID_PLAN_REQUIRED'], ['FAILED', 'PAID_PLAN_REQUIRED']]);
    expect(await harness.statusOf(scheduled.id)).toBe('FAILED');
    expect(await harness.statusOf(outboxOnly.id)).toBe('FAILED');
    // A post set to publish now is going out: untouched.
    expect(await harness.statusOf(postNow.id)).toBe('QUEUED');
    expect(harness.notifier.notifyPublishResult).toHaveBeenCalledTimes(2);
    expect(harness.notifier.notifyPublishResult).toHaveBeenCalledWith({ userId: seller, postId: scheduled.id, outcome: 'FAILED' });
  });

  it('fails platforms whose account set is locked by the plan limit as SOCIAL_ACCOUNT_LOCKED', async () => {
    // Two usable sets (one included, one bought), then one: every plan
    // includes one set since 2026-11-24.
    const limit = { value: 2 };
    const harness = await createHarness({ plan: 'PRO', multiAccountEnabled: true,
      readAccountSetLimit: async () => limit.value });
    await harness.connect('TIKTOK', 1);
    await harness.connect('INSTAGRAM_REELS', 2);
    harness.postSets.set('INSTAGRAM_REELS', 2);
    const post = await harness.createPost(['TIKTOK', 'INSTAGRAM_REELS'], later);
    await harness.publishing.sendOutboxOnce();
    const instagramId = await harness.remoteIdOf(post.id, 'INSTAGRAM_REELS');

    await harness.guard.sweepOnce();
    expect((await harness.resultsOf(post.id)).map((result) => result.status)).toEqual(['PENDING', 'PENDING']);

    // A downgrade reported by RevenueCat checks the owner at once.
    harness.owner.plan = 'STARTER';
    limit.value = 1;
    await harness.guard.checkOwner(seller);

    await expect(harness.fake.getPost(instagramId!)).rejects.toMatchObject({ kind: 'not_found' });
    expect(await harness.resultsOf(post.id)).toEqual([
      expect.objectContaining({ platform: 'TIKTOK', status: 'PENDING' }),
      expect.objectContaining({ platform: 'INSTAGRAM_REELS', status: 'FAILED', errorMessage: 'SOCIAL_ACCOUNT_LOCKED' })
    ]);
    expect(await harness.statusOf(post.id)).toBe('QUEUED');
  });

  it('counts bought extra sets and locks their posts once the bought sets drop', async () => {
    const bought = { value: 3 };
    const harness = await createHarness({ plan: 'PRO', multiAccountEnabled: true,
      readAccountSetLimit: async () => 1 + bought.value });
    await harness.connect('TIKTOK', 1);
    await harness.connect('INSTAGRAM_REELS', 4);
    harness.postSets.set('INSTAGRAM_REELS', 4);
    const post = await harness.createPost(['TIKTOK', 'INSTAGRAM_REELS'], later);
    await harness.publishing.sendOutboxOnce();

    await harness.guard.checkOwner(seller);
    expect((await harness.resultsOf(post.id)).map((result) => result.status)).toEqual(['PENDING', 'PENDING']);

    bought.value = 0;
    await harness.guard.checkOwner(seller);
    expect(await harness.resultsOf(post.id)).toEqual([
      expect.objectContaining({ platform: 'TIKTOK', status: 'PENDING' }),
      expect.objectContaining({ platform: 'INSTAGRAM_REELS', status: 'FAILED', errorMessage: 'SOCIAL_ACCOUNT_LOCKED' })
    ]);
  });

  it('keeps rows waiting when PostProxy cannot delete them and tries again on the next sweep', async () => {
    const harness = await createHarness({ plan: 'BASIC' });
    await harness.connect('TIKTOK');
    const post = await harness.createPost(['TIKTOK'], later);
    await harness.publishing.sendOutboxOnce();
    harness.fake.failNext(new PostProxyRequestError({ operation: 'deletePost', kind: 'timeout' }));

    await harness.guard.sweepOnce();
    expect(await harness.resultsOf(post.id)).toEqual([expect.objectContaining({ status: 'PENDING' })]);

    await harness.guard.sweepOnce();
    expect(await harness.resultsOf(post.id)).toEqual([expect.objectContaining({ status: 'FAILED', errorMessage: 'PAID_PLAN_REQUIRED' })]);
  });

  it('runs every 10 minutes, checks a bounded batch of owners per sweep and checks one owner on demand', async () => {
    // A paid plan, so every post keeps waiting and each owner stays swept.
    const harness = await createHarness({ plan: 'PRO' });
    for (const userId of ['owner-a', 'owner-b', 'owner-c']) {
      await harness.connect('TIKTOK', 1, userId);
      await harness.createPost(['TIKTOK'], later, userId);
    }

    await harness.guard.runIfDue();
    // batchSize 2: owner-a and owner-b.
    expect(harness.readOwnerPlan.mock.calls.map(([userId]) => userId)).toEqual(['owner-a', 'owner-b']);
    await harness.guard.runIfDue();
    expect(harness.readOwnerPlan).toHaveBeenCalledTimes(2);
    harness.advance(postProxyScheduleGuardIntervalMs);
    await harness.guard.runIfDue();
    expect(harness.readOwnerPlan.mock.calls.map(([userId]) => userId)).toEqual(['owner-a', 'owner-b', 'owner-c']);

    harness.readOwnerPlan.mockClear();
    await harness.guard.checkOwner('owner-a');
    expect(harness.readOwnerPlan).toHaveBeenCalledWith('owner-a');
  });

  it('finishes a cycle with more owners than one batch within minutes instead of one batch per 10 minutes', async () => {
    const harness = await createHarness({ plan: 'PRO' });
    const owners = ['owner-a', 'owner-b', 'owner-c', 'owner-d', 'owner-e'];
    for (const userId of owners) {
      await harness.connect('TIKTOK', 1, userId);
      await harness.createPost(['TIKTOK'], later, userId);
    }
    const checked = () => harness.readOwnerPlan.mock.calls.map(([userId]) => userId);

    await harness.guard.runIfDue();
    expect(checked()).toEqual(['owner-a', 'owner-b']);
    // A poll right after adds no work: the next batch waits its short pause,
    // so one poll never carries more than one batch.
    await harness.guard.runIfDue();
    expect(checked()).toEqual(['owner-a', 'owner-b']);
    harness.advance(postProxyScheduleGuardBatchPauseMs);
    await harness.guard.runIfDue();
    expect(checked()).toEqual(['owner-a', 'owner-b', 'owner-c', 'owner-d']);
    harness.advance(postProxyScheduleGuardBatchPauseMs);
    await harness.guard.runIfDue();
    expect(checked()).toEqual(owners);
    // The short batch ended the cycle: the next starts 10 minutes after the
    // previous one started, from the first owner.
    harness.advance(postProxyScheduleGuardBatchPauseMs);
    await harness.guard.runIfDue();
    expect(checked()).toEqual(owners);
    harness.advance(postProxyScheduleGuardIntervalMs);
    await harness.guard.runIfDue();
    expect(checked()).toEqual([...owners, 'owner-a', 'owner-b']);
  });

  it('returns the units of every platform it fails, once', async () => {
    const harness = await createHarness();
    await harness.connect('TIKTOK');
    await harness.connect('INSTAGRAM_REELS');
    const post = await harness.createPost(['TIKTOK', 'INSTAGRAM_REELS'], later);
    await harness.publishing.sendOutboxOnce();
    const units = () => harness.postStore.countMonthlyPostUnits({ userId: seller, now: startedAt });
    await expect(units()).resolves.toBe(2);

    harness.owner.plan = 'BASIC';
    await harness.guard.checkOwner(seller);
    await harness.guard.checkOwner(seller);

    expect(await harness.statusOf(post.id)).toBe('FAILED');
    expect((await harness.postStore.findOwned({ postId: post.id, userId: seller }))?.refundedPlatforms)
      .toEqual(['TIKTOK', 'INSTAGRAM_REELS']);
    await expect(units()).resolves.toBe(0);
  });

  it('fails overdue outbox rows while PostProxy calls are paused, and leaves rows PostProxy holds until it answers', async () => {
    let paused = true;
    const harness = await createHarness();
    await harness.connect('TIKTOK');
    await harness.connect('INSTAGRAM_REELS');
    // Accepted, due tomorrow.
    const held = await harness.createPost(['INSTAGRAM_REELS'], later);
    await harness.publishing.sendOutboxOnce();
    // Never handed over (PostProxy refused creates) and already an hour late.
    const overdue = await harness.createPost(['TIKTOK'], '2026-11-22T10:30:00.000Z');
    harness.advance(90 * 60_000);
    const guard = createPostProxyScheduleGuard({
      postStore: harness.postStore, platformPublishStore: harness.platformPublishStore,
      socialConnectionStore: harness.socialConnectionStore, sync: harness.sync, readOwnerPlan: harness.readOwnerPlan,
      assertOwnerActive: async () => undefined, runWithOwnerLifetime: async (_ownerId, operation) => operation(),
      isPaused: () => paused, now: () => new Date('2026-11-22T11:30:00.000Z')
    });
    harness.owner.plan = 'BASIC';
    const deletes = harness.fake.calls.filter((call) => call === 'deletePost').length;

    await guard.sweepOnce();
    expect(await harness.resultsOf(overdue.id)).toEqual([
      expect.objectContaining({ status: 'FAILED', errorMessage: 'PAID_PLAN_REQUIRED' })
    ]);
    expect((await harness.postStore.findOwned({ postId: overdue.id, userId: seller }))?.refundedPlatforms).toEqual(['TIKTOK']);
    // No PostProxy call while paused; the held row keeps waiting.
    expect(harness.fake.calls.filter((call) => call === 'deletePost')).toHaveLength(deletes);
    expect(await harness.resultsOf(held.id)).toEqual([expect.objectContaining({ status: 'PENDING' })]);

    paused = false;
    await guard.sweepOnce();
    expect(await harness.resultsOf(held.id)).toEqual([
      expect.objectContaining({ status: 'FAILED', errorMessage: 'PAID_PLAN_REQUIRED' })
    ]);
  });

  it('reads only the owner\'s waiting posts, in one batch', async () => {
    const harness = await createHarness();
    await harness.connect('TIKTOK');
    await harness.createPost(['TIKTOK'], later);
    await harness.createPost(['TIKTOK'], later);
    const list = vi.spyOn(harness.postStore, 'list');
    const findOwned = vi.spyOn(harness.postStore, 'findOwned');
    const findManyOwned = vi.spyOn(harness.postStore, 'findManyOwned');

    await harness.guard.checkOwner(seller);

    expect(list).not.toHaveBeenCalled();
    expect(findOwned).not.toHaveBeenCalled();
    expect(findManyOwned).toHaveBeenCalledTimes(1);
    expect(findManyOwned.mock.calls[0]![0].postIds).toHaveLength(2);
  });

  it('stops waiting TikTok Direct Posts at PostProxy once the switch is off, and returns their units', async () => {
    const harness = await createHarness({ tikTokSettings: tikTokDirect, outboxDirectPostEnabled: true });
    await harness.connect('TIKTOK');
    await harness.connect('INSTAGRAM_REELS');
    const scheduled = await harness.createPost(['TIKTOK', 'INSTAGRAM_REELS'], later);
    const postNow = await harness.createPost(['TIKTOK']);
    await harness.publishing.sendOutboxOnce();
    const tiktokId = await harness.remoteIdOf(scheduled.id, 'TIKTOK');
    expect(tiktokId).toBeDefined();

    // The guard runs with the switch off (the owner turned it off after
    // PostProxy took the post).
    await harness.guard.checkOwner(seller);

    await expect(harness.fake.getPost(tiktokId!)).rejects.toMatchObject({ kind: 'not_found' });
    expect(await harness.resultsOf(scheduled.id)).toEqual([
      expect.objectContaining({ platform: 'TIKTOK', status: 'FAILED', errorMessage: tikTokDirectClosedMessage }),
      expect.objectContaining({ platform: 'INSTAGRAM_REELS', status: 'PENDING' })
    ]);
    expect((await harness.postStore.findOwned({ postId: scheduled.id, userId: seller }))?.refundedPlatforms)
      .toEqual(['TIKTOK']);
    expect(await harness.statusOf(scheduled.id)).toBe('QUEUED');
    // A post set to publish now is going out: untouched.
    expect(await harness.statusOf(postNow.id)).toBe('QUEUED');
  });

  it('still stops waiting TikTok Direct Posts when the plan cannot be read', async () => {
    const harness = await createHarness({ tikTokSettings: tikTokDirect, outboxDirectPostEnabled: true });
    await harness.connect('TIKTOK');
    await harness.connect('INSTAGRAM_REELS');
    const post = await harness.createPost(['TIKTOK', 'INSTAGRAM_REELS'], later);
    await harness.publishing.sendOutboxOnce();
    harness.readOwnerPlan.mockRejectedValue(new Error('subscription read failed'));

    await harness.guard.checkOwner(seller);

    expect(await harness.resultsOf(post.id)).toEqual([
      expect.objectContaining({ platform: 'TIKTOK', status: 'FAILED', errorMessage: tikTokDirectClosedMessage }),
      expect.objectContaining({ platform: 'INSTAGRAM_REELS', status: 'PENDING' })
    ]);
    expect((await harness.postStore.findOwned({ postId: post.id, userId: seller }))?.refundedPlatforms).toEqual(['TIKTOK']);
  });

  it('keeps checking the owner\'s other posts when one cannot be stopped at PostProxy', async () => {
    const harness = await createHarness({ tikTokSettings: tikTokDirect, outboxDirectPostEnabled: true });
    await harness.connect('TIKTOK');
    const first = await harness.createPost(['TIKTOK'], later);
    const second = await harness.createPost(['TIKTOK'], later);
    await harness.publishing.sendOutboxOnce();
    harness.fake.failNext(new PostProxyRequestError({ operation: 'deletePost', kind: 'timeout' }));

    await harness.guard.checkOwner(seller);
    const statuses = async () => [
      ...(await harness.resultsOf(first.id)), ...(await harness.resultsOf(second.id))
    ].map((row) => row.status).sort();
    expect(await statuses()).toEqual(['FAILED', 'PENDING']);

    await harness.guard.checkOwner(seller);
    expect(await statuses()).toEqual(['FAILED', 'FAILED']);
    for (const post of [first, second]) {
      expect((await harness.postStore.findOwned({ postId: post.id, userId: seller }))?.refundedPlatforms).toEqual(['TIKTOK']);
    }
  });

  it('gives each platform its own reason and one refund when the switch is off and the plan ended', async () => {
    const harness = await createHarness({ tikTokSettings: tikTokDirect, outboxDirectPostEnabled: true });
    await harness.connect('TIKTOK');
    await harness.connect('INSTAGRAM_REELS');
    const post = await harness.createPost(['TIKTOK', 'INSTAGRAM_REELS'], later);
    await harness.publishing.sendOutboxOnce();
    harness.owner.plan = 'BASIC';

    await harness.guard.checkOwner(seller);
    const expected = [
      expect.objectContaining({ platform: 'TIKTOK', status: 'FAILED', errorMessage: tikTokDirectClosedMessage }),
      expect.objectContaining({ platform: 'INSTAGRAM_REELS', status: 'FAILED', errorMessage: 'PAID_PLAN_REQUIRED' })
    ];
    expect(await harness.resultsOf(post.id)).toEqual(expected);
    const refunded = async () =>
      [...((await harness.postStore.findOwned({ postId: post.id, userId: seller }))?.refundedPlatforms ?? [])].sort();
    expect(await refunded()).toEqual(['INSTAGRAM_REELS', 'TIKTOK']);

    // A second check changes nothing and refunds nothing again.
    await harness.guard.checkOwner(seller);
    expect(await harness.resultsOf(post.id)).toEqual(expected);
    expect(await refunded()).toEqual(['INSTAGRAM_REELS', 'TIKTOK']);
  });

  it('leaves waiting TikTok Direct Posts alone while the switch is on, and stops them without a plan reader', async () => {
    const harness = await createHarness({
      tikTokSettings: tikTokDirect, outboxDirectPostEnabled: true, guardDirectPostEnabled: true
    });
    await harness.connect('TIKTOK');
    const post = await harness.createPost(['TIKTOK'], later);
    await harness.publishing.sendOutboxOnce();
    await harness.guard.checkOwner(seller);
    expect((await harness.resultsOf(post.id))[0]).toMatchObject({ status: 'PENDING' });

    const noPlanReader = createPostProxyScheduleGuard({
      postStore: harness.postStore, platformPublishStore: harness.platformPublishStore,
      socialConnectionStore: harness.socialConnectionStore, sync: harness.sync, tikTokDirectPostEnabled: false,
      // The test clock, not the real one: the post time is a fixed date.
      now: () => new Date(startedAt),
      assertOwnerActive: async () => undefined, runWithOwnerLifetime: async (_ownerId, operation) => operation()
    });
    await noPlanReader.checkOwner(seller);
    expect((await harness.resultsOf(post.id))[0]).toMatchObject({ status: 'FAILED', errorMessage: tikTokDirectClosedMessage });
    expect(await harness.statusOf(post.id)).toBe('FAILED');
  });

  it('does nothing without a plan reader (local mock plans)', async () => {
    const harness = await createHarness({ plan: 'BASIC' });
    await harness.connect('TIKTOK');
    const post = await harness.createPost(['TIKTOK'], later);
    const guard = createPostProxyScheduleGuard({
      postStore: harness.postStore, platformPublishStore: harness.platformPublishStore,
      socialConnectionStore: harness.socialConnectionStore, sync: harness.sync,
      assertOwnerActive: async () => undefined, runWithOwnerLifetime: async (_ownerId, operation) => operation()
    });
    await guard.sweepOnce();
    await guard.checkOwner(seller);
    expect(await harness.statusOf(post.id)).toBe('QUEUED');
  });
});

// Google Play renews at the period end; RevenueCat's RENEWAL event arrives
// minutes (after a 5xx of ours, hours) later. A guard check in that gap must
// not cancel a paying member's schedule. The guard reads the plan and the
// set limit through the same scheduled-publish readers as app.ts.
describe('PostProxy schedule guard and a late renewal event', () => {
  const periodEnd = '2026-11-22T11:00:00.000Z';
  const tenMinutesPastEnd = 70 * 60_000;
  const untilGraceEnds = scheduledPublishRenewalGraceMs - 10 * 60_000;
  // Far enough ahead that the post is still waiting 24 hours after the end.
  const farLater = '2026-11-26T10:00:00.000Z';
  const config = readServerConfig({ AUTH_PROVIDER: 'firebase', FIREBASE_PROJECT_ID: 'test-project' });

  const createRenewingHarness = async () => {
    let readPlan: (userId: string) => Promise<SubscriptionPlan> = async () => 'BASIC';
    const harness = await createHarness({ ownerPlanReader: (userId) => readPlan(userId) });
    const subscriptions = createSubscriptionStore({ now: () => harness.now().toISOString() });
    await subscriptions.activatePlan({ id: seller, provider: 'firebase' }, 'PRO', {
      billingSubscriptionId: `revenuecat:${seller}`, currentPeriodEnd: periodEnd
    });
    readPlan = createScheduledPublishPlanReader({ config, subscriptionStore: subscriptions, now: harness.now })!;
    await harness.connect('TIKTOK');
    const post = await harness.createPost(['TIKTOK'], farLater);
    await harness.publishing.sendOutboxOnce();
    return { ...harness, subscriptions, post };
  };

  it('keeps the waiting posts of an ACTIVE paid plan whose period ended minutes ago, and stops them after 24 hours', async () => {
    const harness = await createRenewingHarness();
    harness.advance(tenMinutesPastEnd);

    await harness.guard.checkOwner(seller);
    await harness.guard.sweepOnce();
    expect(await harness.resultsOf(harness.post.id)).toEqual([expect.objectContaining({ status: 'PENDING' })]);
    expect(await harness.statusOf(harness.post.id)).toBe('QUEUED');
    // Everywhere else the plan already reads BASIC.
    await expect(harness.subscriptions.getPlan({ id: seller, provider: 'firebase' })).resolves.toBe('BASIC');

    harness.advance(untilGraceEnds);
    await harness.guard.checkOwner(seller);
    expect(await harness.resultsOf(harness.post.id))
      .toEqual([expect.objectContaining({ status: 'FAILED', errorMessage: 'PAID_PLAN_REQUIRED' })]);
    expect(await harness.statusOf(harness.post.id)).toBe('FAILED');
  });

  it.each<[string, SubscriptionStatus]>([
    ['expiry or refund', 'CANCELED'],
    ['store hold', 'PAST_DUE']
  ])('stops them at once once RevenueCat reported the %s', async (_reason, status) => {
    const harness = await createRenewingHarness();
    harness.advance(tenMinutesPastEnd);
    await harness.subscriptions.updateStatusByBillingSubscriptionId({ billingSubscriptionId: `revenuecat:${seller}`, status });

    await harness.guard.checkOwner(seller);

    expect(await harness.resultsOf(harness.post.id))
      .toEqual([expect.objectContaining({ status: 'FAILED', errorMessage: 'PAID_PLAN_REQUIRED' })]);
  });

  const createExtraSetHarness = async () => {
    const extraSets = createInMemoryExtraAccountSetStore();
    let readLimit: (userId: string, plan: SubscriptionPlan | undefined) => Promise<number> = async () => 1;
    const harness = await createHarness({ plan: 'PRO', multiAccountEnabled: true,
      readAccountSetLimit: (userId, plan) => readLimit(userId, plan) });
    readLimit = createSocialAccountSetAllowanceReader({
      multiAccountEnabled: true, extraSetsEnabled: true, readSubscription: extraSets.read, now: harness.now
    }).readScheduledPublishLimit;
    const snapshot = (eventId: string, overrides: Partial<ExtraAccountSetState> = {}) => extraSets.applySnapshot({
      userId: seller, eventId, eventTimestampMs: harness.now().getTime(),
      state: {
        productId: 'postdee_extra_sets_1_monthly', boughtSets: 1, status: 'ACTIVE', periodEnd, willRenew: true,
        billingIssue: false, continuingSets: 0, store: 'PLAY_STORE', environment: 'PRODUCTION', ...overrides
      }
    });
    await snapshot('read-1');
    await harness.connect('TIKTOK', 1);
    await harness.connect('INSTAGRAM_REELS', 2);
    harness.postSets.set('INSTAGRAM_REELS', 2);
    const post = await harness.createPost(['TIKTOK', 'INSTAGRAM_REELS'], farLater);
    await harness.publishing.sendOutboxOnce();
    return { ...harness, snapshot, post };
  };

  it('keeps posts on a bought extra set whose renewal event is late, and locks them after 24 hours', async () => {
    const harness = await createExtraSetHarness();
    harness.advance(tenMinutesPastEnd);

    await harness.guard.checkOwner(seller);
    expect((await harness.resultsOf(harness.post.id)).map((result) => result.status)).toEqual(['PENDING', 'PENDING']);

    harness.advance(untilGraceEnds);
    await harness.guard.checkOwner(seller);
    expect(await harness.resultsOf(harness.post.id)).toEqual([
      expect.objectContaining({ platform: 'TIKTOK', status: 'PENDING' }),
      expect.objectContaining({ platform: 'INSTAGRAM_REELS', status: 'FAILED', errorMessage: 'SOCIAL_ACCOUNT_LOCKED' })
    ]);
  });

  it.each<[string, Partial<ExtraAccountSetState>]>([
    ['renewal was turned off', { willRenew: false }],
    ['the add-on expired', { status: 'EXPIRED' }],
    ['billing failed', { status: 'BILLING_ISSUE', billingIssue: true }]
  ])('locks posts on the extra set at once when %s', async (_reason, overrides) => {
    const harness = await createExtraSetHarness();
    harness.advance(tenMinutesPastEnd);
    await harness.snapshot('read-2', overrides);

    await harness.guard.checkOwner(seller);

    expect(await harness.resultsOf(harness.post.id)).toEqual([
      expect.objectContaining({ platform: 'TIKTOK', status: 'PENDING' }),
      expect.objectContaining({ platform: 'INSTAGRAM_REELS', status: 'FAILED', errorMessage: 'SOCIAL_ACCOUNT_LOCKED' })
    ]);
  });
});

describe('cancelling PostProxy posts when an account leaves', () => {
  it('transfer: deletes at PostProxy, removes single-platform posts and trims the platform from others', async () => {
    const harness = await createHarness();
    const tiktok = await harness.connect('TIKTOK');
    await harness.connect('INSTAGRAM_REELS');
    const single = await harness.createPost(['TIKTOK'], later);
    const mixed = await harness.createPost(['TIKTOK', 'INSTAGRAM_REELS'], later);
    await harness.publishing.sendOutboxOnce();
    const tiktokIds = [await harness.remoteIdOf(single.id, 'TIKTOK'), await harness.remoteIdOf(mixed.id, 'TIKTOK')];
    const instagramId = await harness.remoteIdOf(mixed.id, 'INSTAGRAM_REELS');

    const result = await harness.canceller({ userId: seller, platform: 'TIKTOK', accountId: tiktok.postPeerAccountId });

    expect(result).toMatchObject({ removedPosts: 1, trimmedPosts: 1 });
    for (const id of tiktokIds) await expect(harness.fake.getPost(id!)).rejects.toMatchObject({ kind: 'not_found' });
    await expect(harness.fake.getPost(instagramId!)).resolves.toMatchObject({ id: instagramId });
    expect(await harness.postStore.findOwned({ postId: single.id, userId: seller })).toBeUndefined();
    expect((await harness.postStore.findOwned({ postId: mixed.id, userId: seller }))?.platforms).toEqual(['INSTAGRAM_REELS']);
    expect((await harness.platformPublishStore.provider.listForPost(mixed.id)).map((row) => row.platform)).toEqual(['INSTAGRAM_REELS']);
  });

  it('transfer: still cancels locally when PostProxy cannot delete (the holder\'s profile is gone)', async () => {
    const harness = await createHarness();
    const tiktok = await harness.connect('TIKTOK');
    await harness.connect('INSTAGRAM_REELS');
    const post = await harness.createPost(['TIKTOK'], later);
    const mixed = await harness.createPost(['TIKTOK', 'INSTAGRAM_REELS'], later);
    await harness.publishing.sendOutboxOnce();
    const remoteIds = [await harness.remoteIdOf(post.id, 'TIKTOK'), await harness.remoteIdOf(mixed.id, 'TIKTOK')];
    const deletePost = harness.fake.deletePost.bind(harness.fake);
    vi.spyOn(harness.fake, 'deletePost')
      .mockRejectedValueOnce(new PostProxyRequestError({ operation: 'deletePost', kind: 'network' }))
      .mockRejectedValueOnce(new PostProxyRequestError({ operation: 'deletePost', kind: 'network' }))
      .mockImplementation(deletePost);

    await expect(harness.canceller({ userId: seller, platform: 'TIKTOK', accountId: tiktok.postPeerAccountId }))
      .resolves.toMatchObject({ removedPosts: 1, trimmedPosts: 1 });
    expect(await harness.postStore.findOwned({ postId: post.id, userId: seller })).toBeUndefined();
    // Both deletes are owed and retried until PostProxy confirms.
    expect([...harness.pendingDeletes.records.keys()].sort()).toEqual([...remoteIds].sort());
    await harness.publishing.retryPendingDeletesOnce();
    expect([...harness.pendingDeletes.records.keys()]).toEqual([]);
    for (const id of remoteIds) await expect(harness.fake.getPost(id!)).rejects.toMatchObject({ kind: 'not_found' });
  });

  it('owes nothing when PostProxy cannot delete and the local removal does not happen either', async () => {
    const harness = await createHarness();
    await harness.connect('TIKTOK');
    const post = await harness.createPost(['TIKTOK'], later);
    await harness.publishing.sendOutboxOnce();
    const remoteId = (await harness.remoteIdOf(post.id, 'TIKTOK'))!;
    harness.fake.failNext(new PostProxyRequestError({ operation: 'deletePost', kind: 'network' }));

    const removed = await harness.sync.cancelPost({
      post: structuredClone(post), remove: async () => false, onProviderFailure: 'continue'
    });

    expect(removed).toBe(false);
    // The post keeps waiting, so PostProxy keeps it too.
    expect(harness.pendingDeletes.records.size).toBe(0);
    await expect(harness.fake.getPost(remoteId)).resolves.toMatchObject({ id: remoteId });
    expect(await harness.remoteIdOf(post.id, 'TIKTOK')).toBe(remoteId);
  });

  it('fail mode (reconnect to another account): fails only posts bound to the account that left', async () => {
    const harness = await createHarness();
    const tiktok = await harness.connect('TIKTOK');
    const bound = await harness.createPost(['TIKTOK'], later);
    await harness.publishing.sendOutboxOnce();
    const legacy = await harness.postStore.create({
      userId: seller, caption: 'old', videoS3Key: `uploads/${seller}/old.mp4`, platforms: ['TIKTOK'], scheduledAt: later
    });

    // Same profile id, but the slot now holds another TikTok account: kept.
    await expect(harness.canceller({
      userId: seller, platform: 'TIKTOK', accountId: tiktok.postPeerAccountId, externalAccountId: 'someone-else', mode: 'fail'
    })).resolves.toMatchObject({ removedPosts: 0, trimmedPosts: 0 });
    expect(await harness.statusOf(bound.id)).toBe('QUEUED');

    const result = await harness.canceller({
      userId: seller, platform: 'TIKTOK', accountId: tiktok.postPeerAccountId,
      externalAccountId: tiktok.externalAccountId!, mode: 'fail'
    });
    expect(result).toMatchObject({ failedPlatforms: 1, removedPosts: 0 });
    expect(await harness.resultsOf(bound.id)).toEqual([
      expect.objectContaining({ status: 'FAILED', errorMessage: genericFailure })
    ]);
    expect(await harness.statusOf(bound.id)).toBe('FAILED');
    // Never sent: its unit goes back.
    expect((await harness.postStore.findOwned({ postId: bound.id, userId: seller }))?.refundedPlatforms).toEqual(['TIKTOK']);
    expect(harness.notifier.notifyPublishResult).toHaveBeenCalledTimes(1);
    // A post queued for PostPeer keeps today's publish-time check.
    expect(await harness.statusOf(legacy.id)).toBe('QUEUED');
  });
});
