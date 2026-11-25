import request from 'supertest';
import { afterEach, describe, expect, it, vi } from 'vitest';

import { createApp } from './app.js';
import { readServerConfig } from './config/env.js';
import { createMemoryTrialAccessStore } from './modules/admin/trialAccess.js';
import { createAppCheckOutcomeRecorder, type AppCheckTrace } from './modules/appCheck/appCheckMiddleware.js';
import { createAppCheckVerifier } from './modules/appCheck/appCheckVerifier.js';
import type { FirebaseTokenVerifier } from './modules/auth/authTypes.js';

const androidAppId = '1:123456789012:android:0123456789abcdef';
const otherAppId = '1:123456789012:ios:aaaaaaaaaaaaaaaa';
const validToken = 'fixture-valid-app-check-token';
const otherAppToken = 'fixture-other-app-check-token';
const rejectedToken = 'fixture-rejected-app-check-token';
const outageToken = 'fixture-outage-app-check-token';

const appCheckEnv = (mode: 'monitor' | 'enforce') => ({
  APP_CHECK_MODE: mode,
  APP_CHECK_ALLOWED_APP_IDS: androidAppId,
  FIREBASE_PROJECT_ID: 'postdee-test',
  FIREBASE_SERVICE_ACCOUNT_JSON: '{"project_id":"postdee-test"}'
});

// Stands in for Firebase Admin verifyToken, so no request reaches Google.
const createFakeAppCheck = () => {
  const checkToken = vi.fn(async (token: string) => {
    if (token === validToken) return { appId: androidAppId };
    if (token === otherAppToken) return { appId: otherAppId };
    if (token === outageToken) {
      throw Object.assign(new Error('App Check keys unavailable'), {
        code: 'app-check/invalid-argument',
        cause: Object.assign(new Error('getaddrinfo ENOTFOUND'), { code: 'key-fetch-error' })
      });
    }
    throw Object.assign(new Error('Decoding App Check token failed.'), { code: 'app-check/invalid-argument' });
  });
  return { checkToken, verifier: createAppCheckVerifier({ checkToken, allowedAppIds: [androidAppId] }) };
};

// Signed-in Firebase users: the bearer token is the account id.
const firebaseVerifier: FirebaseTokenVerifier = {
  verifyIdToken: async (token) => ({
    id: token, provider: 'firebase', authenticatedAtSeconds: Math.floor(Date.now() / 1000)
  })
};

const createFirebaseApp = (mode: 'monitor' | 'enforce', env: Record<string, string> = {}) => {
  const appCheck = createFakeAppCheck();
  const traces: AppCheckTrace[] = [];
  const app = createApp({
    config: readServerConfig({ AUTH_PROVIDER: 'firebase', ...appCheckEnv(mode), ...env }),
    firebaseVerifier,
    appCheckVerifier: appCheck.verifier,
    appCheckOutcomes: createAppCheckOutcomeRecorder({ logTrace: (trace) => traces.push(trace) })
  });
  return { app, checkToken: appCheck.checkToken, traces };
};

const signedInRoutes = [
  '/auth/me', '/templates', '/posts', '/billing/subscription', '/billing/addons', '/social-connections',
  '/link-in-bio', '/captions/quota', '/channel-presets', '/support/chat'
];

afterEach(() => {
  vi.restoreAllMocks();
});

describe('App Check wiring, off', () => {
  it('adds nothing to the request flow by default', async () => {
    const appCheck = createFakeAppCheck();
    const app = createApp({ config: readServerConfig({}), appCheckVerifier: appCheck.verifier });

    await request(app).get('/templates').expect(200);
    await request(app).get('/templates').set('X-Firebase-AppCheck', rejectedToken).expect(200);

    expect(appCheck.checkToken).not.toHaveBeenCalled();
    expect(app.locals.appCheckOutcomes).toBeUndefined();
  });
});

describe('App Check wiring, enforce', () => {
  it('checks sign-in first, so a request without a sign-in token still answers 401', async () => {
    const { app, checkToken } = createFirebaseApp('enforce');

    const response = await request(app).get('/templates').set('X-Firebase-AppCheck', validToken).expect(401);

    expect(response.body.code).toBeUndefined();
    expect(checkToken).not.toHaveBeenCalled();
  });

  it.each(signedInRoutes)('guards signed-in route %s', async (path) => {
    const { app } = createFirebaseApp('enforce');

    const refused = await request(app).get(path).set('Authorization', 'Bearer seller-a').expect(403);
    expect(refused.body).toEqual({ status: 'error', code: 'APP_NOT_VERIFIED', message: 'This app could not be verified.' });

    const allowed = await request(app).get(path).set('Authorization', 'Bearer seller-a').set('X-Firebase-AppCheck', validToken);
    expect(allowed.body.code).not.toBe('APP_NOT_VERIFIED');
    expect(allowed.status).not.toBe(403);
  });

  it.each([
    ['an invalid token', rejectedToken, 403],
    ['a token from an app outside the allowed list', otherAppToken, 403],
    ['a token while verification is unavailable', outageToken, 200],
    ['a valid token', validToken, 200]
  ])('answers %s with %i', async (_name, token, status) => {
    const { app } = createFirebaseApp('enforce');

    await request(app).get('/templates').set('Authorization', 'Bearer seller-a').set('X-Firebase-AppCheck', token)
      .expect(status);
  });

  it('refuses before the account limit, so refused requests never use it up', async () => {
    const { app } = createFirebaseApp('enforce', { RATE_LIMIT_MAX_REQUESTS: '2' });
    const send = (token?: string) => {
      const pending = request(app).get('/templates').set('Authorization', 'Bearer seller-limit');
      return token ? pending.set('X-Firebase-AppCheck', token) : pending;
    };

    for (let index = 0; index < 3; index += 1) await send().expect(403);
    await send(validToken).expect(200);
    await send(validToken).expect(200);
    const limited = await send(validToken).expect(429);
    expect(limited.body.code).toBe('RATE_LIMITED');
  });

  it('keeps account deletion working without a token', async () => {
    const appCheck = createFakeAppCheck();
    const app = createApp({
      config: readServerConfig({ ...appCheckEnv('enforce') }),
      appCheckVerifier: appCheck.verifier
    });

    await request(app).get('/templates').set('x-postdee-user-id', 'leaving-seller').expect(403);
    await request(app).get('/account/deletion-readiness').set('x-postdee-user-id', 'leaving-seller').expect(200);
    await request(app).delete('/account').set('x-postdee-user-id', 'leaving-seller').expect(200);
    expect(appCheck.checkToken).not.toHaveBeenCalled();
  });

  it('leaves public pages and webhooks alone', async () => {
    const appCheck = createFakeAppCheck();
    const app = createApp({
      config: readServerConfig({
        ...appCheckEnv('enforce'),
        PUBLIC_STORE_LINK_BASE_URL: 'https://postdee.link',
        BILLING_PROVIDER: 'revenuecat',
        REVENUECAT_WEBHOOK_AUTH_TOKEN: 'fixture-webhook-token'
      }),
      appCheckVerifier: appCheck.verifier
    });

    await request(app).get('/health').expect(200);
    await request(app).get('/support/status').expect(200);
    await request(app).get('/account-deletion').expect(200);
    await request(app).get('/privacy').expect(200);
    await request(app).get('/terms/en').expect(200);
    // Each answer comes from the route's own handler, never from App Check.
    await request(app).get('/p/no-such-store').expect(404);
    await request(app).get('/no-such-store').set('Host', 'postdee.link').expect(404);
    await request(app).post('/billing/revenuecat/webhooks').set('Authorization', 'Bearer wrong').send({}).expect(401);
    for (const [path, status, code] of [
      ['/billing/google-play/notifications', 501, 'GOOGLE_PLAY_NOTIFICATION_AUTH_NOT_CONFIGURED'],
      ['/billing/apple/notifications', 501, 'APPLE_NOTIFICATION_DECODER_NOT_CONFIGURED'],
      ['/webhooks/postproxy', 503, 'POSTPROXY_WEBHOOK_NOT_CONFIGURED']
    ] as const) {
      const response = await request(app).post(path).send({}).expect(status);
      expect(response.body.code).toBe(code);
    }
    expect(appCheck.checkToken).not.toHaveBeenCalled();
  });

  it('leaves the admin console alone', async () => {
    const appCheck = createFakeAppCheck();
    const verifier: FirebaseTokenVerifier = {
      verifyIdToken: async (id) => ({ id, provider: 'firebase', email: `${id}@example.com`,
        authenticatedAtSeconds: Math.floor(Date.now() / 1000) })
    };
    const app = createApp({
      config: readServerConfig({
        ...appCheckEnv('enforce'),
        NODE_ENV: 'test', DATABASE_URL: 'postgresql://unused@127.0.0.1:55439/postdee_admin_fixture',
        AUTH_PROVIDER: 'firebase', TRIAL_ACCESS_ENABLED: 'true',
        ADMIN_CONSOLE_ENABLED: 'true', ADMIN_CONSOLE_ORIGIN: 'http://localhost:4174', ADMIN_ENVIRONMENT: 'LOCAL',
        ADMIN_OWNER_UIDS: 'owner',
        ADMIN_FIREBASE_WEB_CONFIG: JSON.stringify({
          apiKey: 'fixture', authDomain: 'fixture.firebaseapp.com', projectId: 'postdee-test', appId: 'fixture'
        }),
        BILLING_PROVIDER: 'revenuecat', REVENUECAT_WEBHOOK_AUTH_TOKEN: 'fixture', REVENUECAT_REST_API_V1_KEY: 'fixture'
      }),
      trialAccessStore: createMemoryTrialAccessStore(),
      firebaseVerifier: verifier,
      adminFirebaseVerifier: verifier,
      firebaseAdminAuth: { verifyIdToken: vi.fn(), deleteUser: vi.fn() },
      adminDataSource: { member: async () => null, view: async () => ({ rows: [] }) },
      appCheckVerifier: appCheck.verifier
    });

    await request(app).get('/admin/api/session').set('Authorization', 'Bearer owner').expect(200);
    const member = await request(app).get('/billing/subscription').set('Authorization', 'Bearer member').expect(403);
    expect(member.body.code).toBe('APP_NOT_VERIFIED');
    expect(appCheck.checkToken).not.toHaveBeenCalled();
  });
});

describe('App Check wiring, monitor', () => {
  it('lets every signed-in request through and records the outcome with the account', async () => {
    const { app, traces } = createFirebaseApp('monitor');
    const send = (token?: string) => {
      const pending = request(app).get('/templates').set('Authorization', 'Bearer seller-m');
      return token ? pending.set('X-Firebase-AppCheck', token) : pending;
    };

    await send().expect(200);
    await send(rejectedToken).expect(200);
    await send(otherAppToken).expect(200);
    await send(outageToken).expect(200);
    await send(validToken).expect(200);

    expect(traces.map(({ outcome, accountId }) => ({ outcome, accountId }))).toEqual([
      { outcome: 'missing', accountId: 'seller-m' },
      { outcome: 'invalid', accountId: 'seller-m' },
      { outcome: 'invalid', accountId: 'seller-m' },
      { outcome: 'unavailable', accountId: 'seller-m' },
      { outcome: 'valid', accountId: 'seller-m' }
    ]);
    expect(app.locals.appCheckOutcomes.readCounts()).toMatchObject({ valid: 1, missing: 1, invalid: 2, unavailable: 1 });
  });

  it('never writes the token to the log', async () => {
    const lines: string[] = [];
    for (const method of ['log', 'info', 'warn', 'error', 'debug'] as const) {
      vi.spyOn(console, method).mockImplementation((...args: unknown[]) => {
        lines.push(args.map((value) => (typeof value === 'string' ? value : JSON.stringify(value))).join(' '));
      });
    }
    const appCheck = createFakeAppCheck();
    // The default recorder, which writes to the console.
    const app = createApp({
      config: readServerConfig({ AUTH_PROVIDER: 'firebase', ...appCheckEnv('monitor') }),
      firebaseVerifier,
      appCheckVerifier: appCheck.verifier
    });

    for (const token of [validToken, otherAppToken, rejectedToken, outageToken]) {
      await request(app).get('/templates').set('Authorization', 'Bearer seller-log').set('X-Firebase-AppCheck', token)
        .expect(200);
    }

    expect(lines.filter((line) => line.startsWith('App Check trace'))).toHaveLength(4);
    for (const token of [validToken, otherAppToken, rejectedToken, outageToken]) {
      expect(lines.join('\n')).not.toContain(token);
    }
  });
});
