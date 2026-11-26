import { describe, expect, it, vi } from 'vitest';

import { createInMemorySocialConnectionStore } from '../socialConnections/socialConnectionStore.js';
import {
  createInMemoryTikTokCredentialStore,
  createPrismaTikTokCredentialStore,
  type PrismaTikTokCredentialDelegate,
  type SealedTikTokCredential
} from './tikTokCredentialStore.js';

const sealed = (overrides: Partial<SealedTikTokCredential> = {}): SealedTikTokCredential => ({
  openId: 'open-1',
  keyVersion: 1,
  scopes: ['user.info.basic', 'video.publish', 'video.upload'],
  accessTokenSealed: 'sealed-access-1',
  accessExpiresAt: '2026-11-26T02:00:00.000Z',
  refreshTokenSealed: 'sealed-refresh-1',
  refreshExpiresAt: '2027-05-25T00:00:00.000Z',
  ...overrides
});

// Saves a direct TikTok connection with its credential through a connect attempt.
const connect = async (
  store: ReturnType<typeof createInMemorySocialConnectionStore>,
  userId: string,
  openId: string,
  credential: Partial<SealedTikTokCredential> = {},
  setNumber = 1
) => {
  const nonceHash = `nonce-${userId}-${openId}-${setNumber}`;
  await store.beginConnectAttempt({
    userId, platform: 'TIKTOK', setNumber, profileId: 'tiktok-direct', nonceHash,
    expiresAt: '2026-11-26T00:10:00.000Z', baselineIntegrationIds: [], provider: 'TIKTOK', returnTokenHash: `return-${nonceHash}`
  });
  return store.completeConnectAttempt({
    userId, platform: 'TIKTOK', setNumber, profileId: 'tiktok-direct', nonceHash, now: '2026-11-26T00:01:00.000Z',
    integration: { provider: 'TIKTOK', postPeerAccountId: `tiktok:${openId}`, externalAccountId: openId },
    tikTokCredential: sealed({ openId, ...credential })
  });
};

describe('in-memory TikTok credentials', () => {
  it('saves a credential with its connection and reads it by connection and by member', async () => {
    const store = createInMemorySocialConnectionStore();
    const credentials = createInMemoryTikTokCredentialStore({ socialConnectionStore: store });
    const connection = await connect(store, 'seller', 'open-1');
    expect(connection).toMatchObject({ provider: 'TIKTOK', postPeerAccountId: 'tiktok:open-1' });
    await expect(credentials.getByConnection(connection!.id!)).resolves.toMatchObject({
      connectionId: connection!.id, userId: 'seller', openId: 'open-1', accessTokenSealed: 'sealed-access-1'
    });
    await expect(credentials.listForUser('seller')).resolves.toHaveLength(1);
    await expect(credentials.listForUser('someone-else')).resolves.toEqual([]);
  });

  it('refuses a credential for a connection of another provider', async () => {
    const store = createInMemorySocialConnectionStore();
    await expect(store.completeConnectAttempt({
      userId: 'seller', platform: 'TIKTOK', profileId: 'grp_1', nonceHash: 'n', now: '2026-11-26T00:01:00.000Z',
      integration: { provider: 'POSTPROXY', postPeerAccountId: 'prof_1' }, tikTokCredential: sealed()
    })).rejects.toThrow('TikTok credentials belong to a direct TikTok connection only');
  });

  it('updates tokens only while the stored refresh token is the one read (compare-and-swap)', async () => {
    const store = createInMemorySocialConnectionStore();
    const credentials = createInMemoryTikTokCredentialStore({ socialConnectionStore: store });
    const { id } = (await connect(store, 'seller', 'open-1'))!;
    const tokens = {
      accessTokenSealed: 'sealed-access-2', accessExpiresAt: '2026-11-26T04:00:00.000Z',
      refreshTokenSealed: 'sealed-refresh-2', refreshExpiresAt: '2027-05-25T02:00:00.000Z', scopes: ['user.info.basic']
    };
    await expect(credentials.updateTokens({ connectionId: id!, expectedRefreshTokenSealed: 'stale', tokens })).resolves.toBe(false);
    await expect(credentials.updateTokens({ connectionId: id!, expectedRefreshTokenSealed: 'sealed-refresh-1', tokens })).resolves.toBe(true);
    await expect(credentials.updateTokens({ connectionId: id!, expectedRefreshTokenSealed: 'sealed-refresh-1', tokens })).resolves.toBe(false);
    await expect(credentials.getByConnection(id!)).resolves.toMatchObject(tokens);
    await expect(credentials.updateTokens({ connectionId: 'missing', expectedRefreshTokenSealed: 'x', tokens })).resolves.toBe(false);
  });

  it('deletes only the expected version when one is given', async () => {
    const store = createInMemorySocialConnectionStore();
    const credentials = createInMemoryTikTokCredentialStore({ socialConnectionStore: store });
    const { id } = (await connect(store, 'seller', 'open-1'))!;
    await expect(credentials.delete({ connectionId: id!, expectedRefreshTokenSealed: 'other' })).resolves.toBe(false);
    await expect(credentials.delete({ connectionId: id!, expectedRefreshTokenSealed: 'sealed-refresh-1' })).resolves.toBe(true);
    await expect(credentials.getByConnection(id!)).resolves.toBeUndefined();
    await expect(credentials.delete({ connectionId: id! })).resolves.toBe(false);
    // The connection itself stays (it reads "reconnect needed").
    await expect(store.listConnections({ userId: 'seller' })).resolves.toHaveLength(1);
  });

  it('lists credentials whose refresh token expires before a time, oldest first, limited, after a cursor', async () => {
    const store = createInMemorySocialConnectionStore();
    const credentials = createInMemoryTikTokCredentialStore({ socialConnectionStore: store });
    await connect(store, 'a', 'open-a', { refreshExpiresAt: '2026-12-20T00:00:00.000Z' });
    await connect(store, 'b', 'open-b', { refreshExpiresAt: '2026-12-01T00:00:00.000Z' });
    await connect(store, 'c', 'open-c', { refreshExpiresAt: '2027-05-01T00:00:00.000Z' });
    await connect(store, 'd', 'open-d', { refreshExpiresAt: '2026-12-10T00:00:00.000Z' });
    const before = '2026-12-26T00:00:00.000Z';
    const all = await credentials.listRefreshDue({ before, limit: 10 });
    expect(all.map(({ userId }) => userId)).toEqual(['b', 'd', 'a']);
    const first = await credentials.listRefreshDue({ before, limit: 2 });
    expect(first.map(({ userId }) => userId)).toEqual(['b', 'd']);
    const next = await credentials.listRefreshDue({ before, limit: 2, after: first[1]! });
    expect(next.map(({ userId }) => userId)).toEqual(['a']);
  });

  it('removes the credential with the connection (disconnect, slot rewrite, account deletion)', async () => {
    const store = createInMemorySocialConnectionStore();
    const credentials = createInMemoryTikTokCredentialStore({ socialConnectionStore: store });
    const first = (await connect(store, 'seller', 'open-1'))!;
    await store.disconnect({ userId: 'seller', platform: 'TIKTOK', connectionId: first.id! });
    await expect(credentials.getByConnection(first.id!)).resolves.toBeUndefined();

    // Rewriting the slot to another provider drops the tokens; reconnecting
    // the same TikTok account keeps a credential.
    const second = (await connect(store, 'seller', 'open-2'))!;
    await store.upsert({ userId: 'seller', platform: 'TIKTOK', provider: 'TIKTOK', postPeerAccountId: 'tiktok:open-2', externalAccountId: 'open-2', displayName: 'Renamed' });
    await expect(credentials.getByConnection(second.id!)).resolves.toBeDefined();
    await store.upsert({ userId: 'seller', platform: 'TIKTOK', provider: 'POSTPROXY', postPeerAccountId: 'prof_1', externalAccountId: 'tt-1' });
    await expect(credentials.getByConnection(second.id!)).resolves.toBeUndefined();

    const third = (await connect(store, 'leaver', 'open-3'))!;
    await store.deleteAllForUser!('leaver');
    await expect(credentials.getByConnection(third.id!)).resolves.toBeUndefined();
  });

  it('refuses a store that is not the memory social connection store', () => {
    expect(() => createInMemoryTikTokCredentialStore({ socialConnectionStore: {} }))
      .toThrow('Direct TikTok needs the memory social connection store or a database');
  });
});

describe('Prisma TikTok credentials', () => {
  const row = {
    connectionId: 'c1', userId: 'seller', openId: 'open-1', keyVersion: 1, scopes: ['user.info.basic'],
    accessTokenSealed: 'sealed-access-1', accessExpiresAt: new Date('2026-11-26T02:00:00.000Z'),
    refreshTokenSealed: 'sealed-refresh-1', refreshExpiresAt: new Date('2027-05-25T00:00:00.000Z')
  };
  const create = () => {
    const delegate = {
      findUnique: vi.fn().mockResolvedValue(row),
      findMany: vi.fn().mockResolvedValue([row]),
      upsert: vi.fn(),
      updateMany: vi.fn().mockResolvedValue({ count: 1 }),
      deleteMany: vi.fn().mockResolvedValue({ count: 1 })
    };
    return { delegate, store: createPrismaTikTokCredentialStore({ prisma: { tikTokCredential: delegate as unknown as PrismaTikTokCredentialDelegate } }) };
  };

  it('maps rows and writes tokens with a compare-and-swap on the sealed refresh token', async () => {
    const { delegate, store } = create();
    await expect(store.getByConnection('c1')).resolves.toEqual({
      ...row, accessExpiresAt: '2026-11-26T02:00:00.000Z', refreshExpiresAt: '2027-05-25T00:00:00.000Z'
    });
    const tokens = {
      accessTokenSealed: 'sealed-access-2', accessExpiresAt: '2026-11-26T04:00:00.000Z',
      refreshTokenSealed: 'sealed-refresh-2', refreshExpiresAt: '2027-05-25T02:00:00.000Z', scopes: ['user.info.basic']
    };
    await expect(store.updateTokens({ connectionId: 'c1', expectedRefreshTokenSealed: 'sealed-refresh-1', tokens })).resolves.toBe(true);
    expect(delegate.updateMany).toHaveBeenCalledWith({
      where: { connectionId: 'c1', refreshTokenSealed: 'sealed-refresh-1' },
      data: { ...tokens, accessExpiresAt: new Date(tokens.accessExpiresAt), refreshExpiresAt: new Date(tokens.refreshExpiresAt) }
    });
    delegate.updateMany.mockResolvedValueOnce({ count: 0 });
    await expect(store.updateTokens({ connectionId: 'c1', expectedRefreshTokenSealed: 'stale', tokens })).resolves.toBe(false);
    await store.delete({ connectionId: 'c1', expectedRefreshTokenSealed: 'sealed-refresh-1' });
    expect(delegate.deleteMany).toHaveBeenCalledWith({ where: { connectionId: 'c1', refreshTokenSealed: 'sealed-refresh-1' } });
  });

  it('pages refresh-due credentials by expiry then connection id', async () => {
    const { delegate, store } = create();
    await store.listRefreshDue({ before: '2026-12-26T00:00:00.000Z', limit: 50 });
    expect(delegate.findMany).toHaveBeenLastCalledWith({
      where: { refreshExpiresAt: { lt: new Date('2026-12-26T00:00:00.000Z') } },
      orderBy: [{ refreshExpiresAt: 'asc' }, { connectionId: 'asc' }],
      take: 50
    });
    await store.listRefreshDue({
      before: '2026-12-26T00:00:00.000Z', limit: 50, after: { refreshExpiresAt: '2026-12-01T00:00:00.000Z', connectionId: 'c1' }
    });
    expect(delegate.findMany).toHaveBeenLastCalledWith(expect.objectContaining({
      where: { AND: [
        { refreshExpiresAt: { lt: new Date('2026-12-26T00:00:00.000Z') } },
        { OR: [
          { refreshExpiresAt: { gt: new Date('2026-12-01T00:00:00.000Z') } },
          { refreshExpiresAt: new Date('2026-12-01T00:00:00.000Z'), connectionId: { gt: 'c1' } }
        ] }
      ] }
    }));
    await expect(store.listRefreshDue({ before: '2026-12-26T00:00:00.000Z', limit: 0 })).resolves.toEqual([]);
  });
});
