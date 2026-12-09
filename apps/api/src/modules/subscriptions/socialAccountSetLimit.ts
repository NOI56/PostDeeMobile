import { maxSocialAccountSetsWithExtras } from '../billing/extraAccountSetCatalog.js';
import { readPaidExtraAccountSets, type ExtraAccountSetSubscription } from '../billing/extraAccountSetStore.js';
import { readMaxExtraAccountSets, readSocialAccountSetLimit } from './subscriptionEntitlements.js';
import { scheduledPublishRenewalGraceMs, type SubscriptionPlan } from './subscriptionStore.js';

// The most sets anyone may use without bought extra sets: every plan
// includes one (2026-11-24; Business had 3 before). Set numbers up to
// maxSocialAccountSets (socialConnectionStore.ts) stay valid, because sets
// 2 and 3 may still hold accounts from before.
export const socialAccountSetMaxWithoutExtras = 1;

/**
 * How many account sets a member may use (paid extra account sets,
 * 2026-11-23; every plan includes one set since 2026-11-24):
 *
 * - included = the plan table, 1 (multi-account off: 1)
 * - paid = bought sets the store still counts (not expired, before the access
 *   end); 0 while extra sets are off
 * - bought = paid, capped by the plan's extra sets (maxExtraAccountSetsByPlan:
 *   Pro 1, Business 5, Starter and Basic 0; 2026-12-09) and by 10 sets in
 *   total; 0 without a plan
 * - limit = included + bought; max = 10 with extra sets on, else 1 (the set
 *   numbers that may exist, not what the plan allows)
 *
 * With extra sets off this is exactly the plan limit.
 */
export type SocialAccountSetAllowance = {
  included: number;
  paid: number;
  bought: number;
  limit: number;
  max: number;
  extraSetsEnabled: boolean;
};

export const readSocialAccountSetAllowance = ({
  plan,
  multiAccountEnabled,
  extraSetsEnabled,
  subscription,
  nowMs,
  renewalGraceMs = 0
}: {
  plan: SubscriptionPlan | undefined;
  multiAccountEnabled: boolean | undefined;
  // The effective switch (readExtraAccountSetsEnabled).
  extraSetsEnabled: boolean | undefined;
  subscription?: Pick<ExtraAccountSetSubscription, 'boughtSets' | 'status' | 'periodEnd'> &
    Partial<Pick<ExtraAccountSetSubscription, 'willRenew'>> | null;
  nowMs: number;
  // Scheduled publishing only (readPaidExtraAccountSets).
  renewalGraceMs?: number;
}): SocialAccountSetAllowance => {
  const included = readSocialAccountSetLimit(plan, multiAccountEnabled);
  const enabled = extraSetsEnabled === true && multiAccountEnabled === true;
  const paid = enabled ? readPaidExtraAccountSets(subscription, nowMs, renewalGraceMs) : 0;
  const bought = !enabled || !plan || plan === 'BASIC'
    ? 0
    : Math.min(paid, readMaxExtraAccountSets(plan), Math.max(0, maxSocialAccountSetsWithExtras - included));
  return {
    included,
    paid,
    bought,
    limit: included + bought,
    max: enabled ? maxSocialAccountSetsWithExtras : socialAccountSetMaxWithoutExtras,
    extraSetsEnabled: enabled
  };
};

export type ReadExtraAccountSetSubscription = (userId: string) => Promise<ExtraAccountSetSubscription | undefined>;

// The set limit for workers that already read the owner's plan.
export type ReadOwnerSocialAccountSetLimit = (userId: string, plan: SubscriptionPlan | undefined) => Promise<number>;

/**
 * One reader for every call site: reads the bought sets only while extra
 * sets are on, so with the switch off nothing new is read.
 * `readScheduledPublishLimit` is the limit for scheduled publishing (the
 * PostProxy schedule guard and outbox, the in-process and BullMQ
 * publishers): a renewing add-on keeps counting for
 * scheduledPublishRenewalGraceMs past its access end. Every other caller
 * uses `read` or `readLimit`, which keep the stored access end.
 */
export const createSocialAccountSetAllowanceReader = ({
  multiAccountEnabled,
  extraSetsEnabled,
  readSubscription,
  now = () => new Date()
}: {
  multiAccountEnabled: boolean | undefined;
  extraSetsEnabled: boolean | undefined;
  readSubscription?: ReadExtraAccountSetSubscription;
  now?: () => Date;
}) => {
  const enabled = extraSetsEnabled === true && multiAccountEnabled === true && Boolean(readSubscription);
  const readAllowance = async (userId: string, plan: SubscriptionPlan | undefined, renewalGraceMs: number):
    Promise<SocialAccountSetAllowance & { subscription?: ExtraAccountSetSubscription }> => {
    const subscription = enabled ? await readSubscription!(userId) : undefined;
    return {
      ...readSocialAccountSetAllowance({ plan, multiAccountEnabled, extraSetsEnabled: enabled, subscription,
        nowMs: now().getTime(), renewalGraceMs }),
      ...(subscription ? { subscription } : {})
    };
  };
  const read = (userId: string, plan: SubscriptionPlan | undefined) => readAllowance(userId, plan, 0);
  const readLimit: ReadOwnerSocialAccountSetLimit = async (userId, plan) => (await read(userId, plan)).limit;
  const readScheduledPublishLimit: ReadOwnerSocialAccountSetLimit = async (userId, plan) =>
    (await readAllowance(userId, plan, scheduledPublishRenewalGraceMs)).limit;
  return { enabled, read, readLimit, readScheduledPublishLimit };
};

export type SocialAccountSetAllowanceReader = ReturnType<typeof createSocialAccountSetAllowanceReader>;
