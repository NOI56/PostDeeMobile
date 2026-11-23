import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { ManagedUploadServiceError } from '../uploads/managedUploadService.js';
import type { RunWithActiveOwner } from '../account/ownerOperationQueue.js';
import { createOwnerOperationRunner } from '../account/prismaOwnerOperationCoordinator.js';
import { TikTokPublishingError } from './postPeerTikTokClient.js';
import { createInMemorySocialConnectionStore } from './socialConnectionStore.js';
import { registerTikTokPublishingOptionsRoutes } from './tikTokPublishingOptionsRoutes.js';

const info = {
  creatorAvatarUrl: 'https://cdn.tiktok.test/avatar.jpg', creatorUsername: 'seller', creatorNickname: 'Seller',
  privacyLevelOptions: ['SELF_ONLY' as const], commentDisabled: false, duetDisabled: true,
  stitchDisabled: false, maxVideoPostDurationSec: 3600
};
const testApp = ({
  authenticated = true,
  store = createInMemorySocialConnectionStore(),
  getCreatorInfo = vi.fn(async () => info),
  assertOwnerActive = vi.fn(async (_owner: string) => undefined),
  lifetime = undefined as RunWithActiveOwner | undefined,
  // 'omit' leaves the option out to prove the route fails closed.
  tikTokDirectPostEnabled = true as boolean | 'omit'
} = {}) => {
  const app = express();
  const router = express.Router();
  const entered = vi.fn();
  const runWithOwnerLifetime: RunWithActiveOwner = async (owner, operation) => {
    entered();
    expect(owner).toBe('owner');
    return operation();
  };
  registerTikTokPublishingOptionsRoutes(router, (_request, response, next) => {
    if (authenticated) response.locals.authUser = { id: 'owner', provider: 'mock' };
    next();
  }, {
    store, client: { getCreatorInfo }, assertOwnerActive, runWithOwnerLifetime: lifetime ?? runWithOwnerLifetime,
    ...(tikTokDirectPostEnabled === 'omit' ? {} : { tikTokDirectPostEnabled })
  });
  app.use(router);
  return { app, store, getCreatorInfo, assertOwnerActive, runWithOwnerLifetime: entered };
};
const connect = (store: ReturnType<typeof createInMemorySocialConnectionStore>, userId = 'owner', accountId = 'owned-account') =>
  store.upsert({ userId, platform: 'TIKTOK', postPeerAccountId: accountId });

describe('TikTok publishing options owner boundary', () => {
  it.each([false, 'omit'] as const)('answers 403 without provider or connection work while the switch is %s', async (enabled) => {
    const { app, store, getCreatorInfo, assertOwnerActive, runWithOwnerLifetime } =
      testApp({ tikTokDirectPostEnabled: enabled });
    await connect(store);
    const getConnection = vi.spyOn(store, 'getConnection');
    const response = await request(app).get('/social-connections/TIKTOK/publishing-options').expect(403);
    expect(response.body).toEqual({
      status: 'error', code: 'TIKTOK_DIRECT_POST_DISABLED',
      message: 'TikTok Direct Post is not available. Send the video to TikTok as a draft instead.'
    });
    expect(response.headers['cache-control']).toBe('private, no-store');
    expect(getCreatorInfo).not.toHaveBeenCalled();
    expect(getConnection).not.toHaveBeenCalled();
    expect(assertOwnerActive).not.toHaveBeenCalled();
    expect(runWithOwnerLifetime).not.toHaveBeenCalled();
  });
  it('keeps the 401 check ahead of the switch', async () => {
    const { app, getCreatorInfo } = testApp({ authenticated: false, tikTokDirectPostEnabled: false });
    await request(app).get('/social-connections/TIKTOK/publishing-options').expect(401);
    expect(getCreatorInfo).not.toHaveBeenCalled();
  });
  it.each([
    ['TIKTOK_CREATOR_INFO_UNAVAILABLE', 503], ['TIKTOK_CREATOR_INFO_INVALID', 502],
    ['TIKTOK_PUBLISHING_UNAVAILABLE', 503]
  ] as const)('releases a read-only failure ticket for %s', async (code, statusCode) => {
    const release = vi.fn(async () => undefined);
    const lifetime = createOwnerOperationRunner({ admit: async () => 'read-only-ticket', release });
    const { app, store } = testApp({
      lifetime,
      getCreatorInfo: vi.fn(async () => { throw new TikTokPublishingError(code, statusCode, 'Options could not be checked.'); })
    });
    await connect(store);
    const response = await request(app).get('/social-connections/TIKTOK/publishing-options').expect(statusCode);
    expect(response.body.code).toBe(code);
    await vi.waitFor(() => expect(release).toHaveBeenCalledExactlyOnceWith('owner', 'read-only-ticket'));
  });
  it('does not accept a query account or owner override', async () => {
    const { app, store, getCreatorInfo, runWithOwnerLifetime } = testApp();
    const connection = await connect(store);
    const response = await request(app)
      .get('/social-connections/TIKTOK/publishing-options?accountId=foreign&userId=other').expect(200);
    expect(response.body).toMatchObject({ status: 'ok', connectionId: connection.id, creatorInfo: info });
    const status = (await store.listForUser('owner')).find(({ platform }) => platform === 'TIKTOK');
    expect(response.body.creatorInfoRevision).toBe(status?.connectionRevision);
    expect(status?.connectionId).toBe(response.body.connectionId);
    expect(getCreatorInfo).toHaveBeenCalledExactlyOnceWith({ accountId: 'owned-account' });
    expect(runWithOwnerLifetime).toHaveBeenCalledOnce();
    expect(JSON.stringify(response.body)).not.toMatch(/owned-account|postPeerAccountId/);
    expect(response.headers['cache-control']).toBe('private, no-store');
  });

  it('requires authentication before owner/provider work', async () => {
    const { app, getCreatorInfo, runWithOwnerLifetime } = testApp({ authenticated: false });
    await request(app).get('/social-connections/TIKTOK/publishing-options').expect(401);
    expect(getCreatorInfo).not.toHaveBeenCalled();
    expect(runWithOwnerLifetime).not.toHaveBeenCalled();
  });

  it('does not use another owner or configured default account', async () => {
    const { app, store, getCreatorInfo } = testApp();
    await connect(store, 'other-owner', 'foreign-account');
    const response = await request(app).get('/social-connections/TIKTOK/publishing-options').expect(409);
    expect(response.body.code).toBe('TIKTOK_CONNECTION_UNAVAILABLE');
    expect(getCreatorInfo).not.toHaveBeenCalled();
  });

  it('blocks an inactive owner before reading provider data', async () => {
    const assertOwnerActive = vi.fn(async () => { throw new ManagedUploadServiceError(409, 'ACCOUNT_DELETION_IN_PROGRESS', 'Account deletion is in progress.'); });
    const { app, store, getCreatorInfo } = testApp({ assertOwnerActive });
    await connect(store);
    const response = await request(app).get('/social-connections/TIKTOK/publishing-options').expect(409);
    expect(response.body.code).toBe('ACCOUNT_DELETION_IN_PROGRESS');
    expect(getCreatorInfo).not.toHaveBeenCalled();
  });

  it('rejects a reconnect during creator-info loading even if local id is unchanged', async () => {
    const store = createInMemorySocialConnectionStore();
    const original = await connect(store);
    const getCreatorInfo = vi.fn(async () => {
      const updated = await connect(store, 'owner', 'new-provider-account');
      expect(updated.id).toBe(original.id);
      return info;
    });
    const { app } = testApp({ store, getCreatorInfo });
    const response = await request(app).get('/social-connections/TIKTOK/publishing-options').expect(409);
    expect(response.body.code).toBe('TIKTOK_CONNECTION_CHANGED');
    expect(response.body).not.toHaveProperty('creatorInfo');
  });

  it('checks owner activity again before returning creator info', async () => {
    const assertOwnerActive = vi.fn(async () => undefined)
      .mockImplementationOnce(async () => undefined)
      .mockImplementationOnce(async () => { throw new ManagedUploadServiceError(409, 'ACCOUNT_DELETION_IN_PROGRESS', 'Account deletion is in progress.'); });
    const { app, store } = testApp({ assertOwnerActive });
    await connect(store);
    const response = await request(app).get('/social-connections/TIKTOK/publishing-options').expect(409);
    expect(response.body).not.toHaveProperty('creatorInfo');
    expect(assertOwnerActive).toHaveBeenCalledTimes(2);
  });

  it('rejects creator identity metadata drift even when optional target matching permits it', async () => {
    const store = createInMemorySocialConnectionStore();
    await connect(store);
    const getCreatorInfo = vi.fn(async () => {
      await store.upsert({ userId: 'owner', platform: 'TIKTOK', postPeerAccountId: 'owned-account', externalAccountId: 'newly-resolved-creator' });
      return info;
    });
    const { app } = testApp({ store, getCreatorInfo });
    const response = await request(app).get('/social-connections/TIKTOK/publishing-options').expect(409);
    expect(response.body.code).toBe('TIKTOK_CONNECTION_CHANGED');
    expect(response.body).not.toHaveProperty('creatorInfo');
  });

  it('sanitizes unexpected provider failures', async () => {
    const getCreatorInfo = vi.fn(async () => { throw new Error('private-account secret-token raw-payload'); });
    const { app, store } = testApp({ getCreatorInfo });
    await connect(store);
    const response = await request(app).get('/social-connections/TIKTOK/publishing-options').expect(503);
    expect(response.body.code).toBe('TIKTOK_CREATOR_INFO_UNAVAILABLE');
    expect(JSON.stringify(response.body)).not.toMatch(/private-account|secret-token|raw-payload/);
  });
});

describe('TikTok publishing options with SOCIAL_PUBLISHER=postproxy', () => {
  // PostProxy has no creator-info lookup: the options come from the saved
  // PostProxy connection, and PostPeer is never called.
  const postProxyApp = ({
    store = createInMemorySocialConnectionStore(),
    tikTokDirectPostEnabled = true,
    assertOwnerActive = vi.fn(async (_owner: string) => undefined),
    readAccountLimit
  }: {
    store?: ReturnType<typeof createInMemorySocialConnectionStore>;
    tikTokDirectPostEnabled?: boolean;
    assertOwnerActive?: (owner: string) => Promise<void>;
    readAccountLimit?: () => Promise<number>;
  } = {}) => {
    const getCreatorInfo = vi.fn(async () => info);
    const entered = vi.fn();
    const app = express();
    registerTikTokPublishingOptionsRoutes(app, (_request, response, next) => {
      response.locals.authUser = { id: 'owner', provider: 'mock' };
      next();
    }, {
      store, client: { getCreatorInfo }, assertOwnerActive,
      runWithOwnerLifetime: async (_owner, operation) => {
        entered();
        return operation();
      },
      tikTokDirectPostEnabled, publisher: 'postproxy',
      ...(readAccountLimit ? { readAccountLimit } : {})
    });
    return { app, store, getCreatorInfo, assertOwnerActive, entered };
  };
  const connectPostProxy = (
    store: ReturnType<typeof createInMemorySocialConnectionStore>,
    { displayName = 'My Shop' as string | null, setNumber = 1, profileId = 'prof_tiktok' } = {}
  ) => store.upsert({
    userId: 'owner', platform: 'TIKTOK', provider: 'POSTPROXY', postPeerAccountId: profileId,
    externalAccountId: `tt-${profileId}`, setNumber, ...(displayName ? { displayName } : {})
  });

  it('answers the fixed public-only options from the saved connection without calling PostPeer', async () => {
    const { app, store, getCreatorInfo, assertOwnerActive, entered } = postProxyApp();
    const connection = await connectPostProxy(store);
    const response = await request(app).get('/social-connections/TIKTOK/publishing-options').expect(200);
    expect(response.body).toEqual({
      status: 'ok',
      connectionId: connection.id,
      creatorInfoRevision: expect.stringMatching(/^[a-f0-9]{64}$/),
      creatorInfo: {
        creatorAvatarUrl: '', creatorUsername: 'My Shop', creatorNickname: 'My Shop',
        privacyLevelOptions: ['PUBLIC_TO_EVERYONE'],
        commentDisabled: false, duetDisabled: false, stitchDisabled: false,
        maxVideoPostDurationSec: 600
      }
    });
    // The same revision the connections list shows, so stale-option checks
    // in the app and in POST /posts keep working.
    const status = (await store.listForUser('owner')).find(({ platform }) => platform === 'TIKTOK');
    expect(response.body.creatorInfoRevision).toBe(status?.connectionRevision);
    expect(response.headers['cache-control']).toBe('private, no-store');
    expect(getCreatorInfo).not.toHaveBeenCalled();
    expect(entered).toHaveBeenCalledOnce();
    expect(assertOwnerActive).toHaveBeenCalledTimes(2);
    expect(JSON.stringify(response.body)).not.toContain('prof_tiktok');
  });

  it('names the creator TikTok when the saved connection has no display name', async () => {
    const { app, store } = postProxyApp();
    await connectPostProxy(store, { displayName: null });
    const response = await request(app).get('/social-connections/TIKTOK/publishing-options').expect(200);
    expect(response.body.creatorInfo).toMatchObject({ creatorUsername: 'TikTok', creatorNickname: 'TikTok' });
  });

  it('answers 403 without reading the connection while the switch is off', async () => {
    const { app, store, getCreatorInfo, assertOwnerActive, entered } = postProxyApp({ tikTokDirectPostEnabled: false });
    await connectPostProxy(store);
    const response = await request(app).get('/social-connections/TIKTOK/publishing-options').expect(403);
    expect(response.body.code).toBe('TIKTOK_DIRECT_POST_DISABLED');
    expect(getCreatorInfo).not.toHaveBeenCalled();
    expect(assertOwnerActive).not.toHaveBeenCalled();
    expect(entered).not.toHaveBeenCalled();
  });

  it('asks for a reconnect for a TikTok account saved through PostPeer', async () => {
    const { app, store, getCreatorInfo } = postProxyApp();
    await connect(store);
    const response = await request(app).get('/social-connections/TIKTOK/publishing-options').expect(409);
    expect(response.body).toEqual({
      status: 'error', code: 'SOCIAL_ACCOUNT_RECONNECT_REQUIRED', message: 'Connect this account again before posting to it.'
    });
    expect(getCreatorInfo).not.toHaveBeenCalled();
  });

  it('keeps the missing-account, locked-set and requested-account checks', async () => {
    const empty = postProxyApp();
    expect((await request(empty.app).get('/social-connections/TIKTOK/publishing-options').expect(409)).body.code)
      .toBe('TIKTOK_CONNECTION_UNAVAILABLE');

    const locked = postProxyApp({ readAccountLimit: async () => 1 });
    await connectPostProxy(locked.store);
    const second = await connectPostProxy(locked.store, { setNumber: 2, profileId: 'prof_second', displayName: 'Shop B' });
    const lockedResponse = await request(locked.app)
      .get(`/social-connections/TIKTOK/publishing-options?connectionId=${second.id}`).expect(409);
    expect(lockedResponse.body.code).toBe('SOCIAL_ACCOUNT_LOCKED');

    const unlocked = postProxyApp({ store: locked.store, readAccountLimit: async () => 2 });
    const chosen = await request(unlocked.app)
      .get(`/social-connections/TIKTOK/publishing-options?connectionId=${second.id}`).expect(200);
    expect(chosen.body).toMatchObject({ connectionId: second.id, creatorInfo: { creatorNickname: 'Shop B' } });
  });

  it('refuses options for an account reconnected while they were read', async () => {
    const store = createInMemorySocialConnectionStore();
    const assertOwnerActive = vi.fn(async (_owner: string) => undefined)
      .mockImplementationOnce(async () => undefined)
      .mockImplementationOnce(async () => {
        // Another account saved into the slot between the two reads.
        await connectPostProxy(store, { profileId: 'prof_other' });
      });
    const { app } = postProxyApp({ store, assertOwnerActive });
    await connectPostProxy(store);
    const response = await request(app).get('/social-connections/TIKTOK/publishing-options').expect(409);
    expect(response.body.code).toBe('TIKTOK_CONNECTION_CHANGED');
    expect(response.body).not.toHaveProperty('creatorInfo');
  });
});

describe('TikTok publishing options after a rollback from PostProxy', () => {
  it('asks for a reconnect for a PostProxy TikTok account and never sends its id to PostPeer', async () => {
    const { app, store, getCreatorInfo } = testApp();
    await store.upsert({ userId: 'owner', platform: 'TIKTOK', provider: 'POSTPROXY', postPeerAccountId: 'prof_1', externalAccountId: 'tt-1' });
    const response = await request(app).get('/social-connections/TIKTOK/publishing-options').expect(409);
    expect(response.body).toEqual({
      status: 'error', code: 'SOCIAL_ACCOUNT_RECONNECT_REQUIRED', message: 'Connect this account again before posting to it.'
    });
    expect(getCreatorInfo).not.toHaveBeenCalled();
  });
});
