import { describe, expect, it, vi } from 'vitest';
import type { AutomaticPlatform } from '../reminders/reminderChannels.js';

import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import { buildPlatformTarget } from '../posts/platformTargets.js';
import type { PlatformSettings, TikTokDirectPostSettings } from '../posts/platformSettings.js';
import { createPostStore, type Platform, type QueuedPost } from '../posts/postStore.js';
import { createInMemorySocialConnectionStore } from '../socialConnections/socialConnectionStore.js';
import type { SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { ManagedUploadServiceError } from '../uploads/managedUploadService.js';
import { createFakePostProxyClient } from './fakePostProxyClient.js';
import { PostProxyApiError, PostProxyRequestError, type PostProxyPlatform } from './postProxyClient.js';
import { createInMemoryPostProxyPendingDeleteStore } from './postProxyPendingDeleteStore.js';
import {
  createPostProxyPublishing,
  postProxyMediaFailedMessage,
  postProxyPlatformRejectedMessages,
  postProxyPostLostMessage,
  postProxyPostRejectedMessage,
  postProxyReconcileIntervalMs,
  postProxyYouTubeUploadLimitMessage
} from './postProxyPublishing.js';
import { createPostProxyPostSync } from './postProxyPostSync.js';
import type { PostProxyWebhookEvent } from './postProxyWebhookRoutes.js';
import { createInMemoryProviderWebhookEventStore } from './providerWebhookEventStore.js';

const startedAt = '2026-11-22T10:00:00.000Z';
const seller = 'seller';

// Automatic platforms only.
const slugs = {
  TIKTOK: 'tiktok', YOUTUBE_SHORTS: 'youtube', INSTAGRAM_REELS: 'instagram', FACEBOOK_REELS: 'facebook',
  THREADS: 'threads'
} as Record<Platform, PostProxyPlatform>;

const explicitSettings: PlatformSettings = {
  TIKTOK: { publishMode: 'INBOX_DRAFT' },
  YOUTUBE_SHORTS: {
    title: 'My short', visibility: 'unlisted', madeForKids: false, containsSyntheticMedia: true,
    caption: 'YouTube description'
  },
  INSTAGRAM_REELS: { shareToFeed: false, isAiGenerated: true },
  FACEBOOK_REELS: { publishMode: 'PUBLISH', isAiGenerated: false }
};

const createHarness = async ({
  platforms = ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'] as Platform[],
  assertOwnerActive = async () => undefined,
  resolveMediaUrl = vi.fn(async (key: string) => `https://r2.example/${key}?signature=1`),
  readOwnerPlan,
  failLegacyPosts,
  tikTokDirectPostEnabled
}: {
  platforms?: Platform[];
  assertOwnerActive?: (ownerId: string) => Promise<void>;
  resolveMediaUrl?: (key: string) => Promise<string>;
  readOwnerPlan?: (userId: string) => Promise<SubscriptionPlan>;
  failLegacyPosts?: boolean;
  tikTokDirectPostEnabled?: boolean;
} = {}) => {
  let current = new Date(startedAt);
  const now = () => current;
  const advance = (ms: number) => { current = new Date(current.getTime() + ms); };
  const fake = createFakePostProxyClient({ now });
  const createPost = vi.spyOn(fake, 'createPost');
  const postStore = createPostStore();
  const platformPublishStore = createInMemoryPlatformPublishStore();
  const socialConnectionStore = createInMemorySocialConnectionStore();
  const notifier = { notifyPublishResult: vi.fn(async () => undefined) };
  const onPostSettled = vi.fn(async () => undefined);
  const onPauseStarted = vi.fn();
  const webhookEventStore = createInMemoryProviderWebhookEventStore();
  const pendingDeletes = createInMemoryPostProxyPendingDeleteStore();

  const group = await fake.createProfileGroup({ name: 'set 1', idempotencyKey: 'group-1' });
  await socialConnectionStore.savePostProxyGroup!({ userId: seller, setNumber: 1, groupId: group.id });
  const profiles: Partial<Record<Platform, string>> = {};
  for (const platform of platforms) {
    const profile = fake.simulateConnection({ groupId: group.id, platform: slugs[platform], platformId: `${slugs[platform]}-1` });
    profiles[platform] = profile.id;
    await socialConnectionStore.upsert({
      userId: seller, platform: platform as Exclude<Platform, never>, provider: 'POSTPROXY',
      postPeerAccountId: profile.id,
      externalAccountId: platform === 'FACEBOOK_REELS' ? 'page-1' : `${slugs[platform]}-1`,
      ...(platform === 'FACEBOOK_REELS' ? { providerPlacementId: 'page-1', displayName: 'My Page' } : {})
    });
  }

  const publishing = createPostProxyPublishing({
    client: fake,
    postStore,
    platformPublishStore,
    socialConnectionStore,
    resolveMediaUrl,
    notifier,
    assertOwnerActive,
    runWithOwnerLifetime: async (_ownerId, operation) => operation(),
    webhookEventStore,
    pendingDeletes,
    onPostSettled,
    onPauseStarted,
    ...(readOwnerPlan ? { readOwnerPlan } : {}),
    ...(failLegacyPosts !== undefined ? { failLegacyPosts } : {}),
    ...(tikTokDirectPostEnabled !== undefined ? { tikTokDirectPostEnabled } : {}),
    now
  });
  const sync = createPostProxyPostSync({
    client: fake, platformPublishStore, settlePost: publishing.settlePost, pendingDeletes, now
  });

  const createPostProxyPost = async ({
    postPlatforms = platforms,
    scheduledAt,
    settings = explicitSettings,
    coverImageS3Key,
    coverFrameTimeMs
  }: {
    postPlatforms?: Platform[];
    scheduledAt?: string;
    settings?: PlatformSettings;
    coverImageS3Key?: string;
    coverFrameTimeMs?: number;
  } = {}) => {
    const connections = await socialConnectionStore.listConnections({ userId: seller });
    const platformTargets = Object.fromEntries(postPlatforms.map((platform) => [
      platform, buildPlatformTarget(connections.find((connection) => connection.platform === platform)!)
    ]));
    const platformSettings = Object.fromEntries(postPlatforms.map((platform) => [platform, settings[platform]]));
    const result = await postStore.createWithinMonthlyLimit({
      userId: seller,
      caption: 'Shared caption',
      videoS3Key: `uploads/${seller}/clip/video.mp4`,
      ...(coverImageS3Key ? { coverImageS3Key } : {}),
      ...(coverFrameTimeMs !== undefined ? { coverFrameTimeMs } : {}),
      platforms: postPlatforms,
      platformSettings,
      platformTargets,
      ...(scheduledAt ? { scheduledAt } : {}),
      publishProvider: 'POSTPROXY',
      monthlyPostUnitLimit: 100,
      now: now().toISOString()
    });
    if (!result.ok) throw new Error('post not created');
    // As the database store writes them: due at the post's time, or now.
    await platformPublishStore.provider.ensurePending({
      postId: result.post.id, userId: seller, platforms: postPlatforms, nextAttemptAt: now().toISOString(),
      dueAt: scheduledAt ?? now().toISOString()
    });
    return result.post;
  };

  const rowsOf = (postId: string) => platformPublishStore.provider.listForPost(postId);
  const resultsOf = async (postId: string) => platformPublishStore.listForPostIds([postId]);
  const providerPostIdOf = async (postId: string, platform: Platform) =>
    (await rowsOf(postId)).find((row) => row.platform === platform)?.providerPostId;
  const statusOf = async (post: QueuedPost) => (await postStore.findOwned({ postId: post.id, userId: seller }))?.status;
  const refundedOf = async (post: QueuedPost) =>
    (await postStore.findOwned({ postId: post.id, userId: seller }))?.refundedPlatforms ?? [];
  const unitsUsed = () => postStore.countMonthlyPostUnits({ userId: seller, now: startedAt });

  return {
    fake, createPost, postStore, platformPublishStore, socialConnectionStore, notifier, onPostSettled, onPauseStarted,
    webhookEventStore, pendingDeletes, publishing, sync, profiles, group, now, advance, createPostProxyPost, rowsOf,
    resultsOf, providerPostIdOf, statusOf, refundedOf, unitsUsed, resolveMediaUrl
  };
};

// A member-chosen TikTok Direct Post as the app sends it (POST /posts
// checked it against the public-only PostProxy options).
const tikTokDirect = (overrides: Partial<TikTokDirectPostSettings> = {}): TikTokDirectPostSettings => ({
  publishMode: 'DIRECT_POST', privacyLevel: 'PUBLIC_TO_EVERYONE',
  disableComment: false, disableDuet: true, disableStitch: false,
  brandContentToggle: false, brandOrganicToggle: true, isAigc: true,
  videoDurationSeconds: 42, musicUsageConfirmed: true, brandedContentPolicyConfirmed: false,
  creatorInfoRevision: 'a'.repeat(64), ...overrides
});

const event = (type: string, object: Record<string, unknown>, id = `whevt_${type}`): PostProxyWebhookEvent => ({
  id, type, data: { object }
});

describe('PostProxy outbox', () => {
  it('creates one PostProxy post per platform with mapped settings, signed media and a stable key', async () => {
    const harness = await createHarness();
    const post = await harness.createPostProxyPost({ coverImageS3Key: `uploads/${seller}/clip/cover.jpg` });

    await harness.publishing.sendOutboxOnce();

    expect(harness.createPost).toHaveBeenCalledTimes(4);
    const inputs = Object.fromEntries(harness.createPost.mock.calls.map(([input]) => [
      Object.keys(input.platforms!)[0], input
    ]));
    for (const input of Object.values(inputs)) {
      expect(input).toMatchObject({
        groupId: harness.group.id,
        mediaUrls: [`https://r2.example/uploads/${seller}/clip/video.mp4?signature=1`]
      });
      expect(input.scheduledAt).toBeUndefined();
    }
    expect(inputs.tiktok).toMatchObject({
      body: 'Shared caption', profileIds: [harness.profiles.TIKTOK],
      platforms: { tiktok: { upload_as_draft: true } },
      idempotencyKey: `pd:${post.id}:TIKTOK:g0`
    });
    expect(inputs.youtube).toMatchObject({
      body: 'YouTube description',
      platforms: { youtube: { title: 'My short', privacy_status: 'unlisted', made_for_kids: false, contains_synthetic_media: true } }
    });
    expect(inputs.instagram.platforms).toEqual({
      instagram: {
        format: 'reel', share_to_feed: false, made_with_ai: true,
        cover_url: `https://r2.example/uploads/${seller}/clip/cover.jpg?signature=1`
      }
    });
    expect(inputs.facebook.platforms).toEqual({ facebook: { format: 'reel', page_id: 'page-1' } });

    const rows = await harness.rowsOf(post.id);
    expect(rows.every((row) => row.status === 'PENDING' && row.providerPostId)).toBe(true);
    // Accepted rows wait 15 minutes past their time before a result check.
    expect(rows[0]!.providerNextAttemptAt).toBe('2026-11-22T10:15:00.000Z');
    await expect(harness.statusOf(post)).resolves.toBe('QUEUED');

    // Nothing left to send.
    await harness.publishing.sendOutboxOnce();
    expect(harness.createPost).toHaveBeenCalledTimes(4);
  });

  it('signs a scheduled post\'s video and Instagram cover until its time plus a day', async () => {
    const resolveMediaUrl = vi.fn(async (key: string) => `https://r2.example/${key}?signature=1`);
    const harness = await createHarness({ platforms: ['INSTAGRAM_REELS', 'TIKTOK'], resolveMediaUrl });
    const coverImageS3Key = `uploads/${seller}/clip/cover.jpg`;
    await harness.createPostProxyPost({ coverImageS3Key, scheduledAt: '2026-11-25T10:00:00.000Z' });

    await harness.publishing.sendOutboxOnce();

    // Three days to the post's time plus the one-day margin, for every URL.
    const lifetime = { minExpiresInSeconds: 4 * 24 * 60 * 60 };
    expect(resolveMediaUrl).toHaveBeenCalledWith(coverImageS3Key, lifetime);
    expect(resolveMediaUrl.mock.calls.filter(([key]) => key === `uploads/${seller}/clip/video.mp4`))
      .toEqual([[`uploads/${seller}/clip/video.mp4`, lifetime], [`uploads/${seller}/clip/video.mp4`, lifetime]]);
    expect(resolveMediaUrl).toHaveBeenCalledTimes(3);
  });

  it('asks for more than the 7-day limit unchanged and lets the storage cap it', async () => {
    const resolveMediaUrl = vi.fn(async (key: string) => `https://r2.example/${key}?signature=1`);
    const harness = await createHarness({ platforms: ['YOUTUBE_SHORTS'], resolveMediaUrl });
    await harness.createPostProxyPost({ scheduledAt: '2026-12-22T10:00:00.000Z' });

    await harness.publishing.sendOutboxOnce();

    // 30 days ahead plus a day; videoStorage caps the signature at 7 days.
    expect(resolveMediaUrl).toHaveBeenCalledExactlyOnceWith(`uploads/${seller}/clip/video.mp4`, {
      minExpiresInSeconds: 31 * 24 * 60 * 60
    });
  });

  it('signs a post-now video and Instagram cover for the usual hour', async () => {
    const resolveMediaUrl = vi.fn(async (key: string) => `https://r2.example/${key}?signature=1`);
    const harness = await createHarness({ platforms: ['INSTAGRAM_REELS'], resolveMediaUrl });
    const coverImageS3Key = `uploads/${seller}/clip/cover.jpg`;
    await harness.createPostProxyPost({ coverImageS3Key });

    await harness.publishing.sendOutboxOnce();

    expect(resolveMediaUrl).toHaveBeenCalledWith(coverImageS3Key);
    expect(resolveMediaUrl.mock.calls.every((call) => call.length === 1)).toBe(true);
  });

  it('sends a future schedule as scheduled_at, a cover frame as thumb_offset, and legacy YouTube without uploader answers', async () => {
    const harness = await createHarness({ platforms: ['INSTAGRAM_REELS', 'YOUTUBE_SHORTS'] });
    const post = await harness.createPostProxyPost({
      scheduledAt: '2026-11-25T08:00:00.000Z',
      coverFrameTimeMs: 1500,
      settings: { ...explicitSettings, YOUTUBE_SHORTS: { visibility: 'private' } }
    });

    await harness.publishing.sendOutboxOnce();

    const inputs = harness.createPost.mock.calls.map(([input]) => input);
    expect(inputs.every((input) => input.scheduledAt === '2026-11-25T08:00:00.000Z')).toBe(true);
    expect(inputs.find((input) => input.platforms?.instagram)?.platforms?.instagram)
      .toMatchObject({ thumb_offset: '1500' });
    expect(inputs.find((input) => input.platforms?.youtube)?.platforms?.youtube)
      .toEqual({ title: 'Shared caption', privacy_status: 'private' });
    const rows = await harness.rowsOf(post.id);
    // Handed over days before its time: one early result check 10 minutes
    // after acceptance (see the reconciler tests).
    expect(rows[0]!.providerNextAttemptAt).toBe('2026-11-22T10:10:00.000Z');
    expect(rows[0]!.providerDueAt).toBe('2026-11-25T08:00:00.000Z');
  });

  it('fails a validation refusal with a fixed message and keeps the provider text internal', async () => {
    const harness = await createHarness({ platforms: ['YOUTUBE_SHORTS'] });
    const post = await harness.createPostProxyPost();
    harness.fake.failNext(new PostProxyApiError({
      operation: 'createPost', status: 422, kind: 'validation', messages: ['Video is too long for YouTube Shorts']
    }));

    await harness.publishing.sendOutboxOnce();

    const [result] = await harness.resultsOf(post.id);
    expect(result).toMatchObject({ status: 'FAILED', errorMessage: postProxyPostRejectedMessage });
    expect(JSON.stringify(result)).not.toContain('too long');
    await expect(harness.statusOf(post)).resolves.toBe('FAILED');
    // The push names the channel that failed.
    expect(harness.notifier.notifyPublishResult).toHaveBeenCalledExactlyOnceWith({
      userId: seller, postId: post.id, outcome: 'FAILED', failedPlatforms: ['YOUTUBE_SHORTS']
    });
    expect(harness.onPostSettled).toHaveBeenCalledWith(post.id);
  });

  it('retries passing failures with backoff and the same idempotency key, honouring Retry-After', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK'] });
    const post = await harness.createPostProxyPost();
    const keys = () => harness.createPost.mock.calls.map(([input]) => input.idempotencyKey);

    harness.fake.failNext(new PostProxyRequestError({ operation: 'createPost', kind: 'timeout' }));
    await harness.publishing.sendOutboxOnce();
    let [row] = await harness.rowsOf(post.id);
    expect(row).toMatchObject({ status: 'PENDING', providerAttempts: 1, providerNextAttemptAt: '2026-11-22T10:00:30.000Z' });

    // Not due yet.
    harness.advance(10_000);
    await harness.publishing.sendOutboxOnce();
    expect(harness.createPost).toHaveBeenCalledTimes(1);

    harness.advance(20_000);
    harness.fake.failNext(new PostProxyApiError({ operation: 'createPost', status: 409, kind: 'conflict' }));
    await harness.publishing.sendOutboxOnce();
    [row] = await harness.rowsOf(post.id);
    expect(row).toMatchObject({ providerAttempts: 2, providerNextAttemptAt: '2026-11-22T10:01:30.000Z' });

    harness.advance(60_000);
    harness.fake.failNext(new PostProxyApiError({
      operation: 'createPost', status: 429, kind: 'rate_limited', retryAfterMs: 5 * 60_000
    }));
    await harness.publishing.sendOutboxOnce();
    [row] = await harness.rowsOf(post.id);
    // max(2 min backoff, 5 min Retry-After)
    expect(row).toMatchObject({ providerAttempts: 3, providerNextAttemptAt: '2026-11-22T10:06:30.000Z' });
    expect(harness.publishing.isPaused()).toBe(true);

    harness.advance(5 * 60_000);
    await harness.publishing.sendOutboxOnce();
    [row] = await harness.rowsOf(post.id);
    expect(row!.providerPostId).toBeDefined();
    expect(new Set(keys())).toEqual(new Set([`pd:${post.id}:TIKTOK:g0`]));
    expect(keys()).toHaveLength(4);
  });

  // A part of a split set reached PostProxy two minutes after PostDee took it
  // (Staging, 2026-12-15) and nothing said why: each retry now names its
  // reason, in codes and seconds only.
  it('logs every create retry with a reason code and its wait, never the post, owner or provider text', async () => {
    let mediaReady = false;
    const resolveMediaUrl = vi.fn(async (key: string) => {
      if (!mediaReady) throw new Error('storage down');
      return `https://r2.example/${key}?signature=1`;
    });
    const harness = await createHarness({ platforms: ['TIKTOK'], resolveMediaUrl });
    const post = await harness.createPostProxyPost();
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => undefined);

    await harness.publishing.sendOutboxOnce();
    expect(warn).toHaveBeenLastCalledWith('PostProxy create retry', {
      platform: 'TIKTOK', attempt: 1, reason: 'local_media_url_unavailable', retryInSeconds: 30
    });

    mediaReady = true;
    harness.advance(30_000);
    harness.fake.failNext(new PostProxyApiError({
      operation: 'createPost', status: 409, kind: 'conflict', messages: [`secret provider text ${seller}`]
    }));
    await harness.publishing.sendOutboxOnce();
    expect(warn).toHaveBeenLastCalledWith('PostProxy create retry', {
      platform: 'TIKTOK', attempt: 2, reason: 'api_conflict_409', retryInSeconds: 60
    });

    harness.advance(60_000);
    harness.fake.failNext(new PostProxyRequestError({ operation: 'createPost', kind: 'timeout' }));
    await harness.publishing.sendOutboxOnce();
    expect(warn).toHaveBeenLastCalledWith('PostProxy create retry', {
      platform: 'TIKTOK', attempt: 3, reason: 'request_timeout', retryInSeconds: 120
    });

    const logged = JSON.stringify(warn.mock.calls);
    expect(logged).not.toContain(post.id);
    expect(logged).not.toContain(seller);
    expect(logged).not.toContain('secret provider text');
    expect(logged).not.toContain('storage down');

    harness.advance(120_000);
    await harness.publishing.sendOutboxOnce();
    expect((await harness.rowsOf(post.id))[0]!.providerPostId).toBeDefined();
    expect(warn).toHaveBeenCalledTimes(3);
    warn.mockRestore();
  });

  it('pauses every PostProxy call for 10 minutes when the API key is refused, leaving rows untouched', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK'] });
    const post = await harness.createPostProxyPost();
    const errorLog = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    harness.fake.failNext(new PostProxyApiError({ operation: 'createPost', status: 401, kind: 'unauthorized' }));

    await harness.publishing.sendOutboxOnce();

    const [row] = await harness.rowsOf(post.id);
    expect(row).toMatchObject({ status: 'PENDING', providerAttempts: 0, providerNextAttemptAt: startedAt });
    expect(errorLog).toHaveBeenCalledWith('Social publishing paused', {
      code: 'PUBLISH_PROVIDER_UNAUTHORIZED', resumeInSeconds: 600
    });
    harness.advance(9 * 60_000);
    await harness.publishing.sendOutboxOnce();
    expect(harness.createPost).toHaveBeenCalledTimes(1);
    harness.advance(60_000);
    await harness.publishing.sendOutboxOnce();
    expect(harness.createPost).toHaveBeenCalledTimes(2);
    expect(await harness.providerPostIdOf(post.id, 'TIKTOK')).toBeDefined();
    errorLog.mockRestore();
  });

  it('gives up 24 hours after the post time without sending', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK'] });
    const post = await harness.createPostProxyPost();
    harness.fake.failNext(new PostProxyApiError({ operation: 'createPost', status: 503, kind: 'unavailable' }));
    await harness.publishing.sendOutboxOnce();

    harness.advance(24 * 60 * 60_000 + 1_000);
    await harness.publishing.sendOutboxOnce();

    expect(harness.createPost).toHaveBeenCalledTimes(1);
    expect((await harness.resultsOf(post.id))[0]).toMatchObject({
      status: 'FAILED', errorMessage: 'Publishing to this platform failed. Please try again later.'
    });
    await expect(harness.statusOf(post)).resolves.toBe('FAILED');
  });

  it('fails replaced and disconnected accounts with the existing message before any PostProxy call', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'] });
    const post = await harness.createPostProxyPost();
    const connections = await harness.socialConnectionStore.listConnections({ userId: seller });
    // TikTok: the account was replaced by a PostPeer connection.
    await harness.socialConnectionStore.upsert({
      userId: seller, platform: 'TIKTOK', postPeerAccountId: 'postpeer-tiktok', externalAccountId: 'tiktok-1'
    });
    // YouTube: disconnected.
    await harness.socialConnectionStore.disconnect({
      userId: seller, platform: 'YOUTUBE_SHORTS',
      connectionId: connections.find((connection) => connection.platform === 'YOUTUBE_SHORTS')!.id!
    });

    await harness.publishing.sendOutboxOnce();

    const results = await harness.resultsOf(post.id);
    expect(results.find((result) => result.platform === 'TIKTOK')).toMatchObject({
      status: 'FAILED', errorMessage: 'Publishing to this platform failed. Please try again later.'
    });
    expect(results.find((result) => result.platform === 'YOUTUBE_SHORTS')).toMatchObject({
      status: 'FAILED', errorMessage: 'Publishing to this platform failed. Please try again later.'
    });
    expect(results.find((result) => result.platform === 'INSTAGRAM_REELS')).toMatchObject({ status: 'PENDING' });
    expect(harness.createPost).toHaveBeenCalledTimes(1);
  });

  it('fails an account whose profile group is gone as reconnect required', async () => {
    const harness = await createHarness({ platforms: ['INSTAGRAM_REELS'] });
    const post = await harness.createPostProxyPost();
    await harness.socialConnectionStore.deletePostProxyGroup!({ userId: seller, setNumber: 1, groupId: harness.group.id });

    await harness.publishing.sendOutboxOnce();

    expect((await harness.resultsOf(post.id))[0]).toMatchObject({
      status: 'FAILED', errorMessage: 'SOCIAL_ACCOUNT_RECONNECT_REQUIRED'
    });
    expect(harness.createPost).not.toHaveBeenCalled();
  });

  it('sends a TikTok Direct Post publicly with the member choices for interactions, AI and brands', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK'], tikTokDirectPostEnabled: true });
    const post = await harness.createPostProxyPost({
      settings: { TIKTOK: { ...tikTokDirect(), caption: 'TikTok caption #shop' } }
    });

    await harness.publishing.sendOutboxOnce();

    expect(harness.createPost).toHaveBeenCalledOnce();
    expect(harness.createPost.mock.calls[0]![0]).toMatchObject({
      // Unlike an inbox draft, a Direct Post carries the caption to TikTok.
      body: 'TikTok caption #shop',
      platforms: {
        tiktok: {
          privacy_status: 'PUBLIC_TO_EVERYONE',
          // The inverse of the member's choices: comments and stitches allowed.
          disable_comment: false, disable_duet: true, disable_stitch: false,
          made_with_ai: true, brand_content_toggle: false, brand_organic_toggle: true
        }
      }
    });
    expect(harness.createPost.mock.calls[0]![0].platforms!.tiktok).not.toHaveProperty('upload_as_draft');

    const providerPostId = await harness.providerPostIdOf(post.id, 'TIKTOK');
    harness.fake.setPlatformResult(providerPostId!, {
      platform: 'tiktok', status: 'published', permalink: 'https://www.tiktok.com/@shop/video/1'
    });
    await harness.publishing.webhookHandlers['platform_post.published']!(event('platform_post.published', {
      post_id: providerPostId, platform: 'tiktok', platform_id: 'v_pub_1'
    }));
    expect((await harness.resultsOf(post.id))[0]).toMatchObject({
      status: 'PUBLISHED', deliveryOutcome: 'LIVE', externalPostId: 'https://www.tiktok.com/@shop/video/1'
    });
  });

  it('fails a member-chosen TikTok Direct Post while the switch is off, before PostProxy, and returns its unit', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK'] });
    const post = await harness.createPostProxyPost({ settings: { TIKTOK: tikTokDirect() } });

    await harness.publishing.sendOutboxOnce();

    expect((await harness.resultsOf(post.id))[0]).toMatchObject({
      status: 'FAILED',
      errorMessage: 'TikTok Direct Post is not available right now. No video was sent to TikTok. Send it to TikTok as a draft instead.'
    });
    expect(harness.createPost).not.toHaveBeenCalled();
    expect(await harness.refundedOf(post)).toEqual(['TIKTOK']);
  });

  it.each([
    ['a private audience', { privacyLevel: 'SELF_ONLY' as const }],
    ['followers only', { privacyLevel: 'FOLLOWER_OF_CREATOR' as const }],
    ['a clip over 600 seconds', { videoDurationSeconds: 600.5 }]
  ])('fails a TikTok Direct Post with %s as changed options, without calling PostProxy', async (_name, overrides) => {
    const harness = await createHarness({ platforms: ['TIKTOK'], tikTokDirectPostEnabled: true });
    const post = await harness.createPostProxyPost({ settings: { TIKTOK: tikTokDirect(overrides) } });

    await harness.publishing.sendOutboxOnce();

    expect((await harness.resultsOf(post.id))[0]).toMatchObject({
      status: 'FAILED',
      errorMessage: 'TikTok publishing options changed. Review the account and publishing settings before trying again.'
    });
    expect(harness.createPost).not.toHaveBeenCalled();
  });

  it.each([false, true])('fails a TikTok Direct Post with the Direct Post message and a stale Facebook Page draft as a failure (switch %s)', async (tikTokDirectPostEnabled) => {
    const harness = await createHarness({ platforms: ['TIKTOK', 'FACEBOOK_REELS'], tikTokDirectPostEnabled });
    const post = await harness.createPostProxyPost({
      settings: {
        ...explicitSettings,
        TIKTOK: { publishMode: 'DIRECT_POST', privacyLevel: 'SELF_ONLY' },
        FACEBOOK_REELS: { publishMode: 'PAGE_DRAFT' }
      }
    });

    await harness.publishing.sendOutboxOnce();

    const results = await harness.resultsOf(post.id);
    expect(results.find((result) => result.platform === 'TIKTOK')?.errorMessage).toBe(
      'TikTok Direct Post is not available right now. No video was sent to TikTok. Send it to TikTok as a draft instead.'
    );
    expect(results.find((result) => result.platform === 'FACEBOOK_REELS')?.status).toBe('FAILED');
    expect(harness.createPost).not.toHaveBeenCalled();
  });

  it('retries when the media URL cannot be signed', async () => {
    const harness = await createHarness({
      platforms: ['TIKTOK'],
      resolveMediaUrl: vi.fn().mockRejectedValueOnce(new Error('R2 down')).mockResolvedValue('https://r2.example/v.mp4')
    });
    const post = await harness.createPostProxyPost();

    await harness.publishing.sendOutboxOnce();
    expect((await harness.rowsOf(post.id))[0]).toMatchObject({ status: 'PENDING', providerAttempts: 1 });
    harness.advance(30_000);
    await harness.publishing.sendOutboxOnce();
    expect(await harness.providerPostIdOf(post.id, 'TIKTOK')).toBeDefined();
  });

  it('skips owners being deleted and drops rows of deleted posts or removed platforms', async () => {
    const deleting = new Set<string>();
    const harness = await createHarness({
      platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
      assertOwnerActive: async (ownerId) => {
        if (deleting.has(ownerId)) {
          throw new ManagedUploadServiceError(409, 'ACCOUNT_DELETION_IN_PROGRESS', 'Account deletion is in progress.');
        }
      }
    });
    const post = await harness.createPostProxyPost();
    deleting.add(seller);
    await harness.publishing.sendOutboxOnce();
    expect(harness.createPost).not.toHaveBeenCalled();
    expect((await harness.rowsOf(post.id))[0]).toMatchObject({ providerAttempts: 0, providerNextAttemptAt: '2026-11-22T10:01:00.000Z' });

    deleting.delete(seller);
    await harness.postStore.removePlatform!({ postId: post.id, userId: seller, platform: 'YOUTUBE_SHORTS' });
    harness.advance(60_000);
    await harness.publishing.sendOutboxOnce();
    expect(harness.createPost).toHaveBeenCalledTimes(1);
    expect((await harness.rowsOf(post.id)).map((row) => row.platform)).toEqual(['TIKTOK']);
  });

  it('deletes a PostProxy post it could not record because the row changed meanwhile', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK'] });
    const post = await harness.createPostProxyPost();
    harness.createPost.mockImplementationOnce(async () => {
      // The row is cancelled while PostProxy creates the post.
      await harness.platformPublishStore.provider.deletePending({ postId: post.id, platform: 'TIKTOK' });
      return { id: 'post_ghost', draft: false, scheduledAt: null, media: [], platforms: [] };
    });
    const deletePost = vi.spyOn(harness.fake, 'deletePost');

    await harness.publishing.sendOutboxOnce();

    expect(deletePost).toHaveBeenCalledWith('post_ghost');
  });
});

describe('PostProxy result webhooks', () => {
  const acceptedPost = async (platforms: Platform[] = ['TIKTOK', 'YOUTUBE_SHORTS']) => {
    const harness = await createHarness({ platforms });
    const post = await harness.createPostProxyPost();
    await harness.publishing.sendOutboxOnce();
    return { harness, post };
  };

  it('publishes with the permalink from PostProxy, aggregates once and sends one push', async () => {
    const { harness, post } = await acceptedPost(['YOUTUBE_SHORTS', 'INSTAGRAM_REELS']);
    const youtubeId = (await harness.providerPostIdOf(post.id, 'YOUTUBE_SHORTS'))!;
    const instagramId = (await harness.providerPostIdOf(post.id, 'INSTAGRAM_REELS'))!;
    harness.fake.setPlatformResult(youtubeId, { platform: 'youtube', status: 'published', permalink: 'https://youtube.com/shorts/abc' });
    const published = harness.publishing.webhookHandlers['platform_post.published']!;

    await published(event('platform_post.published', { post_id: youtubeId, platform: 'youtube', platform_id: 'abc' }));
    // A duplicate delivery changes nothing.
    await published(event('platform_post.published', { post_id: youtubeId, platform: 'youtube', platform_id: 'abc' }, 'whevt_dup'));
    await expect(harness.statusOf(post)).resolves.toBe('QUEUED');
    expect(harness.notifier.notifyPublishResult).not.toHaveBeenCalled();

    harness.fake.setPlatformResult(instagramId, { platform: 'instagram', status: 'failed', error: 'Media rejected' });
    await harness.publishing.webhookHandlers['platform_post.failed']!(event('platform_post.failed', {
      post_id: instagramId, platform: 'instagram', status: 'failed', error: 'Media rejected',
      error_details: { platform_error_code: '2207026', platform_error_message: 'Unsupported format' }
    }));

    const results = await harness.resultsOf(post.id);
    expect(results.find((result) => result.platform === 'YOUTUBE_SHORTS')).toMatchObject({
      status: 'PUBLISHED', externalPostId: 'https://youtube.com/shorts/abc', deliveryOutcome: 'UNLISTED',
      publishedAt: startedAt
    });
    expect(results.find((result) => result.platform === 'INSTAGRAM_REELS')).toMatchObject({
      status: 'FAILED', errorMessage: postProxyPlatformRejectedMessages.INSTAGRAM_REELS
    });
    expect(JSON.stringify(results)).not.toContain('Unsupported format');
    const stored = await harness.postStore.findOwned({ postId: post.id, userId: seller });
    expect(stored).toMatchObject({ status: 'PARTIAL_PUBLISHED', publishedAt: startedAt });
    // Only the failed channel is named; the published one is not.
    expect(harness.notifier.notifyPublishResult).toHaveBeenCalledExactlyOnceWith({
      userId: seller, postId: post.id, outcome: 'PARTIAL_PUBLISHED', failedPlatforms: ['INSTAGRAM_REELS']
    });

    // Late duplicates after the post is final do nothing either.
    await harness.publishing.webhookHandlers['platform_post.failed']!(event('platform_post.failed', {
      post_id: youtubeId, platform: 'youtube'
    }, 'whevt_late'));
    expect((await harness.resultsOf(post.id)).find((result) => result.platform === 'YOUTUBE_SHORTS')?.status).toBe('PUBLISHED');
    expect(harness.notifier.notifyPublishResult).toHaveBeenCalledOnce();
  });

  it('records a TikTok inbox draft without a reference, and falls back to the platform id elsewhere', async () => {
    const { harness, post } = await acceptedPost(['TIKTOK', 'FACEBOOK_REELS']);
    const tiktokId = (await harness.providerPostIdOf(post.id, 'TIKTOK'))!;
    const facebookId = (await harness.providerPostIdOf(post.id, 'FACEBOOK_REELS'))!;
    const published = harness.publishing.webhookHandlers['platform_post.published']!;

    await published(event('platform_post.published', { post_id: tiktokId, platform: 'tiktok', platform_id: 'v_inbox_file~v2.1' }));
    await published(event('platform_post.published', { post_id: facebookId, platform: 'facebook', platform_id: 'reel-77' }, 'whevt_fb'));

    const results = await harness.resultsOf(post.id);
    const tiktok = results.find((result) => result.platform === 'TIKTOK')!;
    expect(tiktok).toMatchObject({ status: 'PUBLISHED', deliveryOutcome: 'DRAFT' });
    expect(tiktok.externalPostId).toBeUndefined();
    expect(results.find((result) => result.platform === 'FACEBOOK_REELS')).toMatchObject({
      status: 'PUBLISHED', externalPostId: 'reel-77', deliveryOutcome: 'LIVE'
    });
    await expect(harness.statusOf(post)).resolves.toBe('PUBLISHED');
    // The push says the TikTok draft still has to be posted in TikTok.
    expect(harness.notifier.notifyPublishResult).toHaveBeenCalledExactlyOnceWith({
      userId: seller, postId: post.id, outcome: 'PUBLISHED', draftPlatforms: ['TIKTOK']
    });
  });

  it('throws when the permalink cannot be read, so PostProxy delivers the event again', async () => {
    const { harness, post } = await acceptedPost(['YOUTUBE_SHORTS']);
    const youtubeId = (await harness.providerPostIdOf(post.id, 'YOUTUBE_SHORTS'))!;
    harness.fake.failNext(new PostProxyApiError({ operation: 'getPost', status: 503, kind: 'unavailable' }));

    await expect(harness.publishing.webhookHandlers['platform_post.published']!(
      event('platform_post.published', { post_id: youtubeId, platform: 'youtube' })
    )).rejects.toBeInstanceOf(PostProxyApiError);
    expect((await harness.resultsOf(post.id))[0]?.status).toBe('PENDING');
  });

  it('keeps waiting on failed_waiting_for_retry, fails on media.failed, and ignores unknown posts', async () => {
    const { harness, post } = await acceptedPost(['TIKTOK']);
    const tiktokId = (await harness.providerPostIdOf(post.id, 'TIKTOK'))!;

    await harness.publishing.webhookHandlers['platform_post.failed_waiting_for_retry']!(event(
      'platform_post.failed_waiting_for_retry', { post_id: tiktokId, platform: 'tiktok', error: 'Rate limited' }
    ));
    expect((await harness.resultsOf(post.id))[0]?.status).toBe('PENDING');

    await harness.publishing.webhookHandlers['media.failed']!(event('media.failed', { post_id: 'post_unknown' }));
    await harness.publishing.webhookHandlers['media.failed']!(event('media.failed', {
      post_id: tiktokId, status: 'failed', error_message: 'Could not download'
    }));
    expect((await harness.resultsOf(post.id))[0]).toMatchObject({ status: 'FAILED', errorMessage: postProxyMediaFailedMessage });
    await expect(harness.statusOf(post)).resolves.toBe('FAILED');
  });

  it('keeps the TikTok frame rate guidance for a frame rate rejection', async () => {
    const { harness, post } = await acceptedPost(['TIKTOK']);
    const tiktokId = (await harness.providerPostIdOf(post.id, 'TIKTOK'))!;
    await harness.publishing.webhookHandlers['platform_post.failed']!(event('platform_post.failed', {
      post_id: tiktokId, platform: 'tiktok', error: 'frame_rate_check_failed'
    }));
    expect((await harness.resultsOf(post.id))[0]?.errorMessage).toBe(
      'TikTok rejected this video because its frame rate validation failed. Export the video again before retrying.'
    );
  });

  it.each([
    ['the YouTube reason as the error', { error: 'quotaExceeded' }],
    ['the YouTube reason as the platform code', {
      error: 'Upload failed', error_details: { platform_error_code: 'uploadLimitExceeded' }
    }],
    ['the YouTube message', {
      error_details: {
        platform_error_message: 'The request cannot be completed because you have exceeded your <a href="/youtube/v3/getting-started#quota">quota</a>.'
      }
    }],
    ['a PostProxy note', { error_details: { postproxy_note: 'YouTube upload limit reached for today' } }]
  ])('tells the member a YouTube upload limit was reached and returns the unit (%s)', async (_label, failure) => {
    const { harness, post } = await acceptedPost(['YOUTUBE_SHORTS']);
    const youtubeId = (await harness.providerPostIdOf(post.id, 'YOUTUBE_SHORTS'))!;

    await harness.publishing.webhookHandlers['platform_post.failed']!(event('platform_post.failed', {
      post_id: youtubeId, platform: 'youtube', status: 'failed', ...failure
    }));

    expect((await harness.resultsOf(post.id))[0]).toMatchObject({
      status: 'FAILED', errorMessage: postProxyYouTubeUploadLimitMessage
    });
    await expect(harness.refundedOf(post)).resolves.toEqual(['YOUTUBE_SHORTS']);
    await expect(harness.statusOf(post)).resolves.toBe('FAILED');
    expect(harness.notifier.notifyPublishResult).toHaveBeenCalledOnce();
  });

  it('keeps the generic text for other YouTube refusals and other platforms\' limits, and returns their units', async () => {
    const { harness, post } = await acceptedPost(['YOUTUBE_SHORTS', 'TIKTOK']);
    const youtubeId = (await harness.providerPostIdOf(post.id, 'YOUTUBE_SHORTS'))!;
    const tiktokId = (await harness.providerPostIdOf(post.id, 'TIKTOK'))!;
    const failed = harness.publishing.webhookHandlers['platform_post.failed']!;

    await failed(event('platform_post.failed', {
      post_id: youtubeId, platform: 'youtube', status: 'failed', error: 'invalidVideo',
      error_details: { platform_error_message: 'The video file is not supported' }
    }));
    await failed(event('platform_post.failed', {
      post_id: tiktokId, platform: 'tiktok', status: 'failed', error: 'spam_risk_too_many_posts',
      error_details: { postproxy_note: 'Daily upload limit or quota reached' }
    }, 'whevt_tiktok'));

    const results = await harness.resultsOf(post.id);
    expect(results.find((result) => result.platform === 'YOUTUBE_SHORTS')?.errorMessage)
      .toBe(postProxyPlatformRejectedMessages.YOUTUBE_SHORTS);
    expect(results.find((result) => result.platform === 'TIKTOK')?.errorMessage)
      .toBe(postProxyPlatformRejectedMessages.TIKTOK);
    // Owner rule 2026-12-06: the platform said it failed, so nothing was posted.
    await expect(harness.refundedOf(post)).resolves.toEqual(['YOUTUBE_SHORTS', 'TIKTOK']);
  });
});

describe('PostProxy result reconciler', () => {
  it('reads accepted rows 15 minutes past their time, applies final results and fails posts PostProxy lost', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'] });
    const post = await harness.createPostProxyPost();
    await harness.publishing.sendOutboxOnce();
    const tiktokId = (await harness.providerPostIdOf(post.id, 'TIKTOK'))!;
    const youtubeId = (await harness.providerPostIdOf(post.id, 'YOUTUBE_SHORTS'))!;
    const instagramId = (await harness.providerPostIdOf(post.id, 'INSTAGRAM_REELS'))!;
    harness.fake.setPlatformResult(tiktokId, { platform: 'tiktok', status: 'published' });
    const getPost = vi.spyOn(harness.fake, 'getPost');

    harness.advance(10 * 60_000);
    await harness.publishing.reconcileOnce();
    expect(getPost).not.toHaveBeenCalled();

    harness.advance(5 * 60_000);
    await harness.fake.deletePost(youtubeId);
    await harness.publishing.reconcileOnce();
    const results = await harness.resultsOf(post.id);
    expect(results.find((result) => result.platform === 'TIKTOK')).toMatchObject({ status: 'PUBLISHED', deliveryOutcome: 'DRAFT' });
    expect(results.find((result) => result.platform === 'YOUTUBE_SHORTS')).toMatchObject({ status: 'FAILED' });
    // Still processing: checked again in 15 minutes.
    const instagram = (await harness.rowsOf(post.id)).find((row) => row.platform === 'INSTAGRAM_REELS')!;
    expect(instagram).toMatchObject({ status: 'PENDING', providerNextAttemptAt: '2026-11-22T10:30:00.000Z' });

    harness.fake.setPlatformResult(instagramId, { platform: 'instagram', status: 'published', permalink: 'https://instagram.com/reel/x' });
    harness.advance(15 * 60_000);
    await harness.publishing.reconcileOnce();
    await expect(harness.statusOf(post)).resolves.toBe('PARTIAL_PUBLISHED');
    expect(harness.notifier.notifyPublishResult).toHaveBeenCalledOnce();
  });

  it('fails a result that stays unconfirmed for 72 hours', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK'] });
    const post = await harness.createPostProxyPost();
    await harness.publishing.sendOutboxOnce();
    harness.advance(72 * 60 * 60_000 + 60_000);
    await harness.publishing.reconcileOnce();
    expect((await harness.resultsOf(post.id))[0]).toMatchObject({
      status: 'FAILED', errorMessage: 'Publishing result could not be confirmed. Check the platform before trying again.'
    });
    // It may have been published: the unit is kept.
    await expect(harness.refundedOf(post)).resolves.toEqual([]);
  });

  it('applies the YouTube upload limit rule to a failure read back by the reconciler', async () => {
    const harness = await createHarness({ platforms: ['YOUTUBE_SHORTS'] });
    const post = await harness.createPostProxyPost();
    await harness.publishing.sendOutboxOnce();
    const youtubeId = (await harness.providerPostIdOf(post.id, 'YOUTUBE_SHORTS'))!;
    harness.fake.setPlatformResult(youtubeId, { platform: 'youtube', status: 'failed', error: 'quotaExceeded' });

    harness.advance(15 * 60_000);
    await harness.publishing.reconcileOnce();

    expect((await harness.resultsOf(post.id))[0]).toMatchObject({
      status: 'FAILED', errorMessage: postProxyYouTubeUploadLimitMessage
    });
    await expect(harness.refundedOf(post)).resolves.toEqual(['YOUTUBE_SHORTS']);
    await expect(harness.statusOf(post)).resolves.toBe('FAILED');
  });

  // A failure PostProxy reports before the row is saved as accepted (its
  // webhook names a post id we do not know yet and is acknowledged) would
  // otherwise stay hidden until 15 minutes after the post's time.
  describe('one early check of a row handed over well before its time', () => {
    const daysAhead = '2026-11-25T10:00:00.000Z';

    it('applies a final failure PostProxy already reports, 10 minutes after acceptance', async () => {
      const harness = await createHarness({ platforms: ['TIKTOK'] });
      const post = await harness.createPostProxyPost({ scheduledAt: daysAhead });
      await harness.publishing.sendOutboxOnce();
      const tiktokId = (await harness.providerPostIdOf(post.id, 'TIKTOK'))!;
      expect((await harness.rowsOf(post.id))[0]).toMatchObject({
        providerNextAttemptAt: '2026-11-22T10:10:00.000Z', providerDueAt: daysAhead
      });
      harness.fake.setPlatformResult(tiktokId, { platform: 'tiktok', status: 'failed', error: 'Account is not eligible' });

      harness.advance(9 * 60_000);
      await harness.publishing.reconcileOnce();
      expect((await harness.resultsOf(post.id))[0]).toMatchObject({ status: 'PENDING' });

      harness.advance(60_000);
      await harness.publishing.reconcileOnce();
      expect((await harness.resultsOf(post.id))[0]).toMatchObject({ status: 'FAILED' });
      await expect(harness.statusOf(post)).resolves.toBe('FAILED');
      await expect(harness.refundedOf(post)).resolves.toEqual(['TIKTOK']);
      expect(harness.notifier.notifyPublishResult).toHaveBeenCalledExactlyOnceWith(expect.objectContaining({
        userId: seller, postId: post.id, outcome: 'FAILED'
      }));
    });

    it('moves the next check of a post still waiting for its time back to its time plus 15 minutes', async () => {
      const harness = await createHarness({ platforms: ['TIKTOK'] });
      const post = await harness.createPostProxyPost({ scheduledAt: daysAhead });
      await harness.publishing.sendOutboxOnce();
      const getPost = vi.spyOn(harness.fake, 'getPost');

      harness.advance(10 * 60_000);
      await harness.publishing.reconcileOnce();
      expect(getPost).toHaveBeenCalledOnce();
      expect((await harness.rowsOf(post.id))[0]).toMatchObject({
        status: 'PENDING', providerNextAttemptAt: '2026-11-25T10:15:00.000Z'
      });

      // No 15-minute polling while it waits for its time.
      for (let step = 0; step < 8; step += 1) {
        harness.advance(postProxyReconcileIntervalMs * 3);
        await harness.publishing.reconcileOnce();
      }
      expect(getPost).toHaveBeenCalledOnce();
      await expect(harness.statusOf(post)).resolves.toBe('QUEUED');
    });

    it('keeps one early look when PostProxy cannot answer it, instead of retrying every few minutes for days', async () => {
      const harness = await createHarness({ platforms: ['TIKTOK'] });
      const post = await harness.createPostProxyPost({ scheduledAt: daysAhead });
      await harness.publishing.sendOutboxOnce();

      harness.advance(10 * 60_000);
      harness.fake.failNext(new PostProxyRequestError({ operation: 'getPost', kind: 'timeout' }));
      await harness.publishing.reconcileOnce();

      expect((await harness.rowsOf(post.id))[0]).toMatchObject({
        status: 'PENDING', providerNextAttemptAt: '2026-11-25T10:15:00.000Z'
      });
    });

    it('leaves rows due within 30 minutes of acceptance, and posts sent now, on their first check after their time', async () => {
      const harness = await createHarness({ platforms: ['TIKTOK', 'YOUTUBE_SHORTS'] });
      const soon = await harness.createPostProxyPost({
        postPlatforms: ['TIKTOK'], scheduledAt: '2026-11-22T10:30:00.000Z'
      });
      const postNow = await harness.createPostProxyPost({ postPlatforms: ['YOUTUBE_SHORTS'] });
      await harness.publishing.sendOutboxOnce();

      expect((await harness.rowsOf(soon.id))[0]).toMatchObject({ providerNextAttemptAt: '2026-11-22T10:45:00.000Z' });
      expect((await harness.rowsOf(postNow.id))[0]).toMatchObject({ providerNextAttemptAt: '2026-11-22T10:15:00.000Z' });
    });
  });
});

describe('PostProxy legacy posts and housekeeping', () => {
  it('fails due legacy posts (made for PostPeer) as reconnect required without sending them', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK'] });
    const legacy = await harness.postStore.create({
      userId: seller, caption: 'Old post', videoS3Key: `uploads/${seller}/old/video.mp4`, platforms: ['TIKTOK'],
      platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } }
    });

    await harness.publishing.failLegacyPostsOnce();

    expect((await harness.resultsOf(legacy.id))[0]).toMatchObject({
      status: 'FAILED', errorMessage: 'SOCIAL_ACCOUNT_RECONNECT_REQUIRED'
    });
    await expect(harness.statusOf(legacy)).resolves.toBe('FAILED');
    expect(harness.notifier.notifyPublishResult).toHaveBeenCalledExactlyOnceWith({
      userId: seller, postId: legacy.id, outcome: 'FAILED', failedPlatforms: ['TIKTOK']
    });
    expect(harness.createPost).not.toHaveBeenCalled();
    // Never sent: its unit goes back, once.
    await expect(harness.refundedOf(legacy)).resolves.toEqual(['TIKTOK']);
    await harness.publishing.failLegacyPostsOnce();
    await expect(harness.refundedOf(legacy)).resolves.toEqual(['TIKTOK']);
  });

  it('leaves legacy posts to the PostPeer scheduler after a rollback', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK'], failLegacyPosts: false });
    const legacy = await harness.postStore.create({
      userId: seller, caption: 'Old post', videoS3Key: `uploads/${seller}/old/video.mp4`, platforms: ['TIKTOK'],
      platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } }
    });

    await harness.publishing.runOnce();

    await expect(harness.statusOf(legacy)).resolves.toBe('QUEUED');
    expect(await harness.resultsOf(legacy.id)).toEqual([]);
  });

  it('purges processed webhook deliveries older than 30 days', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK'] });
    await harness.webhookEventStore.begin({
      provider: 'POSTPROXY', deliveryId: 'whevt_old', type: 'platform_post.published',
      receivedAt: new Date('2026-10-20T00:00:00.000Z')
    });
    await harness.webhookEventStore.markProcessed({ deliveryId: 'whevt_old', processedAt: new Date('2026-10-20T00:00:01.000Z') });

    await harness.publishing.runOnce();

    await expect(harness.webhookEventStore.begin({
      provider: 'POSTPROXY', deliveryId: 'whevt_old', type: 'platform_post.published', receivedAt: new Date()
    })).resolves.toBe('new');
  });
});

describe('PostProxy post sync seams', () => {
  it('cancels an accepted platform at PostProxy and removes its waiting row', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK', 'YOUTUBE_SHORTS'] });
    const post = await harness.createPostProxyPost();
    await harness.publishing.sendOutboxOnce();
    const tiktokId = (await harness.providerPostIdOf(post.id, 'TIKTOK'))!;
    const sync = createPostProxyPostSync({ client: harness.fake, platformPublishStore: harness.platformPublishStore, now: harness.now });

    await expect(sync.cancelPlatformPublish({ postId: post.id, platform: 'TIKTOK' })).resolves.toBe('cancelled');
    await expect(harness.fake.getPost(tiktokId)).rejects.toMatchObject({ kind: 'not_found' });
    expect((await harness.rowsOf(post.id)).map((row) => row.platform)).toEqual(['YOUTUBE_SHORTS']);
    await expect(sync.cancelPlatformPublish({ postId: post.id, platform: 'TIKTOK' })).resolves.toBe('not_waiting');
  });

  it('sends a caption and schedule change to accepted rows and moves the result check', async () => {
    const harness = await createHarness({ platforms: ['YOUTUBE_SHORTS'] });
    const post = await harness.createPostProxyPost({ scheduledAt: '2026-11-25T08:00:00.000Z' });
    await harness.publishing.sendOutboxOnce();
    const youtubeId = (await harness.providerPostIdOf(post.id, 'YOUTUBE_SHORTS'))!;
    const updatePost = vi.spyOn(harness.fake, 'updatePost');
    const sync = createPostProxyPostSync({ client: harness.fake, platformPublishStore: harness.platformPublishStore, now: harness.now });

    await sync.updateScheduledPosts({
      post: { ...post, caption: 'New caption', scheduledAt: '2026-11-26T09:00:00.000Z', platformSettings: { YOUTUBE_SHORTS: { visibility: 'private' } } }
    });

    expect(updatePost).toHaveBeenCalledWith(youtubeId, {
      body: 'New caption', scheduledAt: '2026-11-26T09:00:00.000Z',
      platforms: { youtube: { title: 'New caption', privacy_status: 'private' } }
    });
    expect((await harness.rowsOf(post.id))[0]?.providerNextAttemptAt).toBe('2026-11-26T09:15:00.000Z');
  });
});

const noCredits = () => new PostProxyApiError({ operation: 'createPost', status: 402, kind: 'validation' });
const notFound = () => new PostProxyApiError({ operation: 'createPost', status: 404, kind: 'not_found' });
const yieldUntil = async (done: () => boolean) => {
  for (let turn = 0; turn < 50 && !done(); turn += 1) await new Promise((resolve) => setTimeout(resolve, 0));
};

describe('PostProxy due times', () => {
  it('sends a post created two days ago when it is set to publish now, instead of giving up', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK'] });
    const post = await harness.createPostProxyPost({ scheduledAt: '2026-11-25T10:00:00.000Z' });
    await harness.publishing.sendOutboxOnce();
    const firstId = await harness.providerPostIdOf(post.id, 'TIKTOK');
    expect(firstId).toBeDefined();

    harness.advance(2 * 24 * 60 * 60_000);
    const stored = structuredClone((await harness.postStore.findOwned({ postId: post.id, userId: seller }))!);
    const committed = await harness.sync.publishNow({
      post: stored,
      commit: () => harness.postStore.publishNow({ postId: post.id, userId: seller, expectedScheduledAt: stored.scheduledAt })
    });
    expect(committed?.scheduledAt).toBeUndefined();
    await harness.publishing.sendOutboxOnce();

    const [row] = await harness.rowsOf(post.id);
    expect(row).toMatchObject({ status: 'PENDING', providerDueAt: '2026-11-24T10:00:00.000Z' });
    expect(row!.providerPostId).toBeDefined();
    expect(row!.providerPostId).not.toBe(firstId);
    expect(harness.createPost.mock.calls.at(-1)![0].scheduledAt).toBeUndefined();
    await expect(harness.statusOf(post)).resolves.toBe('QUEUED');
  });
});

describe('PostProxy post unit refunds', () => {
  it('returns the unit of a platform PostProxy refused and of a platform-side failure, once each', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK', 'YOUTUBE_SHORTS'] });
    const post = await harness.createPostProxyPost();
    await expect(harness.unitsUsed()).resolves.toBe(2);
    harness.fake.failNext(new PostProxyApiError({ operation: 'createPost', status: 422, kind: 'validation' }));
    await harness.publishing.sendOutboxOnce();
    const youtubeId = (await harness.providerPostIdOf(post.id, 'YOUTUBE_SHORTS'))!;
    // YouTube was handed to the platform and failed there (owner rule
    // 2026-12-06: a platform that says it failed gets its unit back).
    await harness.publishing.webhookHandlers['platform_post.failed']!(event('platform_post.failed', {
      post_id: youtubeId, platform: 'youtube', error: 'Upload rejected'
    }));

    await expect(harness.statusOf(post)).resolves.toBe('FAILED');
    await expect(harness.refundedOf(post)).resolves.toEqual(['TIKTOK', 'YOUTUBE_SHORTS']);
    await expect(harness.unitsUsed()).resolves.toBe(0);
    // Settling again returns nothing more.
    await harness.publishing.settlePost(post.id, seller);
    await expect(harness.unitsUsed()).resolves.toBe(0);
  });

  it('returns the unit of a failure the reconciler reads back, but keeps a deleted post and a published one', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'] });
    const post = await harness.createPostProxyPost();
    await harness.publishing.sendOutboxOnce();
    const [tiktokId, youtubeId, instagramId] = await Promise.all((['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'] as const)
      .map(async (platform) => (await harness.providerPostIdOf(post.id, platform))!));
    harness.fake.setPlatformResult(tiktokId, { platform: 'tiktok', status: 'failed', error: 'video_rejected' });
    // Deleted after it went out: it may have been live, so its unit stays.
    harness.fake.setPlatformResult(youtubeId, { platform: 'youtube', status: 'deleted' });
    harness.fake.setPlatformResult(instagramId, { platform: 'instagram', status: 'published', permalink: 'https://instagram.com/reel/y' });

    harness.advance(15 * 60_000);
    await harness.publishing.reconcileOnce();

    const results = await harness.resultsOf(post.id);
    expect(results.find((result) => result.platform === 'TIKTOK')).toMatchObject({
      status: 'FAILED', errorMessage: postProxyPlatformRejectedMessages.TIKTOK
    });
    expect(results.find((result) => result.platform === 'YOUTUBE_SHORTS')?.status).toBe('FAILED');
    await expect(harness.refundedOf(post)).resolves.toEqual(['TIKTOK']);
    await expect(harness.unitsUsed()).resolves.toBe(2);
    await expect(harness.statusOf(post)).resolves.toBe('PARTIAL_PUBLISHED');
  });

  it('returns the units of platforms that failed before reaching the platform: preparation and a confirmed missing profile', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'] });
    const post = await harness.createPostProxyPost();
    const connections = await harness.socialConnectionStore.listConnections({ userId: seller });
    // YouTube: disconnected before it was handed over.
    await harness.socialConnectionStore.disconnect({
      userId: seller, platform: 'YOUTUBE_SHORTS',
      connectionId: connections.find((connection) => connection.platform === 'YOUTUBE_SHORTS')!.id!
    });
    // TikTok: PostProxy answers 404, and its profile is gone from the group.
    await harness.fake.deleteProfile(harness.profiles.TIKTOK!);
    harness.fake.failNext(notFound());

    await harness.publishing.sendOutboxOnce();

    const results = await harness.resultsOf(post.id);
    expect(results.find((result) => result.platform === 'TIKTOK')).toMatchObject({
      status: 'FAILED', errorMessage: 'SOCIAL_ACCOUNT_RECONNECT_REQUIRED'
    });
    expect(results.find((result) => result.platform === 'YOUTUBE_SHORTS')?.status).toBe('FAILED');
    expect(results.find((result) => result.platform === 'INSTAGRAM_REELS')?.status).toBe('PENDING');
    await expect(harness.refundedOf(post)).resolves.toEqual(['TIKTOK', 'YOUTUBE_SHORTS']);
    await expect(harness.unitsUsed()).resolves.toBe(1);
    expect(harness.publishing.isCreatePaused()).toBe(false);
  });

  it('returns the unit when PostProxy could not process the media, or no longer has the post', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'] });
    const post = await harness.createPostProxyPost({ scheduledAt: '2026-11-22T12:00:00.000Z' });
    await harness.publishing.sendOutboxOnce();
    const [tiktokId, youtubeId, instagramId] = await Promise.all((['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'] as const)
      .map(async (platform) => (await harness.providerPostIdOf(post.id, platform))!));
    await harness.publishing.webhookHandlers['media.failed']!(event('media.failed', {
      post_id: tiktokId, status: 'failed', error_message: 'Could not download'
    }));
    // PostProxy dropped one post and kept the other without its platform.
    await harness.fake.deletePost(youtubeId);
    await harness.fake.updatePost(instagramId, { profileIds: [] });

    harness.advance(2 * 60 * 60_000 + 16 * 60_000);
    await harness.publishing.reconcileOnce();

    const results = await harness.resultsOf(post.id);
    expect(results.find((result) => result.platform === 'TIKTOK')?.errorMessage).toBe(postProxyMediaFailedMessage);
    for (const platform of ['YOUTUBE_SHORTS', 'INSTAGRAM_REELS']) {
      expect(results.find((result) => result.platform === platform)).toMatchObject({
        status: 'FAILED', errorMessage: postProxyPostLostMessage
      });
    }
    await expect(harness.statusOf(post)).resolves.toBe('FAILED');
    await expect(harness.refundedOf(post)).resolves.toEqual(['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS']);
    await expect(harness.unitsUsed()).resolves.toBe(0);
  });

  it('fails a scheduled post whose paid plan ended before it was handed over, with its unit back', async () => {
    let plan: SubscriptionPlan = 'PRO';
    const harness = await createHarness({ platforms: ['TIKTOK'], readOwnerPlan: async () => plan });
    const scheduled = await harness.createPostProxyPost({ scheduledAt: '2026-11-25T08:00:00.000Z' });
    // Publish now is not a paid feature, so it is not plan-checked.
    const postNow = await harness.createPostProxyPost();
    harness.fake.failNext(noCredits());
    await harness.publishing.sendOutboxOnce();
    expect(harness.createPost).toHaveBeenCalledTimes(1);

    plan = 'BASIC';
    harness.advance(10 * 60_000);
    await harness.publishing.sendOutboxOnce();

    expect((await harness.resultsOf(scheduled.id))[0]).toMatchObject({ status: 'FAILED', errorMessage: 'PAID_PLAN_REQUIRED' });
    await expect(harness.refundedOf(scheduled)).resolves.toEqual(['TIKTOK']);
    expect(await harness.providerPostIdOf(postNow.id, 'TIKTOK')).toBeDefined();
    expect(harness.createPost).toHaveBeenCalledTimes(2);
  });
});

describe('PostProxy refusals and pauses', () => {
  it('keeps checking results, settling posts and deleting owed posts while PostProxy refuses new posts (402)', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK', 'YOUTUBE_SHORTS'] });
    const accepted = await harness.createPostProxyPost({ postPlatforms: ['TIKTOK'] });
    await harness.publishing.sendOutboxOnce();
    const tiktokId = (await harness.providerPostIdOf(accepted.id, 'TIKTOK'))!;
    harness.fake.setPlatformResult(tiktokId, { platform: 'tiktok', status: 'published' });
    const waiting = await harness.createPostProxyPost({ postPlatforms: ['YOUTUBE_SHORTS'] });
    await harness.pendingDeletes.enqueue({ providerPostId: 'post_owed', now: harness.now().toISOString() });

    harness.advance(16 * 60_000);
    harness.fake.failNext(noCredits());
    await harness.publishing.runOnce();

    expect(harness.publishing.isCreatePaused()).toBe(true);
    expect(harness.publishing.isPaused()).toBe(false);
    expect(harness.onPauseStarted).toHaveBeenCalledWith({ reason: 'NO_CREDITS', resumeInSeconds: 600 });
    await expect(harness.statusOf(accepted)).resolves.toBe('PUBLISHED');
    expect((await harness.resultsOf(waiting.id))[0]?.status).toBe('PENDING');
    expect(harness.pendingDeletes.records.size).toBe(0);
  });

  it('keeps the 24-hour cap while PostProxy refuses every create, and returns the unit', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK'] });
    const post = await harness.createPostProxyPost();
    for (let hour = 0; hour <= 24; hour += 1) {
      if (hour > 0) harness.advance(60 * 60_000);
      harness.fake.failNext(noCredits());
      await harness.publishing.runOnce();
    }
    // 24 hours and 6 minutes after it was due. The last refusal still pauses
    // creates; the cap does not wait for them.
    harness.advance(6 * 60_000);
    await harness.publishing.runOnce();

    expect(harness.publishing.isCreatePaused()).toBe(true);
    expect((await harness.resultsOf(post.id))[0]).toMatchObject({
      status: 'FAILED', errorMessage: 'Publishing to this platform failed. Please try again later.'
    });
    await expect(harness.refundedOf(post)).resolves.toEqual(['TIKTOK']);
  });

  it('alerts once when a pause starts', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK', 'YOUTUBE_SHORTS'] });
    await harness.createPostProxyPost();
    const errorLog = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    harness.fake.failNext(new PostProxyApiError({ operation: 'createPost', status: 401, kind: 'unauthorized' }));
    await harness.publishing.sendOutboxOnce();
    await harness.publishing.sendOutboxOnce();
    harness.advance(60_000);
    await harness.publishing.reconcileOnce();
    errorLog.mockRestore();

    expect(harness.onPauseStarted).toHaveBeenCalledExactlyOnceWith({ reason: 'UNAUTHORIZED', resumeInSeconds: 600 });
  });

  it('pauses creates and alerts on a 404 for a profile PostProxy still has, or when every lookup answers 404', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK'] });
    const post = await harness.createPostProxyPost();
    harness.fake.failNext(notFound());
    await harness.publishing.sendOutboxOnce();

    expect((await harness.rowsOf(post.id))[0]).toMatchObject({ status: 'PENDING', providerAttempts: 1 });
    expect(harness.publishing.isCreatePaused()).toBe(true);
    expect(harness.publishing.isPaused()).toBe(false);
    expect(harness.onPauseStarted).toHaveBeenCalledWith({ reason: 'NOT_FOUND', resumeInSeconds: 600 });

    // A wrong base URL: the group lookup answers 404 too.
    harness.advance(10 * 60_000);
    harness.fake.failNext(notFound());
    vi.spyOn(harness.fake, 'getProfileGroup').mockRejectedValueOnce(notFound());
    await harness.publishing.sendOutboxOnce();
    expect((await harness.rowsOf(post.id))[0]).toMatchObject({ status: 'PENDING', providerAttempts: 2 });
    await expect(harness.refundedOf(post)).resolves.toEqual([]);
    expect(harness.onPauseStarted).toHaveBeenCalledTimes(2);
  });
});

describe('PostProxy owed deletes', () => {
  it('owes a delete it could not make and retries it until PostProxy confirms the post is gone', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK'] });
    const post = await harness.createPostProxyPost();
    let ghostId = '';
    harness.createPost.mockImplementationOnce(async (input) => {
      const created = await harness.fake.createPost(input);
      ghostId = created.id;
      // The post is cancelled while PostProxy creates it; the delete then fails.
      await harness.platformPublishStore.provider.deletePending({ postId: post.id, platform: 'TIKTOK' });
      harness.fake.failNext(new PostProxyRequestError({ operation: 'deletePost', kind: 'timeout' }));
      return created;
    });

    await harness.publishing.sendOutboxOnce();
    await expect(harness.fake.getPost(ghostId)).resolves.toMatchObject({ id: ghostId });
    expect([...harness.pendingDeletes.records.keys()]).toEqual([ghostId]);

    harness.fake.failNext(new PostProxyApiError({ operation: 'deletePost', status: 503, kind: 'unavailable' }));
    await harness.publishing.retryPendingDeletesOnce();
    expect(harness.pendingDeletes.records.get(ghostId)).toMatchObject({ attempts: 1, nextAttemptAt: '2026-11-22T10:01:00.000Z' });
    await harness.publishing.retryPendingDeletesOnce();
    await expect(harness.fake.getPost(ghostId)).resolves.toMatchObject({ id: ghostId });

    harness.advance(60_000);
    await harness.publishing.retryPendingDeletesOnce();
    await expect(harness.fake.getPost(ghostId)).rejects.toMatchObject({ kind: 'not_found' });
    expect(harness.pendingDeletes.records.size).toBe(0);
  });

  it('deletes a create PostProxy records while the post is being cancelled', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK'] });
    const post = await harness.createPostProxyPost();
    let release!: () => void;
    const gate = new Promise<void>((resolve) => { release = resolve; });
    harness.createPost.mockImplementationOnce(async (input) => {
      await gate;
      return harness.fake.createPost(input);
    });
    const sending = harness.publishing.sendOutboxOnce();
    await yieldUntil(() => harness.createPost.mock.calls.length > 0);
    const stored = structuredClone((await harness.postStore.findOwned({ postId: post.id, userId: seller }))!);

    const cancelled = await harness.sync.cancelPost({
      post: stored,
      remove: async () => {
        // PostProxy answers the create only now, just before the local delete.
        release();
        await sending;
        return harness.postStore.remove({ postId: post.id, userId: seller });
      }
    });

    expect(cancelled).toBe(true);
    const created = await (harness.createPost.mock.results[0]!.value as Promise<{ id: string }>);
    await expect(harness.fake.getPost(created.id)).rejects.toMatchObject({ kind: 'not_found' });
  });
});
