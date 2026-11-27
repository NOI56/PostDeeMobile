import express from 'express';
import request from 'supertest';
import { afterEach, describe, expect, it, vi } from 'vitest';

import { createUserStore } from '../users/userStore.js';
import {
  PostPeerConnectProviderError,
  type PostPeerConnectClient,
  type PostPeerIntegration
} from './postPeerConnectClient.js';
import { registerSocialConnectionRoutes } from './socialConnectionRoutes.js';
import { createInMemorySocialConnectionStore } from './socialConnectionStore.js';

// Staging could not tell why a seller's TikTok connection was refused
// (2026-11-12): every handled 409/502/503 answer left no server log line.
const owner = 'trace-owner-uid';
const otherOwner = 'trace-other-owner-uid';
const profileId = 'trace-profile-id';
const newIntegration: PostPeerIntegration = {
  id: 'trace-integration-id',
  platform: 'TIKTOK',
  platformUserId: 'trace-tiktok-user-id',
  displayName: '@trace_seller_name'
};

const fixture = ({
  integrationsAfterConnect = [newIntegration],
  overrides = {},
  clock = { now: new Date('2026-11-12T03:30:00.000Z') }
}: {
  integrationsAfterConnect?: PostPeerIntegration[];
  overrides?: Partial<PostPeerConnectClient>;
  clock?: { now: Date };
} = {}) => {
  const store = createInMemorySocialConnectionStore({ now: () => clock.now.toISOString() });
  const connectClient: PostPeerConnectClient = {
    supportsIntegrationCleanup: true,
    createProfile: vi.fn(async () => ({ profileId })),
    createConnectUrl: vi.fn(async () => ({ connectUrl: 'https://www.tiktok.com/v2/auth/authorize?state=trace-state' })),
    listIntegrations: vi.fn<PostPeerConnectClient['listIntegrations']>(async () => integrationsAfterConnect)
      .mockResolvedValueOnce([]),
    disconnectIntegration: vi.fn(async () => undefined),
    ...overrides
  };
  const app = express();
  const router = express.Router();
  app.use(express.json());
  registerSocialConnectionRoutes(
    router,
    (_request, response, next) => {
      response.locals.authUser = { id: owner, provider: 'mock' };
      next();
    },
    { store, connectClient, userStore: createUserStore(), now: () => clock.now }
  );
  app.use(router);
  return { app, store, connectClient, clock };
};

const traceLines = (info: { mock: { calls: unknown[][] } }) =>
  info.mock.calls.filter((call) => call[0] === 'Social connection trace').map((call) => ({
    raw: String(call[1]),
    trace: JSON.parse(String(call[1])) as Record<string, unknown>
  }));

const lastTrace = async (info: { mock: { calls: unknown[][] } }) => {
  await vi.waitFor(() => expect(traceLines(info).length).toBeGreaterThan(0));
  return traceLines(info).at(-1)!;
};

const expectNoPrivateValues = (raw: string, extra: string[] = []) => {
  for (const value of [
    owner, otherOwner, profileId, newIntegration.id, newIntegration.platformUserId!,
    newIntegration.displayName!, 'trace-state', 'tiktok.com', ...extra
  ]) {
    expect(raw).not.toContain(value);
  }
};

afterEach(() => vi.restoreAllMocks());

describe('social connection trace log', () => {
  it('logs one connect line with counts but no ids, nonce or URL', async () => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => {});
    const { app } = fixture();

    const response = await request(app).post('/social-connections/TIKTOK/connect')
      .send({ returnTarget: 'android-staging' }).expect(200);

    await vi.waitFor(() => expect(traceLines(info)).toHaveLength(1));
    const { raw, trace } = traceLines(info)[0]!;
    expect(trace).toMatchObject({
      action: 'connect', platform: 'TIKTOK', returnTarget: 'android-staging', status: 200,
      outcome: 'connect_url_issued', existingIntegrations: 0, removedLeftovers: 0
    });
    expect(typeof trace.totalMs).toBe('number');
    expectNoPrivateValues(raw, [response.body.nonce]);
  });

  it('logs an iPhone return target on the connect line', async () => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => {});
    const { app } = fixture();

    await request(app).post('/social-connections/TIKTOK/connect')
      .send({ returnTarget: 'ios' }).expect(200);

    await vi.waitFor(() => expect(traceLines(info)).toHaveLength(1));
    expect(traceLines(info)[0]!.trace).toMatchObject({
      action: 'connect', platform: 'TIKTOK', returnTarget: 'ios', status: 200, outcome: 'connect_url_issued'
    });
  });

  it('counts leftover integrations removed before the baseline', async () => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => {});
    const { app } = fixture({
      overrides: {
        listIntegrations: vi.fn<PostPeerConnectClient['listIntegrations']>(async () => [newIntegration])
      }
    });

    await request(app).post('/social-connections/TIKTOK/connect').expect(200);

    const { raw, trace } = await lastTrace(info);
    expect(trace).toMatchObject({ outcome: 'connect_url_issued', existingIntegrations: 1, removedLeftovers: 1 });
    expectNoPrivateValues(raw);
  });

  it('logs a social account that is already linked to another PostDee account', async () => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => {});
    const { app, store } = fixture();
    await store.upsert({
      userId: otherOwner,
      platform: 'TIKTOK',
      postPeerAccountId: 'trace-other-integration-id',
      externalAccountId: newIntegration.platformUserId
    });

    const connect = await request(app).post('/social-connections/TIKTOK/connect').expect(200);
    const refresh = await request(app).post('/social-connections/refresh')
      .send({ nonce: connect.body.nonce }).expect(409);

    expect(refresh.body.code).toBe('SOCIAL_ACCOUNT_ALREADY_LINKED');
    const { raw, trace } = await lastTrace(info);
    expect(trace).toMatchObject({
      action: 'refresh', attempt: true, platform: 'TIKTOK', status: 409,
      outcome: 'already_linked', newIntegrations: 1
    });
    expectNoPrivateValues(raw, [connect.body.nonce, 'trace-other-integration-id']);
  });

  it('logs a completed connection', async () => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => {});
    const { app } = fixture();

    const connect = await request(app).post('/social-connections/TIKTOK/connect').expect(200);
    await request(app).post('/social-connections/refresh').send({ nonce: connect.body.nonce }).expect(200);

    const { raw, trace } = await lastTrace(info);
    expect(trace).toMatchObject({
      action: 'refresh', attempt: true, platform: 'TIKTOK', status: 200, outcome: 'completed', newIntegrations: 1
    });
    expectNoPrivateValues(raw, [connect.body.nonce]);
  });

  it('logs a return where PostPeer has no new integration yet', async () => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => {});
    const { app } = fixture({ integrationsAfterConnect: [] });

    const connect = await request(app).post('/social-connections/TIKTOK/connect').expect(200);
    await request(app).post('/social-connections/refresh').send({ nonce: connect.body.nonce }).expect(200);

    const { trace } = await lastTrace(info);
    expect(trace).toMatchObject({ status: 200, outcome: 'no_new_integration', newIntegrations: 0 });
  });

  it('tells an unknown nonce apart from an expired one', async () => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => {});
    const { app, clock } = fixture();

    await request(app).post('/social-connections/refresh')
      .send({ nonce: 'A'.repeat(43) }).expect(409);
    expect((await lastTrace(info)).trace).toMatchObject({
      action: 'refresh', attempt: true, status: 409, outcome: 'attempt_not_found'
    });

    const connect = await request(app).post('/social-connections/TIKTOK/connect').expect(200);
    clock.now = new Date('2026-11-12T03:41:00.000Z');
    await request(app).post('/social-connections/refresh').send({ nonce: connect.body.nonce }).expect(409);
    expect((await lastTrace(info)).trace).toMatchObject({
      platform: 'TIKTOK', status: 409, outcome: 'attempt_expired'
    });
  });

  it('logs the provider status of a failed PostPeer call', async () => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => {});
    const { app } = fixture({
      overrides: {
        createConnectUrl: async () => {
          throw new PostPeerConnectProviderError(500);
        }
      }
    });

    await request(app).post('/social-connections/TIKTOK/connect').expect(502);

    const { trace } = await lastTrace(info);
    expect(trace).toMatchObject({
      action: 'connect', platform: 'TIKTOK', status: 502, outcome: 'provider_failed', providerStatus: 500
    });
  });

  it('never logs an unsupported platform value sent by the client', async () => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => {});
    const { app } = fixture();

    await request(app).post('/social-connections/client-text-value/connect').expect(400);

    const { raw, trace } = await lastTrace(info);
    expect(trace).toMatchObject({ action: 'connect', status: 400, outcome: 'unsupported_platform' });
    expect(trace.platform).toBeUndefined();
    expect(raw).not.toContain('client-text-value');
  });

  it('logs disconnect results', async () => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => {});
    const { app, store, connectClient } = fixture();
    await store.upsert({ userId: owner, platform: 'TIKTOK', postPeerAccountId: newIntegration.id });
    connectClient.disconnectIntegration = vi.fn(async () => {
      throw new PostPeerConnectProviderError(503);
    });

    await request(app).delete('/social-connections/TIKTOK').expect(502);
    expect((await lastTrace(info)).trace).toMatchObject({
      action: 'disconnect', platform: 'TIKTOK', status: 502, outcome: 'provider_failed', providerStatus: 503
    });

    connectClient.disconnectIntegration = vi.fn(async () => undefined);
    await request(app).delete('/social-connections/TIKTOK').expect(200);
    const { raw, trace } = await lastTrace(info);
    expect(trace).toMatchObject({ action: 'disconnect', status: 200, outcome: 'disconnected' });
    expectNoPrivateValues(raw);

    await request(app).delete('/social-connections/TIKTOK').expect(200);
    expect((await lastTrace(info)).trace).toMatchObject({ status: 200, outcome: 'not_connected' });
  });
});
