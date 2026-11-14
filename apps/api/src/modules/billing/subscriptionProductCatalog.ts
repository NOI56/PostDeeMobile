import type { ServerConfig } from '../../config/env.js';
import type { PaidSubscriptionPlan } from '../subscriptions/subscriptionStore.js';

export type SubscriptionBillingPeriod = 'MONTHLY' | 'YEARLY';

export type RevenueCatSubscriptionProductConfig = Pick<ServerConfig,
  | 'revenueCatStarterProductId'
  | 'revenueCatProProductId'
  | 'revenueCatBusinessProductId'
  | 'revenueCatStarterYearlyProductId'
  | 'revenueCatProYearlyProductId'
  | 'revenueCatBusinessYearlyProductId'
>;

export type RevenueCatSubscriptionProduct = {
  plan: PaidSubscriptionPlan;
  period: SubscriptionBillingPeriod;
};

/**
 * RevenueCat reports Google Play subscriptions configured after February 2023
 * as `<subscription_id>:<base_plan_id>`. The subscription id alone decides the
 * PostDee product, so the base plan suffix is dropped before comparing.
 */
export const readSubscriptionProductBaseId = (productId: string) => {
  const trimmed = productId.trim();
  const parts = trimmed.split(':');
  return parts.length === 2 && parts[0].length > 0 && parts[1].length > 0 ? parts[0] : trimmed;
};

const listRevenueCatSubscriptionProducts = (config: RevenueCatSubscriptionProductConfig) => [
  { productId: config.revenueCatStarterProductId, plan: 'STARTER', period: 'MONTHLY' },
  { productId: config.revenueCatProProductId, plan: 'PRO', period: 'MONTHLY' },
  { productId: config.revenueCatBusinessProductId ?? 'postdee_business_monthly', plan: 'BUSINESS', period: 'MONTHLY' },
  { productId: config.revenueCatStarterYearlyProductId ?? 'postdee_starter_yearly', plan: 'STARTER', period: 'YEARLY' },
  { productId: config.revenueCatProYearlyProductId ?? 'postdee_pro_yearly', plan: 'PRO', period: 'YEARLY' },
  { productId: config.revenueCatBusinessYearlyProductId ?? 'postdee_business_yearly', plan: 'BUSINESS', period: 'YEARLY' }
] as const;

/**
 * Maps a RevenueCat subscription product id (monthly or yearly, with or
 * without a Google Play base plan suffix) to its PostDee plan. Monthly and
 * yearly products of one plan grant the same plan; the server does not store
 * the billing period. An exact id match wins over a base id match so two base
 * plans of one Google Play subscription keep their own period.
 */
export const readRevenueCatSubscriptionProduct = (
  productId: string | undefined,
  config: RevenueCatSubscriptionProductConfig
): RevenueCatSubscriptionProduct | undefined => {
  const incoming = productId?.trim();
  if (!incoming) return undefined;
  const products = listRevenueCatSubscriptionProducts(config);
  const incomingBaseId = readSubscriptionProductBaseId(incoming);
  const match = products.find(product => product.productId.trim() === incoming) ??
    products.find(product => readSubscriptionProductBaseId(product.productId) === incomingBaseId);
  return match ? { plan: match.plan, period: match.period } : undefined;
};
