import { describe, expect, it, vi } from 'vitest';

import { readServerConfig } from '../../config/env.js';
import { createExtraAccountSetRefresher, readExtraAccountSetState } from './extraAccountSetReconcile.js';
import { createInMemoryExtraAccountSetStore } from './extraAccountSetStore.js';
import {
  RevenueCatSubscriberUnavailableError,
  type RevenueCatSubscriptionRecord
} from './revenueCatSubscriberClient.js';

// Review follow-up (2026-11-24): the state keeps what continues after the
// counted product ends and whether a billing problem (not a cancel) ended it.

const t0 = Date.parse('2026-11-24T00:00:00.000Z');
const day = 24 * 60 * 60 * 1000;
const iso = (ms: number) => new Date(ms).toISOString();
const config = readServerConfig({ REVENUECAT_SUBSCRIPTION_ENVIRONMENT: 'SANDBOX' });
const record = (boughtSets: number, overrides: Partial<RevenueCatSubscriptionRecord> = {}): RevenueCatSubscriptionRecord => ({
  productId: `postdee_extra_sets_${boughtSets}_monthly`, expiresAt: iso(t0 + 30 * day), willRenew: true,
  billingIssue: false, refunded: false, isSandbox: true, store: 'TEST_STORE', ...overrides
});
const read = (subscriptions: RevenueCatSubscriptionRecord[], log: (message: string, fields: Record<string, unknown>) => void = () => undefined) =>
  readExtraAccountSetState({ observedAtMs: t0, activeEntitlements: [], subscriptions }, config, log);

describe('extra account sets state: what continues after the counted product', () => {
  it('keeps the quantity of a second product that still renews or ends later', () => {
    expect(read([record(3, { willRenew: false, expiresAt: iso(t0 + 5 * day) }), record(2)]))
      .toMatchObject({ boughtSets: 3, willRenew: false, continuingSets: 2 });
    expect(read([record(3, { willRenew: false, expiresAt: iso(t0 + 5 * day) }),
      record(2, { willRenew: false, expiresAt: iso(t0 + 9 * day) })])).toMatchObject({ boughtSets: 3, continuingSets: 2 });
    // A second product that ends first and does not renew continues nothing.
    expect(read([record(3, { willRenew: false, expiresAt: iso(t0 + 5 * day) }),
      record(1, { willRenew: false, expiresAt: iso(t0 + 2 * day) })])).toMatchObject({ continuingSets: 0 });
    expect(read([record(2)])).toMatchObject({ continuingSets: 0, billingIssue: false });
  });

  it('tells a billing problem from a cancel', () => {
    expect(read([record(2, { billingIssue: true })])).toMatchObject({ status: 'BILLING_ISSUE', billingIssue: true });
    // Store billing retry or account hold: ended, not cancelled.
    expect(read([record(2, { billingIssue: true, expiresAt: iso(t0 - day) })]))
      .toMatchObject({ status: 'EXPIRED', billingIssue: true, willRenew: false });
    // Cancelled during the billing problem: the owner's cancel rule applies.
    expect(read([record(2, { billingIssue: true, willRenew: false, expiresAt: iso(t0 - day) })]))
      .toMatchObject({ status: 'EXPIRED', billingIssue: false });
    expect(read([record(2, { billingIssue: true, refunded: true })])).toMatchObject({ status: 'EXPIRED', billingIssue: false });
  });

  it('keeps counting a product without an access end, and logs it', () => {
    const log = vi.fn();
    expect(read([record(2, { expiresAt: undefined })], log)).toMatchObject({ status: 'ACTIVE', periodEnd: null });
    expect(log).toHaveBeenCalledWith(expect.any(String), { code: 'EXTRA_ACCOUNT_SETS_NO_PERIOD_END' });
  });

  it('stores both facts and resets them when RevenueCat lists nothing', async () => {
    const store = createInMemoryExtraAccountSetStore({ now: () => iso(t0) });
    await store.applySnapshot({ userId: 'seller', eventId: 'a', eventTimestampMs: t0, state: read([
      record(3, { willRenew: false, expiresAt: iso(t0 + 5 * day) }), record(2)
    ]) });
    expect(await store.read('seller')).toMatchObject({ boughtSets: 3, continuingSets: 2, billingIssue: false });
    await store.applySnapshot({ userId: 'seller', eventId: 'b', eventTimestampMs: t0 + day, state: null });
    expect(await store.read('seller')).toMatchObject({ status: 'EXPIRED', continuingSets: 0, billingIssue: false });
  });
});

describe('extra account sets refresher (fresh read for group cleanup)', () => {
  it('re-reads RevenueCat and writes through the store', async () => {
    const store = createInMemoryExtraAccountSetStore({ now: () => iso(t0) });
    const loadSubscriber = vi.fn(async () => ({ observedAtMs: t0, activeEntitlements: [], subscriptions: [record(2)] }));
    const refresh = createExtraAccountSetRefresher({ store, subscriberClient: { loadSubscriber }, config });
    await expect(refresh('seller')).resolves.toMatchObject({ boughtSets: 2, status: 'ACTIVE' });
    expect(await store.read('seller')).toMatchObject({ boughtSets: 2 });
    // A stale (older) read returns the stored row, which is fresher.
    loadSubscriber.mockResolvedValueOnce({ observedAtMs: t0 - 1, activeEntitlements: [], subscriptions: [] });
    await expect(refresh('seller')).resolves.toMatchObject({ boughtSets: 2, status: 'ACTIVE' });
  });

  it('fails when the read fails or is not configured', async () => {
    const store = createInMemoryExtraAccountSetStore();
    await expect(createExtraAccountSetRefresher({ store, config,
      subscriberClient: { loadSubscriber: async () => { throw new RevenueCatSubscriberUnavailableError(); } } })('seller')).rejects.toThrow();
    await expect(createExtraAccountSetRefresher({ store, config,
      subscriberClient: { loadSubscriber: async () => ({ observedAtMs: t0, activeEntitlements: [],
        subscriptions: [record(2, { unreadable: true })] }) } })('seller')).rejects.toThrow();
  });
});
