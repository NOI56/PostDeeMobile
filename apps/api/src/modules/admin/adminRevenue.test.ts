import { describe, expect, it } from 'vitest';
import { defaultCostSettings, extraSetsPriceThb, netOfVatAndStoreFee, type CostSettings } from './adminCosts.js';
import { computeRevenueReport, emptyRevenueSnapshot, revenueReportNotes, type RevenueMember, type RevenueSnapshot } from './adminRevenue.js';

const asOf = '2026-12-02T08:00:00.000Z';
// Round prices so every figure can be checked by hand: net is exactly half the gross.
const simple = (): CostSettings => ({ ...structuredClone(defaultCostSettings), thbPerUsd: 40, vatPercent: 0, storeFeePercent: 50,
  planPriceThb: { STARTER: 100, PRO: 200, BUSINESS: 400 } });
const member = (userId: string, plan: RevenueMember['plan'], at: string): RevenueMember =>
  ({ userId, email: `${userId}@example.com`, displayName: userId === 'u-due' ? 'Due' : null, plan, at });
const snapshot = (): RevenueSnapshot => ({
  asOf, members: 10,
  paying: { STARTER: 2, PRO: 1, BUSINESS: 1 },
  dueIn7Days: { STARTER: 1, PRO: 0, BUSINESS: 0 },
  dueIn30Days: { STARTER: 1, PRO: 1, BUSINESS: 0 },
  dueSoon: [member('u-due', 'STARTER', '2026-12-05T00:00:00.000Z')],
  lapsed30Days: { STARTER: 0, PRO: 2, BUSINESS: 1 },
  lapsedRecently: [member('u-l1', 'PRO', '2026-12-01T00:00:00.000Z'), member('u-l2', 'BUSINESS', '2026-11-20T00:00:00.000Z'),
    member('u-l3', 'PRO', '2026-11-10T00:00:00.000Z')],
  extraSets: { active: [{ boughtSets: 1, members: 2 }, { boughtSets: 3, members: 1 }], billingIssue: 1, notRenewing: 1, expired30Days: 2 },
  trials: { activeNow: { STARTER: 0, PRO: 2, BUSINESS: 1 }, activeNowPaying: 1, ended30Days: 4, ended30DaysPaying: 1,
    endedEver: 6, endedEverPaying: 2 }
});
const numbersIn = (value: unknown): number[] => typeof value === 'number' ? [value]
  : value && typeof value === 'object' ? Object.values(value).flatMap(numbersIn) : [];

describe('shared price helpers', () => {
  it('takes VAT out of a VAT-inclusive price, then the store fee', () => {
    expect(netOfVatAndStoreFee({ vatPercent: 7, storeFeePercent: 15 }, 107)).toBeCloseTo(85, 10);
    expect(netOfVatAndStoreFee({ vatPercent: 0, storeFeePercent: 0 }, 199)).toBe(199);
    expect(netOfVatAndStoreFee({ vatPercent: 7, storeFeePercent: 100 }, 199)).toBe(0);
  });
  it('prices bought extra sets by the catalog and caps at the largest product', () => {
    expect([1, 2, 3, 9].map(extraSetsPriceThb)).toEqual([99, 188, 267, 741]);
    expect(extraSetsPriceThb(12)).toBe(741);
    expect(extraSetsPriceThb(0)).toBeNull();
    expect(extraSetsPriceThb(-1)).toBeNull();
  });
});

describe('revenue report arithmetic', () => {
  it('adds plans and extra sets at reference prices and splits them per plan', () => {
    const r = computeRevenueReport(simple(), snapshot());
    expect(r.members).toEqual({ total: 10, paying: 4, payingPercent: 40 });
    // Plans 2x100 + 200 + 400 = 800; extra sets 2x99 + 267 = 465.
    expect(r.monthly).toEqual({ grossThb: 1265, netThb: 632.5, netUsd: 15.81, plansGrossThb: 800, plansNetThb: 400,
      extraSetsGrossThb: 465, extraSetsNetThb: 232.5, netPerPayingThb: 158.13, yearlyNetThb: 7590 });
    expect(r.plans).toEqual([
      { plan: 'STARTER', members: 2, priceThb: 100, grossThb: 200, netThb: 100, sharePercent: 25, dueIn7Days: 1, dueIn30Days: 1, lapsed30Days: 0 },
      { plan: 'PRO', members: 1, priceThb: 200, grossThb: 200, netThb: 100, sharePercent: 25, dueIn7Days: 0, dueIn30Days: 1, lapsed30Days: 2 },
      { plan: 'BUSINESS', members: 1, priceThb: 400, grossThb: 400, netThb: 200, sharePercent: 50, dueIn7Days: 0, dueIn30Days: 0, lapsed30Days: 1 }
    ]);
    expect(r.extraSets).toEqual({ members: 3, sets: 5, grossThb: 465, netThb: 232.5, billingIssue: 1, notRenewing: 1, expired30Days: 2 });
  });
  it('prices due and lapsed members by their plan and keeps the lists in order', () => {
    const r = computeRevenueReport(simple(), snapshot());
    expect(r.dueSoon).toEqual({ members7Days: 1, grossThb7Days: 100, members30Days: 2, grossThb30Days: 300,
      list: [{ ...member('u-due', 'STARTER', '2026-12-05T00:00:00.000Z'), priceThb: 100 }] });
    expect(r.lapsed.members30Days).toBe(3);
    expect(r.lapsed.grossThb30Days).toBe(800);
    expect(r.lapsed.list.map(m => [m.userId, m.priceThb])).toEqual([['u-l1', 200], ['u-l2', 400], ['u-l3', 200]]);
  });
  it('turns trials into conversion percents', () => {
    expect(computeRevenueReport(simple(), snapshot()).trials).toEqual({ activeNow: 3, activeByPlan: { STARTER: 0, PRO: 2, BUSINESS: 1 },
      activeNowPaying: 1, ended30Days: 4, ended30DaysPaying: 1, conversion30DaysPercent: 25,
      endedEver: 6, endedEverPaying: 2, conversionEverPercent: 33.33 });
  });
  it('uses the saved VAT and store fee with the default prices', () => {
    const s = { ...snapshot(), paying: { STARTER: 1, PRO: 0, BUSINESS: 0 }, extraSets: { ...snapshot().extraSets, active: [] } };
    const r = computeRevenueReport(defaultCostSettings, s);
    const net = netOfVatAndStoreFee(defaultCostSettings, 199);
    expect(r.monthly).toMatchObject({ grossThb: 199, plansNetThb: 158.08, netThb: 158.08, netUsd: 4.65,
      yearlyNetThb: Math.round(net * 12 * 100) / 100, extraSetsGrossThb: 0, extraSetsNetThb: 0 });
    expect(r.plans[0]).toMatchObject({ priceThb: 199, netThb: 158.08, sharePercent: 100 });
  });
  it('prices more bought sets than the largest product at the largest price', () => {
    const s = { ...snapshot(), extraSets: { active: [{ boughtSets: 12, members: 2 }], billingIssue: 0, notRenewing: 0, expired30Days: 0 } };
    expect(computeRevenueReport(simple(), s).extraSets).toMatchObject({ members: 2, sets: 24, grossThb: 1482, netThb: 741 });
  });
  it('reports a service with no members with nulls only where the spec allows them', () => {
    const r = computeRevenueReport(simple(), emptyRevenueSnapshot(asOf));
    expect(r.members).toEqual({ total: 0, paying: 0, payingPercent: null });
    expect(r.monthly).toEqual({ grossThb: 0, netThb: 0, netUsd: 0, plansGrossThb: 0, plansNetThb: 0, extraSetsGrossThb: 0,
      extraSetsNetThb: 0, netPerPayingThb: null, yearlyNetThb: 0 });
    expect(r.plans.map(p => [p.plan, p.members, p.sharePercent])).toEqual([['STARTER', 0, null], ['PRO', 0, null], ['BUSINESS', 0, null]]);
    expect(r.extraSets).toEqual({ members: 0, sets: 0, grossThb: 0, netThb: 0, billingIssue: 0, notRenewing: 0, expired30Days: 0 });
    expect(r.dueSoon).toEqual({ members7Days: 0, grossThb7Days: 0, members30Days: 0, grossThb30Days: 0, list: [] });
    expect(r.lapsed).toEqual({ members30Days: 0, grossThb30Days: 0, list: [] });
    expect(r.trials).toMatchObject({ activeNow: 0, conversion30DaysPercent: null, conversionEverPercent: null });
    expect(numbersIn(r).every(n => Number.isFinite(n) && !Object.is(n, -0))).toBe(true);
  });
  it('keeps members who are all on the free plan at 0% paying, and a zero plan price out of the shares', () => {
    const r = computeRevenueReport({ ...simple(), planPriceThb: { STARTER: 0, PRO: 0, BUSINESS: 0 } },
      { ...emptyRevenueSnapshot(asOf), members: 3, paying: { STARTER: 1, PRO: 0, BUSINESS: 0 } });
    expect(r.members.payingPercent).toBeCloseTo(33.33, 10);
    expect(r.plans[0]).toMatchObject({ members: 1, netThb: 0, sharePercent: null });
    expect(r.monthly.netPerPayingThb).toBe(0);
    expect(computeRevenueReport(simple(), { ...emptyRevenueSnapshot(asOf), members: 5 }).members.payingPercent).toBe(0);
  });
  it('returns the notes in order and never changes its inputs', () => {
    const settings = simple(); const s = snapshot();
    const before = JSON.stringify([settings, s]);
    const r = computeRevenueReport(settings, s);
    expect(JSON.stringify([settings, s])).toBe(before);
    expect(r.notes).toEqual([...revenueReportNotes]);
    expect(r.notes).not.toBe(revenueReportNotes);
    expect(revenueReportNotes).toHaveLength(6);
    expect(revenueReportNotes[0]).toBe('รายได้เป็นประมาณการจากจำนวนสมาชิกที่แพ็กเกจยังใช้งานได้ คูณราคาอ้างอิงของประเทศไทย ไม่ใช่ยอดเงินที่ร้านค้าแอปโอนให้จริง ยอดจริงดูได้ที่แดชบอร์ดของร้านค้าแอป');
    expect(revenueReportNotes[5]).toBe('ชุดบัญชีเสริมที่มีปัญหาการชำระเงินยังไม่นับเป็นรายได้');
    expect(r.dueSoon.list[0]).not.toBe(s.dueSoon[0]);
  });
  it('refuses to produce a non-finite figure', () => {
    expect(() => computeRevenueReport(simple(), { ...snapshot(), members: Number.NaN })).toThrow(/non-finite/);
  });
  it('gives an empty snapshot with every count at zero', () => {
    expect(emptyRevenueSnapshot(asOf)).toEqual({ asOf, members: 0, paying: { STARTER: 0, PRO: 0, BUSINESS: 0 },
      dueIn7Days: { STARTER: 0, PRO: 0, BUSINESS: 0 }, dueIn30Days: { STARTER: 0, PRO: 0, BUSINESS: 0 }, dueSoon: [],
      lapsed30Days: { STARTER: 0, PRO: 0, BUSINESS: 0 }, lapsedRecently: [],
      extraSets: { active: [], billingIssue: 0, notRenewing: 0, expired30Days: 0 },
      trials: { activeNow: { STARTER: 0, PRO: 0, BUSINESS: 0 }, activeNowPaying: 0, ended30Days: 0, ended30DaysPaying: 0, endedEver: 0, endedEverPaying: 0 } });
  });
});
