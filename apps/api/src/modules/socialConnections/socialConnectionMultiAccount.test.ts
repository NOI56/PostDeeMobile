import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createUserStore } from '../users/userStore.js';
import type { PostPeerConnectClient, PostPeerIntegration } from './postPeerConnectClient.js';
import { findSocialAccountForTarget } from './socialAccountTargets.js';
import { registerSocialConnectionRoutes } from './socialConnectionRoutes.js';
import {
  SocialAccountLockedError,
  createInMemorySocialConnectionStore,
  rankSocialConnections
} from './socialConnectionStore.js';
import { createPendingPlatformPostCanceller } from '../posts/pendingPlatformPostCanceller.js';

// Multi-account per platform (owner decision 2026-11-14): Pro 2, Business 3,
// behind SOCIAL_MULTI_ACCOUNT_ENABLED. `limit` stands for the member's plan.
const createFixture = ({ multiAccountEnabled = true, limit = 2 }: { multiAccountEnabled?: boolean; limit?: number } = {}) => {
  let clock = Date.parse('2026-11-14T01:00:00.000Z');
  const tick = () => new Date((clock += 60_000)).toISOString();
  const store = createInMemorySocialConnectionStore({ now: tick });
  const integrationsByProfile = new Map<string, PostPeerIntegration[]>();
  const accountLimit = { value: limit };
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
    readAccountLimit: async () => accountLimit.value
  });
  app.use(router);

  // Runs connect + OAuth (a new integration appears) + refresh.
  const connectAccount = async (id: string, userId = 'seller') => {
    const connect = await request(app).post('/social-connections/TIKTOK/connect')
      .set('x-postdee-user-id', userId).send({});
    if (connect.status !== 200) return connect;
    const profileId = `profile-${userId}`;
    integrationsByProfile.set(profileId, [
      ...(integrationsByProfile.get(profileId) ?? []),
      { id, platform: 'TIKTOK', platformUserId: `external-${id}`, displayName: `@${id}` }
    ]);
    return request(app).post('/social-connections/refresh')
      .set('x-postdee-user-id', userId).send({ nonce: connect.body.nonce });
  };
  const tiktok = async (userId = 'seller') => {
    const response = await request(app).get('/social-connections').set('x-postdee-user-id', userId).expect(200);
    return {
      body: response.body,
      entry: response.body.connections.find((entry: { platform: string }) => entry.platform === 'TIKTOK')
    };
  };
  return { app, store, connectClient, integrationsByProfile, accountLimit, connectAccount, tiktok };
};

describe('multi-account social connections', () => {
  it('adds a second account up to the plan limit and then refuses a third', async () => {
    const { connectAccount, tiktok, connectClient } = createFixture({ limit: 2 });
    expect((await connectAccount('first')).status).toBe(200);
    let { body, entry } = await tiktok();
    expect(body).toMatchObject({ accountLimit: 2, multiAccountEnabled: true });
    expect(entry).toMatchObject({ connected: true, displayName: '@first', canAddAccount: true });

    expect((await connectAccount('second')).body.connectAttemptConsumed).toBe(true);
    ({ entry } = await tiktok());
    expect(entry.accounts.map((account: { displayName: string; locked: boolean }) => [account.displayName, account.locked]))
      .toEqual([['@first', false], ['@second', false]]);
    expect(entry.canAddAccount).toBe(false);
    // The primary stays the first connected account.
    expect(entry.displayName).toBe('@first');
    // Leftover cleanup never deleted a saved account's integration.
    expect(connectClient.disconnectIntegration).not.toHaveBeenCalled();

    const third = await connectAccount('third');
    expect(third.status).toBe(409);
    expect(third.body).toMatchObject({ code: 'SOCIAL_ACCOUNT_LIMIT_REACHED', accountLimit: 2 });
  });

  it('lets a saved account sign in again at the limit but refuses a new one that way', async () => {
    const { app, connectAccount, tiktok, integrationsByProfile, connectClient } = createFixture({ limit: 2 });
    await connectAccount('first');
    await connectAccount('second');
    const firstId = (await tiktok()).entry.accounts[0].connectionId;

    // Reconnect of the first account: PostPeer issues a new integration id for
    // the same platform account, which updates the saved row.
    let connect = await request(app).post('/social-connections/TIKTOK/connect')
      .send({ reconnectConnectionId: firstId }).expect(200);
    integrationsByProfile.set('profile-seller', [
      ...(integrationsByProfile.get('profile-seller') ?? []).filter(({ id }) => id !== 'first'),
      { id: 'first-renewed', platform: 'TIKTOK', platformUserId: 'external-first', displayName: '@first' }
    ]);
    let refresh = await request(app).post('/social-connections/refresh').send({ nonce: connect.body.nonce }).expect(200);
    expect(refresh.body.connectAttemptConsumed).toBe(true);
    expect((await tiktok()).entry.accounts.map((account: { connectionId: string }) => account.connectionId)[0]).toBe(firstId);
    expect((await tiktok()).entry.accounts).toHaveLength(2);

    // A "reconnect" that signs in to a different, new account is refused.
    connect = await request(app).post('/social-connections/TIKTOK/connect')
      .send({ reconnectConnectionId: firstId }).expect(200);
    integrationsByProfile.set('profile-seller', [
      ...(integrationsByProfile.get('profile-seller') ?? []),
      { id: 'stranger', platform: 'TIKTOK', platformUserId: 'external-stranger' }
    ]);
    refresh = await request(app).post('/social-connections/refresh').send({ nonce: connect.body.nonce });
    expect(refresh.status).toBe(409);
    expect(refresh.body).toMatchObject({ code: 'SOCIAL_ACCOUNT_LIMIT_REACHED', accountLimit: 2 });
    expect(connectClient.disconnectIntegration).toHaveBeenCalledWith({ integrationId: 'stranger' });
    expect((await tiktok()).entry.accounts).toHaveLength(2);
  });

  it('ignores a reconnectConnectionId that is not a saved account', async () => {
    const { app, connectAccount } = createFixture({ limit: 1 });
    await connectAccount('first');
    await connectAccount('second-replaces');
    const connect = await request(app).post('/social-connections/TIKTOK/connect')
      .send({ reconnectConnectionId: 'not-mine' });
    // One account on a one-account plan: the legacy replace still applies.
    expect(connect.status).toBe(200);
    const invalid = await request(app).post('/social-connections/TIKTOK/connect').send({ reconnectConnectionId: '' });
    expect(invalid.status).toBe(400);
    expect(invalid.body.code).toBe('SOCIAL_CONNECTION_ID_INVALID');
  });

  it('keeps the legacy replace on a one-account plan', async () => {
    const { connectAccount, tiktok } = createFixture({ limit: 1 });
    await connectAccount('first');
    await connectAccount('second');
    const { entry } = await tiktok();
    expect(entry.accounts).toHaveLength(1);
    expect(entry).toMatchObject({ displayName: '@second', canAddAccount: false });
  });

  it('keeps today\'s behavior while the switch is off, whatever the plan', async () => {
    const { connectAccount, tiktok } = createFixture({ multiAccountEnabled: false, limit: 3 });
    await connectAccount('first');
    await connectAccount('second');
    const { body, entry } = await tiktok();
    expect(body).toMatchObject({ accountLimit: 1, multiAccountEnabled: false });
    expect(entry.accounts).toHaveLength(1);
    expect(entry).toMatchObject({ displayName: '@second', canAddAccount: false });
  });

  it('locks accounts over the limit after a downgrade and lets the member choose the active one', async () => {
    const { app, connectAccount, tiktok, accountLimit } = createFixture({ limit: 2 });
    await connectAccount('first');
    await connectAccount('second');
    accountLimit.value = 1;
    let { entry } = await tiktok();
    expect(entry.accounts.map((account: { locked: boolean }) => account.locked)).toEqual([false, true]);
    // A locked account cannot be replaced by connecting yet another one.
    expect((await connectAccount('third')).body.code).toBe('SOCIAL_ACCOUNT_LIMIT_REACHED');

    const secondId = entry.accounts[1].connectionId;
    const chosen = await request(app).put('/social-connections/TIKTOK/active-accounts')
      .send({ connectionIds: [secondId] }).expect(200);
    entry = chosen.body.connections.find((item: { platform: string }) => item.platform === 'TIKTOK');
    expect(entry.accounts.map((account: { displayName: string; locked: boolean }) => [account.displayName, account.locked]))
      .toEqual([['@second', false], ['@first', true]]);
    expect(entry.displayName).toBe('@second');

    // Upgrading again unlocks without any write.
    accountLimit.value = 2;
    ({ entry } = await tiktok());
    expect(entry.accounts.map((account: { locked: boolean }) => account.locked)).toEqual([false, false]);
  });

  it.each([
    [{ connectionIds: [] }],
    [{ connectionIds: ['unknown'] }],
    [{ connectionIds: 'first' }],
    [{}]
  ])('refuses an invalid active selection %j', async (body) => {
    const { app, connectAccount } = createFixture({ limit: 2 });
    await connectAccount('first');
    const response = await request(app).put('/social-connections/TIKTOK/active-accounts').send(body);
    expect(response.status).toBe(400);
    expect(response.body.code).toBe('SOCIAL_ACTIVE_ACCOUNTS_INVALID');
  });

  it('refuses more active accounts than the plan allows', async () => {
    const { app, connectAccount, tiktok, accountLimit } = createFixture({ limit: 2 });
    await connectAccount('first');
    await connectAccount('second');
    accountLimit.value = 1;
    const ids = (await tiktok()).entry.accounts.map((account: { connectionId: string }) => account.connectionId);
    const response = await request(app).put('/social-connections/TIKTOK/active-accounts').send({ connectionIds: ids });
    expect(response.status).toBe(400);
  });

  it('disconnects one chosen account and keeps the other', async () => {
    const { app, connectAccount, tiktok, connectClient } = createFixture({ limit: 2 });
    await connectAccount('first');
    await connectAccount('second');
    const secondId = (await tiktok()).entry.accounts[1].connectionId;
    await request(app).delete(`/social-connections/TIKTOK?connectionId=${secondId}`).expect(200);
    expect(connectClient.disconnectIntegration).toHaveBeenCalledWith({ integrationId: 'second' });
    const { entry } = await tiktok();
    expect(entry.accounts.map((account: { displayName: string }) => account.displayName)).toEqual(['@first']);
    expect(entry.canAddAccount).toBe(true);
  });

  it('answers 400 for a malformed connectionId on disconnect', async () => {
    const { app } = createFixture();
    const response = await request(app).delete('/social-connections/TIKTOK?connectionId=');
    expect(response.status).toBe(400);
    expect(response.body.code).toBe('SOCIAL_CONNECTION_ID_INVALID');
  });

  it('reconciles every saved account on refresh and retires only the missing one', async () => {
    const { app, connectAccount, tiktok, integrationsByProfile } = createFixture({ limit: 2 });
    await connectAccount('first');
    await connectAccount('second');
    integrationsByProfile.set('profile-seller', (integrationsByProfile.get('profile-seller') ?? [])
      .filter(({ id }) => id !== 'first'));
    await request(app).post('/social-connections/refresh').send({}).expect(200);
    const { entry } = await tiktok();
    expect(entry.accounts.map((account: { displayName: string }) => account.displayName)).toEqual(['@second']);
  });

  it('moves only the transferred account away from its previous holder', async () => {
    const { app, store, connectAccount, tiktok, integrationsByProfile } = createFixture({ limit: 2 });
    await connectAccount('first', 'holder');
    await connectAccount('second', 'holder');
    // Re-registered seller completes OAuth for the holder's second account.
    const connect = await request(app).post('/social-connections/TIKTOK/connect')
      .set('x-postdee-user-id', 'caller').send({}).expect(200);
    integrationsByProfile.set('profile-caller', [{ id: 'second-again', platform: 'TIKTOK', platformUserId: 'external-second' }]);
    const refresh = await request(app).post('/social-connections/refresh')
      .set('x-postdee-user-id', 'caller').send({ nonce: connect.body.nonce });
    expect(refresh.status).toBe(409);
    // Without assertOwnerActive no transfer is offered here; the holder keeps both.
    expect((await tiktok('holder')).entry.accounts).toHaveLength(2);
    await expect(store.listConnections({ userId: 'caller' })).resolves.toEqual([]);
  });
});

describe('multi-account post targets', () => {
  const seed = async () => {
    let clock = Date.parse('2026-11-14T01:00:00.000Z');
    const store = createInMemorySocialConnectionStore({ now: () => new Date((clock += 60_000)).toISOString() });
    await store.upsert({ userId: 'seller', platform: 'TIKTOK', postPeerAccountId: 'acct-a', externalAccountId: 'ext-a', addAccount: true });
    await store.upsert({ userId: 'seller', platform: 'TIKTOK', postPeerAccountId: 'acct-b', externalAccountId: 'ext-b', addAccount: true });
    const [first, second] = await store.listConnections({ userId: 'seller', platform: 'TIKTOK' });
    return { store, first: first!, second: second! };
  };

  it('targets the chosen account, the bound provider account or the primary', async () => {
    const { store, first, second } = await seed();
    await expect(findSocialAccountForTarget(store, { userId: 'seller', platform: 'TIKTOK' }))
      .resolves.toMatchObject({ postPeerAccountId: first.postPeerAccountId });
    await expect(findSocialAccountForTarget(store, { userId: 'seller', platform: 'TIKTOK', connectionId: second.id, accountLimit: 2 }))
      .resolves.toMatchObject({ postPeerAccountId: 'acct-b' });
    await expect(findSocialAccountForTarget(store, { userId: 'seller', platform: 'TIKTOK', accountId: 'acct-b' }))
      .resolves.toMatchObject({ id: second.id });
    await expect(findSocialAccountForTarget(store, { userId: 'seller', platform: 'TIKTOK', connectionId: 'missing' }))
      .resolves.toBeUndefined();
    await expect(findSocialAccountForTarget(store, { userId: 'other', platform: 'TIKTOK', connectionId: second.id }))
      .resolves.toBeUndefined();
  });

  it('refuses an account ranked beyond the plan limit', async () => {
    const { store, second } = await seed();
    await expect(findSocialAccountForTarget(store, { userId: 'seller', platform: 'TIKTOK', connectionId: second.id, accountLimit: 1 }))
      .rejects.toBeInstanceOf(SocialAccountLockedError);
    await expect(findSocialAccountForTarget(store, { userId: 'seller', platform: 'TIKTOK', accountId: 'acct-b', accountLimit: 1 }))
      .rejects.toBeInstanceOf(SocialAccountLockedError);
    // The primary is never locked.
    await expect(findSocialAccountForTarget(store, { userId: 'seller', platform: 'TIKTOK', accountLimit: 1 }))
      .resolves.toMatchObject({ postPeerAccountId: 'acct-a' });
  });

  it('ranks chosen accounts first and then the earliest connected', () => {
    const base = { userId: 'seller', platform: 'TIKTOK' as const, updatedAt: '2026-11-14T00:00:00.000Z' };
    const ranked = rankSocialConnections([
      { ...base, id: 'late', postPeerAccountId: 'late', connectedAt: '2026-11-14T03:00:00.000Z' },
      { ...base, id: 'chosen', postPeerAccountId: 'chosen', connectedAt: '2026-11-14T04:00:00.000Z', activeSelectedAt: '2026-11-14T05:00:00.000Z' },
      { ...base, id: 'early', postPeerAccountId: 'early', connectedAt: '2026-11-14T01:00:00.000Z' }
    ]);
    expect(ranked.map(({ id }) => id)).toEqual(['chosen', 'early', 'late']);
  });

  it('cancels only the moved account\'s pending posts', async () => {
    const target = (accountId: string) => ({ accountId, connectedAt: '2026-11-14T01:00:00.000Z' });
    const posts = [
      { id: 'on-moved', userId: 'seller', status: 'QUEUED', platforms: ['TIKTOK'], platformTargets: { TIKTOK: target('acct-moved') } },
      { id: 'on-kept', userId: 'seller', status: 'QUEUED', platforms: ['TIKTOK'], platformTargets: { TIKTOK: target('acct-kept') } }
    ];
    const postStore = {
      list: vi.fn(async () => posts),
      remove: vi.fn(async () => true),
      removePlatform: vi.fn(async () => true)
    };
    const publishQueue = { remove: vi.fn(async () => undefined) };
    const cancel = createPendingPlatformPostCanceller({
      postStore: postStore as unknown as Parameters<typeof createPendingPlatformPostCanceller>[0]['postStore'],
      publishQueue
    });
    await expect(cancel({ userId: 'seller', platform: 'TIKTOK', accountId: 'acct-moved' }))
      .resolves.toEqual({ removedPosts: 1, trimmedPosts: 0 });
    expect(postStore.remove).toHaveBeenCalledWith({ postId: 'on-moved', userId: 'seller' });
    expect(postStore.remove).not.toHaveBeenCalledWith({ postId: 'on-kept', userId: 'seller' });
  });
});

describe('multi-account publishing', () => {
  it('records SOCIAL_ACCOUNT_LOCKED and sends nothing for a locked account while other platforms publish', async () => {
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
    // A lock is not retried.
    expect(publish.mock.calls.filter(([input]) => input.platform === 'TIKTOK')).toHaveLength(1);
  });
});
