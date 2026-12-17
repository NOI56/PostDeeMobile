import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createFakePostProxyClient } from '../postProxy/fakePostProxyClient.js';
import { createUserStore } from '../users/userStore.js';
import type { PostPeerConnectClient } from './postPeerConnectClient.js';
import { registerSocialConnectionRoutes } from './socialConnectionRoutes.js';
import { createInMemorySocialConnectionStore } from './socialConnectionStore.js';

// Threads (2026-12-01) connects only through PostProxy, with the slug
// `threads`, like Instagram. Older app builds never see THREADS entries: the
// lists show it only to an app that sends X-PostDee-Platforms: THREADS.
const createFixture = ({ postProxy = true }: { postProxy?: boolean } = {}) => {
  const clock = Date.parse('2026-12-01T01:00:00.000Z');
  const store = createInMemorySocialConnectionStore({ now: () => new Date(clock).toISOString() });
  const fake = createFakePostProxyClient();
  const connectClient: PostPeerConnectClient = {
    createProfile: vi.fn(async () => ({ profileId: 'postpeer-profile' })),
    createConnectUrl: vi.fn(async () => ({ connectUrl: 'https://postpeer.dev/connect' })),
    listIntegrations: vi.fn(async () => []),
    supportsIntegrationCleanup: true,
    disconnectIntegration: vi.fn(async () => undefined)
  };
  const app = express();
  app.use(express.json());
  const router = express.Router();
  registerSocialConnectionRoutes(router, (_request, response, next) => {
    response.locals.authUser = { id: 'seller', provider: 'mock' };
    next();
  }, {
    store,
    connectClient,
    userStore: createUserStore(),
    now: () => new Date(clock),
    assertOwnerActive: vi.fn(async () => undefined),
    cancelPendingPlatformPosts: vi.fn(async () => ({ removedPosts: 0, trimmedPosts: 0 })),
    notifyConnectionMoved: vi.fn(async () => undefined),
    multiAccountEnabled: true,
    readAccountLimit: async () => 2,
    ...(postProxy ? {
      postProxy: { client: fake, publicApiBaseUrl: 'https://api.postdee.test', nameSecret: 'test-secret' }
    } : {})
  });
  app.use(router);
  const connect = (platform: string) => request(app).post(`/social-connections/${platform}/connect`).send({});
  const refresh = (nonce: string, knowsThreads = true) => {
    const call = request(app).post('/social-connections/refresh');
    return (knowsThreads ? call.set('X-PostDee-Platforms', 'THREADS') : call).send({ nonce });
  };
  const list = (header?: string) => {
    const call = request(app).get('/social-connections');
    return header === undefined ? call : call.set('X-PostDee-Platforms', header);
  };
  return { app, store, fake, connectClient, connect, refresh, list };
};

type Status = { platform: string; connected: boolean; displayName?: string };
const platformsOf = (statuses: Status[]) => statuses.map(({ platform }) => platform);

describe('Threads connections', () => {
  it('connects through PostProxy with the threads slug and saves the account like Instagram', async () => {
    const { app, connect, fake, refresh, store } = createFixture();
    const started = await connect('THREADS');
    expect(started.status).toBe(200);
    expect(started.body.connectUrl).toBe('https://app.postproxy.dev/connect/grp_1/threads');
    expect(fake.connectionRequests).toEqual([expect.objectContaining({ groupId: 'grp_1', platform: 'threads' })]);

    const returnToken = new URL(fake.connectionRequests[0]!.redirectUrl).searchParams.get('attempt')!;
    const profile = fake.simulateConnection({ groupId: 'grp_1', platform: 'threads', platformId: 'threads-1', name: 'Shop on Threads' });
    await request(app).get(`/social-connections/postproxy/return?attempt=${returnToken}&id=${profile.id}&platform_id=threads-1`)
      .expect(200);
    const refreshed = await refresh(started.body.nonce);
    expect(refreshed.status).toBe(200);
    expect(refreshed.body.connectAttemptConsumed).toBe(true);
    expect((refreshed.body.connections as Status[]).at(-1)).toMatchObject({ platform: 'THREADS', connected: true });
    const saved = await store.listConnections({ userId: 'seller', platform: 'THREADS' });
    expect(saved).toEqual([expect.objectContaining({
      platform: 'THREADS', provider: 'POSTPROXY', postPeerAccountId: profile.id, externalAccountId: 'threads-1'
    })]);
  });

  it('lists THREADS last, and only for an app that names it', async () => {
    const { list } = createFixture();
    const older = (await list().expect(200)).body;
    expect(platformsOf(older.connections)).toEqual(['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS']);
    for (const set of older.accountSets as { connections: Status[] }[]) {
      expect(platformsOf(set.connections)).not.toContain('THREADS');
    }
    // Another header value is not a Threads-aware app.
    expect(platformsOf((await list('SHOPEE_VIDEO').expect(200)).body.connections)).not.toContain('THREADS');

    const current = (await list('threads').expect(200)).body;
    expect(platformsOf(current.connections))
      .toEqual(['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS', 'THREADS']);
    expect(current.connections.at(-1)).toEqual({ platform: 'THREADS', connected: false, firstCommentEnabled: true });
    for (const set of current.accountSets as { connections: Status[] }[]) {
      expect(set.connections.at(-1)).toMatchObject({ platform: 'THREADS', connected: false });
    }
  });

  it('keeps one Threads account per account set and disconnects it', async () => {
    const { app, store, list } = createFixture();
    await store.upsert({ userId: 'seller', platform: 'THREADS', provider: 'POSTPROXY', postPeerAccountId: 'prof_t1',
      externalAccountId: 'threads-1', displayName: 'Set one', setNumber: 1 });
    await store.upsert({ userId: 'seller', platform: 'THREADS', provider: 'POSTPROXY', postPeerAccountId: 'prof_t2',
      externalAccountId: 'threads-2', displayName: 'Set two', setNumber: 2 });
    const listed = (await list('THREADS').expect(200)).body;
    const sets = listed.accountSets as { setNumber: number; connections: Status[] }[];
    expect(sets.find(({ setNumber }) => setNumber === 1)!.connections.at(-1))
      .toMatchObject({ platform: 'THREADS', connected: true, displayName: 'Set one' });
    expect(sets.find(({ setNumber }) => setNumber === 2)!.connections.at(-1))
      .toMatchObject({ platform: 'THREADS', connected: true, displayName: 'Set two' });

    await request(app).delete('/social-connections/THREADS').expect(200);
    expect((await store.listConnections({ userId: 'seller', platform: 'THREADS' })).map(({ displayName }) => displayName))
      .toEqual(['Set two']);
  });

  it('refuses a Threads connect without the PostProxy publisher and lists it only while one is saved', async () => {
    const { connect, connectClient, list, store } = createFixture({ postProxy: false });
    const refused = await connect('THREADS');
    expect(refused.status).toBe(409);
    expect(refused.body).toEqual({ status: 'error', code: 'PLATFORM_NOT_AVAILABLE', message: 'Threads is not available yet' });
    expect(connectClient.createProfile).not.toHaveBeenCalled();
    expect(connectClient.createConnectUrl).not.toHaveBeenCalled();
    expect(platformsOf((await list('THREADS').expect(200)).body.connections)).not.toContain('THREADS');

    // A Threads account saved before a rollback still shows, so it can be removed.
    await store.upsert({ userId: 'seller', platform: 'THREADS', provider: 'POSTPROXY', postPeerAccountId: 'prof_t1',
      externalAccountId: 'threads-1', setNumber: 1 });
    expect((await list('THREADS').expect(200)).body.connections.at(-1)).toMatchObject({ platform: 'THREADS', connected: true });
    expect(platformsOf((await list().expect(200)).body.connections)).not.toContain('THREADS');
    // The other four platforms connect as before.
    expect((await connect('INSTAGRAM_REELS')).status).toBe(200);
  });
});
