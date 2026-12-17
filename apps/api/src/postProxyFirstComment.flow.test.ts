import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from './app.js';
import { readServerConfig } from './config/env.js';
import { createFakePostProxyClient } from './modules/postProxy/fakePostProxyClient.js';
import { createInMemoryPlatformPublishStore } from './modules/platformPublishes/platformPublishStore.js';
import type { Platform } from './modules/posts/postStore.js';
import { createInMemorySocialConnectionStore } from './modules/socialConnections/socialConnectionStore.js';
import type { VideoStorage } from './modules/storage/videoStorage.js';
import type { PublishScheduler } from './workers/publishScheduler.js';

// Automatic first comment (2026-12-17): SOCIAL_PUBLISHER=postproxy sends the
// first comment of an Instagram professional or Facebook Page Reel, and since
// round 3 of a TikTok Direct Post, a YouTube Short and a Threads post, as
// PostProxy's first_comment, keeps it through caption edits, reschedules and
// publish now, and lists where it is available.
const startMs = Date.parse('2026-12-17T10:00:00.000Z');
const seller = 'seller';
const minute = 60_000;

const postProxyEnv = {
  SOCIAL_PUBLISHER: 'postproxy',
  POSTPROXY_API_KEY: 'postproxy-test-key',
  POSTPROXY_WEBHOOK_SECRET: 'whsec-first-comment-test',
  PUBLIC_API_BASE_URL: 'https://api.postdee.test',
  TIKTOK_DIRECT_POST_ENABLED: 'true'
};

const videoStorage = (): VideoStorage => ({
  supportsOwnerCleanup: true,
  createUpload: vi.fn(),
  createDownloadAccess: vi.fn(async (videoS3Key: string) => ({
    videoS3Key, storageProvider: 'r2' as const, accessType: 'signed-url' as const,
    downloadUrl: `https://r2.example/${videoS3Key}?signature=1`
  })),
  deleteVideo: vi.fn(async () => undefined),
  deleteAllVideosForOwner: vi.fn(async () => undefined)
});

const settings = {
  INSTAGRAM_REELS: { shareToFeed: true, firstComment: '  Price 99, DM us  ' },
  FACEBOOK_REELS: { publishMode: 'PUBLISH', firstComment: 'Link in bio' }
};
const stored = {
  INSTAGRAM_REELS: { shareToFeed: true, firstComment: 'Price 99, DM us' },
  FACEBOOK_REELS: { publishMode: 'PUBLISH', firstComment: 'Link in bio' }
};

const createFirstCommentApp = async (env: Record<string, string> = postProxyEnv) => {
  let currentMs = startMs;
  const now = () => new Date(currentMs);
  const fake = createFakePostProxyClient({ now });
  const socialConnectionStore = createInMemorySocialConnectionStore();
  const platformPublishStore = createInMemoryPlatformPublishStore();
  const app = createApp({
    config: readServerConfig(env),
    postProxyClient: fake,
    socialConnectionStore,
    platformPublishStore,
    videoStorage: videoStorage(),
    now
  });
  const group = await fake.createProfileGroup({ name: 'set 1', idempotencyKey: 'first-comment-group' });
  await socialConnectionStore.savePostProxyGroup!({ userId: seller, setNumber: 1, groupId: group.id });
  for (const [platform, slug] of [
    ['INSTAGRAM_REELS', 'instagram'], ['FACEBOOK_REELS', 'facebook'], ['TIKTOK', 'tiktok'],
    ['YOUTUBE_SHORTS', 'youtube'], ['THREADS', 'threads']
  ] as const) {
    const profile = fake.simulateConnection({ groupId: group.id, platform: slug, platformId: `${slug}-1` });
    await socialConnectionStore.upsert({
      userId: seller, platform, provider: 'POSTPROXY', postPeerAccountId: profile.id,
      externalAccountId: slug === 'facebook' ? 'page-1' : `${slug}-1`,
      ...(slug === 'facebook' ? { providerPlacementId: 'page-1' } : {})
    });
  }
  const as = (method: 'get' | 'patch' | 'post', path: string, plan = 'PRO') =>
    request(app)[method](path).set('x-postdee-user-id', seller).set('x-postdee-subscription-plan', plan)
      .set('x-postdee-phone-verified', 'true').set('x-postdee-platforms', 'THREADS');
  const remoteIdOf = async (postId: string, platform: Platform) =>
    (await platformPublishStore.provider.listForPost(postId)).find((row) => row.platform === platform)?.providerPostId;
  return {
    app, fake, as, remoteIdOf,
    scheduler: app.locals.publishScheduler as PublishScheduler,
    setNow: (ms: number) => { currentMs = ms; },
    at: (msFromStart: number) => new Date(startMs + msFromStart).toISOString()
  };
};

const sentParameters = (calls: Array<[{ platforms?: Record<string, unknown> }]>) =>
  Object.fromEntries(calls.map(([input]) => Object.entries(input.platforms ?? {})[0]!));

describe('Automatic first comment through PostProxy', () => {
  it('sends it with each Reel and keeps it through edits, a new time and publish now', async () => {
    const harness = await createFirstCommentApp();
    const createPost = vi.spyOn(harness.fake, 'createPost');
    const updatePost = vi.spyOn(harness.fake, 'updatePost');
    const scheduledAt = harness.at(60 * minute);
    const created = await harness.as('post', '/posts').send({
      caption: 'Launch day', videoS3Key: `uploads/${seller}/clip/video.mp4`, subscriptionPlan: 'PRO',
      platforms: ['INSTAGRAM_REELS', 'FACEBOOK_REELS'], platformSettings: settings, scheduledAt
    });
    expect(created.status).toBe(201);
    expect(created.body.post.platformSettings).toEqual(stored);
    const postId = created.body.post.id as string;

    await harness.scheduler.runOnce();
    expect(sentParameters(createPost.mock.calls)).toEqual({
      instagram: { format: 'reel', share_to_feed: true, first_comment: 'Price 99, DM us' },
      facebook: { format: 'reel', page_id: 'page-1', first_comment: 'Link in bio' }
    });
    const instagramId = (await harness.remoteIdOf(postId, 'INSTAGRAM_REELS'))!;
    const facebookId = (await harness.remoteIdOf(postId, 'FACEBOOK_REELS'))!;

    // A caption edit sends only the text: PostProxy keeps its first comment.
    harness.setNow(Date.parse(scheduledAt) - 30 * minute);
    const edited = await harness.as('patch', `/posts/${postId}/caption`)
      .send({ caption: 'Edited', platformCaptions: { INSTAGRAM_REELS: 'Instagram words' } });
    expect(edited.status).toBe(200);
    expect(edited.body.post.platformSettings).toEqual({
      ...stored, INSTAGRAM_REELS: { ...stored.INSTAGRAM_REELS, caption: 'Instagram words' }
    });
    for (const [, input] of updatePost.mock.calls) expect(input).not.toHaveProperty('platforms');
    expect(harness.fake.readPostInput(instagramId)).toMatchObject({
      body: 'Instagram words', platforms: { instagram: { first_comment: 'Price 99, DM us' } }
    });
    expect(harness.fake.readPostInput(facebookId)).toMatchObject({
      body: 'Edited', platforms: { facebook: { first_comment: 'Link in bio' } }
    });

    const later = harness.at(120 * minute);
    await harness.as('patch', `/posts/${postId}`).send({ scheduledAt: later }).expect(200);
    expect(harness.fake.readPostInput(instagramId)).toMatchObject({
      scheduledAt: later, platforms: { instagram: { first_comment: 'Price 99, DM us' } }
    });

    // Publish now deletes PostProxy's copies; the outbox makes them again
    // from the stored post, first comments included.
    await harness.as('post', `/posts/${postId}/publish-now`).expect(200);
    createPost.mockClear();
    await harness.scheduler.runOnce();
    expect(sentParameters(createPost.mock.calls)).toEqual({
      instagram: { format: 'reel', share_to_feed: true, first_comment: 'Price 99, DM us' },
      facebook: { format: 'reel', page_id: 'page-1', first_comment: 'Link in bio' }
    });
    const detail = await harness.as('get', `/posts/${postId}`).expect(200);
    expect(detail.body.post.platformSettings.FACEBOOK_REELS).toEqual(stored.FACEBOOK_REELS);
  });

  it('sends it with TikTok, YouTube and Threads posts and keeps it through edits and publish now', async () => {
    const harness = await createFirstCommentApp();
    const createPost = vi.spyOn(harness.fake, 'createPost');
    const updatePost = vi.spyOn(harness.fake, 'updatePost');
    const options = await harness.as('get', '/social-connections/TIKTOK/publishing-options').expect(200);
    const youtube = { title: 'New stock', visibility: 'public', madeForKids: false, containsSyntheticMedia: false };
    const scheduledAt = harness.at(60 * minute);
    const created = await harness.as('post', '/posts').send({
      caption: 'Launch day', videoS3Key: `uploads/${seller}/clip/video.mp4`, subscriptionPlan: 'PRO',
      platforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'THREADS'], scheduledAt,
      platformSettings: {
        TIKTOK: {
          publishMode: 'DIRECT_POST', privacyLevel: 'PUBLIC_TO_EVERYONE', disableComment: false,
          disableDuet: true, disableStitch: false, brandContentToggle: false, brandOrganicToggle: false,
          isAigc: false, videoDurationSeconds: 12, musicUsageConfirmed: true, brandedContentPolicyConfirmed: false,
          creatorInfoRevision: options.body.creatorInfoRevision as string, firstComment: ' Price 99 '
        },
        YOUTUBE_SHORTS: { ...youtube, firstComment: 'Link in bio' },
        THREADS: { firstComment: 'Shop link' }
      }
    });
    expect(created.status).toBe(201);
    const postId = created.body.post.id as string;
    expect(created.body.post.platformSettings.TIKTOK.firstComment).toBe('Price 99');

    await harness.scheduler.runOnce();
    const sent = {
      tiktok: {
        privacy_status: 'PUBLIC_TO_EVERYONE', disable_comment: false, disable_duet: true, disable_stitch: false,
        made_with_ai: false, brand_content_toggle: false, brand_organic_toggle: false, first_comment: 'Price 99'
      },
      youtube: {
        title: 'New stock', privacy_status: 'public', made_for_kids: false, contains_synthetic_media: false,
        first_comment: 'Link in bio'
      },
      threads: { first_comment: 'Shop link' }
    };
    expect(sentParameters(createPost.mock.calls)).toEqual(sent);
    const ids = {
      tiktok: (await harness.remoteIdOf(postId, 'TIKTOK'))!,
      youtube: (await harness.remoteIdOf(postId, 'YOUTUBE_SHORTS'))!,
      threads: (await harness.remoteIdOf(postId, 'THREADS'))!
    };

    // A caption edit sends only the text, except YouTube's parameters (its
    // title), which leave the first comment out: PostProxy merges them into
    // the stored ones, so the comment stays.
    harness.setNow(Date.parse(scheduledAt) - 30 * minute);
    await harness.as('patch', `/posts/${postId}/caption`).send({ caption: 'Edited' }).expect(200);
    const { first_comment: _youtubeComment, ...youtubeUpdate } = sent.youtube;
    expect(updatePost.mock.calls.map(([providerPostId]) => providerPostId)).toContain(ids.youtube);
    for (const [providerPostId, input] of updatePost.mock.calls) {
      if (providerPostId === ids.youtube) expect(input.platforms).toEqual({ youtube: youtubeUpdate });
      else expect(input).not.toHaveProperty('platforms');
    }
    for (const platform of ['tiktok', 'youtube', 'threads'] as const) {
      expect(harness.fake.readPostInput(ids[platform])).toMatchObject({
        body: 'Edited', platforms: { [platform]: { first_comment: sent[platform].first_comment } }
      });
    }
    expect(harness.fake.readPostInput(ids.youtube)?.platforms).toEqual({ youtube: sent.youtube });

    await harness.as('post', `/posts/${postId}/publish-now`).expect(200);
    createPost.mockClear();
    await harness.scheduler.runOnce();
    expect(sentParameters(createPost.mock.calls)).toEqual(sent);
  });

  it('keeps the caption edit of firstComment for reminder posts only', async () => {
    const harness = await createFirstCommentApp();
    const created = await harness.as('post', '/posts').send({
      caption: 'Launch day', videoS3Key: `uploads/${seller}/clip/video.mp4`, subscriptionPlan: 'PRO',
      platforms: ['INSTAGRAM_REELS'], platformSettings: { INSTAGRAM_REELS: settings.INSTAGRAM_REELS },
      scheduledAt: harness.at(60 * minute)
    }).expect(201);
    const refused = await harness.as('patch', `/posts/${created.body.post.id}/caption`)
      .send({ caption: 'Edited', firstComment: 'Changed' }).expect(400);
    expect(refused.body.code).toBe('INVALID_FIRST_COMMENT');
    const detail = await harness.as('get', `/posts/${created.body.post.id}`).expect(200);
    expect(detail.body.post).toMatchObject({ caption: 'Launch day', platformSettings: { INSTAGRAM_REELS: stored.INSTAGRAM_REELS } });
  });

  it('is refused with PostPeer publishing, and nothing is stored', async () => {
    const harness = await createFirstCommentApp({ SOCIAL_PUBLISHER: 'postpeer', POSTPEER_API_KEY: 'postpeer-test-key' });
    const refused = await harness.as('post', '/posts').send({
      caption: 'Launch day', videoS3Key: `uploads/${seller}/clip/video.mp4`, subscriptionPlan: 'PRO',
      platforms: ['FACEBOOK_REELS'], platformSettings: { FACEBOOK_REELS: settings.FACEBOOK_REELS }
    }).expect(409);
    expect(refused.body.code).toBe('FIRST_COMMENT_NOT_AVAILABLE');
    expect((await harness.as('get', '/posts').expect(200)).body.posts).toEqual([]);
  });
});

describe('firstCommentEnabled on automatic connections', () => {
  type Status = { platform: string; firstCommentEnabled?: boolean };
  type Body = { connections: Status[]; accountSets: Array<{ connections: Status[] }> };
  const platforms = ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS', 'THREADS'];
  const flagsOf = (body: Body) => Object.fromEntries(platforms.map((platform) => [
    platform,
    [body.connections, body.accountSets[0]!.connections].map((statuses) =>
      statuses.find((status) => status.platform === platform)?.firstCommentEnabled)
  ]));

  it('is true with the PostProxy publisher and false where PostPeer posts', async () => {
    const postProxy = await createFirstCommentApp();
    expect(flagsOf((await postProxy.as('get', '/social-connections').expect(200)).body)).toEqual(
      Object.fromEntries(platforms.map((platform) => [platform, [true, true]]))
    );

    // Threads is listed only with the PostProxy publisher.
    const other = createApp({ config: readServerConfig({}), socialConnectionStore: createInMemorySocialConnectionStore() });
    const legacy = await request(other).get('/social-connections').set('x-postdee-user-id', seller)
      .set('x-postdee-platforms', 'THREADS').expect(200);
    expect(flagsOf(legacy.body)).toEqual({
      TIKTOK: [false, false], YOUTUBE_SHORTS: [false, false], INSTAGRAM_REELS: [false, false],
      FACEBOOK_REELS: [false, false], THREADS: [undefined, undefined]
    });
  });

  it('is false on TikTok while TikTok posts are Only me', async () => {
    const privateOnly = await createFirstCommentApp({ ...postProxyEnv, POSTPROXY_TIKTOK_PRIVATE_ONLY: 'true' });
    expect(flagsOf((await privateOnly.as('get', '/social-connections').expect(200)).body)).toMatchObject({
      TIKTOK: [false, false], YOUTUBE_SHORTS: [true, true], THREADS: [true, true]
    });
  });

  it('follows the member\'s provider with the free plan on PostPeer', async () => {
    const freePlan = await createFirstCommentApp({
      ...postProxyEnv, POSTPEER_API_KEY: 'postpeer-test-key', SOCIAL_FREE_PLAN_PUBLISHER: 'postpeer'
    });
    expect(flagsOf((await freePlan.as('get', '/social-connections').expect(200)).body)).toMatchObject({
      TIKTOK: [true, true], YOUTUBE_SHORTS: [true, true], INSTAGRAM_REELS: [true, true], FACEBOOK_REELS: [true, true]
    });

    // A free member without saved PostProxy accounts posts through PostPeer.
    const otherMember = await request(freePlan.app).get('/social-connections')
      .set('x-postdee-user-id', 'free-member').set('x-postdee-subscription-plan', 'BASIC').expect(200);
    expect(flagsOf(otherMember.body)).toMatchObject({
      TIKTOK: [false, false], YOUTUBE_SHORTS: [false, false], INSTAGRAM_REELS: [false, false], FACEBOOK_REELS: [false, false]
    });
  });
});
