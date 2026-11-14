import { buildPlatformTarget, type PlatformTarget, type ResolveCurrentPlatformTarget } from '../posts/platformTargets.js';
import {
  SocialAccountLockedError,
  isPublishableSocialPlatform,
  isSocialConnectionLocked,
  type SocialConnection,
  type SocialConnectionStore
} from './socialConnectionStore.js';

// The member's account a post targets on one platform: the chosen connection
// id, else the account a post is bound to (provider id), else the primary.
// An account ranked beyond `accountLimit` throws SocialAccountLockedError.
export const findSocialAccountForTarget = async (
  store: Pick<SocialConnectionStore, 'listConnections'>,
  input: Parameters<ResolveCurrentPlatformTarget>[0]
): Promise<SocialConnection | undefined> => {
  if (!isPublishableSocialPlatform(input.platform)) {
    return undefined;
  }

  const accounts = await store.listConnections({ userId: input.userId, platform: input.platform });
  const rank = input.connectionId !== undefined
    ? accounts.findIndex((account) => account.id === input.connectionId)
    : input.accountId !== undefined
      ? accounts.findIndex((account) => account.postPeerAccountId === input.accountId)
      : 0;
  const account = rank >= 0 ? accounts[rank] : undefined;
  if (!account) {
    return undefined;
  }
  if (input.accountLimit !== undefined && isSocialConnectionLocked(rank, input.accountLimit)) {
    throw new SocialAccountLockedError();
  }
  return account;
};

export const createSocialAccountTargetResolver = (
  store: Pick<SocialConnectionStore, 'listConnections'>
): ResolveCurrentPlatformTarget => async (input): Promise<PlatformTarget | undefined> => {
  const account = await findSocialAccountForTarget(store, input);
  return account ? buildPlatformTarget(account) : undefined;
};
