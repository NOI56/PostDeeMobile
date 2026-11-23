import type { ServerConfig } from '../../config/env.js';
import type { PaidSubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { readExtraAccountSetEntitlementId, readExtraAccountSetProduct } from './extraAccountSetCatalog.js';
import type { RevenueCatActiveEntitlement } from './revenueCatSubscriberClient.js';
import {
  readRevenueCatSubscriptionProduct,
  type RevenueCatSubscriptionProductConfig
} from './subscriptionProductCatalog.js';

export type RevenueCatSubscriptionPolicyConfig = Pick<ServerConfig,
  | 'revenueCatSubscriptionEnvironment'
  | 'revenueCatStarterEntitlementId'
  | 'revenueCatProEntitlementId'
  | 'revenueCatBusinessEntitlementId'
  | 'revenueCatExtraSetsEntitlementId'
> & RevenueCatSubscriptionProductConfig;

export const isRevenueCatSubscriptionStoreAllowed = (store: unknown, environment: 'SANDBOX' | 'PRODUCTION') => {
  if (typeof store !== 'string') return false;
  const normalized = store.toUpperCase();
  return normalized === 'APP_STORE' || normalized === 'PLAY_STORE' ||
    (environment === 'SANDBOX' && normalized === 'TEST_STORE');
};

export const isRevenueCatSubscriptionEntitlementAllowed = (
  entitlement: RevenueCatActiveEntitlement,
  config: RevenueCatSubscriptionPolicyConfig
) => {
  if (typeof entitlement.isSandbox !== 'boolean') return false;
  const environment = entitlement.isSandbox ? 'SANDBOX' : 'PRODUCTION';
  return environment === config.revenueCatSubscriptionEnvironment &&
    isRevenueCatSubscriptionStoreAllowed(entitlement.store, environment);
};

/**
 * Paid extra account sets are a subscription of their own
 * (extraAccountSetCatalog.ts), never a plan: an extra-sets product, or the
 * extra-sets entitlement on a product that maps to no plan.
 */
export const isRevenueCatExtraAccountSetEntitlement = (
  entitlement: RevenueCatActiveEntitlement,
  config: RevenueCatSubscriptionPolicyConfig
) => readExtraAccountSetProduct(entitlement.productId) !== undefined || (
  entitlement.id === readExtraAccountSetEntitlementId(config) &&
  readRevenueCatSubscriptionProduct(entitlement.productId, config) === undefined
);

/**
 * The entitlements that can grant a plan: in this environment and store, and
 * not extra account sets. Plan paths read only these, so an active extra-sets
 * subscription never reads as "unmapped plan access".
 */
export const listRevenueCatPlanEntitlements = (
  entitlements: RevenueCatActiveEntitlement[],
  config: RevenueCatSubscriptionPolicyConfig
) => entitlements.filter((entitlement) => isRevenueCatSubscriptionEntitlementAllowed(entitlement, config) &&
  !isRevenueCatExtraAccountSetEntitlement(entitlement, config));

export const selectRevenueCatPaidEntitlement = (
  entitlements: RevenueCatActiveEntitlement[],
  config: RevenueCatSubscriptionPolicyConfig
): { plan: PaidSubscriptionPlan; entitlement: RevenueCatActiveEntitlement } | undefined => {
  const eligible = listRevenueCatPlanEntitlements(entitlements, config);
  // An entitlement grants a plan through its id or through its product, whose
  // monthly and yearly ids (with or without a Google Play base plan) both map
  // to that plan. The strongest plan wins: Business, then Pro, then Starter.
  const grants = (entitlement: RevenueCatActiveEntitlement, plan: PaidSubscriptionPlan, entitlementId: string) =>
    entitlement.id === entitlementId || readRevenueCatSubscriptionProduct(entitlement.productId, config)?.plan === plan;
  for (const [plan, entitlementId] of [
    ['BUSINESS', config.revenueCatBusinessEntitlementId ?? 'business'],
    ['PRO', config.revenueCatProEntitlementId],
    ['STARTER', config.revenueCatStarterEntitlementId]
  ] as const) {
    const entitlement = eligible.find(candidate => grants(candidate, plan, entitlementId));
    if (entitlement) return { plan, entitlement };
  }
  return undefined;
};

/**
 * True when an eligible plan entitlement grants no known plan: configuration
 * drift, not evidence that paid access ended. Extra account sets never count.
 */
export const hasUnmappedRevenueCatPlanEntitlement = (
  entitlements: RevenueCatActiveEntitlement[],
  config: RevenueCatSubscriptionPolicyConfig
) => !selectRevenueCatPaidEntitlement(entitlements, config) &&
  listRevenueCatPlanEntitlements(entitlements, config).length > 0;
