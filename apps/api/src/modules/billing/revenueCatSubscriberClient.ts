type FetchResponse = {
  ok: boolean;
  status?: number;
  json: () => Promise<unknown>;
};

type FetchImpl = (url: string, init: RequestInit) => Promise<FetchResponse>;

export type RevenueCatActiveEntitlement = {
  id: string;
  productId: string;
  expiresAt?: string;
  isSandbox?: boolean;
  store?: string;
};

// One store subscription of the member as RevenueCat lists it (active or
// ended), keyed by its product. Read by paid extra account sets, which are a
// subscription of their own.
export type RevenueCatSubscriptionRecord = {
  productId: string;
  // Access end including any grace period; missing when none is reported.
  expiresAt?: string;
  // Off once RevenueCat saw the renewal turned off or a refund.
  willRenew: boolean;
  billingIssue: boolean;
  refunded: boolean;
  isSandbox?: boolean;
  store?: string;
  // Present when a date could not be read: callers that need this product
  // must treat the lookup as failed (plan paths never read it).
  unreadable?: true;
};

export type RevenueCatSubscriberSnapshot = {
  activeEntitlements: RevenueCatActiveEntitlement[];
  observedAtMs: number;
  // Every subscription RevenueCat lists. Optional so older test doubles fit.
  subscriptions?: RevenueCatSubscriptionRecord[];
};

export type RevenueCatSubscriberClient = {
  loadSubscriber: (appUserId: string) => Promise<RevenueCatSubscriberSnapshot>;
};

export class RevenueCatSubscriberUnavailableError extends Error {
  constructor() {
    super('RevenueCat subscriber lookup is not configured');
    this.name = 'RevenueCatSubscriberUnavailableError';
  }
}

export class RevenueCatSubscriberProviderError extends Error {
  constructor() {
    super('RevenueCat subscriber lookup failed');
    this.name = 'RevenueCatSubscriberProviderError';
  }
}

const readRecord = (value: unknown): Record<string, unknown> | undefined =>
  typeof value === 'object' && value !== null && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : undefined;

const readRequiredString = (value: unknown) => {
  if (typeof value !== 'string') {
    return undefined;
  }

  const trimmed = value.trim();
  return trimmed.length > 0 ? trimmed : undefined;
};

const readOptionalDate = (value: unknown) => {
  if (value === null || value === undefined) {
    return undefined;
  }

  if (typeof value !== 'string') {
    throw new RevenueCatSubscriberProviderError();
  }

  const timestamp = Date.parse(value);
  if (!Number.isFinite(timestamp)) {
    throw new RevenueCatSubscriberProviderError();
  }

  return timestamp;
};

const laterTimestamp = (timestamps: Array<number | undefined>) => {
  const values = timestamps.filter((value): value is number => value !== undefined);
  return values.length > 0 ? Math.max(...values) : undefined;
};

// A date field that is either missing/null or a readable date.
const readLenientDate = (value: unknown): { ok: true; ms?: number } | { ok: false } => {
  if (value === null || value === undefined) return { ok: true };
  if (typeof value !== 'string') return { ok: false };
  const ms = Date.parse(value);
  return Number.isFinite(ms) ? { ok: true, ms } : { ok: false };
};

// Every listed subscription, read leniently: an entry whose dates cannot be
// read is kept as `unreadable` instead of failing the whole lookup, so plan
// paths (which never read these entries) behave exactly as before.
const readSubscriptionRecords = (subscriptions: Record<string, unknown>): RevenueCatSubscriptionRecord[] =>
  Object.entries(subscriptions).flatMap(([productId, raw]) => {
    const subscription = readRecord(raw);
    const id = productId.trim();
    if (!id) return [];
    if (!subscription) return [{ productId: id, willRenew: false, billingIssue: false, refunded: false, unreadable: true as const }];
    const expires = readLenientDate(subscription.expires_date);
    const grace = readLenientDate(subscription.grace_period_expires_date);
    const unsubscribed = readLenientDate(subscription.unsubscribe_detected_at);
    const billingIssue = readLenientDate(subscription.billing_issues_detected_at);
    const refunded = readLenientDate(subscription.refunded_at);
    const isSandbox = typeof subscription.is_sandbox === 'boolean' ? subscription.is_sandbox : undefined;
    const store = readRequiredString(subscription.store)?.toUpperCase();
    const unreadable = !expires.ok || !grace.ok || !unsubscribed.ok || !billingIssue.ok || !refunded.ok;
    const msOf = (date: ReturnType<typeof readLenientDate>) => (date.ok ? date.ms : undefined);
    const accessEnd = unreadable ? undefined : laterTimestamp([msOf(expires), msOf(grace)]);
    const wasRefunded = msOf(refunded) !== undefined;
    return [{
      productId: id,
      ...(accessEnd !== undefined ? { expiresAt: new Date(accessEnd).toISOString() } : {}),
      willRenew: unsubscribed.ok && msOf(unsubscribed) === undefined && !wasRefunded,
      billingIssue: msOf(billingIssue) !== undefined,
      refunded: wasRefunded,
      ...(isSandbox !== undefined ? { isSandbox } : {}),
      ...(store ? { store } : {}),
      ...(unreadable ? { unreadable: true as const } : {})
    }];
  });

export const createRevenueCatSubscriberClient = ({
  apiKey,
  baseUrl = 'https://api.revenuecat.com/v1',
  fetchImpl = fetch as unknown as FetchImpl,
  now = () => new Date(),
  timeoutMs = 8_000
}: {
  apiKey?: string;
  baseUrl?: string;
  fetchImpl?: FetchImpl;
  now?: () => Date;
  timeoutMs?: number;
} = {}): RevenueCatSubscriberClient => {
  const root = baseUrl.replace(/\/$/, '');

  return {
    loadSubscriber: async (appUserId) => {
      if (!apiKey) {
        throw new RevenueCatSubscriberUnavailableError();
      }

      const abortController = new AbortController();
      const timeout = setTimeout(() => abortController.abort(), timeoutMs);

      try {
        const response = await fetchImpl(
          `${root}/subscribers/${encodeURIComponent(appUserId)}`,
          {
            method: 'GET',
            headers: { Authorization: `Bearer ${apiKey}` },
            signal: abortController.signal
          }
        );

        if (!response.ok) {
          throw new RevenueCatSubscriberProviderError();
        }

        const payload = readRecord(await response.json());
        const subscriber = readRecord(payload?.subscriber);
        const entitlements = readRecord(subscriber?.entitlements);
        const subscriptions = readRecord(subscriber?.subscriptions) ?? {};

        if (!payload || !subscriber || !entitlements) {
          throw new RevenueCatSubscriberProviderError();
        }

        let requestDateMs: number;

        if (payload.request_date_ms === undefined) {
          requestDateMs = now().getTime();
        } else if (
          typeof payload.request_date_ms === 'number' &&
          Number.isSafeInteger(payload.request_date_ms) &&
          payload.request_date_ms > 0
        ) {
          requestDateMs = payload.request_date_ms;
        } else {
          throw new RevenueCatSubscriberProviderError();
        }

        if (!Number.isSafeInteger(requestDateMs) || requestDateMs <= 0) {
          throw new RevenueCatSubscriberProviderError();
        }
        const activeEntitlements: RevenueCatActiveEntitlement[] = [];

        for (const [id, rawEntitlement] of Object.entries(entitlements)) {
          const entitlement = readRecord(rawEntitlement);
          const productId = readRequiredString(entitlement?.product_identifier);

          if (!entitlement || !productId || !('expires_date' in entitlement)) {
            throw new RevenueCatSubscriberProviderError();
          }

          const subscription = readRecord(subscriptions[productId]);
          const isSandbox = typeof subscription?.is_sandbox === 'boolean' ? subscription.is_sandbox : undefined;
          const store = readRequiredString(subscription?.store)?.toUpperCase();
          const provenance = { ...(isSandbox !== undefined ? { isSandbox } : {}), ...(store ? { store } : {}) };

          if (entitlement.expires_date === null) {
            activeEntitlements.push({ id, productId, ...provenance });
            continue;
          }

          const effectiveAccessEnd = laterTimestamp([
            readOptionalDate(entitlement.expires_date),
            readOptionalDate(entitlement.grace_period_expires_date),
            readOptionalDate(subscription?.grace_period_expires_date)
          ]);

          if (effectiveAccessEnd !== undefined && effectiveAccessEnd > requestDateMs) {
            activeEntitlements.push({
              id,
              productId,
              ...provenance,
              expiresAt: new Date(effectiveAccessEnd).toISOString()
            });
          }
        }

        return {
          activeEntitlements,
          observedAtMs: requestDateMs,
          subscriptions: readSubscriptionRecords(subscriptions)
        };
      } catch (error) {
        if (error instanceof RevenueCatSubscriberProviderError) {
          throw error;
        }

        throw new RevenueCatSubscriberProviderError();
      } finally {
        clearTimeout(timeout);
      }
    }
  };
};
