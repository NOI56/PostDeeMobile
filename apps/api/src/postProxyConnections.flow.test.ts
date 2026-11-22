import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from './app.js';
import { readServerConfig, type ServerConfig } from './config/env.js';
import { createFakePostProxyClient } from './modules/postProxy/fakePostProxyClient.js';
import { PostProxyApiError } from './modules/postProxy/postProxyClient.js';
import type { PostPeerConnectClient } from './modules/socialConnections/postPeerConnectClient.js';
import { createInMemorySocialConnectionStore } from './modules/socialConnections/socialConnectionStore.js';
import type { VideoStorage } from './modules/storage/videoStorage.js';
import { createPlatformPublisherFromConfig } from './workers/platformPublisherFactory.js';
import { logSocialPublishingStartupConfiguration } from './startupDiagnostics.js';

// App wiring for SOCIAL_PUBLISHER=postproxy connections and PostProxy cleanup
// on account deletion. Posting through PostProxy: postProxyPublishing.flow.test.ts.
const postProxyEnv = {
  SOCIAL_PUBLISHER: 'postproxy',
  POSTPROXY_API_KEY: 'postproxy-test-key',
  PUBLIC_API_BASE_URL: 'https://api.postdee.test'
};

const videoStorage = (): VideoStorage => ({
  supportsOwnerCleanup: true,
  createUpload: vi.fn(),
  createDownloadAccess: vi.fn(),
  deleteVideo: vi.fn(async () => undefined),
  deleteAllVideosForOwner: vi.fn(async () => undefined)
});

const createPostProxyApp = (env: Record<string, string> = {}, overrides: Partial<Parameters<typeof createApp>[0]> = {}) => {
  const fake = createFakePostProxyClient();
  const socialConnectionStore = createInMemorySocialConnectionStore();
  const app = createApp({
    config: readServerConfig({ ...postProxyEnv, ...env }),
    postProxyClient: fake,
    socialConnectionStore,
    videoStorage: videoStorage(),
    ...overrides
  });
  return { app, fake, socialConnectionStore };
};

describe('SOCIAL_PUBLISHER=postproxy app wiring', () => {
  it('connects through PostProxy and accepts posts only for PostProxy accounts', async () => {
    const { app, fake } = createPostProxyApp({ TIKTOK_DIRECT_POST_ENABLED: 'true' });
    const connect = await request(app).post('/social-connections/TIKTOK/connect')
      .set('x-postdee-user-id', 'seller').send({ returnTarget: 'android-staging' }).expect(200);
    expect(connect.body.connectUrl).toBe('https://app.postproxy.dev/connect/grp_1/tiktok');
    const redirectUrl = new URL(fake.connectionRequests[0]!.redirectUrl);
    expect(redirectUrl.origin + redirectUrl.pathname).toBe('https://api.postdee.test/social-connections/postproxy/return');

    // The return route is public and sends the Android browser back to the app.
    const returned = await request(app).get(`/social-connections/postproxy/return${redirectUrl.search}&id=prof_1`);
    expect(returned.status).toBe(302);
    expect(returned.headers.location).toBe('postdee-staging://social-connect/return');

    // Direct Post stays off and its options are unavailable.
    const connections = await request(app).get('/social-connections').set('x-postdee-user-id', 'seller').expect(200);
    expect(connections.body.connections.find((status: { platform: string }) => status.platform === 'TIKTOK'))
      .toMatchObject({ directPostEnabled: false });
    expect((await request(app).get('/social-connections/TIKTOK/publishing-options').set('x-postdee-user-id', 'seller')).body.code)
      .toBe('TIKTOK_PUBLISHING_OPTIONS_UNAVAILABLE');

    // Posting is on; a post needs a connected PostProxy account.
    expect((await request(app).get('/publishing/readiness').set('x-postdee-user-id', 'seller')).body)
      .toMatchObject({ status: 'ok', acceptingPosts: true });
    const post = await request(app).post('/posts').set('x-postdee-user-id', 'seller').send({
      caption: 'hello', videoS3Key: 'uploads/seller/clip/video.mp4', platforms: ['YOUTUBE_SHORTS'], subscriptionPlan: 'PRO'
    });
    expect(post.status).toBe(409);
    expect(post.body.code).toBe('PLATFORM_TARGET_UNAVAILABLE');
  });

  it('does not register the PostProxy routes in other modes', async () => {
    const app = createApp({ postProxyClient: createFakePostProxyClient() });
    expect((await request(app).get('/social-connections/postproxy/return?attempt=x')).status).toBe(404);
    expect((await request(app).post('/social-connections/FACEBOOK/page').send({})).status).toBe(404);
  });

  it('builds the group cleanup only in postproxy mode with SOCIAL_GROUP_CLEANUP dry_run or on', () => {
    expect(createPostProxyApp().app.locals.postProxyGroupCleanupSweeper).toBeUndefined();
    expect(createPostProxyApp({ SOCIAL_GROUP_CLEANUP: 'off' }).app.locals.postProxyGroupCleanupSweeper).toBeUndefined();
    expect(createPostProxyApp({ SOCIAL_GROUP_CLEANUP: 'dry_run' }).app.locals.postProxyGroupCleanupSweeper).toBeDefined();
    expect(createPostProxyApp({ SOCIAL_GROUP_CLEANUP: 'on' }).app.locals.postProxyGroupCleanupSweeper).toBeDefined();
    // PostPeer (and every other publisher) never runs it, even with a key.
    for (const env of [
      { SOCIAL_PUBLISHER: 'postpeer', POSTPEER_API_KEY: 'postpeer-test-key', SOCIAL_GROUP_CLEANUP: 'on' },
      { SOCIAL_GROUP_CLEANUP: 'on' }
    ]) {
      const app = createApp({
        config: readServerConfig({ POSTPROXY_API_KEY: 'postproxy-test-key', ...env }),
        postProxyClient: createFakePostProxyClient(),
        socialConnectionStore: createInMemorySocialConnectionStore(),
        videoStorage: videoStorage()
      });
      expect(app.locals.postProxyGroupCleanupSweeper).toBeUndefined();
    }
  });

  it('refuses to start postproxy mode without the key or the public API origin', () => {
    const config: ServerConfig = { ...readServerConfig(postProxyEnv), publicApiBaseUrl: undefined };
    expect(() => createApp({ config, postProxyClient: createFakePostProxyClient() }))
      .toThrow('SOCIAL_PUBLISHER=postproxy requires POSTPROXY_API_KEY and PUBLIC_API_BASE_URL');
  });

  it('never publishes through the in-process publisher and reports publishing as enabled at startup', async () => {
    const config = readServerConfig(postProxyEnv);
    const publisher = createPlatformPublisherFromConfig({ config });
    await expect(publisher.publish({
      postId: 'post-1', userId: 'seller', platform: 'TIKTOK', caption: 'x', videoS3Key: 'uploads/seller/a/v.mp4'
    } as Parameters<typeof publisher.publish>[0])).rejects.toThrow();
    const log = vi.fn();
    logSocialPublishingStartupConfiguration({ config, log });
    expect(log).toHaveBeenCalledWith(
      'Social publishing startup: mode=enabled; publisher=postproxy; emptyBacklogGuard=not-enforced'
    );
  });
});

describe('account deletion with PostProxy groups', () => {
  const groupsFor = async (fake: ReturnType<typeof createFakePostProxyClient>, store: ReturnType<typeof createInMemorySocialConnectionStore>, userId: string) => {
    const first = await fake.createProfileGroup({ name: 'set 1', idempotencyKey: `${userId}-1` });
    const second = await fake.createProfileGroup({ name: 'set 2', idempotencyKey: `${userId}-2` });
    await store.savePostProxyGroup!({ userId, setNumber: 1, groupId: first.id });
    await store.savePostProxyGroup!({ userId, setNumber: 2, groupId: second.id });
    const profile = fake.simulateConnection({ groupId: first.id, platform: 'tiktok', platformId: 'tt-1' });
    await store.upsert({ userId, platform: 'TIKTOK', provider: 'POSTPROXY', postPeerAccountId: profile.id, externalAccountId: 'tt-1' });
    return { first, second, profile };
  };

  it('deletes every group of the member at PostProxy before local rows', async () => {
    const { app, fake, socialConnectionStore } = createPostProxyApp();
    const { first, second, profile } = await groupsFor(fake, socialConnectionStore, 'leaver');
    // A group PostProxy already removed is fine.
    await fake.deleteProfileGroup(second.id);
    await request(app).delete('/account').set('x-postdee-user-id', 'leaver').expect(200);
    await expect(fake.getProfileGroup(first.id)).rejects.toMatchObject({ kind: 'not_found' });
    await expect(fake.getProfile(profile.id)).rejects.toMatchObject({ kind: 'not_found' });
    expect(fake.calls.filter((call) => call === 'deleteProfileGroup')).toHaveLength(3);
    await expect(socialConnectionStore.listPostProxyGroups!('leaver')).resolves.toEqual([]);
    await expect(socialConnectionStore.listConnections({ userId: 'leaver' })).resolves.toEqual([]);
  });

  it('keeps local data when a group cannot be deleted, so deletion can be retried', async () => {
    const { app, fake, socialConnectionStore } = createPostProxyApp();
    await groupsFor(fake, socialConnectionStore, 'retry');
    fake.failNext(new PostProxyApiError({ operation: 'deleteProfileGroup', status: 503, kind: 'unavailable' }));
    const response = await request(app).delete('/account').set('x-postdee-user-id', 'retry');
    expect(response.status).toBe(503);
    expect(response.body.code).toBe('ACCOUNT_SOCIAL_CLEANUP_FAILED');
    await expect(socialConnectionStore.listPostProxyGroups!('retry')).resolves.toHaveLength(2);
    await expect(socialConnectionStore.listConnections({ userId: 'retry' })).resolves.toHaveLength(1);
    await request(app).delete('/account').set('x-postdee-user-id', 'retry').expect(200);
    await expect(socialConnectionStore.listPostProxyGroups!('retry')).resolves.toEqual([]);
  });

  it('skips PostPeer cleanup without a PostPeer key in postproxy mode', async () => {
    const listIntegrations = vi.fn(async () => []);
    const postPeerConnectClient: PostPeerConnectClient = {
      supportsIntegrationCleanup: false,
      createProfile: vi.fn(),
      createConnectUrl: vi.fn(),
      listIntegrations,
      disconnectIntegration: vi.fn()
    };
    const { app, socialConnectionStore } = createPostProxyApp({}, { postPeerConnectClient });
    await socialConnectionStore.setProfileId({ userId: 'legacy', profileId: 'postpeer-profile' });
    await request(app).get('/account/deletion-readiness').set('x-postdee-user-id', 'legacy').expect(200);
    await request(app).delete('/account').set('x-postdee-user-id', 'legacy').expect(200);
    expect(listIntegrations).not.toHaveBeenCalled();
    await expect(socialConnectionStore.getProfileId('legacy')).resolves.toBeUndefined();
  });

  it('still requires PostPeer cleanup outside postproxy mode', async () => {
    const socialConnectionStore = createInMemorySocialConnectionStore();
    await socialConnectionStore.setProfileId({ userId: 'legacy', profileId: 'postpeer-profile' });
    const app = createApp({ socialConnectionStore, videoStorage: videoStorage() });
    const response = await request(app).get('/account/deletion-readiness').set('x-postdee-user-id', 'legacy');
    expect(response.status).toBe(503);
    expect(response.body.code).toBe('ACCOUNT_SOCIAL_CLEANUP_UNAVAILABLE');
  });

  it('is unavailable when groups exist but no PostProxy client is configured, and cleans up after a rollback when one is', async () => {
    const socialConnectionStore = createInMemorySocialConnectionStore();
    await socialConnectionStore.savePostProxyGroup!({ userId: 'rolled-back', setNumber: 1, groupId: 'grp_1' });
    const withoutClient = createApp({ socialConnectionStore, videoStorage: videoStorage() });
    const unavailable = await request(withoutClient).delete('/account').set('x-postdee-user-id', 'rolled-back');
    expect(unavailable.status).toBe(503);
    expect(unavailable.body.code).toBe('ACCOUNT_SOCIAL_CLEANUP_UNAVAILABLE');

    // SOCIAL_PUBLISHER is not postproxy, but a client exists (key kept).
    const fake = createFakePostProxyClient();
    await fake.createProfileGroup({ name: 'set 1', idempotencyKey: 'rolled-back' });
    const withClient = createApp({ socialConnectionStore, videoStorage: videoStorage(), postProxyClient: fake });
    await request(withClient).delete('/account').set('x-postdee-user-id', 'rolled-back').expect(200);
    await expect(fake.getProfileGroup('grp_1')).rejects.toMatchObject({ kind: 'not_found' });
  });
});
