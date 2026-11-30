import { createHmac } from 'node:crypto';

import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from './app.js';
import { readServerConfig } from './config/env.js';
import { createFakePostProxyClient } from './modules/postProxy/fakePostProxyClient.js';
import type { PostProxyPublishing } from './modules/postProxy/postProxyPublishing.js';
import { createInMemoryPlatformPublishStore } from './modules/platformPublishes/platformPublishStore.js';
import { createPostStore } from './modules/posts/postStore.js';
import { createInMemorySocialConnectionStore } from './modules/socialConnections/socialConnectionStore.js';
import type { VideoStorage } from './modules/storage/videoStorage.js';
import type { PublishScheduler } from './workers/publishScheduler.js';

// SOCIAL_PUBLISHER=postproxy end to end: POST /posts writes waiting rows, the
// scheduler poll hands them to PostProxy, and signed result webhooks finish them.
const webhookSecret = 'whsec-flow-test';
const nowMs = Date.parse('2026-11-22T10:00:00.000Z');
const seller = 'seller';

const postProxyEnv = {
  SOCIAL_PUBLISHER: 'postproxy',
  POSTPROXY_API_KEY: 'postproxy-test-key',
  POSTPROXY_WEBHOOK_SECRET: webhookSecret,
  PUBLIC_API_BASE_URL: 'https://api.postdee.test'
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

const createPublishingApp = async (env: Record<string, string> = {}) => {
  const fake = createFakePostProxyClient({ now: () => new Date(nowMs) });
  const socialConnectionStore = createInMemorySocialConnectionStore();
  const platformPublishStore = createInMemoryPlatformPublishStore();
  const app = createApp({
    config: readServerConfig({ ...postProxyEnv, ...env }),
    postProxyClient: fake,
    socialConnectionStore,
    platformPublishStore,
    videoStorage: videoStorage(),
    now: () => new Date(nowMs)
  });
  const group = await fake.createProfileGroup({ name: 'set 1', idempotencyKey: 'flow-group' });
  await socialConnectionStore.savePostProxyGroup!({ userId: seller, setNumber: 1, groupId: group.id });
  const connect = async (platform: 'TIKTOK' | 'INSTAGRAM_REELS' | 'FACEBOOK_REELS', slug: 'tiktok' | 'instagram' | 'facebook') => {
    const profile = fake.simulateConnection({ groupId: group.id, platform: slug, platformId: `${slug}-1` });
    await socialConnectionStore.upsert({
      userId: seller, platform, provider: 'POSTPROXY', postPeerAccountId: profile.id,
      externalAccountId: slug === 'facebook' ? 'page-1' : `${slug}-1`,
      ...(slug === 'facebook' ? { providerPlacementId: 'page-1' } : {})
    });
    return profile.id;
  };
  return {
    app, fake, socialConnectionStore, platformPublishStore, group, connect,
    scheduler: app.locals.publishScheduler as PublishScheduler,
    publishing: app.locals.postProxyPublishing as PostProxyPublishing
  };
};

const createPost = (app: ReturnType<typeof createApp>, body: Record<string, unknown>) =>
  request(app).post('/posts').set('x-postdee-user-id', seller).send({
    caption: 'Launch day', videoS3Key: `uploads/${seller}/clip/video.mp4`, subscriptionPlan: 'PRO', ...body
  });

const deliver = (app: ReturnType<typeof createApp>, payload: Record<string, unknown>) => {
  const rawBody = JSON.stringify({ object: 'event', created_at: '2026-11-22T10:01:00.000Z', ...payload });
  const timestamp = Math.floor(nowMs / 1000);
  const signature = createHmac('sha256', webhookSecret).update(`${timestamp}.${rawBody}`).digest('hex');
  return request(app).post('/webhooks/postproxy').set('Content-Type', 'application/json')
    .set('X-Postproxy-Signature', `t=${timestamp},v1=${signature}`).send(rawBody);
};

describe('SOCIAL_PUBLISHER=postproxy publishing', () => {
  it('creates waiting rows, hands them to PostProxy and finishes the post by signed webhook', async () => {
    const { app, fake, connect, scheduler, platformPublishStore } = await createPublishingApp();
    await connect('TIKTOK', 'tiktok');
    await connect('INSTAGRAM_REELS', 'instagram');
    const info = vi.spyOn(console, 'info').mockImplementation(() => undefined);

    const created = await createPost(app, {
      platforms: ['TIKTOK', 'INSTAGRAM_REELS'],
      platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' }, INSTAGRAM_REELS: { shareToFeed: true } }
    });
    expect(created.status).toBe(201);
    expect(created.body.post).toMatchObject({ status: 'QUEUED' });
    // The provider stays internal; the response is the same as before.
    expect(created.body.post).not.toHaveProperty('publishProvider');
    const postId = created.body.post.id as string;

    // Waiting rows are visible as PENDING, without any provider state.
    const pending = await request(app).get(`/posts/${postId}`).set('x-postdee-user-id', seller).expect(200);
    expect(pending.body.post.platformResults).toEqual([
      expect.objectContaining({ platform: 'TIKTOK', status: 'PENDING' }),
      expect.objectContaining({ platform: 'INSTAGRAM_REELS', status: 'PENDING' })
    ]);
    expect(JSON.stringify(pending.body)).not.toMatch(/provider(Attempts|NextAttemptAt|Generation|PostId)/);

    // The scheduler poll runs the outbox, never the in-process publisher.
    await scheduler.runOnce();
    const rows = await platformPublishStore.provider.listForPost(postId);
    expect(rows.every((row) => row.providerPostId)).toBe(true);
    expect(fake.calls.filter((call) => call === 'createPost')).toHaveLength(2);

    for (const row of rows) {
      const slug = row.platform === 'TIKTOK' ? 'tiktok' : 'instagram';
      if (slug === 'instagram') {
        fake.setPlatformResult(row.providerPostId!, { platform: 'instagram', status: 'published', permalink: 'https://www.instagram.com/reel/abc/' });
      }
      const response = await deliver(app, {
        id: `whevt_${slug}`, type: 'platform_post.published',
        data: { object: { post_id: row.providerPostId, platform: slug, platform_id: `${slug}-post-1` } }
      });
      expect(response.status).toBe(200);
    }
    // A duplicate delivery is acknowledged without a second dispatch.
    expect((await deliver(app, {
      id: 'whevt_tiktok', type: 'platform_post.published', data: { object: { post_id: rows[0]!.providerPostId } }
    })).body.status).toBe('duplicate');

    const finished = await request(app).get(`/posts/${postId}`).set('x-postdee-user-id', seller).expect(200);
    expect(finished.body.post.status).toBe('PUBLISHED');
    expect(finished.body.post.platformResults).toEqual(expect.arrayContaining([
      expect.objectContaining({ platform: 'TIKTOK', status: 'PUBLISHED', deliveryOutcome: 'DRAFT' }),
      expect.objectContaining({
        platform: 'INSTAGRAM_REELS', status: 'PUBLISHED', deliveryOutcome: 'LIVE',
        externalPostId: 'https://www.instagram.com/reel/abc/'
      })
    ]));
    info.mockRestore();
  });

  it('writes waiting rows for a scheduled post, which PostProxy receives with its schedule', async () => {
    const { app, fake, connect, scheduler } = await createPublishingApp();
    await connect('INSTAGRAM_REELS', 'instagram');
    const createPostSpy = vi.spyOn(fake, 'createPost');

    const created = await createPost(app, {
      platforms: ['INSTAGRAM_REELS'], scheduledAt: '2026-11-24T12:00:00.000Z',
      platformSettings: { INSTAGRAM_REELS: { shareToFeed: false } }
    });
    expect(created.status).toBe(201);
    await scheduler.runOnce();
    expect(createPostSpy).toHaveBeenCalledWith(expect.objectContaining({
      scheduledAt: '2026-11-24T12:00:00.000Z', platforms: { instagram: { format: 'reel', share_to_feed: false } }
    }));
    expect((await request(app).get(`/posts/${created.body.post.id}`).set('x-postdee-user-id', seller)).body.post.status)
      .toBe('QUEUED');
  });

  it('refuses a Facebook Page draft', async () => {
    const { app, connect } = await createPublishingApp();
    await connect('FACEBOOK_REELS', 'facebook');
    const response = await createPost(app, {
      platforms: ['FACEBOOK_REELS'], platformSettings: { FACEBOOK_REELS: { publishMode: 'PAGE_DRAFT' } }
    });
    expect(response.status).toBe(400);
    expect(response.body.code).toBe('FACEBOOK_PAGE_DRAFT_UNAVAILABLE');
  });

  it('refuses an account saved through PostPeer as reconnect required', async () => {
    const { app, socialConnectionStore } = await createPublishingApp();
    await socialConnectionStore.upsert({
      userId: seller, platform: 'INSTAGRAM_REELS', postPeerAccountId: 'postpeer-instagram', externalAccountId: 'ig-1'
    });
    const response = await createPost(app, {
      platforms: ['INSTAGRAM_REELS'], platformSettings: { INSTAGRAM_REELS: { shareToFeed: true } }
    });
    expect(response.status).toBe(409);
    expect(response.body.code).toBe('SOCIAL_ACCOUNT_RECONNECT_REQUIRED');
  });

  it('keeps serving PostProxy posts after a rollback to postpeer while the PostProxy key is kept', async () => {
    const fake = createFakePostProxyClient({ now: () => new Date(nowMs) });
    const socialConnectionStore = createInMemorySocialConnectionStore();
    const platformPublishStore = createInMemoryPlatformPublishStore();
    const postStore = createPostStore();
    const group = await fake.createProfileGroup({ name: 'set 1', idempotencyKey: 'rollback-group' });
    await socialConnectionStore.savePostProxyGroup!({ userId: seller, setNumber: 1, groupId: group.id });
    const profile = fake.simulateConnection({ groupId: group.id, platform: 'tiktok', platformId: 'tiktok-1' });
    await socialConnectionStore.upsert({
      userId: seller, platform: 'TIKTOK', provider: 'POSTPROXY', postPeerAccountId: profile.id, externalAccountId: 'tiktok-1'
    });
    // Made while SOCIAL_PUBLISHER was postproxy, before PostProxy took it.
    const made = await postStore.createWithinMonthlyLimit({
      userId: seller, caption: 'Made for PostProxy', videoS3Key: `uploads/${seller}/clip/video.mp4`, platforms: ['TIKTOK'],
      platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } }, publishProvider: 'POSTPROXY',
      monthlyPostUnitLimit: 100, now: new Date(nowMs).toISOString()
    });
    if (!made.ok) throw new Error('not created');
    await platformPublishStore.provider.ensurePending({
      postId: made.post.id, userId: seller, platforms: ['TIKTOK'], nextAttemptAt: new Date(nowMs).toISOString()
    });
    const app = createApp({
      config: readServerConfig({
        SOCIAL_PUBLISHER: 'postpeer', POSTPEER_API_KEY: 'pp-key',
        POSTPROXY_API_KEY: 'postproxy-test-key', POSTPROXY_WEBHOOK_SECRET: webhookSecret
      }),
      postProxyClient: fake, socialConnectionStore, platformPublishStore, postStore,
      videoStorage: videoStorage(), now: () => new Date(nowMs)
    });

    // The poll still hands it to PostProxy next to the PostPeer due loop.
    await (app.locals.publishScheduler as PublishScheduler).runOnce();
    const [row] = await platformPublishStore.provider.listForPost(made.post.id);
    expect(row!.providerPostId).toBeDefined();

    // Its result webhook is still handled.
    const response = await deliver(app, {
      id: 'whevt_rollback', type: 'platform_post.published',
      data: { object: { post_id: row!.providerPostId, platform: 'tiktok', platform_id: 'tiktok-post-1' } }
    });
    expect(response.status).toBe(200);
    expect((await postStore.findOwned({ postId: made.post.id, userId: seller }))?.status).toBe('PUBLISHED');
  });

  const tikTokDirect = (creatorInfoRevision: string, overrides: Record<string, unknown> = {}) => ({
    publishMode: 'DIRECT_POST', privacyLevel: 'PUBLIC_TO_EVERYONE', disableComment: false, disableDuet: true,
    disableStitch: false, brandContentToggle: false, brandOrganicToggle: false, isAigc: true,
    videoDurationSeconds: 12, musicUsageConfirmed: true, brandedContentPolicyConfirmed: false,
    creatorInfoRevision, ...overrides
  });

  it('posts a member-chosen TikTok Direct Post publicly with the switch on', async () => {
    const { app, fake, connect, scheduler } = await createPublishingApp({ TIKTOK_DIRECT_POST_ENABLED: 'true' });
    await connect('TIKTOK', 'tiktok');
    const createPostSpy = vi.spyOn(fake, 'createPost');

    const options = await request(app).get('/social-connections/TIKTOK/publishing-options')
      .set('x-postdee-user-id', seller).expect(200);
    expect(options.body.creatorInfo).toMatchObject({
      privacyLevelOptions: ['PUBLIC_TO_EVERYONE'], commentDisabled: false, duetDisabled: false,
      stitchDisabled: false, maxVideoPostDurationSec: 600
    });
    const created = await createPost(app, {
      platforms: ['TIKTOK'],
      platformSettings: { TIKTOK: tikTokDirect(options.body.creatorInfoRevision as string) }
    });
    expect(created.status).toBe(201);

    await scheduler.runOnce();
    expect(createPostSpy).toHaveBeenCalledOnce();
    expect(createPostSpy.mock.calls[0]![0]).toMatchObject({
      body: 'Launch day',
      platforms: {
        tiktok: {
          privacy_status: 'PUBLIC_TO_EVERYONE', disable_comment: false, disable_duet: true, disable_stitch: false,
          made_with_ai: true, brand_content_toggle: false, brand_organic_toggle: false
        }
      }
    });
  });

  it('posts TikTok as Only me while POSTPROXY_TIKTOK_PRIVATE_ONLY is on (own unaudited TikTok app)', async () => {
    const { app, fake, connect, scheduler } = await createPublishingApp({
      TIKTOK_DIRECT_POST_ENABLED: 'true', POSTPROXY_TIKTOK_PRIVATE_ONLY: 'true'
    });
    await connect('TIKTOK', 'tiktok');
    const createPostSpy = vi.spyOn(fake, 'createPost');

    // The app is told the account is not public-only and is offered Only me.
    const listed = await request(app).get('/social-connections').set('x-postdee-user-id', seller).expect(200);
    expect(listed.body.connections.find((status: { platform: string }) => status.platform === 'TIKTOK'))
      .toMatchObject({ directPostEnabled: true, directPostPublicOnly: false, inboxDraftCaptionIncluded: false });
    const options = await request(app).get('/social-connections/TIKTOK/publishing-options')
      .set('x-postdee-user-id', seller).expect(200);
    expect(options.body.creatorInfo).toMatchObject({ privacyLevelOptions: ['SELF_ONLY'], maxVideoPostDurationSec: 600 });
    const revision = options.body.creatorInfoRevision as string;

    // Public is refused before anything is stored; Only me is accepted.
    const publicPost = await createPost(app, { platforms: ['TIKTOK'], platformSettings: { TIKTOK: tikTokDirect(revision) } });
    expect(publicPost.status).toBe(409);
    expect(publicPost.body.code).toBe('TIKTOK_DIRECT_SETTINGS_INVALID');
    const created = await createPost(app, {
      platforms: ['TIKTOK'], platformSettings: { TIKTOK: tikTokDirect(revision, { privacyLevel: 'SELF_ONLY' }) }
    });
    expect(created.status).toBe(201);

    await scheduler.runOnce();
    expect(createPostSpy).toHaveBeenCalledOnce();
    expect(createPostSpy.mock.calls[0]![0]).toMatchObject({ platforms: { tiktok: { privacy_status: 'SELF_ONLY' } } });
  });

  it('refuses Direct Post while the switch is off, and the private default of very old apps either way', async () => {
    for (const enabled of ['true', 'false']) {
      const { app, connect } = await createPublishingApp({ TIKTOK_DIRECT_POST_ENABLED: enabled });
      await connect('TIKTOK', 'tiktok');
      const legacy = await createPost(app, { platforms: ['TIKTOK'] });
      expect(legacy.status).toBe(403);
      expect(legacy.body.code).toBe('TIKTOK_DIRECT_POST_DISABLED');
    }
    const { app, connect } = await createPublishingApp();
    await connect('TIKTOK', 'tiktok');
    const direct = await createPost(app, {
      platforms: ['TIKTOK'], platformSettings: { TIKTOK: tikTokDirect('a'.repeat(64)) }
    });
    expect(direct.status).toBe(403);
    expect(direct.body.code).toBe('TIKTOK_DIRECT_POST_DISABLED');
  });

  it('refuses Direct Post settings that do not fit the public-only options or the current account', async () => {
    const { app, connect } = await createPublishingApp({ TIKTOK_DIRECT_POST_ENABLED: 'true' });
    await connect('TIKTOK', 'tiktok');
    const options = await request(app).get('/social-connections/TIKTOK/publishing-options')
      .set('x-postdee-user-id', seller).expect(200);
    const revision = options.body.creatorInfoRevision as string;
    for (const [overrides, code] of [
      [{ privacyLevel: 'SELF_ONLY' }, 'TIKTOK_DIRECT_SETTINGS_INVALID'],
      [{ privacyLevel: 'MUTUAL_FOLLOW_FRIENDS' }, 'TIKTOK_DIRECT_SETTINGS_INVALID'],
      [{ videoDurationSeconds: 601 }, 'TIKTOK_DIRECT_SETTINGS_INVALID'],
      [{ creatorInfoRevision: 'b'.repeat(64) }, 'TIKTOK_CONNECTION_CHANGED']
    ] as const) {
      const response = await createPost(app, {
        platforms: ['TIKTOK'], platformSettings: { TIKTOK: tikTokDirect(revision, overrides) }
      });
      expect(response.status).toBe(409);
      expect(response.body.code).toBe(code);
    }
    // Nothing was stored, so nothing waits for PostProxy.
    expect((await request(app).get('/posts').set('x-postdee-user-id', seller).expect(200)).body.posts).toEqual([]);
  });
});
