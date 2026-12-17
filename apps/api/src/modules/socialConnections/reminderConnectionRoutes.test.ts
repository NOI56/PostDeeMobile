import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createUserStore } from '../users/userStore.js';
import { isPlanLockedPlatform } from './memberPostingProvider.js';
import type { PostPeerConnectClient } from './postPeerConnectClient.js';
import { registerPublishingReadinessRoutes } from './publishingReadinessRoutes.js';
import {
  createPostProxySocialAccountTargetResolver,
  createReminderAccountTargetResolver,
  createSocialAccountTargetResolver
} from './socialAccountTargets.js';
import { createSocialProviderRules } from './socialConnectionProviders.js';
import { registerSocialConnectionRoutes } from './socialConnectionRoutes.js';
import { createInMemorySocialConnectionStore, isReminderConnection } from './socialConnectionStore.js';

// Reminder channels (2026-12-16; their own platforms since 2026-12-18): an
// Instagram personal account (INSTAGRAM_PERSONAL), a Facebook profile
// (FACEBOOK_PROFILE) or group (FACEBOOK_GROUP) saved by name only. No
// provider is ever called for one. One of each kind per account set, beside
// the automatic Instagram and Facebook Page.
const createFixture = ({ enabled = true, limit = 2 }: { enabled?: boolean; limit?: number } = {}) => {
  let clock = Date.parse('2026-12-18T01:00:00.000Z');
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
    now: () => new Date(clock),
    multiAccountEnabled: true,
    readAccountLimit: async () => limit
  });
  app.use(router);
  type Status = { platform: string; connected: boolean; displayName?: string; deliveryMode?: string; accountKind?: string };
  const read = async (headers: Record<string, string> = {}) =>
    (await request(app).get('/social-connections').set(headers).expect(200)).body as {
      reminderChannelsEnabled?: boolean;
      connections: Status[];
      accountSets: Array<{ setNumber: number; connections: Status[] }>;
    };
  const add = (platform: string, body: Record<string, unknown>, headers: Record<string, string> = reminderHeader) =>
    request(app).post(`/social-connections/${platform}/reminder`).set(headers).send(body);
  return { app, store, connectClient, read, add };
};

const reminderHeader = { 'X-PostDee-Platforms': 'THREADS,INSTAGRAM_PERSONAL,FACEBOOK_PROFILE,FACEBOOK_GROUP' };
// Staging builds of 2026-12-16 (reminder channels on INSTAGRAM_REELS and
// FACEBOOK_REELS) and the Play build.
const legacyReminderHeader = { 'X-PostDee-Platforms': 'THREADS,REMINDER' };
const playHeader = { 'X-PostDee-Platforms': 'THREADS' };
const platformsOf = (statuses: Array<{ platform: string }>) => statuses.map((status) => status.platform);

describe('reminder channel connections', () => {
  it('answers 409 REMINDER_CHANNELS_DISABLED and saves nothing while the switch is off', async () => {
    const { add, store } = createFixture({ enabled: false });
    const response = await add('INSTAGRAM_PERSONAL', { displayName: 'My shop' }).expect(409);
    expect(response.body.code).toBe('REMINDER_CHANNELS_DISABLED');
    expect(await store.listConnections({ userId: 'seller' })).toEqual([]);
  });

  it('saves a reminder channel by name, without any provider call', async () => {
    const { add, store, connectClient } = createFixture();
    const response = await add('INSTAGRAM_PERSONAL', { displayName: '  My shop  ' }).expect(201);
    expect(response.body.reminderChannel).toMatchObject({
      platform: 'INSTAGRAM_PERSONAL', connected: true, displayName: 'My shop',
      deliveryMode: 'REMINDER', accountKind: 'PERSONAL', setNumber: 1
    });
    expect(response.body.reminderChannelsEnabled).toBe(true);
    const [saved] = await store.listConnections({ userId: 'seller' });
    expect(saved).toMatchObject({ provider: 'REMINDER', platform: 'INSTAGRAM_PERSONAL', accountKind: 'PERSONAL' });
    expect(saved!.postPeerAccountId).toMatch(/^reminder:[0-9a-f-]{36}$/);
    expect(saved!.externalAccountId).toBeUndefined();
    expect(isReminderConnection(saved!)).toBe(true);
    expect(connectClient.createProfile).not.toHaveBeenCalled();
    expect(connectClient.createConnectUrl).not.toHaveBeenCalled();
    expect(connectClient.listIntegrations).not.toHaveBeenCalled();
  });

  it.each([
    ['TIKTOK', { displayName: 'x' }, 400, 'REMINDER_CHANNEL_PLATFORM_UNSUPPORTED'],
    ['THREADS', { displayName: 'x' }, 400, 'REMINDER_CHANNEL_PLATFORM_UNSUPPORTED'],
    ['INSTAGRAM_REELS', { displayName: 'x', accountKind: 'PERSONAL' }, 409, 'REMINDER_CHANNEL_APP_UPDATE_REQUIRED'],
    ['FACEBOOK_REELS', { displayName: 'x', accountKind: 'GROUP' }, 409, 'REMINDER_CHANNEL_APP_UPDATE_REQUIRED'],
    ['INSTAGRAM_PERSONAL', { displayName: '   ' }, 400, 'REMINDER_CHANNEL_NAME_INVALID'],
    ['INSTAGRAM_PERSONAL', { displayName: 'x'.repeat(61) }, 400, 'REMINDER_CHANNEL_NAME_INVALID'],
    ['INSTAGRAM_PERSONAL', { displayName: 'x', accountKind: 'GROUP' }, 400, 'REMINDER_CHANNEL_KIND_INVALID'],
    ['FACEBOOK_GROUP', { displayName: 'x', accountKind: 'PROFILE' }, 400, 'REMINDER_CHANNEL_KIND_INVALID'],
    ['FACEBOOK_PROFILE', { displayName: 'x', accountKind: 'PERSONAL' }, 400, 'REMINDER_CHANNEL_KIND_INVALID'],
    ['FACEBOOK_GROUP', { displayName: 'x', setNumber: 0 }, 400, 'SOCIAL_ACCOUNT_SET_INVALID']
  ])('refuses %s %o with %i %s', async (platform, body, status, code) => {
    const { add, store } = createFixture();
    const response = await add(platform, body).expect(status);
    expect(response.body.code).toBe(code);
    expect(await store.listConnections({ userId: 'seller' })).toEqual([]);
  });

  it('answers 400 for a platform PostDee does not know', async () => {
    const { add } = createFixture();
    await add('SHOPEE_VIDEO', { displayName: 'x' }).expect(400);
  });

  it.each([
    ['no header', {}],
    ['the Play build', playHeader],
    ['the retired REMINDER token', legacyReminderHeader],
    ['another reminder platform only', { 'X-PostDee-Platforms': 'THREADS,INSTAGRAM_PERSONAL' }]
  ])('answers 409 REMINDER_CHANNEL_APP_UPDATE_REQUIRED to an app that does not name the platform (%s)', async (_name, headers) => {
    const { add, store } = createFixture();
    const response = await add('FACEBOOK_GROUP', { displayName: 'Shop group' }, headers).expect(409);
    expect(response.body.code).toBe('REMINDER_CHANNEL_APP_UPDATE_REQUIRED');
    expect(await store.listConnections({ userId: 'seller' })).toEqual([]);
  });

  it('accepts the matching kind, a Facebook group and a 60-character name', async () => {
    const { add } = createFixture();
    const response = await add('FACEBOOK_GROUP', { displayName: 'ก'.repeat(60), accountKind: 'GROUP' }).expect(201);
    expect(response.body.reminderChannel).toMatchObject({
      platform: 'FACEBOOK_GROUP', accountKind: 'GROUP', deliveryMode: 'REMINDER'
    });
  });

  it('holds an automatic Instagram and an Instagram personal account in one set', async () => {
    const { add, store, read } = createFixture();
    await store.upsert({ userId: 'seller', platform: 'INSTAGRAM_REELS', postPeerAccountId: 'ig-auto', displayName: '@shop' });
    await add('INSTAGRAM_PERSONAL', { displayName: 'Me' }).expect(201);
    const listed = (await read(reminderHeader)).connections;
    expect(listed.find((status) => status.platform === 'INSTAGRAM_REELS')).toMatchObject({ connected: true, displayName: '@shop' });
    expect(listed.find((status) => status.platform === 'INSTAGRAM_REELS')!.deliveryMode).toBeUndefined();
    expect(listed.find((status) => status.platform === 'INSTAGRAM_PERSONAL')).toMatchObject({
      connected: true, displayName: 'Me', deliveryMode: 'REMINDER', accountKind: 'PERSONAL'
    });
  });

  it('holds a Facebook Page, a profile and a group in one set, and each kind only once', async () => {
    const { add, store, read } = createFixture();
    await store.upsert({ userId: 'seller', platform: 'FACEBOOK_REELS', postPeerAccountId: 'fb-page', displayName: 'Page' });
    await add('FACEBOOK_PROFILE', { displayName: 'Me' }).expect(201);
    await add('FACEBOOK_GROUP', { displayName: 'Group' }).expect(201);
    const again = await add('FACEBOOK_GROUP', { displayName: 'Another group' }).expect(409);
    expect(again.body.code).toBe('SOCIAL_SLOT_OCCUPIED');
    const saved = await store.listConnections({ userId: 'seller' });
    expect(saved.map((connection) => [connection.platform, connection.displayName]).sort()).toEqual([
      ['FACEBOOK_GROUP', 'Group'], ['FACEBOOK_PROFILE', 'Me'], ['FACEBOOK_REELS', 'Page']
    ]);
    const listed = (await read(reminderHeader)).connections;
    expect(listed.filter((status) => status.connected).map((status) => status.platform))
      .toEqual(['FACEBOOK_REELS', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP']);
  });

  it('keeps every account set the same: set 2 takes its own kinds', async () => {
    const { add, store, read } = createFixture({ limit: 2 });
    await add('INSTAGRAM_PERSONAL', { displayName: 'Set one' }).expect(201);
    const second = await add('INSTAGRAM_PERSONAL', { displayName: 'Set two', setNumber: 2 }).expect(201);
    expect(second.body.reminderChannel).toMatchObject({ setNumber: 2, displayName: 'Set two' });
    await add('INSTAGRAM_PERSONAL', { displayName: 'Again', setNumber: 2 }).expect(409);
    expect((await store.listConnections({ userId: 'seller', platform: 'INSTAGRAM_PERSONAL' }))
      .map((connection) => [connection.setNumber, connection.displayName])).toEqual([[1, 'Set one'], [2, 'Set two']]);
    const sets = (await read(reminderHeader)).accountSets;
    expect(sets.map((set) => set.connections.find((status) => status.platform === 'INSTAGRAM_PERSONAL')!.displayName))
      .toEqual(['Set one', 'Set two']);
  });

  it('refuses a set over the limit', async () => {
    const { add } = createFixture({ limit: 1 });
    const locked = await add('INSTAGRAM_PERSONAL', { displayName: 'Second', setNumber: 2 });
    expect(locked.status).toBe(409);
    expect(locked.body.code).toBe('SOCIAL_ACCOUNT_SET_LOCKED');
  });

  it('renames a reminder channel, keeping its id; the kind never changes', async () => {
    const { app, add, store } = createFixture();
    await add('FACEBOOK_PROFILE', { displayName: 'Old' }).expect(201);
    const [before] = await store.listConnections({ userId: 'seller' });
    const patch = (platform: string, body: Record<string, unknown>) =>
      request(app).patch(`/social-connections/${platform}/reminder`).set(reminderHeader).send(body);
    const renamed = await patch('FACEBOOK_PROFILE', { displayName: 'New name' }).expect(200);
    expect(renamed.body.reminderChannel).toMatchObject({ displayName: 'New name', accountKind: 'PROFILE' });
    await patch('FACEBOOK_PROFILE', { displayName: 'Newer', accountKind: 'PROFILE' }).expect(200);
    const [after] = await store.listConnections({ userId: 'seller' });
    expect(after).toMatchObject({ displayName: 'Newer', accountKind: 'PROFILE', postPeerAccountId: before!.postPeerAccountId });
    expect((await patch('FACEBOOK_PROFILE', { accountKind: 'GROUP' }).expect(400)).body.code).toBe('REMINDER_CHANNEL_KIND_INVALID');
    expect((await patch('FACEBOOK_PROFILE', { accountKind: 'PROFILE' }).expect(400)).body.code).toBe('REMINDER_CHANNEL_CHANGE_EMPTY');
    expect((await patch('FACEBOOK_PROFILE', {}).expect(400)).body.code).toBe('REMINDER_CHANNEL_CHANGE_EMPTY');
    expect((await patch('FACEBOOK_GROUP', { displayName: 'x' }).expect(404)).body.code).toBe('REMINDER_CHANNEL_NOT_FOUND');
    expect((await patch('FACEBOOK_REELS', { displayName: 'x' }).expect(409)).body.code)
      .toBe('REMINDER_CHANNEL_APP_UPDATE_REQUIRED');
  });

  it('removes a reminder channel without a provider call, also while the switch is off', async () => {
    // Saved while the switch was on; the switch is off now.
    const { app, store, connectClient } = createFixture({ enabled: false });
    await store.saveReminderConnection!({
      userId: 'seller', platform: 'INSTAGRAM_PERSONAL', setNumber: 1, displayName: 'Mine', mode: 'create'
    });
    await request(app).delete('/social-connections/INSTAGRAM_PERSONAL').expect(200);
    expect(await store.listConnections({ userId: 'seller' })).toEqual([]);
    expect(connectClient.createProfile).not.toHaveBeenCalled();
    expect(connectClient.disconnectIntegration).not.toHaveBeenCalled();
    expect(connectClient.listIntegrations).not.toHaveBeenCalled();
  });

  it('removing the automatic Instagram leaves the personal channel', async () => {
    const { app, add, store, connectClient } = createFixture();
    await store.setProfileId({ userId: 'seller', profileId: 'profile-seller' });
    await store.upsert({ userId: 'seller', platform: 'INSTAGRAM_REELS', postPeerAccountId: 'ig-auto' });
    await add('INSTAGRAM_PERSONAL', { displayName: 'Me' }).expect(201);
    await request(app).delete('/social-connections/INSTAGRAM_REELS').expect(200);
    expect(connectClient.disconnectIntegration).toHaveBeenCalledWith({ integrationId: 'ig-auto' });
    expect((await store.listConnections({ userId: 'seller' })).map((connection) => connection.platform))
      .toEqual(['INSTAGRAM_PERSONAL']);
  });

  it('refuses a provider connect of a reminder platform', async () => {
    const { app, connectClient } = createFixture();
    await request(app).post('/social-connections/INSTAGRAM_PERSONAL/connect').set(reminderHeader).send({}).expect(400);
    expect(connectClient.createConnectUrl).not.toHaveBeenCalled();
  });

  it('lists reminder platforms only to apps that name them, after the original platforms and Threads', async () => {
    const { add, store, read } = createFixture();
    // A saved Threads account lists THREADS to apps that name it.
    await store.upsert({ userId: 'seller', platform: 'THREADS', postPeerAccountId: 'threads-1' });
    await add('INSTAGRAM_PERSONAL', { displayName: 'Mine' }).expect(201);
    const original = ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'];
    const withThreads = [...original, 'THREADS'];
    const old = await read();
    expect(platformsOf(old.connections)).toEqual(original);
    const play = await read(playHeader);
    expect(platformsOf(play.connections)).toEqual(withThreads);
    expect(play.reminderChannelsEnabled).toBeUndefined();
    const legacy = await read(legacyReminderHeader);
    expect(platformsOf(legacy.connections)).toEqual(withThreads);
    expect(platformsOf(legacy.accountSets[0]!.connections)).toEqual(withThreads);
    expect(legacy.reminderChannelsEnabled).toBeUndefined();
    for (const body of [old, play, legacy]) {
      expect(JSON.stringify(body)).not.toContain('reminder:');
      expect(JSON.stringify(body)).not.toContain('REMINDER');
    }
    const current = await read(reminderHeader);
    expect(platformsOf(current.connections))
      .toEqual([...withThreads, 'INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP']);
    expect(current.connections.find((status) => status.platform === 'FACEBOOK_GROUP')).toEqual({
      platform: 'FACEBOOK_GROUP', connected: false, deliveryMode: 'REMINDER', accountKind: 'GROUP'
    });
    expect(current.reminderChannelsEnabled).toBe(true);
    // Order follows PostDee's list, whatever order the header names them in.
    const reversed = await read({ 'X-PostDee-Platforms': 'facebook_group, INSTAGRAM_PERSONAL' });
    expect(platformsOf(reversed.connections)).toEqual([...original, 'INSTAGRAM_PERSONAL', 'FACEBOOK_GROUP']);
  });

  it('reports reminderChannelsEnabled false to new apps while the switch is off', async () => {
    const { read } = createFixture({ enabled: false });
    expect((await read(reminderHeader)).reminderChannelsEnabled).toBe(false);
  });

  it('reads a reminder channel as ready only for apps that name it, without asking a provider', async () => {
    const { app, add, store, connectClient } = createFixture();
    await add('INSTAGRAM_PERSONAL', { displayName: 'Mine' }).expect(201);
    const readiness = async (headers: Record<string, string>) =>
      (await request(app).get('/social-connections/publishing-readiness').set(headers).expect(200)).body as {
        connections: Array<{ platform: string; state: string; deliveryMode?: string; accountKind?: string }>;
        accountSets: Array<{ connections: Array<{ platform: string }> }>;
      };
    for (const headers of [{}, playHeader, legacyReminderHeader]) {
      const old = await readiness(headers);
      expect(platformsOf(old.connections)).toEqual(['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS']);
      expect(old.connections.every((entry) => entry.state === 'not_connected' && entry.deliveryMode === undefined)).toBe(true);
      expect(old.accountSets.every((set) => set.connections.length === 4)).toBe(true);
    }
    // With a saved Threads account the Play build gets five entries, never more.
    await store.upsert({ userId: 'seller', platform: 'THREADS', postPeerAccountId: 'threads-1' });
    expect((await readiness(legacyReminderHeader)).connections).toHaveLength(5);
    const current = await readiness(reminderHeader);
    expect(platformsOf(current.connections)).toEqual([
      'TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS', 'THREADS',
      'INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP'
    ]);
    expect(current.connections.find((entry) => entry.platform === 'INSTAGRAM_PERSONAL'))
      .toMatchObject({ state: 'ready', deliveryMode: 'REMINDER', accountKind: 'PERSONAL' });
    expect(current.connections.find((entry) => entry.platform === 'FACEBOOK_PROFILE'))
      .toMatchObject({ state: 'not_connected', reasonCode: 'NOT_CONNECTED', deliveryMode: 'REMINDER', accountKind: 'PROFILE' });
    // No PostPeer profile is stored, so no provider was asked.
    expect(vi.mocked(connectClient.listIntegrations).mock.calls.length).toBe(0);
  });

  it('reads a reminder row left on INSTAGRAM_REELS (before the backfill) as not connected', async () => {
    const { store, read } = createFixture();
    await store.upsert({
      userId: 'seller', platform: 'INSTAGRAM_REELS', provider: 'REMINDER', postPeerAccountId: 'reminder:legacy',
      displayName: 'Legacy', accountKind: 'PERSONAL'
    });
    for (const headers of [{}, reminderHeader]) {
      const instagram = (await read(headers)).connections.find((status) => status.platform === 'INSTAGRAM_REELS');
      expect(instagram).toMatchObject({ platform: 'INSTAGRAM_REELS', connected: false });
      expect(instagram!.displayName).toBeUndefined();
      expect(instagram!.deliveryMode).toBeUndefined();
    }
  });

  it('survives a PostPeer refresh and a PostProxy group removal of its set', async () => {
    const { app, add, store } = createFixture();
    await add('INSTAGRAM_PERSONAL', { displayName: 'Mine' }).expect(201);
    await store.setProfileId({ userId: 'seller', profileId: 'profile-seller' });
    // A refresh without a nonce reconciles every PostPeer row against PostPeer's list.
    await request(app).post('/social-connections/refresh').send({});
    expect(await store.listConnections({ userId: 'seller' })).toHaveLength(1);
    await store.savePostProxyGroup!({ userId: 'seller', setNumber: 1, groupId: 'grp_1' });
    await store.upsert({ userId: 'seller', platform: 'TIKTOK', setNumber: 1, postPeerAccountId: 'prof_t', provider: 'POSTPROXY' });
    expect(await store.removePostProxyGroupSet!({ userId: 'seller', setNumber: 1, groupId: 'grp_1' })).toBe(true);
    const left = await store.listConnections({ userId: 'seller' });
    expect(left.map((connection) => [connection.platform, connection.provider])).toEqual([['INSTAGRAM_PERSONAL', 'REMINDER']]);
  });

  it('is never an automatic posting target, never plan locked and never reads as reconnect required', async () => {
    const store = createInMemorySocialConnectionStore();
    await store.saveReminderConnection!({
      userId: 'seller', platform: 'INSTAGRAM_PERSONAL', setNumber: 1, displayName: 'Mine', mode: 'create'
    });
    await store.upsert({
      userId: 'seller', platform: 'FACEBOOK_REELS', provider: 'REMINDER', postPeerAccountId: 'reminder:legacy', accountKind: 'GROUP'
    });
    const [saved] = await store.listConnections({ userId: 'seller', platform: 'INSTAGRAM_PERSONAL' });
    expect(await createSocialProviderRules().isActive(saved!)).toBe(true);
    for (const platform of ['INSTAGRAM_PERSONAL', 'FACEBOOK_REELS'] as const) {
      const input = { userId: 'seller', platform, accountLimit: 1 };
      await expect(createSocialAccountTargetResolver(store)(input)).resolves.toBeUndefined();
      await expect(createPostProxySocialAccountTargetResolver(store)(input)).resolves.toBeUndefined();
    }
    await expect(createReminderAccountTargetResolver(store)({ userId: 'seller', platform: 'INSTAGRAM_PERSONAL', accountLimit: 1 }))
      .resolves.toMatchObject({ accountId: saved!.postPeerAccountId, displayName: 'Mine' });
    // Only reminder platforms resolve as reminder targets.
    await expect(createReminderAccountTargetResolver(store)({ userId: 'seller', platform: 'FACEBOOK_REELS', accountLimit: 1 }))
      .resolves.toBeUndefined();
    for (const platform of ['INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP'] as const) {
      expect(isPlanLockedPlatform('BASIC', platform)).toBe(false);
    }
    expect(isPlanLockedPlatform('BASIC', 'INSTAGRAM_REELS')).toBe(true);
    expect(isPlanLockedPlatform('BASIC', 'FACEBOOK_REELS')).toBe(true);
  });
});
