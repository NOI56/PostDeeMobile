import type { AuthUser } from '../auth/authTypes.js';
import type { SubscriptionPlan, SubscriptionStore } from './subscriptionStore.js';

// Post units per calendar month; null would mean unlimited (no plan is
// unlimited now; the null path stays for the billing answer's shape).
// Business has 700 a month (owner decision, 2026-12-09; unlimited from
// 2026-11-24, 400 before that). Every plan also follows the daily
// per-platform limit (platformDailyPostLimits.ts). Basic has no monthly
// allowance: its posts and AI captions come only from the one-time welcome
// grant after phone verification (owner decision 2026-12-07; it had 3 posts a
// month before). See freeWelcome/freeWelcomeGrant.ts.
export const monthlyPostUnitLimits: Record<SubscriptionPlan, number | null> = {
  BASIC: 0,
  STARTER: 120,
  PRO: 250,
  BUSINESS: 700
};

export const hasUnlimitedPosts = (plan: SubscriptionPlan) => monthlyPostUnitLimits[plan] === null;

// Basic: 0 per month; the welcome grant holds its AI caption credits.
export const monthlyAiCaptionGenerationLimits: Record<SubscriptionPlan, number> = {
  BASIC: 0,
  STARTER: 50,
  PRO: 120,
  BUSINESS: 220
};

// Days ahead a post may be scheduled (owner decision 2026-12-09: Starter 10
// and Pro 15, from 14 and 30; Business stays 30). Posts already scheduled
// further ahead keep their time; only new times and reschedules are checked.
export const maxScheduleAheadDaysByPlan: Record<SubscriptionPlan, number> = {
  BASIC: 0,
  STARTER: 10,
  PRO: 15,
  BUSINESS: 30
};

export const maxProfileLinksByPlan: Record<SubscriptionPlan, number> = {
  BASIC: 2,
  STARTER: 7,
  PRO: 20,
  BUSINESS: 50
};

// Account sets ("account 1", "account 2", ...), each with up to one account
// per platform (owner decision, 2026-11-14). Every plan includes exactly one
// set; more sets are only bought (paid extra account sets, see
// maxExtraAccountSetsByPlan; owner decision 2026-11-24, before that Pro had 2
// and Business 3). Sets a member already holds beyond the limit stay
// connected but locked. Applies only while SOCIAL_MULTI_ACCOUNT_ENABLED is on;
// otherwise every plan gets one set.
export const maxSocialAccountSetsByPlan: Record<SubscriptionPlan, number> = {
  BASIC: 1,
  STARTER: 1,
  PRO: 1,
  BUSINESS: 1
};

// The most bought extra account sets each plan may buy and use (owner
// decision, 2026-12-09: Pro 1, Business 5, Starter and Basic none; from
// 2026-11-24 every paid plan could buy up to 9). Bought sets beyond this stay
// connected but locked, and the store keeps charging for them until the
// member lowers the purchase there.
export const maxExtraAccountSetsByPlan: Record<SubscriptionPlan, number> = {
  BASIC: 0,
  STARTER: 0,
  PRO: 1,
  BUSINESS: 5
};

export const readMaxExtraAccountSets = (plan: SubscriptionPlan | undefined): number =>
  plan ? maxExtraAccountSetsByPlan[plan] ?? 0 : 0;

export const readSocialAccountSetLimit = (
  plan: SubscriptionPlan | undefined,
  multiAccountEnabled: boolean | undefined
): number => (multiAccountEnabled === true && plan ? maxSocialAccountSetsByPlan[plan] ?? 1 : 1);

// Billing status fields. The per-plan table is shown only while the switch
// is on, so the app does not advertise extra account sets before launch.
export const readSocialAccountEntitlements = (
  plan: SubscriptionPlan,
  multiAccountEnabled: boolean | undefined
) => ({
  socialAccountSets: readSocialAccountSetLimit(plan, multiAccountEnabled),
  ...(multiAccountEnabled === true
    ? { socialAccountSetsByPlan: { ...maxSocialAccountSetsByPlan } }
    : {})
});

export type RealClipCaptionEntitlementMode = 'AUDIO_ONLY' | 'AUDIO_WITH_FRAMES';

// Premium store themes follow the effective plan: an active purchase or an
// active admin trial (owner decision, 2026-11-12). Credit top-ups never count.
export const hasPaidProfileThemeMembership = (plan: unknown) =>
  plan === 'STARTER' || plan === 'PRO' || plan === 'BUSINESS';

export const readProfileThemeMembershipPlan = async (
  subscriptions: Pick<SubscriptionStore, 'getPlan'> | undefined,
  owner: AuthUser
): Promise<SubscriptionPlan | undefined> => {
  if (!subscriptions) return undefined;
  // Mock plan headers remain useful for other development features, but cannot
  // prove membership: only the stored purchase and admin trial ledger count.
  const principal: AuthUser = { id: owner.id, provider: owner.provider };
  try {
    const plan = await subscriptions.getPlan(principal);
    return plan === 'BASIC' || plan === 'STARTER' || plan === 'PRO' || plan === 'BUSINESS' ? plan : undefined;
  } catch { return undefined; }
};

export const canSchedulePosts = (plan: SubscriptionPlan) => plan !== 'BASIC';

// Post stats on Home (2026-12-01): a paid-plan benefit, for a purchase or an
// admin trial (the effective plan). The legacy billing field canUseAnalytics
// stays false for older builds; see postStats/postStatsRoutes.ts.
export const canViewPostStats = (plan: SubscriptionPlan | undefined) =>
  plan === 'STARTER' || plan === 'PRO' || plan === 'BUSINESS';

// Every paid plan sends still frames with the clip audio (owner, 2026-11-08),
// and so does Basic while its welcome grant is active (2026-12-07).
// AUDIO_ONLY stays a valid mode for older records and the local template.
export const readRealClipCaptionMode = (
  plan: SubscriptionPlan,
  freeWelcomeActive = false
): RealClipCaptionEntitlementMode | undefined => {
  if (plan === 'STARTER' || plan === 'PRO' || plan === 'BUSINESS') {
    return 'AUDIO_WITH_FRAMES';
  }
  if (plan === 'BASIC' && freeWelcomeActive) return 'AUDIO_WITH_FRAMES';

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
