import { describe, expect, it, vi } from 'vitest';

import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import { buildPlatformTarget } from '../posts/platformTargets.js';
import type { PlatformSettings } from '../posts/platformSettings.js';
import { createPostStore, type Platform, type QueuedPost } from '../posts/postStore.js';
import { createInMemorySocialConnectionStore } from '../socialConnections/socialConnectionStore.js';
import { ManagedUploadServiceError } from '../uploads/managedUploadService.js';
import { createFakePostProxyClient } from './fakePostProxyClient.js';
import { PostProxyApiError, PostProxyRequestError, type PostProxyPlatform } from './postProxyClient.js';
import {
  createPostProxyPublishing,
  postProxyMediaFailedMessage,
  postProxyPlatformRejectedMessages,
  postProxyPostRejectedMessage
} from './postProxyPublishing.js';
import { createPostProxyPostSync } from './postProxyPostSync.js';
import type { PostProxyWebhookEvent } from './postProxyWebhookRoutes.js';
import { createInMemoryProviderWebhookEventStore } from './providerWebhookEventStore.js';

const startedAt = '2026-11-22T10:00:00.000Z';
const seller = 'seller';

const slugs: Record<Platform, PostProxyPlatform> = {
  TIKTOK: 'tiktok', YOUTUBE_SHORTS: 'youtube', INSTAGRAM_REELS: 'instagram', FACEBOOK_REELS: 'facebook'
};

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
  resolveMediaUrl = vi.fn(async (key: string) => `https://r2.example/${key}?signature=1`)
}: {
  platforms?: Platform[];
  assertOwnerActive?: (ownerId: string) => Promise<void>;
  resolveMediaUrl?: (key: string) => Promise<string>;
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
  const webhookEventStore = createInMemoryProviderWebhookEventStore();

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
    onPostSettled,
    now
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
    await platformPublishStore.provider.ensurePending({
      postId: result.post.id, userId: seller, platforms: postPlatforms, nextAttemptAt: now().toISOString()
    });
    return result.post;
  };

  const rowsOf = (postId: string) => platformPublishStore.provider.listForPost(postId);
  const resultsOf = async (postId: string) => platformPublishStore.listForPostIds([postId]);
  const providerPostIdOf = async (postId: string, platform: Platform) =>
    (await rowsOf(postId)).find((row) => row.platform === platform)?.providerPostId;
  const statusOf = async (post: QueuedPost) => (await postStore.findOwned({ postId: post.id, userId: seller }))?.status;

  return {
    fake, createPost, postStore, platformPublishStore, socialConnectionStore, notifier, onPostSettled,
    webhookEventStore, publishing, profiles, group, now, advance, createPostProxyPost, rowsOf, resultsOf,
    providerPostIdOf, statusOf, resolveMediaUrl
  };
};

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
    expect(rows[0]!.providerNextAttemptAt).toBe('2026-11-25T08:15:00.000Z');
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
    expect(harness.notifier.notifyPublishResult).toHaveBeenCalledExactlyOnceWith({
      userId: seller, postId: post.id, outcome: 'FAILED'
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

  it('fails a TikTok Direct Post with the Direct Post message and a stale Facebook Page draft as a failure', async () => {
    const harness = await createHarness({ platforms: ['TIKTOK', 'FACEBOOK_REELS'] });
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
    expect(harness.notifier.notifyPublishResult).toHaveBeenCalledExactlyOnceWith({
      userId: seller, postId: post.id, outcome: 'PARTIAL_PUBLISHED'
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
    expect(harness.notifier.notifyPublishResult).toHaveBeenCalledExactlyOnceWith({
      userId: seller, postId: post.id, outcome: 'PUBLISHED'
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
      userId: seller, postId: legacy.id, outcome: 'FAILED'
    });
    expect(harness.createPost).not.toHaveBeenCalled();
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
