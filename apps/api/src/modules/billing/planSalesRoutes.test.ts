// Plan sales limits on the member API (2026-12-04): planSales and
// businessPlanOffered on GET /billing/subscription, the purchase-readiness
// codes, and the SALES_CLOSED extra-sets reason. Installed builds keep
// today's answers while every plan is open.
import request from 'supertest';
import { afterEach, beforeEach, describe, expect, it, vi, type MockInstance } from 'vitest';

const monitoring = vi.hoisted(() => ({ reportMonitoringError: vi.fn() }));
vi.mock('../../monitoring/sentryMonitoring.js', async importOriginal => ({
  ...await importOriginal<typeof import('../../monitoring/sentryMonitoring.js')>(),
  reportMonitoringError: monitoring.reportMonitoringError
}));

import { createApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import type { TrialAccessStore } from '../admin/trialAccess.js';
import { defaultCapacitySettings, type PlanSalesMode, type SalesPlan } from '../capacity/capacitySettings.js';
import { createMemoryCapacitySettingsStore } from '../capacity/capacitySettingsStore.js';
import { createMemorySalesCountsReader, emptySalesPlanCounts, openPlanSales, type SalesPlanCounts } from '../capacity/planSales.js';
import { readExtraAccountSetEligibility } from './extraAccountSetRoutes.js';
import type { RevenueCatSubscriberClient } from './revenueCatSubscriberClient.js';

type SalesSetup = {
  env?: Record<string, string>;
  sales?: Partial<Record<SalesPlan, { mode: PlanSalesMode; cap: number | null }>>;
  extraSets?: 'OPEN' | 'CLOSED';
  paying?: Partial<SalesPlanCounts>;
  trialFor?: string;
  revenueCatSubscriberClient?: RevenueCatSubscriberClient;
  // Makes planSales.readForMember reject.
  failRead?: 'settings' | 'counts';
};
const businessOffered = { BILLING_BUSINESS_ENABLED: 'true', BILLING_PROVIDER: 'revenuecat', REVENUECAT_REST_API_V1_KEY: 'fixture-key-no-network' };
const trialEnv = { TRIAL_ACCESS_ENABLED: 'true', DATABASE_URL: 'postgresql://unused@127.0.0.1:55439/postdee_admin_fixture' };
const extraSetsEnv = { ...businessOffered, SOCIAL_MULTI_ACCOUNT_ENABLED: 'true', SOCIAL_EXTRA_SETS_ENABLED: 'true' };

const appWith = ({ env = {}, sales = {}, extraSets = 'OPEN', paying = {}, trialFor, revenueCatSubscriberClient, failRead }: SalesSetup = {}) => {
  const settings = structuredClone(defaultCapacitySettings);
  Object.assign(settings.sales, sales, { EXTRA_ACCOUNT_SETS: { mode: extraSets } });
  const trialAccessStore: TrialAccessStore | undefined = trialFor ? {
    find: async userId => userId === trialFor ? { userId, plan: 'PRO', startsAt: '2026-01-01T00:00:00.000Z',
      expiresAt: '2100-01-01T00:00:00.000Z', revokedAt: null, version: 1 } : null,
    mutate: async () => { throw new Error('not used'); },
    history: async () => []
  } : undefined;
  const store = createMemoryCapacitySettingsStore({ initial: { settings, version: 1, updatedBy: 'owner',
    updatedAt: new Date('2026-12-04T00:00:00.000Z') } });
  return createApp({
    config: readServerConfig({ ...env, ...(trialFor ? trialEnv : {}) }),
    capacitySettingsStore: failRead === 'settings'
      ? { ...store, read: async () => { throw new Error('capacity settings unavailable'); } } : store,
    salesCountsReader: failRead === 'counts'
      ? async () => { throw new Error('sales counts unavailable'); }
      : createMemorySalesCountsReader({ paying: { ...emptySalesPlanCounts(), ...paying }, trials: emptySalesPlanCounts() }),
    ...(trialAccessStore ? { trialAccessStore } : {}),
    ...(revenueCatSubscriberClient ? { revenueCatSubscriberClient } : {})
  });
};
const readiness = (app: ReturnType<typeof createApp>, body: Record<string, unknown>, userId = 'seller', plan?: string) => {
  const call = request(app).post('/billing/purchase-readiness').set('x-postdee-user-id', userId);
  return (plan ? call.set('x-postdee-subscription-plan', plan) : call).send(body);
};
const subscription = async (app: ReturnType<typeof createApp>, userId = 'seller', plan?: string) => {
  const call = request(app).get('/billing/subscription').set('x-postdee-user-id', userId);
  return (await (plan ? call.set('x-postdee-subscription-plan', plan) : call).expect(200)).body.subscription;
};

const open = { open: true, reason: null };
const closed = { open: false, reason: 'CLOSED' };
const full = { open: false, reason: 'FULL' };
const ready = { status: 'ok', purchaseReady: true, preparationProtocol: 1 };
const businessUnavailable = { status: 'error', code: 'BUSINESS_PLAN_UNAVAILABLE',
  message: 'The Business subscription is not available for new purchases yet.' };
const salesClosed = (plan: string | null) => ({ status: 'error', code: 'PLAN_SALES_CLOSED', plan, message: 'New sign-ups for this plan are paused.' });
const salesFull = (plan: string) => ({ status: 'error', code: 'PLAN_SALES_FULL', plan, message: 'This plan is full for now.' });

describe('plan sales: installed builds while every plan is open', () => {
  it('answers purchase readiness exactly as before', async () => {
    for (const app of [createApp(), appWith()]) {
      await readiness(app, {}).expect(200).expect(ready);
      await readiness(app, { purchaseConfirmationProtocol: 2 }).expect(200).expect(ready);
      await readiness(app, { purchaseConfirmationProtocol: 2, plan: 'BUSINESS' }).expect(409).expect(businessUnavailable);
    }
    for (const app of [createApp({ config: readServerConfig(businessOffered) }), appWith({ env: businessOffered })]) {
      await readiness(app, { purchaseConfirmationProtocol: 2, plan: 'BUSINESS' }).expect(200).expect({ ...ready, plan: 'BUSINESS' });
      await readiness(app, {}, 'pro-seller', 'PRO').expect(200).expect(ready);
    }
  });

  it('adds every product open and businessPlanOffered, keeping businessPlanAvailable as the environment gate', async () => {
    const off = await subscription(createApp());
    expect(off).toMatchObject({ businessPlanAvailable: false, businessPlanOffered: false, planSales: openPlanSales() });
    const on = await subscription(appWith({ env: businessOffered }));
    expect(on).toMatchObject({ businessPlanAvailable: true, businessPlanOffered: true, planSales: openPlanSales() });
    expect(Object.keys(on.planSales)).toEqual(['STARTER', 'PRO', 'BUSINESS', 'EXTRA_ACCOUNT_SETS']);
  });
});

describe('plan sales on the subscription answer', () => {
  const limited = { env: businessOffered, sales: { STARTER: { mode: 'CAPPED', cap: 50 }, PRO: { mode: 'CAPPED', cap: 10 },
    BUSINESS: { mode: 'CLOSED', cap: null } }, paying: { STARTER: 49, PRO: 10, BUSINESS: 3 } } satisfies SalesSetup;

  it('is worked out for the member who asks and never carries caps or counts', async () => {
    const app = appWith(limited);
    const basic = await subscription(app);
    expect(basic).toMatchObject({ planSales: { STARTER: open, PRO: full, BUSINESS: closed, EXTRA_ACCOUNT_SETS: open },
      businessPlanOffered: true, businessPlanAvailable: false });
    for (const entry of Object.values(basic.planSales)) expect(Object.keys(entry as object)).toEqual(['open', 'reason']);
    expect(JSON.stringify(basic)).not.toMatch(/"cap"|"paying"|"trials"/);
    expect(await subscription(app, 'pro-seller', 'PRO')).toMatchObject({ planSales: { STARTER: open, PRO: open, BUSINESS: closed },
      businessPlanAvailable: false });
    expect(await subscription(app, 'business-seller', 'BUSINESS')).toMatchObject({ planSales: openPlanSales(),
      businessPlanOffered: true, businessPlanAvailable: true });
  });

  it('treats a trial without a purchase as Basic', async () => {
    const app = appWith({ ...limited, env: { ...businessOffered, ...trialEnv }, trialFor: 'trial-seller' });
    expect(await subscription(app, 'trial-seller')).toMatchObject({ plan: 'PRO', purchasedPlan: 'BASIC',
      planSales: { STARTER: open, PRO: full, BUSINESS: closed } });
  });

  it('keeps Business unavailable while the environment gate is off, even when it is open for sale', async () => {
    expect(await subscription(appWith())).toMatchObject({ businessPlanOffered: false, businessPlanAvailable: false,
      planSales: { BUSINESS: open } });
  });
});

describe('purchase readiness for new builds (salesProtocol 1)', () => {
  const app = () => appWith({ env: businessOffered, sales: { STARTER: { mode: 'CLOSED', cap: null }, PRO: { mode: 'CAPPED', cap: 10 },
    BUSINESS: { mode: 'CAPPED', cap: 5 } }, paying: { PRO: 10, BUSINESS: 4 }, extraSets: 'CLOSED' });

  it('refuses a plan that is closed or full with its code and plan', async () => {
    const a = app();
    await readiness(a, { purchaseConfirmationProtocol: 2, salesProtocol: 1, plan: 'STARTER' }).expect(409).expect(salesClosed('STARTER'));
    await readiness(a, { purchaseConfirmationProtocol: 2, salesProtocol: 1, plan: 'PRO' }).expect(409).expect(salesFull('PRO'));
    await readiness(a, { purchaseConfirmationProtocol: 2, salesProtocol: 1, plan: 'EXTRA_ACCOUNT_SETS' }, 'pro-seller', 'PRO')
      .expect(409).expect(salesClosed('EXTRA_ACCOUNT_SETS'));
  });

  it('allows an open plan and echoes it', async () => {
    await readiness(app(), { purchaseConfirmationProtocol: 2, salesProtocol: 1, plan: 'BUSINESS' }).expect(200)
      .expect({ ...ready, plan: 'BUSINESS' });
    const openApp = appWith();
    for (const plan of ['STARTER', 'PRO', 'EXTRA_ACCOUNT_SETS']) {
      await readiness(openApp, { purchaseConfirmationProtocol: 2, salesProtocol: 1, plan }).expect(200).expect({ ...ready, plan });
    }
  });

  it('never blocks a member who already pays for the plan, and allows moving down', async () => {
    const a = app();
    await readiness(a, { purchaseConfirmationProtocol: 2, salesProtocol: 1, plan: 'PRO' }, 'pro-seller', 'PRO').expect(200)
      .expect({ ...ready, plan: 'PRO' });
    await readiness(a, { purchaseConfirmationProtocol: 2, salesProtocol: 1, plan: 'STARTER' }, 'pro-seller', 'PRO').expect(200);
    await readiness(a, { purchaseConfirmationProtocol: 2, salesProtocol: 1, plan: 'PRO' }, 'business-seller', 'BUSINESS').expect(200);
  });

  it('refuses moving up into a full plan', async () => {
    await readiness(app(), { purchaseConfirmationProtocol: 2, salesProtocol: 1, plan: 'PRO' }, 'starter-seller', 'STARTER')
      .expect(409).expect(salesFull('PRO'));
  });
});

describe('purchase readiness for installed builds while sales are limited', () => {
  it('refuses a free member without a plan only when neither Starter nor Pro is open', async () => {
    const both = appWith({ sales: { STARTER: { mode: 'CLOSED', cap: null }, PRO: { mode: 'CAPPED', cap: 1 } }, paying: { PRO: 1 } });
    await readiness(both, { purchaseConfirmationProtocol: 2 }).expect(409).expect(salesClosed(null));
    await readiness(both, {}).expect(409).expect(salesClosed(null));
    // A paying member is changing plan or period; installed builds cannot say which.
    await readiness(both, { purchaseConfirmationProtocol: 2 }, 'starter-seller', 'STARTER').expect(200).expect(ready);
    const one = appWith({ sales: { STARTER: { mode: 'CLOSED', cap: null } } });
    await readiness(one, { purchaseConfirmationProtocol: 2 }).expect(200).expect(ready);
  });

  it('answers BUSINESS_PLAN_UNAVAILABLE when Business is closed or full for the member', async () => {
    for (const setup of [{ sales: { BUSINESS: { mode: 'CLOSED', cap: null } } }, { sales: { BUSINESS: { mode: 'CAPPED', cap: 2 } }, paying: { BUSINESS: 2 } }] satisfies SalesSetup[]) {
      const app = appWith({ env: businessOffered, ...setup });
      await readiness(app, { purchaseConfirmationProtocol: 2, plan: 'BUSINESS' }).expect(409).expect(businessUnavailable);
      await readiness(app, { purchaseConfirmationProtocol: 2, plan: 'BUSINESS' }, 'pro-seller', 'PRO').expect(409).expect(businessUnavailable);
      // A Business member switching its billing period is never refused.
      await readiness(app, { purchaseConfirmationProtocol: 2, plan: 'BUSINESS' }, 'business-seller', 'BUSINESS').expect(200)
        .expect({ ...ready, plan: 'BUSINESS' });
    }
  });

  it('counts a member on a trial without a purchase as free', async () => {
    const app = appWith({ trialFor: 'trial-seller', sales: { STARTER: { mode: 'CLOSED', cap: null }, PRO: { mode: 'CLOSED', cap: null } } });
    await readiness(app, { purchaseConfirmationProtocol: 2 }, 'trial-seller').expect(409).expect(salesClosed(null));
  });
});

describe('purchase readiness validation and order', () => {
  it('refuses an unknown plan before preparing the member', async () => {
    const app = appWith();
    for (const plan of ['BASIC', 'pro', null, 3, '']) {
      await readiness(app, { purchaseConfirmationProtocol: 2, plan }).expect(400)
        .expect({ status: 'error', code: 'PURCHASE_PLAN_INVALID', message: 'Unknown plan.' });
    }
  });

  it('checks the Business environment gate first, then the trial confirmation, then sales', async () => {
    const closedAll = { STARTER: { mode: 'CLOSED', cap: null }, PRO: { mode: 'CLOSED', cap: null }, BUSINESS: { mode: 'CLOSED', cap: null } } as const;
    await readiness(appWith({ sales: closedAll }), { purchaseConfirmationProtocol: 2, salesProtocol: 1, plan: 'BUSINESS' })
      .expect(409).expect(businessUnavailable);
    const trial = appWith({ trialFor: 'trial-seller', sales: closedAll });
    await readiness(trial, { salesProtocol: 1, plan: 'PRO' }, 'trial-seller').expect(409)
      .expect(({ body }) => expect(body.code).toBe('PURCHASE_READINESS_UNSUPPORTED'));
    await readiness(trial, { purchaseConfirmationProtocol: 2, salesProtocol: 1, plan: 'PRO' }, 'trial-seller').expect(409)
      .expect(salesClosed('PRO'));
  });
});

describe('extra account sets sales switch', () => {
  it('orders SALES_CLOSED after the existing reasons and before AT_MAXIMUM', () => {
    const allowance = { included: 2, paid: 0 };
    const at = (input: Partial<Parameters<typeof readExtraAccountSetEligibility>[0]>) =>
      readExtraAccountSetEligibility({ enabled: true, plan: 'PRO', purchasedPlan: 'PRO', allowance, salesOpen: false, ...input });
    expect(at({ enabled: false }).ineligibleReason).toBe('DISABLED');
    expect(at({ plan: 'BASIC', purchasedPlan: 'BASIC' }).ineligibleReason).toBe('BASIC_PLAN');
    expect(at({ purchasedPlan: 'BASIC' }).ineligibleReason).toBe('TRIAL_ONLY');
    // A plan that cannot buy extra sets (Starter, 2026-12-09) says so before the sales switch.
    expect(at({ plan: 'STARTER', purchasedPlan: 'STARTER' }).ineligibleReason).toBe('PLAN_LIMIT');
    expect(at({})).toEqual({ eligible: false, ineligibleReason: 'SALES_CLOSED' });
    expect(at({ allowance: { included: 2, paid: 8 } }).ineligibleReason).toBe('SALES_CLOSED');
    expect(at({ salesOpen: true, allowance: { included: 2, paid: 8 } }).ineligibleReason).toBe('AT_MAXIMUM');
    expect(at({ salesOpen: true })).toEqual({ eligible: true, ineligibleReason: null });
    expect(readExtraAccountSetEligibility({ enabled: true, plan: 'PRO', purchasedPlan: 'PRO', allowance })).toEqual({ eligible: true, ineligibleReason: null });
  });

  it('closes extra sets on the extra-sets answer and the subscription answer', async () => {
    const app = appWith({ env: extraSetsEnv, extraSets: 'CLOSED' });
    const sets = await request(app).get('/billing/extra-account-sets').set('x-postdee-user-id', 'pro-seller')
      .set('x-postdee-subscription-plan', 'PRO').expect(200);
    expect(sets.body).toMatchObject({ enabled: true, eligible: false, ineligibleReason: 'SALES_CLOSED', products: [] });
    expect(await subscription(app, 'pro-seller', 'PRO')).toMatchObject({ extraAccountSetsAvailable: false,
      planSales: { EXTRA_ACCOUNT_SETS: closed } });
    expect((await request(app).get('/billing/extra-account-sets').set('x-postdee-user-id', 'free-seller').expect(200)).body.ineligibleReason)
      .toBe('BASIC_PLAN');
  });

  it('keeps extra sets on sale while they are open', async () => {
    const app = appWith({ env: extraSetsEnv });
    const sets = await request(app).get('/billing/extra-account-sets').set('x-postdee-user-id', 'pro-seller')
      .set('x-postdee-subscription-plan', 'PRO').expect(200);
    expect(sets.body).toMatchObject({ eligible: true, ineligibleReason: null });
    expect(sets.body.products.length).toBeGreaterThan(0);
    expect(await subscription(app, 'pro-seller', 'PRO')).toMatchObject({ extraAccountSetsAvailable: true });
  });
});

describe('store purchases are never refused by sales limits', () => {
  it('honours a Pro purchase webhook past a full cap', async () => {
    const token = 'plan-sales-webhook-token';
    const pro = { id: 'pro', productId: 'postdee_pro_monthly', isSandbox: false, store: 'PLAY_STORE', expiresAt: '2100-01-01T00:00:00.000Z' };
    const app = appWith({ env: { BILLING_PROVIDER: 'revenuecat', REVENUECAT_WEBHOOK_AUTH_TOKEN: token },
      sales: { PRO: { mode: 'CAPPED', cap: 1 } }, paying: { PRO: 5 },
      revenueCatSubscriberClient: { loadSubscriber: async () => ({ observedAtMs: 300, activeEntitlements: [pro] }) } });
    expect((await subscription(app, 'late-seller')).planSales.PRO).toEqual(full);
    await request(app).post('/billing/revenuecat/webhooks').set('Authorization', `Bearer ${token}`)
      .send({ event: { id: 'plan-sales-initial', type: 'INITIAL_PURCHASE', app_user_id: 'late-seller', event_timestamp_ms: 200,
        environment: 'PRODUCTION', store: 'PLAY_STORE', product_id: pro.productId, entitlement_ids: ['pro'],
        expiration_at_ms: Date.parse(pro.expiresAt) } })
      .expect(200);
    expect(await subscription(app, 'late-seller')).toMatchObject({ plan: 'PRO', planSales: { PRO: open } });
  });
});

describe('plan sales fail open for members when they cannot be read', () => {
  const failMessage = 'Plan sales could not be read; every plan counts as open';
  let consoleError: MockInstance<typeof console.error>;
  beforeEach(() => {
    monitoring.reportMonitoringError.mockClear();
    consoleError = vi.spyOn(console, 'error').mockImplementation(() => undefined);
  });
  afterEach(() => consoleError.mockRestore());
  const failures = () => consoleError.mock.calls.filter(([message]) => message === failMessage);
  const capped = { STARTER: { mode: 'CAPPED', cap: 1 }, PRO: { mode: 'CLOSED', cap: null } } as const;

  it('answers the subscription with every product open and businessPlanAvailable as the environment gate', async () => {
    for (const setup of [{ failRead: 'settings' }, { failRead: 'counts', sales: capped }] satisfies SalesSetup[]) {
      expect(await subscription(appWith(setup))).toMatchObject({ planSales: openPlanSales(),
        businessPlanOffered: false, businessPlanAvailable: false });
      expect(await subscription(appWith({ ...setup, env: businessOffered }))).toMatchObject({ planSales: openPlanSales(),
        businessPlanOffered: true, businessPlanAvailable: true });
    }
    expect(monitoring.reportMonitoringError).toHaveBeenCalledWith(expect.any(Error), { operation: 'billing.planSales.subscription' });
  });

  it('lets purchase readiness through for installed and new builds', async () => {
    for (const setup of [{ failRead: 'settings' }, { failRead: 'counts', sales: capped }] satisfies SalesSetup[]) {
      const app = appWith(setup);
      await readiness(app, { purchaseConfirmationProtocol: 2 }).expect(200).expect(ready);
      await readiness(app, { purchaseConfirmationProtocol: 2, salesProtocol: 1, plan: 'PRO' }).expect(200)
        .expect({ ...ready, plan: 'PRO' });
    }
    expect(monitoring.reportMonitoringError).toHaveBeenCalledWith(expect.any(Error), { operation: 'billing.planSales.readiness' });
  });

  it('keeps extra sets on sale', async () => {
    const app = appWith({ env: extraSetsEnv, extraSets: 'CLOSED', failRead: 'settings' });
    const sets = await request(app).get('/billing/extra-account-sets').set('x-postdee-user-id', 'pro-seller')
      .set('x-postdee-subscription-plan', 'PRO').expect(200);
    expect(sets.body).toMatchObject({ eligible: true, ineligibleReason: null });
    expect(await subscription(app, 'pro-seller', 'PRO')).toMatchObject({ extraAccountSetsAvailable: true,
      planSales: openPlanSales() });
    expect(monitoring.reportMonitoringError).toHaveBeenCalledWith(expect.any(Error), { operation: 'billing.planSales.extraSets' });
  });

  it('logs a short line with the operation and no member data', async () => {
    const app = appWith({ failRead: 'settings' });
    await subscription(app, 'private-seller-id');
    await readiness(app, { purchaseConfirmationProtocol: 2 }, 'private-seller-id').expect(200);
    expect(failures().map(([, detail]) => detail)).toEqual([
      { operation: 'billing.planSales.subscription' }, { operation: 'billing.planSales.readiness' }]);
    expect(JSON.stringify(failures())).not.toContain('private-seller-id');
  });
});
