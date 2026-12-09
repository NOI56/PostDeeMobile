import type { ServerConfig } from '../config/env.js';
import {
  scheduledPublishRenewalGraceMs,
  type SubscriptionPlan,
  type SubscriptionStore
} from '../modules/subscriptions/subscriptionStore.js';

// Stored as each platform result's errorMessage when a scheduled post comes
// due after the owner's paid plan ended. The post itself becomes FAILED.
export const paidPlanRequiredPublishError = 'PAID_PLAN_REQUIRED';

export type ReadOwnerPlan = (ownerId: string) => Promise<SubscriptionPlan>;

// Local mock development may take the plan from a per-request header.
export const allowsSubscriptionPlanOverride = (
  config: Pick<ServerConfig, 'nodeEnv' | 'authProvider'>
) => config.nodeEnv !== 'production' && config.authProvider === 'mock';

const planRank: Record<SubscriptionPlan, number> = { BASIC: 0, STARTER: 1, PRO: 2, BUSINESS: 3 };

// Scheduling is a paid feature, so the worker re-reads the owner's plan when a
// scheduled post comes due (and the PostProxy outbox and schedule guard while
// it waits). Where the plan came from a request header (local mock
// development) it cannot be re-read, so no check applies there.
//
// Renewal grace (`renewalGraceMs`, 24 hours unless set): a purchase row still
// ACTIVE whose stored period end passed less than that long ago counts as its
// plan, so a check made before RevenueCat's late RENEWAL event never cancels
// a paying member's schedule. The stronger of that plan and getPlan (which
// includes trials) wins. No grace once the row is no longer ACTIVE
// (EXPIRATION, refund, hold) or without a stored row. The plan row does not
// record whether renewal was turned off, so a member who cancelled keeps the
// grace until RevenueCat's EXPIRATION arrives (at most 24 hours).
export const createScheduledPublishPlanReader = ({
  config,
  subscriptionStore,
  renewalGraceMs = scheduledPublishRenewalGraceMs,
  now = () => new Date()
}: {
  config: Pick<ServerConfig, 'nodeEnv' | 'authProvider'>;
  subscriptionStore: Pick<SubscriptionStore, 'getPlan' | 'readStoredSubscription'>;
  renewalGraceMs?: number;
  now?: () => Date;
}): ReadOwnerPlan | undefined => {
  if (allowsSubscriptionPlanOverride(config)) return undefined;
  return async (ownerId) => {
    const plan = await subscriptionStore.getPlan({ id: ownerId, provider: config.authProvider });
    if (plan === 'BUSINESS' || renewalGraceMs <= 0 || !subscriptionStore.readStoredSubscription) return plan;
    const stored = await subscriptionStore.readStoredSubscription(ownerId);
    const endMs = stored?.currentPeriodEnd ? Date.parse(stored.currentPeriodEnd) : Number.NaN;
    const nowMs = now().getTime();
    const inGrace = stored?.status === 'ACTIVE' && Number.isFinite(endMs) && endMs <= nowMs &&
      nowMs < endMs + renewalGraceMs;
    return inGrace && planRank[stored.plan] > planRank[plan] ? stored.plan : plan;
  };
};
