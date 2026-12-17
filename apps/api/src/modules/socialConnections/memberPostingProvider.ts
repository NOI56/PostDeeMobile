import type { AuthUser } from '../auth/authTypes.js';
import type { ResolveCurrentPlatformTarget } from '../posts/platformTargets.js';
import type { Platform, PostPublishProvider } from '../posts/postStore.js';
import { isReminderPlatform } from '../reminders/reminderChannels.js';
import type { SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import {
  createPostProxySocialAccountTargetResolver,
  createSocialAccountTargetResolver
} from './socialAccountTargets.js';
import {
  readConnectionProvider,
  type SocialConnection,
  type SocialConnectionPlatform,
  type SocialConnectionStore
} from './socialConnectionStore.js';

/**
 * Free plan on PostPeer, paid plans on PostProxy
 * (SOCIAL_FREE_PLAN_PUBLISHER=postpeer, only with SOCIAL_PUBLISHER=postproxy).
 * The one place that decides which provider a member connects and posts
 * through, and which platforms the free plan includes. With the switch off
 * nothing here is used and every member stays on SOCIAL_PUBLISHER.
 *
 * - A paid plan (purchase or admin trial) posts through PostProxy.
 * - BASIC with at least one saved PostProxy connection (the grace after a
 *   paid plan ended, until group cleanup removes it) stays on PostProxy.
 * - Any other BASIC member posts through PostPeer.
 *
 * Rows of the other provider read "reconnect needed" with the reason
 * `plan_changed`; a post's targets therefore always share one provider.
 */
export type MemberPostingProvider = 'POSTPEER' | 'POSTPROXY';

// The platforms the free plan can connect and post to while the switch is on.
export const freePlanPlatforms: readonly SocialConnectionPlatform[] = ['TIKTOK', 'YOUTUBE_SHORTS'];

// BASIC members cannot connect or post to the other automatic platforms.
// Reminder platforms are open to every plan (owner decision 2026-12-16).
export const isPlanLockedPlatform = (plan: SubscriptionPlan, platform: Platform): boolean =>
  plan === 'BASIC' && !isReminderPlatform(platform) && !(freePlanPlatforms as readonly string[]).includes(platform);

export const readPlanLockedPlatforms = (plan: SubscriptionPlan, platforms: readonly Platform[]): Platform[] =>
  platforms.filter((platform) => isPlanLockedPlatform(plan, platform));

// 403 for a connect or a post to a platform the member's plan does not include.
export const planPlatformNotIncludedResponse = {
  status: 'error',
  code: 'PLAN_PLATFORM_NOT_INCLUDED',
  message: 'This platform needs a paid plan'
} as const;

// Why a row of the other provider needs a reconnect (additive field).
export const planChangedReconnectReason = 'plan_changed';

// Why a PostProxy row needs a reconnect: PostProxy reported the profile
// disconnected after the platform rejected its credentials
// (postProxyProfileWebhooks.ts).
export const providerDisconnectedReconnectReason = 'disconnected';

export const readMemberPostingProvider = (
  plan: SubscriptionPlan,
  connections: readonly Pick<SocialConnection, 'provider'>[]
): MemberPostingProvider =>
  plan !== 'BASIC' || connections.some((connection) => readConnectionProvider(connection) === 'POSTPROXY')
    ? 'POSTPROXY'
    : 'POSTPEER';

export type MemberPosting = { plan: SubscriptionPlan; provider: MemberPostingProvider };

export type MemberPostingReader = {
  // The member's plan and provider now. `connections` saves a second read
  // when the caller already listed the member's connections.
  read: (authUser: AuthUser, input?: { connections?: readonly SocialConnection[] }) => Promise<MemberPosting>;
};

export const createMemberPostingReader = ({ readPlan, store }: {
  // The plan reader the entitlements use (purchases and admin trials).
  readPlan: (authUser: AuthUser) => Promise<SubscriptionPlan>;
  store: Pick<SocialConnectionStore, 'listConnections'>;
}): MemberPostingReader => ({
  read: async (authUser, { connections } = {}) => {
    const [plan, saved] = await Promise.all([
      readPlan(authUser),
      connections ?? store.listConnections({ userId: authUser.id })
    ]);
    return { plan, provider: readMemberPostingProvider(plan, saved) };
  }
});

// How POST /posts and the daily-limit check post for one member: the
// account lookup of the member's provider (an account of the other provider
// throws SocialAccountReconnectRequiredError) and the post's publishProvider
// (undefined is a PostPeer post, sent by the due-post loop).
export type MemberPostPublishing = {
  provider: MemberPostingProvider;
  publishProvider?: PostPublishProvider;
  resolvePlatformTarget: ResolveCurrentPlatformTarget;
};

export type ReadMemberPostPublishing = (input: { userId: string; plan: SubscriptionPlan }) => Promise<MemberPostPublishing>;

export const createMemberPostPublishingReader = (
  store: Pick<SocialConnectionStore, 'listConnections' | 'listAccountSets'>
): ReadMemberPostPublishing => {
  const postPeerTargets = createSocialAccountTargetResolver(store);
  const postProxyTargets = createPostProxySocialAccountTargetResolver(store);
  return async ({ userId, plan }) => {
    const provider = readMemberPostingProvider(plan, await store.listConnections({ userId }));
    return provider === 'POSTPROXY'
      ? { provider, publishProvider: 'POSTPROXY', resolvePlatformTarget: postProxyTargets }
      : { provider, resolvePlatformTarget: postPeerTargets };
  };
};
