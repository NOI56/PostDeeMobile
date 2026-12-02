// Read-only source of the admin revenue page: who pays, who is due, who
// stopped, extra account sets and admin trials, all as known at asOf.
import { Prisma, type PrismaClient } from '@prisma/client';
import { readSnapshot } from './adminDataSource.js';
import { emptyRevenuePlanCounts, revenuePlans, type RevenueMember, type RevenuePlan, type RevenuePlanCounts,
  type RevenueSnapshot } from './adminRevenue.js';

export type AdminRevenueSource = { read: (asOf: Date) => Promise<RevenueSnapshot> };

/** The asOf of the read always wins over the one in the given snapshot. */
export const createMemoryRevenueSource = (snapshot: RevenueSnapshot | ((asOf: Date) => RevenueSnapshot)): AdminRevenueSource => ({
  read: async asOf => ({ ...structuredClone(typeof snapshot === 'function' ? snapshot(asOf) : snapshot), asOf: asOf.toISOString() })
});

const dayMs = 24 * 60 * 60 * 1000;
export const revenueListLimit = 20;
const invalid = (what: string) => new Error(`Revenue read returned an invalid ${what}`);
const count = (value: unknown) => {
  const parsed = Number(value ?? 0);
  if (!Number.isSafeInteger(parsed) || parsed < 0) throw invalid('number');
  return parsed;
};
const plan = (value: unknown): RevenuePlan => {
  if (!revenuePlans.includes(value as RevenuePlan)) throw invalid('plan');
  return value as RevenuePlan;
};
const iso = (value: unknown) => {
  if (!(value instanceof Date) || !Number.isFinite(value.getTime())) throw invalid('time');
  return value.toISOString();
};
type RawMember = { userId: string; email: string; displayName: string | null; plan: string; at: Date };
const readMember = (r: RawMember): RevenueMember => {
  if (typeof r.userId !== 'string' || typeof r.email !== 'string') throw invalid('member');
  return { userId: r.userId, email: r.email, displayName: r.displayName ?? null, plan: plan(r.plan), at: iso(r.at) };
};
const planCounts = (rows: { plan: string; n: unknown }[]): RevenuePlanCounts => {
  const counts = emptyRevenuePlanCounts();
  for (const r of rows) counts[plan(r.plan)] += count(r.n);
  return counts;
};

// One read-only snapshot (RepeatableRead, adminDataSource.readSnapshot), so
// every query sees the same data. "As of" rule: a member counts only when
// User.createdAt < asOf; every other row is reached through such a member and
// bounded by asOf on its own time column. Prisma DateTime columns are UTC
// timestamps without a zone, so each bound is converted explicitly and the
// result never depends on the session or API host time zone.
//
// Ends, from the billing writers (src/modules/billing):
// - Subscription: RevenueCat EXPIRATION, a refund or a restore without access
//   write status CANCELED and keep plan and currentPeriodEnd, so after a
//   refund currentPeriodEnd can still lie ahead. A plan that is not in force
//   ended at currentPeriodEnd when still ACTIVE (period passed without an
//   event), else at LEAST(currentPeriodEnd, updatedAt): the earlier of the
//   period end and the write that stopped it.
// - ExtraAccountSetSubscription (one row per member, ACTIVE | BILLING_ISSUE |
//   EXPIRED): an EXPIRED row keeps the period end of the ended product, which
//   lies ahead after a refund; lapsedAt records when access to the dropped
//   sets ended. Sets stopped counting at COALESCE(lapsedAt, LEAST(periodEnd,
//   updatedAt)) on an EXPIRED row, and at periodEnd on an ACTIVE or
//   BILLING_ISSUE row whose period passed without an event.
export const createPrismaRevenueSource = (prisma: PrismaClient): AdminRevenueSource => ({
  read: asOf => readSnapshot(prisma, () => asOf, async tx => {
    const utc = (date: Date) => Prisma.sql`timezone('UTC', ${date}::timestamptz)`;
    const at = utc(asOf);
    const in7 = utc(new Date(asOf.getTime() + 7 * dayMs));
    const in30 = utc(new Date(asOf.getTime() + 30 * dayMs));
    const ago30 = utc(new Date(asOf.getTime() - 30 * dayMs));
    const members = Prisma.sql`members AS MATERIALIZED (
      SELECT u.id AS "userId", u.email, u."displayName", s.plan::text AS plan, s."currentPeriodEnd" AS "periodEnd",
        COALESCE(s.status = 'ACTIVE' AND (s."currentPeriodEnd" IS NULL OR s."currentPeriodEnd" > ${at}) AND s.plan <> 'BASIC', false) AS paying,
        CASE WHEN s.status = 'ACTIVE' THEN s."currentPeriodEnd" ELSE LEAST(s."currentPeriodEnd", s."updatedAt") END AS "endedAt"
      FROM "User" u
      LEFT JOIN "Subscription" s ON s."userId" = u.id
      WHERE u."createdAt" < ${at}
    ), lapsed AS (
      SELECT * FROM members m
      WHERE NOT m.paying AND m.plan IS NOT NULL AND m.plan <> 'BASIC' AND m."endedAt" > ${ago30} AND m."endedAt" <= ${at}
    )`;

    const [totals] = await tx.$queryRaw<{ members: unknown }[]>(Prisma.sql`WITH ${members} SELECT count(*) AS members FROM members`);
    const byPlan = await tx.$queryRaw<{ plan: string; paying: unknown; due7: unknown; due30: unknown }[]>(Prisma.sql`
      WITH ${members}
      SELECT m.plan, count(*) AS paying,
        count(*) FILTER (WHERE m."periodEnd" > ${at} AND m."periodEnd" <= ${in7}) AS due7,
        count(*) FILTER (WHERE m."periodEnd" > ${at} AND m."periodEnd" <= ${in30}) AS due30
      FROM members m WHERE m.paying GROUP BY m.plan`);
    const lapsedByPlan = await tx.$queryRaw<{ plan: string; n: unknown }[]>(Prisma.sql`
      WITH ${members} SELECT l.plan, count(*) AS n FROM lapsed l GROUP BY l.plan`);
    const dueSoon = await tx.$queryRaw<RawMember[]>(Prisma.sql`
      WITH ${members}
      SELECT m."userId", m.email, m."displayName", m.plan, m."periodEnd" AS at FROM members m
      WHERE m.paying AND m."periodEnd" > ${at} AND m."periodEnd" <= ${in7}
      ORDER BY m."periodEnd" ASC, m."userId" ASC LIMIT ${Prisma.raw(String(revenueListLimit))}`);
    const lapsedRecently = await tx.$queryRaw<RawMember[]>(Prisma.sql`
      WITH ${members}
      SELECT l."userId", l.email, l."displayName", l.plan, l."endedAt" AS at FROM lapsed l
      ORDER BY l."endedAt" DESC, l."userId" ASC LIMIT ${Prisma.raw(String(revenueListLimit))}`);

    const extraActive = await tx.$queryRaw<{ boughtSets: unknown; members: unknown }[]>(Prisma.sql`
      WITH ${members}
      SELECT e."boughtSets", count(*) AS members
      FROM "ExtraAccountSetSubscription" e JOIN members m ON m."userId" = e."userId"
      WHERE e.status = 'ACTIVE' AND (e."periodEnd" IS NULL OR e."periodEnd" > ${at})
      GROUP BY e."boughtSets" ORDER BY e."boughtSets" ASC`);
    const [extra] = await tx.$queryRaw<{ billingIssue: unknown; notRenewing: unknown; expired30Days: unknown }[]>(Prisma.sql`
      WITH ${members}, sets AS (
        SELECT e.status, e."willRenew",
          (e.status IN ('ACTIVE', 'BILLING_ISSUE') AND (e."periodEnd" IS NULL OR e."periodEnd" > ${at})) AS counted,
          CASE WHEN e.status = 'EXPIRED' THEN COALESCE(e."lapsedAt", LEAST(e."periodEnd", e."updatedAt")) ELSE e."periodEnd" END AS "endedAt"
        FROM "ExtraAccountSetSubscription" e JOIN members m ON m."userId" = e."userId"
        WHERE e.status IN ('ACTIVE', 'BILLING_ISSUE', 'EXPIRED')
      )
      SELECT count(*) FILTER (WHERE s.counted AND s.status = 'BILLING_ISSUE') AS "billingIssue",
        count(*) FILTER (WHERE s.counted AND s.status = 'ACTIVE' AND NOT s."willRenew") AS "notRenewing",
        count(*) FILTER (WHERE NOT s.counted AND s."endedAt" > ${ago30} AND s."endedAt" <= ${at}) AS "expired30Days"
      FROM sets s`);

    // AdminTrialAccess keeps each member's latest trial; startsAt is when it was granted.
    const trialPlans = await tx.$queryRaw<{ plan: string; n: unknown }[]>(Prisma.sql`
      WITH ${members}
      SELECT t.plan::text AS plan, count(*) AS n
      FROM "AdminTrialAccess" t JOIN members m ON m."userId" = t."userId"
      WHERE t."revokedAt" IS NULL AND t."startsAt" <= ${at} AND t."expiresAt" > ${at}
      GROUP BY t.plan`);
    const [trials] = await tx.$queryRaw<Record<'activeNowPaying' | 'ended30Days' | 'ended30DaysPaying' | 'endedEver' | 'endedEverPaying', unknown>[]>(Prisma.sql`
      WITH ${members}, trials AS (
        SELECT m.paying, (t."revokedAt" IS NULL AND t."expiresAt" > ${at}) AS active,
          LEAST(t."expiresAt", t."revokedAt") AS "endedAt"
        FROM "AdminTrialAccess" t JOIN members m ON m."userId" = t."userId"
        WHERE t."startsAt" <= ${at}
      )
      SELECT count(*) FILTER (WHERE t.active AND t.paying) AS "activeNowPaying",
        count(*) FILTER (WHERE t."endedAt" > ${ago30} AND t."endedAt" <= ${at}) AS "ended30Days",
        count(*) FILTER (WHERE t."endedAt" > ${ago30} AND t."endedAt" <= ${at} AND t.paying) AS "ended30DaysPaying",
        count(*) FILTER (WHERE t."endedAt" <= ${at}) AS "endedEver",
        count(*) FILTER (WHERE t."endedAt" <= ${at} AND t.paying) AS "endedEverPaying"
      FROM trials t`);

    const paying = planCounts(byPlan.map(r => ({ plan: r.plan, n: r.paying })));
    const dueIn7Days = planCounts(byPlan.map(r => ({ plan: r.plan, n: r.due7 })));
    const dueIn30Days = planCounts(byPlan.map(r => ({ plan: r.plan, n: r.due30 })));
    return {
      asOf: asOf.toISOString(),
      members: count(totals?.members),
      paying, dueIn7Days, dueIn30Days,
      dueSoon: dueSoon.map(readMember),
      lapsed30Days: planCounts(lapsedByPlan),
      lapsedRecently: lapsedRecently.map(readMember),
      extraSets: {
        active: extraActive.map(r => {
          const boughtSets = count(r.boughtSets);
          if (boughtSets < 1) throw invalid('extra set quantity');
          return { boughtSets, members: count(r.members) };
        }),
        billingIssue: count(extra?.billingIssue), notRenewing: count(extra?.notRenewing), expired30Days: count(extra?.expired30Days)
      },
      trials: { activeNow: planCounts(trialPlans), activeNowPaying: count(trials?.activeNowPaying),
        ended30Days: count(trials?.ended30Days), ended30DaysPaying: count(trials?.ended30DaysPaying),
        endedEver: count(trials?.endedEver), endedEverPaying: count(trials?.endedEverPaying) }
    } satisfies RevenueSnapshot;
  })
});
