import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createUserStore } from '../users/userStore.js';
import type { PostPeerConnectClient } from './postPeerConnectClient.js';
import { registerPublishingReadinessRoutes } from './publishingReadinessRoutes.js';
import { createPostProxySocialAccountTargetResolver, createSocialAccountTargetResolver } from './socialAccountTargets.js';
import { createSocialProviderRules } from './socialConnectionProviders.js';
import { registerSocialConnectionRoutes } from './socialConnectionRoutes.js';
import { createInMemorySocialConnectionStore, isReminderConnection } from './socialConnectionStore.js';

// Reminder channels (2026-12-16): an Instagram personal account or a Facebook
// profile or group saved by name only. No provider is ever called for one.
const createFixture = ({ enabled = true, limit = 2 }: { enabled?: boolean; limit?: number } = {}) => {
  let clock = Date.parse('2026-12-16T01:00:00.000Z');
  const store = createInMemorySocialConnectionStore({ now: () => new Date((clock += 60_000)).toISOString() });
  const connectClient: PostPeerConnectClient = {
    createProfile: vi.fn(async ({ userId }) => ({ profileId: `profile-${userId}` })),
    createConnectUrl: vi.fn(async () => ({ connectUrl: 'https://postpeer.test/connect' })),
    listIntegrations: vi.fn(async () => []),
    supportsIntegrationCleanup: true,
    disconnectIntegration: vi.fn(async () => undefined)
  };
  const app = express();
  app.use(express.json());
  const router = express.Router();
  const auth: express.RequestHandler = (httpRequest, response, next) => {
    response.locals.authUser = { id: httpRequest.header('x-postdee-user-id') ?? 'seller', provider: 'mock' };
    next();
  };
  registerSocialConnectionRoutes(router, auth, {
    store,
    connectClient,
    userStore: createUserStore(),
    now: () => new Date(clock),
    multiAccountEnabled: true,
    readAccountLimit: async () => limit,
    reminderChannelsEnabled: enabled
  });
  registerPublishingReadinessRoutes(router, auth, {
    store,
    client: { ...connectClient, publishingReadinessConfigured: true },
    assertOwnerActive: async () => undefined,
    runWithOwnerLifetime: async (_owner, operation) => operation(),
    now: () => new Date(clock)
  });
  app.use(router);
  const read = async (headers: Record<string, string> = {}) =>
    (await request(app).get('/social-connections').set(headers).expect(200)).body as {
      reminderChannelsEnabled?: boolean;
      connections: Array<{ platform: string; connected: boolean; displayName?: string; deliveryMode?: string; accountKind?: string }>;
    };
  const instagramOf = (body: Awaited<ReturnType<typeof read>>) =>
    body.connections.find((connection) => connection.platform === 'INSTAGRAM_REELS')!;
  return { app, store, connectClient, read, instagramOf };
};

const reminderHeader = { 'X-PostDee-Platforms': 'THREADS,REMINDER' };

describe('reminder channel connections', () => {
  it('answers 409 REMINDER_CHANNELS_DISABLED and saves nothing while the switch is off', async () => {
    const { app, store } = createFixture({ enabled: false });
    const response = await request(app).post('/social-connections/INSTAGRAM_REELS/reminder')
      .send({ displayName: 'My shop', accountKind: 'PERSONAL' }).expect(409);
    expect(response.body.code).toBe('REMINDER_CHANNELS_DISABLED');
    expect(await store.listConnections({ userId: 'seller' })).toEqual([]);
  });

  it('saves a reminder channel by name, without any provider call', async () => {
    const { app, store, connectClient } = createFixture();
    const response = await request(app).post('/social-connections/INSTAGRAM_REELS/reminder')
      .set(reminderHeader).send({ displayName: '  My shop  ', accountKind: 'PERSONAL' }).expect(201);
    expect(response.body.reminderChannel).toMatchObject({
      platform: 'INSTAGRAM_REELS', connected: true, displayName: 'My shop',
      deliveryMode: 'REMINDER', accountKind: 'PERSONAL', setNumber: 1
    });
    expect(response.body.reminderChannelsEnabled).toBe(true);
    const [saved] = await store.listConnections({ userId: 'seller' });
    expect(saved).toMatchObject({ provider: 'REMINDER', platform: 'INSTAGRAM_REELS', accountKind: 'PERSONAL' });
    expect(saved!.postPeerAccountId).toMatch(/^reminder:[0-9a-f-]{36}$/);
    expect(saved!.externalAccountId).toBeUndefined();
    expect(isReminderConnection(saved!)).toBe(true);
    expect(connectClient.createProfile).not.toHaveBeenCalled();
    expect(connectClient.createConnectUrl).not.toHaveBeenCalled();
    expect(connectClient.listIntegrations).not.toHaveBeenCalled();
  });

  it.each([
    ['TIKTOK', { displayName: 'x', accountKind: 'PERSONAL' }, 400, 'REMINDER_CHANNEL_PLATFORM_UNSUPPORTED'],
    ['INSTAGRAM_REELS', { displayName: '   ', accountKind: 'PERSONAL' }, 400, 'REMINDER_CHANNEL_NAME_INVALID'],
    ['INSTAGRAM_REELS', { displayName: 'x'.repeat(61), accountKind: 'PERSONAL' }, 400, 'REMINDER_CHANNEL_NAME_INVALID'],
    ['INSTAGRAM_REELS', { displayName: 'x', accountKind: 'GROUP' }, 400, 'REMINDER_CHANNEL_KIND_INVALID'],
    ['FACEBOOK_REELS', { displayName: 'x', accountKind: 'PERSONAL' }, 400, 'REMINDER_CHANNEL_KIND_INVALID'],
    ['FACEBOOK_REELS', { displayName: 'x', accountKind: 'GROUP', setNumber: 0 }, 400, 'SOCIAL_ACCOUNT_SET_INVALID']
  ])('refuses %s %o with %i %s', async (platform, body, status, code) => {
    const { app, store } = createFixture();
    const response = await request(app).post(`/social-connections/${platform}/reminder`).send(body).expect(status);
    expect(response.body.code).toBe(code);
    expect(await store.listConnections({ userId: 'seller' })).toEqual([]);
  });

  it('accepts a Facebook group and a 60-character name', async () => {
    const { app } = createFixture();
    const response = await request(app).post('/social-connections/FACEBOOK_REELS/reminder')
      .set(reminderHeader).send({ displayName: 'ก'.repeat(60), accountKind: 'GROUP' }).expect(201);
    expect(response.body.reminderChannel).toMatchObject({ accountKind: 'GROUP', deliveryMode: 'REMINDER' });
  });

  it('refuses a slot that holds an automatic account (one account per platform per set)', async () => {
    const { app, store } = createFixture();
    await store.upsert({ userId: 'seller', platform: 'INSTAGRAM_REELS', postPeerAccountId: 'ig-auto', provider: 'POSTPROXY' });
    const response = await request(app).post('/social-connections/INSTAGRAM_REELS/reminder')
      .send({ displayName: 'Mine', accountKind: 'PERSONAL' }).expect(409);
    expect(response.body.code).toBe('SOCIAL_SLOT_OCCUPIED');
    const [kept] = await store.listConnections({ userId: 'seller' });
    expect(kept).toMatchObject({ postPeerAccountId: 'ig-auto', provider: 'POSTPROXY' });
  });

  it('saves into another set and refuses a set over the limit', async () => {
    const { app } = createFixture({ limit: 1 });
    const locked = await request(app).post('/social-connections/INSTAGRAM_REELS/reminder')
      .send({ displayName: 'Second', accountKind: 'PERSONAL', setNumber: 2 });
    expect(locked.status).toBe(409);
    expect(locked.body.code).toBe('SOCIAL_ACCOUNT_SET_LOCKED');
  });

  it('renames a reminder channel and changes its kind, keeping its id', async () => {
    const { app, store } = createFixture();
    await request(app).post('/social-connections/FACEBOOK_REELS/reminder')
      .send({ displayName: 'Old', accountKind: 'PROFILE' }).expect(201);
    const [before] = await store.listConnections({ userId: 'seller' });
    const renamed = await request(app).patch('/social-connections/FACEBOOK_REELS/reminder')
      .set(reminderHeader).send({ displayName: 'New name' }).expect(200);
    expect(renamed.body.reminderChannel).toMatchObject({ displayName: 'New name', accountKind: 'PROFILE' });
    await request(app).patch('/social-connections/FACEBOOK_REELS/reminder')
      .send({ accountKind: 'GROUP' }).expect(200);
    const [after] = await store.listConnections({ userId: 'seller' });
    expect(after).toMatchObject({ displayName: 'New name', accountKind: 'GROUP', postPeerAccountId: before!.postPeerAccountId });
    expect((await request(app).patch('/social-connections/FACEBOOK_REELS/reminder').send({}).expect(400)).body.code)
      .toBe('REMINDER_CHANNEL_CHANGE_EMPTY');
    expect((await request(app).patch('/social-connections/INSTAGRAM_REELS/reminder')
      .send({ displayName: 'x' }).expect(404)).body.code).toBe('REMINDER_CHANNEL_NOT_FOUND');
  });

  it('removes a reminder channel without a provider call, also while the switch is off', async () => {
    // Saved while the switch was on; the switch is off now.
    const { app, store, connectClient } = createFixture({ enabled: false });
    await store.saveReminderConnection!({
      userId: 'seller', platform: 'INSTAGRAM_REELS', setNumber: 1, displayName: 'Mine', accountKind: 'PERSONAL', mode: 'create'
    });
    await request(app).delete('/social-connections/INSTAGRAM_REELS').expect(200);
    expect(await store.listConnections({ userId: 'seller' })).toEqual([]);
    expect(connectClient.createProfile).not.toHaveBeenCalled();
    expect(connectClient.disconnectIntegration).not.toHaveBeenCalled();
    expect(connectClient.listIntegrations).not.toHaveBeenCalled();
  });

  it('lists a reminder channel as not connected to apps without the REMINDER token', async () => {
    const { app, read, instagramOf } = createFixture();
    await request(app).post('/social-connections/INSTAGRAM_REELS/reminder')
      .send({ displayName: 'Mine', accountKind: 'PERSONAL' }).expect(201);
    const old = await read();
    expect(instagramOf(old)).toMatchObject({ connected: false });
    expect(instagramOf(old).deliveryMode).toBeUndefined();
    expect(JSON.stringify(old)).not.toContain('reminder:');
    expect(old.reminderChannelsEnabled).toBeUndefined();
    const current = await read(reminderHeader);
    expect(instagramOf(current)).toMatchObject({
      connected: true, displayName: 'Mine', deliveryMode: 'REMINDER', accountKind: 'PERSONAL'
    });
    expect(current.reminderChannelsEnabled).toBe(true);
  });

  it('reports reminderChannelsEnabled false to new apps while the switch is off', async () => {
    const { read } = createFixture({ enabled: false });
    expect((await read(reminderHeader)).reminderChannelsEnabled).toBe(false);
  });

  it('reads a reminder channel as ready only for apps with the token, without asking a provider', async () => {
    const { app, connectClient } = createFixture();
    await request(app).post('/social-connections/INSTAGRAM_REELS/reminder')
      .send({ displayName: 'Mine', accountKind: 'PERSONAL' }).expect(201);
    const instagram = (body: { connections: Array<{ platform: string }> }) =>
      body.connections.find((connection) => connection.platform === 'INSTAGRAM_REELS');
    const old = await request(app).get('/social-connections/publishing-readiness').expect(200);
    expect(instagram(old.body)).toMatchObject({ state: 'not_connected', reasonCode: 'NOT_CONNECTED' });
    const current = await request(app).get('/social-connections/publishing-readiness').set(reminderHeader).expect(200);
    expect(instagram(current.body)).toMatchObject({ state: 'ready', deliveryMode: 'REMINDER', accountKind: 'PERSONAL' });
    expect(connectClient.listIntegrations).not.toHaveBeenCalled();
  });

  it('survives a PostPeer refresh and a PostProxy group removal of its set', async () => {
    const { app, store } = createFixture();
    await request(app).post('/social-connections/INSTAGRAM_REELS/reminder')
      .send({ displayName: 'Mine', accountKind: 'PERSONAL' }).expect(201);
    await store.setProfileId({ userId: 'seller', profileId: 'profile-seller' });
    // A refresh without a nonce reconciles every PostPeer row against PostPeer's list.
    await request(app).post('/social-connections/refresh').send({});
    expect(await store.listConnections({ userId: 'seller' })).toHaveLength(1);
    await store.savePostProxyGroup!({ userId: 'seller', setNumber: 1, groupId: 'grp_1' });
    await store.upsert({ userId: 'seller', platform: 'TIKTOK', setNumber: 1, postPeerAccountId: 'prof_t', provider: 'POSTPROXY' });
    expect(await store.removePostProxyGroupSet!({ userId: 'seller', setNumber: 1, groupId: 'grp_1' })).toBe(true);
    const left = await store.listConnections({ userId: 'seller' });
    expect(left.map((connection) => [connection.platform, connection.provider])).toEqual([['INSTAGRAM_REELS', 'REMINDER']]);
  });

  it('is never an automatic posting target and never reads as reconnect required', async () => {
    const store = createInMemorySocialConnectionStore();
    await store.saveReminderConnection!({
      userId: 'seller', platform: 'INSTAGRAM_REELS', setNumber: 1, displayName: 'Mine', accountKind: 'PERSONAL', mode: 'create'
    });
    const [saved] = await store.listConnections({ userId: 'seller' });
    expect(await createSocialProviderRules().isActive(saved!)).toBe(true);
    const input = { userId: 'seller', platform: 'INSTAGRAM_REELS' as const, accountLimit: 1 };
    await expect(createSocialAccountTargetResolver(store)(input)).resolves.toBeUndefined();
    await expect(createPostProxySocialAccountTargetResolver(store)(input)).resolves.toBeUndefined();
  });
});
