import { describe, expect, it, vi } from 'vitest';

import { readServerConfig } from '../../config/env.js';
import { readSocialAccountSetAllowance, createSocialAccountSetAllowanceReader } from '../subscriptions/socialAccountSetLimit.js';
import { scheduledPublishRenewalGraceMs } from '../subscriptions/subscriptionStore.js';
import {
  extraAccountSetProductIds,
  extraAccountSetProducts,
  readExtraAccountSetProduct,
  readExtraAccountSetsEnabled
} from './extraAccountSetCatalog.js';
import { ExtraAccountSetSnapshotUnreadableError, readExtraAccountSetState } from './extraAccountSetReconcile.js';
import { readExtraAccountSetEligibility } from './extraAccountSetRoutes.js';
import {
  createInMemoryExtraAccountSetStore,
  readPaidExtraAccountSets,
  type ExtraAccountSetState
} from './extraAccountSetStore.js';
import type { RevenueCatSubscriptionRecord } from './revenueCatSubscriberClient.js';

const t0 = Date.parse('2026-11-24T00:00:00.000Z');
const day = 24 * 60 * 60 * 1000;
const iso = (ms: number) => new Date(ms).toISOString();
const state = (boughtSets: number, overrides: Partial<ExtraAccountSetState> = {}): ExtraAccountSetState => ({
  productId: `postdee_extra_sets_${boughtSets}_monthly`, boughtSets, status: 'ACTIVE', periodEnd: iso(t0 + 30 * day),
  willRenew: true, billingIssue: false, continuingSets: 0, store: 'TEST_STORE', environment: 'SANDBOX', ...overrides
});

describe('extra account set catalog', () => {
  it('has nine append-only monthly products with their reference prices', () => {
    expect(extraAccountSetProductIds).toEqual(Array.from({ length: 9 }, (_, index) => `postdee_extra_sets_${index + 1}_monthly`));
    expect(extraAccountSetProducts.map((product) => product.referencePriceThb))
      .toEqual([99, 188, 267, 346, 425, 504, 583, 662, 741]);
    expect(readExtraAccountSetProduct('postdee_extra_sets_3_monthly:monthly')?.boughtSets).toBe(3);
    expect(readExtraAccountSetProduct(' postdee_extra_sets_9_monthly ')?.boughtSets).toBe(9);
    expect(readExtraAccountSetProduct('postdee_extra_sets_10_monthly')).toBeUndefined();
    expect(readExtraAccountSetProduct('postdee_pro_monthly')).toBeUndefined();
  });

  it('sells only with multiple accounts, RevenueCat billing and the REST key', () => {
    const base = { SOCIAL_EXTRA_SETS_ENABLED: 'true', SOCIAL_MULTI_ACCOUNT_ENABLED: 'true', BILLING_PROVIDER: 'revenuecat',
      REVENUECAT_WEBHOOK_AUTH_TOKEN: 'token', REVENUECAT_REST_API_V1_KEY: 'key' };
    expect(readExtraAccountSetsEnabled(readServerConfig(base))).toBe(true);
    expect(readExtraAccountSetsEnabled(readServerConfig({ ...base, SOCIAL_EXTRA_SETS_ENABLED: 'false' }))).toBe(false);
    expect(readExtraAccountSetsEnabled(readServerConfig({ ...base, SOCIAL_MULTI_ACCOUNT_ENABLED: 'false' }))).toBe(false);
    expect(readExtraAccountSetsEnabled(readServerConfig({ ...base, BILLING_PROVIDER: 'mock' }))).toBe(false);
    expect(readExtraAccountSetsEnabled(readServerConfig({ ...base, REVENUECAT_REST_API_V1_KEY: '' }))).toBe(false);
    expect(readExtraAccountSetsEnabled(readServerConfig({}))).toBe(false);
  });
});

describe('extra account set limit formula', () => {
  const paid = { boughtSets: 2, status: 'ACTIVE' as const, periodEnd: iso(t0 + day) };

  it('is the plan limit, one set on every plan, while extra sets are off', () => {
    for (const plan of ['BASIC', 'STARTER', 'PRO', 'BUSINESS'] as const) {
      const allowance = readSocialAccountSetAllowance({ plan, multiAccountEnabled: true, extraSetsEnabled: false,
        subscription: paid, nowMs: t0 });
      expect(allowance).toEqual({ included: 1, paid: 0, bought: 0, limit: 1, max: 1, extraSetsEnabled: false });
    }
    expect(readSocialAccountSetAllowance({ plan: 'BUSINESS', multiAccountEnabled: false, extraSetsEnabled: true,
      subscription: paid, nowMs: t0 })).toMatchObject({ included: 1, bought: 0, limit: 1, max: 1, extraSetsEnabled: false });
  });

  it('adds counted bought sets up to the plan cap: Pro 1, Business 5, Starter and Basic 0', () => {
    const read = (plan: 'BASIC' | 'STARTER' | 'PRO' | 'BUSINESS' | undefined, boughtSets: number) =>
      readSocialAccountSetAllowance({ plan, multiAccountEnabled: true, extraSetsEnabled: true,
        subscription: { ...paid, boughtSets }, nowMs: t0 });
    expect(read('BUSINESS', 2)).toEqual({ included: 1, paid: 2, bought: 2, limit: 3, max: 10, extraSetsEnabled: true });
    // Caps per plan (2026-12-09); before, every paid plan used up to 9.
    expect(read('BUSINESS', 9)).toMatchObject({ included: 1, paid: 9, bought: 5, limit: 6 });
    expect(read('PRO', 1)).toMatchObject({ paid: 1, bought: 1, limit: 2 });
    expect(read('PRO', 9)).toMatchObject({ included: 1, paid: 9, bought: 1, limit: 2 });
    expect(read('STARTER', 9)).toMatchObject({ paid: 9, bought: 0, limit: 1 });
    expect(read('BASIC', 2)).toMatchObject({ paid: 2, bought: 0, limit: 1, max: 10 });
    expect(read(undefined, 2)).toMatchObject({ bought: 0, limit: 1 });
  });

  it('counts bought sets only before the access end and while not expired', () => {
    expect(readPaidExtraAccountSets({ ...paid, periodEnd: iso(t0) }, t0)).toBe(0);
    expect(readPaidExtraAccountSets({ ...paid, status: 'EXPIRED' }, t0)).toBe(0);
    expect(readPaidExtraAccountSets({ ...paid, status: 'BILLING_ISSUE' }, t0)).toBe(2);
    expect(readPaidExtraAccountSets({ ...paid, periodEnd: null }, t0)).toBe(2);
    expect(readPaidExtraAccountSets(undefined, t0)).toBe(0);
  });

  it('with a renewal grace, keeps counting an ACTIVE renewing add-on for that long past its access end', () => {
    const grace = scheduledPublishRenewalGraceMs;
    const renewing = { ...paid, periodEnd: iso(t0), willRenew: true };
    expect(readPaidExtraAccountSets(renewing, t0 + 10 * 60_000, grace)).toBe(2);
    expect(readPaidExtraAccountSets(renewing, t0 + grace - 1, grace)).toBe(2);
    expect(readPaidExtraAccountSets(renewing, t0 + grace, grace)).toBe(0);
    // Without the grace (every other reader), the stored end is kept.
    expect(readPaidExtraAccountSets(renewing, t0 + 10 * 60_000)).toBe(0);
    // No grace once renewal is off, the add-on ended, or billing failed.
    expect(readPaidExtraAccountSets({ ...renewing, willRenew: false }, t0 + 10 * 60_000, grace)).toBe(0);
    expect(readPaidExtraAccountSets({ ...renewing, status: 'EXPIRED' }, t0 + 10 * 60_000, grace)).toBe(0);
    expect(readPaidExtraAccountSets({ ...renewing, status: 'BILLING_ISSUE' }, t0 + 10 * 60_000, grace)).toBe(0);
    expect(readPaidExtraAccountSets({ ...paid, periodEnd: iso(t0) }, t0 + 10 * 60_000, grace)).toBe(0);
  });

  it('gives the scheduled-publish limit the renewal grace and every other limit none', async () => {
    const store = createInMemoryExtraAccountSetStore();
    await store.applySnapshot({ userId: 'seller', eventId: 'read-1', eventTimestampMs: t0 - day,
      state: state(1, { periodEnd: iso(t0) }) });
    let current = t0 + 10 * 60_000;
    const reader = createSocialAccountSetAllowanceReader({ multiAccountEnabled: true, extraSetsEnabled: true,
      readSubscription: store.read, now: () => new Date(current) });
    expect(await reader.readLimit('seller', 'PRO')).toBe(1);
    expect(await reader.readScheduledPublishLimit('seller', 'PRO')).toBe(2);
    current = t0 + scheduledPublishRenewalGraceMs;
    expect(await reader.readScheduledPublishLimit('seller', 'PRO')).toBe(1);
  });

  it('reads nothing while extra sets are off', async () => {
    const readSubscription = vi.fn(async () => undefined);
    const off = createSocialAccountSetAllowanceReader({ multiAccountEnabled: true, extraSetsEnabled: false, readSubscription });
    expect(await off.readLimit('seller', 'PRO')).toBe(1);
    expect(readSubscription).not.toHaveBeenCalled();
    const on = createSocialAccountSetAllowanceReader({ multiAccountEnabled: true, extraSetsEnabled: true, readSubscription });
    expect(await on.readLimit('seller', 'PRO')).toBe(1);
    expect(readSubscription).toHaveBeenCalledWith('seller');
  });

  it('says why a member cannot buy', () => {
    const allowance = { included: 2, paid: 0 };
    expect(readExtraAccountSetEligibility({ enabled: false, plan: 'PRO', purchasedPlan: 'PRO', allowance }).ineligibleReason).toBe('DISABLED');
    expect(readExtraAccountSetEligibility({ enabled: true, plan: 'BASIC', purchasedPlan: 'BASIC', allowance }).ineligibleReason).toBe('BASIC_PLAN');
    expect(readExtraAccountSetEligibility({ enabled: true, plan: 'PRO', purchasedPlan: 'BASIC', allowance }).ineligibleReason).toBe('TRIAL_ONLY');
    expect(readExtraAccountSetEligibility({ enabled: true, plan: 'PRO', purchasedPlan: 'PRO', allowance: { included: 2, paid: 8 } }))
      .toEqual({ eligible: false, ineligibleReason: 'AT_MAXIMUM' });
    // Caps per plan (2026-12-09): Starter none, Pro 1, Business 5; a trial never raises what is bought.
    const one = { included: 1, paid: 0 };
    expect(readExtraAccountSetEligibility({ enabled: true, plan: 'STARTER', purchasedPlan: 'STARTER', allowance: one }))
      .toEqual({ eligible: false, ineligibleReason: 'PLAN_LIMIT' });
    expect(readExtraAccountSetEligibility({ enabled: true, plan: 'PRO', purchasedPlan: 'STARTER', allowance: one }))
      .toEqual({ eligible: false, ineligibleReason: 'PLAN_LIMIT' });
    expect(readExtraAccountSetEligibility({ enabled: true, plan: 'PRO', purchasedPlan: 'PRO', allowance: one }))
      .toEqual({ eligible: true, ineligibleReason: null });
    expect(readExtraAccountSetEligibility({ enabled: true, plan: 'PRO', purchasedPlan: 'PRO', allowance: { included: 1, paid: 1 } }))
      .toEqual({ eligible: false, ineligibleReason: 'AT_MAXIMUM' });
    expect(readExtraAccountSetEligibility({ enabled: true, plan: 'BUSINESS', purchasedPlan: 'PRO', allowance: { included: 1, paid: 1 } }))
      .toEqual({ eligible: false, ineligibleReason: 'AT_MAXIMUM' });
    expect(readExtraAccountSetEligibility({ enabled: true, plan: 'BUSINESS', purchasedPlan: 'BUSINESS', allowance: { included: 1, paid: 4 } }))
      .toEqual({ eligible: true, ineligibleReason: null });
    expect(readExtraAccountSetEligibility({ enabled: true, plan: 'BUSINESS', purchasedPlan: 'BUSINESS', allowance: { included: 1, paid: 5 } }))
      .toEqual({ eligible: false, ineligibleReason: 'AT_MAXIMUM' });
  });
});

describe('extra account set store', () => {
  const store = () => createInMemoryExtraAccountSetStore({ now: () => iso(t0) });

  it('writes from a read and ignores stale or repeated reads (its own marker)', async () => {
    const extra = store();
    expect(await extra.applySnapshot({ userId: 'seller', eventId: 'a', eventTimestampMs: t0, state: state(2) }))
      .toMatchObject({ applied: true, subscription: { boughtSets: 2, status: 'ACTIVE', lapsedFromSets: null } });
    expect((await extra.applySnapshot({ userId: 'seller', eventId: 'a', eventTimestampMs: t0 + 5, state: state(5) })).applied).toBe(false);
    expect((await extra.applySnapshot({ userId: 'seller', eventId: 'b', eventTimestampMs: t0 - 5, state: state(5) })).applied).toBe(false);
    expect((await extra.read('seller'))?.boughtSets).toBe(2);
    // Nothing bought and no row: nothing is written.
    expect(await extra.applySnapshot({ userId: 'nobody', eventId: 'c', eventTimestampMs: t0, state: null }))
      .toEqual({ applied: false, subscription: null });
    expect(await extra.read('nobody')).toBeUndefined();
  });

  it('records the last drop with its access end and clears it when the quantity is back', async () => {
    const extra = store();
    await extra.applySnapshot({ userId: 'seller', eventId: '1', eventTimestampMs: t0, state: state(3, { periodEnd: iso(t0 + 10 * day) }) });
    // A lower quantity seen at the renewal: the drop ends at the old access end.
    const lower = await extra.applySnapshot({ userId: 'seller', eventId: '2', eventTimestampMs: t0 + 10 * day + 60_000,
      state: state(1, { periodEnd: iso(t0 + 40 * day) }) });
    expect(lower.subscription).toMatchObject({ boughtSets: 1, lapsedFromSets: 3, lapsedAt: iso(t0 + 10 * day) });
    // A refund before the access end: the drop ends now.
    const refunded = await extra.applySnapshot({ userId: 'seller', eventId: '3', eventTimestampMs: t0 + 12 * day,
      state: state(1, { status: 'EXPIRED', willRenew: false }) });
    expect(refunded.subscription).toMatchObject({ status: 'EXPIRED', lapsedFromSets: 1, lapsedAt: iso(t0 + 12 * day) });
    // A new subscription after the end starts clean.
    const again = await extra.applySnapshot({ userId: 'seller', eventId: '4', eventTimestampMs: t0 + 13 * day, state: state(1) });
    expect(again.subscription).toMatchObject({ status: 'ACTIVE', lapsedFromSets: null, lapsedAt: null });
    // Up again to (or past) the dropped quantity clears a drop too.
    await extra.applySnapshot({ userId: 'seller', eventId: '5', eventTimestampMs: t0 + 14 * day, state: state(4) });
    await extra.applySnapshot({ userId: 'seller', eventId: '6', eventTimestampMs: t0 + 15 * day, state: state(2) });
    expect(await extra.read('seller')).toMatchObject({ lapsedFromSets: 4, lapsedAt: iso(t0 + 15 * day) });
    await extra.applySnapshot({ userId: 'seller', eventId: '7', eventTimestampMs: t0 + 16 * day, state: state(4) });
    expect(await extra.read('seller')).toMatchObject({ boughtSets: 4, lapsedFromSets: null, lapsedAt: null });
  });

  it('marks the row expired when RevenueCat lists no extra-sets subscription, keeping the history', async () => {
    const extra = store();
    await extra.applySnapshot({ userId: 'seller', eventId: '1', eventTimestampMs: t0, state: state(2, { periodEnd: iso(t0 + day) }) });
    const gone = await extra.applySnapshot({ userId: 'seller', eventId: '2', eventTimestampMs: t0 + 2 * day, state: null });
    expect(gone.subscription).toMatchObject({ productId: 'postdee_extra_sets_2_monthly', boughtSets: 2, status: 'EXPIRED',
      willRenew: false, periodEnd: iso(t0 + day), lapsedFromSets: 2, lapsedAt: iso(t0 + day) });
    await extra.deleteAllForUser!('seller');
    expect(await extra.read('seller')).toBeUndefined();
  });
});

describe('extra account sets from a RevenueCat read', () => {
  const config = readServerConfig({ REVENUECAT_SUBSCRIPTION_ENVIRONMENT: 'SANDBOX' });
  const record = (productId: string, overrides: Partial<RevenueCatSubscriptionRecord> = {}): RevenueCatSubscriptionRecord => ({
    productId, expiresAt: iso(t0 + 30 * day), willRenew: true, billingIssue: false, refunded: false,
    isSandbox: true, store: 'TEST_STORE', ...overrides
  });
  const read = (subscriptions: RevenueCatSubscriptionRecord[]) =>
    readExtraAccountSetState({ observedAtMs: t0, activeEntitlements: [], subscriptions }, config, () => undefined);

  it('takes the active product in this environment and store', () => {
    expect(read([record('postdee_pro_monthly'), record('postdee_extra_sets_2_monthly:monthly', { willRenew: false })])).toEqual({
      productId: 'postdee_extra_sets_2_monthly', boughtSets: 2, status: 'ACTIVE', periodEnd: iso(t0 + 30 * day),
      willRenew: false, billingIssue: false, continuingSets: 0, store: 'TEST_STORE', environment: 'SANDBOX'
    });
    expect(read([record('postdee_extra_sets_2_monthly', { isSandbox: false })])).toBeNull();
    expect(read([record('postdee_extra_sets_2_monthly', { store: 'STRIPE' })])).toBeNull();
    expect(read([record('postdee_extra_sets_2_monthly', { billingIssue: true })])?.status).toBe('BILLING_ISSUE');
  });

  it('takes the higher quantity of two active products and logs it', () => {
    const log = vi.fn();
    const result = readExtraAccountSetState({ observedAtMs: t0, activeEntitlements: [], subscriptions: [
      record('postdee_extra_sets_1_monthly'), record('postdee_extra_sets_3_monthly', { expiresAt: iso(t0 + day) })
    ] }, config, log);
    expect(result?.boughtSets).toBe(3);
    expect(log).toHaveBeenCalledWith(expect.any(String), { code: 'EXTRA_ACCOUNT_SETS_MULTIPLE_ACTIVE', products: 2 });
  });

  it('reports the latest ended product, never a refunded one as active', () => {
    expect(read([
      record('postdee_extra_sets_1_monthly', { expiresAt: iso(t0 - 5 * day) }),
      record('postdee_extra_sets_4_monthly', { expiresAt: iso(t0 + day), refunded: true })
    ])).toMatchObject({ productId: 'postdee_extra_sets_4_monthly', status: 'EXPIRED', willRenew: false });
    expect(read([])).toBeNull();
  });

  it('fails the read when an extra-sets subscription cannot be read', () => {
    expect(() => read([record('postdee_extra_sets_2_monthly', { unreadable: true })]))
      .toThrow(ExtraAccountSetSnapshotUnreadableError);
    // Other unreadable subscriptions do not matter here.
    expect(read([record('legacy_product', { unreadable: true })])).toBeNull();
  });

  it('falls back to active extra-sets entitlements without a subscriptions list', () => {
    expect(readExtraAccountSetState({ observedAtMs: t0, activeEntitlements: [
      { id: 'extra_account_sets', productId: 'postdee_extra_sets_2_monthly', isSandbox: true, store: 'TEST_STORE',
        expiresAt: iso(t0 + day) }
    ] }, config)).toMatchObject({ boughtSets: 2, status: 'ACTIVE', willRenew: true });
  });
});
