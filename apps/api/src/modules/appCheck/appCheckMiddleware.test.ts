import express from 'express';
import request from 'supertest';
import { afterEach, describe, expect, it, vi } from 'vitest';

import type { AppCheckMode } from '../../config/env.js';
import {
  createAppCheckMiddleware,
  createAppCheckOutcomeRecorder,
  type AppCheckTrace
} from './appCheckMiddleware.js';
import { createAppCheckVerifier, type AppCheckVerifier } from './appCheckVerifier.js';

const androidAppId = '1:123456789012:android:0123456789abcdef';
const otherAppId = '1:123456789012:android:aaaaaaaaaaaaaaaa';
// Each fake token stands for one verifier result.
const validToken = 'fixture-valid-app-check-token';
const otherAppToken = 'fixture-other-app-check-token';
const rejectedToken = 'fixture-rejected-app-check-token';
const outageToken = 'fixture-outage-app-check-token';

const createFakeVerifier = () => createAppCheckVerifier({
  allowedAppIds: [androidAppId],
  checkToken: async (token) => {
    if (token === validToken) return { appId: androidAppId };
    if (token === otherAppToken) return { appId: otherAppId };
    if (token === outageToken) {
      throw Object.assign(new Error('App Check keys unavailable'), {
        code: 'app-check/invalid-argument',
        cause: Object.assign(new Error('getaddrinfo ENOTFOUND'), { code: 'key-fetch-error' })
      });
    }
    throw Object.assign(new Error('Decoding App Check token failed.'), { code: 'app-check/invalid-argument' });
  }
});

const setup = (mode: AppCheckMode, verifier: AppCheckVerifier = createFakeVerifier()) => {
  const traces: AppCheckTrace[] = [];
  const recorder = createAppCheckOutcomeRecorder({ logTrace: (trace) => traces.push(trace) });
  const report = vi.fn();
  const verify = vi.spyOn(verifier, 'verify');
  const reached = vi.fn();
  const app = express();
  // Stands in for the sign-in check, which always runs first.
  app.use((_request, response, next) => {
    response.locals.authUser = { id: 'seller-1', provider: 'firebase' };
    next();
  });
  app.use(createAppCheckMiddleware({ mode, verifier, recorder, report }));
  app.get('/posts', (_request, response) => {
    reached();
    response.json({ status: 'ok' });
  });
  const send = (token?: string) => {
    const pending = request(app).get('/posts');
    return token === undefined ? pending : pending.set('X-Firebase-AppCheck', token);
  };
  return { app, send, traces, recorder, report, verify, reached };
};

afterEach(() => {
  vi.restoreAllMocks();
});

describe('App Check middleware, off', () => {
  it('passes every request without checking anything', async () => {
    const { send, verify, traces, reached } = setup('off');

    await send().expect(200);
    await send(rejectedToken).expect(200);

    expect(verify).not.toHaveBeenCalled();
    expect(traces).toEqual([]);
    expect(reached).toHaveBeenCalledTimes(2);
  });
});

describe('App Check middleware, monitor', () => {
  it.each([
    ['valid', validToken, { outcome: 'valid', appId: androidAppId, platform: 'android' }],
    ['missing', undefined, { outcome: 'missing' }],
    ['invalid', rejectedToken, { outcome: 'invalid', reason: 'token' }],
    ['wrong app id', otherAppToken, { outcome: 'invalid', reason: 'app-id', appId: otherAppId, platform: 'android' }],
    ['unavailable', outageToken, { outcome: 'unavailable', reason: 'key-fetch' }]
  ])('records a %s token and always lets the request through', async (_name, token, expected) => {
    const { send, traces, recorder, report, reached } = setup('monitor');

    const response = await send(token).expect(200);

    expect(response.body).toEqual({ status: 'ok' });
    expect(reached).toHaveBeenCalledOnce();
    expect(traces).toEqual([{ mode: 'monitor', accountId: 'seller-1', ...expected }]);
    expect(recorder.readCounts()).toMatchObject({ [expected.outcome]: 1 });
    expect(report).not.toHaveBeenCalled();
  });

  it('does not call the verifier when the header is missing or blank', async () => {
    const { app, send, verify, recorder } = setup('monitor');

    await send().expect(200);
    await request(app).get('/posts').set('X-Firebase-AppCheck', '   ').expect(200);

    expect(verify).not.toHaveBeenCalled();
    expect(recorder.readCounts()).toMatchObject({ missing: 2, valid: 0, invalid: 0, unavailable: 0 });
  });

  it.each([
    ['rejects', async () => { throw new Error('bug'); }],
    ['throws', () => { throw new Error('bug'); }]
  ])('continues when a verifier unexpectedly %s', async (_name, verify) => {
    const verifier = { verify } as AppCheckVerifier;
    const { send, traces } = setup('monitor', verifier);

    await send(validToken).expect(200);

    expect(traces).toEqual([{ mode: 'monitor', outcome: 'unavailable', reason: 'error', accountId: 'seller-1' }]);
  });
});

describe('App Check middleware, enforce', () => {
  it('lets a valid token through', async () => {
    const { send, reached, report } = setup('enforce');

    await send(validToken).expect(200, { status: 'ok' });

    expect(reached).toHaveBeenCalledOnce();
    expect(report).not.toHaveBeenCalled();
  });

  it.each([
    ['missing', undefined],
    ['invalid', rejectedToken],
    ['wrong app id', otherAppToken]
  ])('refuses a %s token with 403 APP_NOT_VERIFIED', async (_name, token) => {
    const { send, reached, report } = setup('enforce');

    const response = await send(token).expect(403);

    expect(response.body).toEqual({
      status: 'error',
      code: 'APP_NOT_VERIFIED',
      message: 'This app could not be verified.'
    });
    expect(reached).not.toHaveBeenCalled();
    expect(report).not.toHaveBeenCalled();
  });

  it('lets the request through when verification is unavailable and reports it once per interval', async () => {
    let time = 1_000_000;
    const verifier = createFakeVerifier();
    const report = vi.fn();
    const app = express();
    app.use((_request, response, next) => {
      response.locals.authUser = { id: 'seller-1', provider: 'firebase' };
      next();
    });
    app.use(createAppCheckMiddleware({
      mode: 'enforce', verifier, report, now: () => time, reportIntervalMs: 60_000,
      recorder: createAppCheckOutcomeRecorder({ logTrace: () => undefined, now: () => time })
    }));
    app.get('/posts', (_request, response) => { response.json({ status: 'ok' }); });

    await request(app).get('/posts').set('X-Firebase-AppCheck', outageToken).expect(200);
    await request(app).get('/posts').set('X-Firebase-AppCheck', outageToken).expect(200);
    expect(report).toHaveBeenCalledOnce();
    expect(report).toHaveBeenCalledWith(expect.any(Error), { operation: 'appcheck.unavailable', method: 'GET' });
    expect(String(report.mock.calls[0]?.[0])).not.toContain(outageToken);

    time += 60_000;
    await request(app).get('/posts').set('X-Firebase-AppCheck', outageToken).expect(200);
    expect(report).toHaveBeenCalledTimes(2);
  });
});

describe('App Check outcome recorder', () => {
  it('counts every outcome but logs only the first few per outcome per hour, then a summary', () => {
    let time = Date.UTC(2026, 10, 25, 9, 0, 0);
    const logTrace = vi.fn();
    const logSummary = vi.fn();
    const recorder = createAppCheckOutcomeRecorder({ samplesPerOutcomePerHour: 2, logTrace, logSummary, now: () => time });

    for (let index = 0; index < 5; index += 1) recorder.record({ mode: 'monitor', outcome: 'missing' });
    recorder.record({ mode: 'monitor', outcome: 'valid', appId: androidAppId, platform: 'android' });

    expect(logTrace).toHaveBeenCalledTimes(3);
    expect(logSummary).not.toHaveBeenCalled();
    expect(recorder.readCounts()).toEqual({
      since: '2026-11-25T09:00:00.000Z', valid: 1, missing: 5, invalid: 0, unavailable: 0
    });

    time += 60 * 60 * 1000;
    recorder.record({ mode: 'monitor', outcome: 'missing' });

    expect(logSummary).toHaveBeenCalledWith({
      windowStartedAt: '2026-11-25T09:00:00.000Z',
      windowEndedAt: '2026-11-25T10:00:00.000Z',
      valid: 1, missing: 5, invalid: 0, unavailable: 0
    });
    // A new hour logs samples again.
    expect(logTrace).toHaveBeenCalledTimes(4);
    expect(recorder.readCounts()).toMatchObject({ missing: 6, valid: 1 });
  });
});

describe('App Check logging', () => {
  it('never writes the token to the log or to error monitoring', async () => {
    const lines: string[] = [];
    const capture = (...args: unknown[]) => { lines.push(args.map((value) => typeof value === 'string' ? value : JSON.stringify(value)).join(' ')); };
    for (const method of ['log', 'info', 'warn', 'error', 'debug'] as const) {
      vi.spyOn(console, method).mockImplementation(capture);
    }
    const report = vi.fn();
    for (const mode of ['monitor', 'enforce'] as const) {
      const app = express();
      app.use((_request, response, next) => {
        response.locals.authUser = { id: 'seller-1', provider: 'firebase' };
        next();
      });
      // The default recorder, which writes to the console.
      app.use(createAppCheckMiddleware({
        mode, verifier: createFakeVerifier(), recorder: createAppCheckOutcomeRecorder(), report
      }));
      app.get('/posts', (_request, response) => { response.json({ status: 'ok' }); });

      for (const token of [validToken, otherAppToken, rejectedToken, outageToken]) {
        await request(app).get('/posts').set('X-Firebase-AppCheck', token);
      }
    }

    expect(lines.length).toBeGreaterThan(0);
    expect(lines.some((line) => line.startsWith('App Check trace'))).toBe(true);
    const written = [...lines, ...report.mock.calls.map((call) => `${String(call[0])} ${JSON.stringify(call[1])}`)].join('\n');
    for (const token of [validToken, otherAppToken, rejectedToken, outageToken]) {
      expect(written).not.toContain(token);
    }
  });
});
