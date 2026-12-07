import { describe, expect, it } from 'vitest';

import { createSubscriptionStore } from './subscriptionStore.js';

describe('createSubscriptionStore', () => {
  it('persists mock Pro activation for a user', async () => {
    const store = createSubscriptionStore();

    await expect(store.getPlan({ id: 'seller-pro', provider: 'mock' })).resolves.toBe('BASIC');

    await expect(store.activatePro({ id: 'seller-pro', provider: 'mock' })).resolves.toMatchObject({
      userId: 'seller-pro',
      plan: 'PRO',
      status: 'ACTIVE'
    });
    await expect(store.getPlan({ id: 'seller-pro', provider: 'mock' })).resolves.toBe('PRO');
  });

  it('drops an ACTIVE subscription to BASIC once its paid period has ended', async () => {
    const store = createSubscriptionStore({
      now: () => '2026-07-10T00:00:00.000Z'
    });

    await store.activatePro(
      { id: 'seller-expired', provider: 'mock' },
      { currentPeriodEnd: '2026-07-01T00:00:00.000Z' }
    );

    // Status is still ACTIVE in storage, but the period ended -> safety net.
    await expect(store.getPlan({ id: 'seller-expired', provider: 'mock' })).resolves.toBe(
      'BASIC'
    );
  });

  it('keeps the plan while the paid period is still current', async () => {
    const store = createSubscriptionStore({
      now: () => '2026-07-10T00:00:00.000Z'
    });

    await store.activatePro(
      { id: 'seller-active', provider: 'mock' },
      { currentPeriodEnd: '2026-08-01T00:00:00.000Z' }
    );

    await expect(store.getPlan({ id: 'seller-active', provider: 'mock' })).resolves.toBe('PRO');
  });

  it('preserves the known period end when a later activation omits it', async () => {
    const store = createSubscriptionStore({
      now: () => '2026-07-10T00:00:00.000Z'
    });
    const authUser = { id: 'seller-preserve-period', provider: 'mock' as const };

    await store.activatePro(authUser, {
      currentPeriodEnd: '2026-08-01T00:00:00.000Z'
    });
    const subscription = await store.activatePro(authUser);

    expect(subscription.currentPeriodEnd).toBe('2026-08-01T00:00:00.000Z');
  });

  it('persists mock Starter activation for a user', async () => {
    const store = createSubscriptionStore();

    await expect(
      store.activatePlan({ id: 'seller-starter', provider: 'mock' }, 'STARTER')
    ).resolves.toMatchObject({
      userId: 'seller-starter',
      plan: 'STARTER',
      status: 'ACTIVE'
    });
    await expect(store.getPlan({ id: 'seller-starter', provider: 'mock' })).resolves.toBe(
      'STARTER'
    );
  });

  it('updates a subscription status by billing subscription id', async () => {
    const store = createSubscriptionStore({
      now: () => '2026-06-04T00:00:00.000Z'
    });

    await store.activatePro(
      { id: 'seller-store', provider: 'mock' },
      {
        billingSubscriptionId: 'google-play:android-purchase-token'
      }
    );

    await expect(
      store.updateStatusByBillingSubscriptionId({
        billingSubscriptionId: 'google-play:android-purchase-token',
        status: 'CANCELED'
      })
    ).resolves.toMatchObject({
      userId: 'seller-store',
      plan: 'PRO',
      status: 'CANCELED'
    });
    await expect(store.getPlan({ id: 'seller-store', provider: 'mock' })).resolves.toBe('BASIC');
  });

  it('applies RevenueCat events once and rejects stale timestamps', async () => {
    const store = createSubscriptionStore();
    const authUser = { id: 'seller-revenuecat-order', provider: 'firebase' as const };
    const billingSubscriptionId = 'revenuecat:seller-revenuecat-order';

    await expect(
      store.applyRevenueCatEvent({
        authUser,
        billingSubscriptionId,
        plan: 'PRO',
        status: 'ACTIVE',
        eventId: 'event-revenuecat-newer',
        eventTimestampMs: 1_784_044_800_000,
        currentPeriodEnd: '2100-01-01T00:00:00.000Z'
      })
    ).resolves.toMatchObject({
      applied: true,
      subscription: { status: 'ACTIVE' }
    });

    await expect(
      store.applyRevenueCatEvent({
        authUser,
        billingSubscriptionId,
        plan: 'PRO',
        status: 'CANCELED',
        eventId: 'event-revenuecat-older',
        eventTimestampMs: 1_784_044_799_000
      })
    ).resolves.toEqual({
      applied: false,
      subscription: null
    });

    await expect(store.getPlan(authUser)).resolves.toBe('PRO');
  });

  describe('grace period extension', () => {
    const authUser = { id: 'seller-grace', provider: 'firebase' as const };
    const billingSubscriptionId = 'revenuecat:seller-grace';
    const purchase = (store: ReturnType<typeof createSubscriptionStore>, currentPeriodEnd: string | null,
      plan: 'STARTER' | 'PRO' = 'PRO') =>
      store.applyRevenueCatEvent({ authUser, billingSubscriptionId, plan, status: 'ACTIVE',
        eventId: 'grace-purchase', eventTimestampMs: 10, currentPeriodEnd });
    const extend = (store: ReturnType<typeof createSubscriptionStore>, currentPeriodEnd: string,
      overrides: { plan?: 'STARTER' | 'PRO' | 'BUSINESS'; eventTimestampMs?: number; billingSubscriptionId?: string } = {}) =>
      store.applyRevenueCatEvent({ authUser, billingSubscriptionId: overrides.billingSubscriptionId ?? billingSubscriptionId,
        plan: overrides.plan ?? 'PRO', status: 'ACTIVE', eventId: `grace-${currentPeriodEnd}`,
        eventTimestampMs: overrides.eventTimestampMs ?? 20, currentPeriodEnd, onlyExtendStoredPeriod: true });
    const now = () => '2026-07-10T00:00:00.000Z';

    it('extends a lapsed ACTIVE row of the same plan to the grace end', async () => {
      const store = createSubscriptionStore({ now });
      await purchase(store, '2026-07-09T00:00:00.000Z');
      await expect(store.getPlan(authUser)).resolves.toBe('BASIC');

      await expect(extend(store, '2026-07-16T00:00:00.000Z')).resolves.toMatchObject({
        applied: true, subscription: { plan: 'PRO', status: 'ACTIVE', currentPeriodEnd: '2026-07-16T00:00:00.000Z' }
      });
      await expect(store.getPlan(authUser)).resolves.toBe('PRO');
    });

    it('changes nothing, not even the event order, when the row does not qualify', async () => {
      const store = createSubscriptionStore({ now });
      await expect(extend(store, '2026-07-16T00:00:00.000Z')).resolves.toEqual({ applied: false, subscription: null });
      await expect(store.getPlan(authUser)).resolves.toBe('BASIC');

      await purchase(store, '2026-07-09T00:00:00.000Z', 'STARTER');
      await expect(extend(store, '2026-07-16T00:00:00.000Z', { plan: 'PRO' }))
        .resolves.toEqual({ applied: false, subscription: null });
      await expect(extend(store, '2026-07-16T00:00:00.000Z', { plan: 'STARTER', billingSubscriptionId: 'other' }))
        .resolves.toEqual({ applied: false, subscription: null });
      await expect(extend(store, '2026-07-08T00:00:00.000Z', { plan: 'STARTER' }))
        .resolves.toEqual({ applied: false, subscription: null });
      await expect(store.getPlan(authUser)).resolves.toBe('BASIC');

      // None of the refusals moved the event order: an event at the same
      // timestamp still applies.
      await expect(extend(store, '2026-07-16T00:00:00.000Z', { plan: 'STARTER' }))
        .resolves.toMatchObject({ applied: true });
      await expect(store.getPlan(authUser)).resolves.toBe('STARTER');
    });

    it('never touches a row without a known period end or a canceled row', async () => {
      const lifetime = createSubscriptionStore({ now });
      await purchase(lifetime, null);
      await expect(extend(lifetime, '2026-07-16T00:00:00.000Z')).resolves.toEqual({ applied: false, subscription: null });

      const canceled = createSubscriptionStore({ now });
      await purchase(canceled, '2026-07-11T00:00:00.000Z');
      await canceled.applyRevenueCatEvent({ authUser, billingSubscriptionId, plan: 'PRO', status: 'CANCELED',
        eventId: 'grace-expired', eventTimestampMs: 15 });
      await expect(extend(canceled, '2026-07-16T00:00:00.000Z')).resolves.toEqual({ applied: false, subscription: null });
      await expect(canceled.getPlan(authUser)).resolves.toBe('BASIC');
    });

    it('ignores an extension older than the last applied event', async () => {
      const store = createSubscriptionStore({ now });
      await purchase(store, '2026-07-09T00:00:00.000Z');
      await expect(extend(store, '2026-07-16T00:00:00.000Z', { eventTimestampMs: 5 }))
        .resolves.toEqual({ applied: false, subscription: null });
      await expect(store.getPlan(authUser)).resolves.toBe('BASIC');
    });
  });
});
