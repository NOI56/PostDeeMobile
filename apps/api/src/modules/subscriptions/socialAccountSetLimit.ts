import { maxSocialAccountSetsWithExtras } from '../billing/extraAccountSetCatalog.js';
import { readPaidExtraAccountSets, type ExtraAccountSetSubscription } from '../billing/extraAccountSetStore.js';
import { readSocialAccountSetLimit } from './subscriptionEntitlements.js';
import type { SubscriptionPlan } from './subscriptionStore.js';

// The most sets anyone holds without bought extra sets (Business). Equal to
// maxSocialAccountSets in socialConnectionStore.ts.
export const socialAccountSetMaxWithoutExtras = 3;

/**
 * How many account sets a member may use (paid extra account sets,
 * 2026-11-23):
 *
 * - included = the plan table (multi-account off: 1)
 * - paid = bought sets the store still counts (not expired, before the access
 *   end); 0 while extra sets are off
 * - bought = paid, capped at 10 sets in total; 0 without a plan or on BASIC
 * - limit = included + bought; max = 10 with extra sets on, else 3
 *
 * With extra sets off this is exactly the plan limit of before.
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
  nowMs
}: {
  plan: SubscriptionPlan | undefined;
  multiAccountEnabled: boolean | undefined;
  // The effective switch (readExtraAccountSetsEnabled).
  extraSetsEnabled: boolean | undefined;
  subscription?: Pick<ExtraAccountSetSubscription, 'boughtSets' | 'status' | 'periodEnd'> | null;
  nowMs: number;
}): SocialAccountSetAllowance => {
  const included = readSocialAccountSetLimit(plan, multiAccountEnabled);
  const enabled = extraSetsEnabled === true && multiAccountEnabled === true;
  const paid = enabled ? readPaidExtraAccountSets(subscription, nowMs) : 0;
  const bought = !enabled || !plan || plan === 'BASIC'
    ? 0
    : Math.min(paid, Math.max(0, maxSocialAccountSetsWithExtras - included));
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
  const read = async (userId: string, plan: SubscriptionPlan | undefined): Promise<SocialAccountSetAllowance & {
    subscription?: ExtraAccountSetSubscription;
  }> => {
    const subscription = enabled ? await readSubscription!(userId) : undefined;
    return {
      ...readSocialAccountSetAllowance({ plan, multiAccountEnabled, extraSetsEnabled: enabled, subscription,
        nowMs: now().getTime() }),
      ...(subscription ? { subscription } : {})
    };
  };
  const readLimit: ReadOwnerSocialAccountSetLimit = async (userId, plan) => (await read(userId, plan)).limit;
  return { enabled, read, readLimit };
};

export type SocialAccountSetAllowanceReader = ReturnType<typeof createSocialAccountSetAllowanceReader>;
