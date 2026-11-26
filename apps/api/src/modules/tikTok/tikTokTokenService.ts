import { TikTokApiError, type TikTokClient, type TikTokTokenSet } from './tikTokClient.js';
import type { SealedTikTokCredential, TikTokCredential, TikTokCredentialStore } from './tikTokCredentialStore.js';
import type { TikTokTokenBox } from './tikTokTokenBox.js';

/**
 * Access tokens for direct TikTok connections (TIKTOK_PUBLISHER=direct).
 *
 * - Access tokens live 2 hours; one that expires within 5 minutes is
 *   refreshed first. Every refresh rotates the refresh token, which is saved
 *   with a compare-and-swap on the sealed refresh token that was read, so of
 *   two API instances only one write wins and the other uses the stored one.
 * - One refresh per connection at a time inside this process.
 * - TikTok refusing the refresh token (`auth`, for example invalid_grant)
 *   deletes the credential: the connection reads "reconnect needed".
 * - Tokens are sealed with the member and the TikTok account as context, so
 *   a sealed token never opens for another member or account.
 * - Nothing here logs a token, a code or an id.
 */

// The connection has no usable TikTok tokens: the member must connect again.
export class TikTokReconnectRequiredError extends Error {
  constructor() {
    super('The TikTok account must be connected again');
    this.name = 'TikTokReconnectRequiredError';
  }
}

export const tikTokAccessContext = (userId: string, openId: string) => `tiktok-access:${userId}:${openId}`;
export const tikTokRefreshContext = (userId: string, openId: string) => `tiktok-refresh:${userId}:${openId}`;

export const tikTokAccessRefreshMarginMs = 5 * 60 * 1000;
const keyVersion = 1;

type ConnectionRef = { id?: string; userId: string };

export type TikTokTokenService = {
  // Seals a fresh token set for a connect (saved with the connection).
  sealTokenSet: (userId: string, tokens: TikTokTokenSet) => SealedTikTokCredential;
  getAccessToken: (connection: ConnectionRef) => Promise<string>;
  // Refreshes now even when the access token is still fresh (the sweeper).
  refreshNow: (connection: ConnectionRef) => Promise<void>;
  // Best effort, never throws: revokes the connection's grant at TikTok.
  revokeConnection: (connection: ConnectionRef) => Promise<boolean>;
  // Best effort, never throws: a credential read before its row was replaced.
  revokeDetached: (credential: TikTokCredential) => Promise<boolean>;
  // Best effort, never throws: a token that was never stored.
  revokeAccessToken: (accessToken: string) => Promise<boolean>;
  // Best effort, never throws: every direct TikTok connection of the member.
  revokeAllForUser: (userId: string) => Promise<void>;
};

const trace = (operation: string, outcome: string, error?: unknown) => {
  // Kind and TikTok's short error code only; never tokens, codes or ids.
  console.warn('TikTok token trace', JSON.stringify({
    operation,
    outcome,
    ...(error instanceof TikTokApiError ? { kind: error.kind, ...(error.code ? { code: error.code } : {}) } : {}),
    ...(error instanceof Error && !(error instanceof TikTokApiError) ? { error: error.name } : {})
  }));
};

export const createTikTokTokenService = ({
  client,
  tokenBox,
  credentials,
  now = () => new Date(),
  refreshMarginMs = tikTokAccessRefreshMarginMs
}: {
  client: Pick<TikTokClient, 'refreshAccessToken' | 'revokeAccessToken'>;
  tokenBox: TikTokTokenBox;
  credentials: TikTokCredentialStore;
  now?: () => Date;
  refreshMarginMs?: number;
}): TikTokTokenService => {
  const refreshes = new Map<string, Promise<string>>();

  const seal = (userId: string, tokens: TikTokTokenSet) => ({
    accessTokenSealed: tokenBox.seal(tokens.accessToken, tikTokAccessContext(userId, tokens.openId)),
    accessExpiresAt: tokens.accessExpiresAt.toISOString(),
    refreshTokenSealed: tokenBox.seal(tokens.refreshToken, tikTokRefreshContext(userId, tokens.openId)),
    refreshExpiresAt: tokens.refreshExpiresAt.toISOString(),
    scopes: [...tokens.scopes]
  });

  const isFresh = (credential: TikTokCredential) =>
    Date.parse(credential.accessExpiresAt) - now().getTime() > refreshMarginMs;

  const openAccess = (credential: TikTokCredential) => {
    try {
      return tokenBox.open(credential.accessTokenSealed, tikTokAccessContext(credential.userId, credential.openId));
    } catch {
      // Wrong key or a damaged row: unusable, but never deleted here (a key
      // mistake must not wipe every member's TikTok connection).
      throw new TikTokReconnectRequiredError();
    }
  };

  const openRefresh = (credential: TikTokCredential) => {
    try {
      return tokenBox.open(credential.refreshTokenSealed, tikTokRefreshContext(credential.userId, credential.openId));
    } catch {
      throw new TikTokReconnectRequiredError();
    }
  };

  const read = async (connection: ConnectionRef) => {
    if (!connection.id) throw new TikTokReconnectRequiredError();
    const credential = await credentials.getByConnection(connection.id);
    if (!credential || credential.userId !== connection.userId) throw new TikTokReconnectRequiredError();
    return credential;
  };

  const refresh = async (credential: TikTokCredential): Promise<string> => {
    let tokens: TikTokTokenSet;
    try {
      tokens = await client.refreshAccessToken(openRefresh(credential));
    } catch (error) {
      if (error instanceof TikTokApiError && error.kind === 'auth') {
        // Only the version this refresh read; a newer one another instance
        // saved meanwhile stays and is used.
        const deleted = await credentials.delete({
          connectionId: credential.connectionId, expectedRefreshTokenSealed: credential.refreshTokenSealed
        });
        trace('refresh', deleted ? 'credential_deleted' : 'credential_changed', error);
        if (!deleted) {
          const current = await credentials.getByConnection(credential.connectionId);
          if (current && current.userId === credential.userId && isFresh(current)) return openAccess(current);
        }
        throw new TikTokReconnectRequiredError();
      }
      trace('refresh', 'failed', error);
      throw error;
    }
    if (tokens.openId !== credential.openId) {
      trace('refresh', 'account_mismatch');
      throw new TikTokApiError({ operation: 'refreshAccessToken', kind: 'bad_response' });
    }
    const saved = await credentials.updateTokens({
      connectionId: credential.connectionId,
      expectedRefreshTokenSealed: credential.refreshTokenSealed,
      tokens: seal(credential.userId, tokens)
    });
    if (!saved) {
      // Another instance rotated first (or the connection went away): use the
      // stored token when it is fresh, else this one, which TikTok accepts.
      const current = await credentials.getByConnection(credential.connectionId);
      if (!current || current.userId !== credential.userId) throw new TikTokReconnectRequiredError();
      if (isFresh(current)) return openAccess(current);
    }
    return tokens.accessToken;
  };

  // One refresh per connection in this process; later callers share it.
  const refreshOnce = (connection: ConnectionRef, force: boolean): Promise<string> => {
    const key = connection.id ?? '';
    const running = refreshes.get(key);
    if (running) return running;
    const flight = (async () => {
      const credential = await read(connection);
      if (!force && isFresh(credential)) return openAccess(credential);
      return refresh(credential);
    })();
    refreshes.set(key, flight);
    return flight.finally(() => {
      if (refreshes.get(key) === flight) refreshes.delete(key);
    });
  };

  const revokeAccessToken = async (accessToken: string) => {
    try {
      await client.revokeAccessToken(accessToken);
      return true;
    } catch (error) {
      trace('revoke', 'failed', error);
      return false;
    }
  };

  const revokeConnection = async (connection: ConnectionRef) => {
    let accessToken: string;
    try {
      accessToken = await refreshOnce(connection, false);
    } catch (error) {
      if (!(error instanceof TikTokReconnectRequiredError)) trace('revoke', 'token_unavailable', error);
      return false;
    }
    return revokeAccessToken(accessToken);
  };

  return {
    sealTokenSet: (userId, tokens) => ({ openId: tokens.openId, keyVersion, ...seal(userId, tokens) }),
    getAccessToken: async (connection) => {
      const credential = await read(connection);
      if (isFresh(credential)) return openAccess(credential);
      return refreshOnce(connection, false);
    },
    refreshNow: async (connection) => {
      await refreshOnce(connection, true);
    },
    revokeConnection,
    // Never writes: the row is already gone or replaced.
    revokeDetached: async (credential) => {
      try {
        if (isFresh(credential)) return await revokeAccessToken(openAccess(credential));
        const tokens = await client.refreshAccessToken(openRefresh(credential));
        return await revokeAccessToken(tokens.accessToken);
      } catch (error) {
        if (!(error instanceof TikTokReconnectRequiredError)) trace('revoke', 'token_unavailable', error);
        return false;
      }
    },
    revokeAccessToken,
    revokeAllForUser: async (userId) => {
      let owned: TikTokCredential[];
      try {
        owned = await credentials.listForUser(userId);
      } catch (error) {
        trace('revoke', 'list_failed', error);
        return;
      }
      for (const credential of owned) {
        await revokeConnection({ id: credential.connectionId, userId });
      }
    }
  };
};
