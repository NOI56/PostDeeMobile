import type { TikTokCredentialStore } from '../tikTok/tikTokCredentialStore.js';
import {
  readConnectionProvider,
  type SocialConnection,
  type SocialConnectionPlatform,
  type SocialConnectionProvider
} from './socialConnectionStore.js';

/**
 * Which provider may post for each platform with SOCIAL_PUBLISHER=postproxy.
 * The one place every reader (connections payload, readiness, post target
 * resolver, publishing options) asks.
 *
 * - Default: every platform needs a POSTPROXY row.
 * - TIKTOK_PUBLISHER=direct: TikTok needs a TIKTOK row with stored tokens; a
 *   TikTok row saved through PostProxy, or one whose tokens are gone, reads
 *   "reconnect needed". YouTube, Instagram and Facebook keep PostProxy.
 * - A reminder channel (REMINDER) is always active: no provider posts to it,
 *   so it never reads "reconnect needed". Posting resolvers never take it as
 *   an automatic target (socialAccountTargets.ts).
 */
export type SocialProviderRules = {
  tikTokDirect: boolean;
  activeProvider: (platform: SocialConnectionPlatform) => SocialConnectionProvider;
  isActive: (connection: SocialConnection) => Promise<boolean>;
};

export const createSocialProviderRules = ({ tikTokDirect = false, tikTokCredentials }: {
  tikTokDirect?: boolean;
  tikTokCredentials?: Pick<TikTokCredentialStore, 'getByConnection'>;
} = {}): SocialProviderRules => {
  if (tikTokDirect && !tikTokCredentials) throw new Error('Direct TikTok needs the TikTok credential store');
  const activeProvider = (platform: SocialConnectionPlatform): SocialConnectionProvider =>
    tikTokDirect && platform === 'TIKTOK' ? 'TIKTOK' : 'POSTPROXY';
  return {
    tikTokDirect,
    activeProvider,
    isActive: async (connection) => {
      if (readConnectionProvider(connection) === 'REMINDER') return true;
      const expected = activeProvider(connection.platform);
      if (readConnectionProvider(connection) !== expected) return false;
      if (expected !== 'TIKTOK') return true;
      if (!connection.id) return false;
      const credential = await tikTokCredentials!.getByConnection(connection.id);
      return Boolean(credential && credential.userId === connection.userId);
    }
  };
};

// The ids of the connections that need a reconnect (rows without an id are
// keyed by their provider account id).
export const readReconnectRequiredKeys = async (rules: SocialProviderRules, connections: SocialConnection[]) => {
  const keys = new Set<string>();
  for (const connection of connections) {
    if (!(await rules.isActive(connection))) keys.add(connectionKey(connection));
  }
  return keys;
};

export const connectionKey = (connection: Pick<SocialConnection, 'id' | 'postPeerAccountId'>) =>
  connection.id ?? `account:${connection.postPeerAccountId}`;

// Direct TikTok connections keep `tiktok:<open_id>` as their provider account
// id (tikTokProviderAccountId), which a post's TikTok target carries too.
// PostProxy ids never use that prefix.
export const isTikTokDirectAccountId = (accountId: string | undefined): boolean =>
  typeof accountId === 'string' && accountId.startsWith('tiktok:') && accountId.length > 'tiktok:'.length;
