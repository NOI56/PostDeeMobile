import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import { createUserStore, type UserStore } from '../users/userStore.js';
import { registerSocialConnectionRoutes } from './socialConnectionRoutes.js';
import {
  PostPeerProfileOwnershipConflictError,
  createInMemorySocialConnectionStore
} from './socialConnectionStore.js';
import {
  PostPeerConnectProviderError,
  PostPeerConnectUnavailableError,
  type PostPeerConnectClient
} from './postPeerConnectClient.js';

const createFakeConnectClient = (
  overrides: Partial<PostPeerConnectClient> = {}
): PostPeerConnectClient => ({
  supportsIntegrationCleanup: true,
  createProfile: vi.fn(async () => ({ profileId: 'profile-1' })),
  createConnectUrl: vi.fn(async () => ({
    connectUrl: 'https://postpeer.test/connect/tiktok'
  })),
  listIntegrations: vi.fn(async () => []),
  disconnectIntegration: vi.fn(async () => undefined),
  ...overrides
});

const createTestApp = ({
  userId = 'seller-social',
  connectClient = createFakeConnectClient(),
  store = createInMemorySocialConnectionStore({
    now: () => '2026-06-26T09:00:00.000Z'
  }),
  userStore = createUserStore(),
  tikTokDirectPostEnabled = undefined as boolean | undefined
}: {
  userId?: string;
  connectClient?: PostPeerConnectClient;
  store?: ReturnType<typeof createInMemorySocialConnectionStore>;
  userStore?: UserStore;
  tikTokDirectPostEnabled?: boolean;
} = {}) => {
  const app = express();
  app.use(express.json());
  const router = express.Router();

  registerSocialConnectionRoutes(
    router,
    (_request, response, next) => {
      response.locals.authUser = { id: userId, provider: 'mock' };
      next();
    },
    { store, connectClient, userStore, tikTokDirectPostEnabled }
  );

  app.use(router);

  return { app, store, connectClient, userStore };
};

describe('social connection routes', () => {
  it('registers owner-scoped TikTok publishing options without creating a profile', async () => {
    const store = createInMemorySocialConnectionStore();
    await store.upsert({ userId: 'creator-owner', platform: 'TIKTOK', postPeerAccountId: 'owned-provider-account' });
    const getCreatorInfo = vi.fn(async () => ({
      creatorAvatarUrl: 'https://cdn.tiktok.test/avatar.jpg', creatorUsername: 'seller', creatorNickname: 'Seller',
      privacyLevelOptions: ['SELF_ONLY' as const], commentDisabled: false, duetDisabled: true,
      stitchDisabled: false, maxVideoPostDurationSec: 3600
    }));
    const app = createApp({
      config: readServerConfig({ TIKTOK_DIRECT_POST_ENABLED: 'true' }),
      socialConnectionStore: store, postPeerTikTokClient: { getCreatorInfo }
    });
    const response = await request(app).get('/social-connections/TIKTOK/publishing-options')
      .set('x-postdee-user-id', 'creator-owner').expect(200);
    expect(response.body.connectionId).toEqual(expect.any(String));
    expect(response.body.creatorInfo.creatorUsername).toBe('seller');
    expect(response.headers['cache-control']).toBe('private, no-store');
    expect(getCreatorInfo).toHaveBeenCalledExactlyOnceWith({ accountId: 'owned-provider-account' });
    expect(JSON.stringify(response.body)).not.toContain('owned-provider-account');
    expect(await store.getProfileId('creator-owner')).toBeUndefined();
  });
  it('is registered by createApp', async () => {
    const response = await request(createApp())
      .get('/social-connections')
      .set('x-postdee-user-id', 'seller-app')
      .expect(200);

    expect(response.body.connections).toEqual(
      expect.arrayContaining([{ platform: 'TIKTOK', connected: false, directPostEnabled: false, firstCommentEnabled: false }])
    );
  });

  it.each([true, false])('marks only the TIKTOK entry with directPostEnabled=%s', async (enabled) => {
    const { app, store } = createTestApp({ tikTokDirectPostEnabled: enabled });
    await store.upsert({ userId: 'seller-social', platform: 'YOUTUBE_SHORTS', postPeerAccountId: 'acct-youtube' });
    const response = await request(app).get('/social-connections').expect(200);
    const connections = response.body.connections as { platform: string; directPostEnabled?: boolean }[];
    expect(connections.find(({ platform }) => platform === 'TIKTOK')).toEqual({
      platform: 'TIKTOK', connected: false, directPostEnabled: enabled, firstCommentEnabled: false
    });
    for (const connection of connections.filter(({ platform }) => platform !== 'TIKTOK')) {
      expect(connection).not.toHaveProperty('directPostEnabled');
    }
  });

  it('defaults directPostEnabled to false when the option is missing', async () => {
    const { app } = createTestApp();
    const response = await request(app).get('/social-connections').expect(200);
    expect(response.body.connections.find(({ platform }: { platform: string }) => platform === 'TIKTOK'))
      .toMatchObject({ directPostEnabled: false });
  });

  it('keeps the PostPeer publisher answer for an account marked disconnected at PostProxy', async () => {
    const { app, store } = createTestApp();
    const saved = await store.upsert({
      userId: 'seller-social', platform: 'INSTAGRAM_REELS', provider: 'POSTPROXY', postPeerAccountId: 'prof_1',
      externalAccountId: 'ig-1'
    });
    await store.setProviderDisconnected!({
      userId: 'seller-social', connectionId: saved.id!, postPeerAccountId: 'prof_1', disconnectedAt: '2026-06-26T09:00:00.000Z'
    });

    const response = await request(app).get('/social-connections').expect(200);

    expect(JSON.stringify(response.body)).not.toMatch(/reconnectRequired|reconnectReason|providerDisconnectedAt/);
  });

  it('lists safe connection statuses for the authenticated user', async () => {
    const { app, store } = createTestApp();

    await store.upsert({
      userId: 'seller-social',
      platform: 'TIKTOK',
      postPeerAccountId: 'acct-tiktok-private',
      displayName: '@seller_one',
      externalAccountId: 'external-tiktok'
    });

    const response = await request(app).get('/social-connections').expect(200);

    expect(response.body.status).toBe('ok');
    expect(
      response.body.connections.find(
        (connection: { platform: string }) => connection.platform === 'TIKTOK'
      )
    ).toEqual({
      platform: 'TIKTOK',
      connected: true,
      connectionId: expect.any(String),
      connectionRevision: expect.stringMatching(/^[a-f0-9]{64}$/),
      displayName: '@seller_one',
      externalAccountId: 'external-tiktok',
      connectedAt: '2026-06-26T09:00:00.000Z',
      directPostEnabled: false,
      firstCommentEnabled: false
    });
    expect(response.body).toMatchObject({ accountSetLimit: 1, accountSetMax: 1, multiAccountEnabled: false });
    expect(response.body.accountSets).toEqual([expect.objectContaining({ setNumber: 1, primary: true, locked: false })]);
    expect(JSON.stringify(response.body)).not.toContain('acct-tiktok-private');
  });

  it('creates a PostPeer profile and returns the OAuth connect URL', async () => {
    const { app, store, connectClient, userStore } = createTestApp();

    const response = await request(app)
      .post('/social-connections/TIKTOK/connect')
      .expect(200);

    expect(connectClient.createProfile).toHaveBeenCalledTimes(1);
    expect(connectClient.createProfile).toHaveBeenCalledWith({
      userId: 'seller-social'
    });
    await expect(userStore.exists('seller-social')).resolves.toBe(true);
    await expect(store.getProfileId('seller-social')).resolves.toBe('profile-1');
    expect(connectClient.createConnectUrl).toHaveBeenCalledWith({
      platform: 'TIKTOK',
      profileId: 'profile-1'
    });
    expect(response.body).toEqual({
      status: 'ok',
      connectUrl: 'https://postpeer.test/connect/tiktok',
      nonce: expect.stringMatching(/^[A-Za-z0-9_-]{43}$/),
      expiresAt: expect.any(String)
    });
  });

  it.each([
    { returnTarget: 'android', redirectUri: 'postdee://social-connect/return' },
    {
      returnTarget: 'android-staging',
      redirectUri: 'postdee-staging://social-connect/return'
    },
    { returnTarget: 'ios', redirectUri: 'postdee://social-connect/return' },
    { returnTarget: 'ios-staging', redirectUri: 'postdee-staging://social-connect/return' }
  ])('maps $returnTarget to the fixed return URI for the authenticated profile', async ({ returnTarget, redirectUri }) => {
    const store = createInMemorySocialConnectionStore();
    await store.setProfileId({ userId: 'seller-social', profileId: 'owner-profile' });
    await store.setProfileId({ userId: 'other-seller', profileId: 'other-profile' });
    const { app, connectClient } = createTestApp({ store });

    const response = await request(app)
      .post('/social-connections/TIKTOK/connect')
      .send({
        returnTarget,
        profileId: 'other-profile',
        userId: 'other-seller',
        returnUrl: 'https://attacker.example/return',
        redirectUri: 'https://attacker.example/return'
      })
      .expect(200);

    expect(response.body.connectUrl).toBe('https://postpeer.test/connect/tiktok');
    expect(connectClient.createProfile).not.toHaveBeenCalled();
    expect(connectClient.createConnectUrl).toHaveBeenCalledWith({
      platform: 'TIKTOK',
      profileId: 'owner-profile',
      redirectUri
    });
  });

  it('does not forward arbitrary return URLs when a legacy request omits returnTarget', async () => {
    const { app, connectClient } = createTestApp();

    await request(app)
      .post('/social-connections/TIKTOK/connect')
      .send({
        returnUrl: 'https://attacker.example/return',
        redirectUri: 'postdee://attacker.example/return'
      })
      .expect(200);

    expect(connectClient.createConnectUrl).toHaveBeenCalledWith({
      platform: 'TIKTOK',
      profileId: 'profile-1'
    });
  });

  it.each([
    'web',
    'IOS',
    ' ios ',
    'ios-production',
    'ANDROID',
    ' android ',
    'https://attacker.example/return',
    'toString',
    '',
    null,
    1,
    {},
    ['android']
  ])('rejects invalid returnTarget %j before creating a provider profile', async (returnTarget) => {
    const { app, connectClient, store } = createTestApp();

    const response = await request(app)
      .post('/social-connections/TIKTOK/connect')
      .send({ returnTarget })
      .expect(400);

    expect(response.body.code).toBe('SOCIAL_CONNECTION_RETURN_TARGET_INVALID');
    expect(connectClient.createProfile).not.toHaveBeenCalled();
    expect(connectClient.createConnectUrl).not.toHaveBeenCalled();
    await expect(store.getProfileId('seller-social')).resolves.toBeUndefined();
  });

  it('persists a fresh authenticated user before saving their PostPeer profile', async () => {
    const events: string[] = [];
    const userStore = createUserStore();
    const originalEnsure = userStore.ensure;
    userStore.ensure = vi.fn(async (authUser) => {
      events.push('ensure-user');
      return originalEnsure(authUser);
    });
    const store = createInMemorySocialConnectionStore();
    const originalSetProfileId = store.setProfileId;
    store.setProfileId = vi.fn(async (input) => {
      events.push('save-profile');
      expect(await userStore.exists(input.userId)).toBe(true);
      return originalSetProfileId(input);
    });
    const connectClient = createFakeConnectClient({
      createProfile: vi.fn(async () => {
        events.push('create-profile');
        return { profileId: 'profile-fresh-user' };
      })
    });
    const { app } = createTestApp({ store, connectClient, userStore });

    await request(app).post('/social-connections/TIKTOK/connect').expect(200);

    expect(events).toEqual(['ensure-user', 'create-profile', 'save-profile']);
  });

  it('coalesces concurrent connect requests into one external profile creation', async () => {
    const createProfile = vi.fn(async () => {
      await new Promise((resolve) => setTimeout(resolve, 10));
      return { profileId: 'profile-concurrent' };
    });
    const { app, store } = createTestApp({
      connectClient: createFakeConnectClient({ createProfile })
    });

    await Promise.all([
      request(app).post('/social-connections/TIKTOK/connect').expect(200),
      request(app).post('/social-connections/YOUTUBE_SHORTS/connect').expect(200)
    ]);

    expect(createProfile).toHaveBeenCalledTimes(1);
    await expect(store.getProfileId('seller-social')).resolves.toBe('profile-concurrent');
  });

  it('reuses an existing PostPeer profile instead of creating a new one', async () => {
    const store = createInMemorySocialConnectionStore({
      now: () => '2026-06-26T09:00:00.000Z'
    });
    await store.setProfileId({ userId: 'seller-social', profileId: 'existing-profile' });
    const { app, connectClient } = createTestApp({ store });

    await request(app).post('/social-connections/TIKTOK/connect').expect(200);

    expect(connectClient.createProfile).not.toHaveBeenCalled();
    expect(connectClient.createConnectUrl).toHaveBeenCalledWith({
      platform: 'TIKTOK',
      profileId: 'existing-profile'
    });
  });

  it('maps PostPeer connect-client failures to API errors', async () => {
    const unavailableApp = createTestApp({
      connectClient: createFakeConnectClient({
        createProfile: async () => {
          throw new PostPeerConnectUnavailableError();
        }
      })
    }).app;
    const providerFailureApp = createTestApp({
      connectClient: createFakeConnectClient({
        createConnectUrl: async () => {
          throw new PostPeerConnectProviderError(500);
        }
      })
    }).app;

    const unavailableResponse = await request(unavailableApp)
      .post('/social-connections/TIKTOK/connect')
      .expect(503);
    const providerFailureResponse = await request(providerFailureApp)
      .post('/social-connections/TIKTOK/connect')
      .expect(502);

    expect(unavailableResponse.body).toEqual({
      status: 'error',
      code: 'SOCIAL_CONNECTION_UNAVAILABLE',
      message: 'Social account linking is not available. Please try again later.'
    });
    expect(providerFailureResponse.body).toEqual({
      status: 'error',
      code: 'SOCIAL_CONNECTION_FAILED',
      message: 'Social account linking failed. Please try again later.'
    });
    expect(JSON.stringify(unavailableResponse.body)).not.toContain('PostPeer');
    expect(JSON.stringify(providerFailureResponse.body)).not.toContain('PostPeer');
  });

  it('maps an exclusive profile ownership conflict without exposing either user', async () => {
    const store = createInMemorySocialConnectionStore();
    store.setProfileId = vi.fn(async () => {
      throw new PostPeerProfileOwnershipConflictError();
    });
    const { app, connectClient } = createTestApp({ store });

    const response = await request(app)
      .post('/social-connections/YOUTUBE_SHORTS/connect')
      .expect(409);

    expect(response.body).toEqual({
      status: 'error',
      code: 'SOCIAL_CONNECTION_CONFLICT',
      message: 'Social account linking could not be completed. Please contact support.'
    });
    expect(connectClient.createConnectUrl).not.toHaveBeenCalled();
    expect(JSON.stringify(response.body)).not.toContain('seller-social');
    expect(JSON.stringify(response.body)).not.toContain('profile-1');
  });

  it('rejects unsupported platforms before contacting PostPeer', async () => {
    const { app, connectClient } = createTestApp();

    const response = await request(app)
      .post('/social-connections/LAZADA_VIDEO/connect')
      .expect(400);

    expect(response.body).toEqual({
      status: 'error',
      message: 'Unsupported social connection platform'
    });
    expect(connectClient.createProfile).not.toHaveBeenCalled();
    expect(connectClient.createConnectUrl).not.toHaveBeenCalled();
  });

  it('refreshes a new connection only after its authenticated connect attempt', async () => {
    const store = createInMemorySocialConnectionStore({
      now: () => '2026-06-26T09:00:00.000Z'
    });
    await store.setProfileId({ userId: 'seller-social', profileId: 'profile-1' });
    const connectClient = createFakeConnectClient({
      listIntegrations: vi.fn<NonNullable<PostPeerConnectClient['listIntegrations']>>(async () => [
        {
          id: 'acct-tiktok-1',
          platform: 'TIKTOK',
          platformUserId: 'tt-1',
          displayName: '@seller_one'
        }
      ]).mockResolvedValueOnce([])
    });
    const { app } = createTestApp({ store, connectClient });

    const connectResponse = await request(app)
      .post('/social-connections/TIKTOK/connect')
      .expect(200);
    const response = await request(app)
      .post('/social-connections/refresh')
      .send({ nonce: connectResponse.body.nonce })
      .expect(200);

    expect(connectClient.listIntegrations).toHaveBeenCalledWith({
      profileId: 'profile-1'
    });
    await expect(
      store.getAccountId({ userId: 'seller-social', platform: 'TIKTOK' })
    ).resolves.toBe('acct-tiktok-1');
    expect(
      response.body.connections.find(
        (connection: { platform: string }) => connection.platform === 'TIKTOK'
      )
    ).toMatchObject({
      platform: 'TIKTOK',
      connected: true,
      displayName: '@seller_one'
    });
  });

  it('removes stale connections that are missing from PostPeer integrations', async () => {
    const store = createInMemorySocialConnectionStore({
      now: () => '2026-06-26T09:00:00.000Z'
    });
    await store.setProfileId({ userId: 'seller-social', profileId: 'profile-1' });
    await store.upsert({
      userId: 'seller-social',
      platform: 'TIKTOK',
      postPeerAccountId: 'acct-tiktok-1'
    });
    await store.upsert({
      userId: 'seller-social',
      platform: 'YOUTUBE_SHORTS',
      postPeerAccountId: 'acct-youtube-stale'
    });
    const connectClient = createFakeConnectClient({
      listIntegrations: vi.fn<NonNullable<PostPeerConnectClient['listIntegrations']>>(async () => [
        {
          id: 'acct-tiktok-1',
          platform: 'TIKTOK'
        }
      ])
    });
    const { app } = createTestApp({ store, connectClient });

    const response = await request(app)
      .post('/social-connections/refresh')
      .expect(200);

    await expect(
      store.getAccountId({ userId: 'seller-social', platform: 'TIKTOK' })
    ).resolves.toBe('acct-tiktok-1');
    await expect(
      store.getAccountId({ userId: 'seller-social', platform: 'YOUTUBE_SHORTS' })
    ).resolves.toBeUndefined();
    expect(
      response.body.connections.find(
        (connection: { platform: string }) => connection.platform === 'YOUTUBE_SHORTS'
      )
    ).toMatchObject({
      platform: 'YOUTUBE_SHORTS',
      connected: false
    });
  });

  it('skips polling when the user has no PostPeer profile yet', async () => {
    const { app, connectClient } = createTestApp();

    const response = await request(app)
      .post('/social-connections/refresh')
      .expect(200);

    expect(connectClient.listIntegrations).not.toHaveBeenCalled();
    expect(response.body.status).toBe('ok');
  });

  it('recovers a missing profile mapping without importing unbound integrations', async () => {
    const findProfile = vi.fn(async () => ({ profileId: 'profile-recovered' }));
    const listIntegrations = vi.fn(async () => [
      {
        id: 'acct-youtube-existing',
        platform: 'YOUTUBE_SHORTS' as const,
        displayName: '@seller_youtube'
      }
    ]);
    const { app, store } = createTestApp({
      connectClient: createFakeConnectClient({ findProfile, listIntegrations })
    });

    const response = await request(app)
      .post('/social-connections/refresh')
      .expect(200);

    expect(findProfile).toHaveBeenCalledWith({ userId: 'seller-social' });
    await expect(store.getProfileId('seller-social')).resolves.toBe('profile-recovered');
    expect(listIntegrations).toHaveBeenCalledWith({ profileId: 'profile-recovered' });
    await expect(
      store.getAccountId({ userId: 'seller-social', platform: 'YOUTUBE_SHORTS' })
    ).resolves.toBeUndefined();
    expect(
      response.body.connections.find(
        (connection: { platform: string }) => connection.platform === 'YOUTUBE_SHORTS'
      )
    ).toMatchObject({
      platform: 'YOUTUBE_SHORTS',
      connected: false
    });
  });

  it('disconnects PostPeer before removing the authenticated user local connection', async () => {
    const events: string[] = [];
    const store = createInMemorySocialConnectionStore({
      now: () => '2026-06-26T09:00:00.000Z'
    });
    const originalReconcile = store.reconcileExistingConnection;
    store.reconcileExistingConnection = vi.fn(async (input) => {
      events.push('local');
      return originalReconcile(input);
    });
    const disconnectIntegration = vi.fn(async () => {
      events.push('provider');
    });
    const { app } = createTestApp({
      store,
      connectClient: createFakeConnectClient({ disconnectIntegration })
    });
    await store.upsert({
      userId: 'seller-social',
      platform: 'TIKTOK',
      postPeerAccountId: 'acct-tiktok-1'
    });

    await request(app).delete('/social-connections/TIKTOK').expect(200);

    expect(disconnectIntegration).toHaveBeenCalledWith({
      integrationId: 'acct-tiktok-1'
    });
    expect(events).toEqual(['provider', 'local']);
    await expect(
      store.getAccountId({ userId: 'seller-social', platform: 'TIKTOK' })
    ).resolves.toBeUndefined();
  });

  it('keeps the local connection when PostPeer disconnect fails', async () => {
    const store = createInMemorySocialConnectionStore();
    await store.upsert({
      userId: 'seller-social',
      platform: 'TIKTOK',
      postPeerAccountId: 'acct-tiktok-1'
    });
    const { app } = createTestApp({
      store,
      connectClient: createFakeConnectClient({
        disconnectIntegration: vi.fn(async () => {
          throw new PostPeerConnectProviderError(503);
        })
      })
    });

    const response = await request(app)
      .delete('/social-connections/TIKTOK')
      .expect(502);

    expect(response.body).toMatchObject({
      status: 'error',
      code: 'SOCIAL_CONNECTION_FAILED'
    });
    await expect(
      store.getAccountId({ userId: 'seller-social', platform: 'TIKTOK' })
    ).resolves.toBe('acct-tiktok-1');
  });

  it('keeps the local connection when provider cleanup is unavailable', async () => {
    const store = createInMemorySocialConnectionStore();
    await store.upsert({
      userId: 'seller-social',
      platform: 'TIKTOK',
      postPeerAccountId: 'acct-tiktok-1'
    });
    const { app } = createTestApp({
      store,
      connectClient: createFakeConnectClient({
        supportsIntegrationCleanup: false,
        disconnectIntegration: undefined
      })
    });

    const response = await request(app)
      .delete('/social-connections/TIKTOK')
      .expect(503);

    expect(response.body).toMatchObject({
      status: 'error',
      code: 'SOCIAL_CONNECTION_UNAVAILABLE'
    });
    await expect(
      store.getAccountId({ userId: 'seller-social', platform: 'TIKTOK' })
    ).resolves.toBe('acct-tiktok-1');
  });

  it('treats an already-disconnected local platform as an idempotent success', async () => {
    const disconnectIntegration = vi.fn(async () => undefined);
    const { app, store } = createTestApp({
      connectClient: createFakeConnectClient({ disconnectIntegration })
    });

    await request(app).delete('/social-connections/TIKTOK').expect(200);

    expect(disconnectIntegration).not.toHaveBeenCalled();
    await expect(
      store.getAccountId({ userId: 'seller-social', platform: 'TIKTOK' })
    ).resolves.toBeUndefined();
  });

  it('never disconnects another user connection on the same platform', async () => {
    const store = createInMemorySocialConnectionStore();
    await store.upsert({
      userId: 'seller-social',
      platform: 'TIKTOK',
      postPeerAccountId: 'acct-owner'
    });
    await store.upsert({
      userId: 'seller-other',
      platform: 'TIKTOK',
      postPeerAccountId: 'acct-other'
    });
    const disconnectIntegration = vi.fn(async () => undefined);
    const { app } = createTestApp({
      store,
      connectClient: createFakeConnectClient({ disconnectIntegration })
    });

    await request(app).delete('/social-connections/TIKTOK').expect(200);

    expect(disconnectIntegration).toHaveBeenCalledWith({
      integrationId: 'acct-owner'
    });
    await expect(
      store.getAccountId({ userId: 'seller-other', platform: 'TIKTOK' })
    ).resolves.toBe('acct-other');
  });
});
