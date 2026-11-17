import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createAccountAwareAuthMiddleware, createApp } from './app.js';
import { readServerConfig } from './config/env.js';
import type { OwnerMutationCoordinator } from './modules/account/ownerMutationLock.js';
import { createRateLimitMiddleware, runInOrder } from './modules/security/rateLimit.js';

describe('API rate limiting', () => {
  it('rejects requests over the configured per-window limit with 429', async () => {
    const app = createApp({
      config: readServerConfig({ RATE_LIMIT_MAX_REQUESTS: '2' })
    });

    await request(app).get('/templates').expect(200);
    await request(app).get('/templates').expect(200);

    const limitedResponse = await request(app).get('/templates').expect(429);

    expect(limitedResponse.body).toEqual({
      status: 'error',
      code: 'RATE_LIMITED',
      message: 'Too many requests. Please try again shortly.'
    });
  });

  it('does not rate limit the health check endpoint', async () => {
    const app = createApp({
      config: readServerConfig({ RATE_LIMIT_MAX_REQUESTS: '1' })
    });

    await request(app).get('/health').expect(200);
    await request(app).get('/health').expect(200);
    await request(app).get('/health').expect(200);
  });

  it('counts the caller two hops back, whatever the edge address or a forged prefix', async () => {
    // A different account per request, so only the address-keyed limit applies.
    const app = createApp({
      config: readServerConfig({ RATE_LIMIT_MAX_REQUESTS: '2' })
    });

    await request(app)
      .get('/templates')
      .set('x-postdee-user-id', 'hop-account-1')
      .set('x-forwarded-for', '198.51.100.10, 203.0.113.42')
      .expect(200);
    await request(app)
      .get('/templates')
      .set('x-postdee-user-id', 'hop-account-2')
      .set('x-forwarded-for', '198.51.100.10, 203.0.113.43')
      .expect(200);
    const limitedResponse = await request(app)
      .get('/templates')
      .set('x-postdee-user-id', 'hop-account-3')
      .set('x-forwarded-for', '192.0.2.99, 198.51.100.10, 203.0.113.44')
      .expect(429);

    expect(limitedResponse.body.code).toBe('RATE_LIMITED');
    await request(app)
      .get('/templates')
      .set('x-postdee-user-id', 'hop-account-4')
      .set('x-forwarded-for', '198.51.100.11, 203.0.113.42')
      .expect(200);
  });

  it('keeps normal traffic under the default limit unaffected', async () => {
    const app = createApp();

    await request(app).get('/templates').expect(200);
    await request(app).get('/templates').expect(200);
  });
});

// Mock auth takes the account from x-postdee-user-id, so every request below
// comes from one address while the account changes.
describe('API rate limiting per account', () => {
  const generateCaption = (app: ReturnType<typeof createApp>, accountId: string) =>
    request(app)
      .post('/captions/generate')
      .set('x-postdee-user-id', accountId)
      .send({ productName: 'Test product', tone: 'friendly', platforms: ['TIKTOK'] });

  it('limits AI generation per account, not per address, and never counts the quota read', async () => {
    const app = createApp({ config: readServerConfig({}) });

    for (let index = 0; index < 60; index += 1) {
      const response = await generateCaption(app, 'rate-limit-account-a');
      expect(response.status).not.toBe(429);
    }
    const limited = await generateCaption(app, 'rate-limit-account-a');
    expect(limited.status).toBe(429);
    expect(limited.body.code).toBe('RATE_LIMITED');

    const otherAccount = await generateCaption(app, 'rate-limit-account-b');
    expect(otherAccount.status).not.toBe(429);

    const quota = await request(app).get('/captions/quota').set('x-postdee-user-id', 'rate-limit-account-a');
    expect(quota.status).not.toBe(429);
  });

  it('never counts a caption cancel toward the AI generation limit', async () => {
    const app = createApp({ config: readServerConfig({}) });

    for (let index = 0; index < 61; index += 1) {
      const response = await request(app)
        .post('/captions/generate-from-clip/cancel')
        .set('x-postdee-user-id', 'rate-limit-cancel-account')
        .send({ clientRequestId: 'rate-limit-cancel-0001' });
      expect(response.status).toBe(200);
      expect(response.body).toEqual({ status: 'ok', cancelled: false });
    }
    const generation = await generateCaption(app, 'rate-limit-cancel-account');
    expect(generation.status).not.toBe(429);
  });

  it('keeps reading social connections open after the write limit is reached', async () => {
    const app = createApp({ config: readServerConfig({}) });

    for (let index = 0; index < 30; index += 1) {
      const response = await request(app)
        .post('/social-connections/refresh')
        .set('x-postdee-user-id', 'rate-limit-social-account')
        .send({});
      expect(response.status).not.toBe(429);
    }
    const limited = await request(app)
      .post('/social-connections/refresh')
      .set('x-postdee-user-id', 'rate-limit-social-account')
      .send({});
    expect(limited.status).toBe(429);
    expect(limited.body.code).toBe('RATE_LIMITED');

    const read = await request(app).get('/social-connections').set('x-postdee-user-id', 'rate-limit-social-account');
    expect(read.status).not.toBe(429);
  });
});

describe('retired AI editing rate limit', () => {
  it('still limits the retired routes by address in front of the 410 answer', async () => {
    const app = createApp({ config: readServerConfig({}) });

    for (let index = 0; index < 60; index += 1) {
      const response = await request(app).post('/ai-edits/plan').set('x-postdee-user-id', `ai-edit-account-${index}`);
      expect(response.status).not.toBe(429);
    }
    const limited = await request(app).post('/ai-edits/plan').set('x-postdee-user-id', 'ai-edit-account-new');
    expect(limited.status).toBe(429);
    expect(limited.body.code).toBe('RATE_LIMITED');
  });

  it('counts the retired routes per caller address, not per edge address', async () => {
    const app = createApp({ config: readServerConfig({}) });

    for (let index = 0; index < 60; index += 1) {
      const response = await request(app)
        .post('/ai-edits/plan')
        .set('x-forwarded-for', `198.51.100.20, 203.0.113.${(index % 200) + 1}`);
      expect(response.status).not.toBe(429);
    }
    const limited = await request(app)
      .post('/ai-edits/plan')
      .set('x-forwarded-for', '198.51.100.20, 203.0.113.250');
    expect(limited.status).toBe(429);
    expect(limited.body.code).toBe('RATE_LIMITED');

    const otherCaller = await request(app)
      .post('/ai-edits/plan')
      .set('x-forwarded-for', '198.51.100.21, 203.0.113.1');
    expect(otherCaller.status).not.toBe(429);
  });
});

describe('proxy chain shape through the app', () => {
  it('resolves the caller at the cf-connecting-ip position', async () => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
    try {
      const app = createApp();

      await request(app)
        .get('/templates')
        .set('x-forwarded-for', '198.51.100.30, 203.0.113.50')
        .set('cf-connecting-ip', '198.51.100.30');

      const shape = info.mock.calls.find((call) => call[0] === 'Proxy chain shape');
      expect(shape).toBeDefined();
      const parsed = JSON.parse(String(shape?.[1])) as { resolved: number; edgeClient: Record<string, number> };
      expect(parsed.resolved).toBe(2);
      expect(parsed.edgeClient['cf-connecting-ip']).toBe(2);
    } finally {
      info.mockRestore();
    }
  });
});

// A limiter inside the auth chain answers before the account-aware wrapper
// takes the owner lock or runs the active-account check.
describe('account-aware auth with a refusing limiter', () => {
  it('does not take the owner lock or check the account when the limiter answers 429', async () => {
    const acquireMutation = vi.fn(async () => () => undefined);
    const assertOwnerActive = vi.fn(async () => undefined);
    const app = express();
    app.post(
      '/limited',
      createAccountAwareAuthMiddleware({
        authMiddleware: runInOrder(
          (_request, response, next) => {
            response.locals.authUser = { id: 'locked-account', provider: 'mock' };
            next();
          },
          createRateLimitMiddleware({ bucket: 'lock-test', windowMs: 60_000, maxRequests: 1, onLimited: () => undefined })
        ),
        ownerMutationLock: { acquireMutation, isActive: () => true } as unknown as OwnerMutationCoordinator,
        assertOwnerActive
      }),
      (_request, response) => { response.json({ status: 'ok' }); }
    );

    await request(app).post('/limited').expect(200);
    expect(acquireMutation).toHaveBeenCalledTimes(1);
    expect(assertOwnerActive).toHaveBeenCalledTimes(1);

    const limited = await request(app).post('/limited').expect(429);
    expect(limited.body.code).toBe('RATE_LIMITED');
    expect(acquireMutation).toHaveBeenCalledTimes(1);
    expect(assertOwnerActive).toHaveBeenCalledTimes(1);
  });
});

describe('global rate limit trace', () => {
  it('logs the first global refusal of a window once, without the address', async () => {
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    try {
      const app = createApp({ config: readServerConfig({ RATE_LIMIT_MAX_REQUESTS: '1' }) });

      await request(app).get('/templates').set('x-forwarded-for', '203.0.113.60').expect(200);
      await request(app).get('/templates').set('x-forwarded-for', '203.0.113.60').expect(429);
      await request(app).get('/templates').set('x-forwarded-for', '203.0.113.60').expect(429);

      const traces = warn.mock.calls.filter((call) => call[0] === 'Rate limit trace');
      expect(traces).toEqual([
        ['Rate limit trace', JSON.stringify({ bucket: 'global', keyedBy: 'address', limit: 1, windowSeconds: 60 })]
      ]);
    } finally {
      warn.mockRestore();
    }
  });
});

// Mobile networks put many customers behind one address. Every request below
// comes from the same caller address; mock sign-in reads the account from
// x-postdee-user-id, and the Bearer header marks the request as signed in.
describe('API rate limiting behind a shared address', () => {
  const sharedAddress = '198.51.100.70, 203.0.113.42';
  const signedIn = (app: ReturnType<typeof createApp>, accountId: string) =>
    request(app).get('/templates').set('x-forwarded-for', sharedAddress)
      .set('authorization', 'Bearer test-token').set('x-postdee-user-id', accountId);
  const anonymous = (app: ReturnType<typeof createApp>, path: string) =>
    request(app).get(path).set('x-forwarded-for', sharedAddress);

  it('gives each signed-in account its own limit instead of one limit for the address', async () => {
    const app = createApp({ config: readServerConfig({ RATE_LIMIT_MAX_REQUESTS: '2' }) });

    for (const account of ['network-a', 'network-b', 'network-c']) {
      await signedIn(app, account).expect(200);
      await signedIn(app, account).expect(200);
    }
    const limited = await signedIn(app, 'network-a').expect(429);

    expect(limited.body.code).toBe('RATE_LIMITED');
    await signedIn(app, 'network-d').expect(200);
  });

  it('still caps all signed-in traffic from one address, apart from anonymous requests', async () => {
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    try {
      const app = createApp({ config: readServerConfig({ RATE_LIMIT_MAX_REQUESTS: '2', RATE_LIMIT_ADDRESS_MAX_REQUESTS: '3' }) });

      await signedIn(app, 'ceiling-a').expect(200);
      await signedIn(app, 'ceiling-b').expect(200);
      await signedIn(app, 'ceiling-c').expect(200);
      await signedIn(app, 'ceiling-d').expect(429);
      await anonymous(app, '/templates').set('x-postdee-user-id', 'ceiling-e').expect(200);

      const traces = warn.mock.calls.filter((call) => call[0] === 'Rate limit trace');
      expect(traces).toEqual([
        ['Rate limit trace', JSON.stringify({ bucket: 'global-signed-in', keyedBy: 'address', limit: 3, windowSeconds: 60 })]
      ]);
    } finally {
      warn.mockRestore();
    }
  });

  it('gives store visitors the larger allowance, counted apart from API requests', async () => {
    const app = createApp({ config: readServerConfig({ RATE_LIMIT_MAX_REQUESTS: '1', RATE_LIMIT_ADDRESS_MAX_REQUESTS: '3' }) });

    await anonymous(app, '/p/missing-store').expect(404);
    await anonymous(app, '/p/missing-store/images/logo').expect(404);
    await anonymous(app, '/p/missing-store').expect(404);
    await anonymous(app, '/p/missing-store').expect(429);

    await anonymous(app, '/templates').expect(200);
    await anonymous(app, '/templates').expect(429);
  });

  it('counts every request on the short-link host as a store visit', async () => {
    const app = createApp({ config: readServerConfig({
      RATE_LIMIT_MAX_REQUESTS: '1', RATE_LIMIT_ADDRESS_MAX_REQUESTS: '2', PUBLIC_STORE_LINK_BASE_URL: 'https://postdee.link'
    }) });

    await anonymous(app, '/missing-store').set('host', 'postdee.link').expect(404);
    await anonymous(app, '/missing-store').set('host', 'postdee.link').expect(404);
    await anonymous(app, '/missing-store').set('host', 'postdee.link').expect(429);
  });
});
