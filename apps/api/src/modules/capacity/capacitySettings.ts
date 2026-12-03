// Plan sales switches and capacity alert levels an owner saves on the admin
// "capacity and sales" page. Pure: the shape, the defaults (every plan open)
// and strict validation. The store lives in capacitySettingsStore.ts, the
// per-member sales rules in planSales.ts.
import { AdminError } from '../admin/trialAccess.js';
import type { PaidSubscriptionPlan } from '../subscriptions/subscriptionStore.js';

export const planSalesModes = ['OPEN', 'CLOSED', 'CAPPED'] as const;
export type PlanSalesMode = typeof planSalesModes[number];
export const extraAccountSetSalesModes = ['OPEN', 'CLOSED'] as const;
export type ExtraAccountSetSalesMode = typeof extraAccountSetSalesModes[number];
export const salesPlans = ['STARTER', 'PRO', 'BUSINESS'] as const satisfies readonly PaidSubscriptionPlan[];
export type SalesPlan = typeof salesPlans[number];
export type PlanSalesSetting = { mode: PlanSalesMode; cap: number | null };

export type CapacitySettings = {
  sales: Record<SalesPlan, PlanSalesSetting> & { EXTRA_ACCOUNT_SETS: { mode: ExtraAccountSetSalesMode } };
  alerts: {
    /** YouTube Shorts posts in 24 hours through the paid publisher. */
    youtubePaid: { watch: number; problem: number };
    /** YouTube Shorts a day the free publisher allows; problem is 100 %. */
    youtubeFree: { dailyCap: number; watchPercent: number };
    /** Free publisher credits a month; problem is 100 %. */
    freeCredits: { monthlyCredits: number; watchPercent: number };
    /** Posts in 24 hours on each of TikTok, Instagram Reels, Facebook Reels and Threads. */
    otherChannels: { watch: number; problem: number };
    failures: { watchCount: number; watchPercent: number; problemCount: number; problemPercent: number };
    /** A capped plan is WATCH from this share of its cap; full is PROBLEM. */
    planCapWatchPercent: number;
  };
};

const deepFreeze = <T>(value: T): T => {
  if (value && typeof value === 'object') {
    for (const child of Object.values(value)) deepFreeze(child);
    Object.freeze(value);
  }
  return value;
};

/** Used until an owner saves: nothing changes for members on deploy. */
export const defaultCapacitySettings: CapacitySettings = deepFreeze<CapacitySettings>({
  sales: {
    STARTER: { mode: 'OPEN', cap: null }, PRO: { mode: 'OPEN', cap: null }, BUSINESS: { mode: 'OPEN', cap: null },
    EXTRA_ACCOUNT_SETS: { mode: 'OPEN' }
  },
  alerts: {
    youtubePaid: { watch: 300, problem: 800 },
    youtubeFree: { dailyCap: 5, watchPercent: 80 },
    freeCredits: { monthlyCredits: 20, watchPercent: 80 },
    otherChannels: { watch: 1000, problem: 3000 },
    failures: { watchCount: 10, watchPercent: 10, problemCount: 30, problemPercent: 25 },
    planCapWatchPercent: 90
  }
});
export const cloneCapacitySettings = (settings: CapacitySettings): CapacitySettings => structuredClone(settings);

// ---- Validation: anything unexpected is ADMIN_CAPACITY_INVALID, unknown keys included.
const maxCount = 1_000_000;
const invalid = () => new AdminError('ADMIN_CAPACITY_INVALID', 400);
const record = (value: unknown, keys: readonly string[]): Record<string, unknown> => {
  if (!value || typeof value !== 'object' || Array.isArray(value) || Object.getPrototypeOf(value) !== Object.prototype) throw invalid();
  const own = Object.keys(value);
  if (own.length !== keys.length || own.some(key => !keys.includes(key))) throw invalid();
  return value as Record<string, unknown>;
};
const whole = (value: unknown, min: number, max: number) => {
  if (typeof value !== 'number' || !Number.isSafeInteger(value) || value < min || value > max) throw invalid();
  return value;
};
const count = (value: unknown) => whole(value, 1, maxCount);
const percent = (value: unknown) => whole(value, 1, 100);
const oneOf = <T extends string>(value: unknown, allowed: readonly T[]): T => {
  if (!allowed.includes(value as T)) throw invalid();
  return value as T;
};
const readPlanSales = (value: unknown): PlanSalesSetting => {
  const r = record(value, ['mode', 'cap']);
  const mode = oneOf(r.mode, planSalesModes);
  if (mode !== 'CAPPED') {
    if (r.cap !== null) throw invalid();
    return { mode, cap: null };
  }
  return { mode, cap: count(r.cap) };
};
const readLevels = (value: unknown) => {
  const r = record(value, ['watch', 'problem']);
  const levels = { watch: count(r.watch), problem: count(r.problem) };
  if (levels.watch >= levels.problem) throw invalid();
  return levels;
};

/** Strict validation; returns a fresh copy. */
export const readCapacitySettings = (value: unknown): CapacitySettings => {
  const r = record(value, ['sales', 'alerts']);
  const sales = record(r.sales, [...salesPlans, 'EXTRA_ACCOUNT_SETS']);
  const extraSets = record(sales.EXTRA_ACCOUNT_SETS, ['mode']);
  const alerts = record(r.alerts, ['youtubePaid', 'youtubeFree', 'freeCredits', 'otherChannels', 'failures', 'planCapWatchPercent']);
  const youtubeFree = record(alerts.youtubeFree, ['dailyCap', 'watchPercent']);
  const freeCredits = record(alerts.freeCredits, ['monthlyCredits', 'watchPercent']);
  const failures = record(alerts.failures, ['watchCount', 'watchPercent', 'problemCount', 'problemPercent']);
  const failureLevels = { watchCount: count(failures.watchCount), watchPercent: percent(failures.watchPercent),
    problemCount: count(failures.problemCount), problemPercent: percent(failures.problemPercent) };
  if (failureLevels.watchCount > failureLevels.problemCount || failureLevels.watchPercent > failureLevels.problemPercent) throw invalid();
  return {
    sales: {
      STARTER: readPlanSales(sales.STARTER), PRO: readPlanSales(sales.PRO), BUSINESS: readPlanSales(sales.BUSINESS),
      EXTRA_ACCOUNT_SETS: { mode: oneOf(extraSets.mode, extraAccountSetSalesModes) }
    },
    alerts: {
      youtubePaid: readLevels(alerts.youtubePaid),
      youtubeFree: { dailyCap: count(youtubeFree.dailyCap), watchPercent: percent(youtubeFree.watchPercent) },
      freeCredits: { monthlyCredits: count(freeCredits.monthlyCredits), watchPercent: percent(freeCredits.watchPercent) },
      otherChannels: readLevels(alerts.otherChannels),
      failures: failureLevels,
      planCapWatchPercent: percent(alerts.planCapWatchPercent)
    }
  };
};
