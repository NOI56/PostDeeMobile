// Cost and profit estimate for the owner-only admin page. Pure: settings
// validation, the UTC month rule and the report arithmetic. Stores and SQL
// live in adminCostStore.ts, routes in adminCostRoutes.ts. Every figure is an
// estimate from recorded usage and the amounts an owner typed, never an invoice.
import { extraAccountSetProducts } from '../billing/extraAccountSetCatalog.js';
import { AdminError } from './trialAccess.js';

export const costBases = ['FIXED', 'CAPTION_CREDITS', 'FREE_DELIVERIES', 'UPLOAD_BYTES', 'BOT_REPLIES'] as const;
export type CostBasis = typeof costBases[number];
export const costCurrencies = ['USD', 'THB'] as const;
export type CostCurrency = typeof costCurrencies[number];
export type CostLine = { id: string; label: string; amount: number | null; currency: CostCurrency; basis: CostBasis };
export type CostSettings = {
  thbPerUsd: number;
  storeFeePercent: number;
  vatPercent: number;
  planPriceThb: { STARTER: number; PRO: number; BUSINESS: number };
  postingProvider: { baseMonthlyUsd: number | null; includedGroups: number | null; extraGroupUsd: number | null };
  lines: CostLine[];
};
export const costPlans = ['BASIC', 'STARTER', 'PRO', 'BUSINESS'] as const;
export type CostPlan = typeof costPlans[number];
export type CostUsageRow = {
  userId: string; email: string; displayName: string | null;
  /** Purchased plan now; an admin trial does not change it. */
  plan: CostPlan;
  active: boolean;
  groups: number; extraSets: number; captionCredits: number;
  freeDeliveries: number; paidDeliveries: number; uploadBytes: number; botReplies: number;
};
export type CostMonth = { month: string; currentMonth: boolean; from: Date; until: Date };
type Money = number | null;
export type CostLineReport = { id: string; label: string; basis: CostBasis; amountThb: Money; amountUsd: Money;
  units: number | null; perUnitThb: Money; allocated: 'USAGE' | 'FIXED' };
export type CostPlanReport = { plan: CostPlan; members: number; active: number; usageCostThb: number; revenueThb: number;
  contributionThb: number; usageCostPerMemberThb: Money; revenuePerMemberThb: Money; contributionPerMemberThb: Money };
export type CostTopMember = { userId: string; email: string; displayName: string | null; plan: CostPlan; groups: number;
  captionCredits: number; freeDeliveries: number; paidDeliveries: number; uploadGb: number; botReplies: number;
  usageCostThb: number; revenueThb: number; contributionThb: number };
export type CostReportFigures = {
  missing: string[];
  members: { total: number; active: number; paying: number };
  totals: { costThb: number; costUsd: number; fixedCostThb: number; usageCostThb: number; revenueThb: number; profitThb: number;
    costPerMemberThb: Money; costPerActiveThb: Money; costPerPayingThb: Money };
  breakEven: { payingNow: number; payingNeeded: number | null; contributionPerPayingThb: Money;
    reason: 'NO_PAYING_MEMBERS' | 'NEGATIVE_CONTRIBUTION' | null };
  provider: { groupsUsed: number; includedGroups: number | null; extraGroups: number; baseThb: Money; extraThb: Money;
    averagePerGroupThb: Money; extraGroupThb: Money; freeDeliveries: number; paidDeliveries: number };
  lines: CostLineReport[];
  plans: CostPlanReport[];
  top: CostTopMember[];
  lossMakingPaying: number;
  notes: string[];
};

export const costReportNotes: readonly string[] = Object.freeze([
  'ตัวเลขทั้งหมดเป็นประมาณการจากการใช้งานที่บันทึกไว้และยอดที่เจ้าของระบบกรอก ไม่ใช่ใบแจ้งหนี้',
  'รายได้คิดจากราคาอ้างอิงของประเทศไทยหลังหัก VAT และค่าธรรมเนียมร้านค้า ราคาจริงในแต่ละประเทศอาจต่างออกไป',
  'แพ็กเกจและจำนวนชุดบัญชีที่เชื่อมเป็นสถานะปัจจุบัน ไม่ใช่สถานะย้อนหลังของเดือนที่เลือก',
  'สมาชิกที่ได้สิทธิ์ทดลองนับตามแพ็กเกจที่ซื้อจริง จึงไม่มีรายได้จากสิทธิ์ทดลอง',
  'ยังไม่รวมค่า SMS ยืนยันเบอร์โทร ภาษี และค่าใช้จ่ายที่ยังไม่ได้กรอก'
]);

/** Used until an owner saves; reported with settingsSaved: false. */
export const defaultCostSettings: CostSettings = Object.freeze({
  thbPerUsd: 34, storeFeePercent: 15, vatPercent: 7,
  planPriceThb: { STARTER: 199, PRO: 299, BUSINESS: 399 },
  postingProvider: { baseMonthlyUsd: 49, includedGroups: 20, extraGroupUsd: 2 },
  lines: [
    { id: 'ai', label: 'AI แคปชันและถอดเสียง', amount: null, currency: 'USD', basis: 'CAPTION_CREDITS' },
    { id: 'free-posting', label: 'ผู้ให้บริการโพสต์ของสมาชิกฟรี', amount: null, currency: 'USD', basis: 'FREE_DELIVERIES' },
    { id: 'storage', label: 'พื้นที่เก็บไฟล์วิดีโอ', amount: null, currency: 'USD', basis: 'UPLOAD_BYTES' },
    { id: 'server', label: 'เซิร์ฟเวอร์และฐานข้อมูล', amount: null, currency: 'USD', basis: 'FIXED' }
  ]
}) as CostSettings;
export const cloneCostSettings = (s: CostSettings): CostSettings => structuredClone(s);

// ---- Validation (A.1): anything unexpected is ADMIN_COSTS_INVALID, unknown keys included.
const invalid = () => new AdminError('ADMIN_COSTS_INVALID', 400);
const record = (value: unknown, keys: readonly string[]): Record<string, unknown> => {
  if (!value || typeof value !== 'object' || Array.isArray(value) || Object.getPrototypeOf(value) !== Object.prototype) throw invalid();
  const own = Object.keys(value);
  if (own.length !== keys.length || own.some(key => !keys.includes(key))) throw invalid();
  return value as Record<string, unknown>;
};
const number = (value: unknown, min: number, max: number, { exclusiveMin = false, integer = false } = {}) => {
  if (typeof value !== 'number' || !Number.isFinite(value) || value > max || (exclusiveMin ? value <= min : value < min) ||
      (integer && !Number.isSafeInteger(value))) throw invalid();
  return value === 0 ? 0 : value; // folds -0
};
const nullable = (value: unknown, min: number, max: number, integer = false) => value === null ? null : number(value, min, max, { integer });
const linePattern = /^[a-z0-9-]{1,40}$/;
// C0/C1 controls (newline and tab included) and Unicode line/paragraph separators.
// eslint-disable-next-line no-control-regex -- rejects control characters in an owner-typed label
const labelForbidden = /[\u0000-\u001f\u007f-\u009f\u2028\u2029]/;
const readLine = (value: unknown): CostLine => {
  const r = record(value, ['id', 'label', 'amount', 'currency', 'basis']);
  if (typeof r.id !== 'string' || !linePattern.test(r.id)) throw invalid();
  if (typeof r.label !== 'string' || labelForbidden.test(r.label)) throw invalid();
  const label = r.label.trim();
  if (label.length < 1 || label.length > 60) throw invalid();
  if (!costCurrencies.includes(r.currency as CostCurrency) || !costBases.includes(r.basis as CostBasis)) throw invalid();
  return { id: r.id, label, amount: nullable(r.amount, 0, 10_000_000), currency: r.currency as CostCurrency, basis: r.basis as CostBasis };
};
/** Strict A.1 validation; returns a fresh normalized copy (labels trimmed). */
export const readCostSettings = (value: unknown): CostSettings => {
  const r = record(value, ['thbPerUsd', 'storeFeePercent', 'vatPercent', 'planPriceThb', 'postingProvider', 'lines']);
  const prices = record(r.planPriceThb, ['STARTER', 'PRO', 'BUSINESS']);
  const provider = record(r.postingProvider, ['baseMonthlyUsd', 'includedGroups', 'extraGroupUsd']);
  if (!Array.isArray(r.lines) || r.lines.length > 20) throw invalid();
  const lines = r.lines.map(readLine);
  if (new Set(lines.map(line => line.id)).size !== lines.length) throw invalid();
  return {
    thbPerUsd: number(r.thbPerUsd, 0, 1000, { exclusiveMin: true }),
    storeFeePercent: number(r.storeFeePercent, 0, 100),
    vatPercent: number(r.vatPercent, 0, 100),
    planPriceThb: { STARTER: number(prices.STARTER, 0, 1_000_000), PRO: number(prices.PRO, 0, 1_000_000),
      BUSINESS: number(prices.BUSINESS, 0, 1_000_000) },
    postingProvider: { baseMonthlyUsd: nullable(provider.baseMonthlyUsd, 0, 10_000_000),
      includedGroups: nullable(provider.includedGroups, 0, 100_000, true), extraGroupUsd: nullable(provider.extraGroupUsd, 0, 10_000_000) },
    lines
  };
};

// ---- Month rule (A.4): 2026-01 up to the current UTC month; window [start, end) capped at now.
const firstMonth = '2026-01';
export const readCostMonth = (value: unknown, now: Date): CostMonth => {
  const current = now.toISOString().slice(0, 7);
  if (value !== undefined && (typeof value !== 'string' || !/^\d{4}-(0[1-9]|1[0-2])$/.test(value) || value < firstMonth || value > current)) {
    throw new AdminError('ADMIN_FILTER_INVALID', 400);
  }
  const month = (value as string | undefined) ?? current;
  const [year, monthNumber] = month.split('-').map(Number);
  const from = new Date(Date.UTC(year, monthNumber - 1, 1));
  const end = new Date(Date.UTC(year, monthNumber, 1));
  const currentMonth = month === current;
  return { month, currentMonth, from, until: currentMonth ? new Date(Math.min(now.getTime(), end.getTime())) : end };
};

// ---- Report arithmetic (A.3).
const round = (value: number, digits: number) => {
  const factor = 10 ** digits;
  const rounded = Math.round(value * factor) / factor;
  return rounded === 0 ? 0 : rounded;
};
const money = (value: number) => round(value, 2);
const moneyOrNull = (value: number | null) => value === null ? null : money(value);
const perUnit = (value: number | null) => value === null ? null : round(value, 4);
const gigabytes = (bytes: number) => bytes / 1024 ** 3;
const unitsOf = (row: CostUsageRow, basis: Exclude<CostBasis, 'FIXED'>) =>
  basis === 'CAPTION_CREDITS' ? row.captionCredits : basis === 'FREE_DELIVERIES' ? row.freeDeliveries
    : basis === 'UPLOAD_BYTES' ? row.uploadBytes : row.botReplies;
const extraSetPrices = new Map(extraAccountSetProducts.map(product => [product.boughtSets, product.referencePriceThb]));
const maxPricedExtraSets = Math.max(...extraSetPrices.keys());
/** A VAT-inclusive store price after VAT and the store fee (shared with the revenue page). */
export const netOfVatAndStoreFee = (settings: Pick<CostSettings, 'vatPercent' | 'storeFeePercent'>, priceThb: number) =>
  priceThb / (1 + settings.vatPercent / 100) * (1 - settings.storeFeePercent / 100);
/** Thailand reference price for that many bought extra sets (above the largest product: its price); null below 1. */
export const extraSetsPriceThb = (boughtSets: number): number | null =>
  boughtSets < 1 ? null : extraSetPrices.get(Math.min(boughtSets, maxPricedExtraSets)) ?? null;
const assertFinite = (value: unknown, path = 'report'): void => {
  if (typeof value === 'number' && !Number.isFinite(value)) throw new Error(`Cost report produced a non-finite number at ${path}`);
  if (value && typeof value === 'object') for (const [key, inner] of Object.entries(value)) assertFinite(inner, `${path}.${key}`);
};

export const computeCostReport = (settings: CostSettings, rows: readonly CostUsageRow[]): CostReportFigures => {
  const rate = settings.thbPerUsd;
  const thb = (value: number, currency: CostCurrency) => currency === 'USD' ? value * rate : value;
  const net = (priceThb: number) => netOfVatAndStoreFee(settings, priceThb);
  const missing: string[] = [];
  const miss = (id: string) => { if (!missing.includes(id)) missing.push(id); };
  const usage = new Map<string, number>(rows.map(row => [row.userId, 0]));
  const charge = (row: CostUsageRow, value: number) => usage.set(row.userId, usage.get(row.userId)! + value);
  let fixedCostThb = 0;

  // 1. Posting provider for paying members: base is fixed, extra groups follow each member's groups.
  const { baseMonthlyUsd, includedGroups, extraGroupUsd } = settings.postingProvider;
  const totalGroups = rows.reduce((sum, row) => sum + row.groups, 0);
  const baseThb = baseMonthlyUsd === null ? null : thb(baseMonthlyUsd, 'USD');
  if (baseThb === null) miss('posting-provider'); else fixedCostThb += baseThb;
  const extraGroups = includedGroups === null ? 0 : Math.max(0, totalGroups - includedGroups);
  const extraThb = extraGroupUsd === null ? (extraGroups > 0 ? null : 0) : thb(extraGroups * extraGroupUsd, 'USD');
  if (extraThb === null) miss('posting-provider');
  if (extraThb && totalGroups > 0) for (const row of rows) charge(row, extraThb * row.groups / totalGroups);

  // 2. Owner-typed lines: FIXED, or split by recorded units; no units this window = fixed.
  const lines: CostLineReport[] = settings.lines.map(line => {
    const amountThb = line.amount === null ? null : thb(line.amount, line.currency);
    const amountUsd = line.amount === null ? null : line.currency === 'USD' ? line.amount : line.amount / rate;
    if (line.amount === null) miss(line.id);
    if (line.basis === 'FIXED') {
      if (amountThb !== null) fixedCostThb += amountThb;
      return { id: line.id, label: line.label, basis: line.basis, amountThb: moneyOrNull(amountThb), amountUsd: moneyOrNull(amountUsd),
        units: null, perUnitThb: null, allocated: 'FIXED' };
    }
    const basis = line.basis;
    const total = rows.reduce((sum, row) => sum + unitsOf(row, basis), 0);
    const shown = basis === 'UPLOAD_BYTES' ? gigabytes(total) : total;
    if (amountThb !== null) {
      if (total > 0) for (const row of rows) charge(row, amountThb * unitsOf(row, basis) / total);
      else fixedCostThb += amountThb;
    }
    return { id: line.id, label: line.label, basis, amountThb: moneyOrNull(amountThb), amountUsd: moneyOrNull(amountUsd),
      units: basis === 'UPLOAD_BYTES' ? round(shown, 3) : shown,
      perUnitThb: amountThb !== null && total > 0 ? perUnit(amountThb / shown) : null, allocated: total > 0 ? 'USAGE' : 'FIXED' };
  });

  // 3. Estimated net revenue per member: plan price plus bought extra sets.
  const revenueOf = (row: CostUsageRow) => (row.plan === 'BASIC' ? 0 : net(settings.planPriceThb[row.plan])) +
    (row.extraSets > 0 ? net(extraSetsPriceThb(row.extraSets) ?? 0) : 0);
  const members = rows.map(row => {
    const usageCostThb = usage.get(row.userId)!;
    const revenueThb = revenueOf(row);
    return { row, usageCostThb, revenueThb, contributionThb: revenueThb - usageCostThb };
  });

  // 4. Totals.
  const sum = (items: typeof members, pick: (m: typeof members[number]) => number) => items.reduce((total, m) => total + pick(m), 0);
  const paying = members.filter(m => m.row.plan !== 'BASIC');
  const activeCount = members.filter(m => m.row.active).length;
  const usageCostThb = sum(members, m => m.usageCostThb);
  const costThb = usageCostThb + fixedCostThb;
  const revenueThb = sum(members, m => m.revenueThb);
  const per = (total: number, count: number) => count > 0 ? money(total / count) : null;

  // 5. Per plan, always all four in a fixed order.
  const plans = costPlans.map(plan => {
    const group = members.filter(m => m.row.plan === plan);
    const usageCost = sum(group, m => m.usageCostThb); const revenue = sum(group, m => m.revenueThb);
    return { plan, members: group.length, active: group.filter(m => m.row.active).length,
      usageCostThb: money(usageCost), revenueThb: money(revenue), contributionThb: money(revenue - usageCost),
      usageCostPerMemberThb: per(usageCost, group.length), revenuePerMemberThb: per(revenue, group.length),
      contributionPerMemberThb: per(revenue - usageCost, group.length) };
  });

  // 6. Break-even: paying members needed to carry the fixed cost and free members' usage.
  const contributionPerPaying = paying.length > 0 ? sum(paying, m => m.contributionThb) / paying.length : null;
  const burden = fixedCostThb + sum(members.filter(m => m.row.plan === 'BASIC'), m => m.usageCostThb);
  const reason = contributionPerPaying === null ? 'NO_PAYING_MEMBERS' as const
    : contributionPerPaying <= 0 ? 'NEGATIVE_CONTRIBUTION' as const : null;
  // Rounded before ceil so float noise (2.0000000001) does not add a member.
  const payingNeeded = reason === null ? Math.ceil(round(burden / contributionPerPaying!, 9)) : null;

  // 7. Members with the highest usage cost.
  const top = members.filter(m => m.usageCostThb > 0)
    .sort((a, b) => b.usageCostThb - a.usageCostThb || (a.row.userId < b.row.userId ? -1 : a.row.userId > b.row.userId ? 1 : 0))
    .slice(0, 20)
    .map(({ row, usageCostThb: cost, revenueThb: revenue, contributionThb }) => ({ userId: row.userId, email: row.email,
      displayName: row.displayName, plan: row.plan, groups: row.groups, captionCredits: row.captionCredits,
      freeDeliveries: row.freeDeliveries, paidDeliveries: row.paidDeliveries, uploadGb: round(gigabytes(row.uploadBytes), 3),
      botReplies: row.botReplies, usageCostThb: money(cost), revenueThb: money(revenue), contributionThb: money(contributionThb) }));

  const figures: CostReportFigures = {
    missing,
    members: { total: rows.length, active: activeCount, paying: paying.length },
    totals: { costThb: money(costThb), costUsd: money(costThb / rate), fixedCostThb: money(fixedCostThb), usageCostThb: money(usageCostThb),
      revenueThb: money(revenueThb), profitThb: money(revenueThb - costThb), costPerMemberThb: per(costThb, rows.length),
      costPerActiveThb: per(costThb, activeCount), costPerPayingThb: per(costThb, paying.length) },
    breakEven: { payingNow: paying.length, payingNeeded, contributionPerPayingThb: moneyOrNull(contributionPerPaying), reason },
    provider: { groupsUsed: totalGroups, includedGroups, extraGroups, baseThb: moneyOrNull(baseThb), extraThb: moneyOrNull(extraThb),
      averagePerGroupThb: totalGroups > 0 ? money(((baseThb ?? 0) + (extraThb ?? 0)) / totalGroups) : null,
      extraGroupThb: extraGroupUsd === null ? null : money(thb(extraGroupUsd, 'USD')),
      freeDeliveries: rows.reduce((total, row) => total + row.freeDeliveries, 0),
      paidDeliveries: rows.reduce((total, row) => total + row.paidDeliveries, 0) },
    lines, plans, top,
    lossMakingPaying: paying.filter(m => m.usageCostThb > m.revenueThb).length,
    notes: [...costReportNotes]
  };
  assertFinite(figures);
  return figures;
};
