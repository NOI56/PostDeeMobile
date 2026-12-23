import { createHash } from 'node:crypto';

import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createFakePostProxyClient, type FakePostProxyClient } from '../postProxy/fakePostProxyClient.js';
import { PostProxyApiError, PostProxyRequestError, type PostProxyClient } from '../postProxy/postProxyClient.js';
import { createUserStore } from '../users/userStore.js';
import type { MemberPostingReader } from './memberPostingProvider.js';
import type { PostPeerConnectClient } from './postPeerConnectClient.js';
import {
  buildPostProxyGroupIdempotencyKey,
  buildPostProxyGroupName,
  createPostProxyConnectionFlow,
  readPostProxyReturnQuery
} from './postProxyConnectionFlow.js';
import { registerSocialConnectionRoutes } from './socialConnectionRoutes.js';
import { createInMemorySocialConnectionStore, type SocialConnectionStore } from './socialConnectionStore.js';

// SOCIAL_PUBLISHER=postproxy: connect, return, refresh, Facebook Page choice,
// transfer and disconnect through the fake PostProxy client.
const createFixture = ({
  limit = 3,
  client: overrideClient,
  wrapStore,
  groupCleanupWarningsEnabled,
  memberPosting,
  instagramOnboarding
}: {
  limit?: number;
  client?: (fake: FakePostProxyClient) => PostProxyClient;
  wrapStore?: (store: SocialConnectionStore) => SocialConnectionStore;
  groupCleanupWarningsEnabled?: boolean;
  memberPosting?: MemberPostingReader;
  instagramOnboarding?: 'instagram' | 'facebook';
} = {}) => {
  let clock = Date.parse('2026-11-22T01:00:00.000Z');
  const baseStore = createInMemorySocialConnectionStore({ now: () => new Date(clock).toISOString() });
  const store = wrapStore ? wrapStore(baseStore) : baseStore;
  const fake = createFakePostProxyClient();
  const connectClient: PostPeerConnectClient = {
    createProfile: vi.fn(async () => ({ profileId: 'postpeer-profile' })),
    createConnectUrl: vi.fn(async () => ({ connectUrl: 'https://postpeer.dev/connect' })),
    listIntegrations: vi.fn(async () => []),
    supportsIntegrationCleanup: true,
    disconnectIntegration: vi.fn(async () => undefined)
  };
  const inactiveOwners = new Set<string>();
  const assertOwnerActive = vi.fn(async (userId: string) => {
    if (inactiveOwners.has(userId)) throw new Error('inactive');
  });
  const cancelPendingPlatformPosts = vi.fn(async () => ({ removedPosts: 1, trimmedPosts: 0 }));
  const notifyConnectionMoved = vi.fn(async () => undefined);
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
    assertOwnerActive,
    cancelPendingPlatformPosts,
    notifyConnectionMoved,
    multiAccountEnabled: true,
    readAccountLimit: async () => limit,
    ...(groupCleanupWarningsEnabled !== undefined ? { groupCleanupWarningsEnabled } : {}),
    ...(memberPosting ? { memberPosting } : {}),
    postProxy: {
      client: overrideClient ? overrideClient(fake) : fake,
      publicApiBaseUrl: 'https://api.postdee.test',
      nameSecret: 'test-secret',
      ...(instagramOnboarding ? { instagramOnboarding } : {})
    }
  });
  app.use(router);

  const connect = (platform = 'TIKTOK', { userId = 'seller', body = {} }: { userId?: string; body?: Record<string, unknown> } = {}) =>
    request(app).post(`/social-connections/${platform}/connect`).set('x-postdee-user-id', userId).send(body);
  const refresh = (nonce?: string, userId = 'seller') =>
    request(app).post('/social-connections/refresh').set('x-postdee-user-id', userId).send(nonce ? { nonce } : {});
  const choosePage = (nonce: unknown, pageId: unknown, userId = 'seller') =>
    request(app).post('/social-connections/FACEBOOK/page').set('x-postdee-user-id', userId).send({ nonce, pageId });
  const transfer = (nonce: string, userId = 'seller') =>
    request(app).post('/social-connections/transfer').set('x-postdee-user-id', userId).send({ nonce });
  // The return token PostProxy got in the redirect URL of the latest connect.
  const lastReturnToken = () => {
    const last = fake.connectionRequests.at(-1);
    if (!last) throw new Error('no connect yet');
    return new URL(last.redirectUrl).searchParams.get('attempt')!;
  };
  const visitReturn = (query: string) => request(app).get(`/social-connections/postproxy/return?${query}`);
  const groupOf = async (userId = 'seller', setNumber = 1) =>
    (await store.listPostProxyGroups!(userId)).find((group) => group.setNumber === setNumber)?.groupId;
  const connectionsOf = (userId = 'seller') => store.listConnections({ userId });

  // Connect + PostProxy OAuth + return URL + refresh, as the app does it.
  const connectAccount = async (platform: 'TIKTOK' | 'YOUTUBE_SHORTS' | 'INSTAGRAM_REELS', platformId: string, {
    userId = 'seller', setNumber, name
  }: { userId?: string; setNumber?: number; name?: string } = {}) => {
    const started = await connect(platform, { userId, body: setNumber === undefined ? {} : { setNumber } });
    expect(started.status).toBe(200);
    const slug = ({ TIKTOK: 'tiktok', YOUTUBE_SHORTS: 'youtube', INSTAGRAM_REELS: 'instagram' } as const)[platform];
    const profile = fake.simulateConnection({
      groupId: (await groupOf(userId, setNumber ?? 1))!, platform: slug, platformId, ...(name ? { name } : {})
    });
    await visitReturn(`attempt=${lastReturnToken()}&id=${profile.id}&platform_id=${platformId}`).expect(200);
    return { started, profile, refreshed: await refresh(started.body.nonce, userId) };
  };

  return {
    app, store, fake, connectClient, assertOwnerActive, inactiveOwners, cancelPendingPlatformPosts, notifyConnectionMoved,
    connect, refresh, choosePage, transfer, lastReturnToken, visitReturn, groupOf, connectionsOf, connectAccount,
    advance: (ms: number) => { clock += ms; }
  };
};

describe('PostProxy connect', () => {
  it('creates one group per account set with a hashed name and returns the PostProxy URL', async () => {
    const { connect, fake, groupOf, lastReturnToken } = createFixture();
    const first = await connect('TIKTOK');
    expect(first.status).toBe(200);
    expect(first.headers['cache-control']).toBe('private, no-store');
    expect(first.body).toEqual({
      status: 'ok', connectUrl: 'https://app.postproxy.dev/connect/grp_1/tiktok',
      nonce: expect.stringMatching(/^[A-Za-z0-9_-]{43}$/), expiresAt: '2026-11-22T01:10:00.000Z'
    });
    expect(await groupOf()).toBe('grp_1');
    const group = await fake.getProfileGroup('grp_1');
    expect(group.name).toBe(buildPostProxyGroupName({ userId: 'seller', setNumber: 1, secret: 'test-secret' }));
    expect(group.name).toMatch(/^PostDee v3 [0-9a-f]{32} s1$/);
    expect(group.name).not.toContain('seller');
    expect(fake.connectionRequests).toEqual([{
      groupId: 'grp_1', platform: 'tiktok',
      redirectUrl: `https://api.postdee.test/social-connections/postproxy/return?attempt=${lastReturnToken()}`
    }]);
    expect(lastReturnToken()).toMatch(/^[A-Za-z0-9_-]{43}$/);
    expect(lastReturnToken()).not.toBe(first.body.nonce);

    // The same set reuses its group; another set gets its own.
    expect((await connect('YOUTUBE_SHORTS')).status).toBe(200);
    expect((await connect('TIKTOK', { body: { setNumber: 2 } })).status).toBe(200);
    expect(fake.calls.filter((call) => call === 'createProfileGroup')).toHaveLength(2);
    expect(await groupOf('seller', 2)).toBe('grp_2');
    expect((await fake.getProfileGroup('grp_2')).name).toMatch(/ s2$/);
  });

  it('derives stable idempotency keys from the member and set, never the raw id', () => {
    const key = buildPostProxyGroupIdempotencyKey({ userId: 'seller', setNumber: 1, secret: 'test-secret' });
    expect(key).toBe(buildPostProxyGroupIdempotencyKey({ userId: 'seller', setNumber: 1, secret: 'test-secret' }));
    expect(key).not.toBe(buildPostProxyGroupIdempotencyKey({ userId: 'seller', setNumber: 2, secret: 'test-secret' }));
    expect(key).not.toBe(buildPostProxyGroupIdempotencyKey({
      userId: 'seller', setNumber: 1, secret: 'test-secret', replacedGroupId: 'grp_1'
    }));
    expect(key).not.toContain('seller');
    expect(key.length).toBeLessThanOrEqual(255);
  });

  it('coalesces concurrent connects of one set into one group', async () => {
    const { connect, fake, groupOf } = createFixture();
    const results = await Promise.all([connect('TIKTOK'), connect('YOUTUBE_SHORTS'), connect('INSTAGRAM_REELS')]);
    expect(results.map(({ status }) => status)).toEqual([200, 200, 200]);
    expect(fake.calls.filter((call) => call === 'createProfileGroup')).toHaveLength(1);
    expect(await groupOf()).toBe('grp_1');
  });

  it('keeps the group another instance stored first and deletes its own', async () => {
    let racing = true;
    const { connect, fake, groupOf } = createFixture({
      wrapStore: (store) => ({
        ...store,
        savePostProxyGroup: async (input) => {
          if (racing) {
            racing = false;
            // Another API instance created and stored its group meanwhile.
            const winner = await fake.createProfileGroup({ name: 'other instance', idempotencyKey: 'other' });
            await store.savePostProxyGroup!({ ...input, groupId: winner.id });
          }
          return store.savePostProxyGroup!(input);
        }
      })
    });
    const response = await connect('TIKTOK');
    expect(response.status).toBe(200);
    // grp_1 is ours (lost), grp_2 the other instance's (stored first).
    expect(await groupOf()).toBe('grp_2');
    expect(fake.connectionRequests.at(-1)?.groupId).toBe('grp_2');
    await expect(fake.getProfileGroup('grp_1')).rejects.toMatchObject({ kind: 'not_found' });
  });

  // PostProxy bills an empty group until it is deleted, and no record names
  // this one, so a failed delete must be visible.
  it('reports a group it could not keep when PostProxy refuses to delete it', async () => {
    let racing = true;
    const { connect, fake, groupOf } = createFixture({
      client: (fake) => ({
        ...fake,
        deleteProfileGroup: async () => { throw new PostProxyApiError({ operation: 'deleteProfileGroup', status: 503, kind: 'unavailable' }); }
      }),
      wrapStore: (store) => ({
        ...store,
        savePostProxyGroup: async (input) => {
          if (racing) {
            racing = false;
            const winner = await fake.createProfileGroup({ name: 'other instance', idempotencyKey: 'other' });
            await store.savePostProxyGroup!({ ...input, groupId: winner.id });
          }
          return store.savePostProxyGroup!(input);
        }
      })
    });
    const warnings = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    try {
      const response = await connect('TIKTOK');
      expect(response.status).toBe(200);
      expect(await groupOf()).toBe('grp_2');
      expect(warnings).toHaveBeenCalledWith('PostProxy group left behind after a connect', { code: 'SOCIAL_POSTPROXY_UNKEPT_GROUP' });
    } finally {
      warnings.mockRestore();
    }
  });

  it('retries a group create that PostProxy reports as still running', async () => {
    const { connect, fake } = createFixture();
    fake.failNext(new PostProxyApiError({ operation: 'createProfileGroup', status: 409, kind: 'conflict' }));
    expect((await connect('TIKTOK')).status).toBe(200);
    expect(fake.calls.slice(0, 2)).toEqual(['createProfileGroup', 'createProfileGroup']);
  });

  it('replaces a stored group PostProxy no longer has', async () => {
    const { connect, fake, groupOf } = createFixture();
    expect((await connect('TIKTOK')).status).toBe(200);
    await fake.deleteProfileGroup('grp_1');
    const response = await connect('TIKTOK');
    expect(response.status).toBe(200);
    expect(await groupOf()).toBe('grp_2');
    expect(response.body.connectUrl).toBe('https://app.postproxy.dev/connect/grp_2/tiktok');
  });

  it('keeps the set\'s group when a 404 is not confirmed by PostProxy (no replacement, no orphan)', async () => {
    const notFound = new PostProxyApiError({ operation: 'initializeConnection', status: 404, kind: 'not_found' });
    const { connect, fake, groupOf } = createFixture({
      client: (fake) => ({ ...fake, initializeConnection: async () => { throw notFound; } })
    });
    const response = await connect('TIKTOK');
    expect(response.status).toBe(502);
    expect(response.body.code).toBe('SOCIAL_CONNECTION_FAILED');
    expect(await groupOf()).toBe('grp_1');
    expect(fake.calls.filter((call) => call === 'createProfileGroup')).toHaveLength(1);
    await expect(fake.getProfileGroup('grp_1')).resolves.toMatchObject({ id: 'grp_1' });
  });

  it('never deletes or completes with a profile of another group when PostProxy ignores the group filter', async () => {
    const fixture = createFixture({
      client: (fake) => ({
        ...fake,
        listProfiles: async () => (await Promise.all(['grp_1', 'grp_2'].map((groupId) => fake.listProfiles({ groupId })))).flat()
      })
    });
    const victim = await fixture.connectAccount('TIKTOK', 'tt-victim', { userId: 'victim' });
    const started = await fixture.connect('TIKTOK', { userId: 'attacker' });
    expect(started.status).toBe(200);
    expect(await fixture.groupOf('attacker')).toBe('grp_2');
    await expect(fixture.fake.getProfile(victim.profile.id)).resolves.toMatchObject({ status: 'active' });
    const refreshed = await fixture.refresh(started.body.nonce, 'attacker');
    expect(refreshed.status).toBe(200);
    expect(refreshed.body.connectAttemptConsumed).toBe(false);
    expect(await fixture.connectionsOf('attacker')).toEqual([]);
    expect(await fixture.connectionsOf('victim')).toEqual([expect.objectContaining({ postPeerAccountId: victim.profile.id })]);
  });

  it('still connects when PostProxy lists profiles without a group id, and logs only how many', async () => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
    // Whether PostProxy always sends profile_group_id is not confirmed live
    // (audit run-4, config item 8): a profile without it is kept, so a
    // connect never stalls over the missing field.
    const fixture = createFixture({
      client: (fake) => ({
        ...fake,
        listProfiles: async (input) => (await fake.listProfiles(input))
          .map((profile) => ({ ...profile, profileGroupId: undefined }))
      })
    });
    const connected = await fixture.connectAccount('TIKTOK', 'tt-own', { userId: 'member' });
    expect(await fixture.connectionsOf('member')).toEqual([expect.objectContaining({ postPeerAccountId: connected.profile.id })]);
    expect(info).toHaveBeenCalledWith('PostProxy listed profiles without a group id', {
      code: 'SOCIAL_POSTPROXY_PROFILE_GROUP_MISSING', count: expect.any(Number)
    });
    for (const call of info.mock.calls) expect(JSON.stringify(call)).not.toContain(connected.profile.id);
    info.mockRestore();
  });

  it('re-authorizes the set\'s own account in place and removes an abandoned leftover profile', async () => {
    const { connect, connectAccount, fake, groupOf } = createFixture();
    const { profile } = await connectAccount('TIKTOK', 'tt-1');
    expect((await connect('TIKTOK')).status).toBe(200);
    expect(fake.connectionRequests.at(-1)).toMatchObject({ platform: 'tiktok', refreshConnection: true });
    await expect(fake.getProfile(profile.id)).resolves.toMatchObject({ id: profile.id });

    // YouTube OAuth finished but was never refreshed: a leftover.
    expect((await connect('YOUTUBE_SHORTS')).status).toBe(200);
    const leftover = fake.simulateConnection({ groupId: (await groupOf())!, platform: 'youtube', platformId: 'yt-old' });
    expect((await connect('YOUTUBE_SHORTS')).status).toBe(200);
    expect(fake.connectionRequests.at(-1)).not.toHaveProperty('refreshConnection');
    await expect(fake.getProfile(leftover.id)).rejects.toMatchObject({ kind: 'not_found' });
    await expect(fake.getProfile(profile.id)).resolves.toMatchObject({ status: 'active' });
  });

  it('keeps today\'s checks: platform, return target, set number and locked sets', async () => {
    const { connect, fake } = createFixture({ limit: 1 });
    expect((await connect('SHOPEE_VIDEO')).status).toBe(400);
    expect((await connect('TIKTOK', { body: { returnTarget: 'web' } })).body.code).toBe('SOCIAL_CONNECTION_RETURN_TARGET_INVALID');
    expect((await connect('TIKTOK', { body: { setNumber: 4 } })).body.code).toBe('SOCIAL_ACCOUNT_SET_INVALID');
    const locked = await connect('TIKTOK', { body: { setNumber: 2 } });
    expect(locked.status).toBe(409);
    expect(locked.body).toMatchObject({ code: 'SOCIAL_ACCOUNT_SET_LOCKED', accountSetLimit: 1 });
    expect(fake.calls).toEqual([]);
  });

  it('refuses a connect URL outside PostProxy and the platform hosts and cancels the attempt', async () => {
    const { connect, refresh } = createFixture({
      client: (fake) => ({ ...fake, initializeConnection: async () => ({ url: 'https://postproxy.dev.evil.test/connect' }) })
    });
    const response = await connect('TIKTOK');
    expect(response.status).toBe(502);
    expect(response.body).toEqual({
      status: 'error', code: 'SOCIAL_CONNECTION_FAILED', message: 'Social account linking failed. Please try again later.'
    });
    // Nothing pending: a refresh without a nonce is a plain reconcile.
    expect((await refresh()).status).toBe(200);
  });

  it.each([
    ['https://www.tiktok.com/v2/auth/authorize?client_key=x', 200],
    ['https://connect.postproxy.dev/x', 200],
    ['https://user@app.postproxy.dev/x', 502],
    ['http://app.postproxy.dev/x', 502],
    ['https://accounts.google.com/o/oauth2', 502]
  ])('checks the TikTok connect URL host %s', async (url, status) => {
    const { connect } = createFixture({
      client: (fake) => ({ ...fake, initializeConnection: async () => ({ url }) })
    });
    expect((await connect('TIKTOK')).status).toBe(status);
  });

  // 2026-12-16 POCO: Instagram's own sign-in handed the step after the
  // password to the Instagram app, so the connect never came back.
  // POSTPROXY_INSTAGRAM_ONBOARDING picks the sign-in for Instagram only.
  it('asks PostProxy for the set Instagram sign-in and only for Instagram', async () => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => {});
    try {
      const { connect, fake } = createFixture({ instagramOnboarding: 'facebook' });
      expect((await connect('INSTAGRAM_REELS')).status).toBe(200);
      expect(fake.connectionRequests.at(-1)).toMatchObject({ platform: 'instagram', onboarding: 'facebook' });
      const traces = () => info.mock.calls.filter(([label]) => label === 'Social connection trace')
        .map(([, line]) => JSON.parse(String(line)) as Record<string, unknown>);
      await vi.waitFor(() => expect(traces()).toHaveLength(1));
      expect(traces()[0]).toMatchObject({ platform: 'INSTAGRAM_REELS', outcome: 'connect_url_issued', onboarding: 'facebook' });
      expect((await connect('TIKTOK')).status).toBe(200);
      expect(fake.connectionRequests.at(-1)).not.toHaveProperty('onboarding');
    } finally {
      info.mockRestore();
    }
  });

  it("uses the member's Instagram sign-in for that attempt over the default", async () => {
    const { connect, fake } = createFixture({ instagramOnboarding: 'instagram' });
    expect((await connect('INSTAGRAM_REELS', { body: { instagramLogin: 'facebook' } })).status).toBe(200);
    expect(fake.connectionRequests.at(-1)).toMatchObject({ platform: 'instagram', onboarding: 'facebook' });
    expect((await connect('INSTAGRAM_REELS')).status).toBe(200);
    expect(fake.connectionRequests.at(-1)).toMatchObject({ platform: 'instagram', onboarding: 'instagram' });
    // Other platforms ignore it.
    expect((await connect('TIKTOK', { body: { instagramLogin: 'facebook' } })).status).toBe(200);
    expect(fake.connectionRequests.at(-1)).not.toHaveProperty('onboarding');
  });

  it('refuses an Instagram sign-in that is not instagram or facebook', async () => {
    const { connect, fake } = createFixture();
    const refused = await connect('INSTAGRAM_REELS', { body: { instagramLogin: 'Facebook' } });
    expect(refused.status).toBe(400);
    expect(refused.body.code).toBe('SOCIAL_CONNECTION_LOGIN_INVALID');
    expect(fake.connectionRequests).toHaveLength(0);
  });

  it('sends no Instagram sign-in when none is set', async () => {
    const { connect, fake } = createFixture();
    expect((await connect('INSTAGRAM_REELS')).status).toBe(200);
    expect(fake.connectionRequests.at(-1)).toMatchObject({ platform: 'instagram' });
    expect(fake.connectionRequests.at(-1)).not.toHaveProperty('onboarding');
  });

  it('maps PostProxy failures to the usual connect errors', async () => {
    const { connect, fake } = createFixture();
    fake.failNext(new PostProxyApiError({ operation: 'createProfileGroup', status: 401, kind: 'unauthorized' }));
    expect((await connect('TIKTOK')).body.code).toBe('SOCIAL_CONNECTION_UNAVAILABLE');
    fake.failNext(new PostProxyApiError({ operation: 'createProfileGroup', status: 503, kind: 'unavailable' }));
    const failed = await connect('TIKTOK');
    expect(failed.status).toBe(502);
    expect(failed.body.code).toBe('SOCIAL_CONNECTION_FAILED');
  });

  // Staging 2026-11-28: the Free plan's two groups were used up, so every new
  // group got a 403, and the trace showed only "providerStatus 403".
  it('logs which PostProxy step refused and a plan limit, never its text', async () => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => {});
    try {
      const { connect, fake } = createFixture();
      fake.failNext(new PostProxyApiError({
        operation: 'createProfileGroup', status: 403, kind: 'unauthorized', limitReached: true
      }));
      expect((await connect('TIKTOK')).body.code).toBe('SOCIAL_CONNECTION_UNAVAILABLE');
      fake.failNext(new PostProxyRequestError({ operation: 'createProfileGroup', kind: 'timeout' }));
      expect((await connect('YOUTUBE_SHORTS')).status).toBe(502);

      await vi.waitFor(() => expect(info.mock.calls.filter(([label]) => label === 'Social connection trace'))
        .toHaveLength(2));
      const lines = info.mock.calls.filter(([label]) => label === 'Social connection trace').map(([, line]) => String(line));
      expect(JSON.parse(lines[0]!)).toMatchObject({
        action: 'connect', platform: 'TIKTOK', status: 503, outcome: 'provider_unavailable',
        providerStatus: 403, providerOperation: 'createProfileGroup', providerReason: 'limit_reached'
      });
      expect(JSON.parse(lines[1]!)).toMatchObject({
        action: 'connect', platform: 'YOUTUBE_SHORTS', status: 502, outcome: 'provider_failed',
        providerOperation: 'createProfileGroup', providerReason: 'timeout'
      });
      for (const line of lines) {
        expect(line).not.toContain('seller');
        expect(line).not.toContain('grp_');
      }
    } finally {
      info.mockRestore();
    }
  });
});

describe('PostProxy return route', () => {
  it('serves a strict no-store page for an unknown token and never names a provider', async () => {
    const { visitReturn } = createFixture();
    const response = await visitReturn('attempt=unknown&id=prof_9&platform_id=tt-9');
    expect(response.status).toBe(200);
    expect(response.headers['content-type']).toMatch(/^text\/html/);
    expect(response.headers['cache-control']).toBe('no-store');
    expect(response.headers['referrer-policy']).toBe('no-referrer');
    const csp = response.headers['content-security-policy'];
    expect(csp).toMatch(/default-src 'none'/);
    expect(csp).toMatch(/script-src 'none'/);
    expect(csp).toMatch(/style-src 'nonce-[A-Za-z0-9+/=]+'/);
    expect(response.text).toContain('ขั้นตอนเชื่อมบัญชีเสร็จแล้ว');
    expect(response.text).toContain('You can return to the PostDee app now.');
    expect(response.text).not.toMatch(/postproxy|postpeer|<script|https?:\/\//i);
    expect((await visitReturn('')).status).toBe(200);
  });

  it.each([
    ['android', 'postdee://social-connect/return'],
    ['android-staging', 'postdee-staging://social-connect/return'],
    ['ios', 'postdee://social-connect/return'],
    ['ios-staging', 'postdee-staging://social-connect/return']
  ])('sends an app %s attempt back to the app', async (returnTarget, location) => {
    const { connect, visitReturn, lastReturnToken } = createFixture();
    expect((await connect('TIKTOK', { body: { returnTarget } })).status).toBe(200);
    const response = await visitReturn(`attempt=${lastReturnToken()}&id=prof_1&platform_id=tt-1`);
    expect(response.status).toBe(302);
    expect(response.headers.location).toBe(location);
    expect(response.headers['cache-control']).toBe('no-store');
    expect(response.headers['referrer-policy']).toBe('no-referrer');
  });

  it('stores what the return URL reported, without completing the connection', async () => {
    const { connect, visitReturn, lastReturnToken, store, connectionsOf } = createFixture();
    const started = await connect('TIKTOK');
    await visitReturn(`attempt=${lastReturnToken()}&id=prof_1&platform_id=tt-1`).expect(200);
    const nonceHash = (await import('node:crypto')).createHash('sha256').update(started.body.nonce).digest('hex');
    expect((await store.getConnectAttempt({ userId: 'seller', nonceHash }))?.providerResult)
      .toEqual({ status: 'connected', profileId: 'prof_1', platformId: 'tt-1' });
    expect(await connectionsOf()).toEqual([]);
    await visitReturn(`attempt=${lastReturnToken()}&failure=true&error_code=something_new`).expect(200);
    expect((await store.getConnectAttempt({ userId: 'seller', nonceHash }))?.providerResult)
      .toEqual({ status: 'failed', errorCode: 'unknown' });
  });

  it('ignores an expired attempt', async () => {
    const { connect, visitReturn, lastReturnToken, advance } = createFixture();
    expect((await connect('TIKTOK', { body: { returnTarget: 'android' } })).status).toBe(200);
    advance(10 * 60 * 1000);
    const response = await visitReturn(`attempt=${lastReturnToken()}&id=prof_1`);
    expect(response.status).toBe(200);
    expect(response.headers['content-type']).toMatch(/^text\/html/);
  });

  it('reads the return query, including a second "?" appended by the provider', () => {
    const token = 'a'.repeat(43);
    expect(readPostProxyReturnQuery(`/r?attempt=${token}?id=prof_1&platform_id=tt-1`))
      .toEqual({ token, result: { status: 'connected', profileId: 'prof_1', platformId: 'tt-1' } });
    expect(readPostProxyReturnQuery(`/r?attempt=${token}&failure=true&error_code=user_abandoned`))
      .toEqual({ token, result: { status: 'failed', errorCode: 'user_abandoned' } });
    expect(readPostProxyReturnQuery(`/r?attempt=${token}&failure=true&error_code=account_is_already_connected&platform_id=tt-2`))
      .toEqual({ token, result: { status: 'failed', errorCode: 'account_is_already_connected', platformId: 'tt-2' } });
    expect(readPostProxyReturnQuery(`/r?attempt=${token}&failure=true`))
      .toEqual({ token, result: { status: 'failed', errorCode: 'unknown' } });
    expect(readPostProxyReturnQuery(`/r?attempt=short&id=${'x'.repeat(300)}`)).toEqual({});
    expect(readPostProxyReturnQuery('/r')).toEqual({});
  });
});

describe('PostProxy refresh', () => {
  it.each(['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'] as const)('completes a %s connect from the group profile', async (platform) => {
    const { connectAccount, connectionsOf } = createFixture();
    const { profile, refreshed } = await connectAccount(platform, 'acct-1', { name: 'Seller Shop' });
    expect(refreshed.status).toBe(200);
    expect(refreshed.headers['cache-control']).toBe('private, no-store');
    expect(Object.keys(refreshed.body).sort()).toEqual([
      'accountSetLimit', 'accountSetMax', 'accountSets', 'connectAttemptConsumed', 'connections', 'multiAccountEnabled', 'status'
    ]);
    expect(refreshed.body).toMatchObject({ status: 'ok', connectAttemptConsumed: true });
    expect(refreshed.body.connections.find((status: { platform: string }) => status.platform === platform))
      .toMatchObject({ connected: true, displayName: 'Seller Shop', externalAccountId: 'acct-1' });
    expect(await connectionsOf()).toEqual([expect.objectContaining({
      platform, setNumber: 1, provider: 'POSTPROXY', postPeerAccountId: profile.id,
      externalAccountId: 'acct-1', displayName: 'Seller Shop'
    })]);
  });

  it('uses the profile list as the source of truth, with or without a return result', async () => {
    const { connect, refresh, fake, groupOf } = createFixture();
    const started = await connect('TIKTOK');
    const pending = await refresh(started.body.nonce);
    expect(pending.status).toBe(200);
    expect(pending.body.connectAttemptConsumed).toBe(false);
    fake.simulateConnection({ groupId: (await groupOf())!, platform: 'tiktok', platformId: 'tt-1', name: '@shop' });
    const done = await refresh(started.body.nonce);
    expect(done.body.connectAttemptConsumed).toBe(true);
    // A consumed nonce is gone.
    expect((await refresh(started.body.nonce)).body.code).toBe('SOCIAL_CONNECTION_ATTEMPT_EXPIRED');
  });

  it('asks the app to wait while a reported connection is not listed yet', async () => {
    const { connect, refresh, visitReturn, lastReturnToken, fake, groupOf } = createFixture();
    const started = await connect('TIKTOK');
    await visitReturn(`attempt=${lastReturnToken()}&id=prof_1&platform_id=tt-1`);
    const pending = await refresh(started.body.nonce);
    expect(pending.status).toBe(409);
    expect(pending.body).toEqual({
      status: 'error', code: 'SOCIAL_CONNECTION_PENDING', retryAfterSeconds: 5,
      message: 'The social account is still being set up. Please wait a moment.'
    });
    fake.simulateConnection({ groupId: (await groupOf())!, platform: 'tiktok', platformId: 'tt-1', status: 'expired' });
    expect((await refresh(started.body.nonce)).body.code).toBe('SOCIAL_CONNECTION_PENDING');
    fake.simulateConnection({ groupId: (await groupOf())!, platform: 'tiktok', platformId: 'tt-1', status: 'active' });
    expect((await refresh(started.body.nonce)).body.connectAttemptConsumed).toBe(true);
  });

  it('waits for the platform account id before saving a profile', async () => {
    let platformIdKnown = false;
    const { connect, refresh, fake, groupOf, connectionsOf } = createFixture({
      client: (fake) => ({
        ...fake,
        listProfiles: async (input) => (await fake.listProfiles(input)).map((profile) =>
          platformIdKnown ? profile : { ...profile, platformId: null })
      })
    });
    const started = await connect('TIKTOK');
    fake.simulateConnection({ groupId: (await groupOf())!, platform: 'tiktok', platformId: 'tt-1' });
    const pending = await refresh(started.body.nonce);
    expect(pending.status).toBe(409);
    expect(pending.body).toMatchObject({ code: 'SOCIAL_CONNECTION_PENDING', retryAfterSeconds: 5 });
    expect(await connectionsOf()).toEqual([]);
    platformIdKnown = true;
    expect((await refresh(started.body.nonce)).body.connectAttemptConsumed).toBe(true);
    expect(await connectionsOf()).toEqual([expect.objectContaining({ externalAccountId: 'tt-1' })]);
  });

  it('keeps saved accounts when a profile list 404 is not confirmed by PostProxy', async () => {
    const { connectAccount, refresh, fake, connectionsOf, cancelPendingPlatformPosts } = createFixture();
    await connectAccount('TIKTOK', 'tt-1');
    fake.failNext(new PostProxyApiError({ operation: 'listProfiles', status: 404, kind: 'not_found' }));
    const response = await refresh();
    expect(response.status).toBe(502);
    expect(await connectionsOf()).toHaveLength(1);
    expect(cancelPendingPlatformPosts).not.toHaveBeenCalled();
    // A group PostProxy confirms gone still reads its rows as gone.
    await fake.deleteProfileGroup('grp_1');
    expect((await refresh()).status).toBe(200);
    expect(await connectionsOf()).toEqual([]);
  });

  it('cancels an abandoned attempt and answers like nothing new', async () => {
    const { connect, refresh, visitReturn, lastReturnToken } = createFixture();
    const started = await connect('TIKTOK');
    await visitReturn(`attempt=${lastReturnToken()}&failure=true&error_code=user_abandoned`);
    const response = await refresh(started.body.nonce);
    expect(response.status).toBe(200);
    expect(response.body).toMatchObject({ status: 'ok', connectAttemptConsumed: false });
    expect((await refresh(started.body.nonce)).body.code).toBe('SOCIAL_CONNECTION_ATTEMPT_EXPIRED');
  });

  it.each(['update_failed', 'something_else'])('answers SOCIAL_CONNECTION_FAILED for %s', async (errorCode) => {
    const { connect, refresh, visitReturn, lastReturnToken } = createFixture();
    const started = await connect('TIKTOK');
    await visitReturn(`attempt=${lastReturnToken()}&failure=true&error_code=${errorCode}`);
    const response = await refresh(started.body.nonce);
    expect(response.status).toBe(502);
    expect(response.body.code).toBe('SOCIAL_CONNECTION_FAILED');
  });

  it('never offers a transfer from the return URL alone (a forged platform_id)', async () => {
    const { connect, connectAccount, refresh, visitReturn, lastReturnToken, connectionsOf } = createFixture();
    await connectAccount('YOUTUBE_SHORTS', 'UC-victim', { userId: 'victim' });
    const started = await connect('YOUTUBE_SHORTS', { userId: 'attacker' });
    await visitReturn(`attempt=${lastReturnToken()}&failure=true&error_code=account_is_already_connected&platform_id=UC-victim`);
    const response = await refresh(started.body.nonce, 'attacker');
    expect(response.status).toBe(409);
    expect(response.body).toMatchObject({ code: 'SOCIAL_ACCOUNT_ALREADY_LINKED', transferAvailable: false });
    expect(response.body).not.toHaveProperty('platform');
    // Another member's account is never named as the caller's own set.
    expect(response.body).toMatchObject({ linkedTo: 'ELSEWHERE' });
    expect(response.body).not.toHaveProperty('setNumber');
    expect(await connectionsOf('victim')).toHaveLength(1);
  });

  it('names the caller\'s own set that already holds the refused account', async () => {
    const { connect, connectAccount, refresh, visitReturn, lastReturnToken, connectionsOf } = createFixture();
    await connectAccount('TIKTOK', 'tt-1', { setNumber: 1 });
    const second = await connect('TIKTOK', { body: { setNumber: 2 } });
    await visitReturn(`attempt=${lastReturnToken()}&failure=true&error_code=account_is_already_connected&platform_id=tt-1`);
    const response = await refresh(second.body.nonce);
    expect(response.status).toBe(409);
    expect(response.body).toEqual({
      status: 'error', code: 'SOCIAL_ACCOUNT_ALREADY_LINKED',
      message: 'This social account is already linked to another user.',
      transferAvailable: false, linkedTo: 'OWN_SET', setNumber: 1
    });
    expect(await connectionsOf()).toEqual([expect.objectContaining({ platform: 'TIKTOK', externalAccountId: 'tt-1' })]);
  });

  it('answers ELSEWHERE when the refused account is not one of the caller\'s or no id came back', async () => {
    const { connect, connectAccount, refresh, visitReturn, lastReturnToken } = createFixture();
    await connectAccount('YOUTUBE_SHORTS', 'tt-1', { setNumber: 1 });
    // Same id on another platform is a different account.
    const tiktok = await connect('TIKTOK', { body: { setNumber: 2 } });
    await visitReturn(`attempt=${lastReturnToken()}&failure=true&error_code=account_is_already_connected&platform_id=tt-1`);
    expect((await refresh(tiktok.body.nonce)).body).toMatchObject({ transferAvailable: false, linkedTo: 'ELSEWHERE' });
    const noId = await connect('TIKTOK', { body: { setNumber: 2 } });
    await visitReturn(`attempt=${lastReturnToken()}&failure=true&error_code=account_is_already_connected`);
    const response = await refresh(noId.body.nonce);
    expect(response.body).toMatchObject({ code: 'SOCIAL_ACCOUNT_ALREADY_LINKED', linkedTo: 'ELSEWHERE' });
    expect(response.body).not.toHaveProperty('setNumber');
  });

  it('reports a failed re-authorization of the set\'s own account instead of a silent success', async () => {
    const { connect, connectAccount, refresh, visitReturn, lastReturnToken } = createFixture();
    await connectAccount('TIKTOK', 'tt-1');
    const again = await connect('TIKTOK');
    await visitReturn(`attempt=${lastReturnToken()}&failure=true&error_code=account_is_already_connected&platform_id=tt-2`);
    const response = await refresh(again.body.nonce);
    expect(response.body).toMatchObject({ code: 'SOCIAL_ACCOUNT_ALREADY_LINKED', transferAvailable: false });
  });

  it('refuses a nonce from a PostPeer attempt or another member', async () => {
    const { connect, refresh, store } = createFixture();
    const started = await connect('TIKTOK');
    expect((await refresh(started.body.nonce, 'someone-else')).body.code).toBe('SOCIAL_CONNECTION_ATTEMPT_EXPIRED');
    const nonce = 'b'.repeat(43);
    const nonceHash = (await import('node:crypto')).createHash('sha256').update(nonce).digest('hex');
    await store.beginConnectAttempt({
      userId: 'seller', platform: 'YOUTUBE_SHORTS', profileId: 'grp_1', nonceHash,
      expiresAt: '2026-11-22T01:10:00.000Z', baselineIntegrationIds: []
    });
    expect((await refresh(nonce)).body.code).toBe('SOCIAL_CONNECTION_ATTEMPT_EXPIRED');
    expect((await refresh('not-a-nonce')).body.code).toBe('SOCIAL_CONNECTION_ATTEMPT_INVALID');
  });

  it('replaces a legacy PostPeer account in the slot when the PostProxy connect completes', async () => {
    const { store, connectAccount, connectionsOf, fake } = createFixture();
    await store.upsert({ userId: 'seller', platform: 'TIKTOK', postPeerAccountId: 'postpeer-int', externalAccountId: 'tt-old' });
    const { refreshed, profile } = await connectAccount('TIKTOK', 'tt-new');
    expect(refreshed.body.connectAttemptConsumed).toBe(true);
    expect(fake.connectionRequests.at(-1)).not.toHaveProperty('refreshConnection');
    expect(await connectionsOf()).toEqual([expect.objectContaining({
      provider: 'POSTPROXY', postPeerAccountId: profile.id, externalAccountId: 'tt-new'
    })]);
  });

  it('reconciles PostProxy rows: removes a profile that left its group and renames, leaving PostPeer rows', async () => {
    const { store, connectAccount, refresh, fake, connectionsOf } = createFixture();
    const tiktok = await connectAccount('TIKTOK', 'tt-1', { name: 'Old name' });
    const youtube = await connectAccount('YOUTUBE_SHORTS', 'yt-1');
    await store.upsert({ userId: 'seller', platform: 'INSTAGRAM_REELS', postPeerAccountId: 'postpeer-ig', externalAccountId: 'ig-1' });
    fake.simulateConnection({ groupId: 'grp_1', platform: 'tiktok', platformId: 'tt-1', name: 'New name' });
    await fake.deleteProfile(youtube.profile.id);
    const response = await refresh();
    expect(response.status).toBe(200);
    expect(response.body).not.toHaveProperty('connectAttemptConsumed');
    const rows = await connectionsOf();
    expect(rows.map(({ platform, displayName, provider }) => [platform, displayName, provider ?? 'POSTPEER']).sort()).toEqual([
      ['INSTAGRAM_REELS', undefined, 'POSTPEER'],
      ['TIKTOK', 'New name', 'POSTPROXY']
    ]);
    expect(rows.find(({ platform }) => platform === 'TIKTOK')?.postPeerAccountId).toBe(tiktok.profile.id);
  });

  it('keeps an account connected through the existing transfer path when another member saved it', async () => {
    const { connectAccount, connect, refresh, transfer, fake, groupOf, connectionsOf, cancelPendingPlatformPosts, notifyConnectionMoved } =
      createFixture();
    const holder = await connectAccount('TIKTOK', 'tt-shared', { userId: 'holder', name: '@shared' });
    const started = await connect('TIKTOK', { userId: 'caller' });
    // PostProxy let the same TikTok account into the caller's group too.
    const callerProfile = fake.simulateConnection({ groupId: (await groupOf('caller'))!, platform: 'tiktok', platformId: 'tt-shared' });
    const offered = await refresh(started.body.nonce, 'caller');
    expect(offered.status).toBe(409);
    expect(offered.body).toEqual({
      status: 'error', code: 'SOCIAL_ACCOUNT_ALREADY_LINKED',
      message: 'This social account is already linked to another user.', transferAvailable: true, platform: 'TIKTOK'
    });

    const moved = await transfer(started.body.nonce, 'caller');
    expect(moved.status).toBe(200);
    expect(moved.body).toMatchObject({ status: 'ok', connectAttemptConsumed: true });
    expect(await connectionsOf('holder')).toEqual([]);
    expect(await connectionsOf('caller')).toEqual([expect.objectContaining({
      provider: 'POSTPROXY', postPeerAccountId: callerProfile.id, externalAccountId: 'tt-shared'
    })]);
    // The holder's PostProxy profile is gone; posts and push as today.
    await expect(fake.getProfile(holder.profile.id)).rejects.toMatchObject({ kind: 'not_found' });
    expect(cancelPendingPlatformPosts).toHaveBeenCalledWith({ userId: 'holder', platform: 'TIKTOK', accountId: holder.profile.id });
    expect(notifyConnectionMoved).toHaveBeenCalledWith({ userId: 'holder', platform: 'TIKTOK', displayName: '@shared' });
  });

  it('answers TRANSFER_CHANGED when the caller\'s group has no account to move', async () => {
    const { connect, transfer } = createFixture();
    const started = await connect('TIKTOK');
    const response = await transfer(started.body.nonce);
    expect(response.status).toBe(409);
    expect(response.body.code).toBe('SOCIAL_CONNECTION_TRANSFER_CHANGED');
  });
});

describe('PostProxy Facebook Pages', () => {
  const startFacebook = async (fixture: ReturnType<typeof createFixture>, {
    userId = 'seller', pages = [] as Array<{ id: string | null; name: string; avatarUrl: string | null }>,
    placementsSyncStatus
  }: { userId?: string; pages?: Array<{ id: string | null; name: string; avatarUrl: string | null }>; placementsSyncStatus?: string | null } = {}) => {
    const started = await fixture.connect('FACEBOOK_REELS', { userId });
    expect(started.status).toBe(200);
    const profile = fixture.fake.simulateConnection({
      groupId: (await fixture.groupOf(userId))!, platform: 'facebook', platformId: `fb-user-${userId}`,
      ...(placementsSyncStatus !== undefined ? { placementsSyncStatus } : {})
    });
    fixture.fake.setPlacements(profile.id, pages);
    return { nonce: started.body.nonce as string, profile };
  };

  it('completes with the only Page: the Page id is the account and the posting placement', async () => {
    const fixture = createFixture();
    const { nonce, profile } = await startFacebook(fixture, { pages: [{ id: 'page-1', name: 'Shop Page', avatarUrl: null }] });
    const response = await fixture.refresh(nonce);
    expect(response.body.connectAttemptConsumed).toBe(true);
    expect(await fixture.connectionsOf()).toEqual([expect.objectContaining({
      platform: 'FACEBOOK_REELS', provider: 'POSTPROXY', postPeerAccountId: profile.id,
      externalAccountId: 'page-1', providerPlacementId: 'page-1', displayName: 'Shop Page'
    })]);
  });

  it('asks the member to pick among several Pages, then completes with the chosen Page', async () => {
    const fixture = createFixture();
    const { nonce } = await startFacebook(fixture, { pages: [
      { id: 'page-1', name: 'Shop A', avatarUrl: 'https://cdn.postproxy.dev/a.png' },
      { id: 'page-2', name: 'Shop B', avatarUrl: 'http://insecure.test/b.png' },
      { id: null, name: 'Not a Page', avatarUrl: null }
    ] });
    const choice = await fixture.refresh(nonce);
    expect(choice.status).toBe(409);
    expect(choice.body).toEqual({
      status: 'error', code: 'SOCIAL_FACEBOOK_PAGE_CHOICE_REQUIRED', message: 'Choose the Facebook Page to connect.',
      pages: [
        { id: 'page-1', name: 'Shop A', avatarUrl: 'https://cdn.postproxy.dev/a.png' },
        { id: 'page-2', name: 'Shop B', avatarUrl: null }
      ]
    });

    const invalid = await fixture.choosePage(nonce, 'page-9');
    expect(invalid.status).toBe(400);
    expect(invalid.body).toEqual({
      status: 'error', code: 'SOCIAL_FACEBOOK_PAGE_INVALID',
      message: 'Choose one of the Facebook Pages offered for this account.'
    });
    expect((await fixture.choosePage(nonce, '')).body.code).toBe('SOCIAL_FACEBOOK_PAGE_INVALID');
    expect((await fixture.choosePage(nonce, 42)).body.code).toBe('SOCIAL_FACEBOOK_PAGE_INVALID');

    const chosen = await fixture.choosePage(nonce, 'page-2');
    expect(chosen.status).toBe(200);
    expect(chosen.headers['cache-control']).toBe('private, no-store');
    expect(Object.keys(chosen.body).sort()).toEqual([
      'accountSetLimit', 'accountSetMax', 'accountSets', 'connectAttemptConsumed', 'connections', 'multiAccountEnabled', 'status'
    ]);
    expect(chosen.body).toMatchObject({ status: 'ok', connectAttemptConsumed: true });
    expect(chosen.body.connections.find((status: { platform: string }) => status.platform === 'FACEBOOK_REELS'))
      .toMatchObject({ connected: true, displayName: 'Shop B', externalAccountId: 'page-2' });
    expect((await fixture.choosePage(nonce, 'page-1')).body.code).toBe('SOCIAL_CONNECTION_ATTEMPT_EXPIRED');
  });

  it('waits while Pages are still syncing and reports a profile without Pages', async () => {
    const syncing = createFixture();
    const pending = await syncing.refresh((await startFacebook(syncing, { placementsSyncStatus: 'syncing' })).nonce);
    expect(pending.status).toBe(409);
    expect(pending.body).toMatchObject({ code: 'SOCIAL_CONNECTION_PENDING', retryAfterSeconds: 5 });
    const justConnected = createFixture();
    expect((await justConnected.refresh((await startFacebook(justConnected, { placementsSyncStatus: null })).nonce)).body.code)
      .toBe('SOCIAL_CONNECTION_PENDING');

    for (const placementsSyncStatus of ['synced', 'failed']) {
      const fixture = createFixture();
      const missing = await fixture.refresh((await startFacebook(fixture, { placementsSyncStatus })).nonce);
      expect(missing.status).toBe(409);
      expect(missing.body).toEqual({
        status: 'error', code: 'SOCIAL_FACEBOOK_PAGE_MISSING',
        message: 'No Facebook Page was found for this account. Connect an account that manages a Page.'
      });
    }
  });

  it('never auto-picks a single Page while Pages are still syncing; a failed sync with one Page completes', async () => {
    const fixture = createFixture();
    const { nonce, profile } = await startFacebook(fixture, {
      pages: [{ id: 'page-1', name: 'First Page', avatarUrl: null }], placementsSyncStatus: 'syncing'
    });
    const pending = await fixture.refresh(nonce);
    expect(pending.status).toBe(409);
    expect(pending.body).toMatchObject({ code: 'SOCIAL_CONNECTION_PENDING', retryAfterSeconds: 5 });
    expect(await fixture.connectionsOf()).toEqual([]);
    // The finished list holds a second Page: the member picks.
    fixture.fake.simulateConnection({
      groupId: (await fixture.groupOf())!, platform: 'facebook', platformId: 'fb-user-seller', placementsSyncStatus: 'synced'
    });
    fixture.fake.setPlacements(profile.id, [
      { id: 'page-1', name: 'First Page', avatarUrl: null }, { id: 'page-2', name: 'Second Page', avatarUrl: null }
    ]);
    expect((await fixture.refresh(nonce)).body.code).toBe('SOCIAL_FACEBOOK_PAGE_CHOICE_REQUIRED');

    const failedSync = createFixture();
    const failed = await startFacebook(failedSync, {
      pages: [{ id: 'page-1', name: 'Only Page', avatarUrl: null }], placementsSyncStatus: 'failed'
    });
    expect((await failedSync.refresh(failed.nonce)).body.connectAttemptConsumed).toBe(true);
    expect(await failedSync.connectionsOf()).toEqual([expect.objectContaining({ externalAccountId: 'page-1' })]);
  });

  it('transfers only the Page the member chose, never another held Page', async () => {
    const fixture = createFixture();
    const holderA = await startFacebook(fixture, { userId: 'holder-a', pages: [{ id: 'page-1', name: 'Page One', avatarUrl: null }] });
    expect((await fixture.refresh(holderA.nonce, 'holder-a')).body.connectAttemptConsumed).toBe(true);
    const holderB = await startFacebook(fixture, { userId: 'holder-b', pages: [{ id: 'page-2', name: 'Page Two', avatarUrl: null }] });
    expect((await fixture.refresh(holderB.nonce, 'holder-b')).body.connectAttemptConsumed).toBe(true);
    const caller = await startFacebook(fixture, { userId: 'caller', pages: [
      { id: 'page-1', name: 'Page One', avatarUrl: null },
      { id: 'page-2', name: 'Page Two', avatarUrl: null }
    ] });
    expect((await fixture.refresh(caller.nonce, 'caller')).body.code).toBe('SOCIAL_FACEBOOK_PAGE_CHOICE_REQUIRED');
    const offered = await fixture.choosePage(caller.nonce, 'page-1', 'caller');
    expect(offered.body).toMatchObject({ code: 'SOCIAL_ACCOUNT_ALREADY_LINKED', transferAvailable: true });

    // Holder A lets go of page-1 before the caller confirms.
    await request(fixture.app).delete('/social-connections/FACEBOOK_REELS').set('x-postdee-user-id', 'holder-a').expect(200);
    const moved = await fixture.transfer(caller.nonce, 'caller');
    expect(moved.status).toBe(200);
    expect(await fixture.connectionsOf('caller')).toEqual([expect.objectContaining({ externalAccountId: 'page-1' })]);
    expect(await fixture.connectionsOf('holder-b')).toEqual([expect.objectContaining({ externalAccountId: 'page-2' })]);
    await expect(fixture.fake.getProfile(holderB.profile.id)).resolves.toMatchObject({ status: 'active' });
  });

  it('answers TRANSFER_CHANGED for a Facebook transfer that was never offered for a Page', async () => {
    const fixture = createFixture();
    const holder = await startFacebook(fixture, { userId: 'holder', pages: [{ id: 'page-1', name: 'Page One', avatarUrl: null }] });
    expect((await fixture.refresh(holder.nonce, 'holder')).body.connectAttemptConsumed).toBe(true);
    const caller = await startFacebook(fixture, { userId: 'caller', pages: [
      { id: 'page-1', name: 'Page One', avatarUrl: null }, { id: 'page-2', name: 'Page Two', avatarUrl: null }
    ] });
    const response = await fixture.transfer(caller.nonce, 'caller');
    expect(response.status).toBe(409);
    expect(response.body.code).toBe('SOCIAL_CONNECTION_TRANSFER_CHANGED');
    expect(await fixture.connectionsOf('holder')).toHaveLength(1);
  });

  it('checks the Page route nonce and attempt', async () => {
    const fixture = createFixture();
    expect((await fixture.choosePage('bad', 'page-1')).body.code).toBe('SOCIAL_CONNECTION_ATTEMPT_INVALID');
    expect((await fixture.choosePage('c'.repeat(43), 'page-1')).body.code).toBe('SOCIAL_CONNECTION_ATTEMPT_EXPIRED');
    const tiktok = await fixture.connect('TIKTOK');
    const wrongPlatform = await fixture.choosePage(tiktok.body.nonce, 'page-1');
    expect(wrongPlatform.status).toBe(400);
    expect(wrongPlatform.body.code).toBe('SOCIAL_CONNECTION_ATTEMPT_INVALID');
    // The Facebook-Reels-named path does not exist.
    expect((await request(fixture.app).post('/social-connections/FACEBOOK_REELS/page').send({})).status).toBe(404);
  });

  it('moves a chosen Page another member holds, after the transfer is confirmed', async () => {
    const fixture = createFixture();
    const holder = await startFacebook(fixture, { userId: 'holder', pages: [{ id: 'page-1', name: 'Shared Page', avatarUrl: null }] });
    expect((await fixture.refresh(holder.nonce, 'holder')).body.connectAttemptConsumed).toBe(true);
    const caller = await startFacebook(fixture, { userId: 'caller', pages: [
      { id: 'page-1', name: 'Shared Page', avatarUrl: null },
      { id: 'page-2', name: 'Own Page', avatarUrl: null }
    ] });
    expect((await fixture.refresh(caller.nonce, 'caller')).body.code).toBe('SOCIAL_FACEBOOK_PAGE_CHOICE_REQUIRED');
    const offered = await fixture.choosePage(caller.nonce, 'page-1', 'caller');
    expect(offered.status).toBe(409);
    expect(offered.body).toMatchObject({ code: 'SOCIAL_ACCOUNT_ALREADY_LINKED', transferAvailable: true, platform: 'FACEBOOK_REELS' });
    const moved = await fixture.transfer(caller.nonce, 'caller');
    expect(moved.status).toBe(200);
    expect(await fixture.connectionsOf('caller')).toEqual([expect.objectContaining({ externalAccountId: 'page-1', providerPlacementId: 'page-1' })]);
    expect(await fixture.connectionsOf('holder')).toEqual([]);
    await expect(fixture.fake.getProfile(holder.profile.id)).rejects.toMatchObject({ kind: 'not_found' });
  });
});

// 2026-12-10: Android may stop PostDee while the member authorizes in the
// browser, and the nonce lived only in the stopped screen. A refresh without
// it completes the caller's own live attempt when its profile is active and
// the account can simply be saved; every other outcome leaves the attempt
// for its nonce, exactly as before.
describe('PostProxy refresh without the nonce (the app lost it)', () => {
  const nonceHashOf = (nonce: string) => createHash('sha256').update(nonce).digest('hex');
  const attemptOf = (fixture: ReturnType<typeof createFixture>, nonce: string, userId = 'seller') =>
    fixture.store.getConnectAttempt({ userId, nonceHash: nonceHashOf(nonce) });
  const startFacebook = async (fixture: ReturnType<typeof createFixture>, {
    userId = 'seller', pages, placementsSyncStatus
  }: { userId?: string; pages: Array<{ id: string; name: string; avatarUrl: null }>; placementsSyncStatus?: string }) => {
    const started = await fixture.connect('FACEBOOK_REELS', { userId });
    const profile = fixture.fake.simulateConnection({
      groupId: (await fixture.groupOf(userId))!, platform: 'facebook', platformId: `fb-user-${userId}`,
      ...(placementsSyncStatus ? { placementsSyncStatus } : {})
    });
    fixture.fake.setPlacements(profile.id, pages);
    return started.body.nonce as string;
  };

  it.each([
    ['TIKTOK', 'tiktok'], ['YOUTUBE_SHORTS', 'youtube'], ['INSTAGRAM_REELS', 'instagram']
  ] as const)('completes a lost %s connect whose profile is active', async (platform, slug) => {
    const fixture = createFixture();
    const started = await fixture.connect(platform);
    const profile = fixture.fake.simulateConnection({
      groupId: (await fixture.groupOf())!, platform: slug, platformId: 'acct-1', name: 'Seller Shop'
    });
    // The return URL reached PostDee, but the app that held the nonce was stopped.
    await fixture.visitReturn(`attempt=${fixture.lastReturnToken()}&id=${profile.id}&platform_id=acct-1`).expect(200);
    const info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
    let plain: request.Response;
    try {
      plain = await fixture.refresh();
      expect(info).toHaveBeenCalledWith('Social connection trace', expect.stringContaining(
        `"action":"refresh","attempt":false,"platform":"${platform}","completedWithoutNonce":1,"status":200,"outcome":"completed_without_nonce"`
      ));
    } finally {
      info.mockRestore();
    }
    expect(plain.status).toBe(200);
    // The answer keeps its shape: no connectAttemptConsumed without a nonce.
    expect(Object.keys(plain.body).sort()).toEqual([
      'accountSetLimit', 'accountSetMax', 'accountSets', 'connections', 'multiAccountEnabled', 'status'
    ]);
    expect(plain.body.connections.find((status: { platform: string }) => status.platform === platform))
      .toMatchObject({ connected: true, displayName: 'Seller Shop', externalAccountId: 'acct-1' });
    expect(await fixture.connectionsOf()).toEqual([expect.objectContaining({
      platform, setNumber: 1, provider: 'POSTPROXY', postPeerAccountId: profile.id, externalAccountId: 'acct-1'
    })]);
    // The attempt is used up, as after a completion with the nonce.
    expect((await fixture.refresh(started.body.nonce)).body.code).toBe('SOCIAL_CONNECTION_ATTEMPT_EXPIRED');
  });

  it('saves into the attempt\'s own account set and lists nothing new for a plain refresh with nothing lost', async () => {
    const fixture = createFixture();
    await fixture.connectAccount('TIKTOK', 'tt-1', { setNumber: 1 });
    await fixture.connect('TIKTOK', { body: { setNumber: 2 } });
    fixture.fake.simulateConnection({ groupId: (await fixture.groupOf('seller', 2))!, platform: 'tiktok', platformId: 'tt-2' });
    expect((await fixture.refresh()).status).toBe(200);
    expect((await fixture.connectionsOf()).map(({ setNumber, externalAccountId }) => [setNumber, externalAccountId]))
      .toEqual([[1, 'tt-1'], [2, 'tt-2']]);
    const info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
    try {
      expect((await fixture.refresh()).status).toBe(200);
      expect(info).toHaveBeenCalledWith('Social connection trace', expect.stringContaining('"outcome":"reconciled"'));
    } finally {
      info.mockRestore();
    }
  });

  it('leaves waiting, abandoned and failed attempts for their nonce', async () => {
    let platformIdKnown = true;
    const fixture = createFixture({
      client: (fake) => ({
        ...fake,
        listProfiles: async (input) => (await fake.listProfiles(input)).map((profile) =>
          platformIdKnown ? profile : { ...profile, platformId: null })
      })
    });
    // A profile that is not active yet.
    const tiktok = await fixture.connect('TIKTOK');
    const tiktokProfile = fixture.fake.simulateConnection({
      groupId: (await fixture.groupOf())!, platform: 'tiktok', platformId: 'tt-1', status: 'expired'
    });
    // An active profile without its platform account id yet.
    const youtube = await fixture.connect('YOUTUBE_SHORTS');
    fixture.fake.simulateConnection({ groupId: (await fixture.groupOf())!, platform: 'youtube', platformId: 'yt-1' });
    platformIdKnown = false;
    // The member closed the sign-in page.
    const instagram = await fixture.connect('INSTAGRAM_REELS');
    await fixture.visitReturn(`attempt=${fixture.lastReturnToken()}&failure=true&error_code=user_abandoned`);

    const plain = await fixture.refresh();
    expect(plain.status).toBe(200);
    expect(await fixture.connectionsOf()).toEqual([]);
    for (const nonce of [tiktok.body.nonce, youtube.body.nonce, instagram.body.nonce]) {
      expect(await attemptOf(fixture, nonce)).toBeDefined();
    }
    // Each attempt still answers its nonce as before.
    expect((await fixture.refresh(youtube.body.nonce)).body.code).toBe('SOCIAL_CONNECTION_PENDING');
    expect((await fixture.refresh(instagram.body.nonce)).body).toMatchObject({ status: 'ok', connectAttemptConsumed: false });
    platformIdKnown = true;
    fixture.fake.setProfileStatus(tiktokProfile.id, 'active');
    expect((await fixture.refresh(tiktok.body.nonce)).body.connectAttemptConsumed).toBe(true);
  });

  // Staging and Production share one PostProxy account, so PostProxy may
  // refuse an account that sits in the other environment's group.
  it('ignores an account PostProxy keeps elsewhere quietly, leaving its attempt', async () => {
    const fixture = createFixture();
    const started = await fixture.connect('YOUTUBE_SHORTS');
    await fixture.visitReturn(`attempt=${fixture.lastReturnToken()}&failure=true&error_code=account_is_already_connected&platform_id=UC-1`);
    const plain = await fixture.refresh();
    expect(plain.status).toBe(200);
    expect(plain.body.status).toBe('ok');
    expect(await attemptOf(fixture, started.body.nonce)).toBeDefined();
    expect((await fixture.refresh(started.body.nonce)).body).toMatchObject({
      code: 'SOCIAL_ACCOUNT_ALREADY_LINKED', transferAvailable: false, linkedTo: 'ELSEWHERE'
    });
  });

  it('ignores an account another member saved quietly and keeps the transfer offer for the nonce', async () => {
    const fixture = createFixture();
    await fixture.connectAccount('TIKTOK', 'tt-shared', { userId: 'holder' });
    const started = await fixture.connect('TIKTOK', { userId: 'caller' });
    fixture.fake.simulateConnection({ groupId: (await fixture.groupOf('caller'))!, platform: 'tiktok', platformId: 'tt-shared' });
    const plain = await fixture.refresh(undefined, 'caller');
    expect(plain.status).toBe(200);
    expect(await fixture.connectionsOf('caller')).toEqual([]);
    expect(await fixture.connectionsOf('holder')).toHaveLength(1);
    expect(fixture.cancelPendingPlatformPosts).not.toHaveBeenCalled();
    const offered = await fixture.refresh(started.body.nonce, 'caller');
    expect(offered.body).toMatchObject({ code: 'SOCIAL_ACCOUNT_ALREADY_LINKED', transferAvailable: true, platform: 'TIKTOK' });
  });

  it('completes a Facebook account with one Page, and leaves a Page choice, syncing Pages and a held Page alone', async () => {
    const single = createFixture();
    await startFacebook(single, { pages: [{ id: 'page-1', name: 'Shop Page', avatarUrl: null }] });
    expect((await single.refresh()).status).toBe(200);
    expect(await single.connectionsOf()).toEqual([expect.objectContaining({
      platform: 'FACEBOOK_REELS', externalAccountId: 'page-1', providerPlacementId: 'page-1', displayName: 'Shop Page'
    })]);

    const choice = createFixture();
    const choiceNonce = await startFacebook(choice, { pages: [
      { id: 'page-1', name: 'Shop A', avatarUrl: null }, { id: 'page-2', name: 'Shop B', avatarUrl: null }
    ] });
    expect((await choice.refresh()).status).toBe(200);
    expect(await choice.connectionsOf()).toEqual([]);
    expect((await choice.refresh(choiceNonce)).body.code).toBe('SOCIAL_FACEBOOK_PAGE_CHOICE_REQUIRED');

    const syncing = createFixture();
    const syncingNonce = await startFacebook(syncing, {
      pages: [{ id: 'page-1', name: 'First Page', avatarUrl: null }], placementsSyncStatus: 'syncing'
    });
    expect((await syncing.refresh()).status).toBe(200);
    expect(await syncing.connectionsOf()).toEqual([]);
    expect((await syncing.refresh(syncingNonce)).body.code).toBe('SOCIAL_CONNECTION_PENDING');

    // Another member holds the only Page: nothing is saved and the attempt
    // keeps no note of a Page offered for a transfer.
    const held = createFixture();
    const holderNonce = await startFacebook(held, { userId: 'holder', pages: [{ id: 'page-1', name: 'Shared', avatarUrl: null }] });
    expect((await held.refresh(holderNonce, 'holder')).body.connectAttemptConsumed).toBe(true);
    const callerNonce = await startFacebook(held, { userId: 'caller', pages: [{ id: 'page-1', name: 'Shared', avatarUrl: null }] });
    expect((await held.refresh(undefined, 'caller')).status).toBe(200);
    expect(await held.connectionsOf('caller')).toEqual([]);
    expect((await attemptOf(held, callerNonce, 'caller'))?.providerResult).toBeUndefined();
    expect((await held.refresh(callerNonce, 'caller')).body).toMatchObject({
      code: 'SOCIAL_ACCOUNT_ALREADY_LINKED', transferAvailable: true, platform: 'FACEBOOK_REELS'
    });
  });

  it('leaves the re-authorization of the set\'s saved account for its nonce', async () => {
    const fixture = createFixture();
    const { profile } = await fixture.connectAccount('TIKTOK', 'tt-1', { name: 'Shop' });
    const again = await fixture.connect('TIKTOK');
    expect(fixture.fake.connectionRequests.at(-1)?.refreshConnection).toBe(true);
    expect((await fixture.refresh()).status).toBe(200);
    expect(await attemptOf(fixture, again.body.nonce)).toBeDefined();
    expect(await fixture.connectionsOf()).toEqual([expect.objectContaining({ postPeerAccountId: profile.id })]);
    expect((await fixture.refresh(again.body.nonce)).body.connectAttemptConsumed).toBe(true);
  });

  it('never completes an expired attempt, another member\'s, or one PostPeer issued', async () => {
    const fixture = createFixture();
    await fixture.connect('TIKTOK');
    fixture.fake.simulateConnection({ groupId: (await fixture.groupOf())!, platform: 'tiktok', platformId: 'tt-1' });
    // Another member's plain refresh.
    expect((await fixture.refresh(undefined, 'someone-else')).status).toBe(200);
    expect(await fixture.connectionsOf('someone-else')).toEqual([]);
    expect(await fixture.connectionsOf()).toEqual([]);
    // A PostPeer attempt into the same group id is not PostProxy's to finish.
    await fixture.store.beginConnectAttempt({
      userId: 'seller', platform: 'YOUTUBE_SHORTS', setNumber: 1, profileId: (await fixture.groupOf())!,
      nonceHash: nonceHashOf('d'.repeat(43)), expiresAt: '2026-11-22T01:20:00.000Z', baselineIntegrationIds: []
    });
    fixture.fake.simulateConnection({ groupId: (await fixture.groupOf())!, platform: 'youtube', platformId: 'yt-1' });
    // The TikTok attempt expires (10 minutes) before the member comes back.
    fixture.advance(10 * 60 * 1_000);
    expect((await fixture.refresh()).status).toBe(200);
    expect(await fixture.connectionsOf()).toEqual([]);
  });
});

describe('PostProxy disconnect', () => {
  it('deletes the PostProxy profile, then the row; a profile already gone is fine', async () => {
    const { connectAccount, fake, app, connectionsOf, connectClient } = createFixture();
    const tiktok = await connectAccount('TIKTOK', 'tt-1');
    const youtube = await connectAccount('YOUTUBE_SHORTS', 'yt-1');
    await request(app).delete('/social-connections/TIKTOK').expect(200);
    await expect(fake.getProfile(tiktok.profile.id)).rejects.toMatchObject({ kind: 'not_found' });
    await fake.deleteProfile(youtube.profile.id);
    await request(app).delete('/social-connections/YOUTUBE_SHORTS').expect(200);
    expect(await connectionsOf()).toEqual([]);
    expect(connectClient.disconnectIntegration).not.toHaveBeenCalled();
  });

  it('removes a legacy PostPeer row and its PostPeer integration, and cancels a pending attempt', async () => {
    const { store, app, connect, refresh, connectionsOf, connectClient, fake } = createFixture();
    await store.upsert({ userId: 'seller', platform: 'TIKTOK', postPeerAccountId: 'postpeer-int', externalAccountId: 'tt-1' });
    const started = await connect('TIKTOK');
    const callsBefore = fake.calls.length;
    await request(app).delete('/social-connections/TIKTOK').expect(200);
    expect(await connectionsOf()).toEqual([]);
    expect(connectClient.disconnectIntegration).toHaveBeenCalledWith({ integrationId: 'postpeer-int' });
    expect(fake.calls.slice(callsBefore)).toEqual([]);
    expect((await refresh(started.body.nonce)).body.code).toBe('SOCIAL_CONNECTION_ATTEMPT_EXPIRED');
  });

  it('removes a legacy PostPeer row even when PostPeer fails or cannot clean up (best effort)', async () => {
    const { store, app, connectionsOf, connectClient } = createFixture();
    vi.mocked(connectClient.disconnectIntegration!).mockRejectedValueOnce(new Error('PostPeer down'));
    await store.upsert({ userId: 'seller', platform: 'TIKTOK', postPeerAccountId: 'postpeer-int', externalAccountId: 'tt-1' });
    await request(app).delete('/social-connections/TIKTOK').expect(200);
    expect(await connectionsOf()).toEqual([]);

    // No PostPeer key: nothing is sent to PostPeer.
    vi.mocked(connectClient.disconnectIntegration!).mockClear();
    connectClient.supportsIntegrationCleanup = false;
    await store.upsert({ userId: 'seller', platform: 'YOUTUBE_SHORTS', postPeerAccountId: 'postpeer-yt', externalAccountId: 'yt-1' });
    await request(app).delete('/social-connections/YOUTUBE_SHORTS').expect(200);
    expect(await connectionsOf()).toEqual([]);
    expect(connectClient.disconnectIntegration).not.toHaveBeenCalled();
  });

  it('keeps the row when PostProxy cannot delete the profile', async () => {
    const { connectAccount, fake, app, connectionsOf } = createFixture();
    await connectAccount('TIKTOK', 'tt-1');
    fake.failNext(new PostProxyApiError({ operation: 'deleteProfile', status: 503, kind: 'unavailable' }));
    const response = await request(app).delete('/social-connections/TIKTOK');
    expect(response.status).toBe(502);
    expect(response.body.code).toBe('SOCIAL_CONNECTION_FAILED');
    expect(await connectionsOf()).toHaveLength(1);
  });
});

describe('PostProxy account changes cancel waiting posts', () => {
  it('disconnect cancels the account\'s waiting posts as failed; a legacy row and a failed disconnect do not', async () => {
    const { connectAccount, store, app, fake, cancelPendingPlatformPosts } = createFixture();
    const tiktok = await connectAccount('TIKTOK', 'tt-1');
    await request(app).delete('/social-connections/TIKTOK').expect(200);
    expect(cancelPendingPlatformPosts).toHaveBeenCalledWith({
      userId: 'seller', platform: 'TIKTOK', accountId: tiktok.profile.id, externalAccountId: 'tt-1', mode: 'fail'
    });

    cancelPendingPlatformPosts.mockClear();
    await store.upsert({ userId: 'seller', platform: 'TIKTOK', postPeerAccountId: 'postpeer-int', externalAccountId: 'tt-2' });
    await request(app).delete('/social-connections/TIKTOK').expect(200);
    await connectAccount('YOUTUBE_SHORTS', 'yt-1');
    fake.failNext(new PostProxyApiError({ operation: 'deleteProfile', status: 503, kind: 'unavailable' }));
    await request(app).delete('/social-connections/YOUTUBE_SHORTS').expect(502);
    expect(cancelPendingPlatformPosts).not.toHaveBeenCalled();
  });

  it('a slot saved with a different account cancels the previous account\'s waiting posts', async () => {
    const { connectAccount, connect, refresh, visitReturn, lastReturnToken, fake, groupOf, cancelPendingPlatformPosts } = createFixture();
    const first = await connectAccount('TIKTOK', 'tt-old');
    const started = await connect('TIKTOK');
    // PostProxy now holds another TikTok account in the set's group.
    await fake.deleteProfile(first.profile.id);
    const replacement = fake.simulateConnection({ groupId: (await groupOf())!, platform: 'tiktok', platformId: 'tt-new' });
    await visitReturn(`attempt=${lastReturnToken()}&id=${replacement.id}&platform_id=tt-new`).expect(200);

    expect((await refresh(started.body.nonce)).status).toBe(200);
    expect(cancelPendingPlatformPosts).toHaveBeenCalledWith({
      userId: 'seller', platform: 'TIKTOK', accountId: first.profile.id, externalAccountId: 'tt-old', mode: 'fail'
    });
  });

  it('re-authorizing the same account cancels nothing; a profile gone from the group cancels its posts', async () => {
    const { connectAccount, refresh, fake, cancelPendingPlatformPosts } = createFixture();
    await connectAccount('TIKTOK', 'tt-1');
    const youtube = await connectAccount('YOUTUBE_SHORTS', 'yt-1');
    await connectAccount('TIKTOK', 'tt-1');
    expect(cancelPendingPlatformPosts).not.toHaveBeenCalled();

    await fake.deleteProfile(youtube.profile.id);
    expect((await refresh()).status).toBe(200);
    expect(cancelPendingPlatformPosts).toHaveBeenCalledWith({
      userId: 'seller', platform: 'YOUTUBE_SHORTS', accountId: youtube.profile.id, externalAccountId: 'yt-1', mode: 'fail'
    });
  });

  it('a failing cancel never changes the connect answer', async () => {
    const { connectAccount, refresh, fake, cancelPendingPlatformPosts, connectionsOf } = createFixture();
    const youtube = await connectAccount('YOUTUBE_SHORTS', 'yt-1');
    cancelPendingPlatformPosts.mockRejectedValueOnce(new Error('post store down'));
    await fake.deleteProfile(youtube.profile.id);
    expect((await refresh()).status).toBe(200);
    expect(await connectionsOf()).toEqual([]);
  });
});

// Full code check 2026-12-23 (S6): a 200 list that leaves a profile out must
// not cost the member a working channel and its waiting posts.
describe('PostProxy refresh with a profile missing from the list', () => {
  const createPartialListFixture = (getProfile?: PostProxyClient['getProfile']) => {
    const unlisted = new Set<string>();
    const lookups: string[] = [];
    const fixture = createFixture({
      client: (fake) => ({
        ...fake,
        listProfiles: async (input) => (await fake.listProfiles(input)).filter(({ id }) => !unlisted.has(id)),
        getProfile: async (id) => {
          lookups.push(id);
          return (getProfile ?? fake.getProfile)(id);
        }
      })
    });
    return { ...fixture, unlisted, lookups };
  };
  const waitingPostsOf = (profileId: string, externalAccountId: string) =>
    expect.objectContaining({ accountId: profileId, externalAccountId, mode: 'fail' });

  it('keeps the channel and its posts when the profile still exists, and logs one line without ids', async () => {
    const { connectAccount, refresh, connectionsOf, unlisted, lookups, cancelPendingPlatformPosts } = createPartialListFixture();
    const tiktok = await connectAccount('TIKTOK', 'tt-1', { name: 'Shop' });
    await connectAccount('YOUTUBE_SHORTS', 'yt-1');
    unlisted.add(tiktok.profile.id);
    const before = await connectionsOf();
    const warnings = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    try {
      const response = await refresh();
      expect(response.status).toBe(200);
      expect(await connectionsOf()).toEqual(before);
      expect(cancelPendingPlatformPosts).not.toHaveBeenCalled();
      expect(lookups).toEqual([tiktok.profile.id]);
      expect(warnings.mock.calls).toEqual([['PostProxy list left out a saved profile', {
        code: 'SOCIAL_POSTPROXY_PROFILE_NOT_LISTED', platform: 'TIKTOK', reason: 'still_there'
      }]]);
    } finally {
      warnings.mockRestore();
    }
  });

  it.each([
    ['unavailable', new PostProxyApiError({ operation: 'getProfile', status: 503, kind: 'unavailable' })],
    ['rate_limited', new PostProxyApiError({ operation: 'getProfile', status: 429, kind: 'rate_limited' })],
    ['unauthorized', new PostProxyApiError({ operation: 'getProfile', status: 401, kind: 'unauthorized' })],
    ['timeout', new PostProxyRequestError({ operation: 'getProfile', kind: 'timeout' })],
    ['unknown', new Error('seller tt-1')]
  ])('keeps the channel and its posts when the lookup fails (%s), until a later refresh finds it gone', async (reason, error) => {
    let failing = true;
    const fixture = createPartialListFixture(async (id) => {
      if (failing) throw error;
      return fixture.fake.getProfile(id);
    });
    const { profile } = await fixture.connectAccount('TIKTOK', 'tt-1');
    await fixture.fake.deleteProfile(profile.id);
    const warnings = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    try {
      expect((await fixture.refresh()).status).toBe(200);
      expect(await fixture.connectionsOf()).toHaveLength(1);
      expect(fixture.cancelPendingPlatformPosts).not.toHaveBeenCalled();
      expect(fixture.lookups).toEqual([profile.id]);
      expect(warnings.mock.calls).toEqual([['PostProxy list left out a saved profile', {
        code: 'SOCIAL_POSTPROXY_PROFILE_NOT_LISTED', platform: 'TIKTOK', reason
      }]]);
    } finally {
      warnings.mockRestore();
    }

    failing = false;
    expect((await fixture.refresh()).status).toBe(200);
    expect(await fixture.connectionsOf()).toEqual([]);
    expect(fixture.cancelPendingPlatformPosts).toHaveBeenCalledWith(waitingPostsOf(profile.id, 'tt-1'));
  });

  it('disconnects a profile that now belongs to another group, and keeps one whose group is not named', async () => {
    let profileGroupId: string | undefined;
    const fixture = createPartialListFixture(async (id) => ({ ...await fixture.fake.getProfile(id), profileGroupId }));
    const { profile } = await fixture.connectAccount('TIKTOK', 'tt-1');
    fixture.unlisted.add(profile.id);
    const warnings = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    try {
      await fixture.refresh();
      expect(await fixture.connectionsOf()).toHaveLength(1);
      expect(fixture.cancelPendingPlatformPosts).not.toHaveBeenCalled();

      profileGroupId = 'grp_other';
      await fixture.refresh();
      expect(await fixture.connectionsOf()).toEqual([]);
      expect(fixture.cancelPendingPlatformPosts).toHaveBeenCalledWith(waitingPostsOf(profile.id, 'tt-1'));
    } finally {
      warnings.mockRestore();
    }
  });

  // An unlisted account whose sign-in expired must still ask for a reconnect.
  it('marks a kept channel by the status its lookup answers, without touching its posts', async () => {
    const { connectAccount, refresh, store, fake, unlisted, cancelPendingPlatformPosts } = createPartialListFixture();
    const { profile } = await connectAccount('TIKTOK', 'tt-1');
    unlisted.add(profile.id);
    fake.setProfileStatus(profile.id, 'expired');
    const warnings = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    try {
      await refresh();
      expect(await store.findPostProxyConnectionByProfileId!(profile.id))
        .toMatchObject({ providerDisconnectedAt: '2026-11-22T01:00:00.000Z' });
      fake.setProfileStatus(profile.id, 'active');
      await refresh();
      expect(await store.findPostProxyConnectionByProfileId!(profile.id)).not.toHaveProperty('providerDisconnectedAt');
      expect(cancelPendingPlatformPosts).not.toHaveBeenCalled();
    } finally {
      warnings.mockRestore();
    }
  });

  it('keeps a channel whose lookup answers another account, and logs that', async () => {
    const fixture = createPartialListFixture(async (id) => ({
      ...await fixture.fake.getProfile(id), platformId: 'tt-2', name: 'Other shop', status: 'expired'
    }));
    const { profile } = await fixture.connectAccount('TIKTOK', 'tt-1');
    fixture.unlisted.add(profile.id);
    const before = await fixture.connectionsOf();
    const warnings = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    try {
      await fixture.refresh();
      expect(await fixture.connectionsOf()).toEqual(before);
      expect(fixture.cancelPendingPlatformPosts).not.toHaveBeenCalled();
      expect(warnings.mock.calls[0]?.[1]).toMatchObject({ platform: 'TIKTOK', reason: 'account_changed' });
    } finally {
      warnings.mockRestore();
    }
  });

  it('removes a channel whose set has no group, without a lookup', async () => {
    const { connectAccount, refresh, store, connectionsOf, lookups } = createPartialListFixture();
    await connectAccount('TIKTOK', 'tt-1');
    await store.deletePostProxyGroup!({ userId: 'seller', setNumber: 1, groupId: 'grp_1' });
    await refresh();
    expect(await connectionsOf()).toEqual([]);
    expect(lookups).toEqual([]);
  });

  it('answers without waiting for a lookup that hangs, and keeps the channel', async () => {
    const { connectAccount, connectionsOf, store, fake } = createFixture();
    await connectAccount('TIKTOK', 'tt-1');
    const onAccountLeft = vi.fn(async () => undefined);
    const flow = createPostProxyConnectionFlow({
      settings: {
        client: { ...fake, listProfiles: async () => [], getProfile: () => new Promise(() => undefined) },
        publicApiBaseUrl: 'https://api.postdee.test', nameSecret: 'test-secret'
      },
      store, userStore: createUserStore(), now: () => new Date('2026-11-22T01:00:00.000Z'),
      findTransferableHolder: async () => undefined, onAccountLeft, profileLookupTimeoutMs: 10
    });
    const warnings = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    try {
      expect((await flow.refresh({ userId: 'seller' })).kind).toBe('ok');
      expect(await connectionsOf()).toHaveLength(1);
      expect(onAccountLeft).not.toHaveBeenCalled();
      expect(warnings.mock.calls[0]?.[1]).toMatchObject({ reason: 'timeout' });
    } finally {
      warnings.mockRestore();
    }
  });

  it('asks once per missing channel, and never when nothing is missing or the whole group is gone', async () => {
    const { connectAccount, refresh, fake, connectionsOf, lookups, cancelPendingPlatformPosts } = createPartialListFixture();
    const tiktok = await connectAccount('TIKTOK', 'tt-1');
    const youtube = await connectAccount('YOUTUBE_SHORTS', 'yt-1');
    await connectAccount('INSTAGRAM_REELS', 'ig-1');
    await refresh();
    expect(lookups).toEqual([]);

    await fake.deleteProfile(tiktok.profile.id);
    await fake.deleteProfile(youtube.profile.id);
    await refresh();
    expect([...lookups].sort()).toEqual([tiktok.profile.id, youtube.profile.id].sort());
    expect((await connectionsOf()).map(({ platform }) => platform)).toEqual(['INSTAGRAM_REELS']);

    lookups.length = 0;
    cancelPendingPlatformPosts.mockClear();
    await fake.deleteProfileGroup('grp_1');
    fake.failNext(new PostProxyApiError({ operation: 'listProfiles', status: 404, kind: 'not_found' }));
    await refresh();
    expect(await connectionsOf()).toEqual([]);
    expect(cancelPendingPlatformPosts).toHaveBeenCalledTimes(1);
    expect(lookups).toEqual([]);
  });
});

describe('PostProxy cleanup warnings on Connect channels', () => {
  const warn = async (store: SocialConnectionStore, setNumber: number, groupId: string) => {
    await store.savePostProxyGroup!({ userId: 'seller', setNumber, groupId });
    await store.updatePostProxyGroupCleanup!({
      userId: 'seller', setNumber, groupId, patch: {
        cleanupWarnedAt: '2026-11-22T00:00:00.000Z', cleanupWarnReason: 'SET_LOCKED', cleanupDeleteAfter: '2026-11-25T00:00:00.000Z'
      }
    });
  };

  it('lists the standing warnings, so members without notifications still see them', async () => {
    const { app, store } = createFixture({ groupCleanupWarningsEnabled: true });
    await store.savePostProxyGroup!({ userId: 'seller', setNumber: 1, groupId: 'grp_main' });
    await warn(store, 2, 'grp_extra');
    const response = await request(app).get('/social-connections').set('x-postdee-user-id', 'seller').expect(200);
    expect(response.body.cleanupWarnings).toEqual([
      { setNumber: 2, reason: 'set_locked', deleteAfter: '2026-11-25T00:00:00.000Z' }
    ]);
    // Another member's warnings stay theirs.
    const other = await request(app).get('/social-connections').set('x-postdee-user-id', 'other').expect(200);
    expect(other.body).not.toHaveProperty('cleanupWarnings');
  });

  it('lists nothing while the cleanup is not switched on', async () => {
    const { app, store } = createFixture();
    await warn(store, 2, 'grp_extra');
    const response = await request(app).get('/social-connections').set('x-postdee-user-id', 'seller').expect(200);
    expect(response.body).not.toHaveProperty('cleanupWarnings');
  });
});
describe('PostProxy accounts disconnected at the provider on Connect channels', () => {
  type Status = { platform: string; connected: boolean; reconnectRequired?: boolean; reconnectReason?: string };
  const statusOf = (statuses: Status[], platform: string) => statuses.find((status) => status.platform === platform)!;
  const listFor = async (app: express.Express, userId = 'seller') =>
    (await request(app).get('/social-connections').set('x-postdee-user-id', userId).expect(200)).body as {
      connections: Status[]; accountSets: Array<{ setNumber: number; connections: Status[] }>;
    };
  const markDisconnected = async (store: SocialConnectionStore, profileId: string, disconnectedAt: string | null = '2026-11-22T01:00:00.000Z') => {
    const connection = await store.findPostProxyConnectionByProfileId!(profileId);
    return store.setProviderDisconnected!({
      userId: connection!.userId, connectionId: connection!.id!, postPeerAccountId: profileId, disconnectedAt
    });
  };

  it('reads a marked account as reconnect needed, in the legacy list and in its set', async () => {
    const { app, store, connectAccount } = createFixture();
    const { profile: tiktok } = await connectAccount('TIKTOK', 'tt-1');
    const { profile: instagram } = await connectAccount('INSTAGRAM_REELS', 'ig-2', { setNumber: 2 });
    await markDisconnected(store, instagram.id);

    let listed = await listFor(app);
    expect(statusOf(listed.connections, 'TIKTOK')).not.toHaveProperty('reconnectRequired');
    expect(statusOf(listed.connections, 'INSTAGRAM_REELS')).toMatchObject({ connected: false });
    const setTwo = listed.accountSets.find((set) => set.setNumber === 2)!;
    expect(statusOf(setTwo.connections, 'INSTAGRAM_REELS')).toMatchObject({
      connected: true, reconnectRequired: true, reconnectReason: 'disconnected'
    });
    expect(JSON.stringify(listed)).not.toContain('providerDisconnectedAt');

    await markDisconnected(store, tiktok.id);
    listed = await listFor(app);
    for (const statuses of [listed.connections, listed.accountSets.find((set) => set.setNumber === 1)!.connections]) {
      expect(statusOf(statuses, 'TIKTOK')).toMatchObject({ reconnectRequired: true, reconnectReason: 'disconnected' });
      expect(statusOf(statuses, 'YOUTUBE_SHORTS')).not.toHaveProperty('reconnectRequired');
    }
    // Another member sees nothing of it.
    expect(JSON.stringify(await listFor(app, 'other'))).not.toContain('reconnectRequired');
  });

  it('keeps the plan-change reason, and adds none for a member who posts through PostPeer', async () => {
    let provider: 'POSTPEER' | 'POSTPROXY' = 'POSTPROXY';
    const { app, store, connectAccount } = createFixture({
      memberPosting: { read: async () => ({ plan: provider === 'POSTPEER' ? 'BASIC' : 'PRO', provider }) }
    });
    const { profile } = await connectAccount('TIKTOK', 'tt-1');
    await markDisconnected(store, profile.id);
    expect(statusOf((await listFor(app)).connections, 'TIKTOK'))
      .toMatchObject({ reconnectRequired: true, reconnectReason: 'disconnected' });

    provider = 'POSTPEER';
    const listed = await listFor(app);
    for (const statuses of [listed.connections, listed.accountSets[0]!.connections]) {
      expect(statusOf(statuses, 'TIKTOK')).toMatchObject({ reconnectRequired: true, reconnectReason: 'plan_changed' });
    }
  });

  it('a reconnect of the same profile clears the mark', async () => {
    const { app, store, connectAccount } = createFixture();
    const { profile } = await connectAccount('TIKTOK', 'tt-1');
    await markDisconnected(store, profile.id);

    // PostProxy reconnects in place: the same profile id comes back active.
    const again = await connectAccount('TIKTOK', 'tt-1');
    expect(again.profile.id).toBe(profile.id);
    expect(again.refreshed.body.connectAttemptConsumed).toBe(true);
    expect(statusOf((await listFor(app)).connections, 'TIKTOK')).not.toHaveProperty('reconnectRequired');
    expect(await store.findPostProxyConnectionByProfileId!(profile.id)).not.toHaveProperty('providerDisconnectedAt');
  });

  it('a refresh marks a profile that is not active and clears the mark once it is, without a push', async () => {
    const { app, store, fake, connectAccount, refresh, notifyConnectionMoved, cancelPendingPlatformPosts } = createFixture();
    const { profile } = await connectAccount('INSTAGRAM_REELS', 'ig-1', { name: 'Shop' });
    fake.setProfileStatus(profile.id, 'expired');
    const callsBefore = fake.calls.length;

    const marked = await refresh();
    expect(marked.status).toBe(200);
    expect(statusOf(marked.body.connections, 'INSTAGRAM_REELS'))
      .toMatchObject({ connected: true, reconnectRequired: true, reconnectReason: 'disconnected' });
    expect(await store.findPostProxyConnectionByProfileId!(profile.id))
      .toMatchObject({ providerDisconnectedAt: '2026-11-22T01:00:00.000Z', displayName: 'Shop' });
    // No extra PostProxy reads: the group's profile list is enough.
    expect(fake.calls.slice(callsBefore)).not.toContain('getProfile');

    // A rename while marked keeps the mark.
    fake.simulateConnection({ groupId: 'grp_1', platform: 'instagram', platformId: 'ig-1', name: 'Shop 2', status: 'inactive' });
    await refresh();
    expect(await store.findPostProxyConnectionByProfileId!(profile.id))
      .toMatchObject({ providerDisconnectedAt: '2026-11-22T01:00:00.000Z', displayName: 'Shop 2' });

    fake.setProfileStatus(profile.id, 'active');
    const cleared = await refresh();
    expect(statusOf(cleared.body.connections, 'INSTAGRAM_REELS')).not.toHaveProperty('reconnectRequired');
    expect(await store.findPostProxyConnectionByProfileId!(profile.id)).not.toHaveProperty('providerDisconnectedAt');
    expect(notifyConnectionMoved).not.toHaveBeenCalled();
    expect(cancelPendingPlatformPosts).not.toHaveBeenCalled();
  });

  it('a refresh still answers when the mark cannot be written', async () => {
    const { refresh, fake, connectAccount } = createFixture({
      wrapStore: (store) => ({ ...store, setProviderDisconnected: async () => { throw new Error('database unavailable'); } })
    });
    const { profile } = await connectAccount('TIKTOK', 'tt-1');
    fake.setProfileStatus(profile.id, 'inactive');

    expect((await refresh()).status).toBe(200);
  });
});

// Owner report 2026-12-06: a Google account without a YouTube channel ends a
// YouTube connect with nothing saved, and PostProxy documents no code for it.
// The trace keeps what PostProxy actually said, so the next such attempt shows
// which answer it is (only code-shaped values; never provider text).
describe('PostProxy connect trace codes', () => {
  const traceLines = (calls: unknown[][]) => calls
    .filter(([label]) => label === 'Social connection trace')
    .map(([, line]) => JSON.parse(String(line)) as Record<string, unknown>);

  const withTrace = async (run: (lines: () => Record<string, unknown>[]) => Promise<void>) => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
    try {
      await run(() => traceLines(info.mock.calls));
    } finally {
      info.mockRestore();
    }
  };

  it('logs an error_code PostProxy sent that PostDee does not know', async () => {
    await withTrace(async (lines) => {
      const { connect, refresh, visitReturn, lastReturnToken } = createFixture();
      const started = await connect('YOUTUBE_SHORTS');
      await visitReturn(`attempt=${lastReturnToken()}&failure=true&error_code=no_youtube_channel`).expect(200);
      const response = await refresh(started.body.nonce);
      expect(response.status).toBe(502);
      expect(response.body.code).toBe('SOCIAL_CONNECTION_FAILED');
      await vi.waitFor(() => expect(lines().filter((line) => line.action === 'refresh')).toHaveLength(1));
      expect(lines().find((line) => line.action === 'return')).toMatchObject({
        platform: 'YOUTUBE_SHORTS', outcome: 'return_recorded',
        providerError: 'unknown', providerErrorCode: 'no_youtube_channel'
      });
      expect(lines().find((line) => line.action === 'refresh')).toMatchObject({
        outcome: 'provider_failed', providerError: 'unknown'
      });
    });
  });

  it('does not repeat a known code and never logs text that is not a code', async () => {
    await withTrace(async (lines) => {
      const { connect, visitReturn, lastReturnToken } = createFixture();
      await connect('YOUTUBE_SHORTS');
      await visitReturn(`attempt=${lastReturnToken()}&failure=true&error_code=user_abandoned`).expect(200);
      await connect('YOUTUBE_SHORTS');
      await visitReturn(`attempt=${lastReturnToken()}&failure=true&error_code=${encodeURIComponent('Your <b>channel</b> seller@example.com')}`)
        .expect(200);
      await connect('YOUTUBE_SHORTS');
      await visitReturn(`attempt=${lastReturnToken()}&failure=true&error_code=${'x'.repeat(65)}`).expect(200);
      await connect('YOUTUBE_SHORTS');
      await visitReturn(`attempt=${lastReturnToken()}&failure=true`).expect(200);
      await vi.waitFor(() => expect(lines().filter((line) => line.action === 'return')).toHaveLength(4));
      const returns = lines().filter((line) => line.action === 'return');
      expect(returns[0]).toMatchObject({ providerError: 'user_abandoned' });
      expect(returns[0]).not.toHaveProperty('providerErrorCode');
      expect(returns[1]).toMatchObject({ providerError: 'unknown', providerErrorCode: 'unreadable' });
      expect(returns[2]).toMatchObject({ providerError: 'unknown', providerErrorCode: 'unreadable' });
      // failure=true with no code at all: nothing to report.
      expect(returns[3]).toMatchObject({ providerError: 'unknown' });
      expect(returns[3]).not.toHaveProperty('providerErrorCode');
      const all = JSON.stringify(lines());
      expect(all).not.toContain('channel</b>');
      expect(all).not.toContain('example.com');
      expect(all).not.toContain('x'.repeat(65));
    });
  });

  it('logs the profile status and inactive reason of a reported connection that cannot post', async () => {
    await withTrace(async (lines) => {
      const { connect, refresh, visitReturn, lastReturnToken, fake, groupOf, connectionsOf } = createFixture();
      const started = await connect('YOUTUBE_SHORTS');
      // Reported, but not listed yet.
      await visitReturn(`attempt=${lastReturnToken()}&id=prof_1&platform_id=UC-1`).expect(200);
      expect((await refresh(started.body.nonce)).body.code).toBe('SOCIAL_CONNECTION_PENDING');
      // Listed as inactive with a reason: will not become usable by waiting.
      fake.simulateConnection({
        groupId: (await groupOf())!, platform: 'youtube', platformId: 'UC-1',
        status: 'inactive', inactiveReason: 'no_channel'
      });
      const failed = await refresh(started.body.nonce);
      expect(failed.status).toBe(502);
      expect(failed.body.code).toBe('SOCIAL_CONNECTION_FAILED');
      expect(await connectionsOf()).toEqual([]);
      await vi.waitFor(() => expect(lines().filter((line) => line.action === 'refresh')).toHaveLength(2));
      const refreshes = lines().filter((line) => line.action === 'refresh');
      expect(refreshes[0]).toMatchObject({ outcome: 'pending', providerProfileStatus: 'missing' });
      expect(refreshes[0]).not.toHaveProperty('providerInactiveReason');
      expect(refreshes[1]).toMatchObject({
        outcome: 'provider_failed', providerProfileStatus: 'inactive', providerInactiveReason: 'no_channel'
      });
      expect(JSON.stringify(refreshes)).not.toContain('UC-1');
    });
  });

  it('logs the status of the attempt\'s profile when nothing was reported', async () => {
    await withTrace(async (lines) => {
      const { connect, refresh, fake, groupOf } = createFixture();
      const started = await connect('YOUTUBE_SHORTS');
      expect((await refresh(started.body.nonce)).body).toMatchObject({ connectAttemptConsumed: false });
      fake.simulateConnection({
        groupId: (await groupOf())!, platform: 'youtube', platformId: 'UC-2',
        status: 'expired', inactiveReason: 'Some long provider sentence'
      });
      expect((await refresh(started.body.nonce)).body).toMatchObject({ connectAttemptConsumed: false });
      await vi.waitFor(() => expect(lines().filter((line) => line.action === 'refresh')).toHaveLength(2));
      const refreshes = lines().filter((line) => line.action === 'refresh');
      expect(refreshes[0]).toMatchObject({ outcome: 'no_new_integration' });
      expect(refreshes[0]).not.toHaveProperty('providerProfileStatus');
      expect(refreshes[1]).toMatchObject({
        outcome: 'no_new_integration', providerProfileStatus: 'expired', providerInactiveReason: 'unreadable'
      });
    });
  });
});
