import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createPendingPlatformPostCanceller } from '../posts/pendingPlatformPostCanceller.js';
import { createUserStore } from '../users/userStore.js';
import type { PostPeerConnectClient, PostPeerIntegration } from './postPeerConnectClient.js';
import { findSocialAccountForTarget } from './socialAccountTargets.js';
import { registerSocialConnectionRoutes } from './socialConnectionRoutes.js';
import {
  SocialAccountLockedError,
  createInMemorySocialConnectionStore,
  rankSocialAccountSets
} from './socialConnectionStore.js';

// Account sets (owner decision 2026-11-14): "account 1/2/3", each with up to
// one account per platform. Every plan includes one set and more are bought
// (2026-11-24). `limit` stands for the member's sets (included plus bought).
const createFixture = ({ multiAccountEnabled = true, limit = 2 }: { multiAccountEnabled?: boolean; limit?: number } = {}) => {
  let clock = Date.parse('2026-11-14T01:00:00.000Z');
  const store = createInMemorySocialConnectionStore({ now: () => new Date((clock += 60_000)).toISOString() });
  const integrationsByProfile = new Map<string, PostPeerIntegration[]>();
  const accountSetLimit = { value: limit };
  const connectClient: PostPeerConnectClient = {
    createProfile: vi.fn(async ({ userId }) => ({ profileId: `profile-${userId}` })),
    createConnectUrl: vi.fn(async () => ({ connectUrl: 'https://postpeer.test/connect/tiktok' })),
    listIntegrations: vi.fn(async ({ profileId }) => integrationsByProfile.get(profileId) ?? []),
    supportsIntegrationCleanup: true,
    disconnectIntegration: vi.fn(async ({ integrationId }: { integrationId: string }) => {
      for (const [profileId, integrations] of integrationsByProfile) {
        integrationsByProfile.set(profileId, integrations.filter(({ id }) => id !== integrationId));
      }
    })
  };
  const app = express();
  app.use(express.json());
  const router = express.Router();
  registerSocialConnectionRoutes(router, (httpRequest, response, next) => {
    response.locals.authUser = { id: httpRequest.header('x-postdee-user-id') ?? 'seller', provider: 'mock' };
    next();
  }, {
    store,
    connectClient,
    userStore: createUserStore(),
    now: () => new Date(clock),
    multiAccountEnabled,
    readAccountLimit: async () => accountSetLimit.value
  });
  app.use(router);

  // Runs connect into a set + OAuth (a new integration appears) + refresh.
  const connectAccount = async (id: string, setNumber?: number, platform = 'TIKTOK', userId = 'seller') => {
    const connect = await request(app).post(`/social-connections/${platform}/connect`)
      .set('x-postdee-user-id', userId).send(setNumber === undefined ? {} : { setNumber });
    if (connect.status !== 200) return connect;
    const profileId = `profile-${userId}`;
    integrationsByProfile.set(profileId, [
      ...(integrationsByProfile.get(profileId) ?? []),
      { id, platform: platform as PostPeerIntegration['platform'], platformUserId: `external-${id}`, displayName: `@${id}` }
    ]);
    return request(app).post('/social-connections/refresh')
      .set('x-postdee-user-id', userId).send({ nonce: connect.body.nonce });
  };
  const read = async (userId = 'seller') =>
    (await request(app).get('/social-connections').set('x-postdee-user-id', userId).expect(200)).body;
  const setOf = (body: { accountSets: Array<{ setNumber: number }> }, setNumber: number) =>
    body.accountSets.find((set) => set.setNumber === setNumber) as unknown as {
      setNumber: number; name: string | null; locked: boolean; primary: boolean;
      connections: Array<{ platform: string; connected: boolean; displayName?: string; connectionId?: string }>;
    };
  const tiktokIn = (body: Parameters<typeof setOf>[0], setNumber: number) =>
    setOf(body, setNumber).connections.find((connection) => connection.platform === 'TIKTOK')!;
  return { app, store, connectClient, integrationsByProfile, accountSetLimit, connectAccount, read, setOf, tiktokIn };
};

describe('account sets: connections', () => {
  it('keeps one TikTok per set and lists every usable set, no empty locked set', async () => {
    const { connectAccount, read, setOf, tiktokIn, connectClient } = createFixture({ limit: 2 });
    expect((await connectAccount('shop_a')).status).toBe(200);
    expect((await connectAccount('shop_b', 2)).body.connectAttemptConsumed).toBe(true);
    const body = await read();
    expect(body).toMatchObject({ multiAccountEnabled: true, accountSetLimit: 2, accountSetMax: 2 });
    expect(body.accountSets.map((set: { setNumber: number; locked: boolean }) => [set.setNumber, set.locked]))
      .toEqual([[1, false], [2, false]]);
    expect(tiktokIn(body, 1)).toMatchObject({ connected: true, displayName: '@shop_a' });
    expect(tiktokIn(body, 2)).toMatchObject({ connected: true, displayName: '@shop_b' });
    expect(setOf(body, 3)).toBeUndefined();
    expect(setOf(body, 1)).toMatchObject({ primary: true, name: null });
    // The legacy list is the primary set.
    expect(body.connections.find((status: { platform: string }) => status.platform === 'TIKTOK'))
      .toMatchObject({ connected: true, displayName: '@shop_a', directPostEnabled: false });
    // The leftover cleanup never deleted a saved account's integration.
    expect(connectClient.disconnectIntegration).not.toHaveBeenCalled();
  });

  it('replaces only the same set\'s account of the platform', async () => {
    const { connectAccount, read, tiktokIn } = createFixture({ limit: 2 });
    await connectAccount('shop_a');
    await connectAccount('shop_b', 2);
    await connectAccount('shop_c', 2);
    const body = await read();
    expect(tiktokIn(body, 1).displayName).toBe('@shop_a');
    expect(tiktokIn(body, 2).displayName).toBe('@shop_c');
  });

  it('refuses a set beyond the plan and an invalid set number', async () => {
    const { connectAccount, app } = createFixture({ limit: 2 });
    const locked = await connectAccount('shop_c', 3);
    expect(locked.status).toBe(409);
    expect(locked.body).toMatchObject({ code: 'SOCIAL_ACCOUNT_SET_LOCKED', accountSetLimit: 2 });
    for (const setNumber of [0, 4, 1.5, '2']) {
      const invalid = await request(app).post('/social-connections/TIKTOK/connect').send({ setNumber });
      expect(invalid.status).toBe(400);
      expect(invalid.body.code).toBe('SOCIAL_ACCOUNT_SET_INVALID');
    }
  });

  it('keeps today\'s single-set behavior while the switch is off', async () => {
    const { connectAccount, read } = createFixture({ multiAccountEnabled: false, limit: 3 });
    await connectAccount('shop_a');
    await connectAccount('shop_b');
    const body = await read();
    expect(body).toMatchObject({ multiAccountEnabled: false, accountSetLimit: 1 });
    expect(body.accountSets.map((set: { setNumber: number }) => set.setNumber)).toEqual([1]);
    expect(body.connections.find((status: { platform: string }) => status.platform === 'TIKTOK').displayName).toBe('@shop_b');
    expect((await connectAccount('shop_c', 2)).body.code).toBe('SOCIAL_ACCOUNT_SET_LOCKED');
  });

  it('locks sets over the plan after a downgrade and lets the member choose the active set', async () => {
    const { app, connectAccount, read, setOf, accountSetLimit } = createFixture({ limit: 2 });
    await connectAccount('shop_a');
    await connectAccount('shop_b', 2);
    accountSetLimit.value = 1;
    let body = await read();
    expect([setOf(body, 1).locked, setOf(body, 2).locked]).toEqual([false, true]);
    expect((await connectAccount('shop_x', 2)).body.code).toBe('SOCIAL_ACCOUNT_SET_LOCKED');

    body = (await request(app).put('/social-connections/account-sets/active').send({ setNumbers: [2] }).expect(200)).body;
    expect([setOf(body, 1).locked, setOf(body, 2).locked]).toEqual([true, false]);
    expect(setOf(body, 2).primary).toBe(true);
    // The legacy list follows the primary set.
    expect(body.connections.find((status: { platform: string }) => status.platform === 'TIKTOK').displayName).toBe('@shop_b');
    // A connect without a set goes to the primary set.
    await connectAccount('shop_y');
    body = await read();
    expect(setOf(body, 2).connections.find((c) => c.platform === 'TIKTOK')!.displayName).toBe('@shop_y');

    accountSetLimit.value = 2;
    body = await read();
    expect(body.accountSets.map((set: { setNumber: number; locked: boolean }) => [set.setNumber, set.locked]))
      .toEqual([[1, false], [2, false]]);
  });

  it('lists a Pro or Business member\'s old sets 2 and 3 locked, never deleted, after every plan came to include one set', async () => {
    const { connectAccount, read, store, accountSetLimit } = createFixture({ limit: 3 });
    await connectAccount('shop_a');
    await connectAccount('shop_b', 2);
    await connectAccount('shop_c', 3);
    accountSetLimit.value = 1;
    const body = await read();
    expect(body).toMatchObject({ accountSetLimit: 1 });
    expect(body.accountSets.map((set: { setNumber: number; locked: boolean; primary: boolean }) =>
      [set.setNumber, set.locked, set.primary])).toEqual([[1, false, true], [2, true, false], [3, true, false]]);
    expect((await store.listConnections({ userId: 'seller' })).map((connection) => connection.setNumber ?? 1).sort())
      .toEqual([1, 2, 3]);
  });

  it.each([
    [{ setNumbers: [] }],
    [{ setNumbers: [1, 2] }],
    [{ setNumbers: [4] }],
    [{ setNumbers: [1, 1] }],
    [{ setNumbers: '1' }],
    [{}]
  ])('refuses an invalid active-set choice %j', async (body) => {
    const { app } = createFixture({ limit: 1 });
    const response = await request(app).put('/social-connections/account-sets/active').send(body);
    expect(response.status).toBe(400);
    expect(response.body.code).toBe('SOCIAL_ACCOUNT_SETS_INVALID');
  });

  it('renames a set and resets the name', async () => {
    const { app, setOf, accountSetLimit } = createFixture({ limit: 2 });
    let body = (await request(app).patch('/social-connections/account-sets/2').send({ name: '  ร้าน B  ' }).expect(200)).body;
    expect(setOf(body, 2).name).toBe('ร้าน B');
    body = (await request(app).patch('/social-connections/account-sets/2').send({ name: null }).expect(200)).body;
    expect(setOf(body, 2).name).toBeNull();
    // An empty set over the limit can be named but is not listed until the
    // member can use it.
    body = (await request(app).patch('/social-connections/account-sets/3').send({ name: 'Later' }).expect(200)).body;
    expect(setOf(body, 3)).toBeUndefined();
    accountSetLimit.value = 3;
    body = (await request(app).get('/social-connections').expect(200)).body;
    expect(setOf(body, 3)).toMatchObject({ name: 'Later', locked: false });
  });

  it.each([
    ['0', { name: 'x' }, 'SOCIAL_ACCOUNT_SET_INVALID'],
    ['4', { name: 'x' }, 'SOCIAL_ACCOUNT_SET_INVALID'],
    ['two', { name: 'x' }, 'SOCIAL_ACCOUNT_SET_INVALID'],
    ['1', { name: 'x'.repeat(41) }, 'SOCIAL_ACCOUNT_SET_NAME_INVALID'],
    ['1', { name: 'bad\u0007name' }, 'SOCIAL_ACCOUNT_SET_NAME_INVALID'],
    ['1', { name: 12 }, 'SOCIAL_ACCOUNT_SET_NAME_INVALID'],
    ['1', {}, 'SOCIAL_ACCOUNT_SET_NAME_INVALID']
  ])('refuses rename of set %s with %j', async (setNumber, body, code) => {
    const { app } = createFixture();
    const response = await request(app).patch(`/social-connections/account-sets/${setNumber}`).send(body);
    expect(response.status).toBe(400);
    expect(response.body.code).toBe(code);
  });

  it('disconnects one set\'s account and keeps the other set', async () => {
    const { app, connectAccount, read, tiktokIn, connectClient } = createFixture({ limit: 2 });
    await connectAccount('shop_a');
    await connectAccount('shop_b', 2);
    const secondId = tiktokIn(await read(), 2).connectionId;
    await request(app).delete(`/social-connections/TIKTOK?connectionId=${secondId}`).expect(200);
    expect(connectClient.disconnectIntegration).toHaveBeenCalledWith({ integrationId: 'shop_b' });
    const body = await read();
    expect(tiktokIn(body, 1).connected).toBe(true);
    expect(tiktokIn(body, 2).connected).toBe(false);
  });

  it('reconciles every set on refresh and retires only the missing account', async () => {
    const { app, connectAccount, read, tiktokIn, integrationsByProfile } = createFixture({ limit: 2 });
    await connectAccount('shop_a');
    await connectAccount('shop_b', 2);
    integrationsByProfile.set('profile-seller', (integrationsByProfile.get('profile-seller') ?? [])
      .filter(({ id }) => id !== 'shop_a'));
    await request(app).post('/social-connections/refresh').send({}).expect(200);
    const body = await read();
    expect(tiktokIn(body, 1).connected).toBe(false);
    expect(tiktokIn(body, 2).displayName).toBe('@shop_b');
  });
});

describe('account sets: post targets and publishing', () => {
  const seed = async () => {
    let clock = Date.parse('2026-11-14T01:00:00.000Z');
    const store = createInMemorySocialConnectionStore({ now: () => new Date((clock += 60_000)).toISOString() });
    await store.upsert({ userId: 'seller', platform: 'TIKTOK', setNumber: 1, postPeerAccountId: 'acct-a', externalAccountId: 'ext-a' });
    await store.upsert({ userId: 'seller', platform: 'TIKTOK', setNumber: 2, postPeerAccountId: 'acct-b', externalAccountId: 'ext-b' });
    await store.upsert({ userId: 'seller', platform: 'YOUTUBE_SHORTS', setNumber: 1, postPeerAccountId: 'yt-a', externalAccountId: 'yt-ext-a' });
    return store;
  };

  it('targets the chosen set, the bound provider account or the primary set', async () => {
    const store = await seed();
    await expect(findSocialAccountForTarget(store, { userId: 'seller', platform: 'TIKTOK' }))
      .resolves.toMatchObject({ postPeerAccountId: 'acct-a' });
    await expect(findSocialAccountForTarget(store, { userId: 'seller', platform: 'TIKTOK', accountSet: 2, accountLimit: 2 }))
      .resolves.toMatchObject({ postPeerAccountId: 'acct-b' });
    await expect(findSocialAccountForTarget(store, { userId: 'seller', platform: 'YOUTUBE_SHORTS', accountSet: 2, accountLimit: 2 }))
      .resolves.toBeUndefined();
    await expect(findSocialAccountForTarget(store, { userId: 'seller', platform: 'TIKTOK', accountId: 'acct-b' }))
      .resolves.toMatchObject({ setNumber: 2 });
    await expect(findSocialAccountForTarget(store, { userId: 'other', platform: 'TIKTOK', accountSet: 2 }))
      .resolves.toBeUndefined();
  });

  it('refuses a locked set and a bound account whose set became locked', async () => {
    const store = await seed();
    await expect(findSocialAccountForTarget(store, { userId: 'seller', platform: 'TIKTOK', accountSet: 2, accountLimit: 1 }))
      .rejects.toBeInstanceOf(SocialAccountLockedError);
    await expect(findSocialAccountForTarget(store, { userId: 'seller', platform: 'TIKTOK', accountId: 'acct-b', accountLimit: 1 }))
      .rejects.toBeInstanceOf(SocialAccountLockedError);
    await expect(findSocialAccountForTarget(store, { userId: 'seller', platform: 'TIKTOK', accountLimit: 1 }))
      .resolves.toMatchObject({ postPeerAccountId: 'acct-a' });
  });

  it('ranks chosen sets first, then by set number', () => {
    expect(rankSocialAccountSets([])).toEqual([1]);
    expect(rankSocialAccountSets([
      { setNumber: 3, activeSelectedAt: '2026-11-14T05:00:00.000Z' },
      { setNumber: 1, activeSelectedAt: '2026-11-14T04:59:59.999Z' }
    ])).toEqual([3, 1]);
    expect(rankSocialAccountSets([], [{ setNumber: 5 }])).toEqual([1, 5]);
    expect(rankSocialAccountSets([], [], 3)).toEqual([1, 2, 3]);
  });

  it('cancels only the moved account\'s pending posts', async () => {
    const target = (accountId: string) => ({ accountId, connectedAt: '2026-11-14T01:00:00.000Z' });
    const posts = [
      { id: 'on-moved', userId: 'seller', status: 'QUEUED', platforms: ['TIKTOK'], platformTargets: { TIKTOK: target('acct-moved') } },
      { id: 'on-kept', userId: 'seller', status: 'QUEUED', platforms: ['TIKTOK'], platformTargets: { TIKTOK: target('acct-kept') } }
    ];
    const postStore = { list: vi.fn(async () => posts), remove: vi.fn(async () => true), removePlatform: vi.fn(async () => true) };
    const cancel = createPendingPlatformPostCanceller({
      postStore: postStore as unknown as Parameters<typeof createPendingPlatformPostCanceller>[0]['postStore'],
      publishQueue: { remove: vi.fn(async () => undefined) }
    });
    await expect(cancel({ userId: 'seller', platform: 'TIKTOK', accountId: 'acct-moved' }))
      .resolves.toEqual({ removedPosts: 1, trimmedPosts: 0 });
    expect(postStore.remove).not.toHaveBeenCalledWith({ postId: 'on-kept', userId: 'seller' });
  });

  it('records SOCIAL_ACCOUNT_LOCKED and sends nothing for a locked set while other platforms publish', async () => {
    const { processPublishJob } = await import('../../workers/publishWorker.js');
    const publish = vi.fn(async ({ platform }: { platform: string }) => {
      if (platform === 'TIKTOK') throw new SocialAccountLockedError();
      return { platform, status: 'PUBLISHED' as const, externalPostId: 'yt-1' };
    });
    const result = await processPublishJob({
      jobData: {
        userId: 'seller', postId: 'locked-post', caption: 'Caption',
        videoS3Key: 'uploads/seller/video.mp4', platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
        runAt: '2026-11-14T00:00:00.000Z', status: 'READY'
      },
      publisher: { publish } as unknown as Parameters<typeof processPublishJob>[0]['publisher'],
      platformPublishStore: { recordResults: vi.fn(async () => []) } as unknown as Parameters<typeof processPublishJob>[0]['platformPublishStore'],
      maxPublishAttempts: 3,
      sleep: vi.fn(async () => undefined)
    });
    expect(result.platformResults).toEqual(expect.arrayContaining([
      expect.objectContaining({ platform: 'TIKTOK', status: 'FAILED', errorMessage: 'SOCIAL_ACCOUNT_LOCKED' }),
      expect.objectContaining({ platform: 'YOUTUBE_SHORTS', status: 'PUBLISHED' })
    ]));
    expect(publish.mock.calls.filter(([input]) => input.platform === 'TIKTOK')).toHaveLength(1);
  });
});
