import { randomUUID } from 'node:crypto';
import { PrismaClient, type Prisma } from '@prisma/client';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { createPrismaRevenueSource } from './adminRevenueStore.js';
import type { RevenueSnapshot } from './adminRevenue.js';

// This suite owns synthetic fixtures only. Never accept an app/staging database.
const databaseUrl = process.env.ADMIN_TEST_DATABASE_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.protocol !== 'postgresql:' || url.hostname !== '127.0.0.1' ||
      url.port !== '55439' || url.pathname !== '/postdee_admin_fixture') {
    throw new Error('Admin revenue tests require the dedicated loopback fixture database on port 55439');
  }
}

// Every row of this suite is dated 2019 (no other suite uses that year) and the
// reads are bounded by asOf, so exact totals hold while other suites insert
// rows of their own years into the same database.
const day = 24 * 60 * 60 * 1000;
const asOf = new Date('2019-06-15T12:00:00.000Z');
const at = (offsetMs: number) => new Date(asOf.getTime() + offsetMs);
const iso = (offsetMs: number) => at(offsetMs).toISOString();
const joined = new Date('2019-01-01T00:00:00.000Z');
describe.skipIf(!databaseUrl).sequential('admin revenue read on isolated PostgreSQL', () => {
  const prisma = new PrismaClient({ datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55439/postdee_admin_fixture' } } });
  const prefix = `admin-revenue-${randomUUID()}`;
  const ownedUsers: string[] = [];
  const ids: Record<string, string> = {};
  const user = async (label: string, createdAt = joined) => {
    const userId = `${prefix}-${label}`; ownedUsers.push(userId); ids[label] = userId;
    await prisma.user.create({ data: { id: userId, firebaseUid: userId, email: `${userId}@example.test`, displayName: label,
      createdAt, updatedAt: createdAt } });
    return userId;
  };
  const subscription = (userId: string, plan: 'BASIC' | 'STARTER' | 'PRO' | 'BUSINESS', status: 'ACTIVE' | 'CANCELED' | 'PAST_DUE',
    currentPeriodEnd: Date | null, updatedAt: Date = at(-100 * day)) =>
    prisma.subscription.create({ data: { userId, plan, status, currentPeriodEnd, createdAt: at(-120 * day), updatedAt } });
  const extraSets = (userId: string, boughtSets: number, status: 'ACTIVE' | 'BILLING_ISSUE' | 'EXPIRED', periodEnd: Date | null,
    more: Partial<Prisma.ExtraAccountSetSubscriptionUncheckedCreateInput> = {}) =>
    prisma.extraAccountSetSubscription.create({ data: { userId, productId: `postdee_extra_sets_${Math.min(boughtSets, 9)}_monthly`, boughtSets,
      status, periodEnd, store: 'PLAY_STORE', environment: 'SANDBOX', createdAt: at(-90 * day), updatedAt: at(-60 * day), ...more } });
  const trial = (userId: string, plan: 'STARTER' | 'PRO' | 'BUSINESS', startsAt: Date, expiresAt: Date, revokedAt: Date | null = null) =>
    prisma.adminTrialAccess.create({ data: { userId, plan, startsAt, expiresAt, revokedAt, version: 1 } });
  // Runs every snapshot transaction of the source in one session time zone.
  const inZone = (zone: string, seen: string[]) => new Proxy(prisma, { get(target, property) {
    if (property === '$transaction') {
      return (operation: (tx: Prisma.TransactionClient) => Promise<unknown>, options?: Parameters<PrismaClient['$transaction']>[1]) =>
        target.$transaction(async tx => {
          await tx.$executeRawUnsafe(`SET LOCAL TIME ZONE '${zone}'`);
          seen.push((await tx.$queryRaw<{ zone: string }[]>`SELECT current_setting('TimeZone') AS zone`)[0].zone);
          return operation(tx);
        }, options);
    }
    const value = Reflect.get(target, property, target);
    return typeof value === 'function' ? value.bind(target) : value;
  } }) as PrismaClient;

  beforeAll(async () => {
    // Paying, due in 3 days; one bought set; a PRO trial in force (already paying).
    await subscription(await user('starter-due'), 'STARTER', 'ACTIVE', at(3 * day));
    await extraSets(ids['starter-due'], 1, 'ACTIVE', at(10 * day));
    await trial(ids['starter-due'], 'PRO', at(-5 * day), at(5 * day));
    // Due exactly 7 days ahead (inside); its extra sets have a billing problem.
    await subscription(await user('pro-due-7'), 'PRO', 'ACTIVE', at(7 * day));
    await extraSets(ids['pro-due-7'], 2, 'BILLING_ISSUE', at(5 * day));
    // Due in 20 days; one set that still runs for an hour; trial ended 15 days ago, now paying.
    await subscription(await user('pro-due-30'), 'PRO', 'ACTIVE', at(20 * day));
    await extraSets(ids['pro-due-30'], 1, 'ACTIVE', at(60 * 60 * 1000));
    await trial(ids['pro-due-30'], 'PRO', at(-40 * day), at(-15 * day));
    // Due 7 days and 1 ms ahead: 30-day window only.
    await subscription(await user('starter-next'), 'STARTER', 'ACTIVE', at(7 * day + 1));
    // No end; 3 sets without an end that will not renew; trial revoked 31 days ago.
    await subscription(await user('business-open'), 'BUSINESS', 'ACTIVE', null);
    await extraSets(ids['business-open'], 3, 'ACTIVE', null, { willRenew: false });
    await trial(ids['business-open'], 'PRO', at(-60 * day), at(10 * day), at(-31 * day));
    // Period ends exactly at asOf: no longer in force, lapsed at asOf; its 5 sets too.
    await subscription(await user('starter-at-end'), 'STARTER', 'ACTIVE', asOf);
    await extraSets(ids['starter-at-end'], 5, 'ACTIVE', asOf);
    // Period passed 10 days ago without an event; 2 sets passed 3 days ago; trial ended at asOf.
    await subscription(await user('pro-period-passed'), 'PRO', 'ACTIVE', at(-10 * day));
    await extraSets(ids['pro-period-passed'], 2, 'ACTIVE', at(-3 * day));
    await trial(ids['pro-period-passed'], 'STARTER', at(-10 * day), asOf);
    // Refunded 2 days ago: CANCELED with the period end still ahead; sets refunded at the same time.
    await subscription(await user('pro-refunded'), 'PRO', 'CANCELED', at(15 * day), at(-2 * day));
    await extraSets(ids['pro-refunded'], 1, 'EXPIRED', at(20 * day), { lapsedAt: at(-2 * day), lapsedFromSets: 1, updatedAt: at(-1 * day) });
    await trial(ids['pro-refunded'], 'STARTER', at(-50 * day), at(-30 * day));
    // Ended exactly 30 days ago: outside; a trial revoked yesterday.
    await subscription(await user('business-old'), 'BUSINESS', 'CANCELED', at(-30 * day), at(-29 * day));
    await trial(ids['business-old'], 'BUSINESS', at(-3 * day), at(20 * day), at(-1 * day));
    // Ended 30 days ago plus 1 ms: inside.
    await subscription(await user('business-just-inside'), 'BUSINESS', 'ACTIVE', at(-30 * day + 1));
    // Purchased BASIC is not a plan; sets whose billing problem ran out yesterday; a STARTER trial ended 10 days ago.
    await subscription(await user('basic-active'), 'BASIC', 'ACTIVE', null);
    await extraSets(ids['basic-active'], 2, 'BILLING_ISSUE', at(-1 * day));
    await trial(ids['basic-active'], 'STARTER', at(-20 * day), at(-10 * day));
    // No purchase at all; sets that ended 40 days ago; a BUSINESS trial in force.
    await user('no-sub');
    await extraSets(ids['no-sub'], 4, 'EXPIRED', at(-40 * day), { updatedAt: at(-39 * day) });
    await trial(ids['no-sub'], 'BUSINESS', at(-1 * day), at(1 * day));
    // A non-ACTIVE status written yesterday; expired sets written 5 days ago; a trial that starts tomorrow.
    await subscription(await user('past-due'), 'STARTER', 'PAST_DUE', at(5 * day), at(-1 * day));
    await extraSets(ids['past-due'], 1, 'EXPIRED', at(5 * day), { updatedAt: at(-5 * day) });
    await trial(ids['past-due'], 'PRO', at(1 * day), at(20 * day));
    // Joined exactly at asOf, and after it: not members, so nothing of theirs counts.
    for (const label of ['joined-at-as-of', 'joined-later']) {
      const userId = await user(label, label === 'joined-at-as-of' ? asOf : at(day));
      await subscription(userId, 'STARTER', 'ACTIVE', at(2 * day));
      await extraSets(userId, 9, 'ACTIVE', null);
      await trial(userId, 'PRO', at(-1 * day), at(5 * day));
    }
    // 21 members due within a week of 2019-03-01, for the list limit; at asOf they ended long ago.
    for (let i = 0; i < 21; i += 1) {
      const userId = await user(`bulk-${String(i).padStart(2, '0')}`, new Date('2019-02-01T00:00:00.000Z'));
      await subscription(userId, 'STARTER', 'ACTIVE', new Date(Date.UTC(2019, 2, 1, i + 1)), new Date('2019-02-01T00:00:00.000Z'));
    }
  });
  afterAll(async () => {
    try {
      if (ownedUsers.length) await prisma.user.deleteMany({ where: { id: { in: ownedUsers } } });
    } finally { await prisma.$disconnect(); }
  });

  const member = (label: string, plan: 'STARTER' | 'PRO' | 'BUSINESS', offsetMs: number) =>
    ({ userId: ids[label], email: `${ids[label]}@example.test`, displayName: label, plan, at: iso(offsetMs) });
  const expected = (): RevenueSnapshot => ({
    asOf: asOf.toISOString(),
    // 13 named members joined before asOf plus the 21 bulk members.
    members: 34,
    paying: { STARTER: 2, PRO: 2, BUSINESS: 1 },
    dueIn7Days: { STARTER: 1, PRO: 1, BUSINESS: 0 },
    dueIn30Days: { STARTER: 2, PRO: 2, BUSINESS: 0 },
    dueSoon: [member('starter-due', 'STARTER', 3 * day), member('pro-due-7', 'PRO', 7 * day)],
    lapsed30Days: { STARTER: 2, PRO: 2, BUSINESS: 1 },
    lapsedRecently: [member('starter-at-end', 'STARTER', 0), member('past-due', 'STARTER', -1 * day),
      member('pro-refunded', 'PRO', -2 * day), member('pro-period-passed', 'PRO', -10 * day),
      member('business-just-inside', 'BUSINESS', -30 * day + 1)],
    extraSets: { active: [{ boughtSets: 1, members: 2 }, { boughtSets: 3, members: 1 }], billingIssue: 1, notRenewing: 1,
      // starter-at-end, pro-period-passed, pro-refunded (lapsedAt), basic-active, past-due (written 5 days ago).
      expired30Days: 5 },
    trials: { activeNow: { STARTER: 0, PRO: 1, BUSINESS: 1 }, activeNowPaying: 1,
      // basic-active, pro-due-30 (paying), pro-period-passed, business-old.
      ended30Days: 4, ended30DaysPaying: 1,
      // and business-open (paying, revoked 31 days ago), pro-refunded (ended exactly 30 days ago).
      endedEver: 6, endedEverPaying: 2 }
  });

  it('reads the revenue snapshot with the as-of, window-edge, refund and lapse rules applied', async () => {
    expect(await createPrismaRevenueSource(prisma).read(asOf)).toEqual(expected());
  });

  it('gives identical results under the UTC, Asia/Bangkok and America/Los_Angeles session time zones', async () => {
    const zones: string[] = [];
    for (const zone of ['UTC', 'Asia/Bangkok', 'America/Los_Angeles']) {
      expect(await createPrismaRevenueSource(inZone(zone, zones)).read(asOf), zone).toEqual(expected());
    }
    expect(zones).toEqual(['UTC', 'Asia/Bangkok', 'America/Los_Angeles']);
  });

  it('lists at most 20 members due soon, earliest end first', async () => {
    const early = new Date('2019-03-01T00:00:00.000Z');
    const read = await createPrismaRevenueSource(prisma).read(early);
    // The named members joined 2019-01-01 and pay through June, so only the bulk members are due.
    expect(read.dueIn7Days).toEqual({ STARTER: 21, PRO: 0, BUSINESS: 0 });
    expect(read.dueSoon).toHaveLength(20);
    expect(read.dueSoon.map(m => m.userId)).toEqual(Array.from({ length: 20 }, (_, i) => ids[`bulk-${String(i).padStart(2, '0')}`]));
    expect(read.dueSoon[0].at).toBe('2019-03-01T01:00:00.000Z');
    expect(read.members).toBe(34);
  });

  it('counts nobody before the first member joined', async () => {
    const read = await createPrismaRevenueSource(prisma).read(new Date('2018-12-31T23:59:59.999Z'));
    expect(read.members).toBe(0);
    expect(read.paying).toEqual({ STARTER: 0, PRO: 0, BUSINESS: 0 });
    expect(read.extraSets).toEqual({ active: [], billingIssue: 0, notRenewing: 0, expired30Days: 0 });
    expect(read.trials.endedEver).toBe(0);
  });
});
