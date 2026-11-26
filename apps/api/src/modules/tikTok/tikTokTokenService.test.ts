import { afterEach, describe, expect, it, vi } from 'vitest';

import { createInMemorySocialConnectionStore } from '../socialConnections/socialConnectionStore.js';
import { createFakeTikTokClient } from './fakeTikTokClient.js';
import { TikTokApiError } from './tikTokClient.js';
import { createInMemoryTikTokCredentialStore, type TikTokCredentialStore } from './tikTokCredentialStore.js';
import { createTikTokRefreshSweeper } from './tikTokRefreshSweeper.js';
import { createTikTokTokenBox } from './tikTokTokenBox.js';
import {
  TikTokReconnectRequiredError,
  createTikTokTokenService,
  tikTokAccessContext,
  tikTokRefreshContext
} from './tikTokTokenService.js';

afterEach(() => vi.restoreAllMocks());

const hour = 60 * 60 * 1000;

const setup = async ({ wrapCredentials }: { wrapCredentials?: (store: TikTokCredentialStore) => TikTokCredentialStore } = {}) => {
  let clock = Date.parse('2026-11-26T00:00:00.000Z');
  const now = () => new Date(clock);
  const tiktok = createFakeTikTokClient({ now });
  const tokenBox = createTikTokTokenBox({ key: Buffer.alloc(32, 3).toString('base64') });
  const store = createInMemorySocialConnectionStore({ now: () => now().toISOString() });
  const memory = createInMemoryTikTokCredentialStore({ socialConnectionStore: store });
  const credentials = wrapCredentials ? wrapCredentials(memory) : memory;
  const tokens = createTikTokTokenService({ client: tiktok, tokenBox, credentials, now });
  const connect = async (userId: string, openId: string) => {
    const tokenSet = await tiktok.exchangeCode({ code: tiktok.authorize({ openId }).code });
    const nonceHash = `nonce-${userId}`;
    await store.beginConnectAttempt({
      userId, platform: 'TIKTOK', profileId: 'tiktok-direct', nonceHash, provider: 'TIKTOK',
      expiresAt: new Date(clock + 10 * 60 * 1000).toISOString(), baselineIntegrationIds: []
    });
    const connection = await store.completeConnectAttempt({
      userId, platform: 'TIKTOK', profileId: 'tiktok-direct', nonceHash, now: now().toISOString(),
      integration: { provider: 'TIKTOK', postPeerAccountId: `tiktok:${openId}`, externalAccountId: openId },
      tikTokCredential: tokens.sealTokenSet(userId, tokenSet)
    });
    return { connection: connection!, tokenSet };
  };
  return { tiktok, tokenBox, memory, credentials, tokens, connect, advance: (ms: number) => { clock += ms; } };
};

describe('TikTok token service', () => {
  it('seals both tokens bound to the member and the TikTok account', async () => {
    const { tokenBox, memory, connect } = await setup();
    const { connection, tokenSet } = await connect('seller', 'open-1');
    const stored = (await memory.getByConnection(connection.id!))!;
    expect(stored.accessTokenSealed).not.toContain(tokenSet.accessToken);
    expect(tokenBox.open(stored.accessTokenSealed, tikTokAccessContext('seller', 'open-1'))).toBe(tokenSet.accessToken);
    expect(tokenBox.open(stored.refreshTokenSealed, tikTokRefreshContext('seller', 'open-1'))).toBe(tokenSet.refreshToken);
    expect(() => tokenBox.open(stored.accessTokenSealed, tikTokAccessContext('other', 'open-1'))).toThrow();
    expect(() => tokenBox.open(stored.refreshTokenSealed, tikTokAccessContext('seller', 'open-1'))).toThrow();
  });

  it('returns a fresh access token without calling TikTok', async () => {
    const { tiktok, tokens, connect } = await setup();
    const { connection, tokenSet } = await connect('seller', 'open-1');
    await expect(tokens.getAccessToken(connection)).resolves.toBe(tokenSet.accessToken);
    expect(tiktok.calls).toEqual(['exchangeCode']);
  });

  it('refreshes within 5 minutes of expiry and stores the rotated refresh token', async () => {
    const { tiktok, memory, tokens, connect, advance } = await setup();
    const { connection, tokenSet } = await connect('seller', 'open-1');
    const before = (await memory.getByConnection(connection.id!))!;
    advance(2 * hour - 5 * 60 * 1000);
    const access = await tokens.getAccessToken(connection);
    expect(access).not.toBe(tokenSet.accessToken);
    const after = (await memory.getByConnection(connection.id!))!;
    expect(after.refreshTokenSealed).not.toBe(before.refreshTokenSealed);
    // The old refresh token no longer works at TikTok; the stored one does.
    await expect(tiktok.refreshAccessToken(tokenSet.refreshToken)).rejects.toMatchObject({ kind: 'auth' });
    await expect(tokens.getAccessToken(connection)).resolves.toBe(access);
    expect(tiktok.calls.filter((call) => call === 'refreshAccessToken')).toHaveLength(2);
  });

  it('runs one refresh per connection at a time', async () => {
    const { tiktok, tokens, connect, advance } = await setup();
    const { connection } = await connect('seller', 'open-1');
    advance(2 * hour);
    const [first, second, third] = await Promise.all([
      tokens.getAccessToken(connection), tokens.getAccessToken(connection), tokens.refreshNow(connection)
    ]);
    expect(second).toBe(first);
    expect(third).toBeUndefined();
    expect(tiktok.calls.filter((call) => call === 'refreshAccessToken')).toHaveLength(1);
  });

  it('uses the stored token when another instance rotated first (compare-and-swap lost)', async () => {
    let racer: (() => Promise<void>) | undefined;
    const { tiktok, memory, tokens, connect, advance } = await setup({
      wrapCredentials: (store) => ({
        ...store,
        updateTokens: async (input) => {
          await racer?.();
          return store.updateTokens(input);
        }
      })
    });
    const { connection } = await connect('seller', 'open-1');
    advance(2 * hour);
    // Another API instance stores its own rotation just before this write.
    racer = async () => {
      racer = undefined;
      const current = (await memory.getByConnection(connection.id!))!;
      await memory.updateTokens({
        connectionId: connection.id!, expectedRefreshTokenSealed: current.refreshTokenSealed,
        tokens: { ...current, refreshTokenSealed: 'winner-refresh', accessExpiresAt: '2026-11-26T04:00:00.000Z' }
      });
    };
    const access = await tokens.getAccessToken(connection);
    // The winner's (stored) access token, not this refresh's.
    expect(access).toBe('act_2');
    expect(tiktok.calls).toContain('refreshAccessToken');
  });

  it('deletes the credential when TikTok refuses the refresh token', async () => {
    const { tiktok, memory, tokens, connect, advance } = await setup();
    const { connection } = await connect('seller', 'open-1');
    advance(2 * hour);
    tiktok.failNext(new TikTokApiError({ operation: 'refreshAccessToken', status: 400, kind: 'auth', code: 'invalid_grant' }));
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    await expect(tokens.getAccessToken(connection)).rejects.toBeInstanceOf(TikTokReconnectRequiredError);
    expect(await memory.getByConnection(connection.id!)).toBeUndefined();
    expect(JSON.stringify(warn.mock.calls)).toContain('invalid_grant');
    expect(JSON.stringify(warn.mock.calls)).not.toMatch(/act_|rft_|open-1|seller/);
    await expect(tokens.getAccessToken(connection)).rejects.toBeInstanceOf(TikTokReconnectRequiredError);
  });

  it('keeps the credential when TikTok is only unavailable', async () => {
    const { tiktok, memory, tokens, connect, advance } = await setup();
    const { connection } = await connect('seller', 'open-1');
    advance(2 * hour);
    tiktok.failNext(new TikTokApiError({ operation: 'refreshAccessToken', status: 503, kind: 'unavailable' }));
    vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    await expect(tokens.getAccessToken(connection)).rejects.toMatchObject({ kind: 'unavailable' });
    expect(await memory.getByConnection(connection.id!)).toBeDefined();
  });

  it('never reads another member\'s credential', async () => {
    const { tokens, connect } = await setup();
    const { connection } = await connect('seller', 'open-1');
    await expect(tokens.getAccessToken({ id: connection.id!, userId: 'intruder' })).rejects.toBeInstanceOf(TikTokReconnectRequiredError);
    await expect(tokens.getAccessToken({ userId: 'seller' })).rejects.toBeInstanceOf(TikTokReconnectRequiredError);
  });

  it('revokes best effort, by connection, detached credential and member', async () => {
    const { tiktok, memory, tokens, connect, advance } = await setup();
    const first = await connect('seller', 'open-1');
    await expect(tokens.revokeConnection(first.connection)).resolves.toBe(true);
    expect(tiktok.isRevoked(first.tokenSet.accessToken)).toBe(true);

    const other = await connect('other', 'open-2');
    const detached = (await memory.getByConnection(other.connection.id!))!;
    advance(3 * hour);
    // An expired detached access token is refreshed (without a write) first.
    await expect(tokens.revokeDetached(detached)).resolves.toBe(true);
    await expect(tiktok.refreshAccessToken(other.tokenSet.refreshToken)).rejects.toMatchObject({ kind: 'auth' });

    const third = await connect('leaver', 'open-3');
    tiktok.failNext(new TikTokApiError({ operation: 'revokeAccessToken', status: 503, kind: 'unavailable' }));
    vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    await expect(tokens.revokeAllForUser('leaver')).resolves.toBeUndefined();
    expect(tiktok.isRevoked(third.tokenSet.accessToken)).toBe(false);
    await tokens.revokeAllForUser('leaver');
    expect(tiktok.isRevoked(third.tokenSet.accessToken)).toBe(true);
    await expect(tokens.revokeConnection({ id: 'missing', userId: 'leaver' })).resolves.toBe(false);
  });
});

describe('TikTok refresh sweeper', () => {
  it('refreshes credentials whose refresh token expires within 30 days, and one failure does not stop the run', async () => {
    const { tiktok, memory, tokens, connect, advance } = await setup();
    const first = await connect('a', 'open-a');
    const second = await connect('b', 'open-b');
    const third = await connect('c', 'open-c');
    // 160 days later all three refresh tokens expire within 30 days.
    advance(160 * 24 * hour);
    const refreshNow = vi.fn(async (connection: { id?: string; userId: string }) => {
      if (connection.userId === 'b') throw new TikTokApiError({ operation: 'refreshAccessToken', status: 503, kind: 'unavailable' });
      return tokens.refreshNow(connection);
    });
    const log = vi.spyOn(console, 'log').mockImplementation(() => undefined);
    const sweeper = createTikTokRefreshSweeper({
      credentials: memory, tokens: { refreshNow }, now: () => new Date(Date.parse('2026-11-26T00:00:00.000Z') + 160 * 24 * hour),
      batchSize: 2
    });
    await sweeper.runOnce();
    expect(refreshNow).toHaveBeenCalledTimes(3);
    expect(log).toHaveBeenCalledWith('TikTok tokens refreshed', { refreshed: 2, reconnectRequired: 0, failed: 1 });
    for (const { connection } of [first, third]) {
      expect(Date.parse((await memory.getByConnection(connection.id!))!.refreshExpiresAt))
        .toBeGreaterThan(Date.parse('2026-11-26T00:00:00.000Z') + 300 * 24 * hour);
    }
    expect(tiktok.calls.filter((call) => call === 'refreshAccessToken')).toHaveLength(2);
    void second;

    // Nothing is due any more except the failed one.
    refreshNow.mockClear();
    await sweeper.runOnce();
    expect(refreshNow).toHaveBeenCalledTimes(1);
  });

  it('leaves credentials far from expiry alone and stops on drain', async () => {
    const { memory, tokens, connect } = await setup();
    await connect('a', 'open-a');
    const refreshNow = vi.fn(tokens.refreshNow);
    const sweeper = createTikTokRefreshSweeper({
      credentials: memory, tokens: { refreshNow }, now: () => new Date('2026-11-26T00:00:00.000Z'), firstRunDelayMs: 60_000
    });
    sweeper.start();
    await sweeper.drain();
    await sweeper.runOnce();
    expect(refreshNow).not.toHaveBeenCalled();
  });
});
