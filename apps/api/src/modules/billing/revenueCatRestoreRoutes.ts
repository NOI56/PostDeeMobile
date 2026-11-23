import type { RequestHandler, Router } from 'express';

import type { ServerConfig } from '../../config/env.js';
import type { OwnerMutationCoordinator } from '../account/ownerMutationLock.js';
import { readAuthUser } from '../auth/authTypes.js';
import { ManagedUploadServiceError } from '../uploads/managedUploadService.js';
import type { SubscriptionStore } from '../subscriptions/subscriptionStore.js';
import type { UserStore } from '../users/userStore.js';
import { ExtraAccountSetSnapshotUnreadableError, readExtraAccountSetState } from './extraAccountSetReconcile.js';
import type { ExtraAccountSetState, ExtraAccountSetStore } from './extraAccountSetStore.js';
import { summarizeExtraAccountSets } from './extraAccountSetWebhook.js';
import {
  RevenueCatSubscriberUnavailableError,
  type RevenueCatActiveEntitlement,
  type RevenueCatSubscriberClient
} from './revenueCatSubscriberClient.js';
import {
  listRevenueCatPlanEntitlements,
  selectRevenueCatPaidEntitlement,
  type RevenueCatSubscriptionPolicyConfig
} from './revenueCatSubscriptionPolicy.js';

type RevenueCatRestoreConfig = Pick<ServerConfig, 'billingProvider'> & RevenueCatSubscriptionPolicyConfig;

const revenueCatBillingSubscriptionId = (appUserId: string) =>
  `revenuecat:${appUserId}`;

const buildRevenueCatResyncEventId = ({
  appUserId,
  observedAtMs,
  outcome
}: {
  appUserId: string;
  observedAtMs: number;
  outcome: string;
}) =>
  `revenuecat-resync:${encodeURIComponent(appUserId)}:${observedAtMs}:${outcome}`;

export const registerRevenueCatRestoreRoutes = ({
  router,
  authMiddleware,
  config,
  subscriberClient,
  userStore,
  subscriptionStore,
  assertOwnerActive,
  ownerMutationLock,
  extraAccountSetStore,
  extraAccountSetsEnabled = false,
  now = () => new Date()
}: {
  router: Router;
  authMiddleware: RequestHandler;
  config: RevenueCatRestoreConfig;
  subscriberClient: RevenueCatSubscriberClient;
  userStore: UserStore;
  subscriptionStore: SubscriptionStore;
  assertOwnerActive?: (ownerId: string) => Promise<void>;
  ownerMutationLock?: OwnerMutationCoordinator;
  // Paid extra account sets follow the same read; the answer carries
  // `extraAccountSets` only while they are on.
  extraAccountSetStore?: ExtraAccountSetStore;
  extraAccountSetsEnabled?: boolean;
  now?: () => Date;
}) => {
  if (config.billingProvider !== 'revenuecat') {
    return;
  }

  router.post(
    '/billing/revenuecat/resync',
    authMiddleware,
    async (_request, response) => {
      const authUser = readAuthUser(response.locals);

      if (!authUser) {
        response.status(401).json({
          status: 'error',
          message: 'Authenticated user is required'
        });
        return;
      }

      let activeEntitlements: RevenueCatActiveEntitlement[];
      let observedAtMs: number;
      let extraSetState: ExtraAccountSetState | null | undefined;

      try {
        const snapshot = await subscriberClient.loadSubscriber(authUser.id);
        ({ activeEntitlements, observedAtMs } = snapshot);
        // Read before any write: an unreadable extra-sets subscription fails
        // the whole resync, like a failed lookup.
        if (extraAccountSetStore) extraSetState = readExtraAccountSetState(snapshot, config);
      } catch (error) {
        if (error instanceof ExtraAccountSetSnapshotUnreadableError) {
          response.status(502).json({
            status: 'error',
            code: 'REVENUECAT_RESYNC_FAILED',
            message: 'RevenueCat subscription resync failed'
          });
          return;
        }
        if (error instanceof RevenueCatSubscriberUnavailableError) {
          response.status(501).json({
            status: 'error',
            code: 'REVENUECAT_RESYNC_NOT_CONFIGURED',
            message: 'RevenueCat subscription resync is not configured'
          });
          return;
        }

        response.status(502).json({
          status: 'error',
          code: 'REVENUECAT_RESYNC_FAILED',
          message: 'RevenueCat subscription resync failed'
        });
        return;
      }

      try {
        if (ownerMutationLock && !ownerMutationLock.isActive(authUser.id)) {
          throw new ManagedUploadServiceError(
            409,
            'ACCOUNT_DELETION_IN_PROGRESS',
            'Account deletion is in progress. New mutations are disabled.'
          );
        }
        await assertOwnerActive?.(authUser.id);

        // Bought extra sets, written after the plan from the same read.
        const reconcileExtraSets = async () => {
          if (!extraAccountSetStore || extraSetState === undefined) return {};
          const result = await extraAccountSetStore.applySnapshot({
            userId: authUser.id,
            eventId: buildRevenueCatResyncEventId({ appUserId: authUser.id, observedAtMs, outcome: 'EXTRA_SETS' }),
            eventTimestampMs: observedAtMs,
            state: extraSetState
          });
          if (!extraAccountSetsEnabled) return {};
          const subscription = result.subscription ?? await extraAccountSetStore.read(authUser.id);
          return { extraAccountSets: summarizeExtraAccountSets(subscription, now().getTime()) };
        };

        // Extra account sets are a subscription of their own, never a plan,
        // so they never make the plan read as "not mapped".
        const eligibleEntitlements = listRevenueCatPlanEntitlements(activeEntitlements, config);
        const paidPlan = selectRevenueCatPaidEntitlement(eligibleEntitlements, config);

        if (!paidPlan) {
          if (eligibleEntitlements.length > 0) {
            response.status(409).json({
              status: 'error',
              code: 'REVENUECAT_ENTITLEMENT_NOT_MAPPED',
              message: 'RevenueCat subscription entitlement is not mapped'
            });
            return;
          }

          await userStore.ensure(authUser);
          const eventResult = await subscriptionStore.applyRevenueCatEvent({
            authUser,
            billingSubscriptionId: revenueCatBillingSubscriptionId(authUser.id),
            status: 'CANCELED',
            eventId: buildRevenueCatResyncEventId({
              appUserId: authUser.id,
              observedAtMs,
              outcome: 'BASIC'
            }),
            eventTimestampMs: observedAtMs
          });
          const extraSets = await reconcileExtraSets();
          const effectivePlan = await subscriptionStore.getPlan(authUser);
          const purchasedPlan = await subscriptionStore.getPurchasedPlan?.(authUser);
          response.json({
            status: 'ok',
            plan: eventResult.applied ? 'BASIC' : purchasedPlan ?? effectivePlan,
            purchasedPlan,
            effectivePlan,
            subscription: eventResult.subscription,
            ...extraSets
          });
          return;
        }

        await userStore.ensure(authUser);
        const currentPeriodEnd = paidPlan.entitlement.expiresAt ?? null;
        const eventResult = await subscriptionStore.applyRevenueCatEvent({
          authUser,
          billingSubscriptionId: revenueCatBillingSubscriptionId(authUser.id),
          plan: paidPlan.plan,
          status: 'ACTIVE',
          eventId: buildRevenueCatResyncEventId({
            appUserId: authUser.id,
            observedAtMs,
            outcome: `${paidPlan.plan}:${currentPeriodEnd ?? 'lifetime'}`
          }),
          eventTimestampMs: observedAtMs,
          currentPeriodEnd
        });
        const extraSets = await reconcileExtraSets();
        const effectivePlan = await subscriptionStore.getPlan(authUser);
        const purchasedPlan = await subscriptionStore.getPurchasedPlan?.(authUser);

        response.json({
          status: 'ok',
          plan: eventResult.applied ? paidPlan.plan : purchasedPlan ?? effectivePlan,
          purchasedPlan,
          effectivePlan,
          subscription: eventResult.subscription,
          ...extraSets
        });
      } catch (error) {
        if (!(error instanceof ManagedUploadServiceError)) {
          throw error;
        }
        response.status(error.statusCode).json({
          status: 'error',
          code: error.code,
          message: error.message
        });
      }
    }
  );
};
