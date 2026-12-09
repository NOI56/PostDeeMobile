import type { AuthUser } from '../auth/authTypes.js';
import {
  hasPaidProfileThemeMembership, readProfileThemeMembershipPlan
} from '../subscriptions/subscriptionEntitlements.js';
import type { SubscriptionStore } from '../subscriptions/subscriptionStore.js';

/** Where members without the chat, and anyone else, reach the team. */
export const supportEmail = 'postdee.support@gmail.com';

/**
 * Whether the member may write in the in-app support chat. Owner decision
 * 2026-12-09: the chat (Dot and the team) is part of the paid plans, Starter,
 * Pro and Business, by purchase or admin trial; the free plan (Basic) emails
 * the team instead. Reading the chat, its pictures and team replies stays open
 * to everyone. When the plan cannot be read, the member is not locked out: a
 * paying member must always be able to ask for help.
 */
export type SupportChatAccess = (member: AuthUser) => Promise<boolean>;

export const createSupportChatAccess = (subscriptions: Pick<SubscriptionStore, 'getPlan'> | undefined): SupportChatAccess =>
  async member => {
    const plan = await readProfileThemeMembershipPlan(subscriptions, member);
    return plan === undefined || hasPaidProfileThemeMembership(plan);
  };
