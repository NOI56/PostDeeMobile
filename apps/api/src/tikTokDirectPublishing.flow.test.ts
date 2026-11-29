import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

const pushes = vi.hoisted(() => ({ send: vi.fn(async () => undefined) }));
vi.mock('./modules/notifications/pushSender.js', async (importOriginal) => ({
  ...await importOriginal<typeof import('./modules/notifications/pushSender.js')>(),
  createMockPushSender: () => pushes
}));

import { createApp } from './app.js';
import { readServerConfig } from './config/env.js';
import { createFakePostProxyClient } from './modules/postProxy/fakePostProxyClient.js';
import { createInMemoryPlatformPublishStore } from './modules/platformPublishes/platformPublishStore.js';
import { createInMemorySocialConnectionStore } from './modules/socialConnections/socialConnectionStore.js';
import type { VideoStorage } from './modules/storage/videoStorage.js';
import { createFakeTikTokClient } from './modules/tikTok/fakeTikTokClient.js';
import { createSignedRangeMediaReader, type RangeFetch } from './modules/tikTok/tikTokMediaReader.js';
import type { TikTokPublishing } from './modules/tikTok/tikTokPublishing.js';
import type { PublishScheduler } from './workers/publishScheduler.js';

// TIKTOK_PUBLISHER=direct end to end: connect TikTok through PostDee's own
// app, POST /posts, and the scheduler poll sends the TikTok row at its time
// (YouTube rows still go to PostProxy). Both providers are fakes.
const tokenKey = Buffer.alloc(32, 7).toString('base64');
const seller = 'seller';
const startMs = Date.parse('2026-11-29T10:00:00.000Z');
const minute = 60_000;
const hour = 60 * minute;
const directEnv = {
  SOCIAL_PUBLISHER: 'postproxy',
  POSTPROXY_API_KEY: 'postproxy-test-key',
  PUBLIC_API_BASE_URL: 'https://api.postdee.test',
  TIKTOK_PUBLISHER: 'direct',
  TIKTOK_CLIENT_KEY: 'sandbox-client-key',
  TIKTOK_CLIENT_SECRET: 'sandbox-client-secret',
  TIKTOK_TOKEN_KEY: tokenKey,
  TIKTOK_REDIRECT_URI: 'https://api.postdee.test/social-connections/tiktok/callback',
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

// A 12 MB stored clip served by ranged GETs.
const rangedFetch = (size: number): RangeFetch => async (_url, init) => {
  const [, first, last] = /^bytes=(\d+)-(\d+)$/.exec((init.headers as Record<string, string>).Range!)!;
  const start = Number(first);
  const end = Math.min(Number(last), size - 1);
  return {
    status: 206,
    headers: { get: (name: string) => name.toLowerCase() === 'content-range' ? `bytes ${start}-${end}/${size}` : null },
    arrayBuffer: async () => new ArrayBuffer(end - start + 1)
  };
};

const createDirectPublishingApp = async (env: Record<string, string> = {}) => {
  let clock = startMs;
  const now = () => new Date(clock);
  const postProxy = createFakePostProxyClient({ now });
  const tiktok = createFakeTikTokClient({ now });
  const socialConnectionStore = createInMemorySocialConnectionStore();
  const platformPublishStore = createInMemoryPlatformPublishStore();
  const storage = videoStorage();
  const app = createApp({
    config: readServerConfig({ ...directEnv, ...env }),
    postProxyClient: postProxy,
    tikTokClient: tiktok,
    socialConnectionStore,
    platformPublishStore,
    videoStorage: storage,
    tikTokMediaReader: createSignedRangeMediaReader({
      createDownloadUrl: async (key) => `https://r2.example/${key}?signature=1`,
      fetchImpl: rangedFetch(12 * 1024 * 1024)
    }),
    now
  });
  const as = (method: 'get' | 'patch' | 'post' | 'delete', path: string) =>
    request(app)[method](path).set('x-postdee-user-id', seller).set('x-postdee-subscription-plan', 'PRO');
  const connectTikTok = async () => {
    const issued = (await as('post', '/social-connections/TIKTOK/connect').send({ returnTarget: 'android-staging' }).expect(200))
      .body as { connectUrl: string; nonce: string };
    const state = new URL(issued.connectUrl).searchParams.get('state')!;
    const { code } = tiktok.authorize({ openId: 'open-1', displayName: 'Mina' });
    await request(app).get(`/social-connections/tiktok/callback?${new URLSearchParams({ code, state }).toString()}`).expect(302);
    await as('post', '/social-connections/refresh').send({ nonce: issued.nonce }).expect(200);
  };
  const connectYouTube = async () => {
    const group = await postProxy.createProfileGroup({ name: 'set 1', idempotencyKey: 'direct-flow-group' });
    await socialConnectionStore.savePostProxyGroup!({ userId: seller, setNumber: 1, groupId: group.id });
    const profile = postProxy.simulateConnection({ groupId: group.id, platform: 'youtube', platformId: 'youtube-1' });
    await socialConnectionStore.upsert({
      userId: seller, platform: 'YOUTUBE_SHORTS', provider: 'POSTPROXY', postPeerAccountId: profile.id, externalAccountId: 'youtube-1'
    });
  };
  const directPostSettings = async () => {
    const options = await as('get', '/social-connections/TIKTOK/publishing-options').expect(200);
    return {
      publishMode: 'DIRECT_POST', privacyLevel: 'SELF_ONLY', disableComment: false, disableDuet: false,
      disableStitch: false, brandContentToggle: false, brandOrganicToggle: false, isAigc: false,
      videoDurationSeconds: 20, musicUsageConfirmed: true, brandedContentPolicyConfirmed: false,
      creatorInfoRevision: options.body.creatorInfoRevision as string
    };
  };
  const createPost = (body: Record<string, unknown>) => as('post', '/posts').send({
    caption: 'Launch day', videoS3Key: `uploads/${seller}/clip/video.mp4`, subscriptionPlan: 'PRO', ...body
  });
  const rowOf = async (postId: string, platform = 'TIKTOK') =>
    (await platformPublishStore.provider.listForPost(postId)).find((row) => row.platform === platform);
  const readPost = async (postId: string) => (await as('get', `/posts/${postId}`).expect(200)).body.post;
  return {
    app, postProxy, tiktok, socialConnectionStore, platformPublishStore, as, connectTikTok, connectYouTube,
    directPostSettings, createPost, rowOf, readPost,
    scheduler: app.locals.publishScheduler as PublishScheduler,
    tikTokPublishing: app.locals.tikTokPublishing as TikTokPublishing | undefined,
    at: (ms: number) => new Date(startMs + ms).toISOString(),
    setNow: (ms: number) => { clock = startMs + ms; }
  };
};

describe('TIKTOK_PUBLISHER=direct publishing', () => {
  it('sends a scheduled Direct Post at its time, publishes it and pushes once', async () => {
    pushes.send.mockClear();
    const harness = await createDirectPublishingApp();
    const { as, tiktok, postProxy, scheduler } = harness;
    await harness.connectTikTok();
    await as('post', '/devices').send({ token: 'member-device-token', platform: 'android' }).expect(200);
    const scheduledAt = harness.at(hour);
    const created = await harness.createPost({
      platforms: ['TIKTOK'], scheduledAt, platformSettings: { TIKTOK: await harness.directPostSettings() }
    });
    expect(created.status).toBe(201);
    const postId = created.body.post.id as string;
    expect(await harness.rowOf(postId)).toMatchObject({ deliveryProvider: 'TIKTOK', providerNextAttemptAt: scheduledAt });
    // The post answer is unchanged: no provider detail, PostProxy's change rules.
    expect(created.body.post).not.toHaveProperty('publishProvider');
    expect(created.body.post.changeRules).toEqual({
      captionEditClosesSecondsBefore: 360, rescheduleClosesSecondsBefore: 360, cancelClosesSecondsBefore: null
    });

    const callsBefore = tiktok.calls.length;
    await scheduler.runOnce();
    expect(tiktok.calls.slice(callsBefore)).toEqual([]);
    expect(postProxy.calls).not.toContain('createPost');

    harness.setNow(hour);
    await scheduler.runOnce();
    expect(tiktok.calls.slice(callsBefore)).toEqual(['queryCreatorInfo', 'initDirectPost', 'uploadChunk']);
    const sent = (await harness.rowOf(postId))!;
    expect(sent.providerPostId).toMatch(/^v_pub_/);
    expect(postProxy.calls).not.toContain('createPost');
    // Accepted by TikTok: nothing about it can change any more.
    const answered = await harness.readPost(postId);
    expect(answered.changeRules.cancelClosesSecondsBefore).toBe(300);
    expect((await as('delete', `/posts/${postId}`)).status).toBe(409);
    expect((await as('patch', `/posts/${postId}/caption`).send({ caption: 'Too late' })).status).toBe(409);

    harness.setNow(hour + minute);
    tiktok.setPublishStatus(sent.providerPostId!, { status: 'PUBLISH_COMPLETE', publicPostIds: ['7300000000000000001'] });
    await scheduler.runOnce();
    const finished = await harness.readPost(postId);
    expect(finished.status).toBe('PUBLISHED');
    expect(finished.platformResults).toEqual([expect.objectContaining({
      platform: 'TIKTOK', status: 'PUBLISHED', deliveryOutcome: 'PRIVATE', externalPostId: '7300000000000000001'
    })]);
    expect(JSON.stringify(finished)).not.toMatch(/v_pub_|providerPostId/);
    expect(pushes.send).toHaveBeenCalledTimes(1);
    await scheduler.runOnce();
    expect(pushes.send).toHaveBeenCalledTimes(1);
  });

  it('sends a mixed post to both runners: TikTok to TikTok, YouTube to PostProxy', async () => {
    const harness = await createDirectPublishingApp();
    await harness.connectTikTok();
    await harness.connectYouTube();
    const created = await harness.createPost({
      platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
      platformSettings: {
        TIKTOK: { publishMode: 'INBOX_DRAFT' },
        YOUTUBE_SHORTS: { title: 'My short', visibility: 'public', madeForKids: false, containsSyntheticMedia: false }
      }
    });
    expect(created.status).toBe(201);
    const postId = created.body.post.id as string;
    expect(await harness.rowOf(postId, 'YOUTUBE_SHORTS')).not.toHaveProperty('deliveryProvider');

    const createPost = vi.spyOn(harness.postProxy, 'createPost');
    await harness.scheduler.runOnce();
    // PostProxy got YouTube only; TikTok got the inbox draft.
    expect(createPost).toHaveBeenCalledTimes(1);
    expect(createPost.mock.calls[0]![0].platforms).toHaveProperty('youtube');
    expect(harness.tiktok.calls).toContain('initInboxUpload');
    const youTube = (await harness.rowOf(postId, 'YOUTUBE_SHORTS'))!;
    const tikTok = (await harness.rowOf(postId))!;
    expect(youTube.providerPostId).toBeDefined();
    expect(tikTok.providerPostId).toMatch(/^v_inbox_/);
    expect(youTube.providerPostId).not.toBe(tikTok.providerPostId);
  });

  it('edits, reschedules and cancels a waiting TikTok row locally', async () => {
    const harness = await createDirectPublishingApp();
    const { as, tiktok, postProxy } = harness;
    await harness.connectTikTok();
    const created = await harness.createPost({
      platforms: ['TIKTOK'], scheduledAt: harness.at(hour), platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } }
    });
    const postId = created.body.post.id as string;
    const callsBefore = [...tiktok.calls];

    await as('patch', `/posts/${postId}/caption`).send({ caption: 'Edited' }).expect(200);
    const later = harness.at(2 * hour);
    await as('patch', `/posts/${postId}`).send({ scheduledAt: later }).expect(200);
    expect(await harness.rowOf(postId)).toMatchObject({
      providerDueAt: later, providerNextAttemptAt: later, providerGeneration: 2, deliveryProvider: 'TIKTOK'
    });
    // Nothing is sent at the old time.
    harness.setNow(hour + minute);
    await harness.scheduler.runOnce();
    expect(tiktok.calls).toEqual(callsBefore);

    await as('delete', `/posts/${postId}`).expect(200);
    harness.setNow(2 * hour + minute);
    await harness.scheduler.runOnce();
    expect(tiktok.calls).toEqual(callsBefore);
    expect(postProxy.calls.filter((call) => call === 'updatePost' || call === 'deletePost' || call === 'createPost')).toEqual([]);
  });

  it('publishes a waiting TikTok row now', async () => {
    const harness = await createDirectPublishingApp();
    await harness.connectTikTok();
    const created = await harness.createPost({
      platforms: ['TIKTOK'], scheduledAt: harness.at(hour), platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } }
    });
    const postId = created.body.post.id as string;
    await harness.as('post', `/posts/${postId}/publish-now`).expect(200);
    expect(await harness.rowOf(postId)).toMatchObject({ providerNextAttemptAt: harness.at(0), providerDueAt: harness.at(0) });
    await harness.scheduler.runOnce();
    expect(harness.tiktok.calls).toContain('initInboxUpload');
    expect((await harness.rowOf(postId))!.providerPostId).toMatch(/^v_inbox_/);
  });

  it('checks Direct Post settings against real creator info at POST /posts', async () => {
    const harness = await createDirectPublishingApp();
    await harness.connectTikTok();
    const settings = await harness.directPostSettings();
    // Unaudited: only SELF_ONLY passes.
    const refused = await harness.createPost({
      platforms: ['TIKTOK'], platformSettings: { TIKTOK: { ...settings, privacyLevel: 'PUBLIC_TO_EVERYONE' } }
    });
    expect(refused.status).toBe(409);
    expect(refused.body.code).toBe('TIKTOK_DIRECT_SETTINGS_INVALID');
    expect(harness.tiktok.calls).toContain('queryCreatorInfo');

    const closed = await createDirectPublishingApp({ TIKTOK_DIRECT_POST_ENABLED: 'false' });
    await closed.connectTikTok();
    const disabled = await closed.createPost({
      platforms: ['TIKTOK'], platformSettings: { TIKTOK: { ...settings, creatorInfoRevision: 'a'.repeat(64) } }
    });
    expect(disabled.status).toBe(403);
    expect(disabled.body.code).toBe('TIKTOK_DIRECT_POST_DISABLED');
  });

  it('fails a TikTok row nobody sent 24 hours after its time, with a refund (rollback)', async () => {
    const harness = await createDirectPublishingApp();
    await harness.connectTikTok();
    const created = await harness.createPost({ platforms: ['TIKTOK'], platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } } });
    const postId = created.body.post.id as string;
    // As after a rollback: no TikTok runner sends it, only PostProxy's give-up runs.
    const publishing = harness.app.locals.postProxyPublishing as { failOverdueOutboxOnce: () => Promise<void> };
    harness.setNow(24 * hour + minute);
    await publishing.failOverdueOutboxOnce();
    const failed = await harness.readPost(postId);
    expect(failed.status).toBe('FAILED');
    expect(failed.platformResults).toEqual([expect.objectContaining({ platform: 'TIKTOK', status: 'FAILED', refunded: true })]);
    expect(harness.tiktok.calls).not.toContain('initInboxUpload');
  });
});

describe('default TIKTOK_PUBLISHER=postproxy publishing stays unchanged', () => {
  it('builds no TikTok runner and hands TikTok rows to PostProxy', async () => {
    const { TIKTOK_PUBLISHER: _a, TIKTOK_CLIENT_KEY: _b, TIKTOK_CLIENT_SECRET: _c, TIKTOK_TOKEN_KEY: _d,
      TIKTOK_REDIRECT_URI: _e, ...postProxyEnv } = directEnv;
    const postProxy = createFakePostProxyClient({ now: () => new Date(startMs) });
    const socialConnectionStore = createInMemorySocialConnectionStore();
    const platformPublishStore = createInMemoryPlatformPublishStore();
    const app = createApp({
      config: readServerConfig(postProxyEnv), postProxyClient: postProxy, socialConnectionStore, platformPublishStore,
      videoStorage: videoStorage(), now: () => new Date(startMs)
    });
    expect(app.locals.tikTokPublishing).toBeUndefined();
    const group = await postProxy.createProfileGroup({ name: 'set 1', idempotencyKey: 'default-group' });
    await socialConnectionStore.savePostProxyGroup!({ userId: seller, setNumber: 1, groupId: group.id });
    const profile = postProxy.simulateConnection({ groupId: group.id, platform: 'tiktok', platformId: 'tiktok-1' });
    await socialConnectionStore.upsert({
      userId: seller, platform: 'TIKTOK', provider: 'POSTPROXY', postPeerAccountId: profile.id, externalAccountId: 'tiktok-1'
    });
    const created = await request(app).post('/posts').set('x-postdee-user-id', seller).send({
      caption: 'Launch day', videoS3Key: `uploads/${seller}/clip/video.mp4`, subscriptionPlan: 'PRO',
      platforms: ['TIKTOK'], platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } }
    }).expect(201);
    const row = (await platformPublishStore.provider.listForPost(created.body.post.id))[0]!;
    expect(row).not.toHaveProperty('deliveryProvider');
    await (app.locals.publishScheduler as PublishScheduler).runOnce();
    expect(postProxy.calls).toContain('createPost');
  });
});
