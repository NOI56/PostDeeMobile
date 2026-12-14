import { describe, expect, it, vi } from 'vitest';

import type { RunWithActiveOwner } from '../account/ownerOperationQueue.js';
import {
  createInMemorySocialConnectionStore,
  type SocialConnectionStore
} from '../socialConnections/socialConnectionStore.js';
import { UploadSessionConflictError } from '../uploads/uploadSessionStore.js';
import {
  PostProxyApiError,
  PostProxyRequestError,
  type PostProxyProfile,
  type PostProxyProfileStatus
} from './postProxyClient.js';
import { createPostProxyProfileWebhookHandlers } from './postProxyProfileWebhooks.js';
import type { PostProxyWebhookEvent } from './postProxyWebhookRoutes.js';

const nowIso = '2026-12-15T09:00:00.000Z';

const profileEvent = (
  type: 'profile.disconnected' | 'profile.connected',
  object: Record<string, unknown>,
  id = 'whevt_prof01'
): PostProxyWebhookEvent => ({ id, type, createdAt: nowIso, data: { object } });

const disconnected = (overrides: Record<string, unknown> = {}) => profileEvent('profile.disconnected', {
  id: 'prof_ig', name: 'Shop', platform: 'instagram', profile_group_id: 'grp_1', status: 'inactive',
  origin: 'automated', error: 'Token revoked', error_details: { platform_error_code: '190' }, ...overrides
});

const liveProfile = (id: string, status: PostProxyProfileStatus): PostProxyProfile => ({
  id, username: null, platformId: null, status, inactiveReason: null, platform: 'instagram',
  expiresAt: null, avatarUrl: null, platformUrl: null, placementsSyncStatus: null
});

const createFixture = ({ store: givenStore }: { store?: SocialConnectionStore } = {}) => {
  const store = givenStore ?? createInMemorySocialConnectionStore({ now: () => nowIso });
  const live = new Map<string, PostProxyProfileStatus>();
  const getProfile = vi.fn(async (id: string) => {
    const status = live.get(id);
    if (!status) throw new PostProxyApiError({ operation: 'getProfile', status: 404, kind: 'not_found' });
    return liveProfile(id, status);
  });
  const notify = vi.fn(async () => undefined);
  const deletingOwners = new Set<string>();
  const assertOwnerActive = vi.fn(async (ownerId: string) => {
    if (deletingOwners.has(ownerId)) {
      throw new UploadSessionConflictError('ACCOUNT_DELETION_IN_PROGRESS', 'Account deletion is in progress.');
    }
  });
  const lifetimes: string[] = [];
  const runWithOwnerLifetime: RunWithActiveOwner = async (ownerId, operation) => {
    lifetimes.push(ownerId);
    return operation();
  };
  const build = () => createPostProxyProfileWebhookHandlers({
    client: { getProfile }, socialConnectionStore: store, notify, assertOwnerActive, runWithOwnerLifetime,
    now: () => new Date(nowIso)
  });
  const handlers = build();
  const saveInstagram = async ({ setNumber = 1, userId = 'member' }: { setNumber?: number; userId?: string } = {}) => {
    const connection = await store.upsert({
      userId, platform: 'INSTAGRAM_REELS', setNumber, provider: 'POSTPROXY', postPeerAccountId: 'prof_ig',
      externalAccountId: 'ig-1', displayName: 'Shop'
    });
    live.set('prof_ig', 'inactive');
    return connection;
  };
  const saved = async (userId = 'member') =>
    (await store.listConnections({ userId })).find((connection) => connection.postPeerAccountId === 'prof_ig');
  return {
    store, live, getProfile, notify, deletingOwners, assertOwnerActive, lifetimes, handlers, build, saveInstagram, saved
  };
};

describe('PostProxy profile.disconnected', () => {
  it('marks the account and tells the member once when the platform rejected its credentials', async () => {
    const fixture = createFixture();
    await fixture.saveInstagram();

    await fixture.handlers['profile.disconnected']!(disconnected());

    expect(fixture.getProfile).toHaveBeenCalledWith('prof_ig');
    expect(await fixture.saved()).toMatchObject({ providerDisconnectedAt: nowIso });
    expect(fixture.notify).toHaveBeenCalledOnce();
    expect(fixture.notify).toHaveBeenCalledWith({
      userId: 'member', platform: 'INSTAGRAM_REELS', setNumber: 1, displayName: 'Shop'
    });
    expect(fixture.lifetimes).toEqual(['member']);

    // The same delivery again, or another API instance, sends nothing more.
    await fixture.handlers['profile.disconnected']!(disconnected());
    await fixture.build()['profile.disconnected']!(disconnected({ status: 'disconnected' }));
    expect(fixture.notify).toHaveBeenCalledOnce();
  });

  it('names the account set and its name when the account is in another set', async () => {
    const fixture = createFixture();
    await fixture.saveInstagram({ setNumber: 2 });
    await fixture.store.renameAccountSet!({ userId: 'member', setNumber: 2, name: 'Second shop' });

    await fixture.handlers['profile.disconnected']!(disconnected());

    expect(fixture.notify).toHaveBeenCalledWith({
      userId: 'member', platform: 'INSTAGRAM_REELS', setNumber: 2, displayName: 'Shop', setName: 'Second shop'
    });
  });

  it.each([
    ['user', { origin: 'user' }],
    ['missing', { origin: undefined }],
    ['unknown', { origin: 'system' }]
  ])('does nothing for an origin that is %s', async (_label, overrides) => {
    const fixture = createFixture();
    await fixture.saveInstagram();

    await fixture.handlers['profile.disconnected']!(disconnected(overrides));

    expect(fixture.getProfile).not.toHaveBeenCalled();
    expect(fixture.notify).not.toHaveBeenCalled();
    expect(await fixture.saved()).not.toHaveProperty('providerDisconnectedAt');
  });

  it('acknowledges a profile this environment does not hold, and a malformed object, quietly', async () => {
    const fixture = createFixture();
    await fixture.saveInstagram();

    await expect(fixture.handlers['profile.disconnected']!(disconnected({ id: 'prof_other_env' }))).resolves.toBeUndefined();
    await expect(fixture.handlers['profile.disconnected']!(disconnected({ id: 42 }))).resolves.toBeUndefined();
    await expect(fixture.handlers['profile.disconnected']!(profileEvent('profile.disconnected', {}))).resolves.toBeUndefined();
    await expect(fixture.handlers['profile.disconnected']!({
      id: 'whevt_bad', type: 'profile.disconnected', data: { object: 'prof_ig' }
    })).resolves.toBeUndefined();

    expect(fixture.getProfile).not.toHaveBeenCalled();
    expect(fixture.notify).not.toHaveBeenCalled();
    expect(fixture.lifetimes).toEqual([]);
  });

  it('ignores a PostPeer row that happens to carry the same id', async () => {
    const fixture = createFixture();
    await fixture.store.upsert({ userId: 'member', platform: 'TIKTOK', postPeerAccountId: 'prof_ig' });
    fixture.live.set('prof_ig', 'inactive');

    await fixture.handlers['profile.disconnected']!(disconnected({ platform: undefined }));

    expect(fixture.getProfile).not.toHaveBeenCalled();
    expect(fixture.notify).not.toHaveBeenCalled();
  });

  it('does nothing when the event names another platform', async () => {
    const fixture = createFixture();
    await fixture.saveInstagram();

    await fixture.handlers['profile.disconnected']!(disconnected({ platform: 'tiktok' }));

    expect(fixture.getProfile).not.toHaveBeenCalled();
    expect(fixture.notify).not.toHaveBeenCalled();
    expect(await fixture.saved()).not.toHaveProperty('providerDisconnectedAt');
  });

  it('sends nothing and clears an earlier mark when the profile reads active again', async () => {
    const fixture = createFixture();
    const connection = await fixture.saveInstagram();
    await fixture.store.setProviderDisconnected!({
      userId: 'member', connectionId: connection.id!, postPeerAccountId: 'prof_ig', disconnectedAt: '2026-12-14T00:00:00.000Z'
    });
    fixture.live.set('prof_ig', 'active');

    await fixture.handlers['profile.disconnected']!(disconnected());

    expect(fixture.notify).not.toHaveBeenCalled();
    expect(await fixture.saved()).not.toHaveProperty('providerDisconnectedAt');

    // Active and never marked: nothing is written.
    await fixture.handlers['profile.disconnected']!(disconnected());
    expect(fixture.lifetimes).toEqual(['member']);
  });

  it('does nothing when PostProxy no longer has the profile', async () => {
    const fixture = createFixture();
    await fixture.saveInstagram();
    fixture.live.delete('prof_ig');

    await expect(fixture.handlers['profile.disconnected']!(disconnected())).resolves.toBeUndefined();

    expect(fixture.notify).not.toHaveBeenCalled();
    expect(await fixture.saved()).not.toHaveProperty('providerDisconnectedAt');
  });

  it.each([
    ['a server error', new PostProxyApiError({ operation: 'getProfile', status: 503, kind: 'unavailable' })],
    ['a timeout', new PostProxyRequestError({ operation: 'getProfile', kind: 'timeout' })]
  ])('rejects on %s reading the profile, so PostProxy delivers again', async (_label, error) => {
    const fixture = createFixture();
    await fixture.saveInstagram();
    fixture.getProfile.mockRejectedValueOnce(error);

    await expect(fixture.handlers['profile.disconnected']!(disconnected())).rejects.toBe(error);
    expect(fixture.notify).not.toHaveBeenCalled();
    expect(await fixture.saved()).not.toHaveProperty('providerDisconnectedAt');

    // The retry then goes through.
    await fixture.handlers['profile.disconnected']!(disconnected());
    expect(fixture.notify).toHaveBeenCalledOnce();
  });

  it('acknowledges an owner being deleted without marking or telling them', async () => {
    const fixture = createFixture();
    await fixture.saveInstagram();
    fixture.deletingOwners.add('member');

    await expect(fixture.handlers['profile.disconnected']!(disconnected())).resolves.toBeUndefined();

    expect(fixture.notify).not.toHaveBeenCalled();
    expect(await fixture.saved()).not.toHaveProperty('providerDisconnectedAt');
  });

  it('rejects when the write fails for another reason', async () => {
    const base = createInMemorySocialConnectionStore({ now: () => nowIso });
    const failure = new Error('database unavailable');
    const fixture = createFixture({ store: { ...base, setProviderDisconnected: vi.fn(async () => { throw failure; }) } });
    await fixture.saveInstagram();

    await expect(fixture.handlers['profile.disconnected']!(disconnected())).rejects.toBe(failure);
    expect(fixture.notify).not.toHaveBeenCalled();
  });

  it('keeps the mark when the push itself fails', async () => {
    const fixture = createFixture();
    await fixture.saveInstagram();
    fixture.notify.mockRejectedValueOnce(new Error('push unavailable'));

    await expect(fixture.handlers['profile.disconnected']!(disconnected())).resolves.toBeUndefined();
    expect(await fixture.saved()).toMatchObject({ providerDisconnectedAt: nowIso });
  });

  it('does nothing with a store that lacks the profile methods', async () => {
    const base = createInMemorySocialConnectionStore({ now: () => nowIso });
    const { findPostProxyConnectionByProfileId: _find, setProviderDisconnected: _set, ...older } = base;
    const fixture = createFixture({ store: older });
    await fixture.saveInstagram();

    await expect(fixture.handlers['profile.disconnected']!(disconnected())).resolves.toBeUndefined();
    await expect(fixture.handlers['profile.connected']!(profileEvent('profile.connected', { id: 'prof_ig' })))
      .resolves.toBeUndefined();
    expect(fixture.getProfile).not.toHaveBeenCalled();
    expect(fixture.notify).not.toHaveBeenCalled();
  });
});

describe('PostProxy profile.connected', () => {
  it('clears the mark once the profile reads active, without a push', async () => {
    const fixture = createFixture();
    await fixture.saveInstagram();
    await fixture.handlers['profile.disconnected']!(disconnected());
    fixture.notify.mockClear();

    // A late connected event while the profile is still not active keeps it.
    await fixture.handlers['profile.connected']!(profileEvent('profile.connected', { id: 'prof_ig', platform: 'instagram' }));
    expect(await fixture.saved()).toMatchObject({ providerDisconnectedAt: nowIso });

    fixture.live.set('prof_ig', 'active');
    await fixture.handlers['profile.connected']!(profileEvent('profile.connected', { id: 'prof_ig', platform: 'instagram' }));
    expect(await fixture.saved()).not.toHaveProperty('providerDisconnectedAt');
    expect(fixture.notify).not.toHaveBeenCalled();

    // Once the account is marked again, a new disconnect is told again.
    fixture.live.set('prof_ig', 'expired');
    await fixture.handlers['profile.disconnected']!(disconnected({}));
    expect(fixture.notify).toHaveBeenCalledOnce();
  });

  it('reads nothing for an account that is not marked or not held here', async () => {
    const fixture = createFixture();
    await fixture.saveInstagram();

    await fixture.handlers['profile.connected']!(profileEvent('profile.connected', { id: 'prof_ig' }));
    await fixture.handlers['profile.connected']!(profileEvent('profile.connected', { id: 'prof_unknown' }));

    expect(fixture.getProfile).not.toHaveBeenCalled();
    expect(fixture.lifetimes).toEqual([]);
  });

  it('acknowledges an owner being deleted', async () => {
    const fixture = createFixture();
    await fixture.saveInstagram();
    await fixture.handlers['profile.disconnected']!(disconnected());
    fixture.live.set('prof_ig', 'active');
    fixture.deletingOwners.add('member');

    await expect(fixture.handlers['profile.connected']!(profileEvent('profile.connected', { id: 'prof_ig' })))
      .resolves.toBeUndefined();
  });
});
