import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import { createInMemoryExtraAccountSetStore } from './extraAccountSetStore.js';
import { isExtraAccountSetEvent } from './extraAccountSetWebhook.js';
import type { RevenueCatActiveEntitlement, RevenueCatSubscriberSnapshot, RevenueCatSubscriptionRecord } from './revenueCatSubscriberClient.js';

const token = 'extra-sets-webhook-token';
const t0 = Date.parse('2026-11-24T00:00:00.000Z');
const day = 24 * 60 * 60 * 1000;
const iso = (ms: number) => new Date(ms).toISOString();

const env = (overrides: Record<string, string> = {}) => ({
  BILLING_PROVIDER: 'revenuecat',
  REVENUECAT_WEBHOOK_AUTH_TOKEN: token,
  REVENUECAT_REST_API_V1_KEY: 'fixture-key-not-used-for-network',
  REVENUECAT_SUBSCRIPTION_ENVIRONMENT: 'SANDBOX',
  SOCIAL_MULTI_ACCOUNT_ENABLED: 'true',
  SOCIAL_EXTRA_SETS_ENABLED: 'true',
  ...overrides
});

const extraSets = (boughtSets: number, overrides: Partial<RevenueCatSubscriptionRecord> = {}): RevenueCatSubscriptionRecord => ({
  productId: `postdee_extra_sets_${boughtSets}_monthly`, expiresAt: iso(t0 + 30 * day), willRenew: true,
  billingIssue: false, refunded: false, isSandbox: true, store: 'TEST_STORE', ...overrides
});
const pro: RevenueCatActiveEntitlement = {
  id: 'pro', productId: 'postdee_pro_monthly', isSandbox: true, store: 'TEST_STORE', expiresAt: iso(t0 + 30 * day)
};
const business: RevenueCatActiveEntitlement = { ...pro, id: 'business', productId: 'postdee_business_monthly' };
const starter: RevenueCatActiveEntitlement = { ...pro, id: 'starter', productId: 'postdee_starter_monthly' };

const createFixture = (overrides: Record<string, string> = {}) => {
  let observedAtMs = t0 + 1_000;
  const subscriptions = new Map<string, RevenueCatSubscriptionRecord[]>();
  const entitlements = new Map<string, RevenueCatActiveEntitlement[]>();
  const loadSubscriber = vi.fn(async (userId: string): Promise<RevenueCatSubscriberSnapshot> => ({
    observedAtMs, activeEntitlements: entitlements.get(userId) ?? [], subscriptions: subscriptions.get(userId) ?? []
  }));
  const extraAccountSetStore = createInMemoryExtraAccountSetStore();
  const checkOwner = vi.fn();
  const app = createApp({
    config: readServerConfig(env(overrides)),
    revenueCatSubscriberClient: { loadSubscriber },
    extraAccountSetStore,
    now: () => new Date(observedAtMs)
  });
  let sequence = 0;
  const webhook = (event: Record<string, unknown>) => {
    sequence += 1;
    return request(app).post('/billing/revenuecat/webhooks').set('Authorization', `Bearer ${token}`).send({ event: {
      id: `extra-sets-event-${sequence}`, event_timestamp_ms: observedAtMs - 10, environment: 'SANDBOX', store: 'TEST_STORE',
      ...event
    } });
  };
  const signIn = (userId: string) => request(app).get('/billing/subscription').set('x-postdee-user-id', userId).expect(200);
  const buyPlan = async (userId: string, entitlement: RevenueCatActiveEntitlement) => {
    entitlements.set(userId, [entitlement]);
    await webhook({ type: 'INITIAL_PURCHASE', app_user_id: userId, entitlement_ids: [entitlement.id],
      product_id: entitlement.productId, expiration_at_ms: t0 + 30 * day }).expect(200);
  };
  const buyPro = (userId: string) => buyPlan(userId, pro);
  const buyBusiness = (userId: string) => buyPlan(userId, business);
  const buyStarter = (userId: string) => buyPlan(userId, starter);
  const buyExtraSets = (userId: string, boughtSets: number, overrides: Partial<RevenueCatSubscriptionRecord> = {}) => {
    subscriptions.set(userId, [extraSets(boughtSets, overrides)]);
    observedAtMs += 1_000;
    return webhook({ type: 'INITIAL_PURCHASE', app_user_id: userId, entitlement_ids: ['extra_account_sets'],
      product_id: `postdee_extra_sets_${boughtSets}_monthly` });
  };
  return {
    app, loadSubscriber, subscriptions, entitlements, extraAccountSetStore, checkOwner, webhook, signIn, buyPro, buyBusiness,
    buyStarter, buyExtraSets,
    advance: (ms: number) => { observedAtMs += ms; },
    get observedAtMs() { return observedAtMs; }
  };
};

describe('paid extra account sets: webhook', () => {
  it('records a purchase from a fresh read, under its own event marker', async () => {
    const fixture = createFixture();
    await fixture.signIn('seller');
    await fixture.buyPro('seller');
    const response = await fixture.buyExtraSets('seller', 2).expect(200);
    expect(response.body).toMatchObject({ status: 'ok', eventType: 'INITIAL_PURCHASE', ignored: false,
      extraAccountSets: { boughtSets: 2, paidSets: 2, status: 'ACTIVE', willRenew: true } });
    expect(fixture.loadSubscriber).toHaveBeenCalledWith('seller');
    // A plan event older than the extra-sets event still applies: the plan
    // marker was not advanced by it.
    const renewal = await fixture.webhook({ id: 'late-plan-renewal', type: 'RENEWAL', app_user_id: 'seller',
      entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly', event_timestamp_ms: t0 + 1_500,
      expiration_at_ms: t0 + 60 * day }).expect(200);
    expect(renewal.body).toMatchObject({ ignored: false, subscription: { plan: 'PRO' } });
  });

  it('settles an extra-sets billing issue from the read, without touching the plan', async () => {
    const fixture = createFixture();
    await fixture.signIn('seller');
    await fixture.buyPro('seller');
    await fixture.buyExtraSets('seller', 2).expect(200);
    const graceEndMs = fixture.observedAtMs + 7 * day;
    fixture.subscriptions.set('seller', [extraSets(2, { billingIssue: true, expiresAt: iso(graceEndMs) })]);
    fixture.advance(1_000);

    const response = await fixture.webhook({ type: 'BILLING_ISSUE', app_user_id: 'seller',
      entitlement_ids: ['extra_account_sets'], product_id: 'postdee_extra_sets_2_monthly',
      grace_period_expiration_at_ms: graceEndMs }).expect(200);

    expect(response.body).toMatchObject({ status: 'ok', eventType: 'BILLING_ISSUE',
      extraAccountSets: { boughtSets: 2, paidSets: 2, status: 'BILLING_ISSUE' } });
    expect(response.body.subscription).toBeUndefined();
    // The plan's event marker did not move: an older plan event still applies.
    const renewal = await fixture.webhook({ id: 'plan-renewal-after-extra-sets-billing-issue', type: 'RENEWAL',
      app_user_id: 'seller', entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly', event_timestamp_ms: t0 + 1_500,
      expiration_at_ms: t0 + 60 * day }).expect(200);
    expect(renewal.body).toMatchObject({ ignored: false, subscription: { plan: 'PRO' } });
  });

  it('follows a quantity change named by new_product_id and an expiry', async () => {
    const fixture = createFixture();
    await fixture.signIn('seller');
    await fixture.buyPro('seller');
    await fixture.buyExtraSets('seller', 1).expect(200);
    fixture.subscriptions.set('seller', [extraSets(1, { expiresAt: iso(t0 - day) }), extraSets(3)]);
    fixture.advance(1_000);
    await fixture.webhook({ type: 'PRODUCT_CHANGE', app_user_id: 'seller', product_id: 'unrelated_old_id',
      new_product_id: 'postdee_extra_sets_3_monthly' }).expect(200)
      .expect(({ body }) => { expect(body.extraAccountSets).toMatchObject({ boughtSets: 3, paidSets: 3 }); });
    fixture.subscriptions.set('seller', [extraSets(3, { expiresAt: iso(fixture.observedAtMs - 1), willRenew: false })]);
    fixture.advance(1_000);
    await fixture.webhook({ type: 'EXPIRATION', app_user_id: 'seller', product_id: 'postdee_extra_sets_3_monthly' }).expect(200)
      .expect(({ body }) => { expect(body.extraAccountSets).toMatchObject({ status: 'EXPIRED', paidSets: 0 }); });
    expect(await fixture.extraAccountSetStore.read('seller')).toMatchObject({ lapsedFromSets: 3 });
  });

  it('answers malformed, foreign and unknown-owner events without a write', async () => {
    const fixture = createFixture();
    await fixture.signIn('seller');
    const base = { type: 'RENEWAL', app_user_id: 'seller', product_id: 'postdee_extra_sets_2_monthly' };
    await fixture.webhook({ ...base, id: undefined }).expect(400);
    await fixture.webhook({ ...base, environment: 'PRODUCTION' }).expect(202)
      .expect(({ body }) => { expect(body.code).toBe('REVENUECAT_SUBSCRIPTION_ENVIRONMENT_MISMATCH'); });
    await fixture.webhook({ ...base, store: 'STRIPE' }).expect(202)
      .expect(({ body }) => { expect(body.code).toBe('REVENUECAT_SUBSCRIPTION_STORE_UNSUPPORTED'); });
    await fixture.webhook({ ...base, app_user_id: 'nobody' }).expect(202)
      .expect(({ body }) => { expect(body.code).toBe('REVENUECAT_USER_NOT_FOUND'); });
    // Recognised by the entitlement on a product that is no plan.
    await fixture.webhook({ type: 'RENEWAL', app_user_id: 'nobody', product_id: 'future_bundle',
      entitlement_ids: ['extra_account_sets'] }).expect(202)
      .expect(({ body }) => { expect(body.code).toBe('REVENUECAT_USER_NOT_FOUND'); });
    expect(fixture.loadSubscriber).not.toHaveBeenCalled();
    // A credit top-up carrying the extra-sets entitlement stays an add-on event.
    expect(isExtraAccountSetEvent({ product_id: 'postdee_post40_caption25', entitlement_ids: ['extra_account_sets'] },
      readServerConfig(env()))).toBe(false);
    expect(isExtraAccountSetEvent({ product_id: 'postdee_pro_monthly', entitlement_ids: ['extra_account_sets'] },
      readServerConfig(env()))).toBe(false);
  });

  it('keeps a stale, failed or unreadable read retryable', async () => {
    const fixture = createFixture();
    await fixture.signIn('seller');
    const event = { type: 'RENEWAL', app_user_id: 'seller', product_id: 'postdee_extra_sets_2_monthly' };
    await fixture.webhook({ ...event, event_timestamp_ms: fixture.observedAtMs + 5 }).expect(502)
      .expect(({ body }) => { expect(body.code).toBe('REVENUECAT_EXTRA_SETS_RECONCILIATION_FAILED'); });
    fixture.loadSubscriber.mockRejectedValueOnce(new Error('upstream detail'));
    await fixture.webhook(event).expect(502);
    fixture.subscriptions.set('seller', [extraSets(2, { unreadable: true })]);
    await fixture.webhook(event).expect(502);
    expect(await fixture.extraAccountSetStore.read('seller')).toBeUndefined();
  });

  it('moves bought sets with a transfer', async () => {
    const fixture = createFixture();
    await fixture.signIn('source');
    await fixture.signIn('destination');
    await fixture.buyExtraSets('source', 2).expect(200);
    fixture.subscriptions.set('source', []);
    fixture.subscriptions.set('destination', [extraSets(2)]);
    fixture.advance(1_000);
    await request(fixture.app).post('/billing/revenuecat/webhooks').set('Authorization', `Bearer ${token}`)
      .send({ event: { id: 'transfer', type: 'TRANSFER', event_timestamp_ms: fixture.observedAtMs - 1,
        transferred_from: ['source'], transferred_to: ['destination'] } }).expect(200);
    expect(await fixture.extraAccountSetStore.read('source')).toMatchObject({ status: 'EXPIRED' });
    expect(await fixture.extraAccountSetStore.read('destination')).toMatchObject({ status: 'ACTIVE', boughtSets: 2 });
  });
});

describe('paid extra account sets: member routes', () => {
  it('offers products to a paid member and counts bought sets everywhere', async () => {
    const fixture = createFixture();
    await fixture.signIn('seller');
    const basic = (await request(fixture.app).get('/billing/extra-account-sets').set('x-postdee-user-id', 'seller').expect(200)).body;
    expect(basic).toMatchObject({ enabled: true, eligible: false, ineligibleReason: 'BASIC_PLAN', products: [], subscription: null,
      includedSets: 1, accountSetLimit: 1, maxSets: 1, maxBoughtSets: 0, entitlementId: 'extra_account_sets',
      maxBoughtSetsByPlan: { BASIC: 0, STARTER: 0, PRO: 1, BUSINESS: 5 } });
    expect(basic.productIds).toHaveLength(9);

    await fixture.buyBusiness('seller');
    await fixture.buyExtraSets('seller', 2).expect(200);
    const body = (await request(fixture.app).get('/billing/extra-account-sets').set('x-postdee-user-id', 'seller').expect(200)).body;
    // Every plan includes one set (2026-11-24); Business buys up to 5 (2026-12-09).
    expect(body).toMatchObject({ enabled: true, eligible: true, ineligibleReason: null, includedSets: 1, boughtSets: 2, paidSets: 2,
      accountSetLimit: 3, maxSets: 6, maxBoughtSets: 5,
      subscription: { productId: 'postdee_extra_sets_2_monthly', boughtSets: 2, status: 'ACTIVE', willRenew: true, store: 'TEST_STORE' } });
    expect(body.products.map((product: { boughtSets: number }) => product.boughtSets)).toEqual([1, 2, 3, 4, 5]);
    expect(body.products[1]).toEqual({ productId: 'postdee_extra_sets_2_monthly', boughtSets: 2, totalSets: 3, current: true });
    expect(JSON.stringify(body)).not.toMatch(/price|thb/i);

    const subscription = (await fixture.signIn('seller')).body.subscription;
    expect(subscription).toMatchObject({ plan: 'BUSINESS', socialAccountSets: 3, socialAccountSetsIncluded: 1,
      socialAccountSetsBought: 2, socialAccountSetsMax: 10, extraAccountSetsAvailable: true,
      socialAccountSetsByPlan: { BASIC: 1, STARTER: 1, PRO: 1, BUSINESS: 1 },
      extraAccountSetsByPlan: { BASIC: 0, STARTER: 0, PRO: 1, BUSINESS: 5 } });
    const connections = (await request(fixture.app).get('/social-connections').set('x-postdee-user-id', 'seller').expect(200)).body;
    expect(connections).toMatchObject({ accountSetLimit: 3, accountSetMax: 10, accountSetIncluded: 1, accountSetBought: 2,
      extraSetsPurchasable: true });
    expect(connections.accountSets.map((set: { setNumber: number }) => set.setNumber)).toEqual([1, 2, 3]);
  });

  it('stops offering at the plan maximum: Business 5 extra sets', async () => {
    const fixture = createFixture();
    await fixture.signIn('seller');
    await fixture.buyBusiness('seller');
    await fixture.buyExtraSets('seller', 5).expect(200);
    const body = (await request(fixture.app).get('/billing/extra-account-sets').set('x-postdee-user-id', 'seller').expect(200)).body;
    expect(body).toMatchObject({ eligible: false, ineligibleReason: 'AT_MAXIMUM', boughtSets: 5, paidSets: 5, accountSetLimit: 6,
      maxSets: 6, products: [] });
  });

  it('lets Pro buy one extra set and offers only that quantity', async () => {
    const fixture = createFixture();
    await fixture.signIn('seller');
    await fixture.buyPro('seller');
    const before = (await request(fixture.app).get('/billing/extra-account-sets').set('x-postdee-user-id', 'seller').expect(200)).body;
    expect(before).toMatchObject({ eligible: true, ineligibleReason: null, maxSets: 2, maxBoughtSets: 1 });
    expect(before.products).toEqual([{ productId: 'postdee_extra_sets_1_monthly', boughtSets: 1, totalSets: 2, current: false }]);

    await fixture.buyExtraSets('seller', 1).expect(200);
    const after = (await request(fixture.app).get('/billing/extra-account-sets').set('x-postdee-user-id', 'seller').expect(200)).body;
    expect(after).toMatchObject({ eligible: false, ineligibleReason: 'AT_MAXIMUM', boughtSets: 1, paidSets: 1, accountSetLimit: 2,
      products: [] });
    const connections = (await request(fixture.app).get('/social-connections').set('x-postdee-user-id', 'seller').expect(200)).body;
    expect(connections).toMatchObject({ accountSetLimit: 2, accountSetMax: 10, accountSetBought: 1, extraSetsPurchasable: false });
  });

  it('counts only the plan maximum of sets bought before the 2026-12-09 caps', async () => {
    const fixture = createFixture();
    await fixture.signIn('pro-seller');
    await fixture.buyPro('pro-seller');
    await fixture.buyExtraSets('pro-seller', 3).expect(200);
    expect((await request(fixture.app).get('/billing/extra-account-sets').set('x-postdee-user-id', 'pro-seller').expect(200)).body)
      .toMatchObject({ eligible: false, ineligibleReason: 'AT_MAXIMUM', boughtSets: 1, paidSets: 3, accountSetLimit: 2, maxSets: 2,
        products: [] });
    expect((await fixture.signIn('pro-seller')).body.subscription).toMatchObject({ socialAccountSets: 2, socialAccountSetsBought: 1 });

    await fixture.signIn('business-seller');
    await fixture.buyBusiness('business-seller');
    await fixture.buyExtraSets('business-seller', 9).expect(200);
    expect((await request(fixture.app).get('/billing/extra-account-sets').set('x-postdee-user-id', 'business-seller').expect(200))
      .body).toMatchObject({ ineligibleReason: 'AT_MAXIMUM', boughtSets: 5, paidSets: 9, accountSetLimit: 6 });
  });

  it('never sells extra sets to Starter and does not count ones it still pays for', async () => {
    const fixture = createFixture();
    await fixture.signIn('seller');
    await fixture.buyStarter('seller');
    expect((await request(fixture.app).get('/billing/extra-account-sets').set('x-postdee-user-id', 'seller').expect(200)).body)
      .toMatchObject({ eligible: false, ineligibleReason: 'PLAN_LIMIT', maxSets: 1, maxBoughtSets: 0, products: [] });
    await fixture.buyExtraSets('seller', 2).expect(200);
    expect((await request(fixture.app).get('/billing/extra-account-sets').set('x-postdee-user-id', 'seller').expect(200)).body)
      .toMatchObject({ ineligibleReason: 'PLAN_LIMIT', boughtSets: 0, paidSets: 2, accountSetLimit: 1 });
    expect((await fixture.signIn('seller')).body.subscription).toMatchObject({ plan: 'STARTER', socialAccountSets: 1,
      socialAccountSetsBought: 0, extraAccountSetsAvailable: false });
    const connections = (await request(fixture.app).get('/social-connections').set('x-postdee-user-id', 'seller').expect(200)).body;
    expect(connections).toMatchObject({ accountSetLimit: 1, accountSetBought: 0, extraSetsPurchasable: false });
  });

  it('refreshes from RevenueCat on request', async () => {
    const fixture = createFixture();
    await fixture.signIn('seller');
    await fixture.buyBusiness('seller');
    fixture.subscriptions.set('seller', [extraSets(3)]);
    const refreshed = await request(fixture.app).post('/billing/extra-account-sets/refresh').set('x-postdee-user-id', 'seller')
      .send({}).expect(200);
    expect(refreshed.body).toMatchObject({ status: 'ok', boughtSets: 3, accountSetLimit: 4 });
    fixture.loadSubscriber.mockRejectedValueOnce(new Error('upstream detail'));
    await request(fixture.app).post('/billing/extra-account-sets/refresh').set('x-postdee-user-id', 'seller').send({}).expect(502)
      .expect(({ body }) => { expect(body.code).toBe('EXTRA_ACCOUNT_SETS_REFRESH_FAILED'); });
    fixture.subscriptions.set('seller', [extraSets(3, { unreadable: true })]);
    await request(fixture.app).post('/billing/extra-account-sets/refresh').set('x-postdee-user-id', 'seller').send({}).expect(502);
  });

  it('reports bought sets in the RevenueCat resync answer', async () => {
    const fixture = createFixture();
    fixture.entitlements.set('seller', [pro]);
    fixture.subscriptions.set('seller', [extraSets(2, { willRenew: false })]);
    const response = await request(fixture.app).post('/billing/revenuecat/resync').set('x-postdee-user-id', 'seller')
      .send({}).expect(200);
    expect(response.body).toMatchObject({ plan: 'PRO',
      extraAccountSets: { boughtSets: 2, paidSets: 2, status: 'ACTIVE', willRenew: false, periodEnd: iso(t0 + 30 * day) } });
  });

  it('accepts a post for a bought set number and caps the number at 10', async () => {
    const fixture = createFixture();
    await fixture.signIn('seller');
    const response = await request(fixture.app).post('/posts').set('x-postdee-user-id', 'seller')
      .send({ caption: 'x', platforms: ['TIKTOK'], videoS3Key: 'uploads/seller/video.mp4', accountSet: 11 });
    expect(response.status).toBe(400);
    expect(response.body).toMatchObject({ code: 'ACCOUNT_SET_INVALID', message: 'accountSet must be a whole number from 1 to 10 when provided' });
  });

  it('clears the memory store when the account is deleted', async () => {
    const fixture = createFixture();
    await fixture.signIn('seller');
    await fixture.buyExtraSets('seller', 1).expect(200);
    await request(fixture.app).delete('/account').set('x-postdee-user-id', 'seller').expect(200);
    expect(await fixture.extraAccountSetStore.read('seller')).toBeUndefined();
  });
});

describe('paid extra account sets while the switch is off', () => {
  it('changes no answer and sells nothing, even with a paid row stored', async () => {
    const off = createFixture({ SOCIAL_EXTRA_SETS_ENABLED: 'false' });
    const on = createFixture();
    for (const fixture of [off, on]) {
      await fixture.signIn('seller');
      await fixture.buyPro('seller');
    }
    // Recorded (so turning the switch on later counts it), never counted.
    await off.buyExtraSets('seller', 2).expect(200);
    expect(await off.extraAccountSetStore.read('seller')).toMatchObject({ boughtSets: 2, status: 'ACTIVE' });

    const subscription = (await off.signIn('seller')).body.subscription;
    expect(subscription.socialAccountSets).toBe(1);
    for (const field of ['socialAccountSetsIncluded', 'socialAccountSetsBought', 'socialAccountSetsMax', 'extraAccountSetsAvailable',
      'extraAccountSetsByPlan']) {
      expect(subscription).not.toHaveProperty(field);
    }
    const connections = (await request(off.app).get('/social-connections').set('x-postdee-user-id', 'seller').expect(200)).body;
    expect(Object.keys(connections)).toEqual(['status', 'multiAccountEnabled', 'accountSetLimit', 'accountSetMax', 'connections', 'accountSets']);
    // One set and no empty locked sets (2026-11-24).
    expect(connections).toMatchObject({ accountSetLimit: 1, accountSetMax: 1 });
    expect(connections.accountSets.map((set: { setNumber: number }) => set.setNumber)).toEqual([1]);
    // Key order of the subscription answer is unchanged: only the extra keys differ.
    const onKeys = Object.keys((await on.signIn('seller')).body.subscription);
    expect(Object.keys(subscription)).toEqual(onKeys.filter((key) =>
      !['socialAccountSetsIncluded', 'socialAccountSetsBought', 'socialAccountSetsMax', 'extraAccountSetsAvailable',
        'extraAccountSetsByPlan'].includes(key)));

    const resync = await request(off.app).post('/billing/revenuecat/resync').set('x-postdee-user-id', 'seller').send({}).expect(200);
    expect(resync.body).not.toHaveProperty('extraAccountSets');
    expect((await request(off.app).get('/billing/extra-account-sets').set('x-postdee-user-id', 'seller').expect(200)).body)
      .toMatchObject({ enabled: false, eligible: false, ineligibleReason: 'DISABLED', products: [], subscription: null });
    await request(off.app).post('/billing/extra-account-sets/refresh').set('x-postdee-user-id', 'seller').send({}).expect(501)
      .expect(({ body }) => { expect(body.code).toBe('EXTRA_ACCOUNT_SETS_NOT_CONFIGURED'); });
    const post = await request(off.app).post('/posts').set('x-postdee-user-id', 'seller')
      .send({ caption: 'x', platforms: ['TIKTOK'], videoS3Key: 'uploads/seller/video.mp4', accountSet: 4 });
    expect(post.body).toMatchObject({ code: 'ACCOUNT_SET_INVALID', message: 'accountSet must be a whole number from 1 to 3 when provided' });
  });
});
