import express from 'express';
import request from 'supertest';
import { afterEach, describe, expect, it, vi } from 'vitest';

import { createPendingPlatformPostCanceller } from '../posts/pendingPlatformPostCanceller.js';
import { createPostStore } from '../posts/postStore.js';
import { createUserStore } from '../users/userStore.js';
import { PostPeerConnectProviderError, type PostPeerConnectClient, type PostPeerIntegration } from './postPeerConnectClient.js';
import { registerSocialConnectionRoutes, type SocialConnectionRouteDependencies } from './socialConnectionRoutes.js';
import { createInMemorySocialConnectionStore } from './socialConnectionStore.js';

// 2026-11-12: a seller could not connect a TikTok account that another
// PostDee member had saved. The owner chose "move after confirmation".
const holder = 'holder-uid';
const caller = 'caller-uid';
const holderIntegration = 'holder-integration-id';
const callerIntegration: PostPeerIntegration = {
  id: 'caller-integration-id',
  platform: 'TIKTOK',
  platformUserId: 'tiktok-user-1',
  displayName: 'Welcome'
};

const fixture = ({
  afterConnect = [callerIntegration],
  overrides = {},
  deps = {}
}: {
  afterConnect?: PostPeerIntegration[];
  overrides?: Partial<PostPeerConnectClient>;
  deps?: Partial<SocialConnectionRouteDependencies>;
} = {}) => {
  const clock = { now: new Date('2026-11-12T09:17:00.000Z') };
  const store = createInMemorySocialConnectionStore({ now: () => clock.now.toISOString() });
  const postStore = createPostStore();
  const publishQueue = { remove: vi.fn(async (_postId: string) => undefined) };
  const inactiveOwners = new Set<string>();
  const connectClient: PostPeerConnectClient = {
    supportsIntegrationCleanup: true,
    createProfile: vi.fn(async () => ({ profileId: 'caller-profile' })),
    createConnectUrl: vi.fn(async () => ({ connectUrl: 'https://www.tiktok.com/v2/auth/authorize' })),
    listIntegrations: vi.fn<PostPeerConnectClient['listIntegrations']>(async () => afterConnect)
      .mockResolvedValueOnce([]),
    disconnectIntegration: vi.fn(async () => undefined),
    ...overrides
  };
  const notifyConnectionMoved = vi.fn<NonNullable<SocialConnectionRouteDependencies['notifyConnectionMoved']>>(async () => undefined);
  const app = express();
  const router = express.Router();
  app.use(express.json());
  registerSocialConnectionRoutes(
    router,
    (req, response, next) => {
      response.locals.authUser = { id: String(req.headers['x-test-user'] ?? caller), provider: 'mock' };
      next();
    },
    {
      store,
      connectClient,
      userStore: createUserStore(),
      now: () => clock.now,
      assertOwnerActive: async (userId) => {
        if (inactiveOwners.has(userId)) throw new Error('Account deletion is in progress');
      },
      cancelPendingPlatformPosts: createPendingPlatformPostCanceller({ postStore, publishQueue }),
      notifyConnectionMoved,
      ...deps
    }
  );
  app.use(router);
  const as = (userId: string) => ({
    get: (path: string) => request(app).get(path).set('x-test-user', userId),
    post: (path: string) => request(app).post(path).set('x-test-user', userId),
    delete: (path: string) => request(app).delete(path).set('x-test-user', userId)
  });
  return { app, store, postStore, publishQueue, connectClient, notifyConnectionMoved, inactiveOwners, clock, as };
};

const seedHolder = async (store: ReturnType<typeof fixture>['store'], postPeerAccountId = holderIntegration) => {
  await store.setProfileId({ userId: holder, profileId: 'holder-profile' });
  await store.upsert({
    userId: holder,
    platform: 'TIKTOK',
    postPeerAccountId,
    externalAccountId: 'tiktok-user-1',
    displayName: 'Welcome'
  });
};

const startAttempt = async (f: ReturnType<typeof fixture>) => {
  const connect = await f.as(caller).post('/social-connections/TIKTOK/connect').expect(200);
  return connect.body.nonce as string;
};

const tiktokStatus = (body: { connections: Array<{ platform: string }> }) =>
  body.connections.find((connection) => connection.platform === 'TIKTOK');

const traceLines = (info: { mock: { calls: unknown[][] } }) =>
  info.mock.calls.filter((call) => call[0] === 'Social connection trace')
    .map((call) => ({ raw: String(call[1]), trace: JSON.parse(String(call[1])) as Record<string, unknown> }));

afterEach(() => vi.restoreAllMocks());

describe('social account transfer offer', () => {
  it('offers a transfer when another member holds the platform account, without naming them', async () => {
    const f = fixture();
    await seedHolder(f.store);
    const nonce = await startAttempt(f);

    const refresh = await f.as(caller).post('/social-connections/refresh').send({ nonce }).expect(409);

    expect(refresh.body).toEqual({
      status: 'error',
      code: 'SOCIAL_ACCOUNT_ALREADY_LINKED',
      message: 'This social account is already linked to another user.',
      transferAvailable: true,
      platform: 'TIKTOK'
    });
    for (const secret of [holder, holderIntegration, 'holder-profile']) {
      expect(JSON.stringify(refresh.body)).not.toContain(secret);
    }
    // The attempt stays pending, so the same nonce can confirm the transfer.
    await f.as(caller).post('/social-connections/refresh').send({ nonce }).expect(409);
  });

  it('keeps the old answer when transfer support is not wired', async () => {
    const f = fixture({ deps: { assertOwnerActive: undefined } });
    await seedHolder(f.store);
    const nonce = await startAttempt(f);

    const refresh = await f.as(caller).post('/social-connections/refresh').send({ nonce }).expect(409);

    expect(refresh.body).toEqual({
      status: 'error',
      code: 'SOCIAL_ACCOUNT_ALREADY_LINKED',
      message: 'This social account is already linked to another user.'
    });
  });

  it('does not offer a transfer from a member whose account is being deleted', async () => {
    const f = fixture();
    await seedHolder(f.store);
    f.inactiveOwners.add(holder);
    const nonce = await startAttempt(f);

    const refresh = await f.as(caller).post('/social-connections/refresh').send({ nonce }).expect(409);

    expect(refresh.body.transferAvailable).toBeUndefined();
  });

  it('keeps blocking a reused provider integration id', async () => {
    const f = fixture();
    await seedHolder(f.store, callerIntegration.id);
    const nonce = await startAttempt(f);

    const refresh = await f.as(caller).post('/social-connections/refresh').send({ nonce }).expect(409);

    expect(refresh.body.code).toBe('SOCIAL_ACCOUNT_ALREADY_LINKED');
    expect(refresh.body.transferAvailable).toBeUndefined();
  });
});

describe('POST /social-connections/transfer', () => {
  it('moves the account, cleans up the previous holder and notifies them', async () => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => {});
    const f = fixture();
    await seedHolder(f.store);
    const nonce = await startAttempt(f);
    await f.as(caller).post('/social-connections/refresh').send({ nonce }).expect(409);

    const transfer = await f.as(caller).post('/social-connections/transfer').send({ nonce }).expect(200);

    expect(transfer.headers['cache-control']).toBe('private, no-store');
    expect(transfer.body.connectAttemptConsumed).toBe(true);
    expect(tiktokStatus(transfer.body)).toMatchObject({ platform: 'TIKTOK', connected: true, displayName: 'Welcome' });
    for (const secret of [holder, holderIntegration, 'holder-profile']) {
      expect(JSON.stringify(transfer.body)).not.toContain(secret);
    }
    await expect(f.store.getAccountId({ userId: caller, platform: 'TIKTOK' })).resolves.toBe(callerIntegration.id);
    await expect(f.store.getAccountId({ userId: holder, platform: 'TIKTOK' })).resolves.toBeUndefined();
    expect(f.connectClient.disconnectIntegration).toHaveBeenCalledExactlyOnceWith({ integrationId: holderIntegration });
    expect(f.notifyConnectionMoved).toHaveBeenCalledExactlyOnceWith({ userId: holder, platform: 'TIKTOK', displayName: 'Welcome' });

    const holderView = await f.as(holder).get('/social-connections').expect(200);
    expect(tiktokStatus(holderView.body)).toEqual({
      platform: 'TIKTOK', connected: false, directPostEnabled: false, firstCommentEnabled: false,
      movedAway: { displayName: 'Welcome', movedAt: '2026-11-12T09:17:00.000Z' }
    });
    expect(JSON.stringify(holderView.body)).not.toContain(caller);
    const callerView = await f.as(caller).get('/social-connections').expect(200);
    expect(JSON.stringify(callerView.body)).not.toContain('movedAway');

    const transferred = traceLines(info).find(({ trace }) => trace.outcome === 'transferred');
    expect(transferred?.trace).toMatchObject({
      action: 'transfer', platform: 'TIKTOK', status: 200, holderCleanup: 'ok', postCancel: 'ok',
      removedPosts: 0, trimmedPosts: 0
    });
    const offered = traceLines(info).find(({ trace }) => trace.outcome === 'transfer_available');
    expect(offered?.trace).toMatchObject({ action: 'refresh', status: 409 });
    for (const { raw } of traceLines(info)) {
      for (const secret of [holder, caller, holderIntegration, callerIntegration.id, 'Welcome', nonce]) {
        expect(raw).not.toContain(secret);
      }
    }

    // The nonce is used up.
    const replay = await f.as(caller).post('/social-connections/transfer').send({ nonce }).expect(409);
    expect(replay.body.code).toBe('SOCIAL_CONNECTION_ATTEMPT_EXPIRED');
  });

  it("cancels only the previous holder's queued posts for that platform", async () => {
    const f = fixture();
    await seedHolder(f.store);
    const tikTokOnly = await f.postStore.create({ userId: holder, caption: 'a', videoS3Key: 'v/a.mp4', platforms: ['TIKTOK'], scheduledAt: '2026-11-13T01:00:00.000Z' });
    const mixed = await f.postStore.create({
      userId: holder, caption: 'b', videoS3Key: 'v/b.mp4', platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
      scheduledAt: '2026-11-13T02:00:00.000Z',
      platformSettings: { YOUTUBE_SHORTS: { title: 'Kept' } as never, TIKTOK: { privacyLevel: 'SELF_ONLY' } as never }
    });
    const youtubeOnly = await f.postStore.create({ userId: holder, caption: 'c', videoS3Key: 'v/c.mp4', platforms: ['YOUTUBE_SHORTS'], scheduledAt: '2026-11-13T03:00:00.000Z' });
    const published = await f.postStore.create({ userId: holder, caption: 'd', videoS3Key: 'v/d.mp4', platforms: ['TIKTOK'] });
    await f.postStore.updateStatus({ postId: published.id, status: 'PUBLISHED', publishedAt: '2026-11-12T08:00:00.000Z' });
    const callersPost = await f.postStore.create({ userId: caller, caption: 'e', videoS3Key: 'v/e.mp4', platforms: ['TIKTOK'], scheduledAt: '2026-11-13T04:00:00.000Z' });
    const nonce = await startAttempt(f);

    await f.as(caller).post('/social-connections/transfer').send({ nonce }).expect(200);

    const holderPosts = await f.postStore.list({ userId: holder });
    expect(holderPosts.find((post) => post.id === tikTokOnly.id)).toBeUndefined();
    expect(f.publishQueue.remove).toHaveBeenCalledExactlyOnceWith(tikTokOnly.id);
    const trimmed = holderPosts.find((post) => post.id === mixed.id);
    expect(trimmed).toMatchObject({ status: 'QUEUED', platforms: ['YOUTUBE_SHORTS'], scheduledAt: '2026-11-13T02:00:00.000Z' });
    expect(trimmed?.platformSettings).toEqual({ YOUTUBE_SHORTS: { title: 'Kept' } });
    expect(holderPosts.find((post) => post.id === youtubeOnly.id)?.platforms).toEqual(['YOUTUBE_SHORTS']);
    expect(holderPosts.find((post) => post.id === published.id)?.status).toBe('PUBLISHED');
    expect((await f.postStore.list({ userId: caller })).map((post) => post.id)).toEqual([callersPost.id]);
  });

  it('answers TRANSFER_CHANGED and writes nothing when the holder changes during the transfer', async () => {
    const f = fixture();
    await seedHolder(f.store);
    const nonce = await startAttempt(f);
    const read = f.store.findExternalAccountHolder!;
    f.store.findExternalAccountHolder = async (input) => {
      const result = await read(input);
      // The holder reconnects with a new integration right after the route read.
      await f.store.upsert({ userId: holder, platform: 'TIKTOK', postPeerAccountId: 'holder-integration-2', externalAccountId: 'tiktok-user-1' });
      return result;
    };

    const transfer = await f.as(caller).post('/social-connections/transfer').send({ nonce }).expect(409);

    expect(transfer.body.code).toBe('SOCIAL_CONNECTION_TRANSFER_CHANGED');
    await expect(f.store.getAccountId({ userId: holder, platform: 'TIKTOK' })).resolves.toBe('holder-integration-2');
    await expect(f.store.getAccountId({ userId: caller, platform: 'TIKTOK' })).resolves.toBeUndefined();
    expect(f.connectClient.disconnectIntegration).not.toHaveBeenCalledWith({ integrationId: 'holder-integration-2' });
    expect(f.notifyConnectionMoved).not.toHaveBeenCalled();
  });

  it('finishes as an ordinary connect when the holder disconnected before confirming', async () => {
    const f = fixture();
    await seedHolder(f.store);
    const nonce = await startAttempt(f);
    await f.as(caller).post('/social-connections/refresh').send({ nonce }).expect(409);
    await f.store.disconnect({ userId: holder, platform: 'TIKTOK' });

    const transfer = await f.as(caller).post('/social-connections/transfer').send({ nonce }).expect(200);

    expect(tiktokStatus(transfer.body)).toMatchObject({ connected: true });
    expect(f.notifyConnectionMoved).not.toHaveBeenCalled();
    expect(JSON.stringify((await f.as(holder).get('/social-connections')).body)).not.toContain('movedAway');
  });

  it('refuses when the holder can no longer be moved', async () => {
    const f = fixture();
    await seedHolder(f.store);
    const nonce = await startAttempt(f);
    f.inactiveOwners.add(holder);

    const transfer = await f.as(caller).post('/social-connections/transfer').send({ nonce }).expect(409);

    expect(transfer.body.code).toBe('SOCIAL_CONNECTION_TRANSFER_UNAVAILABLE');
    await expect(f.store.getAccountId({ userId: holder, platform: 'TIKTOK' })).resolves.toBe(holderIntegration);
  });

  it('refuses when more than one new account appeared', async () => {
    const f = fixture({ afterConnect: [callerIntegration, { ...callerIntegration, id: 'second-integration', platformUserId: 'tiktok-user-2' }] });
    await seedHolder(f.store);
    const nonce = await startAttempt(f);

    const transfer = await f.as(caller).post('/social-connections/transfer').send({ nonce }).expect(409);

    expect(transfer.body.code).toBe('SOCIAL_CONNECTION_TRANSFER_CHANGED');
    await expect(f.store.getAccountId({ userId: holder, platform: 'TIKTOK' })).resolves.toBe(holderIntegration);
  });

  it('keeps the transfer when PostPeer cleanup, post cancellation or the push fails', async () => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => {});
    const f = fixture({
      overrides: { disconnectIntegration: vi.fn(async () => { throw new PostPeerConnectProviderError(503); }) },
      deps: { cancelPendingPlatformPosts: async () => { throw new Error('post store down'); } }
    });
    f.notifyConnectionMoved.mockRejectedValue(new Error('push down'));
    await seedHolder(f.store);
    const nonce = await startAttempt(f);

    await f.as(caller).post('/social-connections/transfer').send({ nonce }).expect(200);

    await expect(f.store.getAccountId({ userId: caller, platform: 'TIKTOK' })).resolves.toBe(callerIntegration.id);
    await expect(f.store.getAccountId({ userId: holder, platform: 'TIKTOK' })).resolves.toBeUndefined();
    await vi.waitFor(() => expect(traceLines(info).some(({ trace }) => trace.outcome === 'transferred')).toBe(true));
    expect(traceLines(info).find(({ trace }) => trace.outcome === 'transferred')?.trace)
      .toMatchObject({ holderCleanup: 'failed', postCancel: 'failed' });
  });

  it('rejects malformed, unknown and expired nonces', async () => {
    const f = fixture();
    await seedHolder(f.store);

    expect((await f.as(caller).post('/social-connections/transfer').send({}).expect(400)).body.code)
      .toBe('SOCIAL_CONNECTION_ATTEMPT_INVALID');
    expect((await f.as(caller).post('/social-connections/transfer').send({ nonce: 'A'.repeat(43) }).expect(409)).body.code)
      .toBe('SOCIAL_CONNECTION_ATTEMPT_EXPIRED');

    const nonce = await startAttempt(f);
    f.clock.now = new Date('2026-11-12T09:28:00.000Z');
    expect((await f.as(caller).post('/social-connections/transfer').send({ nonce }).expect(409)).body.code)
      .toBe('SOCIAL_CONNECTION_ATTEMPT_EXPIRED');
    // Another member cannot use the caller's nonce.
    f.clock.now = new Date('2026-11-12T09:17:00.000Z');
    const fresh = await startAttempt(f);
    expect((await f.as('someone-else').post('/social-connections/transfer').send({ nonce: fresh }).expect(409)).body.code)
      .toBe('SOCIAL_CONNECTION_ATTEMPT_EXPIRED');
    await expect(f.store.getAccountId({ userId: holder, platform: 'TIKTOK' })).resolves.toBe(holderIntegration);
  });

  it('drops moved notices after 30 days and with account deletion', async () => {
    const f = fixture();
    await seedHolder(f.store);
    const nonce = await startAttempt(f);
    await f.as(caller).post('/social-connections/transfer').send({ nonce }).expect(200);

    const holderTikTok = async () => tiktokStatus((await f.as(holder).get('/social-connections').expect(200)).body);
    await f.store.deleteAllForUser!(caller);
    expect(await holderTikTok()).toHaveProperty('movedAway');

    f.clock.now = new Date('2026-12-13T09:17:00.000Z');
    expect(await holderTikTok()).not.toHaveProperty('movedAway');

    f.clock.now = new Date('2026-11-13T09:17:00.000Z');
    expect(await holderTikTok()).toHaveProperty('movedAway');
    await f.store.deleteAllForUser!(holder);
    expect(await holderTikTok()).not.toHaveProperty('movedAway');
  });

  it('hides the moved notice once the previous holder reconnects that platform', async () => {
    const f = fixture();
    await seedHolder(f.store);
    const nonce = await startAttempt(f);
    await f.as(caller).post('/social-connections/transfer').send({ nonce }).expect(200);

    await f.store.upsert({ userId: holder, platform: 'TIKTOK', postPeerAccountId: 'holder-new-integration', externalAccountId: 'tiktok-user-9' });

    expect(tiktokStatus((await f.as(holder).get('/social-connections').expect(200)).body))
      .toMatchObject({ connected: true });
    expect(tiktokStatus((await f.as(holder).get('/social-connections').expect(200)).body))
      .not.toHaveProperty('movedAway');
  });
});
