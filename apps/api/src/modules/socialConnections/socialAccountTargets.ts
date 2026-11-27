import { buildPlatformTarget, type PlatformTarget, type ResolveCurrentPlatformTarget } from '../posts/platformTargets.js';
import type { Platform } from '../posts/postStore.js';
import { TikTokPublishingError } from './postPeerTikTokClient.js';
import { createSocialProviderRules, type SocialProviderRules } from './socialConnectionProviders.js';
import {
  SocialAccountLockedError,
  SocialAccountReconnectRequiredError,
  isPublishableSocialPlatform,
  readConnectionProvider,
  isSocialAccountSetLocked,
  primarySocialAccountSet,
  rankSocialAccountSets,
  readConnectionSetNumber,
  type SocialConnection,
  type SocialConnectionStore
} from './socialConnectionStore.js';

type AccountTargetReader = Pick<SocialConnectionStore, 'listConnections' | 'listAccountSets'>;

// The member's account a post targets on one platform: the account bound to
// the post (provider id), else the platform's account in the chosen set, else
// in the primary set. With `accountLimit`, an account whose set is locked for
// the plan throws SocialAccountLockedError.
export const findSocialAccountForTarget = async (
  store: AccountTargetReader,
  input: Parameters<ResolveCurrentPlatformTarget>[0]
): Promise<SocialConnection | undefined> => {
  if (!isPublishableSocialPlatform(input.platform)) {
    return undefined;
  }

  const [connections, sets] = await Promise.all([
    store.listConnections({ userId: input.userId }),
    store.listAccountSets(input.userId)
  ]);
  const ranked = rankSocialAccountSets(sets, connections, input.accountLimit ?? 0);
  const isLocked = (setNumber: number) =>
    input.accountLimit !== undefined && isSocialAccountSetLocked(ranked, setNumber, input.accountLimit);

  if (input.accountId !== undefined) {
    const bound = connections.find((connection) =>
      connection.platform === input.platform && connection.postPeerAccountId === input.accountId);
    if (bound && isLocked(readConnectionSetNumber(bound))) throw new SocialAccountLockedError();
    return bound;
  }

  const setNumber = input.accountSet ?? primarySocialAccountSet(ranked);
  if (isLocked(setNumber)) throw new SocialAccountLockedError();
  return connections.find((connection) =>
    connection.platform === input.platform && readConnectionSetNumber(connection) === setNumber);
};

// Finds the account set of a connected account (platform and provider id).
export type AccountSetNumberLookup = (target: { platform: Platform; accountId: string }) => number | undefined;

// Reads one member's connections once and answers set lookups from that
// read, so a list of posts costs one connection read, not one per post.
export const createAccountSetNumberReader = (
  store: Pick<SocialConnectionStore, 'listConnections'>
) => async (userId: string): Promise<AccountSetNumberLookup> => {
  const connections = await store.listConnections({ userId });
  return ({ platform, accountId }) => {
    const connection = connections.find((candidate) =>
      candidate.platform === platform && candidate.postPeerAccountId === accountId);
    return connection ? readConnectionSetNumber(connection) : undefined;
  };
};

// SOCIAL_PUBLISHER=postpeer: an account saved through another provider
// (PostProxy, or direct TikTok, kept after a rollback) throws
// SocialAccountReconnectRequiredError, since PostPeer cannot post with it.
export const assertPostPeerPublishableAccount = (account: SocialConnection | undefined) => {
  if (account && readConnectionProvider(account) !== 'POSTPEER') throw new SocialAccountReconnectRequiredError();
  return account;
};

export const createSocialAccountTargetResolver = (
  store: AccountTargetReader
): ResolveCurrentPlatformTarget => async (input): Promise<PlatformTarget | undefined> => {
  const account = assertPostPeerPublishableAccount(await findSocialAccountForTarget(store, input));
  return account ? buildPlatformTarget(account) : undefined;
};

// Direct TikTok posting is delivered in a later step. Until then a post to a
// direct TikTok account is refused before anything is stored or charged.
export const createTikTokPublishingUnavailableError = () => new TikTokPublishingError(
  'TIKTOK_PUBLISHING_UNAVAILABLE', 503, 'TikTok direct publishing is not available.'
);

// SOCIAL_PUBLISHER=postproxy: the same lookup, but an account the provider
// rules do not accept (saved through PostPeer, or with TIKTOK_PUBLISHER=direct
// a TikTok account saved through PostProxy or without stored tokens) throws
// SocialAccountReconnectRequiredError.
export const createPostProxySocialAccountTargetResolver = (
  store: AccountTargetReader,
  rules: SocialProviderRules = createSocialProviderRules()
): ResolveCurrentPlatformTarget => async (input): Promise<PlatformTarget | undefined> => {
  const account = await findSocialAccountForTarget(store, input);
  if (account && !(await rules.isActive(account))) throw new SocialAccountReconnectRequiredError();
  if (account && readConnectionProvider(account) === 'TIKTOK') throw createTikTokPublishingUnavailableError();
  return account ? buildPlatformTarget(account) : undefined;
};
