import { buildPlatformTarget, type PlatformTarget, type ResolveCurrentPlatformTarget } from '../posts/platformTargets.js';
import type { Platform } from '../posts/postStore.js';
import { isReminderPlatform } from '../reminders/reminderChannels.js';
import { createSocialProviderRules, type SocialProviderRules } from './socialConnectionProviders.js';
import {
  SocialAccountLockedError,
  SocialAccountReconnectRequiredError,
  isPublishableSocialPlatform,
  isReminderConnection,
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

// The member's primary account set: the set chosen as active last, else set
// 1. The plan's set limit changes no set's place at the top
// (rankSocialAccountSets), so it is not read here.
export const createPrimaryAccountSetReader = (store: AccountTargetReader) => async (userId: string): Promise<number> => {
  const [connections, sets] = await Promise.all([
    store.listConnections({ userId }),
    store.listAccountSets(userId)
  ]);
  return primarySocialAccountSet(rankSocialAccountSets(sets, connections));
};

// SOCIAL_PUBLISHER=postpeer: an account saved through another provider
// (PostProxy, or direct TikTok, kept after a rollback) throws
// SocialAccountReconnectRequiredError, since PostPeer cannot post with it.
export const assertPostPeerPublishableAccount = (account: SocialConnection | undefined) => {
  if (account && readConnectionProvider(account) !== 'POSTPEER') throw new SocialAccountReconnectRequiredError();
  return account;
};

// A reminder channel is never an automatic target: the post routes send
// posts to it as reminder posts (modules/reminders). Reaching one here means
// the slot changed since the route looked, so the target reads as gone.
export const createSocialAccountTargetResolver = (
  store: AccountTargetReader
): ResolveCurrentPlatformTarget => async (input): Promise<PlatformTarget | undefined> => {
  const found = await findSocialAccountForTarget(store, input);
  if (found && isReminderConnection(found)) return undefined;
  const account = assertPostPeerPublishableAccount(found);
  return account ? buildPlatformTarget(account) : undefined;
};

// Reminder posts: the platform's account must be a reminder channel; any
// other account (or none) reads as gone. Locked sets throw like the
// automatic resolvers.
export const createReminderAccountTargetResolver = (
  store: AccountTargetReader
): ResolveCurrentPlatformTarget => async (input): Promise<PlatformTarget | undefined> => {
  const account = await findSocialAccountForTarget(store, input);
  return account && isReminderConnection(account) ? buildPlatformTarget(account) : undefined;
};

// The platforms whose account (the chosen set, else the primary set) is a
// reminder channel, in the given order. Only Instagram and Facebook can be
// one, so other platforms cost no read. Locked sets throw
// SocialAccountLockedError.
export const readReminderTargetPlatforms = async (
  store: AccountTargetReader,
  input: { userId: string; platforms: Platform[]; accountSet?: number; accountLimit?: number }
): Promise<Platform[]> => {
  const reminders: Platform[] = [];
  for (const platform of input.platforms) {
    if (!isReminderPlatform(platform)) continue;
    const account = await findSocialAccountForTarget(store, {
      userId: input.userId, platform,
      ...(input.accountSet !== undefined ? { accountSet: input.accountSet } : {}),
      ...(input.accountLimit !== undefined ? { accountLimit: input.accountLimit } : {})
    });
    if (account && isReminderConnection(account)) reminders.push(platform);
  }
  return reminders;
};

// SOCIAL_PUBLISHER=postproxy: the same lookup, but an account the provider
// rules do not accept (saved through PostPeer, or with TIKTOK_PUBLISHER=direct
// a TikTok account saved through PostProxy or without stored tokens) throws
// SocialAccountReconnectRequiredError. A direct TikTok account is a normal
// target: its platform row goes to PostDee's own TikTok runner
// (isTikTokDirectAccountId).
export const createPostProxySocialAccountTargetResolver = (
  store: AccountTargetReader,
  rules: SocialProviderRules = createSocialProviderRules()
): ResolveCurrentPlatformTarget => async (input): Promise<PlatformTarget | undefined> => {
  const account = await findSocialAccountForTarget(store, input);
  if (account && isReminderConnection(account)) return undefined;
  if (account && !(await rules.isActive(account))) throw new SocialAccountReconnectRequiredError();
  return account ? buildPlatformTarget(account) : undefined;
};
