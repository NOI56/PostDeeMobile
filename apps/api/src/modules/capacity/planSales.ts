// Plan sales limits: whether a member may start buying a paid plan or extra
// account sets now. The owner closes or caps a plan on the admin "capacity
// and sales" page (capacitySettings.ts). A closed or full plan stops only a
// member moving up into it; a member who already pays for it (renewal,
// period switch, restore) or who moves down is never stopped, and a purchase
// the store already charged is never refused here. The cap is soft: the
// check runs before the store's payment sheet opens.
import { Prisma, type PrismaClient } from '@prisma/client';
import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';
import type { SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { salesPlans, type CapacitySettings, type SalesPlan } from './capacitySettings.js';
import type { CapacitySettingsState, CapacitySettingsStore } from './capacitySettingsStore.js';

export const salesProducts = [...salesPlans, 'EXTRA_ACCOUNT_SETS'] as const;
export type SalesProduct = typeof salesProducts[number];
export type PlanSalesReason = 'CLOSED' | 'FULL';
export type PlanSalesEntry = { open: boolean; reason: PlanSalesReason | null };
/** One member's view; carries no caps or counts. */
export type MemberPlanSales = Record<SalesProduct, PlanSalesEntry>;
export type SalesPlanCounts = Record<SalesPlan, number>;
/** Paying members per plan (the admin revenue page's rule) and active admin trials per plan. */
export type SalesCounts = { paying: SalesPlanCounts; trials: SalesPlanCounts };
export type SalesCountsReader = (now: Date) => Promise<SalesCounts>;

const rank: Record<SubscriptionPlan, number> = { BASIC: 0, STARTER: 1, PRO: 2, BUSINESS: 3 };
const openEntry = (): PlanSalesEntry => ({ open: true, reason: null });
const shut = (reason: PlanSalesReason): PlanSalesEntry => ({ open: false, reason });

export const emptySalesPlanCounts = (): SalesPlanCounts => ({ STARTER: 0, PRO: 0, BUSINESS: 0 });
/** Every product open: the answer without a sales service, and with the defaults. */
export const openPlanSales = (): MemberPlanSales =>
  ({ STARTER: openEntry(), PRO: openEntry(), BUSINESS: openEntry(), EXTRA_ACCOUNT_SETS: openEntry() });

/** The sales rules for a member whose purchased plan (trial-only = BASIC) is purchasedPlan. */
export const evaluatePlanSales = ({ purchasedPlan, settings, paying }: {
  purchasedPlan: SubscriptionPlan; settings: Pick<CapacitySettings, 'sales'>; paying: SalesPlanCounts;
}): MemberPlanSales => {
  const entry = (plan: SalesPlan): PlanSalesEntry => {
    const { mode, cap } = settings.sales[plan];
    if (mode === 'OPEN' || rank[purchasedPlan] >= rank[plan]) return openEntry();
    if (mode === 'CLOSED') return shut('CLOSED');
    return cap !== null && paying[plan] >= cap ? shut('FULL') : openEntry();
  };
  return { STARTER: entry('STARTER'), PRO: entry('PRO'), BUSINESS: entry('BUSINESS'),
    EXTRA_ACCOUNT_SETS: settings.sales.EXTRA_ACCOUNT_SETS.mode === 'OPEN' ? openEntry() : shut('CLOSED') };
};

// ---- POST /billing/purchase-readiness
/** A missing plan is null; any other value that is not a sales product is refused (PURCHASE_PLAN_INVALID). */
export const readPurchasePlan = (value: unknown): { ok: true; plan: SalesProduct | null } | { ok: false } =>
  value === undefined ? { ok: true, plan: null }
    : salesProducts.includes(value as SalesProduct) ? { ok: true, plan: value as SalesProduct } : { ok: false };

export const planSalesMessages = {
  PLAN_SALES_CLOSED: 'New sign-ups for this plan are paused.',
  PLAN_SALES_FULL: 'This plan is full for now.',
  PURCHASE_PLAN_INVALID: 'Unknown plan.'
} as const;
export type PurchaseSalesRefusal =
  | { code: 'PLAN_SALES_CLOSED' | 'PLAN_SALES_FULL'; plan: SalesProduct | null }
  | { code: 'BUSINESS_PLAN_UNAVAILABLE' };

/**
 * Builds that send salesProtocol: 1 name the plan and get PLAN_SALES_CLOSED
 * or PLAN_SALES_FULL. Installed builds name only Business (they keep
 * BUSINESS_PLAN_UNAVAILABLE) and send no plan for Starter, Pro and extra
 * sets: a member who pays for nothing can then only be buying Starter or Pro,
 * so they are refused when neither is open; anyone else is allowed.
 */
export const readPurchaseSalesRefusal = ({ plan, salesProtocol, purchasedPlan, sales }: {
  plan: SalesProduct | null; salesProtocol: unknown; purchasedPlan: SubscriptionPlan; sales: MemberPlanSales;
}): PurchaseSalesRefusal | null => {
  if (plan === null) {
    return purchasedPlan === 'BASIC' && !sales.STARTER.open && !sales.PRO.open ? { code: 'PLAN_SALES_CLOSED', plan: null } : null;
  }
  const entry = sales[plan];
  if (entry.open) return null;
  if (salesProtocol !== 1 && plan === 'BUSINESS') return { code: 'BUSINESS_PLAN_UNAVAILABLE' };
  return { code: entry.reason === 'FULL' ? 'PLAN_SALES_FULL' : 'PLAN_SALES_CLOSED', plan };
};

// ---- Counts
/** Zeros unless counts are given: the answer without a database. */
export const createMemorySalesCountsReader = (counts?: SalesCounts | ((now: Date) => SalesCounts)): SalesCountsReader =>
  async now => structuredClone(typeof counts === 'function' ? counts(now)
    : counts ?? { paying: emptySalesPlanCounts(), trials: emptySalesPlanCounts() });

const readCount = (value: unknown) => {
  const parsed = Number(value ?? 0);
  if (!Number.isSafeInteger(parsed) || parsed < 0) throw new Error('Sales count read returned an invalid number');
  return parsed;
};

// Paying members use the admin revenue page's rule (adminRevenueStore.ts): a
// Subscription that is ACTIVE, not BASIC, and not past currentPeriodEnd, of a
// User created before now. Admin trials (AdminTrialAccess) are not paying
// members; active ones are counted on their own. Prisma DateTime columns are
// UTC timestamps without a zone, so the bound is converted explicitly.
export const createPrismaSalesCountsReader = (prisma: Pick<PrismaClient, '$queryRaw'>): SalesCountsReader => async now => {
  const at = Prisma.sql`timezone('UTC', ${now}::timestamptz)`;
  const rows = await prisma.$queryRaw<{ kind: string; plan: string; n: unknown }[]>(Prisma.sql`
    SELECT 'paying' AS kind, s.plan::text AS plan, count(*) AS n
    FROM "Subscription" s JOIN "User" u ON u.id = s."userId"
    WHERE u."createdAt" < ${at} AND s.status = 'ACTIVE' AND s.plan <> 'BASIC'
      AND (s."currentPeriodEnd" IS NULL OR s."currentPeriodEnd" > ${at})
    GROUP BY s.plan
    UNION ALL
    SELECT 'trial' AS kind, t.plan::text AS plan, count(*) AS n
    FROM "AdminTrialAccess" t JOIN "User" u ON u.id = t."userId"
    WHERE u."createdAt" < ${at} AND t."revokedAt" IS NULL AND t."startsAt" <= ${at} AND t."expiresAt" > ${at}
    GROUP BY t.plan`);
  const counts: SalesCounts = { paying: emptySalesPlanCounts(), trials: emptySalesPlanCounts() };
  for (const row of rows) {
    if (!salesPlans.includes(row.plan as SalesPlan)) throw new Error('Sales count read returned an unknown plan');
    if (row.kind !== 'paying' && row.kind !== 'trial') throw new Error('Sales count read returned an unknown kind');
    counts[row.kind === 'paying' ? 'paying' : 'trials'][row.plan as SalesPlan] += readCount(row.n);
  }
  return counts;
};

// ---- Service (one per process)
export type PlanSalesService = {
  readForMember: (purchasedPlan: SubscriptionPlan) => Promise<MemberPlanSales>;
  readSettings: () => Promise<CapacitySettingsState>;
  /** fresh skips the cache and refills it. */
  readCounts: (options?: { fresh?: boolean }) => Promise<SalesCounts>;
  /** Clears the settings and counts at once (after an owner saves). */
  invalidate: () => void;
};

// Shares one load between concurrent callers. A failed load is not kept, and
// a load started before clear() never refills the cache.
const createCache = <T>(load: () => Promise<T>, ttlMs: number, now: () => Date) => {
  let entry: { at: number; value: Promise<T> } | null = null;
  return {
    read: (fresh = false): Promise<T> => {
      const at = now().getTime();
      if (!fresh && entry && at >= entry.at && at - entry.at < ttlMs) return entry.value;
      const current = { at, value: load() };
      entry = current;
      current.value.catch(() => { if (entry === current) entry = null; });
      return current.value;
    },
    clear: () => { entry = null; }
  };
};

/**
 * Settings are kept up to 30 seconds and counts up to 60 seconds per
 * process. Counts are read only while a plan is capped.
 */
export const createPlanSalesService = ({ settings, readCounts, now = () => new Date(), settingsTtlMs = 30_000, countsTtlMs = 60_000 }: {
  settings: Pick<CapacitySettingsStore, 'read'>; readCounts: SalesCountsReader; now?: () => Date;
  settingsTtlMs?: number; countsTtlMs?: number;
}): PlanSalesService => {
  const settingsCache = createCache(() => settings.read(), settingsTtlMs, now);
  const countsCache = createCache(() => readCounts(now()), countsTtlMs, now);
  return {
    readForMember: async purchasedPlan => {
      const state = await settingsCache.read();
      const capped = salesPlans.some(plan => state.settings.sales[plan].mode === 'CAPPED');
      const paying = capped ? (await countsCache.read()).paying : emptySalesPlanCounts();
      return evaluatePlanSales({ purchasedPlan, settings: state.settings, paying });
    },
    readSettings: async () => structuredClone(await settingsCache.read()),
    readCounts: async ({ fresh = false } = {}) => structuredClone(await countsCache.read(fresh)),
    invalidate: () => {
      settingsCache.clear();
      countsCache.clear();
    }
  };
};

/**
 * For member-facing callers (the subscription answer, purchase readiness and
 * extra-sets eligibility): a failed read must never break the plan screen or
 * block a purchase, so every product counts as open and the error is
 * reported without member data. Admin pages read the service directly and
 * still see the error. No service means every product is open.
 */
export const readMemberPlanSalesOrOpen = async (planSales: Pick<PlanSalesService, 'readForMember'> | undefined,
  purchasedPlan: SubscriptionPlan, operation: string): Promise<MemberPlanSales> => {
  if (!planSales) return openPlanSales();
  try {
    return await planSales.readForMember(purchasedPlan);
  } catch (error) {
    console.error('Plan sales could not be read; every plan counts as open', { operation });
    reportMonitoringError(error, { operation });
    return openPlanSales();
  }
};
