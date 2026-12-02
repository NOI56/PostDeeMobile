// Revenue estimate for the owner-only admin page. Pure: types, the report
// arithmetic and the Thai notes; no database and no clock (the caller passes
// the snapshot read at asOf). The store is adminRevenueStore.ts, the route
// adminRevenueRoutes.ts. Prices, VAT, the store fee and the exchange rate are
// the cost page's saved settings, so both pages always agree. Every figure is
// an estimate at reference prices, never what the app stores paid out.
import { extraSetsPriceThb, netOfVatAndStoreFee, type CostSettings } from './adminCosts.js';

export const revenuePlans = ['STARTER', 'PRO', 'BUSINESS'] as const;
export type RevenuePlan = typeof revenuePlans[number];
export type RevenuePlanCounts = Record<RevenuePlan, number>;
/** at = Subscription.currentPeriodEnd as ISO (for a lapsed member: when the purchased plan ended). */
export type RevenueMember = { userId: string; email: string; displayName: string | null; plan: RevenuePlan; at: string };
export type RevenueSnapshot = {
  asOf: string;
  /** User rows created before asOf. */
  members: number;
  /** Purchased plan in force at asOf. */
  paying: RevenuePlanCounts;
  /** Of paying: currentPeriodEnd in (asOf, asOf + 7 d]. */
  dueIn7Days: RevenuePlanCounts;
  /** Of paying: currentPeriodEnd in (asOf, asOf + 30 d]. */
  dueIn30Days: RevenuePlanCounts;
  /** The dueIn7Days members, earliest end first, at most 20. */
  dueSoon: RevenueMember[];
  /** Purchased plan (not BASIC) not in force at asOf that ended in (asOf - 30 d, asOf]. */
  lapsed30Days: RevenuePlanCounts;
  /** Those members, latest end first, at most 20. */
  lapsedRecently: RevenueMember[];
  extraSets: {
    /** Status ACTIVE and (periodEnd null or > asOf), by boughtSets ascending. */
    active: { boughtSets: number; members: number }[];
    /** Status BILLING_ISSUE and (periodEnd null or > asOf). */
    billingIssue: number;
    /** Of active: willRenew = false. */
    notRenewing: number;
    /** Bought sets that stopped counting in (asOf - 30 d, asOf]. */
    expired30Days: number;
  };
  trials: {
    /** Trial in force at asOf, by trial plan. */
    activeNow: RevenuePlanCounts;
    /** Of those members: purchased plan in force. */
    activeNowPaying: number;
    /** Latest trial ended (LEAST(expiresAt, revokedAt)) in (asOf - 30 d, asOf]. */
    ended30Days: number;
    ended30DaysPaying: number;
    /** Latest trial ended at or before asOf. */
    endedEver: number;
    endedEverPaying: number;
  };
};
export type RevenuePricedMember = RevenueMember & { priceThb: number };
export type RevenueFigures = {
  members: { total: number; paying: number; payingPercent: number | null };
  monthly: {
    grossThb: number; netThb: number; netUsd: number;
    plansGrossThb: number; plansNetThb: number;
    extraSetsGrossThb: number; extraSetsNetThb: number;
    netPerPayingThb: number | null;
    /** netThb x 12: a run rate, not a forecast. */
    yearlyNetThb: number;
  };
  plans: { plan: RevenuePlan; members: number; priceThb: number; grossThb: number; netThb: number; sharePercent: number | null;
    dueIn7Days: number; dueIn30Days: number; lapsed30Days: number }[];
  extraSets: { members: number; sets: number; grossThb: number; netThb: number; billingIssue: number; notRenewing: number; expired30Days: number };
  dueSoon: { members7Days: number; grossThb7Days: number; members30Days: number; grossThb30Days: number; list: RevenuePricedMember[] };
  lapsed: { members30Days: number; grossThb30Days: number; list: RevenuePricedMember[] };
  trials: { activeNow: number; activeByPlan: RevenuePlanCounts; activeNowPaying: number;
    ended30Days: number; ended30DaysPaying: number; conversion30DaysPercent: number | null;
    endedEver: number; endedEverPaying: number; conversionEverPercent: number | null };
  notes: string[];
};

export const revenueReportNotes: readonly string[] = Object.freeze([
  'รายได้เป็นประมาณการจากจำนวนสมาชิกที่แพ็กเกจยังใช้งานได้ คูณราคาอ้างอิงของประเทศไทย ไม่ใช่ยอดเงินที่ร้านค้าแอปโอนให้จริง ยอดจริงดูได้ที่แดชบอร์ดของร้านค้าแอป',
  'ราคา VAT ค่าธรรมเนียมร้านค้า และอัตราแลกเปลี่ยน ใช้ค่าที่ตั้งไว้ในหน้า "ต้นทุนและกำไร"',
  'ระบบยังไม่แยกแพ็กเกจรายปี การซื้อจากต่างประเทศ และการซื้อทดสอบ ทุกแพ็กเกจจึงคิดเป็นราคารายเดือนของประเทศไทย',
  'รอบบิลที่จะถึงคือวันที่สิทธิ์รอบปัจจุบันสิ้นสุด ระบบไม่รู้ว่าสมาชิกปิดการต่ออายุอัตโนมัติไว้หรือไม่',
  'สิทธิ์ทดลองที่ผู้ดูแลให้ไม่นับเป็นรายได้ การเปลี่ยนมาจ่ายเงินนับจากสมาชิกที่สิทธิ์ทดลองล่าสุดสิ้นสุดแล้วและมีแพ็กเกจที่ซื้อใช้งานอยู่ตอนนี้',
  'ชุดบัญชีเสริมที่มีปัญหาการชำระเงินยังไม่นับเป็นรายได้'
]);

export const emptyRevenuePlanCounts = (): RevenuePlanCounts => ({ STARTER: 0, PRO: 0, BUSINESS: 0 });
/** A service without members; the memory source of a server without a database. */
export const emptyRevenueSnapshot = (asOf: string): RevenueSnapshot => ({
  asOf, members: 0, paying: emptyRevenuePlanCounts(), dueIn7Days: emptyRevenuePlanCounts(), dueIn30Days: emptyRevenuePlanCounts(),
  dueSoon: [], lapsed30Days: emptyRevenuePlanCounts(), lapsedRecently: [],
  extraSets: { active: [], billingIssue: 0, notRenewing: 0, expired30Days: 0 },
  trials: { activeNow: emptyRevenuePlanCounts(), activeNowPaying: 0, ended30Days: 0, ended30DaysPaying: 0, endedEver: 0, endedEverPaying: 0 }
});

// Same rounding as the cost report: money to 2 decimals (satang), -0 folded.
const round = (value: number, digits: number) => {
  const factor = 10 ** digits;
  const rounded = Math.round(value * factor) / factor;
  return rounded === 0 ? 0 : rounded;
};
const money = (value: number) => round(value, 2);
const percent = (part: number, whole: number) => whole > 0 ? round(part / whole * 100, 2) : null;
const total = (counts: RevenuePlanCounts) => revenuePlans.reduce((sum, plan) => sum + counts[plan], 0);
const assertFinite = (value: unknown, path = 'report'): void => {
  if (typeof value === 'number' && !Number.isFinite(value)) throw new Error(`Revenue report produced a non-finite number at ${path}`);
  if (value && typeof value === 'object') for (const [key, inner] of Object.entries(value)) assertFinite(inner, `${path}.${key}`);
};

export const computeRevenueReport = (settings: CostSettings, snapshot: RevenueSnapshot): RevenueFigures => {
  const price = (plan: RevenuePlan) => settings.planPriceThb[plan];
  const net = (priceThb: number) => netOfVatAndStoreFee(settings, priceThb);
  const grossOf = (counts: RevenuePlanCounts) => revenuePlans.reduce((sum, plan) => sum + counts[plan] * price(plan), 0);
  const priced = (list: readonly RevenueMember[]): RevenuePricedMember[] => list.map(m => ({ ...m, priceThb: price(m.plan) }));

  // Plans: members whose purchased plan is in force, at the reference price.
  const plansGrossThb = grossOf(snapshot.paying);
  const plansNetThb = revenuePlans.reduce((sum, plan) => sum + snapshot.paying[plan] * net(price(plan)), 0);
  // Extra sets: active subscriptions only; billing problems are not revenue yet.
  const setsPrice = (boughtSets: number) => extraSetsPriceThb(boughtSets) ?? 0;
  const active = snapshot.extraSets.active;
  const extraSetsGrossThb = active.reduce((sum, group) => sum + group.members * setsPrice(group.boughtSets), 0);
  const extraSetsNetThb = active.reduce((sum, group) => sum + group.members * net(setsPrice(group.boughtSets)), 0);
  const grossThb = plansGrossThb + extraSetsGrossThb;
  const netThb = plansNetThb + extraSetsNetThb;
  const paying = total(snapshot.paying);

  const t = snapshot.trials;
  const figures: RevenueFigures = {
    members: { total: snapshot.members, paying, payingPercent: percent(paying, snapshot.members) },
    monthly: { grossThb: money(grossThb), netThb: money(netThb), netUsd: money(netThb / settings.thbPerUsd),
      plansGrossThb: money(plansGrossThb), plansNetThb: money(plansNetThb),
      extraSetsGrossThb: money(extraSetsGrossThb), extraSetsNetThb: money(extraSetsNetThb),
      netPerPayingThb: paying > 0 ? money(netThb / paying) : null, yearlyNetThb: money(netThb * 12) },
    plans: revenuePlans.map(plan => {
      const members = snapshot.paying[plan];
      const planNet = members * net(price(plan));
      return { plan, members, priceThb: price(plan), grossThb: money(members * price(plan)), netThb: money(planNet),
        sharePercent: plansNetThb > 0 ? round(planNet / plansNetThb * 100, 2) : null,
        dueIn7Days: snapshot.dueIn7Days[plan], dueIn30Days: snapshot.dueIn30Days[plan], lapsed30Days: snapshot.lapsed30Days[plan] };
    }),
    extraSets: { members: active.reduce((sum, group) => sum + group.members, 0),
      sets: active.reduce((sum, group) => sum + group.members * group.boughtSets, 0),
      grossThb: money(extraSetsGrossThb), netThb: money(extraSetsNetThb), billingIssue: snapshot.extraSets.billingIssue,
      notRenewing: snapshot.extraSets.notRenewing, expired30Days: snapshot.extraSets.expired30Days },
    dueSoon: { members7Days: total(snapshot.dueIn7Days), grossThb7Days: money(grossOf(snapshot.dueIn7Days)),
      members30Days: total(snapshot.dueIn30Days), grossThb30Days: money(grossOf(snapshot.dueIn30Days)), list: priced(snapshot.dueSoon) },
    lapsed: { members30Days: total(snapshot.lapsed30Days), grossThb30Days: money(grossOf(snapshot.lapsed30Days)),
      list: priced(snapshot.lapsedRecently) },
    trials: { activeNow: total(t.activeNow), activeByPlan: { ...t.activeNow }, activeNowPaying: t.activeNowPaying,
      ended30Days: t.ended30Days, ended30DaysPaying: t.ended30DaysPaying, conversion30DaysPercent: percent(t.ended30DaysPaying, t.ended30Days),
      endedEver: t.endedEver, endedEverPaying: t.endedEverPaying, conversionEverPercent: percent(t.endedEverPaying, t.endedEver) },
    notes: [...revenueReportNotes]
  };
  assertFinite(figures);
  return figures;
};
