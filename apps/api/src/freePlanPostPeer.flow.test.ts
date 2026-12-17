import request from 'supertest';
import type { AutomaticPlatform } from './modules/reminders/reminderChannels.js';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from './app.js';
import { readServerConfig } from './config/env.js';
import { createFakePostProxyClient } from './modules/postProxy/fakePostProxyClient.js';
import type { PostProxyGroupCleanupSweeper } from './modules/postProxy/postProxyGroupCleanup.js';
import type { PostProxyPublishing } from './modules/postProxy/postProxyPublishing.js';
import { createInMemoryPlatformPublishStore } from './modules/platformPublishes/platformPublishStore.js';
import { createPostStore } from './modules/posts/postStore.js';
import {
  PostPeerConnectProviderError,
  type PostPeerConnectClient,
  type PostPeerIntegration
} from './modules/socialConnections/postPeerConnectClient.js';
import type { PostPeerTikTokClient } from './modules/socialConnections/postPeerTikTokClient.js';
import {
  createInMemorySocialConnectionStore,
  type SocialConnectionPlatform
} from './modules/socialConnections/socialConnectionStore.js';
import type { VideoStorage } from './modules/storage/videoStorage.js';
import { logFreePlanPublisherStartupConfiguration } from './startupDiagnostics.js';
import type { PlatformPublisher } from './workers/publishWorker.js';
import type { PublishScheduler } from './workers/publishScheduler.js';

// SOCIAL_FREE_PLAN_PUBLISHER=postpeer: free (BASIC) members connect and post
// through PostPeer, paid members through PostProxy, in one process.
const nowMs = Date.parse('2026-12-01T10:00:00.000Z');
const postProxyEnv = {
  SOCIAL_PUBLISHER: 'postproxy',
  POSTPROXY_API_KEY: 'postproxy-test-key',
  PUBLIC_API_BASE_URL: 'https://api.postdee.test'
};
const freePlanEnv = { ...postProxyEnv, POSTPEER_API_KEY: 'postpeer-test-key', SOCIAL_FREE_PLAN_PUBLISHER: 'postpeer' };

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

const createPostPeerConnect = (integrations: PostPeerIntegration[] = []) => {
  const listed = [...integrations];
  const client = {
    supportsIntegrationCleanup: true,
    publishingReadinessConfigured: true,
    createProfile: vi.fn(async ({ userId }: { userId: string }) => ({ profileId: `postpeer-profile-${userId}` })),
    createConnectUrl: vi.fn(async ({ platform }: { platform: SocialConnectionPlatform }) => ({
      connectUrl: `https://connect.postpeer.dev/${platform.toLowerCase()}`
    })),
    listIntegrations: vi.fn(async () => [...listed]),
    disconnectIntegration: vi.fn(async ({ integrationId }: { integrationId: string }) => {
      const index = listed.findIndex(({ id }) => id === integrationId);
      if (index >= 0) listed.splice(index, 1);
    }),
    deleteProfile: vi.fn(async () => undefined)
  } satisfies PostPeerConnectClient;
  return { client, listed };
};

const creatorInfo = {
  creatorAvatarUrl: 'https://cdn.tiktok.test/avatar.jpg', creatorUsername: 'seller', creatorNickname: 'Seller',
  privacyLevelOptions: ['PUBLIC_TO_EVERYONE' as const, 'SELF_ONLY' as const], commentDisabled: false,
  duetDisabled: false, stitchDisabled: false, maxVideoPostDurationSec: 600
};

const createFreePlanApp = (env: Record<string, string> = {}, { integrations = [] as PostPeerIntegration[] } = {}) => {
  const fake = createFakePostProxyClient({ now: () => new Date(nowMs) });
  const socialConnectionStore = createInMemorySocialConnectionStore();
  const postStore = createPostStore();
  const platformPublishStore = createInMemoryPlatformPublishStore();
  const postPeer = createPostPeerConnect(integrations);
  const postPeerTikTokClient: PostPeerTikTokClient = { getCreatorInfo: vi.fn(async () => creatorInfo) };
  const published: Array<{ platform: string; accountId?: string; postId: string }> = [];
  const platformPublisher: PlatformPublisher = {
    publish: vi.fn(async (input) => {
      published.push({
        platform: input.platform, postId: input.postId,
        ...(input.platformTargets?.[input.platform]?.accountId
          ? { accountId: input.platformTargets[input.platform]!.accountId } : {})
      });
      return { platform: input.platform, status: 'PUBLISHED' as const, deliveryOutcome: 'LIVE' as const,
        externalPostId: `ext-${input.postId}`, publishedAt: new Date(nowMs).toISOString() };
    })
  };
  const app = createApp({
    config: readServerConfig({ ...freePlanEnv, ...env }),
    postProxyClient: fake,
    postPeerConnectClient: postPeer.client,
    postPeerTikTokClient,
    platformPublisher,
    socialConnectionStore,
    postStore,
    platformPublishStore,
    videoStorage: videoStorage(),
    now: () => new Date(nowMs)
  });
  return {
    app, fake, socialConnectionStore, postStore, platformPublishStore, postPeer, postPeerTikTokClient, published,
    platformPublisher, scheduler: app.locals.publishScheduler as PublishScheduler
  };
};

type Fixture = ReturnType<typeof createFreePlanApp>;
type Status = {
  platform: string; connected: boolean; reconnectRequired?: boolean; reconnectReason?: string; planLocked?: boolean;
};

const as = (userId: string, plan?: 'STARTER' | 'PRO' | 'BUSINESS') => (test: request.Test) => {
  test.set('x-postdee-user-id', userId).set('x-postdee-phone-verified', 'true');
  return plan ? test.set('x-postdee-subscription-plan', plan) : test;
};

const listConnections = async (app: Fixture['app'], userId: string, plan?: 'STARTER' | 'PRO' | 'BUSINESS') =>
  (await as(userId, plan)(request(app).get('/social-connections')).expect(200)).body as {
    connections: Status[]; accountSets: { setNumber: number; connections: Status[] }[];
  };

const statusOf = (statuses: Status[], platform: string) => statuses.find((status) => status.platform === platform)!;

const savePostProxyRow = async (fixture: Fixture, userId: string, platform: AutomaticPlatform, profileId: string) => {
  const slug = ({ TIKTOK: 'tiktok', YOUTUBE_SHORTS: 'youtube', INSTAGRAM_REELS: 'instagram', FACEBOOK_REELS: 'facebook', THREADS: 'threads' } as const)[platform];
  const readGroupId = async () =>
    (await fixture.socialConnectionStore.listPostProxyGroups!(userId)).find(({ setNumber }) => setNumber === 1)?.groupId;
  let groupId = await readGroupId();
  if (!groupId) {
    const created = await fixture.fake.createProfileGroup({ name: `${userId} set 1`, idempotencyKey: `${userId}-1` });
    await fixture.socialConnectionStore.savePostProxyGroup!({ userId, setNumber: 1, groupId: created.id });
    groupId = created.id;
  }
  const profile = fixture.fake.simulateConnection({ groupId, platform: slug, platformId: `${profileId}-ext` });
  await fixture.socialConnectionStore.upsert({
    userId, platform, provider: 'POSTPROXY', postPeerAccountId: profile.id, externalAccountId: `${profileId}-ext`
  });
  return profile.id;
};

const savePostPeerRow = (fixture: Fixture, userId: string, platform: SocialConnectionPlatform, accountId: string) =>
  fixture.socialConnectionStore.upsert({
    userId, platform, postPeerAccountId: accountId, externalAccountId: `${accountId}-ext`, displayName: accountId
  });

const inboxDraft = { TIKTOK: { publishMode: 'INBOX_DRAFT' } };

const createPost = (
  app: Fixture['app'], userId: string, platforms: string[], plan?: 'STARTER' | 'PRO' | 'BUSINESS',
  platformSettings?: Record<string, unknown>
) =>
  as(userId, plan)(request(app).post('/posts')).send({
    caption: 'Launch day', videoS3Key: `uploads/${userId}/clip/video.mp4`, platforms,
    ...(platformSettings ? { platformSettings } : {})
  });

describe('SOCIAL_FREE_PLAN_PUBLISHER=off keeps today\'s answers', () => {
  it('answers exactly as without the setting', async () => {
    const answersFor = async (env: Record<string, string>) => {
      const socialConnectionStore = createInMemorySocialConnectionStore({ now: () => '2026-12-01T10:00:00.000Z' });
      await socialConnectionStore.upsert({ userId: 'seller', platform: 'TIKTOK', postPeerAccountId: 'postpeer-tiktok' });
      const fake = createFakePostProxyClient({ now: () => new Date(nowMs) });
      const app = createApp({
        config: readServerConfig({ ...postProxyEnv, ...env }), postProxyClient: fake, socialConnectionStore,
        postPeerConnectClient: createPostPeerConnect().client, videoStorage: videoStorage(), now: () => new Date(nowMs)
      });
      // Connection ids are random per store; everything else must match.
      const connections = JSON.parse(JSON.stringify(
        (await as('seller')(request(app).get('/social-connections')).expect(200)).body
      ).replace(/"connectionId":"[^"]+"/g, '"connectionId":"id"'));
      const billing = (await as('seller')(request(app).get('/billing/subscription')).expect(200)).body;
      const connect = await as('seller')(request(app).post('/social-connections/INSTAGRAM_REELS/connect')).send({});
      return { connections, billing, connect: { status: connect.status, url: connect.body.connectUrl }, calls: fake.calls };
    };
    const unset = await answersFor({});
    expect(await answersFor({ SOCIAL_FREE_PLAN_PUBLISHER: 'off' })).toEqual(unset);
    expect(JSON.stringify(unset.connections)).not.toMatch(/planLocked|reconnectReason/);
    expect(unset.billing.subscription).not.toHaveProperty('freePlanPlatforms');
    // A BASIC member still connects every platform through PostProxy.
    expect(unset.connect).toEqual({ status: 200, url: 'https://app.postproxy.dev/connect/grp_1/instagram' });
    expect(statusOf(unset.connections.connections, 'TIKTOK')).toMatchObject({ reconnectRequired: true });
  });

  it('keeps the PostProxy-only scheduler and cleanup scope', () => {
    const app = createApp({
      config: readServerConfig({ ...postProxyEnv, SOCIAL_GROUP_CLEANUP: 'on' }),
      postProxyClient: createFakePostProxyClient(), socialConnectionStore: createInMemorySocialConnectionStore(),
      videoStorage: videoStorage()
    });
    expect((app.locals.postProxyGroupCleanupSweeper as PostProxyGroupCleanupSweeper).scope).toBe('sets_above_plan_limit');
  });
});

describe('SOCIAL_FREE_PLAN_PUBLISHER=postpeer', () => {
  it('connects BASIC through PostPeer and paid or grace members through PostProxy', async () => {
    const fixture = createFreePlanApp();
    const { app, fake, postPeer } = fixture;

    const free = await as('free')(request(app).post('/social-connections/TIKTOK/connect'))
      .send({ returnTarget: 'android-staging' }).expect(200);
    expect(free.body.connectUrl).toBe('https://connect.postpeer.dev/tiktok');
    expect(postPeer.client.createConnectUrl).toHaveBeenCalledExactlyOnceWith({
      platform: 'TIKTOK', profileId: 'postpeer-profile-free', redirectUri: 'postdee-staging://social-connect/return'
    });
    expect(fake.calls).not.toContain('initializeConnection');

    const paid = await as('paid', 'STARTER')(request(app).post('/social-connections/TIKTOK/connect')).send({}).expect(200);
    expect(paid.body.connectUrl).toMatch(/^https:\/\/app\.postproxy\.dev\/connect\/grp_\d+\/tiktok$/);

    // BASIC with a PostProxy row left (the grace after a paid plan ended).
    await savePostProxyRow(fixture, 'grace', 'TIKTOK', 'grace-tiktok');
    const grace = await as('grace')(request(app).post('/social-connections/YOUTUBE_SHORTS/connect')).send({}).expect(200);
    expect(grace.body.connectUrl).toMatch(/\/youtube$/);
    expect(grace.body.connectUrl).toContain('postproxy.dev');
    expect(postPeer.client.createConnectUrl).toHaveBeenCalledOnce();
  });

  it('passes the PostPeer TikTok app id on TikTok connects only', async () => {
    const { app, postPeer } = createFreePlanApp({ POSTPEER_TIKTOK_APP_ID: 'postdee-tiktok-app' });
    await as('free')(request(app).post('/social-connections/TIKTOK/connect')).send({}).expect(200);
    await as('free')(request(app).post('/social-connections/YOUTUBE_SHORTS/connect')).send({}).expect(200);
    expect(postPeer.client.createConnectUrl.mock.calls.map(([input]) => input)).toEqual([
      { platform: 'TIKTOK', profileId: 'postpeer-profile-free', appId: 'postdee-tiktok-app' },
      { platform: 'YOUTUBE_SHORTS', profileId: 'postpeer-profile-free' }
    ]);
  });

  it('refuses Instagram and Facebook connects for BASIC, grace included', async () => {
    const fixture = createFreePlanApp();
    const { app, fake, postPeer } = fixture;
    await savePostProxyRow(fixture, 'grace', 'TIKTOK', 'grace-tiktok');
    for (const userId of ['free', 'grace']) {
      for (const platform of ['INSTAGRAM_REELS', 'FACEBOOK_REELS']) {
        const refused = await as(userId)(request(app).post(`/social-connections/${platform}/connect`)).send({});
        expect(refused.status).toBe(403);
        expect(refused.body).toEqual({
          status: 'error', code: 'PLAN_PLATFORM_NOT_INCLUDED', message: 'This platform needs a paid plan'
        });
      }
    }
    expect(postPeer.client.createConnectUrl).not.toHaveBeenCalled();
    expect(fake.calls).not.toContain('initializeConnection');
    const paid = await as('paid', 'PRO')(request(app).post('/social-connections/INSTAGRAM_REELS/connect')).send({});
    expect(paid.status).toBe(200);
  });

  it('marks Instagram and Facebook planLocked for BASIC in every list', async () => {
    const { app } = createFreePlanApp({ SOCIAL_MULTI_ACCOUNT_ENABLED: 'true' });
    const free = await listConnections(app, 'free');
    for (const statuses of [free.connections, ...free.accountSets.map((set) => set.connections)]) {
      expect(statusOf(statuses, 'INSTAGRAM_REELS')).toMatchObject({ planLocked: true });
      expect(statusOf(statuses, 'FACEBOOK_REELS')).toMatchObject({ planLocked: true });
      expect(statusOf(statuses, 'TIKTOK')).not.toHaveProperty('planLocked');
      expect(statusOf(statuses, 'YOUTUBE_SHORTS')).not.toHaveProperty('planLocked');
    }
    const paid = await listConnections(app, 'paid', 'BUSINESS');
    expect(JSON.stringify(paid)).not.toContain('planLocked');
    // Every answer that carries the list uses the same payload.
    const refreshed = await as('free')(request(app).post('/social-connections/refresh')).send({}).expect(200);
    expect(statusOf(refreshed.body.connections, 'INSTAGRAM_REELS')).toMatchObject({ planLocked: true });
  });

  it('reads rows of the other provider as reconnect needed because the plan changed', async () => {
    const fixture = createFreePlanApp();
    const { app } = fixture;
    // A free member's own PostPeer row can post.
    await savePostPeerRow(fixture, 'free', 'TIKTOK', 'postpeer-free-tiktok');
    const free = await listConnections(app, 'free');
    expect(statusOf(free.connections, 'TIKTOK')).toMatchObject({ connected: true });
    expect(statusOf(free.connections, 'TIKTOK')).not.toHaveProperty('reconnectRequired');
    expect(statusOf(free.connections, 'TIKTOK')).not.toHaveProperty('reconnectReason');
    // PostPeer's TikTok posts with the creator's own choices (PostPeer shape).
    expect(statusOf(free.connections, 'TIKTOK')).not.toHaveProperty('directPostPublicOnly');

    // After an upgrade the same row needs a reconnect, with the reason.
    const upgraded = await listConnections(app, 'free', 'PRO');
    for (const statuses of [upgraded.connections, upgraded.accountSets[0]!.connections]) {
      expect(statusOf(statuses, 'TIKTOK')).toMatchObject({
        connected: true, reconnectRequired: true, reconnectReason: 'plan_changed'
      });
      expect(statusOf(statuses, 'YOUTUBE_SHORTS')).not.toHaveProperty('reconnectReason');
    }

    // A BASIC member in the grace keeps PostProxy, so the PostPeer row is the odd one.
    await savePostProxyRow(fixture, 'grace', 'TIKTOK', 'grace-tiktok');
    await savePostPeerRow(fixture, 'grace', 'YOUTUBE_SHORTS', 'postpeer-grace-youtube');
    const grace = await listConnections(app, 'grace');
    expect(statusOf(grace.connections, 'TIKTOK')).not.toHaveProperty('reconnectRequired');
    expect(statusOf(grace.connections, 'YOUTUBE_SHORTS'))
      .toMatchObject({ reconnectRequired: true, reconnectReason: 'plan_changed' });
  });

  it('completes a PostPeer connect for BASIC and replaces it with PostProxy after an upgrade', async () => {
    const fixture = createFreePlanApp();
    const { app, fake, postPeer, socialConnectionStore } = fixture;
    const started = await as('seller')(request(app).post('/social-connections/TIKTOK/connect')).send({}).expect(200);
    postPeer.listed.push({ id: 'postpeer-int-1', platform: 'TIKTOK', platformUserId: 'tt-seller', displayName: '@seller' });
    const completed = await as('seller')(request(app).post('/social-connections/refresh'))
      .send({ nonce: started.body.nonce }).expect(200);
    expect(completed.body.connectAttemptConsumed).toBe(true);
    expect(statusOf(completed.body.connections, 'TIKTOK')).toMatchObject({ connected: true, displayName: '@seller' });
    expect((await socialConnectionStore.listConnections({ userId: 'seller' }))[0]).toMatchObject({
      postPeerAccountId: 'postpeer-int-1', externalAccountId: 'tt-seller'
    });
    expect((await socialConnectionStore.listConnections({ userId: 'seller' }))[0]).not.toHaveProperty('provider');

    // The member buys a plan and connects the same account through PostProxy.
    const again = await as('seller', 'PRO')(request(app).post('/social-connections/TIKTOK/connect')).send({}).expect(200);
    const group = (await socialConnectionStore.listPostProxyGroups!('seller'))[0]!;
    fake.simulateConnection({ groupId: group.groupId, platform: 'tiktok', platformId: 'tt-seller', name: '@seller' });
    const moved = await as('seller', 'PRO')(request(app).post('/social-connections/refresh'))
      .send({ nonce: again.body.nonce }).expect(200);
    expect(moved.body.connectAttemptConsumed).toBe(true);
    expect(statusOf(moved.body.connections, 'TIKTOK')).toMatchObject({ connected: true });
    expect(statusOf(moved.body.connections, 'TIKTOK')).not.toHaveProperty('reconnectRequired');
    const rows = await socialConnectionStore.listConnections({ userId: 'seller' });
    expect(rows).toHaveLength(1);
    expect(rows[0]).toMatchObject({ provider: 'POSTPROXY', externalAccountId: 'tt-seller' });
    // The PostPeer account is left in place at PostPeer (revoke risk).
    expect(postPeer.client.disconnectIntegration).not.toHaveBeenCalled();
  });

  // 2026-12-10: the app lost the nonce (Android stopped it during sign-in).
  it('completes a lost connect without the nonce through the provider that issued it', async () => {
    const fixture = createFreePlanApp();
    const { app, fake, postPeer, socialConnectionStore } = fixture;
    await as('free')(request(app).post('/social-connections/TIKTOK/connect')).send({}).expect(200);
    postPeer.listed.push({ id: 'postpeer-int-free', platform: 'TIKTOK', platformUserId: 'tt-free', displayName: '@free' });
    const free = await as('free')(request(app).post('/social-connections/refresh')).send({}).expect(200);
    expect(free.body).not.toHaveProperty('connectAttemptConsumed');
    expect(statusOf(free.body.connections, 'TIKTOK')).toMatchObject({ connected: true, displayName: '@free' });
    expect((await socialConnectionStore.listConnections({ userId: 'free' }))[0]).not.toHaveProperty('provider');

    await as('paid', 'PRO')(request(app).post('/social-connections/YOUTUBE_SHORTS/connect')).send({}).expect(200);
    const group = (await socialConnectionStore.listPostProxyGroups!('paid'))[0]!;
    fake.simulateConnection({ groupId: group.groupId, platform: 'youtube', platformId: 'yt-paid', name: 'Paid Shop' });
    const paid = await as('paid', 'PRO')(request(app).post('/social-connections/refresh')).send({}).expect(200);
    expect(paid.body).not.toHaveProperty('connectAttemptConsumed');
    expect(statusOf(paid.body.connections, 'YOUTUBE_SHORTS')).toMatchObject({ connected: true });
    expect((await socialConnectionStore.listConnections({ userId: 'paid' }))[0])
      .toMatchObject({ provider: 'POSTPROXY', externalAccountId: 'yt-paid' });
  });

  it('sends BASIC posts to the due-post loop and paid posts to PostProxy in one poll', async () => {
    const fixture = createFreePlanApp();
    const { app, fake, postStore, scheduler, published, platformPublishStore } = fixture;
    await savePostPeerRow(fixture, 'free', 'TIKTOK', 'postpeer-free-tiktok');
    const paidProfile = await savePostProxyRow(fixture, 'paid', 'TIKTOK', 'paid-tiktok');

    const freePost = await createPost(app, 'free', ['TIKTOK']);
    expect(freePost.status).toBe(201);
    // PostProxy's rules apply to the paid member only: the old Direct Post
    // default is refused there, while PostPeer took it for the free member.
    expect((await createPost(app, 'paid', ['TIKTOK'], 'PRO')).body.code).toBe('TIKTOK_DIRECT_POST_DISABLED');
    const paidPost = await createPost(app, 'paid', ['TIKTOK'], 'PRO', inboxDraft);
    expect(paidPost.status).toBe(201);
    expect((await postStore.findOwned({ postId: freePost.body.post.id, userId: 'free' }))?.publishProvider).toBeUndefined();
    expect((await postStore.findOwned({ postId: paidPost.body.post.id, userId: 'paid' }))?.publishProvider).toBe('POSTPROXY');
    expect(await platformPublishStore.provider!.listForPost(freePost.body.post.id)).toEqual([]);

    // The PostProxy work alone never fails the PostPeer post (no legacy fail).
    await (app.locals.postProxyPublishing as PostProxyPublishing).runOnce();
    expect((await postStore.findOwned({ postId: freePost.body.post.id, userId: 'free' }))?.status).toBe('QUEUED');
    expect(published).toEqual([]);

    await scheduler.runOnce();
    // The free post went out through the in-process (PostPeer) publisher.
    expect(published).toEqual([{ platform: 'TIKTOK', accountId: 'postpeer-free-tiktok', postId: freePost.body.post.id }]);
    expect((await postStore.findOwned({ postId: freePost.body.post.id, userId: 'free' }))?.status).toBe('PUBLISHED');
    // The paid post was handed to PostProxy by its outbox (once).
    expect(fake.calls.filter((call) => call === 'createPost')).toHaveLength(1);
    const rows = await platformPublishStore.provider!.listForPost(paidPost.body.post.id);
    expect(rows).toEqual([expect.objectContaining({ platform: 'TIKTOK', providerPostId: expect.any(String) })]);
    expect(fake.readPostInput(rows[0]!.providerPostId!)).toBeDefined();
    expect(paidProfile).toMatch(/^prof_/);
  });

  // A PostPeer publish may poll for minutes; a paid member's post must not
  // wait for the free members' posts due in the same poll.
  it('hands a paid post to PostProxy while a free member\'s publish is still running', async () => {
    const fixture = createFreePlanApp();
    const { app, fake, postStore, scheduler, published, platformPublisher } = fixture;
    await savePostPeerRow(fixture, 'free', 'TIKTOK', 'postpeer-free-tiktok');
    await savePostProxyRow(fixture, 'paid', 'TIKTOK', 'paid-tiktok');
    let releasePostPeer!: () => void;
    const postPeerHeld = new Promise<void>((resolve) => { releasePostPeer = resolve; });
    const publish = vi.mocked(platformPublisher.publish);
    const publishNormally = publish.getMockImplementation()!;
    publish.mockImplementationOnce(async (input) => {
      await postPeerHeld;
      return publishNormally(input);
    });
    const freePost = await createPost(app, 'free', ['TIKTOK']);
    const paidPost = await createPost(app, 'paid', ['TIKTOK'], 'PRO', inboxDraft);
    expect([freePost.status, paidPost.status]).toEqual([201, 201]);

    const run = scheduler.runOnce();
    await vi.waitFor(() => { expect(publish).toHaveBeenCalledOnce(); });
    // The free publish is still running, and the paid post is already with PostProxy.
    await vi.waitFor(() => { expect(fake.calls).toContain('createPost'); });
    expect(published).toEqual([]);
    expect((await postStore.findOwned({ postId: freePost.body.post.id, userId: 'free' }))?.status).toBe('PUBLISHING');

    releasePostPeer();
    await run;
    expect((await postStore.findOwned({ postId: freePost.body.post.id, userId: 'free' }))?.status).toBe('PUBLISHED');
    expect(fake.calls.filter((call) => call === 'createPost')).toHaveLength(1);
  });

  it('refuses Instagram and Facebook posts for BASIC without creating anything', async () => {
    const fixture = createFreePlanApp();
    const { app, postStore } = fixture;
    await savePostPeerRow(fixture, 'free', 'TIKTOK', 'postpeer-free-tiktok');
    for (const platforms of [['INSTAGRAM_REELS'], ['TIKTOK', 'FACEBOOK_REELS']]) {
      const refused = await createPost(app, 'free', platforms);
      expect(refused.status).toBe(403);
      expect(refused.body).toEqual({ status: 'error', code: 'PLAN_PLATFORM_NOT_INCLUDED', message: 'This platform needs a paid plan' });
    }
    // The pre-check before a clip set answers the same.
    const check = await as('free')(request(app).post('/posts/daily-limit-check'))
      .send({ posts: [{ platforms: ['TIKTOK'] }, { platforms: ['INSTAGRAM_REELS'] }] });
    expect(check.status).toBe(403);
    expect(check.body.code).toBe('PLAN_PLATFORM_NOT_INCLUDED');
    expect(await postStore.list({ userId: 'free' })).toEqual([]);
    const billing = await as('free')(request(app).get('/billing/subscription')).expect(200);
    expect(billing.body.subscription.usedPostsThisMonth).toBe(0);
    expect(billing.body.subscription.freePlanPlatforms).toEqual(['TIKTOK', 'YOUTUBE_SHORTS']);
  });

  it('refuses a post to a row of the other provider with reconnect required, mixed sets included', async () => {
    const fixture = createFreePlanApp();
    const { app, postStore } = fixture;
    await savePostProxyRow(fixture, 'paid', 'TIKTOK', 'paid-tiktok');
    await savePostPeerRow(fixture, 'paid', 'YOUTUBE_SHORTS', 'postpeer-paid-youtube');
    const mixed = await createPost(app, 'paid', ['TIKTOK', 'YOUTUBE_SHORTS'], 'PRO', {
      ...inboxDraft,
      YOUTUBE_SHORTS: { title: 'Launch day', visibility: 'public', madeForKids: false, containsSyntheticMedia: false }
    });
    expect(mixed.status).toBe(409);
    expect(mixed.body.code).toBe('SOCIAL_ACCOUNT_RECONNECT_REQUIRED');
    expect((await createPost(app, 'paid', ['TIKTOK'], 'PRO', inboxDraft)).status).toBe(201);

    // A free member never posts with a PostProxy row: it makes them a grace
    // member, so it is the PostPeer row that is refused.
    await savePostProxyRow(fixture, 'grace', 'TIKTOK', 'grace-tiktok');
    await savePostPeerRow(fixture, 'grace', 'YOUTUBE_SHORTS', 'postpeer-grace-youtube');
    expect((await createPost(app, 'grace', ['YOUTUBE_SHORTS'])).body.code).toBe('SOCIAL_ACCOUNT_RECONNECT_REQUIRED');
    expect((await postStore.list({ userId: 'paid' }))).toHaveLength(1);
  });

  it('answers TikTok publishing options and readiness by the member provider', async () => {
    const fixture = createFreePlanApp({ TIKTOK_DIRECT_POST_ENABLED: 'true' }, {
      integrations: [{ id: 'postpeer-free-tiktok', platform: 'TIKTOK', platformUserId: 'postpeer-free-tiktok-ext', canPublish: true }]
    });
    const { app, postPeerTikTokClient, postPeer } = fixture;
    await savePostPeerRow(fixture, 'free', 'TIKTOK', 'postpeer-free-tiktok');
    await fixture.socialConnectionStore.setProfileId({ userId: 'free', profileId: 'postpeer-profile-free' });
    await savePostProxyRow(fixture, 'paid', 'TIKTOK', 'paid-tiktok');

    const freeOptions = await as('free')(request(app).get('/social-connections/TIKTOK/publishing-options')).expect(200);
    expect(freeOptions.body.creatorInfo).toMatchObject({ creatorUsername: 'seller' });
    expect(postPeerTikTokClient.getCreatorInfo).toHaveBeenCalledExactlyOnceWith({ accountId: 'postpeer-free-tiktok' });

    const paidOptions = await as('paid', 'PRO')(request(app).get('/social-connections/TIKTOK/publishing-options')).expect(200);
    expect(paidOptions.body.creatorInfo.privacyLevelOptions).toEqual(['PUBLIC_TO_EVERYONE']);
    expect(postPeerTikTokClient.getCreatorInfo).toHaveBeenCalledOnce();

    // After an upgrade the PostPeer row needs a reconnect first.
    const upgraded = await as('free', 'PRO')(request(app).get('/social-connections/TIKTOK/publishing-options'));
    expect(upgraded.status).toBe(409);
    expect(upgraded.body.code).toBe('SOCIAL_ACCOUNT_RECONNECT_REQUIRED');

    const freeReadiness = await as('free')(request(app).get('/social-connections/publishing-readiness')).expect(200);
    expect(statusOf(freeReadiness.body.connections, 'TIKTOK')).toMatchObject({ state: 'ready' });
    expect(postPeer.client.listIntegrations).toHaveBeenCalledWith({ profileId: 'postpeer-profile-free', publishingReadiness: true });
    const upgradedReadiness = await as('free', 'PRO')(request(app).get('/social-connections/publishing-readiness')).expect(200);
    expect(statusOf(upgradedReadiness.body.connections, 'TIKTOK'))
      .toMatchObject({ state: 'reconnect_required', reasonCode: 'PROVIDER_RECONNECT_REQUIRED' });
    const paidReadiness = await as('paid', 'PRO')(request(app).get('/social-connections/publishing-readiness')).expect(200);
    expect(statusOf(paidReadiness.body.connections, 'TIKTOK')).toMatchObject({ state: 'ready' });
  });

  it('disconnects a free member\'s PostPeer row only after PostPeer removed it', async () => {
    const fixture = createFreePlanApp();
    const { app, postPeer, socialConnectionStore } = fixture;
    await savePostPeerRow(fixture, 'free', 'TIKTOK', 'postpeer-free-tiktok');
    postPeer.client.disconnectIntegration.mockRejectedValueOnce(new PostPeerConnectProviderError());
    const failed = await as('free')(request(app).delete('/social-connections/TIKTOK'));
    expect(failed.status).toBe(502);
    expect(failed.body.code).toBe('SOCIAL_CONNECTION_FAILED');
    expect(await socialConnectionStore.listConnections({ userId: 'free' })).toHaveLength(1);
    await as('free')(request(app).delete('/social-connections/TIKTOK')).expect(200);
    expect(postPeer.client.disconnectIntegration).toHaveBeenLastCalledWith({ integrationId: 'postpeer-free-tiktok' });
    expect(await socialConnectionStore.listConnections({ userId: 'free' })).toEqual([]);

    // A paid member's old PostPeer row goes even when PostPeer fails (best effort, as today).
    await savePostPeerRow(fixture, 'paid', 'TIKTOK', 'postpeer-paid-tiktok');
    postPeer.client.disconnectIntegration.mockRejectedValueOnce(new PostPeerConnectProviderError());
    await as('paid', 'PRO')(request(app).delete('/social-connections/TIKTOK')).expect(200);
    expect(await socialConnectionStore.listConnections({ userId: 'paid' })).toEqual([]);
  });

  it('runs group cleanup over every set and logs the free plan publisher', () => {
    const { app } = createFreePlanApp({ SOCIAL_GROUP_CLEANUP: 'on' });
    expect((app.locals.postProxyGroupCleanupSweeper as PostProxyGroupCleanupSweeper).scope).toBe('every_set');
    for (const [env, expected] of [
      [freePlanEnv, 'Free plan publisher: postpeer'],
      [postProxyEnv, 'Free plan publisher: off']
    ] as const) {
      const log = vi.fn();
      logFreePlanPublisherStartupConfiguration({ config: readServerConfig(env), log });
      expect(log).toHaveBeenCalledExactlyOnceWith(expected);
    }
    // Other publishers print nothing.
    const log = vi.fn();
    logFreePlanPublisherStartupConfiguration({
      config: readServerConfig({ SOCIAL_PUBLISHER: 'postpeer', POSTPEER_API_KEY: 'postpeer-test-key' }), log
    });
    expect(log).not.toHaveBeenCalled();
  });
});

describe('account deletion with the free plan on PostPeer', () => {
  it('cleans the member at both providers', async () => {
    const fixture = createFreePlanApp({}, {
      integrations: [{ id: 'postpeer-old-youtube', platform: 'YOUTUBE_SHORTS', platformUserId: 'yt-old' }]
    });
    const { app, fake, postPeer, socialConnectionStore } = fixture;
    await socialConnectionStore.setProfileId({ userId: 'leaver', profileId: 'postpeer-profile-leaver' });
    await savePostPeerRow(fixture, 'leaver', 'YOUTUBE_SHORTS', 'postpeer-old-youtube');
    await savePostProxyRow(fixture, 'leaver', 'TIKTOK', 'leaver-tiktok');
    const groupId = (await socialConnectionStore.listPostProxyGroups!('leaver'))[0]!.groupId;

    await as('leaver', 'PRO')(request(app).delete('/account')).expect(200);
    await expect(fake.getProfileGroup(groupId)).rejects.toMatchObject({ kind: 'not_found' });
    expect(postPeer.client.disconnectIntegration).toHaveBeenCalledWith({ integrationId: 'postpeer-old-youtube' });
    expect(postPeer.client.deleteProfile).toHaveBeenCalledWith({ profileId: 'postpeer-profile-leaver' });
    await expect(socialConnectionStore.listConnections({ userId: 'leaver' })).resolves.toEqual([]);
  });

  it('requires PostPeer cleanup, since PostPeer holds live member accounts', async () => {
    const socialConnectionStore = createInMemorySocialConnectionStore();
    await socialConnectionStore.setProfileId({ userId: 'free', profileId: 'postpeer-profile-free' });
    const app = createApp({
      config: readServerConfig(freePlanEnv), postProxyClient: createFakePostProxyClient(), socialConnectionStore,
      postPeerConnectClient: { ...createPostPeerConnect().client, supportsIntegrationCleanup: false },
      videoStorage: videoStorage()
    });
    const response = await as('free')(request(app).get('/account/deletion-readiness'));
    expect(response.status).toBe(503);
    expect(response.body.code).toBe('ACCOUNT_SOCIAL_CLEANUP_UNAVAILABLE');
  });
});
