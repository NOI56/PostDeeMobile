import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from './app.js';
import { readServerConfig } from './config/env.js';
import { createFakePostProxyClient } from './modules/postProxy/fakePostProxyClient.js';
import { createInMemorySocialConnectionStore } from './modules/socialConnections/socialConnectionStore.js';
import type { VideoStorage } from './modules/storage/videoStorage.js';
import { createFakeTikTokClient } from './modules/tikTok/fakeTikTokClient.js';
import { TikTokApiError, type TikTokScope } from './modules/tikTok/tikTokClient.js';
import { createInMemoryTikTokCredentialStore } from './modules/tikTok/tikTokCredentialStore.js';
import { createTikTokTokenBox } from './modules/tikTok/tikTokTokenBox.js';
import { tikTokAccessContext } from './modules/tikTok/tikTokTokenService.js';

// TIKTOK_PUBLISHER=direct: TikTok connects through PostDee's own TikTok app
// while the other platforms stay on PostProxy (both providers are fakes).
const tokenKey = Buffer.alloc(32, 7).toString('base64');
const directEnv = {
  SOCIAL_PUBLISHER: 'postproxy',
  POSTPROXY_API_KEY: 'postproxy-test-key',
  PUBLIC_API_BASE_URL: 'https://api.postdee.test',
  TIKTOK_PUBLISHER: 'direct',
  TIKTOK_CLIENT_KEY: 'sandbox-client-key',
  TIKTOK_CLIENT_SECRET: 'sandbox-client-secret',
  TIKTOK_TOKEN_KEY: tokenKey,
  TIKTOK_REDIRECT_URI: 'https://api.postdee.test/social-connections/tiktok/callback'
};

const videoStorage = (): VideoStorage => ({
  supportsOwnerCleanup: true,
  createUpload: vi.fn(),
  createDownloadAccess: vi.fn(),
  deleteVideo: vi.fn(async () => undefined),
  deleteAllVideosForOwner: vi.fn(async () => undefined)
});

type Status = {
  platform: string;
  connected: boolean;
  displayName?: string;
  reconnectRequired?: boolean;
  directPostPublicOnly?: boolean;
  inboxDraftCaptionIncluded?: boolean;
};

const createDirectApp = (env: Record<string, string> = {}) => {
  let clock = Date.parse('2026-11-26T00:00:00.000Z');
  const now = () => new Date(clock);
  const postProxy = createFakePostProxyClient();
  const tiktok = createFakeTikTokClient({ now });
  const socialConnectionStore = createInMemorySocialConnectionStore();
  const app = createApp({
    config: readServerConfig({ ...directEnv, ...env }),
    postProxyClient: postProxy,
    tikTokClient: tiktok,
    socialConnectionStore,
    videoStorage: videoStorage(),
    now
  });
  const credentials = createInMemoryTikTokCredentialStore({ socialConnectionStore });
  const tokenBox = createTikTokTokenBox({ key: tokenKey });
  const as = (userId: string) => ({
    connect: (body: Record<string, unknown> = { returnTarget: 'android-staging' }) =>
      request(app).post('/social-connections/TIKTOK/connect').set('x-postdee-user-id', userId).send(body),
    refresh: (nonce?: string) =>
      request(app).post('/social-connections/refresh').set('x-postdee-user-id', userId).send(nonce ? { nonce } : {}),
    list: () => request(app).get('/social-connections').set('x-postdee-user-id', userId)
  });
  const callback = (query: Record<string, string>) =>
    request(app).get(`/social-connections/tiktok/callback?${new URLSearchParams(query).toString()}`);
  // Connect, approve in TikTok, come back and refresh: the connected row.
  const connectTikTok = async (userId: string, openId: string, {
    displayName = 'Mina', scopes
  }: { displayName?: string; scopes?: TikTokScope[] } = {}) => {
    const issued = (await as(userId).connect().expect(200)).body as { connectUrl: string; nonce: string };
    const state = new URL(issued.connectUrl).searchParams.get('state')!;
    const { code } = tiktok.authorize({ openId, displayName, ...(scopes ? { scopes } : {}) });
    await callback({ code, state, scopes: (scopes ?? []).join(',') }).expect(302);
    return { ...issued, state, refreshed: await as(userId).refresh(issued.nonce) };
  };
  const tikTokRow = async (userId: string) =>
    (await socialConnectionStore.listConnections({ userId, platform: 'TIKTOK' }))[0];
  const accessTokenOf = async (userId: string) => {
    const row = await tikTokRow(userId);
    const credential = await credentials.getByConnection(row!.id!);
    return tokenBox.open(credential!.accessTokenSealed, tikTokAccessContext(userId, credential!.openId));
  };
  return {
    app, postProxy, tiktok, socialConnectionStore, credentials, as, callback, connectTikTok, tikTokRow, accessTokenOf,
    advance: (ms: number) => { clock += ms; }
  };
};

const tikTokStatus = (body: { connections: Status[] }) => body.connections.find(({ platform }) => platform === 'TIKTOK')!;

describe('TIKTOK_PUBLISHER=direct connections', () => {
  it('connects through the TikTok callback and completes only on the authenticated refresh', async () => {
    const { app, tiktok, credentials, as, callback, tikTokRow } = createDirectApp();
    const issued = await as('seller').connect().expect(200);
    expect(issued.headers['cache-control']).toBe('private, no-store');
    const connectUrl = new URL(issued.body.connectUrl);
    expect(connectUrl.origin + connectUrl.pathname).toBe('https://www.tiktok.com/v2/auth/authorize/');
    expect(connectUrl.searchParams.get('scope')).toBe('user.info.basic,video.publish,video.upload');
    const state = connectUrl.searchParams.get('state')!;
    expect(state).toMatch(/^[A-Za-z0-9_-]{43}$/);
    expect(issued.body.nonce).not.toBe(state);

    // Nothing from TikTok yet: today's "no new integration".
    const waiting = await as('seller').refresh(issued.body.nonce).expect(200);
    expect(waiting.body.connectAttemptConsumed).toBe(false);

    const { code } = tiktok.authorize({ openId: 'open-1', displayName: 'Mina' });
    const returned = await callback({ code, scopes: 'user.info.basic,video.publish,video.upload', state });
    expect(returned.status).toBe(302);
    expect(returned.headers.location).toBe('postdee-staging://social-connect/return');
    expect(returned.headers['cache-control']).toBe('no-store');
    expect(returned.headers['referrer-policy']).toBe('no-referrer');
    // The callback never exchanges the code.
    expect(tiktok.calls).toEqual([]);
    expect(await tikTokRow('seller')).toBeUndefined();

    const completed = await as('seller').refresh(issued.body.nonce).expect(200);
    expect(completed.body.connectAttemptConsumed).toBe(true);
    expect(tiktok.calls).toEqual(['exchangeCode', 'getUserInfo']);
    const status = tikTokStatus(completed.body);
    expect(status).toMatchObject({
      connected: true, displayName: 'Mina', directPostPublicOnly: false, inboxDraftCaptionIncluded: true
    });
    expect(status).not.toHaveProperty('reconnectRequired');
    expect(await tikTokRow('seller')).toMatchObject({
      provider: 'TIKTOK', postPeerAccountId: 'tiktok:open-1', externalAccountId: 'open-1', displayName: 'Mina'
    });
    const credential = await credentials.getByConnection((await tikTokRow('seller'))!.id!);
    expect(credential).toMatchObject({ userId: 'seller', openId: 'open-1', keyVersion: 1 });
    expect(credential!.scopes).toEqual(['user.info.basic', 'video.publish', 'video.upload']);
    // Sealed, never the plain tokens.
    expect(JSON.stringify(credential)).not.toMatch(/act_|rft_/);

    // The nonce is spent; readiness is ready; a plain refresh keeps the row.
    expect((await as('seller').refresh(issued.body.nonce)).body.code).toBe('SOCIAL_CONNECTION_ATTEMPT_EXPIRED');
    const readiness = await request(app).get('/social-connections/publishing-readiness').set('x-postdee-user-id', 'seller').expect(200);
    expect(readiness.body.connections.find(({ platform }: Status) => platform === 'TIKTOK')).toMatchObject({ state: 'ready' });
    const plain = await as('seller').refresh().expect(200);
    expect(tikTokStatus(plain.body)).toMatchObject({ connected: true, displayName: 'Mina' });
    expect(await tikTokRow('seller')).toBeDefined();
  });

  it.each([
    ['ios', 'postdee://social-connect/return'],
    ['ios-staging', 'postdee-staging://social-connect/return']
  ])('sends an iPhone %s attempt back to the app from the TikTok callback', async (returnTarget, location) => {
    const { tiktok, as, callback } = createDirectApp();
    const issued = await as('seller').connect({ returnTarget }).expect(200);
    const state = new URL(issued.body.connectUrl).searchParams.get('state')!;
    const { code } = tiktok.authorize({ openId: 'open-1', displayName: 'Mina' });
    const returned = await callback({ code, scopes: 'user.info.basic,video.publish,video.upload', state });
    expect(returned.status).toBe(302);
    expect(returned.headers.location).toBe(location);
    // The callback still only records the code; the refresh completes it.
    expect(tiktok.calls).toEqual([]);
    expect((await as('seller').refresh(issued.body.nonce).expect(200)).body.connectAttemptConsumed).toBe(true);
  });

  it('exchanges the code once when refreshes of one nonce race', async () => {
    const { tiktok, as, callback } = createDirectApp();
    const issued = (await as('seller').connect().expect(200)).body;
    const state = new URL(issued.connectUrl).searchParams.get('state')!;
    await callback({ code: tiktok.authorize({ openId: 'open-1' }).code, state }).expect(302);
    const answers = await Promise.all([as('seller').refresh(issued.nonce), as('seller').refresh(issued.nonce)]);
    // One completes; the other shares that answer or finds the nonce spent.
    expect(answers.some(({ status, body }) => status === 200 && body.connectAttemptConsumed === true)).toBe(true);
    for (const { status, body } of answers) {
      expect(status === 200 ? body.connectAttemptConsumed : body.code).toBe(status === 200 ? true : 'SOCIAL_CONNECTION_ATTEMPT_EXPIRED');
    }
    expect(tiktok.calls.filter((call) => call === 'exchangeCode')).toHaveLength(1);
  });

  it('cancels the attempt when the member declines in TikTok', async () => {
    const { tiktok, as, callback, tikTokRow } = createDirectApp();
    const issued = (await as('seller').connect({}).expect(200)).body;
    const state = new URL(issued.connectUrl).searchParams.get('state')!;
    // Without an Android return target the browser sees the bilingual page.
    const page = await callback({ error: 'access_denied', error_description: 'User denied', state }).expect(200);
    expect(page.headers['content-type']).toMatch(/^text\/html/);
    expect(page.headers['content-security-policy']).toContain("script-src 'none'");
    expect(page.text).toContain('กลับไปที่แอป PostDee ได้เลย');
    expect(page.text).not.toMatch(/PostProxy|PostPeer/);

    const cancelled = await as('seller').refresh(issued.nonce).expect(200);
    expect(cancelled.body.connectAttemptConsumed).toBe(false);
    expect((await as('seller').refresh(issued.nonce)).body.code).toBe('SOCIAL_CONNECTION_ATTEMPT_EXPIRED');
    expect(await tikTokRow('seller')).toBeUndefined();
    expect(tiktok.calls).toEqual([]);
  });

  it('answers the page without detail for an unknown or malformed state', async () => {
    const { callback } = createDirectApp();
    const queries: Record<string, string>[] = [{ code: 'code_x', state: 'A'.repeat(43) }, { code: 'code_x', state: 'short' }, {}];
    for (const query of queries) {
      const response = await callback(query).expect(200);
      expect(response.headers.location).toBeUndefined();
      expect(response.headers['cache-control']).toBe('no-store');
    }
  });

  it('refuses a connect without every permission and gives the grant back', async () => {
    const { tiktok, as, connectTikTok, tikTokRow } = createDirectApp();
    const { refreshed, nonce } = await connectTikTok('seller', 'open-1', { scopes: ['user.info.basic', 'video.publish'] });
    expect(refreshed.status).toBe(409);
    expect(refreshed.body).toMatchObject({ status: 'error', code: 'SOCIAL_TIKTOK_PERMISSIONS_MISSING' });
    expect(refreshed.body.message).toContain('TikTok');
    expect(tiktok.calls).toEqual(['exchangeCode', 'revokeAccessToken']);
    expect(await tikTokRow('seller')).toBeUndefined();
    // The spent attempt is gone.
    expect((await as('seller').refresh(nonce)).body.code).toBe('SOCIAL_CONNECTION_ATTEMPT_EXPIRED');
  });

  it('answers already linked without a transfer offer and revokes the fresh token', async () => {
    const { app, tiktok, as, connectTikTok, tikTokRow } = createDirectApp();
    expect((await connectTikTok('first', 'open-1')).refreshed.status).toBe(200);
    const calls = tiktok.calls.length;
    const { refreshed } = await connectTikTok('second', 'open-1', { displayName: 'Other' });
    expect(refreshed.status).toBe(409);
    expect(refreshed.body).toMatchObject({
      code: 'SOCIAL_ACCOUNT_ALREADY_LINKED', transferAvailable: false, linkedTo: 'ELSEWHERE'
    });
    expect(refreshed.body).not.toHaveProperty('platform');
    expect(tiktok.calls.slice(calls)).toEqual(['exchangeCode', 'getUserInfo', 'revokeAccessToken']);
    expect(await tikTokRow('second')).toBeUndefined();
    expect(await tikTokRow('first')).toMatchObject({ postPeerAccountId: 'tiktok:open-1' });

    // A live direct TikTok attempt is never transferred.
    const pending = (await as('second').connect().expect(200)).body;
    const transfer = await request(app).post('/social-connections/transfer').set('x-postdee-user-id', 'second')
      .send({ nonce: pending.nonce });
    expect(transfer.status).toBe(409);
    expect(transfer.body.code).toBe('SOCIAL_CONNECTION_TRANSFER_UNAVAILABLE');
    expect(await tikTokRow('first')).toBeDefined();
  });

  it('revokes the old grant when a different TikTok account replaces the slot', async () => {
    const { tiktok, connectTikTok, accessTokenOf, tikTokRow } = createDirectApp();
    await connectTikTok('seller', 'open-1');
    const oldToken = await accessTokenOf('seller');
    expect((await connectTikTok('seller', 'open-2', { displayName: 'Second' })).refreshed.status).toBe(200);
    expect(tiktok.isRevoked(oldToken)).toBe(true);
    expect(await tikTokRow('seller')).toMatchObject({ postPeerAccountId: 'tiktok:open-2', displayName: 'Second' });
    expect(tiktok.isRevoked(await accessTokenOf('seller'))).toBe(false);
  });

  it('revokes the grant on disconnect and removes the stored tokens with the row', async () => {
    const { app, tiktok, credentials, connectTikTok, accessTokenOf, tikTokRow } = createDirectApp();
    await connectTikTok('seller', 'open-1');
    const row = await tikTokRow('seller');
    const token = await accessTokenOf('seller');
    await request(app).delete('/social-connections/TIKTOK').set('x-postdee-user-id', 'seller').expect(200);
    expect(tiktok.isRevoked(token)).toBe(true);
    expect(await tikTokRow('seller')).toBeUndefined();
    expect(await credentials.getByConnection(row!.id!)).toBeUndefined();
  });

  it('still disconnects when TikTok is down', async () => {
    const { app, tiktok, connectTikTok, tikTokRow } = createDirectApp();
    await connectTikTok('seller', 'open-1');
    tiktok.failNext(new TikTokApiError({ operation: 'revokeAccessToken', status: 503, kind: 'unavailable' }));
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    try {
      await request(app).delete('/social-connections/TIKTOK').set('x-postdee-user-id', 'seller').expect(200);
      // Never a token in the log line.
      expect(JSON.stringify(warn.mock.calls)).not.toMatch(/act_|rft_|code_/);
    } finally { warn.mockRestore(); }
    expect(await tikTokRow('seller')).toBeUndefined();
  });

  it('revokes every TikTok grant on account deletion and never blocks it on TikTok', async () => {
    const { app, tiktok, connectTikTok, accessTokenOf, tikTokRow } = createDirectApp();
    await connectTikTok('leaver', 'open-1');
    const token = await accessTokenOf('leaver');
    await request(app).delete('/account').set('x-postdee-user-id', 'leaver').expect(200);
    expect(tiktok.isRevoked(token)).toBe(true);
    expect(await tikTokRow('leaver')).toBeUndefined();

    await connectTikTok('second', 'open-2');
    tiktok.failNext(new TikTokApiError({ operation: 'revokeAccessToken', status: 503, kind: 'unavailable' }));
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    try {
      await request(app).delete('/account').set('x-postdee-user-id', 'second').expect(200);
    } finally { warn.mockRestore(); }
    expect(await tikTokRow('second')).toBeUndefined();
  });

  it('reads real creator info and offers only SELF_ONLY until the app is audited', async () => {
    const { app, tiktok, connectTikTok } = createDirectApp({ TIKTOK_DIRECT_POST_ENABLED: 'true' });
    await connectTikTok('seller', 'open-1');
    tiktok.setCreatorInfo('open-1', { privacyLevelOptions: ['PUBLIC_TO_EVERYONE', 'FOLLOWER_OF_CREATOR', 'SELF_ONLY'] });
    const options = await request(app).get('/social-connections/TIKTOK/publishing-options')
      .set('x-postdee-user-id', 'seller').expect(200);
    expect(options.body.creatorInfo).toMatchObject({ creatorNickname: 'Mina', privacyLevelOptions: ['SELF_ONLY'] });
    expect(options.body.creatorInfoRevision).toEqual(expect.any(String));
    expect(tiktok.calls).toContain('queryCreatorInfo');

    // TikTok no longer offers private posts: nothing an unaudited app may use.
    tiktok.setCreatorInfo('open-1', { privacyLevelOptions: ['PUBLIC_TO_EVERYONE'] });
    const unavailable = await request(app).get('/social-connections/TIKTOK/publishing-options').set('x-postdee-user-id', 'seller');
    expect(unavailable.status).toBe(503);
    expect(unavailable.body.code).toBe('TIKTOK_CREATOR_INFO_UNAVAILABLE');
  });

  it('offers every privacy level TikTok allows once TIKTOK_APP_AUDITED=true', async () => {
    const { app, tiktok, connectTikTok } = createDirectApp({ TIKTOK_DIRECT_POST_ENABLED: 'true', TIKTOK_APP_AUDITED: 'true' });
    await connectTikTok('seller', 'open-1');
    tiktok.setCreatorInfo('open-1', { privacyLevelOptions: ['PUBLIC_TO_EVERYONE', 'SELF_ONLY'] });
    const options = await request(app).get('/social-connections/TIKTOK/publishing-options')
      .set('x-postdee-user-id', 'seller').expect(200);
    expect(options.body.creatorInfo.privacyLevelOptions).toEqual(['PUBLIC_TO_EVERYONE', 'SELF_ONLY']);
  });

  it('refreshes an expiring token with rotation, and a refused refresh token means reconnect', async () => {
    const { app, tiktok, credentials, connectTikTok, tikTokRow, advance } = createDirectApp({ TIKTOK_DIRECT_POST_ENABLED: 'true' });
    await connectTikTok('seller', 'open-1');
    const row = (await tikTokRow('seller'))!;
    const before = (await credentials.getByConnection(row.id!))!;
    // Within 5 minutes of the 2-hour expiry.
    advance(2 * 60 * 60 * 1000 - 4 * 60 * 1000);
    await request(app).get('/social-connections/TIKTOK/publishing-options').set('x-postdee-user-id', 'seller').expect(200);
    const after = (await credentials.getByConnection(row.id!))!;
    expect(tiktok.calls).toContain('refreshAccessToken');
    expect(after.refreshTokenSealed).not.toBe(before.refreshTokenSealed);
    expect(Date.parse(after.accessExpiresAt)).toBeGreaterThan(Date.parse(before.accessExpiresAt));

    advance(2 * 60 * 60 * 1000);
    tiktok.failNext(new TikTokApiError({ operation: 'refreshAccessToken', status: 400, kind: 'auth', code: 'invalid_grant' }));
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    let refused;
    try {
      refused = await request(app).get('/social-connections/TIKTOK/publishing-options').set('x-postdee-user-id', 'seller');
    } finally { warn.mockRestore(); }
    expect(refused.status).toBe(409);
    expect(refused.body.code).toBe('SOCIAL_ACCOUNT_RECONNECT_REQUIRED');
    expect(await credentials.getByConnection(row.id!)).toBeUndefined();
    const listed = await request(app).get('/social-connections').set('x-postdee-user-id', 'seller').expect(200);
    expect(tikTokStatus(listed.body)).toMatchObject({ connected: true, reconnectRequired: true });
    const readiness = await request(app).get('/social-connections/publishing-readiness').set('x-postdee-user-id', 'seller').expect(200);
    expect(readiness.body.connections.find(({ platform }: Status) => platform === 'TIKTOK'))
      .toMatchObject({ state: 'reconnect_required', reasonCode: 'PROVIDER_RECONNECT_REQUIRED' });
  });

  it('refuses a post to a direct TikTok account before anything is stored or charged', async () => {
    const { app, postProxy, connectTikTok } = createDirectApp();
    await connectTikTok('seller', 'open-1');
    const callsBefore = postProxy.calls.length;
    const post = await request(app).post('/posts').set('x-postdee-user-id', 'seller').set('x-postdee-phone-verified', 'true').send({
      caption: 'hello', videoS3Key: 'uploads/seller/clip/video.mp4', platforms: ['TIKTOK'], subscriptionPlan: 'PRO',
      platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } }
    });
    expect(post.status).toBe(503);
    expect(post.body).toMatchObject({ status: 'error', code: 'TIKTOK_PUBLISHING_UNAVAILABLE' });
    expect((await request(app).get('/posts').set('x-postdee-user-id', 'seller').expect(200)).body.posts).toEqual([]);
    const usage = await request(app).get('/billing/subscription')
      .set('x-postdee-user-id', 'seller').set('x-postdee-phone-verified', 'true').expect(200);
    expect(usage.body.subscription.usedPostsThisMonth).toBe(0);
    await app.locals.publishScheduler.runOnce();
    // The PostProxy outbox never received anything for TikTok.
    expect(postProxy.calls.slice(callsBefore).filter((call) => call !== 'listProfiles')).toEqual([]);
  });

  it('marks a TikTok account saved through PostProxy as needing a reconnect', async () => {
    const { app, socialConnectionStore, as } = createDirectApp();
    await socialConnectionStore.upsert({
      userId: 'seller', platform: 'TIKTOK', provider: 'POSTPROXY', postPeerAccountId: 'prof_tiktok', externalAccountId: 'tt-1'
    });
    expect(tikTokStatus((await as('seller').list().expect(200)).body)).toMatchObject({ connected: true, reconnectRequired: true });
    const post = await request(app).post('/posts').set('x-postdee-user-id', 'seller').send({
      caption: 'hello', videoS3Key: 'uploads/seller/clip/video.mp4', platforms: ['TIKTOK'], subscriptionPlan: 'PRO',
      platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } }
    });
    expect(post.status).toBe(409);
    expect(post.body.code).toBe('SOCIAL_ACCOUNT_RECONNECT_REQUIRED');
  });

  it('serves the callback on the short-link host too', async () => {
    const { app } = createDirectApp({ PUBLIC_STORE_LINK_BASE_URL: 'https://postdee.link' });
    const response = await request(app).get('/social-connections/tiktok/callback?state=unknown').set('Host', 'postdee.link');
    expect(response.status).toBe(200);
    expect(response.text).toContain('PostDee');
    // Other API routes stay hidden there.
    await request(app).get('/social-connections').set('Host', 'postdee.link').expect(404);
  });

  it('bounds the public callback at 300 visits per address per 10 minutes', async () => {
    const { callback } = createDirectApp();
    const response = await callback({ state: 'unknown' });
    expect(response.headers['ratelimit-limit']).toBe('300');
  });

  it('builds the refresh sweeper only in direct mode', () => {
    expect(createDirectApp().app.locals.tikTokRefreshSweeper).toBeDefined();
  });
});

describe('default TIKTOK_PUBLISHER=postproxy stays unchanged', () => {
  it('connects TikTok through PostProxy, has no TikTok callback and no sweeper', async () => {
    const fake = createFakePostProxyClient();
    const { TIKTOK_PUBLISHER: _a, TIKTOK_CLIENT_KEY: _b, TIKTOK_CLIENT_SECRET: _c, TIKTOK_TOKEN_KEY: _d,
      TIKTOK_REDIRECT_URI: _e, ...postProxyEnv } = directEnv;
    const app = createApp({
      config: readServerConfig(postProxyEnv),
      postProxyClient: fake,
      tikTokClient: createFakeTikTokClient(),
      socialConnectionStore: createInMemorySocialConnectionStore(),
      videoStorage: videoStorage()
    });
    const connect = await request(app).post('/social-connections/TIKTOK/connect').set('x-postdee-user-id', 'seller').send({}).expect(200);
    expect(connect.body.connectUrl).toBe('https://app.postproxy.dev/connect/grp_1/tiktok');
    expect((await request(app).get('/social-connections/tiktok/callback?state=x')).status).toBe(404);
    expect(app.locals.tikTokRefreshSweeper).toBeUndefined();
    const listed = await request(app).get('/social-connections').set('x-postdee-user-id', 'seller').expect(200);
    expect(tikTokStatus(listed.body)).toMatchObject({ directPostPublicOnly: true, inboxDraftCaptionIncluded: false });
  });
});
