import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import type { RevenueCatActiveEntitlement, RevenueCatSubscriberSnapshot } from './revenueCatSubscriberClient.js';
import {
  hasUnmappedRevenueCatPlanEntitlement,
  isRevenueCatExtraAccountSetEntitlement,
  selectRevenueCatPaidEntitlement
} from './revenueCatSubscriptionPolicy.js';

// A1: an active extra-sets subscription must never break plan paths (plan
// webhook reconciliation, restore, transfer). Before the fix each of them
// treated the extra-sets entitlement as "unmapped plan access".

const webhookToken = 'extra-sets-plan-path-token';
const observedAtMs = 1_784_045_000_000;
const farFuture = '2100-01-01T00:00:00.000Z';

const extraSets = (productId = 'postdee_extra_sets_2_monthly', id = 'extra_account_sets'): RevenueCatActiveEntitlement => ({
  id, productId, isSandbox: false, store: 'PLAY_STORE', expiresAt: farFuture
});
const pro: RevenueCatActiveEntitlement = {
  id: 'pro', productId: 'postdee_pro_monthly', isSandbox: false, store: 'PLAY_STORE', expiresAt: farFuture
};

const config = (env: Record<string, string> = {}) => readServerConfig({
  BILLING_PROVIDER: 'revenuecat',
  REVENUECAT_WEBHOOK_AUTH_TOKEN: webhookToken,
  REVENUECAT_REST_API_V1_KEY: 'fixture-key-not-used-for-network',
  ...env
});

const createSnapshotApp = (snapshot: (userId: string) => RevenueCatSubscriberSnapshot, env?: Record<string, string>) => {
  const loadSubscriber = vi.fn(async (userId: string) => snapshot(userId));
  const app = createApp({ config: config(env), revenueCatSubscriberClient: { loadSubscriber } });
  return { app, loadSubscriber };
};

let sequence = 0;
const postWebhook = (app: ReturnType<typeof createApp>, event: Record<string, unknown>) => {
  sequence += 1;
  return request(app).post('/billing/revenuecat/webhooks').set('Authorization', `Bearer ${webhookToken}`)
    .send({ event: { id: `plan-path-event-${sequence}`, event_timestamp_ms: observedAtMs - 1_000 + sequence,
      environment: 'PRODUCTION', store: 'PLAY_STORE', ...event } });
};

const readPlan = async (app: ReturnType<typeof createApp>, userId: string) =>
  (await request(app).get('/billing/subscription').set('x-postdee-user-id', userId).expect(200)).body.subscription.plan;

describe('extra account sets in plan paths (A1)', () => {
  it('treats only plan entitlements as plan access', () => {
    const policy = config();
    expect(isRevenueCatExtraAccountSetEntitlement(extraSets(), policy)).toBe(true);
    expect(isRevenueCatExtraAccountSetEntitlement(extraSets('postdee_extra_sets_9_monthly:monthly', 'other'), policy)).toBe(true);
    // The extra-sets entitlement attached to a plan product still grants the plan.
    expect(isRevenueCatExtraAccountSetEntitlement({ ...pro, id: 'extra_account_sets' }, policy)).toBe(false);
    expect(selectRevenueCatPaidEntitlement([extraSets()], policy)).toBeUndefined();
    expect(hasUnmappedRevenueCatPlanEntitlement([extraSets()], policy)).toBe(false);
    expect(selectRevenueCatPaidEntitlement([extraSets(), pro], policy)?.plan).toBe('PRO');
    // A truly unmapped plan entitlement is still configuration drift.
    expect(hasUnmappedRevenueCatPlanEntitlement([{ ...pro, id: 'legacy', productId: 'unknown_product' }], policy)).toBe(true);
  });

  it('follows a configured extra-sets entitlement id', () => {
    const policy = config({ REVENUECAT_EXTRA_SETS_ENTITLEMENT_ID: 'more_sets' });
    expect(isRevenueCatExtraAccountSetEntitlement({ ...pro, id: 'more_sets', productId: 'future_extra_sets' }, policy)).toBe(true);
    expect(isRevenueCatExtraAccountSetEntitlement({ ...pro, id: 'extra_account_sets', productId: 'future_extra_sets' }, policy)).toBe(false);
  });

  it('gives BASIC when the plan expires while extra sets stay active, instead of a retried 502', async () => {
    let active: RevenueCatActiveEntitlement[] = [pro, extraSets()];
    const { app } = createSnapshotApp(() => ({ observedAtMs, activeEntitlements: active }));
    const userId = 'a1-plan-expiry-with-extra-sets';
    await readPlan(app, userId);
    await postWebhook(app, { type: 'INITIAL_PURCHASE', app_user_id: userId, entitlement_ids: ['pro'],
      product_id: 'postdee_pro_monthly', expiration_at_ms: Date.parse(farFuture) }).expect(200);
    expect(await readPlan(app, userId)).toBe('PRO');

    active = [extraSets()];
    const response = await postWebhook(app, { type: 'EXPIRATION', app_user_id: userId, entitlement_ids: ['pro'],
      product_id: 'postdee_pro_monthly' }).expect(200);
    expect(response.body).toMatchObject({ status: 'ok', eventType: 'EXPIRATION', subscription: { status: 'CANCELED' } });
    expect(await readPlan(app, userId)).toBe('BASIC');
  });

  it('keeps the plan when extra sets are active next to it', async () => {
    const { app } = createSnapshotApp(() => ({ observedAtMs, activeEntitlements: [extraSets(), pro] }));
    const userId = 'a1-plan-change-with-extra-sets';
    await readPlan(app, userId);
    await postWebhook(app, { type: 'INITIAL_PURCHASE', app_user_id: userId, entitlement_ids: ['starter'],
      product_id: 'postdee_starter_monthly', expiration_at_ms: Date.parse(farFuture) }).expect(200);
    const response = await postWebhook(app, { type: 'PRODUCT_CHANGE', app_user_id: userId, entitlement_ids: ['starter'],
      product_id: 'postdee_starter_monthly' }).expect(200);
    expect(response.body.subscription).toMatchObject({ plan: 'PRO', status: 'ACTIVE' });
  });

  it('restores BASIC with 200 when only extra sets are active, instead of 409', async () => {
    const { app } = createSnapshotApp(() => ({ observedAtMs, activeEntitlements: [extraSets()] }));
    const response = await request(app).post('/billing/revenuecat/resync')
      .set('x-postdee-user-id', 'a1-restore-extra-sets-only').send({}).expect(200);
    expect(response.body).toMatchObject({ status: 'ok', plan: 'BASIC' });
  });

  it('restores the plan next to extra sets', async () => {
    const { app } = createSnapshotApp(() => ({ observedAtMs, activeEntitlements: [extraSets(), pro] }));
    const response = await request(app).post('/billing/revenuecat/resync')
      .set('x-postdee-user-id', 'a1-restore-plan-and-extra-sets').send({}).expect(200);
    expect(response.body).toMatchObject({ status: 'ok', plan: 'PRO' });
  });

  it('still refuses an unmapped plan entitlement on restore', async () => {
    const { app } = createSnapshotApp(() => ({ observedAtMs,
      activeEntitlements: [extraSets(), { ...pro, id: 'legacy', productId: 'unknown_product' }] }));
    await request(app).post('/billing/revenuecat/resync')
      .set('x-postdee-user-id', 'a1-restore-unmapped').send({}).expect(409)
      .expect(({ body }) => { expect(body.code).toBe('REVENUECAT_ENTITLEMENT_NOT_MAPPED'); });
  });

  it('reconciles a transfer whose owner keeps only extra sets, instead of a 502', async () => {
    const source = 'a1-transfer-source';
    const destination = 'a1-transfer-destination';
    const { app } = createSnapshotApp((userId) => ({ observedAtMs,
      activeEntitlements: userId === destination ? [pro, extraSets()] : [extraSets('postdee_extra_sets_1_monthly')] }));
    await readPlan(app, source);
    await readPlan(app, destination);
    const response = await request(app).post('/billing/revenuecat/webhooks').set('Authorization', `Bearer ${webhookToken}`)
      .send({ event: { id: 'a1-transfer', type: 'TRANSFER', event_timestamp_ms: observedAtMs - 1,
        transferred_from: [source], transferred_to: [destination] } }).expect(200);
    expect(response.body).toMatchObject({ status: 'ok', eventType: 'TRANSFER', reconciledUsers: 2 });
    expect(await readPlan(app, source)).toBe('BASIC');
    expect(await readPlan(app, destination)).toBe('PRO');
  });

  it('rejects extra-sets identifiers that collide with plans or add-ons', () => {
    expect(() => config({ REVENUECAT_EXTRA_SETS_ENTITLEMENT_ID: 'pro' })).toThrow(/plan entitlement/);
    expect(() => config({ REVENUECAT_EXTRA_SETS_ENTITLEMENT_ID: 'postdee_pro_monthly' })).toThrow(/product identifiers/);
    expect(() => config({ REVENUECAT_EXTRA_SETS_ENTITLEMENT_ID: 'postdee_extra_sets_1_monthly' })).toThrow(/product identifiers/);
    expect(() => config({ REVENUECAT_PRO_PRODUCT_ID: 'postdee_extra_sets_3_monthly:monthly' })).toThrow(/Extra account set product/);
    expect(() => config({ REVENUECAT_ADDON_PRODUCT_ID: 'postdee_extra_sets_4_monthly' })).toThrow(/Extra account set product/);
    expect(() => config({ REVENUECAT_STARTER_ENTITLEMENT_ID: 'postdee_extra_sets_5_monthly' })).toThrow(/Extra account set product/);
    expect(config().revenueCatExtraSetsEntitlementId).toBe('extra_account_sets');
    expect(config().socialExtraSetsEnabled).toBe(false);
  });
});
