import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import { createOwnerMutationLock } from '../account/ownerMutationLock.js';
import { createSubscriptionStore } from '../subscriptions/subscriptionStore.js';
import { createUserStore } from '../users/userStore.js';
import type { RevenueCatActiveEntitlement, RevenueCatSubscriberSnapshot } from './revenueCatSubscriberClient.js';
import { registerRevenueCatWebhookRoutes } from './revenueCatWebhookRoutes.js';
import { createInMemoryUploadSessionStore } from '../uploads/uploadSessionStore.js';

const revenueCatToken = 'revenuecat-webhook-token';

const createRevenueCatApp = () =>
  createApp({
    config: readServerConfig({
      BILLING_PROVIDER: 'revenuecat',
      REVENUECAT_WEBHOOK_AUTH_TOKEN: revenueCatToken,
      REVENUECAT_STARTER_ENTITLEMENT_ID: 'starter',
      REVENUECAT_PRO_ENTITLEMENT_ID: 'pro',
      REVENUECAT_STARTER_PRODUCT_ID: 'postdee_starter_monthly',
      REVENUECAT_PRO_PRODUCT_ID: 'postdee_pro_monthly'
    })
  });

const postRevenueCatWebhookRaw = (app: ReturnType<typeof createRevenueCatApp>, body: string | object | undefined) =>
  request(app)
    .post('/billing/revenuecat/webhooks')
    .set('Authorization', `Bearer ${revenueCatToken}`)
    .send(body);

let revenueCatEventSequence = 0;

const postRevenueCatWebhook = (app: ReturnType<typeof createRevenueCatApp>, body: string | object | undefined) => {
  if (
    typeof body !== 'object' ||
    body === null ||
    !('event' in body) ||
    typeof body.event !== 'object' ||
    body.event === null
  ) {
    return postRevenueCatWebhookRaw(app, body);
  }

  revenueCatEventSequence += 1;
  return postRevenueCatWebhookRaw(app, {
    ...body,
    event: {
      id: `test-revenuecat-event-${revenueCatEventSequence}`,
      event_timestamp_ms: 1_784_044_800_000 + revenueCatEventSequence,
      environment: 'PRODUCTION',
      store: 'PLAY_STORE',
      ...body.event
    }
  });
};

const createKnownUser = (app: ReturnType<typeof createRevenueCatApp>, userId: string) =>
  request(app)
    .get('/billing/subscription')
    .set('x-postdee-user-id', userId)
    .expect(200);

describe('RevenueCat webhooks', () => {
  it('settles an authenticated receipt while new checkout is disabled', async () => {
    const { createInMemoryMonthlyAddonStore } = await import('./monthlyAddonStore.js');
    const store = createInMemoryMonthlyAddonStore();
    const app = createApp({ config: readServerConfig({ BILLING_PROVIDER: 'revenuecat', BILLING_ADDONS_ENABLED: 'false',
      REVENUECAT_WEBHOOK_AUTH_TOKEN: revenueCatToken, REVENUECAT_ADDON_ENVIRONMENT: 'SANDBOX' }), monthlyAddonStore: store });
    await createKnownUser(app, 'checkout-disabled-owner');
    await postRevenueCatWebhook(app, { event: { type: 'NON_RENEWING_PURCHASE', app_user_id: 'checkout-disabled-owner',
      product_id: 'postdee_post100_caption50', store: 'PLAY_STORE', environment: 'SANDBOX',
      transaction_id: 'disabled-checkout-receipt', purchased_at_ms: new Date('2026-10-21T00:00:00.000Z').getTime() } }).expect(200);
    expect(await store.readCredits({ userId: 'checkout-disabled-owner', now: '2027-01-01T00:00:00.000Z' })).toEqual({ postUnits: 100, aiCaptions: 50 });
  });
  it('grants a nonexpiring App Store add-on and records its refund without upgrading the plan', async () => {
    const { createInMemoryMonthlyAddonStore } = await import('./monthlyAddonStore.js');
    const store = createInMemoryMonthlyAddonStore();
    const app = createApp({ config: readServerConfig({ BILLING_PROVIDER: 'revenuecat', BILLING_ADDONS_ENABLED: 'true',
      REVENUECAT_WEBHOOK_AUTH_TOKEN: revenueCatToken, REVENUECAT_ADDON_ENVIRONMENT: 'SANDBOX' }), monthlyAddonStore: store });
    await createKnownUser(app, 'apple-addon-owner');
    const event = { app_user_id: 'apple-addon-owner', product_id: 'postdee_post100_caption50', store: 'APP_STORE',
      environment: 'SANDBOX', transaction_id: 'apple-addon-txn', purchased_at_ms: new Date('2026-10-21T00:00:00.000Z').getTime() };
    await postRevenueCatWebhook(app, { event: { ...event, type: 'NON_RENEWING_PURCHASE' } }).expect(200);
    expect(await store.readCredits({ userId: 'apple-addon-owner', now: '2028-10-21T00:00:00.000Z' })).toEqual({ postUnits: 100, aiCaptions: 50 });
    expect((await request(app).get('/billing/subscription').set('x-postdee-user-id', 'apple-addon-owner')).body.subscription.plan).toBe('BASIC');
    await postRevenueCatWebhook(app, { event: { ...event, type: 'CANCELLATION' } }).expect(200);
    expect(await store.findPurchaseConfirmation({ userId: 'apple-addon-owner', productId: event.product_id,
      transactionId: event.transaction_id, environment: event.environment })).toMatchObject({ revoked: true });
  });
  it('credits add-on transactions once and preserves a refund-before-purchase tombstone without changing the plan', async () => {
    const { createInMemoryMonthlyAddonStore } = await import('./monthlyAddonStore.js');
    const store = createInMemoryMonthlyAddonStore();
    const app = createApp({ config: readServerConfig({ BILLING_PROVIDER: 'revenuecat', BILLING_ADDONS_ENABLED: 'true',
      REVENUECAT_WEBHOOK_AUTH_TOKEN: revenueCatToken, REVENUECAT_REST_API_V1_KEY: 'fixture', REVENUECAT_ADDON_ENVIRONMENT: 'SANDBOX' }), monthlyAddonStore: store });
    await createKnownUser(app, 'addon-owner');
    const event = { app_user_id: 'addon-owner', product_id: 'postdee_post100_caption50', environment: 'SANDBOX',
      store: 'PLAY_STORE', transaction_id: 'addon-store-txn', purchased_at_ms: new Date('2026-10-21T00:00:00.000Z').getTime() };
    await postRevenueCatWebhook(app, { event: { ...event, type: 'CANCELLATION' } }).expect(200);
    await postRevenueCatWebhook(app, { event: { ...event, type: 'NON_RENEWING_PURCHASE' } }).expect(200);
    await postRevenueCatWebhook(app, { event: { ...event, transaction_id: 'addon-two', type: 'NON_RENEWING_PURCHASE' } }).expect(200);
    await postRevenueCatWebhook(app, { event: { ...event, transaction_id: 'addon-two', type: 'NON_RENEWING_PURCHASE' } }).expect(200);
    expect(await store.readCredits({ userId: 'addon-owner', now: '2026-10-21T00:00:00.000Z' })).toEqual({ postUnits: 100, aiCaptions: 50 });
    expect((await request(app).get('/billing/subscription').set('x-postdee-user-id', 'addon-owner')).body.subscription.plan).toBe('BASIC');
  });
  it('rejects malformed add-on proof and ignores another store environment', async () => {
    const { createInMemoryMonthlyAddonStore } = await import('./monthlyAddonStore.js');
    const store = createInMemoryMonthlyAddonStore();
    const app = createApp({ config: readServerConfig({ BILLING_PROVIDER: 'revenuecat', BILLING_ADDONS_ENABLED: 'true',
      REVENUECAT_WEBHOOK_AUTH_TOKEN: revenueCatToken, REVENUECAT_ADDON_ENVIRONMENT: 'PRODUCTION' }), monthlyAddonStore: store });
    await createKnownUser(app, 'addon-owner');
    const event = { type: 'NON_RENEWING_PURCHASE', app_user_id: 'addon-owner', product_id: 'postdee_post100_caption50',
      store: 'PLAY_STORE', environment: 'PRODUCTION', transaction_id: 'proof', purchased_at_ms: 100 };
    await postRevenueCatWebhook(app, { event: { ...event, transaction_id: undefined } }).expect(400);
    await postRevenueCatWebhook(app, { event: { ...event, environment: 'SANDBOX' } }).expect(202);
  });
  it('acknowledges a final-write tombstone even when the process coordinator still sees an active owner', async () => {
    const app = express();
    const router = express.Router();
    const owners = createInMemoryUploadSessionStore();
    const userStore = createUserStore();
    await userStore.ensure({ id: 'owner-remote-deleted', provider: 'firebase' });
    const subscriptionStore = createSubscriptionStore({ runWithActiveOwner: owners.runWithActiveOwner });
    await owners.beginOwnerDeletion('owner-remote-deleted');
    app.use(express.json());
    registerRevenueCatWebhookRoutes({ router, userStore, subscriptionStore,
      config: readServerConfig({ BILLING_PROVIDER: 'revenuecat', REVENUECAT_WEBHOOK_AUTH_TOKEN: revenueCatToken }) });
    app.use(router);
    await request(app).post('/billing/revenuecat/webhooks').set('Authorization', `Bearer ${revenueCatToken}`)
      .send({ event: { id: 'event-remote-deleted', event_timestamp_ms: 1, type: 'RENEWAL',
        app_user_id: 'owner-remote-deleted', entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly',
        environment: 'PRODUCTION', store: 'PLAY_STORE' } })
      .expect(202).expect(({ body }) => { expect(body.code).toBe('REVENUECAT_USER_NOT_FOUND'); });
    await expect(subscriptionStore.getPlan({ id: 'owner-remote-deleted', provider: 'firebase' })).resolves.toBe('BASIC');
  });

  it('acknowledges an actionable event without mutating after account deletion seals the owner', async () => {
    const app = express();
    const router = express.Router();
    const userStore = createUserStore();
    const subscriptionStore = createSubscriptionStore();
    const ownerMutationLock = createOwnerMutationLock();
    const userId = 'seller-revenuecat-deleting-race';
    await userStore.ensure({ id: userId, provider: 'firebase' });
    ownerMutationLock.markDeleting(userId);
    app.use(express.json());
    registerRevenueCatWebhookRoutes({
      router,
      config: readServerConfig({
        BILLING_PROVIDER: 'revenuecat',
        REVENUECAT_WEBHOOK_AUTH_TOKEN: revenueCatToken,
        REVENUECAT_STARTER_ENTITLEMENT_ID: 'starter',
        REVENUECAT_PRO_ENTITLEMENT_ID: 'pro',
        REVENUECAT_STARTER_PRODUCT_ID: 'postdee_starter_monthly',
        REVENUECAT_PRO_PRODUCT_ID: 'postdee_pro_monthly'
      }),
      userStore,
      subscriptionStore,
      ownerMutationLock
    });
    app.use(router);

    await postRevenueCatWebhook(app as ReturnType<typeof createRevenueCatApp>, {
      event: {
        type: 'RENEWAL',
        app_user_id: userId,
        entitlement_ids: ['pro'],
        product_id: 'postdee_pro_monthly'
      }
    })
      .expect(202)
      .expect(({ body }) => {
        expect(body).toMatchObject({
          status: 'ok',
          ignored: true,
          code: 'REVENUECAT_USER_NOT_FOUND'
        });
      });
    await expect(
      subscriptionStore.getPlan({ id: userId, provider: 'firebase' })
    ).resolves.toBe('BASIC');
  });

  it('rejects webhook requests without the configured bearer token', async () => {
    const app = createRevenueCatApp();

    const response = await request(app)
      .post('/billing/revenuecat/webhooks')
      .send({
        event: {
          type: 'INITIAL_PURCHASE',
          app_user_id: 'seller-revenuecat-auth',
          entitlement_ids: ['pro'],
          product_id: 'postdee_pro_monthly'
        }
      })
      .expect(401);

    expect(response.body).toMatchObject({
      status: 'error',
      code: 'REVENUECAT_WEBHOOK_UNAUTHORIZED'
    });
  });

  it('activates Starter for a RevenueCat Starter entitlement event', async () => {
    const app = createRevenueCatApp();
    await createKnownUser(app, 'seller-revenuecat-starter');

    const activationResponse = await postRevenueCatWebhook(app, {
      event: {
        type: 'INITIAL_PURCHASE',
        app_user_id: 'seller-revenuecat-starter',
        entitlement_ids: ['starter'],
        product_id: 'postdee_starter_monthly',
        expiration_at_ms: 4102444800000
      }
    }).expect(200);

    expect(activationResponse.body.subscription).toMatchObject({
      userId: 'seller-revenuecat-starter',
      plan: 'STARTER',
      status: 'ACTIVE',
      billingSubscriptionId: 'revenuecat:seller-revenuecat-starter'
    });

    const subscriptionResponse = await request(app)
      .get('/billing/subscription')
      .set('x-postdee-user-id', 'seller-revenuecat-starter')
      .expect(200);

    expect(subscriptionResponse.body.subscription).toMatchObject({
      userId: 'seller-revenuecat-starter',
      plan: 'STARTER',
      status: 'ACTIVE',
      canSchedule: true,
      canUseAiCaptions: true,
      canUseAnalytics: false
    });
  });

  it('activates Pro for a RevenueCat Pro product event', async () => {
    const app = createRevenueCatApp();
    await createKnownUser(app, 'seller-revenuecat-pro');

    const activationResponse = await postRevenueCatWebhook(app, {
      event: {
        type: 'RENEWAL',
        app_user_id: 'seller-revenuecat-pro',
        entitlement_ids: ['pro'],
        product_id: 'postdee_pro_monthly',
        expiration_at_ms: 4102444800000
      }
    }).expect(200);

    expect(activationResponse.body.subscription).toMatchObject({
      userId: 'seller-revenuecat-pro',
      plan: 'PRO',
      status: 'ACTIVE',
      currentPeriodEnd: '2100-01-01T00:00:00.000Z'
    });
  });

  it('clears a stale period end for lifetime RevenueCat access', async () => {
    const app = createRevenueCatApp();
    await createKnownUser(app, 'seller-revenuecat-lifetime');

    await postRevenueCatWebhook(app, {
      event: {
        type: 'INITIAL_PURCHASE',
        app_user_id: 'seller-revenuecat-lifetime',
        entitlement_ids: ['pro'],
        product_id: 'postdee_pro_monthly',
        expiration_at_ms: 1
      }
    }).expect(200);

    const lifetimeResponse = await postRevenueCatWebhook(app, {
      event: {
        type: 'NON_RENEWING_PURCHASE',
        app_user_id: 'seller-revenuecat-lifetime',
        entitlement_ids: ['pro'],
        product_id: 'postdee_pro_monthly',
        expiration_at_ms: null
      }
    }).expect(200);

    expect(lifetimeResponse.body.subscription.currentPeriodEnd).toBeUndefined();
    const subscriptionResponse = await request(app)
      .get('/billing/subscription')
      .set('x-postdee-user-id', 'seller-revenuecat-lifetime')
      .expect(200);
    expect(subscriptionResponse.body.subscription.plan).toBe('PRO');
  });

  it('marks an existing RevenueCat subscription as canceled after expiration', async () => {
    const app = createRevenueCatApp();
    await createKnownUser(app, 'seller-revenuecat-expired');

    await postRevenueCatWebhook(app, {
      event: {
        type: 'INITIAL_PURCHASE',
        app_user_id: 'seller-revenuecat-expired',
        entitlement_ids: ['pro'],
        product_id: 'postdee_pro_monthly'
      }
    }).expect(200);

    const expirationResponse = await postRevenueCatWebhook(app, {
      event: {
        type: 'EXPIRATION',
        app_user_id: 'seller-revenuecat-expired',
        entitlement_ids: ['pro'],
        product_id: 'postdee_pro_monthly'
      }
    }).expect(200);

    expect(expirationResponse.body.subscription).toMatchObject({
      userId: 'seller-revenuecat-expired',
      plan: 'PRO',
      status: 'CANCELED'
    });

    const subscriptionResponse = await request(app)
      .get('/billing/subscription')
      .set('x-postdee-user-id', 'seller-revenuecat-expired')
      .expect(200);

    expect(subscriptionResponse.body.subscription).toMatchObject({
      userId: 'seller-revenuecat-expired',
      plan: 'BASIC',
      status: 'INACTIVE'
    });
  });

  it('ignores an older expiration that arrives after a newer renewal', async () => {
    const app = createRevenueCatApp();
    const userId = 'seller-revenuecat-out-of-order';
    await createKnownUser(app, userId);

    await postRevenueCatWebhook(app, {
      event: {
        id: 'event-renewal-newer',
        type: 'RENEWAL',
        app_user_id: userId,
        entitlement_ids: ['pro'],
        product_id: 'postdee_pro_monthly',
        event_timestamp_ms: 1_784_044_800_000,
        expiration_at_ms: 4_102_444_800_000
      }
    }).expect(200);

    const staleResponse = await postRevenueCatWebhook(app, {
      event: {
        id: 'event-expiration-older',
        type: 'EXPIRATION',
        app_user_id: userId,
        entitlement_ids: ['pro'],
        product_id: 'postdee_pro_monthly',
        event_timestamp_ms: 1_784_044_799_000
      }
    }).expect(200);

    expect(staleResponse.body).toMatchObject({
      status: 'ok',
      ignored: true,
      eventType: 'EXPIRATION'
    });
    const subscriptionResponse = await request(app)
      .get('/billing/subscription')
      .set('x-postdee-user-id', userId)
      .expect(200);
    expect(subscriptionResponse.body.subscription).toMatchObject({
      plan: 'PRO',
      status: 'ACTIVE'
    });
  });

  it('idempotently ignores a repeated RevenueCat event', async () => {
    const app = createRevenueCatApp();
    const userId = 'seller-revenuecat-duplicate';
    await createKnownUser(app, userId);
    const event = {
      id: 'event-renewal-duplicate',
      type: 'RENEWAL',
      app_user_id: userId,
      entitlement_ids: ['pro'],
      product_id: 'postdee_pro_monthly',
      event_timestamp_ms: 1_784_044_800_000
    };

    await postRevenueCatWebhook(app, { event }).expect(200);
    const duplicateResponse = await postRevenueCatWebhook(app, { event }).expect(200);

    expect(duplicateResponse.body).toMatchObject({
      status: 'ok',
      ignored: true,
      eventType: 'RENEWAL'
    });
  });

  it('does not revoke entitlements for non-expiring RevenueCat lifecycle events', async () => {
    const app = createRevenueCatApp();

    for (const eventType of ['CANCELLATION', 'SUBSCRIPTION_PAUSED', 'BILLING_ISSUE']) {
      const userId = `seller-revenuecat-${eventType.toLowerCase().replace(/_/g, '-')}`;
      await createKnownUser(app, userId);

      await postRevenueCatWebhook(app, {
        event: {
          type: 'INITIAL_PURCHASE',
          app_user_id: userId,
          entitlement_ids: ['pro'],
          product_id: 'postdee_pro_monthly'
        }
      }).expect(200);

      const lifecycleResponse = await postRevenueCatWebhook(app, {
        event: {
          type: eventType,
          app_user_id: userId,
          entitlement_ids: ['pro'],
          product_id: 'postdee_pro_monthly'
        }
      }).expect(202);

      expect(lifecycleResponse.body).toMatchObject({
        status: 'ok',
        ignored: true,
        code: 'REVENUECAT_EVENT_NOT_ACTIONABLE'
      });

      const subscriptionResponse = await request(app)
        .get('/billing/subscription')
        .set('x-postdee-user-id', userId)
        .expect(200);

      expect(subscriptionResponse.body.subscription).toMatchObject({
        userId,
        plan: 'PRO',
        status: 'ACTIVE'
      });
    }
  });

  it('acknowledges unsupported RevenueCat products without changing entitlements', async () => {
    const app = createRevenueCatApp();

    const response = await postRevenueCatWebhook(app, {
      event: {
        type: 'INITIAL_PURCHASE',
        app_user_id: 'seller-revenuecat-unknown',
        entitlement_ids: ['unknown'],
        product_id: 'unknown_product'
      }
    }).expect(202);

    expect(response.body).toMatchObject({
      status: 'ok',
      ignored: true,
      code: 'REVENUECAT_PRODUCT_NOT_MAPPED'
    });
  });

  it('ignores active events for users that do not exist instead of recreating them', async () => {
    const app = createRevenueCatApp();

    const response = await postRevenueCatWebhook(app, {
      event: {
        type: 'RENEWAL',
        app_user_id: 'seller-revenuecat-deleted',
        entitlement_ids: ['pro'],
        product_id: 'postdee_pro_monthly'
      }
    }).expect(202);

    expect(response.body).toMatchObject({
      status: 'ok',
      ignored: true,
      code: 'REVENUECAT_USER_NOT_FOUND'
    });
  });

  it('does not recreate a user from a late active event after account deletion', async () => {
    const app = createRevenueCatApp();
    const userId = 'seller-revenuecat-deleted-late-event';
    await createKnownUser(app, userId);
    await request(app).delete('/account').set('x-postdee-user-id', userId).expect(200);

    const response = await postRevenueCatWebhook(app, {
      event: {
        type: 'RENEWAL',
        app_user_id: userId,
        entitlement_ids: ['pro'],
        product_id: 'postdee_pro_monthly'
      }
    }).expect(202);

    expect(response.body).toMatchObject({
      status: 'ok',
      ignored: true,
      code: 'REVENUECAT_USER_NOT_FOUND'
    });
  });

  // A store subscription outlives the PostDee account. Once its deletion
  // evidence is pruned, a late EXPIRATION must not reach the subscription
  // store, whose owner transaction would write a new marker for the UID.
  it('ignores an expiration for a user that does not exist without touching the subscription store', async () => {
    const app = express();
    const router = express.Router();
    const userStore = createUserStore();
    const baseStore = createSubscriptionStore();
    let storeCalls = 0;
    const subscriptionStore = {
      ...baseStore,
      applyRevenueCatEvent: (input: Parameters<typeof baseStore.applyRevenueCatEvent>[0]) => {
        storeCalls += 1;
        return baseStore.applyRevenueCatEvent(input);
      }
    };
    app.use(express.json());
    registerRevenueCatWebhookRoutes({
      router,
      config: readServerConfig({
        BILLING_PROVIDER: 'revenuecat',
        REVENUECAT_WEBHOOK_AUTH_TOKEN: revenueCatToken,
        REVENUECAT_STARTER_ENTITLEMENT_ID: 'starter',
        REVENUECAT_PRO_ENTITLEMENT_ID: 'pro',
        REVENUECAT_STARTER_PRODUCT_ID: 'postdee_starter_monthly',
        REVENUECAT_PRO_PRODUCT_ID: 'postdee_pro_monthly'
      }),
      userStore,
      subscriptionStore,
      ownerMutationLock: createOwnerMutationLock()
    });
    app.use(router);

    await postRevenueCatWebhook(app as ReturnType<typeof createRevenueCatApp>, {
      event: {
        type: 'EXPIRATION',
        app_user_id: 'seller-revenuecat-pruned-expiration',
        entitlement_ids: ['pro'],
        product_id: 'postdee_pro_monthly'
      }
    })
      .expect(202)
      .expect(({ body }) => {
        expect(body).toMatchObject({ status: 'ok', ignored: true, code: 'REVENUECAT_USER_NOT_FOUND' });
      });
    expect(storeCalls).toBe(0);
  });

  it('still applies an expiration for an existing user', async () => {
    const app = createRevenueCatApp();
    const userId = 'seller-revenuecat-existing-expiration';
    await createKnownUser(app, userId);

    await postRevenueCatWebhook(app, {
      event: {
        type: 'INITIAL_PURCHASE',
        app_user_id: userId,
        entitlement_ids: ['pro'],
        product_id: 'postdee_pro_monthly'
      }
    }).expect(200);
    const response = await postRevenueCatWebhook(app, {
      event: {
        type: 'EXPIRATION',
        app_user_id: userId,
        entitlement_ids: ['pro'],
        product_id: 'postdee_pro_monthly'
      }
    }).expect(200);

    expect(response.body).toMatchObject({ status: 'ok', ignored: false, eventType: 'EXPIRATION' });
  });

  it('rejects actionable RevenueCat events without valid ordering metadata', async () => {
    const app = createRevenueCatApp();

    await postRevenueCatWebhookRaw(app, {
      event: {
        id: 'event-missing-timestamp',
        type: 'RENEWAL',
        app_user_id: 'seller-revenuecat-missing-timestamp',
        entitlement_ids: ['pro'],
        product_id: 'postdee_pro_monthly'
      }
    })
      .expect(400)
      .expect(({ body }) => {
        expect(body.code).toBe('REVENUECAT_WEBHOOK_INVALID');
      });
  });

  it('rejects malformed RevenueCat webhook payloads', async () => {
    const app = createRevenueCatApp();

    const response = await postRevenueCatWebhook(app, {}).expect(400);

    expect(response.body).toMatchObject({
      status: 'error',
      code: 'REVENUECAT_WEBHOOK_INVALID'
    });
  });
});

const freshObservedAtMs = 1_784_045_000_000;
const staleObservedAtMs = 1_784_044_000_000;
const yearlyExpiresAt = '2099-11-14T00:00:00.000Z';
const entitlement = (id: string, productId: string): RevenueCatActiveEntitlement => ({
  id, productId, isSandbox: false, store: 'PLAY_STORE', expiresAt: yearlyExpiresAt
});
const createSnapshotApp = (snapshot: () => RevenueCatSubscriberSnapshot) => {
  const loadSubscriber = vi.fn(async () => snapshot());
  const app = createApp({
    config: readServerConfig({ BILLING_PROVIDER: 'revenuecat', REVENUECAT_WEBHOOK_AUTH_TOKEN: revenueCatToken }),
    revenueCatSubscriberClient: { loadSubscriber }
  });
  return { app: app as ReturnType<typeof createRevenueCatApp>, loadSubscriber };
};
const readSubscription = async (app: ReturnType<typeof createRevenueCatApp>, userId: string) =>
  (await request(app).get('/billing/subscription').set('x-postdee-user-id', userId).expect(200)).body.subscription;

describe('RevenueCat yearly subscriptions', () => {
  it.each([
    ['INITIAL_PURCHASE', 'postdee_pro_yearly'],
    ['RENEWAL', 'postdee_pro_yearly'],
    ['INITIAL_PURCHASE', 'postdee_pro_yearly:yearly'],
    ['RENEWAL', 'postdee_pro_yearly:yearly']
  ])('activates Pro for a %s of %s', async (type, productId) => {
    const app = createRevenueCatApp();
    const userId = `seller-yearly-pro-${type}-${productId}`;
    await createKnownUser(app, userId);

    const response = await postRevenueCatWebhook(app, { event: {
      type, app_user_id: userId, entitlement_ids: ['pro'], product_id: productId,
      expiration_at_ms: Date.parse(yearlyExpiresAt)
    } }).expect(200);

    expect(response.body.subscription).toMatchObject({ plan: 'PRO', status: 'ACTIVE', currentPeriodEnd: yearlyExpiresAt });
    expect((await readSubscription(app, userId)).plan).toBe('PRO');
  });

  it('lets the yearly product id win over a Business entitlement listed on the same event', async () => {
    const app = createRevenueCatApp();
    const userId = 'seller-yearly-product-wins';
    await createKnownUser(app, userId);

    const response = await postRevenueCatWebhook(app, { event: {
      type: 'INITIAL_PURCHASE', app_user_id: userId, entitlement_ids: ['business', 'pro'],
      product_id: 'postdee_pro_yearly:yearly', expiration_at_ms: Date.parse(yearlyExpiresAt)
    } }).expect(200);

    expect(response.body.subscription.plan).toBe('PRO');
  });

  it.each([
    ['postdee_starter_yearly', 'STARTER'],
    ['postdee_starter_yearly:yearly', 'STARTER'],
    ['postdee_business_yearly', 'BUSINESS'],
    ['postdee_business_yearly:yearly', 'BUSINESS']
  ])('maps %s to %s', async (productId, plan) => {
    const app = createRevenueCatApp();
    const userId = `seller-yearly-${productId}`;
    await createKnownUser(app, userId);

    const response = await postRevenueCatWebhook(app, { event: {
      type: 'INITIAL_PURCHASE', app_user_id: userId, entitlement_ids: [], product_id: productId,
      expiration_at_ms: Date.parse(yearlyExpiresAt)
    } }).expect(200);

    expect(response.body.subscription.plan).toBe(plan);
  });

  it('keeps the monthly allowance and the UTC month reset for a yearly member', async () => {
    const app = createApp({
      config: readServerConfig({ BILLING_PROVIDER: 'revenuecat', REVENUECAT_WEBHOOK_AUTH_TOKEN: revenueCatToken }),
      now: () => new Date('2026-11-14T08:00:00.000Z')
    }) as ReturnType<typeof createRevenueCatApp>;
    const userId = 'seller-yearly-monthly-allowance';
    await createKnownUser(app, userId);
    await postRevenueCatWebhook(app, { event: {
      type: 'INITIAL_PURCHASE', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_yearly',
      expiration_at_ms: Date.parse(yearlyExpiresAt)
    } }).expect(200);

    expect(await readSubscription(app, userId)).toMatchObject({
      plan: 'PRO', monthlyPostLimit: 250, monthlyAiCaptionLimit: 120,
      monthlyQuotaResetsAt: '2026-12-01T00:00:00.000Z'
    });
  });

  describe('with a subscriber lookup', () => {
    it('keeps Pro active from the yearly product when the replaced monthly product expires', async () => {
      const { app, loadSubscriber } = createSnapshotApp(() => ({
        observedAtMs: freshObservedAtMs, activeEntitlements: [entitlement('pro', 'postdee_pro_yearly')]
      }));
      const userId = 'seller-monthly-to-yearly-expiration';
      await createKnownUser(app, userId);
      await postRevenueCatWebhook(app, { event: {
        type: 'INITIAL_PURCHASE', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly',
        expiration_at_ms: Date.parse('2026-12-14T00:00:00.000Z')
      } }).expect(200);
      expect(loadSubscriber).not.toHaveBeenCalled();

      const response = await postRevenueCatWebhook(app, { event: {
        type: 'EXPIRATION', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly'
      } }).expect(200);

      expect(loadSubscriber).toHaveBeenCalledWith(userId);
      expect(response.body).toMatchObject({ status: 'ok', ignored: false, eventType: 'EXPIRATION',
        subscription: { plan: 'PRO', status: 'ACTIVE', currentPeriodEnd: yearlyExpiresAt } });
      expect(await readSubscription(app, userId)).toMatchObject({ plan: 'PRO', status: 'ACTIVE' });
    });

    it('cancels on expiration when no paid entitlement remains', async () => {
      const { app } = createSnapshotApp(() => ({ observedAtMs: freshObservedAtMs, activeEntitlements: [] }));
      const userId = 'seller-yearly-expired';
      await createKnownUser(app, userId);
      await postRevenueCatWebhook(app, { event: {
        type: 'INITIAL_PURCHASE', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_yearly'
      } }).expect(200);

      const response = await postRevenueCatWebhook(app, { event: {
        type: 'EXPIRATION', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_yearly'
      } }).expect(200);

      expect(response.body.subscription).toMatchObject({ plan: 'PRO', status: 'CANCELED' });
      expect(await readSubscription(app, userId)).toMatchObject({ plan: 'BASIC', status: 'INACTIVE' });
    });

    it('follows the snapshot for a PRODUCT_CHANGE that still names the old monthly product', async () => {
      const { app } = createSnapshotApp(() => ({
        observedAtMs: freshObservedAtMs,
        activeEntitlements: [entitlement('business', 'postdee_business_yearly:yearly')]
      }));
      const userId = 'seller-pro-monthly-to-business-yearly';
      await createKnownUser(app, userId);
      await postRevenueCatWebhook(app, { event: {
        type: 'INITIAL_PURCHASE', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly'
      } }).expect(200);

      const response = await postRevenueCatWebhook(app, { event: {
        type: 'PRODUCT_CHANGE', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly',
        new_product_id: 'postdee_business_yearly:yearly'
      } }).expect(200);

      expect(response.body.subscription).toMatchObject({ plan: 'BUSINESS', status: 'ACTIVE', currentPeriodEnd: yearlyExpiresAt });
      expect((await readSubscription(app, userId)).plan).toBe('BUSINESS');
    });

    it('keeps the current monthly period for a deferred monthly-to-yearly PRODUCT_CHANGE', async () => {
      const monthlyExpiresAt = '2099-01-14T00:00:00.000Z';
      const { app } = createSnapshotApp(() => ({
        observedAtMs: freshObservedAtMs,
        activeEntitlements: [{ ...entitlement('pro', 'postdee_pro_monthly'), expiresAt: monthlyExpiresAt }]
      }));
      const userId = 'seller-deferred-monthly-to-yearly';
      await createKnownUser(app, userId);
      await postRevenueCatWebhook(app, { event: {
        type: 'INITIAL_PURCHASE', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly',
        expiration_at_ms: Date.parse(monthlyExpiresAt)
      } }).expect(200);

      const response = await postRevenueCatWebhook(app, { event: {
        type: 'PRODUCT_CHANGE', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly',
        new_product_id: 'postdee_pro_yearly', expiration_at_ms: Date.parse(yearlyExpiresAt)
      } }).expect(200);

      expect(response.body.subscription).toMatchObject({ plan: 'PRO', status: 'ACTIVE', currentPeriodEnd: monthlyExpiresAt });
    });

    it('does not relabel a yearly Starter member from a late event of their old Pro product', async () => {
      const { app } = createSnapshotApp(() => ({
        observedAtMs: freshObservedAtMs, activeEntitlements: [entitlement('starter', 'postdee_starter_yearly')]
      }));
      const userId = 'seller-pro-to-starter-yearly';
      await createKnownUser(app, userId);
      await postRevenueCatWebhook(app, { event: {
        type: 'INITIAL_PURCHASE', app_user_id: userId, entitlement_ids: ['starter'], product_id: 'postdee_starter_yearly',
        expiration_at_ms: Date.parse(yearlyExpiresAt)
      } }).expect(200);

      const response = await postRevenueCatWebhook(app, { event: {
        type: 'RENEWAL', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly',
        expiration_at_ms: Date.parse('2026-12-14T00:00:00.000Z')
      } }).expect(200);

      expect(response.body.subscription).toMatchObject({ plan: 'STARTER', status: 'ACTIVE', currentPeriodEnd: yearlyExpiresAt });
      expect((await readSubscription(app, userId)).plan).toBe('STARTER');
    });

    it('keeps a snapshot older than the event retryable', async () => {
      let observedAtMs = staleObservedAtMs;
      const { app } = createSnapshotApp(() => ({
        observedAtMs, activeEntitlements: [entitlement('pro', 'postdee_pro_yearly')]
      }));
      const userId = 'seller-yearly-stale-snapshot';
      await createKnownUser(app, userId);
      await postRevenueCatWebhook(app, { event: {
        type: 'INITIAL_PURCHASE', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly'
      } }).expect(200);
      const expiration = { id: 'stale-snapshot-expiration', type: 'EXPIRATION', app_user_id: userId,
        entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly', event_timestamp_ms: freshObservedAtMs - 1 };

      const failed = await postRevenueCatWebhook(app, { event: expiration }).expect(502);
      expect(failed.body).toMatchObject({ status: 'error', code: 'REVENUECAT_SUBSCRIPTION_RECONCILIATION_FAILED' });
      expect(await readSubscription(app, userId)).toMatchObject({ plan: 'PRO', status: 'ACTIVE' });

      observedAtMs = freshObservedAtMs;
      const retried = await postRevenueCatWebhook(app, { event: expiration }).expect(200);
      expect(retried.body.subscription).toMatchObject({ plan: 'PRO', status: 'ACTIVE', currentPeriodEnd: yearlyExpiresAt });
    });

    it('keeps a failed lookup retryable without changing access', async () => {
      const { app } = createSnapshotApp(() => { throw new Error('upstream detail'); });
      const userId = 'seller-yearly-lookup-failure';
      await createKnownUser(app, userId);
      await postRevenueCatWebhook(app, { event: {
        type: 'INITIAL_PURCHASE', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly'
      } }).expect(200);

      const failed = await postRevenueCatWebhook(app, { event: {
        type: 'EXPIRATION', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly'
      } }).expect(502);

      expect(JSON.stringify(failed.body)).not.toContain('upstream detail');
      expect(await readSubscription(app, userId)).toMatchObject({ plan: 'PRO', status: 'ACTIVE' });
    });

    it('answers an unknown owner without a lookup', async () => {
      const { app, loadSubscriber } = createSnapshotApp(() => ({ observedAtMs: freshObservedAtMs, activeEntitlements: [] }));

      const response = await postRevenueCatWebhook(app, { event: {
        type: 'EXPIRATION', app_user_id: 'seller-yearly-unknown-owner', entitlement_ids: ['pro'], product_id: 'postdee_pro_yearly'
      } }).expect(202);

      expect(response.body).toMatchObject({ status: 'ok', ignored: true, code: 'REVENUECAT_USER_NOT_FOUND',
        message: 'RevenueCat event belongs to a PostDee user that no longer exists' });
      expect(loadSubscriber).not.toHaveBeenCalled();
    });
  });

  describe('without a configured subscriber lookup', () => {
    it('applies a Starter to Pro PRODUCT_CHANGE from the event as before', async () => {
      const app = createRevenueCatApp();
      const userId = 'seller-unconfigured-product-change';
      await createKnownUser(app, userId);
      await postRevenueCatWebhook(app, { event: {
        type: 'INITIAL_PURCHASE', app_user_id: userId, entitlement_ids: ['starter'], product_id: 'postdee_starter_monthly'
      } }).expect(200);

      const response = await postRevenueCatWebhook(app, { event: {
        type: 'PRODUCT_CHANGE', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly',
        expiration_at_ms: 4_102_444_800_000
      } }).expect(200);

      expect(response.body).toMatchObject({ status: 'ok', ignored: false, eventType: 'PRODUCT_CHANGE',
        subscription: { plan: 'PRO', status: 'ACTIVE', currentPeriodEnd: '2100-01-01T00:00:00.000Z' } });
    });

    it('relabels from a cross-plan event as before', async () => {
      const app = createRevenueCatApp();
      const userId = 'seller-unconfigured-cross-plan';
      await createKnownUser(app, userId);
      await postRevenueCatWebhook(app, { event: {
        type: 'INITIAL_PURCHASE', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_yearly'
      } }).expect(200);

      const response = await postRevenueCatWebhook(app, { event: {
        type: 'RENEWAL', app_user_id: userId, entitlement_ids: ['starter'], product_id: 'postdee_starter_monthly'
      } }).expect(200);

      expect(response.body.subscription).toMatchObject({ plan: 'STARTER', status: 'ACTIVE' });
    });

    it('answers an expiration for an unknown owner exactly as before', async () => {
      const app = createRevenueCatApp();

      const response = await postRevenueCatWebhook(app, { event: {
        type: 'EXPIRATION', app_user_id: 'seller-unconfigured-unknown-owner', entitlement_ids: ['pro'],
        product_id: 'postdee_pro_monthly'
      } }).expect(202);

      expect(response.body).toEqual({ status: 'ok', ignored: true, code: 'REVENUECAT_USER_NOT_FOUND',
        message: 'RevenueCat event belongs to a PostDee user that no longer exists' });
    });

    it('still uses the event when no subscriber client is passed', async () => {
      const app = express();
      const router = express.Router();
      const userStore = createUserStore();
      const subscriptionStore = createSubscriptionStore();
      const userId = 'seller-no-subscriber-client';
      await userStore.ensure({ id: userId, provider: 'firebase' });
      app.use(express.json());
      registerRevenueCatWebhookRoutes({ router, userStore, subscriptionStore,
        config: readServerConfig({ BILLING_PROVIDER: 'revenuecat', REVENUECAT_WEBHOOK_AUTH_TOKEN: revenueCatToken }) });
      app.use(router);
      const typedApp = app as ReturnType<typeof createRevenueCatApp>;
      await postRevenueCatWebhook(typedApp, { event: {
        type: 'INITIAL_PURCHASE', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_yearly:yearly'
      } }).expect(200);

      const response = await postRevenueCatWebhook(typedApp, { event: {
        type: 'EXPIRATION', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly'
      } }).expect(200);

      expect(response.body.subscription).toMatchObject({ plan: 'PRO', status: 'CANCELED' });
    });
  });
});

// RevenueCat reports a store refund as CANCELLATION and an undone refund as
// REFUND_REVERSED. Neither says whether paid access remains, so they follow
// the subscriber snapshot.
describe('RevenueCat refunds and cancellations for Starter and Pro', () => {
  const purchase = (app: ReturnType<typeof createRevenueCatApp>, userId: string, entitlementId: string,
    productId: string) =>
    postRevenueCatWebhook(app, { event: {
      type: 'INITIAL_PURCHASE', app_user_id: userId, entitlement_ids: [entitlementId], product_id: productId,
      expiration_at_ms: Date.parse(yearlyExpiresAt)
    } }).expect(200);

  it.each([
    ['starter', 'postdee_starter_monthly', 'STARTER'],
    ['pro', 'postdee_pro_monthly', 'PRO'],
    ['pro', 'postdee_pro_yearly', 'PRO']
  ])('ends %s access at once when %s is refunded', async (entitlementId, productId, plan) => {
    const { app, loadSubscriber } = createSnapshotApp(() => ({ observedAtMs: freshObservedAtMs, activeEntitlements: [] }));
    const userId = `seller-refund-${productId}`;
    await createKnownUser(app, userId);
    await purchase(app, userId, entitlementId, productId);
    expect((await readSubscription(app, userId)).plan).toBe(plan);

    await postRevenueCatWebhook(app, { event: {
      type: 'CANCELLATION', app_user_id: userId, entitlement_ids: [entitlementId], product_id: productId,
      cancel_reason: 'CUSTOMER_SUPPORT'
    } }).expect(200);

    expect(loadSubscriber).toHaveBeenCalledWith(userId);
    expect((await readSubscription(app, userId)).plan).toBe('BASIC');
  });

  it('keeps access until the snapshot period end for an ordinary cancellation', async () => {
    const periodEnd = '2099-12-14T00:00:00.000Z';
    const { app } = createSnapshotApp(() => ({
      observedAtMs: freshObservedAtMs,
      activeEntitlements: [{ ...entitlement('pro', 'postdee_pro_monthly'), expiresAt: periodEnd }]
    }));
    const userId = 'seller-ordinary-cancellation';
    await createKnownUser(app, userId);
    await purchase(app, userId, 'pro', 'postdee_pro_monthly');

    const response = await postRevenueCatWebhook(app, { event: {
      type: 'CANCELLATION', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly',
      cancel_reason: 'UNSUBSCRIBE'
    } }).expect(200);

    expect(response.body.subscription).toMatchObject({ plan: 'PRO', status: 'ACTIVE', currentPeriodEnd: periodEnd });
    expect(await readSubscription(app, userId)).toMatchObject({ plan: 'PRO', status: 'ACTIVE' });
  });

  it('restores access when a refund is reversed', async () => {
    let observedAtMs = freshObservedAtMs;
    let activeEntitlements: RevenueCatActiveEntitlement[] = [];
    const { app } = createSnapshotApp(() => ({ observedAtMs, activeEntitlements }));
    const userId = 'seller-refund-reversed';
    await createKnownUser(app, userId);
    await purchase(app, userId, 'pro', 'postdee_pro_monthly');

    await postRevenueCatWebhook(app, { event: {
      type: 'CANCELLATION', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly',
      cancel_reason: 'CUSTOMER_SUPPORT'
    } }).expect(200);
    expect((await readSubscription(app, userId)).plan).toBe('BASIC');

    observedAtMs = freshObservedAtMs + 1;
    activeEntitlements = [entitlement('pro', 'postdee_pro_monthly')];
    await postRevenueCatWebhook(app, { event: {
      type: 'REFUND_REVERSED', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly'
    } }).expect(200);
    expect((await readSubscription(app, userId)).plan).toBe('PRO');
  });

  it('keeps a failed or stale lookup retryable without changing access', async () => {
    let observedAtMs = freshObservedAtMs;
    const { app, loadSubscriber } = createSnapshotApp(() => ({ observedAtMs, activeEntitlements: [] }));
    const userId = 'seller-refund-lookup-failure';
    await createKnownUser(app, userId);
    await purchase(app, userId, 'pro', 'postdee_pro_monthly');
    const refund = { id: 'refund-lookup-failure', type: 'CANCELLATION', app_user_id: userId,
      entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly', cancel_reason: 'CUSTOMER_SUPPORT',
      event_timestamp_ms: freshObservedAtMs - 1 };

    loadSubscriber.mockRejectedValueOnce(new Error('upstream detail'));
    const failed = await postRevenueCatWebhook(app, { event: refund }).expect(502);
    expect(failed.body).toMatchObject({ status: 'error', code: 'REVENUECAT_SUBSCRIPTION_RECONCILIATION_FAILED' });
    expect((await readSubscription(app, userId)).plan).toBe('PRO');

    observedAtMs = staleObservedAtMs;
    await postRevenueCatWebhook(app, { event: refund }).expect(502);
    expect((await readSubscription(app, userId)).plan).toBe('PRO');

    observedAtMs = freshObservedAtMs;
    await postRevenueCatWebhook(app, { event: refund }).expect(200);
    expect((await readSubscription(app, userId)).plan).toBe('BASIC');
  });

  it('acknowledges a refund without changing the plan when no subscriber lookup is configured', async () => {
    const app = createRevenueCatApp();
    const userId = 'seller-refund-unconfigured';
    await createKnownUser(app, userId);
    await purchase(app, userId, 'pro', 'postdee_pro_monthly');

    const response = await postRevenueCatWebhook(app, { event: {
      type: 'CANCELLATION', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly',
      cancel_reason: 'CUSTOMER_SUPPORT'
    } }).expect(202);

    expect(response.body).toMatchObject({ status: 'ok', ignored: true, code: 'REVENUECAT_EVENT_NOT_ACTIONABLE' });
    expect(await readSubscription(app, userId)).toMatchObject({ plan: 'PRO', status: 'ACTIVE' });
  });

  it('ignores a cancellation from another environment without a lookup', async () => {
    const { app, loadSubscriber } = createSnapshotApp(() => ({ observedAtMs: freshObservedAtMs, activeEntitlements: [] }));
    const userId = 'seller-refund-sandbox';
    await createKnownUser(app, userId);
    await purchase(app, userId, 'pro', 'postdee_pro_monthly');

    const response = await postRevenueCatWebhook(app, { event: {
      type: 'CANCELLATION', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly',
      cancel_reason: 'CUSTOMER_SUPPORT', environment: 'SANDBOX'
    } }).expect(202);

    expect(response.body).toMatchObject({ status: 'ok', ignored: true, code: 'REVENUECAT_SUBSCRIPTION_ENVIRONMENT_MISMATCH' });
    expect(loadSubscriber).not.toHaveBeenCalled();
    expect((await readSubscription(app, userId)).plan).toBe('PRO');
  });

  it('does not look up the subscriber for pause or billing-issue events', async () => {
    const { app, loadSubscriber } = createSnapshotApp(() => ({ observedAtMs: freshObservedAtMs, activeEntitlements: [] }));
    const userId = 'seller-refund-pause-billing-issue';
    await createKnownUser(app, userId);
    await purchase(app, userId, 'pro', 'postdee_pro_monthly');
    const callsBefore = loadSubscriber.mock.calls.length;

    for (const type of ['SUBSCRIPTION_PAUSED', 'BILLING_ISSUE']) {
      const response = await postRevenueCatWebhook(app, { event: {
        type, app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly'
      } }).expect(202);
      expect(response.body).toMatchObject({ status: 'ok', ignored: true, code: 'REVENUECAT_EVENT_NOT_ACTIONABLE' });
    }

    expect(loadSubscriber.mock.calls.length).toBe(callsBefore);
    expect((await readSubscription(app, userId)).plan).toBe('PRO');
  });

  it('answers a cancellation for an unknown member without a lookup', async () => {
    const { app, loadSubscriber } = createSnapshotApp(() => ({ observedAtMs: freshObservedAtMs, activeEntitlements: [] }));

    const response = await postRevenueCatWebhook(app, { event: {
      type: 'CANCELLATION', app_user_id: 'seller-refund-unknown-member', entitlement_ids: ['pro'],
      product_id: 'postdee_pro_monthly', cancel_reason: 'CUSTOMER_SUPPORT'
    } }).expect(202);

    expect(response.body).toMatchObject({ status: 'ok', ignored: true });
    expect(loadSubscriber).not.toHaveBeenCalled();
  });

  it('acknowledges a cancellation without ordering metadata instead of rejecting it', async () => {
    const { app, loadSubscriber } = createSnapshotApp(() => ({ observedAtMs: freshObservedAtMs, activeEntitlements: [] }));
    const userId = 'seller-refund-no-event-id';
    await createKnownUser(app, userId);
    await purchase(app, userId, 'pro', 'postdee_pro_monthly');

    const response = await postRevenueCatWebhookRaw(app, { event: {
      type: 'CANCELLATION', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly',
      cancel_reason: 'CUSTOMER_SUPPORT', event_timestamp_ms: freshObservedAtMs - 1,
      environment: 'PRODUCTION', store: 'PLAY_STORE'
    } }).expect(202);

    expect(response.body).toMatchObject({ status: 'ok', ignored: true, code: 'REVENUECAT_EVENT_NOT_ACTIONABLE' });
    expect(loadSubscriber).not.toHaveBeenCalled();
    expect((await readSubscription(app, userId)).plan).toBe('PRO');
  });
});

describe('RevenueCat subscription change hook', () => {
  it('checks the owner after an applied expiration or plan change, never for ignored events', async () => {
    const app = express();
    const router = express.Router();
    const userStore = createUserStore();
    const subscriptionStore = createSubscriptionStore();
    const onSubscriptionChanged = vi.fn(async () => undefined);
    await userStore.ensure({ id: 'hooked-owner', provider: 'firebase' });
    app.use(express.json());
    registerRevenueCatWebhookRoutes({
      router,
      config: readServerConfig({
        BILLING_PROVIDER: 'revenuecat',
        REVENUECAT_WEBHOOK_AUTH_TOKEN: revenueCatToken,
        REVENUECAT_STARTER_ENTITLEMENT_ID: 'starter',
        REVENUECAT_PRO_ENTITLEMENT_ID: 'pro',
        REVENUECAT_STARTER_PRODUCT_ID: 'postdee_starter_monthly',
        REVENUECAT_PRO_PRODUCT_ID: 'postdee_pro_monthly'
      }),
      userStore,
      subscriptionStore,
      onSubscriptionChanged
    });
    app.use(router);
    const hookedApp = app as ReturnType<typeof createRevenueCatApp>;
    const event = { app_user_id: 'hooked-owner', entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly' };

    await postRevenueCatWebhook(hookedApp, { event: { ...event, type: 'INITIAL_PURCHASE' } }).expect(200);
    await postRevenueCatWebhook(hookedApp, { event: { ...event, type: 'EXPIRATION' } }).expect(200);
    await vi.waitFor(() => expect(onSubscriptionChanged).toHaveBeenCalledTimes(2));
    expect(onSubscriptionChanged).toHaveBeenLastCalledWith('hooked-owner');

    onSubscriptionChanged.mockClear();
    await postRevenueCatWebhook(hookedApp, { event: { ...event, type: 'SUBSCRIBER_ALIAS' } }).expect(202);
    await postRevenueCatWebhook(hookedApp, { event: { ...event, product_id: 'unknown_product', entitlement_ids: [], type: 'RENEWAL' } })
      .expect(202);
    expect(onSubscriptionChanged).not.toHaveBeenCalled();
  });

  it('answers the webhook even when the hook fails', async () => {
    const app = express();
    const router = express.Router();
    const userStore = createUserStore();
    await userStore.ensure({ id: 'hook-fails', provider: 'firebase' });
    app.use(express.json());
    registerRevenueCatWebhookRoutes({
      router,
      config: readServerConfig({
        BILLING_PROVIDER: 'revenuecat', REVENUECAT_WEBHOOK_AUTH_TOKEN: revenueCatToken,
        REVENUECAT_PRO_ENTITLEMENT_ID: 'pro', REVENUECAT_PRO_PRODUCT_ID: 'postdee_pro_monthly'
      }),
      userStore,
      subscriptionStore: createSubscriptionStore(),
      onSubscriptionChanged: async () => { throw new Error('guard down'); }
    });
    app.use(router);
    await postRevenueCatWebhook(app as ReturnType<typeof createRevenueCatApp>, {
      event: { type: 'EXPIRATION', app_user_id: 'hook-fails', entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly' }
    }).expect(200);
  });
});

// Google Play keeps a subscription active through a grace period after a
// renewal payment fails. RevenueCat reports it as BILLING_ISSUE with
// grace_period_expiration_at_ms; the paid plan stays until that time.
describe('RevenueCat billing issue grace period', () => {
  const hour = 60 * 60 * 1000;
  const day = 24 * hour;
  const isoAt = (ms: number) => new Date(ms).toISOString();
  const buy = (app: ReturnType<typeof createRevenueCatApp>, userId: string, entitlementId: string, productId: string,
    expirationAtMs: number) =>
    postRevenueCatWebhook(app, { event: {
      type: 'INITIAL_PURCHASE', app_user_id: userId, entitlement_ids: [entitlementId], product_id: productId,
      expiration_at_ms: expirationAtMs
    } }).expect(200);
  const billingIssue = (app: ReturnType<typeof createRevenueCatApp>, userId: string, entitlementId: string,
    productId: string, extra: Record<string, unknown>) =>
    postRevenueCatWebhook(app, { event: {
      type: 'BILLING_ISSUE', app_user_id: userId, entitlement_ids: [entitlementId], product_id: productId, ...extra
    } });

  describe('without a configured subscriber lookup', () => {
    it('keeps the paid plan until the grace period ends, even after the stored period end passed', async () => {
      const app = createRevenueCatApp();
      const userId = 'seller-grace-after-period-end';
      await createKnownUser(app, userId);
      await buy(app, userId, 'pro', 'postdee_pro_monthly', Date.now() - 2 * hour);
      expect((await readSubscription(app, userId)).plan).toBe('BASIC');

      const graceEndMs = Date.now() + 6 * day;
      const response = await billingIssue(app, userId, 'pro', 'postdee_pro_monthly', {
        expiration_at_ms: Date.now() - 2 * hour, grace_period_expiration_at_ms: graceEndMs
      }).expect(200);

      expect(response.body).toMatchObject({ status: 'ok', ignored: false, eventType: 'BILLING_ISSUE',
        subscription: { plan: 'PRO', status: 'ACTIVE', currentPeriodEnd: isoAt(graceEndMs) } });
      expect(await readSubscription(app, userId)).toMatchObject({ plan: 'PRO', status: 'ACTIVE' });
    });

    it('moves a period end that has not passed yet out to the grace end', async () => {
      const app = createRevenueCatApp();
      const userId = 'seller-grace-before-period-end';
      await createKnownUser(app, userId);
      await buy(app, userId, 'starter', 'postdee_starter_monthly', Date.now() + hour);
      const graceEndMs = Date.now() + 7 * day;

      const response = await billingIssue(app, userId, 'starter', 'postdee_starter_monthly', {
        grace_period_expiration_at_ms: graceEndMs
      }).expect(200);

      expect(response.body.subscription).toMatchObject({ plan: 'STARTER', status: 'ACTIVE',
        currentPeriodEnd: isoAt(graceEndMs) });
    });

    it('never shortens access that already runs past the grace end', async () => {
      const app = createRevenueCatApp();
      const userId = 'seller-grace-never-shortens';
      await createKnownUser(app, userId);
      const periodEndMs = Date.now() + 20 * day;
      await buy(app, userId, 'pro', 'postdee_pro_monthly', periodEndMs);

      const response = await billingIssue(app, userId, 'pro', 'postdee_pro_monthly', {
        grace_period_expiration_at_ms: Date.now() + 3 * day
      }).expect(200);

      expect(response.body).toMatchObject({ ignored: true, subscription: null });
      expect(await readSubscription(app, userId)).toMatchObject({ plan: 'PRO', status: 'ACTIVE' });
    });

    it('never gives a plan to a Basic member or upgrades a lower plan', async () => {
      const app = createRevenueCatApp();
      const basicUserId = 'seller-grace-basic';
      await createKnownUser(app, basicUserId);
      const graceEndMs = Date.now() + 6 * day;

      const basicResponse = await billingIssue(app, basicUserId, 'pro', 'postdee_pro_monthly', {
        grace_period_expiration_at_ms: graceEndMs
      }).expect(200);
      expect(basicResponse.body).toMatchObject({ ignored: true, subscription: null });
      expect((await readSubscription(app, basicUserId)).plan).toBe('BASIC');

      const starterUserId = 'seller-grace-starter-not-upgraded';
      await createKnownUser(app, starterUserId);
      // The Starter period already ended: a Pro billing issue neither
      // upgrades the member nor stretches the Starter period.
      await buy(app, starterUserId, 'starter', 'postdee_starter_monthly', Date.now() - 2 * hour);
      const starterResponse = await billingIssue(app, starterUserId, 'pro', 'postdee_pro_monthly', {
        grace_period_expiration_at_ms: graceEndMs
      }).expect(200);
      expect(starterResponse.body).toMatchObject({ ignored: true, subscription: null });
      expect((await readSubscription(app, starterUserId)).plan).toBe('BASIC');
    });

    it('ignores a billing issue older than an applied expiration, and never revives an ended plan', async () => {
      const app = createRevenueCatApp();
      const userId = 'seller-grace-after-expiration';
      await createKnownUser(app, userId);
      await buy(app, userId, 'pro', 'postdee_pro_monthly', Date.now() + hour);
      await postRevenueCatWebhook(app, { event: {
        id: 'grace-expiration', type: 'EXPIRATION', app_user_id: userId, entitlement_ids: ['pro'],
        product_id: 'postdee_pro_monthly', event_timestamp_ms: 1_784_100_000_000
      } }).expect(200);
      expect((await readSubscription(app, userId)).plan).toBe('BASIC');

      const late = await billingIssue(app, userId, 'pro', 'postdee_pro_monthly', {
        id: 'grace-late-billing-issue', event_timestamp_ms: 1_784_099_000_000,
        grace_period_expiration_at_ms: Date.now() + 6 * day
      }).expect(200);
      expect(late.body).toMatchObject({ ignored: true, subscription: null });

      const newer = await billingIssue(app, userId, 'pro', 'postdee_pro_monthly', {
        id: 'grace-newer-billing-issue', event_timestamp_ms: 1_784_101_000_000,
        grace_period_expiration_at_ms: Date.now() + 6 * day
      }).expect(200);
      expect(newer.body).toMatchObject({ ignored: true, subscription: null });
      expect(await readSubscription(app, userId)).toMatchObject({ plan: 'BASIC' });
    });

    it('drops to Basic when the grace period ends with an expiration', async () => {
      const app = createRevenueCatApp();
      const userId = 'seller-grace-then-expiration';
      await createKnownUser(app, userId);
      await buy(app, userId, 'pro', 'postdee_pro_monthly', Date.now() - 2 * hour);
      await billingIssue(app, userId, 'pro', 'postdee_pro_monthly', {
        grace_period_expiration_at_ms: Date.now() + 6 * day
      }).expect(200);
      expect((await readSubscription(app, userId)).plan).toBe('PRO');

      const expiration = await postRevenueCatWebhook(app, { event: {
        type: 'EXPIRATION', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly',
        expiration_reason: 'BILLING_ERROR'
      } }).expect(200);

      expect(expiration.body.subscription).toMatchObject({ plan: 'PRO', status: 'CANCELED' });
      expect((await readSubscription(app, userId)).plan).toBe('BASIC');
    });

    it('renews normally after the payment is fixed', async () => {
      const app = createRevenueCatApp();
      const userId = 'seller-grace-then-renewal';
      await createKnownUser(app, userId);
      await buy(app, userId, 'pro', 'postdee_pro_monthly', Date.now() - 2 * hour);
      await billingIssue(app, userId, 'pro', 'postdee_pro_monthly', {
        grace_period_expiration_at_ms: Date.now() + 6 * day
      }).expect(200);
      const renewedEndMs = Date.now() + 30 * day;

      const renewal = await postRevenueCatWebhook(app, { event: {
        type: 'RENEWAL', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly',
        expiration_at_ms: renewedEndMs
      } }).expect(200);

      expect(renewal.body.subscription).toMatchObject({ plan: 'PRO', status: 'ACTIVE',
        currentPeriodEnd: isoAt(renewedEndMs) });
    });

    it('treats a billing issue without a future grace end as not actionable', async () => {
      const app = createRevenueCatApp();
      const userId = 'seller-grace-missing';
      await createKnownUser(app, userId);
      await buy(app, userId, 'pro', 'postdee_pro_monthly', Date.now() - 2 * hour);

      for (const grace of [undefined, null, Date.now() - hour, 'soon']) {
        const response = await billingIssue(app, userId, 'pro', 'postdee_pro_monthly', {
          grace_period_expiration_at_ms: grace
        }).expect(202);
        expect(response.body).toMatchObject({ status: 'ok', ignored: true, code: 'REVENUECAT_EVENT_NOT_ACTIONABLE' });
      }
      expect((await readSubscription(app, userId)).plan).toBe('BASIC');
    });

    it('rejects a billing issue with a grace end but no ordering metadata', async () => {
      const app = createRevenueCatApp();
      const userId = 'seller-grace-no-ordering';
      await createKnownUser(app, userId);

      await postRevenueCatWebhookRaw(app, { event: {
        type: 'BILLING_ISSUE', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly',
        grace_period_expiration_at_ms: Date.now() + day, environment: 'PRODUCTION', store: 'PLAY_STORE'
      } }).expect(400);
    });

    it('keeps Business through grace and ignores a lower-plan billing issue for a Business member', async () => {
      const app = createRevenueCatApp();
      const userId = 'seller-grace-business';
      await createKnownUser(app, userId);
      await buy(app, userId, 'business', 'postdee_business_monthly', Date.now() - 2 * hour);
      expect((await readSubscription(app, userId)).plan).toBe('BASIC');
      const graceEndMs = Date.now() + 6 * day;

      const response = await billingIssue(app, userId, 'business', 'postdee_business_monthly', {
        grace_period_expiration_at_ms: graceEndMs
      }).expect(200);
      expect(response.body.subscription).toMatchObject({ plan: 'BUSINESS', status: 'ACTIVE',
        currentPeriodEnd: isoAt(graceEndMs) });

      const lower = await billingIssue(app, userId, 'starter', 'postdee_starter_monthly', {
        grace_period_expiration_at_ms: Date.now() + 7 * day
      }).expect(200);
      expect(lower.body).toMatchObject({ ignored: true, subscription: null });
      expect(await readSubscription(app, userId)).toMatchObject({ plan: 'BUSINESS', status: 'ACTIVE' });
    });

    it('uses the event when no subscriber client is passed at all', async () => {
      const app = express();
      const router = express.Router();
      const userStore = createUserStore();
      const userId = 'seller-grace-no-subscriber-client';
      await userStore.ensure({ id: userId, provider: 'firebase' });
      app.use(express.json());
      registerRevenueCatWebhookRoutes({ router, userStore, subscriptionStore: createSubscriptionStore(),
        config: readServerConfig({ BILLING_PROVIDER: 'revenuecat', REVENUECAT_WEBHOOK_AUTH_TOKEN: revenueCatToken }) });
      app.use(router);
      const typedApp = app as ReturnType<typeof createRevenueCatApp>;
      await buy(typedApp, userId, 'pro', 'postdee_pro_monthly', Date.now() - 2 * hour);
      const graceEndMs = Date.now() + 6 * day;

      const response = await billingIssue(typedApp, userId, 'pro', 'postdee_pro_monthly', {
        grace_period_expiration_at_ms: graceEndMs
      }).expect(200);

      expect(response.body.subscription).toMatchObject({ plan: 'PRO', status: 'ACTIVE',
        currentPeriodEnd: isoAt(graceEndMs) });
    });

    it('ignores a billing issue for an unknown member', async () => {
      const app = createRevenueCatApp();

      const response = await billingIssue(app, 'seller-grace-unknown', 'pro', 'postdee_pro_monthly', {
        grace_period_expiration_at_ms: Date.now() + day
      }).expect(202);

      expect(response.body).toMatchObject({ status: 'ok', ignored: true, code: 'REVENUECAT_USER_NOT_FOUND' });
    });
  });

  describe('with a subscriber lookup', () => {
    it('keeps the paid plan until the grace end the subscriber read reports', async () => {
      const graceEndMs = Date.now() + 6 * day;
      const { app, loadSubscriber } = createSnapshotApp(() => ({
        observedAtMs: freshObservedAtMs,
        activeEntitlements: [{ ...entitlement('pro', 'postdee_pro_monthly'), expiresAt: isoAt(graceEndMs) }]
      }));
      const userId = 'seller-grace-lookup';
      await createKnownUser(app, userId);
      await buy(app, userId, 'pro', 'postdee_pro_monthly', Date.now() - 2 * hour);
      expect((await readSubscription(app, userId)).plan).toBe('BASIC');

      const response = await billingIssue(app, userId, 'pro', 'postdee_pro_monthly', {
        grace_period_expiration_at_ms: graceEndMs
      }).expect(200);

      expect(loadSubscriber).toHaveBeenCalledWith(userId);
      expect(response.body.subscription).toMatchObject({ plan: 'PRO', status: 'ACTIVE',
        currentPeriodEnd: isoAt(graceEndMs) });
      expect((await readSubscription(app, userId)).plan).toBe('PRO');
    });

    it('does not bring back a refunded plan with a late billing issue', async () => {
      const { app } = createSnapshotApp(() => ({ observedAtMs: freshObservedAtMs, activeEntitlements: [] }));
      const userId = 'seller-grace-after-refund';
      await createKnownUser(app, userId);
      await buy(app, userId, 'pro', 'postdee_pro_monthly', Date.now() + 20 * day);
      await postRevenueCatWebhook(app, { event: {
        type: 'CANCELLATION', app_user_id: userId, entitlement_ids: ['pro'], product_id: 'postdee_pro_monthly',
        cancel_reason: 'CUSTOMER_SUPPORT'
      } }).expect(200);
      expect((await readSubscription(app, userId)).plan).toBe('BASIC');

      await billingIssue(app, userId, 'pro', 'postdee_pro_monthly', {
        event_timestamp_ms: 1_784_044_000_000, grace_period_expiration_at_ms: Date.now() + 6 * day
      }).expect(200);

      expect((await readSubscription(app, userId)).plan).toBe('BASIC');
    });

    it('keeps a failed lookup retryable without changing access', async () => {
      const { app, loadSubscriber } = createSnapshotApp(() => ({ observedAtMs: freshObservedAtMs, activeEntitlements: [] }));
      const userId = 'seller-grace-lookup-failure';
      await createKnownUser(app, userId);
      await buy(app, userId, 'pro', 'postdee_pro_monthly', Date.now() + hour);
      loadSubscriber.mockRejectedValueOnce(new Error('upstream detail'));

      const response = await billingIssue(app, userId, 'pro', 'postdee_pro_monthly', {
        grace_period_expiration_at_ms: Date.now() + 6 * day
      }).expect(502);

      expect(response.body).toMatchObject({ code: 'REVENUECAT_SUBSCRIPTION_RECONCILIATION_FAILED' });
      expect(await readSubscription(app, userId)).toMatchObject({ plan: 'PRO', status: 'ACTIVE' });
    });
  });
});
