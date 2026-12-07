import { randomUUID } from 'node:crypto';
import { PrismaClient } from '@prisma/client';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { defaultCapacitySettings, type CapacitySettings } from './capacitySettings.js';
import { createPrismaCapacityAlertPushStore } from './capacityAlertPush.js';
import { createPrismaCapacitySettingsStore } from './capacitySettingsStore.js';
import { createPrismaSalesCountsReader, type SalesCounts } from './planSales.js';

// This opt-in suite owns synthetic fixtures only. Never accept an app/staging database.
const databaseUrl = process.env.POSTDEE_CAPACITY_TEST_DATABASE_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.protocol !== 'postgresql:' || url.hostname !== '127.0.0.1' ||
      url.port !== '55491' || url.pathname !== '/postdee_capacity_test') {
    throw new Error('Capacity DB tests require the dedicated loopback fixture database on port 55491');
  }
}

const t = (iso: string) => new Date(iso);
describe.skipIf(!databaseUrl).sequential('plan sales settings and counts on isolated PostgreSQL', () => {
  const prisma = new PrismaClient({ datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55491/postdee_capacity_test' } } });
  const prefix = `capacity-${randomUUID()}`;
  const ownedUsers: string[] = [];
  const now = t('2026-12-04T12:00:00.000Z');
  const user = async (label: string, createdAt = t('2026-11-01T00:00:00.000Z')) => {
    const id = `${prefix}-${label}`; ownedUsers.push(id);
    await prisma.user.create({ data: { id, firebaseUid: id, email: `${id}@example.test`, createdAt } });
    return id;
  };
  const subscribe = async (label: string, plan: 'BASIC' | 'STARTER' | 'PRO' | 'BUSINESS',
    status: 'ACTIVE' | 'CANCELED' | 'PAST_DUE', currentPeriodEnd: Date | null, createdAt?: Date) => {
    const userId = await user(label, createdAt);
    await prisma.subscription.create({ data: { userId, plan, status, currentPeriodEnd } });
  };
  const trial = async (label: string, plan: 'STARTER' | 'PRO' | 'BUSINESS', startsAt: Date, expiresAt: Date, revokedAt: Date | null = null) => {
    const userId = await user(label);
    await prisma.adminTrialAccess.create({ data: { userId, plan, startsAt, expiresAt, revokedAt, version: 1 } });
  };
  const minus = (a: SalesCounts, b: SalesCounts): SalesCounts => ({
    paying: { STARTER: a.paying.STARTER - b.paying.STARTER, PRO: a.paying.PRO - b.paying.PRO, BUSINESS: a.paying.BUSINESS - b.paying.BUSINESS },
    trials: { STARTER: a.trials.STARTER - b.trials.STARTER, PRO: a.trials.PRO - b.trials.PRO, BUSINESS: a.trials.BUSINESS - b.trials.BUSINESS }
  });

  beforeAll(async () => {
    await prisma.adminCapacitySetting.deleteMany({ where: { id: { in: ['global', 'alertPush'] } } });
  });
  afterAll(async () => {
    try {
      if (ownedUsers.length) await prisma.user.deleteMany({ where: { id: { in: ownedUsers } } });
      await prisma.adminCapacitySetting.deleteMany({ where: { id: { in: ['global', 'alertPush'] } } });
    } finally { await prisma.$disconnect(); }
  });

  it('counts paying members like the revenue page and active admin trials on their own', async () => {
    const reader = createPrismaSalesCountsReader(prisma);
    const before = await reader(now);
    // Paying: ACTIVE, not BASIC, period end missing or after now.
    await subscribe('starter-open-ended', 'STARTER', 'ACTIVE', null);
    await subscribe('pro-future', 'PRO', 'ACTIVE', t('2026-12-04T12:00:00.001Z'));
    await subscribe('business-future', 'BUSINESS', 'ACTIVE', t('2027-01-01T00:00:00.000Z'));
    // Not paying: period ended exactly now or earlier, not ACTIVE, BASIC, or joined after now.
    await subscribe('pro-ended-now', 'PRO', 'ACTIVE', now);
    await subscribe('pro-canceled', 'PRO', 'CANCELED', t('2027-01-01T00:00:00.000Z'));
    await subscribe('starter-past-due', 'STARTER', 'PAST_DUE', null);
    await subscribe('basic', 'BASIC', 'ACTIVE', null);
    await subscribe('joined-later', 'BUSINESS', 'ACTIVE', null, t('2026-12-05T00:00:00.000Z'));
    // Trials: active now counts; revoked, expired at now and not yet started do not.
    await trial('trial-active', 'PRO', t('2026-12-01T00:00:00.000Z'), t('2026-12-08T00:00:00.000Z'));
    await trial('trial-active-business', 'BUSINESS', now, t('2026-12-08T00:00:00.000Z'));
    await trial('trial-revoked', 'PRO', t('2026-12-01T00:00:00.000Z'), t('2026-12-08T00:00:00.000Z'), t('2026-12-02T00:00:00.000Z'));
    await trial('trial-expired', 'STARTER', t('2026-11-20T00:00:00.000Z'), now);
    await trial('trial-later', 'STARTER', t('2026-12-05T00:00:00.000Z'), t('2026-12-12T00:00:00.000Z'));
    const after = await reader(now);
    expect(minus(after, before)).toEqual({ paying: { STARTER: 1, PRO: 1, BUSINESS: 1 }, trials: { STARTER: 0, PRO: 1, BUSINESS: 1 } });
    expect(Object.values(after.paying).every(n => typeof n === 'number')).toBe(true);
  });

  it('stores settings with an optimistic version that concurrent saves cannot both pass', async () => {
    const store = createPrismaCapacitySettingsStore(prisma, () => now);
    expect(await store.read()).toEqual({ settings: defaultCapacitySettings, saved: false, version: 0, updatedAt: null });
    const first: CapacitySettings = structuredClone(defaultCapacitySettings);
    first.sales.PRO = { mode: 'CAPPED', cap: 250 };
    expect(await store.save({ expectedVersion: 0, settings: first, actorId: 'owner-a' }))
      .toEqual({ settings: first, saved: true, version: 1, updatedAt: now.toISOString() });
    expect(await store.read()).toEqual({ settings: first, saved: true, version: 1, updatedAt: now.toISOString() });
    expect(await prisma.adminCapacitySetting.findUnique({ where: { id: 'global' } })).toMatchObject({ updatedBy: 'owner-a', version: 1 });
    await expect(store.save({ expectedVersion: 0, settings: first, actorId: 'owner-b' })).rejects.toMatchObject({ code: 'ADMIN_CAPACITY_CHANGED', status: 409 });
    await expect(store.save({ expectedVersion: 2, settings: first, actorId: 'owner-b' })).rejects.toMatchObject({ code: 'ADMIN_CAPACITY_CHANGED' });

    const racers = await Promise.allSettled(Array.from({ length: 10 }, (_, i) =>
      store.save({ expectedVersion: 1, settings: { ...first, sales: { ...first.sales, PRO: { mode: 'CAPPED', cap: 100 + i } } }, actorId: `racer-${i}` })));
    expect(racers.filter(r => r.status === 'fulfilled')).toHaveLength(1);
    expect(racers.filter(r => r.status === 'rejected').every(r => (r.reason as { code?: string }).code === 'ADMIN_CAPACITY_CHANGED')).toBe(true);
    expect(await store.read()).toMatchObject({ version: 2, saved: true });

    await prisma.adminCapacitySetting.deleteMany({ where: { id: 'global' } });
    const creators = await Promise.allSettled(Array.from({ length: 10 }, (_, i) =>
      store.save({ expectedVersion: 0, settings: { ...first, alerts: { ...first.alerts, planCapWatchPercent: 50 + i } }, actorId: `creator-${i}` })));
    expect(creators.filter(r => r.status === 'fulfilled')).toHaveLength(1);
    expect(creators.filter(r => r.status === 'rejected').every(r => (r.reason as { code?: string }).code === 'ADMIN_CAPACITY_CHANGED')).toBe(true);
    expect(await store.read()).toMatchObject({ version: 1, saved: true });
  }, 30_000);

  it('treats a stored row that no longer validates as the defaults and keeps one global row', async () => {
    const store = createPrismaCapacitySettingsStore(prisma, () => now);
    await prisma.adminCapacitySetting.upsert({ where: { id: 'global' },
      create: { id: 'global', settings: { sales: 'retired' }, version: 7, updatedBy: 'owner-a', updatedAt: now },
      update: { settings: { sales: 'retired' }, version: 7 } });
    expect(await store.read()).toEqual({ settings: defaultCapacitySettings, saved: false, version: 7, updatedAt: null });
    expect(await store.save({ expectedVersion: 7, settings: defaultCapacitySettings, actorId: 'owner-a' })).toMatchObject({ saved: true, version: 8 });
    await expect(prisma.adminCapacitySetting.create({ data: { id: 'other', settings: {}, version: 1, updatedBy: 'x', updatedAt: now } })).rejects.toThrow();
    await expect(prisma.adminCapacitySetting.update({ where: { id: 'global' }, data: { version: 0 } })).rejects.toThrow();
  });

  it('stores the team push mode in its own alertPush row and leaves the global row alone', async () => {
    const settings = createPrismaCapacitySettingsStore(prisma, () => now);
    const push = createPrismaCapacityAlertPushStore(prisma, () => now);
    const globalBefore = await prisma.adminCapacitySetting.findUnique({ where: { id: 'global' } });
    expect(await push.read()).toEqual({ mode: 'ALL', saved: false, version: 0, updatedAt: null });
    expect(await push.save({ mode: 'PROBLEM_ONLY', actorId: 'owner-a' })).toEqual({ mode: 'PROBLEM_ONLY', saved: true, version: 1, updatedAt: now.toISOString() });
    expect(await push.save({ mode: 'OFF', actorId: 'owner-b' })).toMatchObject({ mode: 'OFF', version: 2 });
    expect(await prisma.adminCapacitySetting.findUnique({ where: { id: 'alertPush' } }))
      .toMatchObject({ settings: { mode: 'OFF' }, version: 2, updatedBy: 'owner-b' });
    expect(await prisma.adminCapacitySetting.findUnique({ where: { id: 'global' } })).toEqual(globalBefore);
    // The global row keeps exactly its own keys, so older code still reads it.
    expect(Object.keys((await settings.read()).settings)).toEqual(['sales', 'alerts']);
    await prisma.adminCapacitySetting.update({ where: { id: 'alertPush' }, data: { settings: { mode: 'LOUD' } } });
    expect(await push.read()).toEqual({ mode: 'ALL', saved: false, version: 2, updatedAt: null });
  });
});
