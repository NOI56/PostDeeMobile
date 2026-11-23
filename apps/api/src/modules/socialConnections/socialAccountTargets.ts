import { buildPlatformTarget, type PlatformTarget, type ResolveCurrentPlatformTarget } from '../posts/platformTargets.js';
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

// SOCIAL_PUBLISHER=postpeer: an account saved through PostProxy (kept after
// a rollback) throws SocialAccountReconnectRequiredError, since PostPeer
// cannot post with a PostProxy profile id.
export const assertPostPeerPublishableAccount = (account: SocialConnection | undefined) => {
  if (account && readConnectionProvider(account) === 'POSTPROXY') throw new SocialAccountReconnectRequiredError();
  return account;
};

export const createSocialAccountTargetResolver = (
  store: AccountTargetReader
): ResolveCurrentPlatformTarget => async (input): Promise<PlatformTarget | undefined> => {
  const account = assertPostPeerPublishableAccount(await findSocialAccountForTarget(store, input));
  return account ? buildPlatformTarget(account) : undefined;
};

// SOCIAL_PUBLISHER=postproxy: the same lookup, but an account saved through
// PostPeer throws SocialAccountReconnectRequiredError (PostProxy cannot post
// with it).
export const createPostProxySocialAccountTargetResolver = (
  store: AccountTargetReader
): ResolveCurrentPlatformTarget => async (input): Promise<PlatformTarget | undefined> => {
  const account = await findSocialAccountForTarget(store, input);
  if (account && readConnectionProvider(account) !== 'POSTPROXY') throw new SocialAccountReconnectRequiredError();
  return account ? buildPlatformTarget(account) : undefined;
};
