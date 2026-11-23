import type { ServerConfig } from '../../config/env.js';
import { readSubscriptionProductBaseId } from './subscriptionProductCatalog.js';

/**
 * Paid extra account sets (owner decision, 2026-11-23): one auto-renewing
 * monthly subscription group with one product per bought quantity. The member
 * moves up and down inside the group. Append-only: never repurpose a sold
 * product id for another quantity.
 */
export type ExtraAccountSetProduct = Readonly<{
  productId: string;
  boughtSets: number;
  /** Thailand reference price for docs only; never sent to the app. */
  referencePriceThb: number;
}>;

export const defaultExtraAccountSetEntitlementId = 'extra_account_sets';

// Sets in total (included in the plan plus bought) a member may hold.
export const maxSocialAccountSetsWithExtras = 10;

// First bought set 99 THB, second 89, each later one 79 (reference only).
const referencePrices = [99, 188, 267, 346, 425, 504, 583, 662, 741] as const;

export const extraAccountSetProducts: readonly ExtraAccountSetProduct[] = Object.freeze(
  referencePrices.map((referencePriceThb, index) => Object.freeze({
    productId: `postdee_extra_sets_${index + 1}_monthly`,
    boughtSets: index + 1,
    referencePriceThb
  }))
);

export const extraAccountSetProductIds: readonly string[] = Object.freeze(
  extraAccountSetProducts.map((product) => product.productId)
);

/**
 * The catalog product for a RevenueCat product id, with or without a Google
 * Play base plan suffix (`postdee_extra_sets_2_monthly:monthly`).
 */
export const readExtraAccountSetProduct = (productId: unknown): ExtraAccountSetProduct | undefined => {
  if (typeof productId !== 'string') return undefined;
  const incoming = productId.trim();
  if (!incoming) return undefined;
  const baseId = readSubscriptionProductBaseId(incoming);
  return extraAccountSetProducts.find((product) => product.productId === incoming || product.productId === baseId);
};

export const readExtraAccountSetEntitlementId = (
  config: Pick<ServerConfig, 'revenueCatExtraSetsEntitlementId'>
) => config.revenueCatExtraSetsEntitlementId ?? defaultExtraAccountSetEntitlementId;

/**
 * Selling and counting bought sets. SOCIAL_EXTRA_SETS_ENABLED takes effect
 * only with SOCIAL_MULTI_ACCOUNT_ENABLED=true, RevenueCat billing and the
 * RevenueCat REST key (the server re-reads every purchase from RevenueCat).
 */
export const readExtraAccountSetsEnabled = (
  config: Pick<ServerConfig, 'socialExtraSetsEnabled' | 'socialMultiAccountEnabled' | 'billingProvider' |
    'revenueCatRestApiV1Key'>
) => config.socialExtraSetsEnabled === true && config.socialMultiAccountEnabled === true &&
  config.billingProvider === 'revenuecat' && Boolean(config.revenueCatRestApiV1Key);
