import type { AuthUser } from '../auth/authTypes.js';
import type { RunWithActiveOwner } from '../account/ownerOperationQueue.js';

export type SubscriptionPlan = 'BASIC' | 'STARTER' | 'PRO' | 'BUSINESS';
export type PaidSubscriptionPlan = Exclude<SubscriptionPlan, 'BASIC'>;
export type SubscriptionStatus = 'ACTIVE' | 'PAST_DUE' | 'CANCELED' | 'INCOMPLETE';

export type UserSubscription = {
  userId: string;
  plan: SubscriptionPlan;
  status: SubscriptionStatus;
  billingSubscriptionId?: string;
  currentPeriodEnd?: string;
  updatedAt: string;
};

export type ActivatePlanOptions = {
  billingSubscriptionId?: string;
  currentPeriodEnd?: string | null;
};

export type UpdateSubscriptionStatusByBillingIdInput = {
  billingSubscriptionId: string;
  status: SubscriptionStatus;
};

type RevenueCatEventCursorInput = {
  authUser: AuthUser;
  billingSubscriptionId: string;
  eventId: string;
  eventTimestampMs: number;
};

export type ApplyRevenueCatEventInput = RevenueCatEventCursorInput & ({
  plan: PaidSubscriptionPlan;
  status: 'ACTIVE';
  currentPeriodEnd?: string | null;
  // Store grace period (RevenueCat BILLING_ISSUE): only move the period end of
  // the stored row out to `currentPeriodEnd`. Applied only when the row is
  // ACTIVE on this plan and billing subscription with a known, earlier period
  // end; otherwise nothing changes, not even the event order, so it never
  // creates, upgrades, relabels or revives a plan, or shortens access.
  onlyExtendStoredPeriod?: boolean;
} | {
  plan?: PaidSubscriptionPlan;
  status: Exclude<SubscriptionStatus, 'ACTIVE'>;
});

export type ApplyRevenueCatEventResult = {
  applied: boolean;
  subscription: UserSubscription | null;
};

export type SubscriptionStore = {
  getPlan: (authUser: AuthUser) => Promise<SubscriptionPlan>;
  // Available when effective access is decorated with a separate trial ledger.
  // Purchase confirmation must use paid access, never a trial's capabilities.
  getPurchasedPlan?: (authUser: AuthUser) => Promise<SubscriptionPlan>;
  activatePlan: (
    authUser: AuthUser,
    plan: PaidSubscriptionPlan,
    options?: ActivatePlanOptions
  ) => Promise<UserSubscription>;
  activatePro: (authUser: AuthUser, options?: ActivatePlanOptions) => Promise<UserSubscription>;
  updateStatusByBillingSubscriptionId: (
    input: UpdateSubscriptionStatusByBillingIdInput
  ) => Promise<UserSubscription | null>;
  applyRevenueCatEvent: (
    input: ApplyRevenueCatEventInput
  ) => Promise<ApplyRevenueCatEventResult>;
  // Hard-deletes the subscription owned by userId. Used by account deletion.
  // Optional because the Prisma store relies on the User cascade instead.
  deleteAllForUser?: (userId: string) => Promise<void>;
  // The stored purchase row as it is, without getPlan's period-end check and
  // without trials; null without a row. Only the scheduled-publish renewal
  // grace reads it (workers/scheduledPublishPlan.ts). Optional, so a store
  // without it simply gives no grace.
  readStoredSubscription?: (userId: string) => Promise<StoredSubscription | null>;
};

export type StoredSubscription = Pick<UserSubscription, 'plan' | 'status' | 'currentPeriodEnd'>;

/**
 * Scheduled publishing only: how long a paid period that is still ACTIVE
 * counts after its stored end. Google Play renews at the period end and
 * RevenueCat's RENEWAL event arrives minutes later (hours after a failed
 * delivery), so without it a schedule check in that gap would cancel a
 * paying member's waiting posts. The plan reader for scheduled posts
 * (workers/scheduledPublishPlan.ts) and the scheduled-publish account-set
 * limit (socialAccountSetLimit.ts) use it; getPlan, quotas, the paywall and
 * every route keep the stored end. An EXPIRATION, refund or hold (a status
 * other than ACTIVE) ends it at once.
 */
export const scheduledPublishRenewalGraceMs = 24 * 60 * 60_000;

/**
 * True when a subscription's paid period has already ended. A safety net for
 * missed renewal/cancel webhooks: even if the stored status is still ACTIVE, an
 * elapsed `currentPeriodEnd` means the user should drop to BASIC. Subscriptions
 * with no known period end (e.g. mock activations) are treated as active.
 */
export const isSubscriptionExpired = (
  currentPeriodEnd: string | undefined,
  nowIso: string
): boolean => {
  if (!currentPeriodEnd) {
    return false;
  }

  const end = Date.parse(currentPeriodEnd);
  const now = Date.parse(nowIso);

  if (Number.isNaN(end) || Number.isNaN(now)) {
    return false;
  }

  return end <= now;
};

/**
 * Whether a grace-period extension (`onlyExtendStoredPeriod`) may change the
 * stored row: the row is ACTIVE on the same plan and billing subscription and
 * has a known period end earlier than the grace end.
 */
export const canExtendStoredPeriod = (
  stored: { plan: SubscriptionPlan; status: SubscriptionStatus; billingSubscriptionId?: string | null;
    currentPeriodEnd?: string | null } | null | undefined,
  input: { plan: PaidSubscriptionPlan; billingSubscriptionId: string; currentPeriodEnd?: string | null }
): boolean => {
  if (!stored || stored.status !== 'ACTIVE' || stored.plan !== input.plan ||
      stored.billingSubscriptionId !== input.billingSubscriptionId ||
      !stored.currentPeriodEnd || !input.currentPeriodEnd) {
    return false;
  }

  const storedEnd = Date.parse(stored.currentPeriodEnd);
  const graceEnd = Date.parse(input.currentPeriodEnd);
  return Number.isFinite(storedEnd) && Number.isFinite(graceEnd) && storedEnd < graceEnd;
};

export const createSubscriptionStore = ({
  now = () => new Date().toISOString(),
  runWithActiveOwner = async (_ownerId, operation) => operation()
}: {
  now?: () => string;
  runWithActiveOwner?: RunWithActiveOwner;
} = {}): SubscriptionStore => {
  const subscriptions = new Map<string, UserSubscription>();
  const subscriptionUserIdsByBillingId = new Map<string, string>();
  const lastRevenueCatEventByUserId = new Map<
    string,
    { id: string; timestampMs: number }
  >();
  const activatePaidPlan = async (
    authUser: AuthUser,
    plan: PaidSubscriptionPlan,
    options: ActivatePlanOptions = {}
  ) => {
    const previousSubscription = subscriptions.get(authUser.id);
    const currentPeriodEnd = Object.prototype.hasOwnProperty.call(
      options,
      'currentPeriodEnd'
    )
      ? options.currentPeriodEnd ?? undefined
      : previousSubscription?.currentPeriodEnd;

    if (previousSubscription?.billingSubscriptionId) {
      subscriptionUserIdsByBillingId.delete(previousSubscription.billingSubscriptionId);
    }

    const subscription: UserSubscription = {
      userId: authUser.id,
      plan,
      status: 'ACTIVE',
      billingSubscriptionId: options.billingSubscriptionId,
      currentPeriodEnd,
      updatedAt: now()
    };

    subscriptions.set(authUser.id, subscription);
    if (subscription.billingSubscriptionId) {
      subscriptionUserIdsByBillingId.set(subscription.billingSubscriptionId, authUser.id);
    }

    return subscription;
  };

  return {
    getPlan: async (authUser) => {
      const storedSubscription = subscriptions.get(authUser.id);

      if (authUser.subscriptionPlan) {
        return authUser.subscriptionPlan;
      }

      if (
        storedSubscription?.status === 'ACTIVE' &&
        !isSubscriptionExpired(storedSubscription.currentPeriodEnd, now())
      ) {
        return storedSubscription.plan;
      }

      return 'BASIC';
    },
    readStoredSubscription: async (userId) => {
      const stored = subscriptions.get(userId);
      return stored ? {
        plan: stored.plan,
        status: stored.status,
        ...(stored.currentPeriodEnd ? { currentPeriodEnd: stored.currentPeriodEnd } : {})
      } : null;
    },
    activatePlan: (authUser, plan, options) => runWithActiveOwner(authUser.id,
      () => activatePaidPlan(authUser, plan, options)),
    activatePro: (authUser, options = {}) => runWithActiveOwner(authUser.id,
      () => activatePaidPlan(authUser, 'PRO', options)),
    updateStatusByBillingSubscriptionId: async ({ billingSubscriptionId, status }) => {
      const userId = subscriptionUserIdsByBillingId.get(billingSubscriptionId);

      if (!userId) {
        return null;
      }

      const existingSubscription = subscriptions.get(userId);

      if (!existingSubscription) {
        return null;
      }

      const subscription: UserSubscription = {
        ...existingSubscription,
        status,
        updatedAt: now()
      };

      subscriptions.set(userId, subscription);
      return subscription;
    },
    applyRevenueCatEvent: (input) => runWithActiveOwner(input.authUser.id, async () => {
      const lastEvent = lastRevenueCatEventByUserId.get(input.authUser.id);

      if (
        lastEvent &&
        (input.eventId === lastEvent.id ||
          input.eventTimestampMs <= lastEvent.timestampMs)
      ) {
        return {
          applied: false,
          subscription: null
        };
      }

      if (input.status === 'ACTIVE' && input.onlyExtendStoredPeriod &&
          !canExtendStoredPeriod(subscriptions.get(input.authUser.id), input)) {
        return {
          applied: false,
          subscription: null
        };
      }

      lastRevenueCatEventByUserId.set(input.authUser.id, {
        id: input.eventId,
        timestampMs: input.eventTimestampMs
      });

      if (input.status === 'ACTIVE') {
        const options: ActivatePlanOptions = {
          billingSubscriptionId: input.billingSubscriptionId
        };

        if (Object.prototype.hasOwnProperty.call(input, 'currentPeriodEnd')) {
          options.currentPeriodEnd = input.currentPeriodEnd;
        }

        return {
          applied: true,
          subscription: await activatePaidPlan(input.authUser, input.plan, options)
        };
      }

      const userId = subscriptionUserIdsByBillingId.get(input.billingSubscriptionId);
      const existingSubscription = userId ? subscriptions.get(userId) : undefined;

      if (!userId || !existingSubscription) {
        return {
          applied: true,
          subscription: null
        };
      }

      const subscription: UserSubscription = {
        ...existingSubscription,
        status: input.status,
        updatedAt: now()
      };

      subscriptions.set(userId, subscription);
      return {
        applied: true,
        subscription
      };
    }),
    deleteAllForUser: async (userId) => {
      const existingSubscription = subscriptions.get(userId);

      if (existingSubscription?.billingSubscriptionId) {
        subscriptionUserIdsByBillingId.delete(existingSubscription.billingSubscriptionId);
      }

      subscriptions.delete(userId);
      lastRevenueCatEventByUserId.delete(userId);
    }
  };
};
