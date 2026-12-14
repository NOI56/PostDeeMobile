import { createHmac } from 'node:crypto';

import request from 'supertest';
import { afterEach, beforeEach, describe, expect, it, vi, type MockInstance } from 'vitest';

import { createApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import { createInMemorySocialConnectionStore } from '../socialConnections/socialConnectionStore.js';
import { createFakePostProxyClient } from './fakePostProxyClient.js';
import { type PostProxyWebhookHandlers, verifyPostProxySignature } from './postProxyWebhookRoutes.js';
import { createInMemoryProviderWebhookEventStore, type ProviderWebhookEventStore } from './providerWebhookEventStore.js';

const secret = 'whsec_test_secret';
const nowMs = Date.parse('2026-11-22T08:00:00.000Z');
const nowSeconds = Math.floor(nowMs / 1000);

const sign = (rawBody: string, timestamp = nowSeconds, signingSecret = secret) =>
  createHmac('sha256', signingSecret).update(`${timestamp}.${rawBody}`).digest('hex');

const header = (rawBody: string, timestamp = nowSeconds, signingSecret = secret) =>
  `t=${timestamp},v1=${sign(rawBody, timestamp, signingSecret)}`;

const deliveryBody = (overrides: Record<string, unknown> = {}) => JSON.stringify({
  id: 'whevt_1',
  object: 'event',
  type: 'platform_post.published',
  created_at: '2026-11-22T08:00:00.000Z',
  data: { object: { post_id: 'post_1', profile_id: 'prof_1' } },
  ...overrides
});

const createWebhookApp = ({
  handlers = {},
  store = createInMemoryProviderWebhookEventStore(),
  webhookSecret = secret
}: {
  handlers?: PostProxyWebhookHandlers;
  store?: ProviderWebhookEventStore;
  webhookSecret?: string;
} = {}) => createApp({
  config: readServerConfig(webhookSecret ? { POSTPROXY_WEBHOOK_SECRET: webhookSecret } : {}),
  providerWebhookEventStore: store,
  postProxyWebhookHandlers: handlers,
  now: () => new Date(nowMs)
});

const post = (app: ReturnType<typeof createApp>, rawBody: string, signature?: string) => {
  const pending = request(app).post('/webhooks/postproxy').set('Content-Type', 'application/json');
  return (signature === undefined ? pending : pending.set('X-Postproxy-Signature', signature)).send(rawBody);
};

describe('POST /webhooks/postproxy', () => {
  let info: MockInstance<typeof console.info>;
  beforeEach(() => {
    info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
  });
  afterEach(() => {
    info.mockRestore();
  });

  it('accepts a signed delivery, calls its handler once and logs only type and id', async () => {
    const handler = vi.fn().mockResolvedValue(undefined);
    const app = createWebhookApp({ handlers: { 'platform_post.published': handler } });
    const body = deliveryBody();

    const response = await post(app, body, header(body));

    expect(response.status).toBe(200);
    expect(response.body).toEqual({ status: 'ok' });
    expect(handler).toHaveBeenCalledOnce();
    expect(handler).toHaveBeenCalledWith({
      id: 'whevt_1',
      type: 'platform_post.published',
      createdAt: '2026-11-22T08:00:00.000Z',
      data: { object: { post_id: 'post_1', profile_id: 'prof_1' } }
    });
    const logged = info.mock.calls.map((call) => call.join(' ')).join('\n');
    expect(logged).toContain('whevt_1');
    expect(logged).toContain('platform_post.published');
    expect(logged).not.toContain('post_1');
  });

  it('accepts any matching v1 signature among several', async () => {
    const body = deliveryBody();
    const app = createWebhookApp();
    const response = await post(app, body, `t=${nowSeconds},v1=${'0'.repeat(64)}, v1=${sign(body)}`);
    expect(response.status).toBe(200);
  });

  it('acknowledges an unhandled event type and marks it processed', async () => {
    const store = createInMemoryProviderWebhookEventStore();
    const app = createWebhookApp({ store });
    const body = deliveryBody({ type: 'post.imported' });

    expect((await post(app, body, header(body))).body).toEqual({ status: 'ok' });
    expect((await post(app, body, header(body))).body).toEqual({ status: 'duplicate' });
  });

  it.each([
    ['wrong secret', (body: string) => header(body, nowSeconds, 'other-secret')],
    ['missing header', () => undefined],
    ['malformed header', () => 'v1=abc'],
    ['non-hex signature', () => `t=${nowSeconds},v1=${'z'.repeat(64)}`],
    ['short signature', (body: string) => `t=${nowSeconds},v1=${sign(body).slice(0, 62)}`],
    ['two timestamps', (body: string) => `t=${nowSeconds},t=${nowSeconds},v1=${sign(body)}`],
    ['tampered body', () => header(deliveryBody({ type: 'other.event' }))]
  ])('rejects a %s with 401', async (_label, makeHeader) => {
    const handler = vi.fn();
    const app = createWebhookApp({ handlers: { 'platform_post.published': handler } });
    const body = deliveryBody();

    const response = await post(app, body, makeHeader(body));

    expect(response.status).toBe(401);
    expect(response.body.code).toBe('POSTPROXY_WEBHOOK_SIGNATURE_INVALID');
    expect(handler).not.toHaveBeenCalled();
  });

  it.each([
    ['stale', nowSeconds - 6 * 60 * 60 - 1],
    ['future', nowSeconds + 5 * 60 + 1]
  ])('rejects a %s timestamp with 401', async (_label, timestamp) => {
    const handler = vi.fn();
    const app = createWebhookApp({ handlers: { 'platform_post.published': handler } });
    const body = deliveryBody();

    const response = await post(app, body, header(body, timestamp));

    expect(response.status).toBe(401);
    expect(response.body.code).toBe('POSTPROXY_WEBHOOK_TIMESTAMP_INVALID');
    expect(handler).not.toHaveBeenCalled();
  });

  it('accepts timestamps inside the retry window', () => {
    const body = deliveryBody();
    for (const timestamp of [nowSeconds - 6 * 60 * 60, nowSeconds + 5 * 60]) {
      expect(verifyPostProxySignature({ header: header(body, timestamp), rawBody: body, secret, nowMs })).toBe('valid');
    }
  });

  it('answers a duplicate delivery without calling the handler again', async () => {
    const handler = vi.fn().mockResolvedValue(undefined);
    const app = createWebhookApp({ handlers: { 'platform_post.published': handler } });
    const body = deliveryBody();

    await post(app, body, header(body));
    // A retry may be signed again with a new timestamp; the body id decides.
    const retry = await post(app, body, header(body, nowSeconds - 60));

    expect(retry.status).toBe(200);
    expect(retry.body).toEqual({ status: 'duplicate' });
    expect(handler).toHaveBeenCalledOnce();
  });

  it('answers 500 when a handler fails, then processes the retry', async () => {
    const handler = vi.fn()
      .mockRejectedValueOnce(new Error('database busy'))
      .mockResolvedValueOnce(undefined);
    const app = createWebhookApp({ handlers: { 'platform_post.published': handler } });
    const body = deliveryBody();

    const failed = await post(app, body, header(body));
    expect(failed.status).toBe(500);
    expect(failed.body.code).toBe('POSTPROXY_WEBHOOK_HANDLER_FAILED');

    const retried = await post(app, body, header(body));
    expect(retried.status).toBe(200);
    expect(retried.body).toEqual({ status: 'ok' });

    const duplicate = await post(app, body, header(body));
    expect(duplicate.body).toEqual({ status: 'duplicate' });
    expect(handler).toHaveBeenCalledTimes(2);
  });

  it('answers 503 until the webhook secret is configured', async () => {
    const app = createWebhookApp({ webhookSecret: '' });
    const body = deliveryBody();

    const response = await post(app, body, header(body));

    expect(response.status).toBe(503);
    expect(response.body.code).toBe('POSTPROXY_WEBHOOK_NOT_CONFIGURED');
  });

  it.each([
    ['an array', '[]'],
    ['a missing id', JSON.stringify({ type: 'post.processed', data: {} })],
    ['an empty id', JSON.stringify({ id: ' ', type: 'post.processed', data: {} })],
    ['a numeric type', JSON.stringify({ id: 'whevt_1', type: 5, data: {} })],
    ['a non-object data', JSON.stringify({ id: 'whevt_1', type: 'post.processed', data: [] })],
    ['an overlong id', JSON.stringify({ id: 'w'.repeat(201), type: 'post.processed', data: {} })]
  ])('rejects %s payload with 400', async (_label, body) => {
    const app = createWebhookApp();
    const response = await post(app, body, header(body));
    expect(response.status).toBe(400);
    expect(response.body.code).toBe('POSTPROXY_WEBHOOK_PAYLOAD_INVALID');
  });

  it('answers 503 when the delivery cannot be recorded', async () => {
    const store: ProviderWebhookEventStore = {
      begin: vi.fn().mockRejectedValue(new Error('db down')),
      markProcessed: vi.fn(),
      purgeProcessed: vi.fn()
    };
    const app = createWebhookApp({ store });
    const body = deliveryBody();

    const response = await post(app, body, header(body));

    expect(response.status).toBe(503);
    expect(response.body.code).toBe('POSTPROXY_WEBHOOK_STORE_UNAVAILABLE');
  });
});

describe('POST /webhooks/postproxy profile events in the app', () => {
  let info: MockInstance<typeof console.info>;
  beforeEach(() => {
    info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
  });
  afterEach(() => {
    info.mockRestore();
  });

  const createProfileApp = async () => {
    const fake = createFakePostProxyClient();
    const group = await fake.createProfileGroup({ name: 'group', idempotencyKey: 'group-key' });
    const profile = fake.simulateConnection({ groupId: group.id, platform: 'instagram', platformId: 'ig-1', status: 'inactive' });
    const socialConnectionStore = createInMemorySocialConnectionStore();
    await socialConnectionStore.upsert({
      userId: 'seller-alert', platform: 'INSTAGRAM_REELS', provider: 'POSTPROXY', postPeerAccountId: profile.id,
      externalAccountId: 'ig-1', displayName: 'Shop'
    });
    const send = vi.fn(async () => ({ invalidTokens: [] }));
    const app = createApp({
      config: readServerConfig({
        POSTPROXY_WEBHOOK_SECRET: secret, SOCIAL_PUBLISHER: 'postproxy', POSTPROXY_API_KEY: 'postproxy-test-key',
        PUBLIC_API_BASE_URL: 'https://api.postdee.test'
      }),
      postProxyClient: fake,
      socialConnectionStore,
      providerWebhookEventStore: createInMemoryProviderWebhookEventStore(),
      supportPushSender: { send },
      now: () => new Date(nowMs)
    });
    await request(app).post('/devices').set('x-postdee-user-id', 'seller-alert')
      .send({ token: 'fcm-Token_123:APA91b-abc', platform: 'ANDROID', language: 'en' }).expect(200);
    return { app, fake, profile, socialConnectionStore, send };
  };

  const profileBody = (id: string, type: string, object: Record<string, unknown>) => JSON.stringify({
    id, object: 'event', type, created_at: '2026-11-22T08:00:00.000Z', data: { object }
  });

  it('marks the account, pushes once and logs no profile or member', async () => {
    const { app, profile, socialConnectionStore, send } = await createProfileApp();
    const disconnected = (id: string, origin: string) => profileBody(id, 'profile.disconnected', {
      id: profile.id, name: 'Shop', platform: 'instagram', profile_group_id: 'grp_1', status: 'disconnected',
      uid: 'ig-1', platform_id: 'ig-1', username: 'shop', origin, error: 'Token revoked', error_details: {}
    });

    const userRemoved = disconnected('whevt_prof00', 'user');
    expect((await post(app, userRemoved, header(userRemoved))).body).toEqual({ status: 'ok' });
    expect(send).not.toHaveBeenCalled();

    const first = disconnected('whevt_prof01', 'automated');
    expect((await post(app, first, header(first))).body).toEqual({ status: 'ok' });
    // PostProxy may send the same disconnect again under a new event id.
    const second = disconnected('whevt_prof02', 'automated');
    expect((await post(app, second, header(second))).body).toEqual({ status: 'ok' });

    expect(send).toHaveBeenCalledOnce();
    expect(send).toHaveBeenCalledWith({
      tokens: ['fcm-Token_123:APA91b-abc'],
      title: 'Instagram disconnected',
      body: 'Your Instagram account "Shop" lost its connection. Tap to reconnect it so your scheduled posts go out on time.',
      data: { userId: 'seller-alert', type: 'social_connection_disconnected', platform: 'INSTAGRAM_REELS', setNumber: '1' }
    });
    expect(await socialConnectionStore.findPostProxyConnectionByProfileId!(profile.id))
      .toMatchObject({ providerDisconnectedAt: '2026-11-22T08:00:00.000Z' });
    const listed = await request(app).get('/social-connections').set('x-postdee-user-id', 'seller-alert').expect(200);
    expect(listed.body.connections.find((status: { platform: string }) => status.platform === 'INSTAGRAM_REELS'))
      .toMatchObject({ connected: true, reconnectRequired: true, reconnectReason: 'disconnected' });
    const logged = info.mock.calls.map((call) => call.join(' ')).join('\n');
    expect(logged).toContain('profile.disconnected');
    expect(logged).not.toContain(profile.id);
    expect(logged).not.toContain('seller-alert');
  });

  it('keeps the publishing result handlers next to the profile ones', async () => {
    const { app } = await createProfileApp();
    const body = deliveryBody({ id: 'whevt_post01' });

    expect((await post(app, body, header(body))).body).toEqual({ status: 'ok' });

    const logged = info.mock.calls.map((call) => call.join(' ')).join('\n');
    expect(logged).toContain('"type":"platform_post.published","deliveryId":"whevt_post01","outcome":"processed"');
  });

  it('acknowledges a profile of the other environment without a push', async () => {
    const { app, send } = await createProfileApp();
    const body = profileBody('whevt_prof03', 'profile.disconnected', {
      id: 'prof_other_environment', platform: 'tiktok', origin: 'automated'
    });

    const response = await post(app, body, header(body));

    expect(response.status).toBe(200);
    expect(response.body).toEqual({ status: 'ok' });
    expect(send).not.toHaveBeenCalled();
  });

  it('clears the mark on profile.connected once the profile is active again', async () => {
    const { app, fake, profile, socialConnectionStore, send } = await createProfileApp();
    const disconnected = profileBody('whevt_prof04', 'profile.disconnected', {
      id: profile.id, platform: 'instagram', origin: 'automated'
    });
    await post(app, disconnected, header(disconnected)).expect(200);
    fake.setProfileStatus(profile.id, 'active');
    const connected = profileBody('whevt_prof05', 'profile.connected', { id: profile.id, platform: 'instagram', status: 'active' });

    expect((await post(app, connected, header(connected))).body).toEqual({ status: 'ok' });

    expect(await socialConnectionStore.findPostProxyConnectionByProfileId!(profile.id)).not.toHaveProperty('providerDisconnectedAt');
    expect(send).toHaveBeenCalledOnce();
  });

  it('answers 500 while the profile cannot be read, so PostProxy delivers again', async () => {
    const { app, fake, profile, send } = await createProfileApp();
    const body = profileBody('whevt_prof06', 'profile.disconnected', { id: profile.id, origin: 'automated' });
    fake.failNext(new Error('PostProxy unavailable'));

    expect((await post(app, body, header(body))).status).toBe(500);
    expect(send).not.toHaveBeenCalled();
    expect((await post(app, body, header(body))).body).toEqual({ status: 'ok' });
    expect(send).toHaveBeenCalledOnce();
  });
});
