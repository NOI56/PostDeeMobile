import { readExtraAccountSetProduct } from './extraAccountSetCatalog.js';
import type { ExtraAccountSetState, ExtraAccountSetStore, ExtraAccountSetSubscription } from './extraAccountSetStore.js';
import type {
  RevenueCatSubscriberClient,
  RevenueCatSubscriberSnapshot,
  RevenueCatSubscriptionRecord
} from './revenueCatSubscriberClient.js';
import {
  isRevenueCatExtraAccountSetEntitlement,
  isRevenueCatSubscriptionStoreAllowed,
  type RevenueCatSubscriptionPolicyConfig
} from './revenueCatSubscriptionPolicy.js';

// RevenueCat listed an extra-sets subscription whose dates could not be read:
// the read is treated as failed (retry), never as "no sets".
export class ExtraAccountSetSnapshotUnreadableError extends Error {
  constructor() {
    super('RevenueCat extra account set subscription could not be read');
    this.name = 'ExtraAccountSetSnapshotUnreadableError';
  }
}

// Older test doubles and lookups without the subscriptions list: the active
// extra-sets entitlements, assumed to renew.
const recordsFromEntitlements = (
  snapshot: RevenueCatSubscriberSnapshot,
  config: RevenueCatSubscriptionPolicyConfig
): RevenueCatSubscriptionRecord[] => snapshot.activeEntitlements
  .filter((entitlement) => isRevenueCatExtraAccountSetEntitlement(entitlement, config))
  .map((entitlement) => ({
    productId: entitlement.productId,
    ...(entitlement.expiresAt ? { expiresAt: entitlement.expiresAt } : {}),
    willRenew: true,
    billingIssue: false,
    refunded: false,
    ...(entitlement.isSandbox !== undefined ? { isSandbox: entitlement.isSandbox } : {}),
    ...(entitlement.store ? { store: entitlement.store } : {})
  }));

const endMs = (record: RevenueCatSubscriptionRecord) =>
  record.expiresAt ? Date.parse(record.expiresAt) : Number.POSITIVE_INFINITY;

/**
 * The member's extra-sets subscription in a fresh RevenueCat read: the active
 * product (in this environment and an allowed store), else the most recently
 * ended one, else null. Two active products (possible on the Test Store while
 * a quantity change keeps both): the higher quantity counts, it is logged, and
 * `continuingSets` keeps the highest other one that renews or ends later. An
 * active product without an access end keeps counting and is logged.
 */
export const readExtraAccountSetState = (
  snapshot: RevenueCatSubscriberSnapshot,
  config: RevenueCatSubscriptionPolicyConfig,
  log: (message: string, fields: Record<string, unknown>) => void = console.warn
): ExtraAccountSetState | null => {
  const environment = config.revenueCatSubscriptionEnvironment;
  const records = (snapshot.subscriptions ?? recordsFromEntitlements(snapshot, config))
    .filter((record) => readExtraAccountSetProduct(record.productId) !== undefined);
  if (records.some((record) => record.unreadable)) throw new ExtraAccountSetSnapshotUnreadableError();
  const eligible = records.filter((record) => typeof record.isSandbox === 'boolean' &&
    (record.isSandbox ? 'SANDBOX' : 'PRODUCTION') === environment &&
    isRevenueCatSubscriptionStoreAllowed(record.store, environment));
  const active = eligible
    .filter((record) => !record.refunded && endMs(record) > snapshot.observedAtMs)
    .sort((left, right) => readExtraAccountSetProduct(right.productId)!.boughtSets -
      readExtraAccountSetProduct(left.productId)!.boughtSets || endMs(right) - endMs(left));
  if (active.length > 1) {
    log('Extra account sets: more than one active product; the higher quantity counts', {
      code: 'EXTRA_ACCOUNT_SETS_MULTIPLE_ACTIVE', products: active.length
    });
  }
  const chosen = active[0] ?? [...eligible].sort((left, right) => endMs(right) - endMs(left))[0];
  if (!chosen) return null;
  const product = readExtraAccountSetProduct(chosen.productId)!;
  const isActive = chosen === active[0];
  if (isActive && !chosen.expiresAt) {
    log('Extra account sets: an active product has no access end; it keeps counting', {
      code: 'EXTRA_ACCOUNT_SETS_NO_PERIOD_END'
    });
  }
  const continuingSets = isActive ? Math.max(0, ...active.slice(1)
    .filter((record) => record.willRenew || endMs(record) > endMs(chosen))
    .map((record) => readExtraAccountSetProduct(record.productId)!.boughtSets)) : 0;
  return {
    productId: product.productId,
    boughtSets: product.boughtSets,
    status: !isActive ? 'EXPIRED' : chosen.billingIssue ? 'BILLING_ISSUE' : 'ACTIVE',
    periodEnd: chosen.expiresAt ?? null,
    willRenew: isActive && chosen.willRenew,
    // Not cancelled and not refunded: billing retry, grace or account hold.
    billingIssue: chosen.billingIssue && chosen.willRenew && !chosen.refunded,
    continuingSets,
    store: chosen.store!,
    environment
  };
};

/** Writes the member's extra-sets row from a fresh RevenueCat read. */
export const reconcileExtraAccountSets = ({
  store,
  userId,
  snapshot,
  eventId,
  config
}: {
  store: ExtraAccountSetStore;
  userId: string;
  snapshot: RevenueCatSubscriberSnapshot;
  eventId: string;
  config: RevenueCatSubscriptionPolicyConfig;
}) => store.applySnapshot({
  userId,
  eventId,
  eventTimestampMs: snapshot.observedAtMs,
  state: readExtraAccountSetState(snapshot, config)
});

/**
 * A fresh RevenueCat read of one member's extra sets, written through the
 * normal store path, for group cleanup. Returns the stored row (the store's
 * own, when it already holds a newer read); throws when the read fails, is
 * not configured, or lists an unreadable extra-sets subscription.
 */
export const createExtraAccountSetRefresher = ({
  store,
  subscriberClient,
  config
}: {
  store: ExtraAccountSetStore;
  subscriberClient: RevenueCatSubscriberClient;
  config: RevenueCatSubscriptionPolicyConfig;
}) => async (userId: string): Promise<ExtraAccountSetSubscription | undefined> => {
  const snapshot = await subscriberClient.loadSubscriber(userId);
  const result = await reconcileExtraAccountSets({
    store, userId, snapshot, config,
    eventId: `revenuecat-extra-sets-cleanup:${encodeURIComponent(userId)}:${snapshot.observedAtMs}`
  });
  return result.subscription ?? await store.read(userId);
};
