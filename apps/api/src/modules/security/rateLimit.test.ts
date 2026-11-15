import express, { type RequestHandler } from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createRateLimitMiddleware, runInOrder, type RateLimitEvent } from './rateLimit.js';

const createLimitedApp = (trustedProxyHops = 0) => {
  const app = express();
  app.set('trust proxy', trustedProxyHops);

  app.use(
    createRateLimitMiddleware({
      bucket: 'test',
      windowMs: 60_000,
      maxRequests: 2,
      now: () => Date.UTC(2026, 5, 27, 12, 0, 0)
    })
  );
  app.get('/limited', (_request, response) => response.json({ status: 'ok' }));

  return app;
};

describe('rate limit middleware', () => {
  it('limits repeated requests with a neutral public error', async () => {
    const app = createLimitedApp();

    await request(app).get('/limited').set('x-forwarded-for', '203.0.113.10').expect(200);
    await request(app).get('/limited').set('x-forwarded-for', '203.0.113.10').expect(200);
    const response = await request(app)
      .get('/limited')
      .set('x-forwarded-for', '203.0.113.10')
      .expect(429);

    expect(response.body).toEqual({
      status: 'error',
      code: 'RATE_LIMITED',
      message: 'Too many requests. Please try again shortly.'
    });
    expect(response.headers['retry-after']).toBe('60');
  });

  it('keeps separate buckets for different client addresses', async () => {
    const app = createLimitedApp(1);

    await request(app).get('/limited').set('x-forwarded-for', '203.0.113.11').expect(200);
    await request(app).get('/limited').set('x-forwarded-for', '203.0.113.11').expect(200);
    await request(app).get('/limited').set('x-forwarded-for', '203.0.113.12').expect(200);
  });

  it('ignores forged forwarding headers when no proxy is trusted', async () => {
    const app = createLimitedApp();
    await request(app).get('/limited').set('x-forwarded-for', '203.0.113.10').expect(200);
    await request(app).get('/limited').set('x-forwarded-for', '203.0.113.11').expect(200);
    await request(app).get('/limited').set('x-forwarded-for', '203.0.113.12').expect(429);
  });

  it('uses the nearest untrusted address behind one trusted proxy', async () => {
    const app = createLimitedApp(1);
    for (const [index, forgedAddress] of ['198.51.100.1', '198.51.100.2', '198.51.100.3'].entries()) {
      await request(app).get('/limited')
        .set('x-forwarded-for', `${forgedAddress}, 203.0.113.10`)
        .expect(index < 2 ? 200 : 429);
    }
  });

  it('shares a bucket for IPv6 addresses in the same subnet', async () => {
    const app = createLimitedApp(1);
    await request(app).get('/limited').set('x-forwarded-for', '2001:db8:abcd:1200::1').expect(200);
    await request(app).get('/limited').set('x-forwarded-for', '2001:db8:abcd:1200::2').expect(200);
    await request(app).get('/limited').set('x-forwarded-for', '2001:db8:abcd:1200::3').expect(429);
    await request(app).get('/limited').set('x-forwarded-for', '2001:db8:abcd:1300::1').expect(200);
  });
});

// Signs the request in from a test header, the way the real auth middleware
// leaves the account in response.locals before the limiter runs.
const signInFromHeader: RequestHandler = (request, response, next) => {
  const accountId = request.header('x-test-account');
  if (accountId) response.locals.authUser = { id: accountId, provider: 'mock' };
  next();
};

const createAccountLimitedApp = ({
  onLimited,
  counts
}: {
  onLimited?: (event: RateLimitEvent) => void;
  counts?: (request: express.Request) => boolean;
} = {}) => {
  const app = express();
  app.set('trust proxy', 1);
  app.use(signInFromHeader);
  app.use(
    createRateLimitMiddleware({
      bucket: 'test',
      windowMs: 60_000,
      maxRequests: 2,
      now: () => Date.UTC(2026, 10, 15, 12, 0, 0),
      onLimited: onLimited ?? (() => undefined),
      counts
    })
  );
  app.all('/limited', (_request, response) => response.json({ status: 'ok' }));
  return app;
};

const send = (app: express.Express, accountId: string | undefined, address: string, method: 'get' | 'post' = 'get') => {
  const pending = request(app)[method]('/limited').set('x-forwarded-for', address);
  return accountId ? pending.set('x-test-account', accountId) : pending;
};

describe('rate limit per account', () => {
  it('gives two accounts behind one address separate buckets', async () => {
    const app = createAccountLimitedApp();

    await send(app, 'account-a', '203.0.113.20').expect(200);
    await send(app, 'account-a', '203.0.113.20').expect(200);
    await send(app, 'account-a', '203.0.113.20').expect(429);
    await send(app, 'account-b', '203.0.113.20').expect(200);
  });

  it('shares one bucket for one account across addresses', async () => {
    const app = createAccountLimitedApp();

    await send(app, 'account-a', '203.0.113.21').expect(200);
    await send(app, 'account-a', '203.0.113.22').expect(200);
    await send(app, 'account-a', '203.0.113.23').expect(429);
  });

  it('keeps limiting a request without an account by its address', async () => {
    const app = createAccountLimitedApp();

    await send(app, undefined, '203.0.113.24').expect(200);
    await send(app, undefined, '203.0.113.24').expect(200);
    await send(app, undefined, '203.0.113.24').expect(429);
    // The address bucket and the account bucket never share a count.
    await send(app, 'account-a', '203.0.113.24').expect(200);
  });

  it('passes requests that do not count without counting or headers', async () => {
    const app = createAccountLimitedApp({ counts: (incoming) => incoming.method !== 'GET' });

    for (let index = 0; index < 5; index += 1) {
      const response = await send(app, 'account-a', '203.0.113.25').expect(200);
      expect(response.headers['ratelimit-limit']).toBeUndefined();
      expect(response.headers['ratelimit-remaining']).toBeUndefined();
      expect(response.headers['ratelimit-reset']).toBeUndefined();
    }
    const counted = await send(app, 'account-a', '203.0.113.25', 'post').expect(200);
    expect(counted.headers['ratelimit-remaining']).toBe('1');
  });

  it('reports the first refusal of a window once, without the account or address', async () => {
    const onLimited = vi.fn();
    const app = createAccountLimitedApp({ onLimited });

    await send(app, 'account-secret-7', '203.0.113.26').expect(200);
    await send(app, 'account-secret-7', '203.0.113.26').expect(200);
    await send(app, 'account-secret-7', '203.0.113.26').expect(429);
    await send(app, 'account-secret-7', '203.0.113.26').expect(429);
    await send(app, 'account-secret-7', '203.0.113.26').expect(429);

    expect(onLimited).toHaveBeenCalledTimes(1);
    expect(onLimited).toHaveBeenCalledWith({ bucket: 'test', keyedBy: 'account', limit: 2, windowSeconds: 60 });

    for (let index = 0; index < 3; index += 1) {
      await send(app, undefined, '203.0.113.27').expect(index < 2 ? 200 : 429);
    }
    expect(onLimited).toHaveBeenCalledTimes(2);
    expect(onLimited).toHaveBeenLastCalledWith({ bucket: 'test', keyedBy: 'address', limit: 2, windowSeconds: 60 });

    const serialized = JSON.stringify(onLimited.mock.calls);
    expect(serialized).not.toContain('account-secret-7');
    expect(serialized).not.toContain('203.0.113');
  });

  it('logs a refusal trace by default', async () => {
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    try {
      const app = express();
      app.set('trust proxy', 1);
      app.use(createRateLimitMiddleware({
        bucket: 'default-log',
        windowMs: 60_000,
        maxRequests: 1,
        now: () => Date.UTC(2026, 10, 15, 12, 0, 0)
      }));
      app.get('/limited', (_request, response) => response.json({ status: 'ok' }));

      await request(app).get('/limited').set('x-forwarded-for', '203.0.113.28').expect(200);
      await request(app).get('/limited').set('x-forwarded-for', '203.0.113.28').expect(429);

      expect(warn).toHaveBeenCalledTimes(1);
      expect(warn).toHaveBeenCalledWith(
        'Rate limit trace',
        JSON.stringify({ bucket: 'default-log', keyedBy: 'address', limit: 1, windowSeconds: 60 })
      );
    } finally {
      warn.mockRestore();
    }
  });
});

describe('runInOrder', () => {
  it('runs the handlers in order and then continues', async () => {
    const calls: string[] = [];
    const app = express();
    app.get(
      '/chain',
      runInOrder(
        (_request, _response, next) => { calls.push('first'); next(); },
        async (_request, _response, next) => { await Promise.resolve(); calls.push('second'); next(); }
      ),
      (_request, response) => { calls.push('route'); response.json({ status: 'ok' }); }
    );

    await request(app).get('/chain').expect(200);
    expect(calls).toEqual(['first', 'second', 'route']);
  });

  it('stops when a handler answers', async () => {
    const later = vi.fn();
    const app = express();
    app.get(
      '/chain',
      runInOrder(
        (_request, response) => { response.status(429).json({ code: 'RATE_LIMITED' }); },
        (_request, _response, next) => { later(); next(); }
      ),
      (_request, response) => { later(); response.json({ status: 'ok' }); }
    );

    const response = await request(app).get('/chain').expect(429);
    expect(response.body).toEqual({ code: 'RATE_LIMITED' });
    expect(later).not.toHaveBeenCalled();
  });

  it.each([
    ['passed to next', ((_request, _response, next) => { next(new Error('boom')); }) as RequestHandler],
    ['thrown', (() => { throw new Error('boom'); }) as RequestHandler],
    ['rejected', (async () => { await Promise.resolve(); throw new Error('boom'); }) as RequestHandler]
  ])('forwards an error %s exactly once', async (_label, failing) => {
    const outerNext = vi.fn();
    const later = vi.fn();
    const chain = runInOrder(failing, (_request, _response, next) => { later(); next(); });

    chain({} as express.Request, {} as express.Response, outerNext);
    await new Promise((resolve) => setTimeout(resolve, 10));

    expect(outerNext).toHaveBeenCalledTimes(1);
    expect(outerNext.mock.calls[0]?.[0]).toEqual(new Error('boom'));
    expect(later).not.toHaveBeenCalled();
  });

  it('forwards once when a handler both passes an error and rejects', async () => {
    const outerNext = vi.fn();
    const chain = runInOrder(async (_request, _response, next) => {
      next(new Error('first'));
      throw new Error('second');
    });

    chain({} as express.Request, {} as express.Response, outerNext);
    await new Promise((resolve) => setTimeout(resolve, 10));

    expect(outerNext).toHaveBeenCalledTimes(1);
    expect(outerNext.mock.calls[0]?.[0]).toEqual(new Error('first'));
  });
});
