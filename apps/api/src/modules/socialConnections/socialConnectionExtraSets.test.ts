import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { readSocialAccountSetAllowance } from '../subscriptions/socialAccountSetLimit.js';
import { createUserStore } from '../users/userStore.js';
import type { PostPeerConnectClient, PostPeerIntegration } from './postPeerConnectClient.js';
import { findSocialAccountForTarget } from './socialAccountTargets.js';
import { registerSocialConnectionRoutes, type SocialAccountSetRouteAllowance } from './socialConnectionRoutes.js';
import {
  SocialAccountLockedError,
  createInMemorySocialConnectionStore,
  isSocialAccountSetNumber,
  listSocialAccountSetNumbers,
  rankSocialAccountSets
} from './socialConnectionStore.js';

// Paid extra account sets (2026-11-23): the set limit is the plan's one set
// (every plan since 2026-11-24) plus counted bought sets, up to the plan's cap
// (Business 5, Pro 1, Starter 0 since 2026-12-09); set numbers stay 1..10.
// With the switch off nothing is bought.
const createFixture = ({ extraSetsEnabled = true, bought = 2, plan = 'BUSINESS' as const }:
  { extraSetsEnabled?: boolean; bought?: number; plan?: 'BASIC' | 'STARTER' | 'PRO' | 'BUSINESS' } = {}) => {
  let clock = Date.parse('2026-11-24T01:00:00.000Z');
  const store = createInMemorySocialConnectionStore({ now: () => new Date((clock += 60_000)).toISOString() });
  const integrationsByProfile = new Map<string, PostPeerIntegration[]>();
  const quantity = { bought };
  const connectClient: PostPeerConnectClient = {
    createProfile: vi.fn(async ({ userId }) => ({ profileId: `profile-${userId}` })),
    createConnectUrl: vi.fn(async () => ({ connectUrl: 'https://postpeer.test/connect/tiktok' })),
    listIntegrations: vi.fn(async ({ profileId }) => integrationsByProfile.get(profileId) ?? [])
  };
  const allowance = async (): Promise<SocialAccountSetRouteAllowance> => ({
    ...readSocialAccountSetAllowance({ plan, multiAccountEnabled: true, extraSetsEnabled,
      subscription: { boughtSets: quantity.bought, status: 'ACTIVE', periodEnd: null }, nowMs: clock }),
    purchasable: extraSetsEnabled && plan !== 'BASIC'
  });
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
    multiAccountEnabled: true,
    readAccountLimit: async () => (await allowance()).limit,
    readAccountSetAllowance: allowance,
    ...(extraSetsEnabled ? { accountSetMax: 10 } : {})
  });
  app.use(router);
  const connectAccount = async (id: string, setNumber?: number) => {
    const connect = await request(app).post('/social-connections/TIKTOK/connect')
      .send(setNumber === undefined ? {} : { setNumber });
    if (connect.status !== 200) return connect;
    integrationsByProfile.set('profile-seller', [...(integrationsByProfile.get('profile-seller') ?? []),
      { id, platform: 'TIKTOK', platformUserId: `external-${id}`, displayName: `@${id}` }]);
    return request(app).post('/social-connections/refresh').send({ nonce: connect.body.nonce });
  };
  const read = async () => (await request(app).get('/social-connections').expect(200)).body;
  return { app, store, quantity, connectAccount, read };
};

describe('account sets with paid extra sets', () => {
  it('lists the plan sets plus bought sets and answers the extra fields', async () => {
    const { read } = createFixture({ bought: 2 });
    const body = await read();
    expect(body).toMatchObject({ accountSetLimit: 3, accountSetMax: 10, accountSetIncluded: 1, accountSetBought: 2,
      extraSetsPurchasable: true });
    expect(body.accountSets.map((set: { setNumber: number; locked: boolean }) => [set.setNumber, set.locked]))
      .toEqual([[1, false], [2, false], [3, false]]);
  });

  it('connects into a bought set and refuses a set above the limit', async () => {
    const { connectAccount, read } = createFixture({ bought: 4 });
    expect((await connectAccount('shop_5', 5)).body.connectAttemptConsumed).toBe(true);
    const locked = await connectAccount('shop_6', 6);
    expect(locked.status).toBe(409);
    expect(locked.body).toMatchObject({ code: 'SOCIAL_ACCOUNT_SET_LOCKED', accountSetLimit: 5 });
    const invalid = await connectAccount('shop_11', 11);
    expect(invalid.status).toBe(400);
    expect(invalid.body).toMatchObject({ code: 'SOCIAL_ACCOUNT_SET_INVALID',
      message: 'The account set must be a number from 1 to 10.' });
    expect((await read()).accountSets.map((set: { setNumber: number }) => set.setNumber)).toEqual([1, 2, 3, 4, 5]);
  });

  it('keeps a set that holds an account listed (and locked) after bought sets end, without empty locked sets', async () => {
    const fixture = createFixture({ bought: 4 });
    await fixture.connectAccount('shop_5', 5);
    fixture.quantity.bought = 0;
    const body = await fixture.read();
    expect(body).toMatchObject({ accountSetLimit: 1, accountSetBought: 0 });
    expect(body.accountSets.map((set: { setNumber: number; locked: boolean }) => [set.setNumber, set.locked]))
      .toEqual([[1, false], [5, true]]);
    expect(body.accountSets[1].connections.find((status: { platform: string }) => status.platform === 'TIKTOK'))
      .toMatchObject({ connected: true });
  });

  it('lets the member choose listed sets as active, never an unlisted one', async () => {
    const { app } = createFixture({ bought: 3 });
    const chosen = await request(app).put('/social-connections/account-sets/active').send({ setNumbers: [4, 1] });
    expect(chosen.status).toBe(200);
    expect(chosen.body.accountSets.find((set: { setNumber: number }) => set.setNumber === 4)).toMatchObject({ primary: true, locked: false });
    expect((await request(app).put('/social-connections/account-sets/active').send({ setNumbers: [7] })).body.code)
      .toBe('SOCIAL_ACCOUNT_SETS_INVALID');
    expect((await request(app).patch('/social-connections/account-sets/9').send({ name: 'Later' })).status).toBe(200);
    expect((await request(app).patch('/social-connections/account-sets/11').send({ name: 'No' })).body)
      .toMatchObject({ code: 'SOCIAL_ACCOUNT_SET_INVALID', message: 'The account set must be a number from 1 to 10.' });
  });

  it('answers without the extra fields and lists one set while extra sets are off', async () => {
    const { read, app, connectAccount } = createFixture({ extraSetsEnabled: false, bought: 5 });
    const body = await read();
    expect(Object.keys(body)).toEqual(['status', 'multiAccountEnabled', 'accountSetLimit', 'accountSetMax', 'connections', 'accountSets']);
    expect(body).toMatchObject({ multiAccountEnabled: true, accountSetLimit: 1, accountSetMax: 1 });
    expect(body.accountSets.map((set: { setNumber: number }) => set.setNumber)).toEqual([1]);
    expect((await connectAccount('shop_4', 4)).body).toMatchObject({ code: 'SOCIAL_ACCOUNT_SET_INVALID',
      message: 'The account set must be a number from 1 to 3.' });
    expect((await request(app).put('/social-connections/account-sets/active').send({ setNumbers: [4] })).body.code)
      .toBe('SOCIAL_ACCOUNT_SETS_INVALID');
    expect((await request(app).patch('/social-connections/account-sets/4').send({ name: 'x' })).body.code)
      .toBe('SOCIAL_ACCOUNT_SET_INVALID');
  });
});

describe('set ranking with bought sets', () => {
  it('ranks 1..limit, sets holding an account and sets chosen as active', () => {
    expect(rankSocialAccountSets([], [])).toEqual([1]);
    expect(rankSocialAccountSets([], [], 2)).toEqual([1, 2]);
    expect(rankSocialAccountSets([], [{ setNumber: 3 }], 1)).toEqual([1, 3]);
    expect(rankSocialAccountSets([], [{ setNumber: 6 }], 5)).toEqual([1, 2, 3, 4, 5, 6]);
    expect(rankSocialAccountSets([{ setNumber: 4, activeSelectedAt: '2026-11-24T00:00:00.000Z' }], [])).toEqual([4, 1]);
    // Set numbers 1..3 stay valid for sets still holding accounts from before.
    expect(isSocialAccountSetNumber(3)).toBe(true);
    expect(isSocialAccountSetNumber(4)).toBe(false);
    expect(isSocialAccountSetNumber(10, 10)).toBe(true);
    expect(isSocialAccountSetNumber(11, 10)).toBe(false);
  });

  it('lists the usable sets plus sets holding an account, never an empty locked set', () => {
    const list = (sets: Parameters<typeof rankSocialAccountSets>[0], connections: Array<{ setNumber: number }>, limit: number) =>
      listSocialAccountSetNumbers({ ranked: rankSocialAccountSets(sets, connections, limit), connections,
        accountSetLimit: limit, multiAccountEnabled: true });
    expect(list([], [], 1)).toEqual([1]);
    expect(list([], [{ setNumber: 2 }, { setNumber: 3 }], 1)).toEqual([1, 2, 3]);
    expect(list([], [], 4)).toEqual([1, 2, 3, 4]);
    // An empty set chosen as active before is the usable one; set 1 (empty,
    // now locked) is not listed.
    expect(list([{ setNumber: 3, activeSelectedAt: '2026-11-20T00:00:00.000Z' }], [], 1)).toEqual([3]);
    expect(listSocialAccountSetNumbers({ ranked: [1, 2, 3], connections: [{ setNumber: 2 }], accountSetLimit: 3,
      multiAccountEnabled: false })).toEqual([1, 2]);
  });

  it('publishes to a bought set only within the limit', async () => {
    const store = createInMemorySocialConnectionStore();
    await store.upsert({ userId: 'seller', platform: 'TIKTOK', setNumber: 4, postPeerAccountId: 'tiktok-4' });
    await expect(findSocialAccountForTarget(store, { userId: 'seller', platform: 'TIKTOK', accountSet: 4, accountLimit: 4 }))
      .resolves.toMatchObject({ postPeerAccountId: 'tiktok-4' });
    await expect(findSocialAccountForTarget(store, { userId: 'seller', platform: 'TIKTOK', accountId: 'tiktok-4', accountLimit: 3 }))
      .rejects.toBeInstanceOf(SocialAccountLockedError);
  });
});
