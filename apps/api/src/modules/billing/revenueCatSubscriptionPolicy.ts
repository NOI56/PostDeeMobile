import type { ServerConfig } from '../../config/env.js';
import type { PaidSubscriptionPlan } from '../subscriptions/subscriptionStore.js';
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

export const selectRevenueCatPaidEntitlement = (
  entitlements: RevenueCatActiveEntitlement[],
  config: RevenueCatSubscriptionPolicyConfig
): { plan: PaidSubscriptionPlan; entitlement: RevenueCatActiveEntitlement } | undefined => {
  const eligible = entitlements.filter(entitlement => isRevenueCatSubscriptionEntitlementAllowed(entitlement, config));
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
