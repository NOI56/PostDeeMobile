import type { AuthUser } from '../auth/authTypes.js';
import type { SubscriptionPlan, SubscriptionStore } from './subscriptionStore.js';

export const monthlyPostUnitLimits: Record<SubscriptionPlan, number> = {
  BASIC: 3,
  STARTER: 120,
  PRO: 250,
  BUSINESS: 400
};

export const monthlyAiCaptionGenerationLimits: Record<SubscriptionPlan, number> = {
  BASIC: 0,
  STARTER: 50,
  PRO: 120,
  BUSINESS: 220
};

export const maxScheduleAheadDaysByPlan: Record<SubscriptionPlan, number> = {
  BASIC: 0,
  STARTER: 14,
  PRO: 30,
  BUSINESS: 30
};

export const maxProfileLinksByPlan: Record<SubscriptionPlan, number> = {
  BASIC: 2,
  STARTER: 7,
  PRO: 20,
  BUSINESS: 50
};

export type RealClipCaptionEntitlementMode = 'AUDIO_ONLY' | 'AUDIO_WITH_FRAMES';

// Resolve the purchased plan first; an elevated admin trial is not membership.
export const hasPaidProfileThemeMembership = (plan: unknown) =>
  plan === 'STARTER' || plan === 'PRO' || plan === 'BUSINESS';

export const readPurchasedSubscriptionPlan = async (
  subscriptions: (Pick<SubscriptionStore, 'getPlan'> & Partial<Pick<SubscriptionStore, 'getPurchasedPlan'>>) | undefined,
  owner: AuthUser
): Promise<SubscriptionPlan | undefined> => {
  if (!subscriptions) return undefined;
  // Mock plan headers remain useful for other development features, but cannot
  // prove a purchased membership for this paid-only policy.
  const principal: AuthUser = { id: owner.id, provider: owner.provider };
  try {
    const plan = await (subscriptions.getPurchasedPlan ? subscriptions.getPurchasedPlan(principal) : subscriptions.getPlan(principal));
    return plan === 'BASIC' || plan === 'STARTER' || plan === 'PRO' || plan === 'BUSINESS' ? plan : undefined;
  } catch { return undefined; }
};

export const canSchedulePosts = (plan: SubscriptionPlan) => plan !== 'BASIC';

// Every paid plan sends still frames with the clip audio (owner, 2026-11-08).
// AUDIO_ONLY stays a valid mode for older records and the local template.
export const readRealClipCaptionMode = (
  plan: SubscriptionPlan
): RealClipCaptionEntitlementMode | undefined => {
  if (plan === 'STARTER' || plan === 'PRO' || plan === 'BUSINESS') {
    return 'AUDIO_WITH_FRAMES';
  }

  return undefined;
};

export const readPlanLabel = (plan: SubscriptionPlan) => {
  switch (plan) {
    case 'BASIC':
      return 'Basic';
    case 'STARTER':
      return 'Starter';
    case 'PRO':
      return 'Pro';
    case 'BUSINESS':
      return 'Business';
  }
};
