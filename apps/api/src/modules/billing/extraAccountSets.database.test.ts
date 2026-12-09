import { randomUUID } from 'node:crypto';
import { PrismaClient } from '@prisma/client';
import request from 'supertest';
import { afterAll, describe, expect, it, vi } from 'vitest';

import { createApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import type { ExtraAccountSetState } from './extraAccountSetStore.js';
import { createPrismaExtraAccountSetRepository, type PrismaExtraAccountSetClient } from './prismaExtraAccountSetRepository.js';

// Synthetic local fixtures only. Refuse app databases and external hosts.
const databaseUrl = process.env.POSTDEE_TEST_DATABASE_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.protocol !== 'postgresql:' || url.hostname !== '127.0.0.1' || url.port !== '55441' || url.pathname !== '/postdee_addon_test') {
    throw new Error('Extra account set DB tests require the dedicated loopback fixture on port 55441');
  }
}

const t0 = Date.parse('2026-11-24T00:00:00.000Z');
const day = 24 * 60 * 60 * 1000;
const iso = (ms: number) => new Date(ms).toISOString();
const state = (boughtSets: number, overrides: Partial<ExtraAccountSetState> = {}): ExtraAccountSetState => ({
  productId: `postdee_extra_sets_${boughtSets}_monthly`, boughtSets, status: 'ACTIVE', periodEnd: iso(t0 + 10 * day),
  willRenew: true, billingIssue: false, continuingSets: 0, store: 'TEST_STORE', environment: 'SANDBOX', ...overrides
});

describe.skipIf(!databaseUrl).sequential('extra account sets real PostgreSQL', () => {
  const prisma = new PrismaClient({ datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55441/postdee_addon_test' } } });
  const store = createPrismaExtraAccountSetRepository({ prisma: prisma as unknown as PrismaExtraAccountSetClient });
  const userIds: string[] = [];
  const member = async () => {
    const userId = `extra-sets-fixture-${randomUUID()}`; userIds.push(userId);
    await prisma.user.create({ data: { id: userId, firebaseUid: userId, email: `${userId}@example.test` } });
    return userId;
  };
  afterAll(async () => {
    await prisma.user.deleteMany({ where: { id: { in: userIds } } });
    await prisma.managedOwnerOperation.deleteMany({ where: { ownerId: { in: userIds } } });
    await prisma.managedUploadOwner.deleteMany({ where: { ownerId: { in: userIds } } });
    await prisma.$disconnect();
  });

  it('writes a read under its own marker and records the last drop', async () => {
    const userId = await member();
    expect(await store.applySnapshot({ userId, eventId: 'one', eventTimestampMs: t0, state: state(3) }))
      .toMatchObject({ applied: true, subscription: { boughtSets: 3, status: 'ACTIVE', periodEnd: iso(t0 + 10 * day) } });
    expect((await store.applySnapshot({ userId, eventId: 'one', eventTimestampMs: t0 + 1, state: state(5) })).applied).toBe(false);
    expect((await store.applySnapshot({ userId, eventId: 'older', eventTimestampMs: t0 - 1, state: state(5) })).applied).toBe(false);
    await store.applySnapshot({ userId, eventId: 'renewal', eventTimestampMs: t0 + 10 * day + 1_000,
      state: state(1, { periodEnd: iso(t0 + 40 * day) }) });
    expect(await store.read(userId)).toMatchObject({ boughtSets: 1, lapsedFromSets: 3, lapsedAt: iso(t0 + 10 * day) });
    const row = await prisma.extraAccountSetSubscription.findUniqueOrThrow({ where: { userId } });
    expect(row).toMatchObject({ lastEventId: 'renewal', lastEventTimestampMs: BigInt(t0 + 10 * day + 1_000),
      billingIssue: false, continuingSets: 0 });
    await store.applySnapshot({ userId, eventId: 'hold', eventTimestampMs: t0 + 41 * day,
      state: state(1, { status: 'EXPIRED', willRenew: false, billingIssue: true, continuingSets: 0 }) });
    await store.applySnapshot({ userId, eventId: 'two', eventTimestampMs: t0 + 42 * day,
      state: state(3, { willRenew: false, continuingSets: 2 }) });
    expect(await store.read(userId)).toMatchObject({ boughtSets: 3, continuingSets: 2, billingIssue: false });
    // The plan's marker on User is never touched.
    expect(await prisma.user.findUniqueOrThrow({ where: { id: userId } }))
      .toMatchObject({ lastRevenueCatEventId: null, lastRevenueCatEventTimestampMs: null });
  });

  it('keeps the newest of concurrent reads', async () => {
    const userId = await member();
    const results = await Promise.allSettled([1, 2, 3, 4].map((boughtSets) =>
      store.applySnapshot({ userId, eventId: `read-${boughtSets}`, eventTimestampMs: t0 + boughtSets, state: state(boughtSets) })));
    expect(results.filter((result) => result.status === 'rejected')).toHaveLength(0);
    // Whatever order they committed in, a later read is never overwritten by an older one.
    await store.applySnapshot({ userId, eventId: 'read-9', eventTimestampMs: t0 + 9, state: state(2) });
    expect(await store.read(userId)).toMatchObject({ boughtSets: 2 });
  });

  it('writes nothing for a member without a user row or behind the deletion fence', async () => {
    const ghost = `extra-sets-ghost-${randomUUID()}`; userIds.push(ghost);
    expect(await store.applySnapshot({ userId: ghost, eventId: 'x', eventTimestampMs: t0, state: state(1) }))
      .toEqual({ applied: false, subscription: null });
    const userId = await member();
    await prisma.managedUploadOwner.create({ data: { ownerId: userId, status: 'DELETED' } });
    await expect(store.applySnapshot({ userId, eventId: 'x', eventTimestampMs: t0, state: state(1) }))
      .rejects.toMatchObject({ code: 'ACCOUNT_DELETION_IN_PROGRESS' });
    expect(await prisma.extraAccountSetSubscription.count({ where: { userId } })).toBe(0);
  });

  it('is removed with the member', async () => {
    const userId = await member();
    await store.applySnapshot({ userId, eventId: 'x', eventTimestampMs: t0, state: state(2) });
    await prisma.user.delete({ where: { id: userId } });
    expect(await prisma.extraAccountSetSubscription.count({ where: { userId } })).toBe(0);
  });

  it('counts a webhook purchase through the app with the Prisma stores', async () => {
    const userId = await member();
    const observedAtMs = Date.now();
    const loadSubscriber = vi.fn(async () => ({
      observedAtMs,
      activeEntitlements: [{ id: 'business', productId: 'postdee_business_monthly', isSandbox: true, store: 'TEST_STORE',
        expiresAt: iso(observedAtMs + 30 * day) }],
      subscriptions: [{ productId: 'postdee_extra_sets_2_monthly', expiresAt: iso(observedAtMs + 30 * day), willRenew: true,
        billingIssue: false, refunded: false, isSandbox: true, store: 'TEST_STORE' }]
    }));
    const app = createApp({ config: readServerConfig({ POST_STORE: 'prisma', SUBSCRIPTION_STORE: 'prisma', DATABASE_URL: databaseUrl,
      BILLING_PROVIDER: 'revenuecat', REVENUECAT_WEBHOOK_AUTH_TOKEN: 'fixture', REVENUECAT_REST_API_V1_KEY: 'fixture',
      REVENUECAT_SUBSCRIPTION_ENVIRONMENT: 'SANDBOX', SOCIAL_MULTI_ACCOUNT_ENABLED: 'true', SOCIAL_EXTRA_SETS_ENABLED: 'true' }),
    prisma: prisma as never, revenueCatSubscriberClient: { loadSubscriber } });
    await request(app).post('/billing/revenuecat/resync').set('x-postdee-user-id', userId).send({}).expect(200)
      .expect(({ body }) => { expect(body).toMatchObject({ plan: 'BUSINESS', extraAccountSets: { boughtSets: 2, paidSets: 2 } }); });
    await request(app).post('/billing/revenuecat/webhooks').set('Authorization', 'Bearer fixture').send({ event: {
      id: `extra-${randomUUID()}`, type: 'RENEWAL', app_user_id: userId, product_id: 'postdee_extra_sets_2_monthly',
      event_timestamp_ms: observedAtMs - 1, environment: 'SANDBOX', store: 'TEST_STORE' } }).expect(200);
    const body = (await request(app).get('/billing/extra-account-sets').set('x-postdee-user-id', userId).expect(200)).body;
    // One included set (2026-11-24); Business buys up to 5 extra sets (2026-12-09).
    expect(body).toMatchObject({ eligible: true, includedSets: 1, boughtSets: 2, accountSetLimit: 3, maxSets: 6 });
  });
});
