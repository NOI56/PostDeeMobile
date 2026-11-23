import { createHmac } from 'node:crypto';

import request from 'supertest';
import { afterEach, beforeEach, describe, expect, it, vi, type MockInstance } from 'vitest';

import { createApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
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
