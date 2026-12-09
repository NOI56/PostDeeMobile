import type { RequestHandler, Router } from 'express';

import type { ServerConfig } from '../../config/env.js';
import type { OwnerMutationCoordinator } from '../account/ownerMutationLock.js';
import { readAuthUser, type AuthUser } from '../auth/authTypes.js';
import {
  createSocialAccountSetAllowanceReader,
  type SocialAccountSetAllowance
} from '../subscriptions/socialAccountSetLimit.js';
import { maxExtraAccountSetsByPlan, readMaxExtraAccountSets } from '../subscriptions/subscriptionEntitlements.js';
import type { SubscriptionPlan, SubscriptionStore } from '../subscriptions/subscriptionStore.js';
import { ManagedUploadServiceError } from '../uploads/managedUploadService.js';
import type { UserStore } from '../users/userStore.js';
import {
  extraAccountSetProductIds,
  extraAccountSetProducts,
  maxSocialAccountSetsWithExtras,
  readExtraAccountSetEntitlementId,
  readExtraAccountSetsEnabled
} from './extraAccountSetCatalog.js';
import { ExtraAccountSetSnapshotUnreadableError, reconcileExtraAccountSets } from './extraAccountSetReconcile.js';
import type { ExtraAccountSetStore, ExtraAccountSetSubscription } from './extraAccountSetStore.js';
import {
  RevenueCatSubscriberUnavailableError,
  type RevenueCatSubscriberClient,
  type RevenueCatSubscriberSnapshot
} from './revenueCatSubscriberClient.js';
import type { RevenueCatSubscriptionPolicyConfig } from './revenueCatSubscriptionPolicy.js';
import { readMemberPlanSalesOrOpen, type PlanSalesService } from '../capacity/planSales.js';

// PLAN_LIMIT (2026-12-09): the plan cannot buy extra sets at all (Starter).
export type ExtraAccountSetIneligibleReason =
  'DISABLED' | 'BASIC_PLAN' | 'TRIAL_ONLY' | 'PLAN_LIMIT' | 'SALES_CLOSED' | 'AT_MAXIMUM';

export type ExtraAccountSetConfig = Pick<ServerConfig,
  'socialExtraSetsEnabled' | 'socialMultiAccountEnabled' | 'billingProvider' | 'revenueCatRestApiV1Key'
> & RevenueCatSubscriptionPolicyConfig;

/**
 * The most extra sets a member may buy now: the plan's cap
 * (maxExtraAccountSetsByPlan), never more than the purchased plan's, so an
 * admin trial never raises what is bought, and never past 10 sets in total.
 */
export const readExtraAccountSetBuyingCap = (
  plan: SubscriptionPlan,
  purchasedPlan: SubscriptionPlan,
  included: number
) => Math.max(0, Math.min(readMaxExtraAccountSets(plan), readMaxExtraAccountSets(purchasedPlan),
  maxSocialAccountSetsWithExtras - included));

/**
 * Whether the member can buy (more) extra sets now. BASIC cannot buy; a trial
 * without a bought plan cannot buy (trial plans still count bought sets); a
 * plan without extra sets (Starter, 2026-12-09) cannot buy; nobody can buy
 * while an owner closed extra-set sales (salesOpen false; bought sets stay and
 * renew); a member already paying for every set the plan allows to add cannot
 * buy more.
 */
export const readExtraAccountSetEligibility = ({
  enabled,
  plan,
  purchasedPlan,
  allowance,
  salesOpen = true
}: {
  enabled: boolean;
  plan: SubscriptionPlan;
  purchasedPlan: SubscriptionPlan;
  allowance: Pick<SocialAccountSetAllowance, 'included' | 'paid'>;
  salesOpen?: boolean;
}): { eligible: boolean; ineligibleReason: ExtraAccountSetIneligibleReason | null } => {
  const buyingCap = readExtraAccountSetBuyingCap(plan, purchasedPlan, allowance.included);
  const reason: ExtraAccountSetIneligibleReason | null = !enabled ? 'DISABLED'
    : plan === 'BASIC' ? 'BASIC_PLAN'
      : purchasedPlan === 'BASIC' ? 'TRIAL_ONLY'
        : buyingCap === 0 ? 'PLAN_LIMIT'
          : !salesOpen ? 'SALES_CLOSED'
            : allowance.paid >= buyingCap ? 'AT_MAXIMUM'
              : null;
  return { eligible: reason === null, ineligibleReason: reason };
};

export type MemberExtraAccountSets = {
  enabled: boolean;
  plan: SubscriptionPlan;
  purchasedPlan: SubscriptionPlan;
  allowance: SocialAccountSetAllowance;
  subscription?: ExtraAccountSetSubscription;
  eligible: boolean;
  ineligibleReason: ExtraAccountSetIneligibleReason | null;
};

/**
 * Reads a member's account-set allowance and extra-sets eligibility. Nothing
 * new is read while extra sets are off. Every eligibility answer (the
 * extra-sets routes, the subscription answer and the social connections'
 * `purchasable`) comes from here, so all of them follow the sales switch.
 */
export const createExtraAccountSetMemberReader = ({
  config,
  store,
  subscriptionStore,
  planSales,
  now = () => new Date()
}: {
  config: ExtraAccountSetConfig;
  store?: ExtraAccountSetStore;
  subscriptionStore: Pick<SubscriptionStore, 'getPlan' | 'getPurchasedPlan'>;
  // Plan sales limits; missing means extra sets are on sale, as before.
  planSales?: Pick<PlanSalesService, 'readForMember'>;
  now?: () => Date;
}) => {
  const allowanceReader = createSocialAccountSetAllowanceReader({
    multiAccountEnabled: config.socialMultiAccountEnabled,
    extraSetsEnabled: readExtraAccountSetsEnabled(config),
    ...(store ? { readSubscription: store.read } : {}),
    now
  });
  const read = async (authUser: AuthUser, knownPlan?: SubscriptionPlan): Promise<MemberExtraAccountSets> => {
    const plan = knownPlan ?? await subscriptionStore.getPlan(authUser);
    const { subscription, ...allowance } = await allowanceReader.read(authUser.id, plan);
    const purchasedPlan = allowanceReader.enabled && subscriptionStore.getPurchasedPlan
      ? await subscriptionStore.getPurchasedPlan(authUser)
      : plan;
    // Read only when no earlier reason already answers; a failed read counts
    // as open (reported, never blocking).
    const salesOpen = planSales && allowanceReader.enabled && plan !== 'BASIC' && purchasedPlan !== 'BASIC'
      ? (await readMemberPlanSalesOrOpen(planSales, purchasedPlan, 'billing.planSales.extraSets')).EXTRA_ACCOUNT_SETS.open
      : true;
    return {
      enabled: allowanceReader.enabled,
      plan,
      purchasedPlan,
      allowance,
      ...(subscription ? { subscription } : {}),
      ...readExtraAccountSetEligibility({ enabled: allowanceReader.enabled, plan, purchasedPlan, allowance, salesOpen })
    };
  };
  return { enabled: allowanceReader.enabled, allowanceReader, read };
};

export type ExtraAccountSetMemberReader = ReturnType<typeof createExtraAccountSetMemberReader>;

/**
 * The quantities the member may choose in the app now, with `current` on the
 * product being billed. Eligible: 1..buying cap. AT_MAXIMUM with an active
 * extra-sets subscription (2026-12-10): 1..min(buying cap, the billed
 * quantity), so the member can still lower it in the app (each quantity is
 * its own store product and the store's own page can only cancel); a lower
 * quantity starts at the next renewal like any other lowering. Every other
 * reason: none.
 */
export const readOfferedExtraAccountSetProducts = (member: MemberExtraAccountSets) => {
  const { allowance, subscription } = member;
  const buyingCap = readExtraAccountSetBuyingCap(member.plan, member.purchasedPlan, allowance.included);
  const currentProductId = subscription && allowance.paid > 0 ? subscription.productId : undefined;
  const highest = member.eligible ? buyingCap
    : member.ineligibleReason === 'AT_MAXIMUM' && subscription && currentProductId
      ? Math.min(buyingCap, subscription.boughtSets) : 0;
  return extraAccountSetProducts.filter((product) => product.boughtSets <= highest).map((product) => ({
    productId: product.productId,
    boughtSets: product.boughtSets,
    totalSets: allowance.included + product.boughtSets,
    current: product.productId === currentProductId
  }));
};

// GET /billing/extra-account-sets and the refresh answer. No prices: the
// app shows the store's own price strings. maxSets and maxBoughtSets follow
// the member's plan (2026-12-09; always 10 and 9 before); products list the
// quantities the member may choose now (readOfferedExtraAccountSetProducts).
export const buildExtraAccountSetsBody = (
  member: MemberExtraAccountSets,
  config: Pick<ServerConfig, 'revenueCatExtraSetsEntitlementId'>
) => {
  const { allowance, subscription } = member;
  const maxBoughtSets = Math.max(0, Math.min(readMaxExtraAccountSets(member.plan),
    maxSocialAccountSetsWithExtras - allowance.included));
  return {
    status: 'ok' as const,
    enabled: member.enabled,
    eligible: member.eligible,
    ineligibleReason: member.ineligibleReason,
    entitlementId: readExtraAccountSetEntitlementId(config),
    productIds: [...extraAccountSetProductIds],
    includedSets: allowance.included,
    boughtSets: allowance.bought,
    paidSets: allowance.paid,
    accountSetLimit: allowance.limit,
    maxSets: allowance.included + maxBoughtSets,
    maxBoughtSets,
    maxBoughtSetsByPlan: { ...maxExtraAccountSetsByPlan },
    subscription: subscription ? {
      productId: subscription.productId,
      boughtSets: subscription.boughtSets,
      status: subscription.status,
      periodEnd: subscription.periodEnd,
      willRenew: subscription.willRenew,
      store: subscription.store
    } : null,
    products: readOfferedExtraAccountSetProducts(member)
  };
};

export const registerExtraAccountSetRoutes = ({
  router,
  authMiddleware,
  refreshAuthMiddleware,
  config,
  memberReader,
  store,
  subscriberClient,
  userStore,
  assertOwnerActive,
  ownerMutationLock,
  onSubscriptionChanged
}: {
  router: Router;
  authMiddleware: RequestHandler;
  // Signed-in chain with the RevenueCat resync rate limit.
  refreshAuthMiddleware: RequestHandler;
  config: ExtraAccountSetConfig;
  memberReader: ExtraAccountSetMemberReader;
  store?: ExtraAccountSetStore;
  subscriberClient?: RevenueCatSubscriberClient;
  userStore: Pick<UserStore, 'ensure'>;
  assertOwnerActive?: (ownerId: string) => Promise<void>;
  ownerMutationLock?: OwnerMutationCoordinator;
  // The schedule guard re-reads the set limit (best effort, after the answer).
  onSubscriptionChanged?: (userId: string) => Promise<void> | void;
}) => {
  router.get('/billing/extra-account-sets', authMiddleware, async (_request, response) => {
    const authUser = readAuthUser(response.locals);
    if (!authUser) {
      response.status(401).json({ status: 'error', message: 'Authenticated user is required' });
      return;
    }
    response.set('Cache-Control', 'private, no-store');
    response.json(buildExtraAccountSetsBody(await memberReader.read(authUser), config));
  });

  // After a store purchase or change: re-reads RevenueCat now instead of
  // waiting for the webhook, writes, and answers like the GET.
  router.post('/billing/extra-account-sets/refresh', refreshAuthMiddleware, async (_request, response) => {
    const authUser = readAuthUser(response.locals);
    if (!authUser) {
      response.status(401).json({ status: 'error', message: 'Authenticated user is required' });
      return;
    }
    const notConfigured = () => response.status(501).json({
      status: 'error', code: 'EXTRA_ACCOUNT_SETS_NOT_CONFIGURED', message: 'Extra account sets are not available.'
    });
    const failed = () => response.status(502).json({
      status: 'error', code: 'EXTRA_ACCOUNT_SETS_REFRESH_FAILED', message: 'Extra account sets could not be checked. Please try again.'
    });
    if (!memberReader.enabled || !store || !subscriberClient) {
      notConfigured();
      return;
    }
    let snapshot: RevenueCatSubscriberSnapshot;
    try {
      snapshot = await subscriberClient.loadSubscriber(authUser.id);
    } catch (error) {
      if (error instanceof RevenueCatSubscriberUnavailableError) notConfigured();
      else failed();
      return;
    }
    let applied = false;
    try {
      if (ownerMutationLock && !ownerMutationLock.isActive(authUser.id)) {
        throw new ManagedUploadServiceError(409, 'ACCOUNT_DELETION_IN_PROGRESS',
          'Account deletion is in progress. New mutations are disabled.');
      }
      await assertOwnerActive?.(authUser.id);
      await userStore.ensure(authUser);
      const result = await reconcileExtraAccountSets({
        store, userId: authUser.id, snapshot, config,
        eventId: `revenuecat-extra-sets-refresh:${encodeURIComponent(authUser.id)}:${snapshot.observedAtMs}`
      });
      applied = result.applied;
    } catch (error) {
      if (error instanceof ExtraAccountSetSnapshotUnreadableError) {
        failed();
        return;
      }
      if (!(error instanceof ManagedUploadServiceError)) throw error;
      response.status(error.statusCode).json({ status: 'error', code: error.code, message: error.message });
      return;
    }
    const body = buildExtraAccountSetsBody(await memberReader.read(authUser), config);
    if (applied && onSubscriptionChanged) {
      // After the answer, outside this request's owner lock.
      response.once('finish', () => {
        void Promise.resolve().then(() => onSubscriptionChanged(authUser.id)).catch(() => undefined);
      });
    }
    response.set('Cache-Control', 'private, no-store');
    response.json(body);
  });
};
