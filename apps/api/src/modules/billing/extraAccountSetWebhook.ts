import type { Response } from 'express';

import type { ServerConfig } from '../../config/env.js';
import type { OwnerMutationCoordinator } from '../account/ownerMutationLock.js';
import { UploadSessionConflictError } from '../uploads/uploadSessionStore.js';
import type { UserStore } from '../users/userStore.js';
import { readExtraAccountSetEntitlementId, readExtraAccountSetProduct } from './extraAccountSetCatalog.js';
import { ExtraAccountSetSnapshotUnreadableError, reconcileExtraAccountSets } from './extraAccountSetReconcile.js';
import {
  readPaidExtraAccountSets,
  type ExtraAccountSetStore,
  type ExtraAccountSetSubscription
} from './extraAccountSetStore.js';
import {
  RevenueCatSubscriberUnavailableError,
  type RevenueCatSubscriberClient,
  type RevenueCatSubscriberSnapshot
} from './revenueCatSubscriberClient.js';
import {
  isRevenueCatSubscriptionStoreAllowed,
  type RevenueCatSubscriptionPolicyConfig
} from './revenueCatSubscriptionPolicy.js';
import { readRevenueCatSubscriptionProduct } from './subscriptionProductCatalog.js';
import { readAddonProductDefinition } from './addonProductCatalog.js';

const readStringList = (value: unknown) => Array.isArray(value)
  ? value.filter((item): item is string => typeof item === 'string').map((item) => item.trim())
  : [];

/**
 * An extra-sets event: a catalog product id, a catalog `new_product_id`
 * (PRODUCT_CHANGE), or the extra-sets entitlement on a product that is
 * neither a plan nor a credit top-up. Routed before the add-on and plan
 * branches, so it never touches the plan's event marker.
 */
export const isExtraAccountSetEvent = (
  rawEvent: Record<string, unknown>,
  config: RevenueCatSubscriptionPolicyConfig & Partial<Pick<ServerConfig, 'revenueCatAddonProductId'>>
) => {
  if (readExtraAccountSetProduct(rawEvent.product_id) || readExtraAccountSetProduct(rawEvent.new_product_id)) return true;
  const productId = typeof rawEvent.product_id === 'string' ? rawEvent.product_id.trim() : undefined;
  return readStringList(rawEvent.entitlement_ids).includes(readExtraAccountSetEntitlementId(config)) &&
    readRevenueCatSubscriptionProduct(productId, config) === undefined &&
    (!productId || readAddonProductDefinition(productId, config.revenueCatAddonProductId) === undefined);
};

// The part of the stored row that webhook, resync and refresh answers show.
export const summarizeExtraAccountSets = (subscription: ExtraAccountSetSubscription | null | undefined, nowMs: number) =>
  subscription ? {
    boughtSets: subscription.boughtSets,
    paidSets: readPaidExtraAccountSets(subscription, nowMs),
    status: subscription.status,
    periodEnd: subscription.periodEnd,
    willRenew: subscription.willRenew
  } : null;

type ExtraAccountSetEvent = {
  type: string;
  appUserId: string;
  eventId?: string;
  eventTimestampMs?: number;
  environment?: string;
  store?: string;
};

const sendInvalid = (response: Response) => response.status(400).json({
  status: 'error',
  code: 'REVENUECAT_WEBHOOK_INVALID',
  message: 'RevenueCat webhook payload must include event.type, event.app_user_id, and ordering metadata for actionable events'
});

const sendReconciliationFailed = (response: Response) => response.status(502).json({
  status: 'error',
  code: 'REVENUECAT_EXTRA_SETS_RECONCILIATION_FAILED',
  message: 'RevenueCat extra account set reconciliation failed. Retry this webhook.'
});

/**
 * Every extra-sets event (INITIAL_PURCHASE, RENEWAL, PRODUCT_CHANGE,
 * CANCELLATION, UNCANCELLATION, BILLING_ISSUE, EXPIRATION, REFUND_REVERSED,
 * ...) is settled the same way: the member is re-read from RevenueCat and the
 * row follows that read. A read older than the event stays retryable (502).
 */
export const handleExtraAccountSetWebhook = async ({
  event,
  response,
  config,
  subscriberClient,
  userStore,
  ownerMutationLock,
  store,
  now = () => new Date(),
  onSubscriptionChanged
}: {
  event: ExtraAccountSetEvent;
  response: Response;
  config: RevenueCatSubscriptionPolicyConfig;
  subscriberClient?: RevenueCatSubscriberClient;
  userStore: Pick<UserStore, 'exists'>;
  ownerMutationLock: OwnerMutationCoordinator;
  store?: ExtraAccountSetStore;
  now?: () => Date;
  onSubscriptionChanged?: (userId: string) => Promise<void> | void;
}): Promise<void> => {
  if (!event.eventId || event.eventTimestampMs === undefined) {
    sendInvalid(response);
    return;
  }
  if (event.environment !== config.revenueCatSubscriptionEnvironment) {
    response.status(202).json({ status: 'ok', ignored: true, code: 'REVENUECAT_SUBSCRIPTION_ENVIRONMENT_MISMATCH' });
    return;
  }
  if (!isRevenueCatSubscriptionStoreAllowed(event.store, config.revenueCatSubscriptionEnvironment)) {
    response.status(202).json({ status: 'ok', ignored: true, code: 'REVENUECAT_SUBSCRIPTION_STORE_UNSUPPORTED' });
    return;
  }
  if (!store) {
    response.status(202).json({ status: 'ok', ignored: true, code: 'REVENUECAT_EVENT_NOT_ACTIONABLE' });
    return;
  }
  const userId = event.appUserId;
  const release = await ownerMutationLock.acquireMutation(userId);
  try {
    if (!ownerMutationLock.isActive(userId) || !(await userStore.exists(userId))) {
      response.status(202).json({ status: 'ok', ignored: true, code: 'REVENUECAT_USER_NOT_FOUND' });
      return;
    }
    if (!subscriberClient) {
      response.status(503).json({ status: 'error', code: 'REVENUECAT_EXTRA_SETS_NOT_CONFIGURED',
        message: 'RevenueCat extra account set reconciliation is not configured' });
      return;
    }
    let snapshot: RevenueCatSubscriberSnapshot;
    try {
      snapshot = await subscriberClient.loadSubscriber(userId);
    } catch (error) {
      if (error instanceof RevenueCatSubscriberUnavailableError) {
        response.status(503).json({ status: 'error', code: 'REVENUECAT_EXTRA_SETS_NOT_CONFIGURED',
          message: 'RevenueCat extra account set reconciliation is not configured' });
        return;
      }
      sendReconciliationFailed(response);
      return;
    }
    if (!Number.isSafeInteger(snapshot.observedAtMs) || snapshot.observedAtMs < event.eventTimestampMs) {
      sendReconciliationFailed(response);
      return;
    }
    let result;
    try {
      result = await reconcileExtraAccountSets({
        store, userId, snapshot, eventId: `revenuecat-extra-sets:${event.eventId}`, config
      });
    } catch (error) {
      if (error instanceof ExtraAccountSetSnapshotUnreadableError) {
        sendReconciliationFailed(response);
        return;
      }
      throw error;
    }
    response.json({
      status: 'ok',
      eventType: event.type,
      ignored: !result.applied,
      extraAccountSets: summarizeExtraAccountSets(result.subscription, now().getTime())
    });
  } catch (error) {
    if (!(error instanceof UploadSessionConflictError) || error.code !== 'ACCOUNT_DELETION_IN_PROGRESS') throw error;
    response.status(202).json({ status: 'ok', ignored: true, code: 'REVENUECAT_USER_NOT_FOUND' });
  } finally {
    release();
    // The schedule guard re-reads the set limit at once (waiting posts of a
    // set that is now locked fail). Best effort: its sweep runs again soon.
    if (onSubscriptionChanged && response.headersSent && response.statusCode === 200) {
      try {
        await onSubscriptionChanged(userId);
      } catch {
        // Ignored, as for plan events.
      }
    }
  }
};
