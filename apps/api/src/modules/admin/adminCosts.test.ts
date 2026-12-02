import { describe, expect, it } from 'vitest';
import {
  computeCostReport, costReportNotes, defaultCostSettings, readCostMonth, readCostSettings,
  type CostSettings, type CostUsageRow
} from './adminCosts.js';

const GiB = 1024 ** 3;
const valid = (): CostSettings => structuredClone(defaultCostSettings);
const expectInvalid = (value: unknown) => {
  let caught: unknown;
  try { readCostSettings(value); } catch (error) { caught = error; }
  expect(caught).toMatchObject({ code: 'ADMIN_COSTS_INVALID', status: 400 });
};
const row = (userId: string, overrides: Partial<CostUsageRow> = {}): CostUsageRow => ({
  userId, email: `${userId}@example.com`, displayName: null, plan: 'BASIC', active: false,
  groups: 0, extraSets: 0, captionCredits: 0, freeDeliveries: 0, paidDeliveries: 0, uploadBytes: 0, botReplies: 0, ...overrides
});
const numbersIn = (value: unknown): number[] => typeof value === 'number' ? [value]
  : value && typeof value === 'object' ? Object.values(value).flatMap(numbersIn) : [];

describe('cost settings validation', () => {
  it('accepts the starting values and returns a fresh copy', () => {
    const read = readCostSettings(valid());
    expect(read).toEqual(defaultCostSettings);
    expect(read).not.toBe(defaultCostSettings);
    expect(read.lines).not.toBe(defaultCostSettings.lines);
  });
  it('trims labels, keeps nulls and accepts the boundaries', () => {
    const s = valid();
    s.thbPerUsd = 1000; s.storeFeePercent = 0; s.vatPercent = 100;
    s.planPriceThb = { STARTER: 0, PRO: 1_000_000, BUSINESS: 399.5 };
    s.postingProvider = { baseMonthlyUsd: null, includedGroups: 100_000, extraGroupUsd: 10_000_000 };
    s.lines = [{ id: 'a-1', label: '  ค่าเซิร์ฟเวอร์  ', amount: 0, currency: 'THB', basis: 'BOT_REPLIES' },
      { id: 'x'.repeat(40), label: 'ก'.repeat(60), amount: 10_000_000, currency: 'USD', basis: 'FIXED' }];
    const read = readCostSettings(s);
    expect(read.lines[0].label).toBe('ค่าเซิร์ฟเวอร์');
    expect(read.postingProvider.baseMonthlyUsd).toBeNull();
    expect(readCostSettings({ ...valid(), postingProvider: { baseMonthlyUsd: null, includedGroups: null, extraGroupUsd: null }, lines: [] }).lines).toEqual([]);
    expect(readCostSettings({ ...valid(), lines: Array.from({ length: 20 }, (_, i) => ({ id: `l${i}`, label: `L${i}`, amount: null, currency: 'USD', basis: 'FIXED' })) }).lines).toHaveLength(20);
  });
  it('rejects anything that is not a settings object', () => {
    for (const value of [undefined, null, 'x', 3, [], [valid()], new Date()]) expectInvalid(value);
  });
  it('rejects unknown and missing keys at every level', () => {
    expectInvalid({ ...valid(), extra: 1 });
    const { vatPercent: _vat, ...withoutVat } = valid(); expectInvalid(withoutVat);
    expectInvalid({ ...valid(), planPriceThb: { ...valid().planPriceThb, BASIC: 0 } });
    expectInvalid({ ...valid(), planPriceThb: { STARTER: 1, PRO: 2 } });
    expectInvalid({ ...valid(), postingProvider: { ...valid().postingProvider, note: 'x' } });
    expectInvalid({ ...valid(), postingProvider: { baseMonthlyUsd: 1, includedGroups: 1 } });
    expectInvalid({ ...valid(), lines: [{ ...valid().lines[0], color: 'red' }] });
    const { basis: _basis, ...withoutBasis } = valid().lines[0]; expectInvalid({ ...valid(), lines: [withoutBasis] });
  });
  it('rejects non-finite, non-number and out-of-range numbers', () => {
    for (const thbPerUsd of [0, -1, 1000.01, NaN, Infinity, '34', null]) expectInvalid({ ...valid(), thbPerUsd });
    for (const storeFeePercent of [-0.01, 100.01, NaN, null, '15']) expectInvalid({ ...valid(), storeFeePercent });
    for (const vatPercent of [-1, 101, -Infinity, undefined]) expectInvalid({ ...valid(), vatPercent });
    for (const price of [-1, 1_000_000.01, NaN, null, '199']) {
      expectInvalid({ ...valid(), planPriceThb: { ...valid().planPriceThb, PRO: price } });
    }
    for (const baseMonthlyUsd of [-1, 10_000_000.01, NaN, '49']) expectInvalid({ ...valid(), postingProvider: { ...valid().postingProvider, baseMonthlyUsd } });
    for (const extraGroupUsd of [-0.5, 10_000_001, Infinity]) expectInvalid({ ...valid(), postingProvider: { ...valid().postingProvider, extraGroupUsd } });
    for (const includedGroups of [-1, 1.5, 100_001, NaN, '20']) expectInvalid({ ...valid(), postingProvider: { ...valid().postingProvider, includedGroups } });
    for (const amount of [-1, 10_000_000.5, NaN, Infinity, '1', undefined]) {
      expectInvalid({ ...valid(), lines: [{ ...valid().lines[0], amount }] });
    }
  });
  it('rejects bad line ids, duplicates, labels, currencies, bases and too many lines', () => {
    const line = valid().lines[0];
    for (const id of ['', 'A', 'a_b', 'a b', 'x'.repeat(41), 'ก', 3, null]) expectInvalid({ ...valid(), lines: [{ ...line, id }] });
    expectInvalid({ ...valid(), lines: [line, { ...line, label: 'other' }] });
    for (const label of ['', '   ', 'x'.repeat(61), 'two\nlines', 'tab\there', 'cr\rhere', 'nul\u0000', 'del\u007f', 'c1\u0085',
      'sep x', 'para x', 5, null]) {
      expectInvalid({ ...valid(), lines: [{ ...line, label }] });
    }
    for (const currency of ['usd', 'EUR', '', null]) expectInvalid({ ...valid(), lines: [{ ...line, currency }] });
    for (const basis of ['fixed', 'POSTS', '', null]) expectInvalid({ ...valid(), lines: [{ ...line, basis }] });
    expectInvalid({ ...valid(), lines: Array.from({ length: 21 }, (_, i) => ({ ...line, id: `l${i}` })) });
    expectInvalid({ ...valid(), lines: { 0: line } });
    expectInvalid({ ...valid(), lines: [null] });
  });
});

describe('cost month rule', () => {
  const now = new Date('2026-12-02T08:30:00.000Z');
  it('defaults to the current UTC month, capped at now', () => {
    expect(readCostMonth(undefined, now)).toEqual({ month: '2026-12', currentMonth: true,
      from: new Date('2026-12-01T00:00:00.000Z'), until: now });
    expect(readCostMonth('2026-12', now)).toEqual(readCostMonth(undefined, now));
  });
  it('gives a whole earlier month back to 2026-01', () => {
    expect(readCostMonth('2026-11', now)).toEqual({ month: '2026-11', currentMonth: false,
      from: new Date('2026-11-01T00:00:00.000Z'), until: new Date('2026-12-01T00:00:00.000Z') });
    expect(readCostMonth('2026-01', now)).toMatchObject({ from: new Date('2026-01-01T00:00:00.000Z'), until: new Date('2026-02-01T00:00:00.000Z') });
    const january = new Date('2027-01-05T00:00:00.000Z');
    expect(readCostMonth('2026-12', january)).toMatchObject({ currentMonth: false, until: new Date('2027-01-01T00:00:00.000Z') });
    expect(readCostMonth(undefined, january).month).toBe('2027-01');
  });
  it('uses the UTC month even when it is already the next day in Thailand', () => {
    const lateUtc = new Date('2026-11-30T20:00:00.000Z'); // 2026-12-01 03:00 in Bangkok
    expect(readCostMonth(undefined, lateUtc).month).toBe('2026-11');
    expect(() => readCostMonth('2026-12', lateUtc)).toThrow('ADMIN_FILTER_INVALID');
  });
  it('rejects anything else with ADMIN_FILTER_INVALID', () => {
    for (const value of ['2025-12', '2027-01', '2026-13', '2026-00', '2026-1', '26-01', '2026-01-01', ' 2026-11', '', null, 202611, ['2026-11'], {}]) {
      let caught: unknown;
      try { readCostMonth(value, now); } catch (error) { caught = error; }
      expect(caught, JSON.stringify(value)).toMatchObject({ code: 'ADMIN_FILTER_INVALID', status: 400 });
    }
  });
});

describe('cost report arithmetic', () => {
  // Hand-checked scenario: 30 THB/USD, net(price) = price / 1.25 * 0.8 = price * 0.64.
  const settings: CostSettings = {
    thbPerUsd: 30, storeFeePercent: 20, vatPercent: 25,
    planPriceThb: { STARTER: 200, PRO: 300, BUSINESS: 2000 },
    postingProvider: { baseMonthlyUsd: 10, includedGroups: 4, extraGroupUsd: 2 },
    lines: [
      { id: 'ai', label: 'AI', amount: 30, currency: 'USD', basis: 'CAPTION_CREDITS' },
      { id: 'free-posting', label: 'Free posting', amount: 600, currency: 'THB', basis: 'FREE_DELIVERIES' },
      { id: 'storage', label: 'Storage', amount: 3, currency: 'USD', basis: 'UPLOAD_BYTES' },
      { id: 'server', label: 'Server', amount: 15, currency: 'USD', basis: 'FIXED' },
      { id: 'bot', label: 'Bot', amount: 120, currency: 'THB', basis: 'BOT_REPLIES' },
      { id: 'sms', label: 'SMS', amount: null, currency: 'USD', basis: 'FIXED' }
    ]
  };
  const rows: CostUsageRow[] = [
    row('p1', { plan: 'PRO', active: true, groups: 3, freeDeliveries: 10, paidDeliveries: 7, displayName: 'Ploy' }),
    row('b1', { active: true, captionCredits: 10, freeDeliveries: 20, uploadBytes: GiB }),
    row('s1', { plan: 'STARTER', active: true, groups: 3, extraSets: 1, captionCredits: 20, paidDeliveries: 5, uploadBytes: 2 * GiB }),
    row('b2'),
    row('z1', { plan: 'BUSINESS' })
  ];

  it('matches the hand-calculated scenario exactly', () => {
    const report = computeCostReport(settings, rows);
    // Provider: 6 groups, 4 included -> 2 extra x 2 USD x 30 = 120 THB split 3/6 to s1 and p1; base 300 THB fixed.
    // Usage: b1 = ai 300 + free 400 + storage 30 = 730; s1 = provider 60 + ai 600 + storage 60 = 720; p1 = 60 + free 200 = 260.
    // Fixed: base 300 + server 450 + bot 120 (no replies this month) = 870.
    expect(report.missing).toEqual(['sms']);
    expect(report.members).toEqual({ total: 5, active: 3, paying: 3 });
    expect(report.totals).toEqual({ costThb: 2580, costUsd: 86, fixedCostThb: 870, usageCostThb: 1710,
      revenueThb: 1663.36, profitThb: -916.64, costPerMemberThb: 516, costPerActiveThb: 860, costPerPayingThb: 860 });
    // Contribution of paying members: s1 191.36 - 720, p1 192 - 260, z1 1280 -> 683.36 / 3; burden 870 + 730 = 1600.
    expect(report.breakEven).toEqual({ payingNow: 3, payingNeeded: 8, contributionPerPayingThb: 227.79, reason: null });
    expect(report.provider).toEqual({ groupsUsed: 6, includedGroups: 4, extraGroups: 2, baseThb: 300, extraThb: 120,
      averagePerGroupThb: 70, extraGroupThb: 60, freeDeliveries: 30, paidDeliveries: 12 });
    expect(report.lines).toEqual([
      { id: 'ai', label: 'AI', basis: 'CAPTION_CREDITS', amountThb: 900, amountUsd: 30, units: 30, perUnitThb: 30, allocated: 'USAGE' },
      { id: 'free-posting', label: 'Free posting', basis: 'FREE_DELIVERIES', amountThb: 600, amountUsd: 20, units: 30, perUnitThb: 20, allocated: 'USAGE' },
      { id: 'storage', label: 'Storage', basis: 'UPLOAD_BYTES', amountThb: 90, amountUsd: 3, units: 3, perUnitThb: 30, allocated: 'USAGE' },
      { id: 'server', label: 'Server', basis: 'FIXED', amountThb: 450, amountUsd: 15, units: null, perUnitThb: null, allocated: 'FIXED' },
      { id: 'bot', label: 'Bot', basis: 'BOT_REPLIES', amountThb: 120, amountUsd: 4, units: 0, perUnitThb: null, allocated: 'FIXED' },
      { id: 'sms', label: 'SMS', basis: 'FIXED', amountThb: null, amountUsd: null, units: null, perUnitThb: null, allocated: 'FIXED' }
    ]);
    expect(report.plans).toEqual([
      { plan: 'BASIC', members: 2, active: 1, usageCostThb: 730, revenueThb: 0, contributionThb: -730,
        usageCostPerMemberThb: 365, revenuePerMemberThb: 0, contributionPerMemberThb: -365 },
      { plan: 'STARTER', members: 1, active: 1, usageCostThb: 720, revenueThb: 191.36, contributionThb: -528.64,
        usageCostPerMemberThb: 720, revenuePerMemberThb: 191.36, contributionPerMemberThb: -528.64 },
      { plan: 'PRO', members: 1, active: 1, usageCostThb: 260, revenueThb: 192, contributionThb: -68,
        usageCostPerMemberThb: 260, revenuePerMemberThb: 192, contributionPerMemberThb: -68 },
      { plan: 'BUSINESS', members: 1, active: 0, usageCostThb: 0, revenueThb: 1280, contributionThb: 1280,
        usageCostPerMemberThb: 0, revenuePerMemberThb: 1280, contributionPerMemberThb: 1280 }
    ]);
    expect(report.top).toEqual([
      { userId: 'b1', email: 'b1@example.com', displayName: null, plan: 'BASIC', groups: 0, captionCredits: 10, freeDeliveries: 20,
        paidDeliveries: 0, uploadGb: 1, botReplies: 0, usageCostThb: 730, revenueThb: 0, contributionThb: -730 },
      { userId: 's1', email: 's1@example.com', displayName: null, plan: 'STARTER', groups: 3, captionCredits: 20, freeDeliveries: 0,
        paidDeliveries: 5, uploadGb: 2, botReplies: 0, usageCostThb: 720, revenueThb: 191.36, contributionThb: -528.64 },
      { userId: 'p1', email: 'p1@example.com', displayName: 'Ploy', plan: 'PRO', groups: 3, captionCredits: 0, freeDeliveries: 10,
        paidDeliveries: 7, uploadGb: 0, botReplies: 0, usageCostThb: 260, revenueThb: 192, contributionThb: -68 }
    ]);
    expect(report.lossMakingPaying).toBe(2);
    expect(report.notes).toEqual([...costReportNotes]);
    expect(report.notes).toHaveLength(5);
  });
  it('rounds money to 2, per-unit to 4 and gigabytes to 3 decimals', () => {
    const report = computeCostReport({ ...settings, thbPerUsd: 33.333, lines: [
      { id: 'ai', label: 'AI', amount: 1, currency: 'USD', basis: 'CAPTION_CREDITS' },
      { id: 'storage', label: 'Storage', amount: 10, currency: 'THB', basis: 'UPLOAD_BYTES' }] },
    [row('a', { captionCredits: 3, uploadBytes: 1234567890 }), row('b', { captionCredits: 4 })]);
    expect(report.lines[0]).toMatchObject({ amountThb: 33.33, amountUsd: 1, units: 7, perUnitThb: 4.7619 });
    expect(report.lines[1]).toMatchObject({ amountThb: 10, amountUsd: 0.3, units: 1.15, perUnitThb: 8.6973 });
    expect(report.top.find(m => m.userId === 'a')).toMatchObject({ uploadGb: 1.15, usageCostThb: 24.29 });
    expect(report.top.find(m => m.userId === 'b')).toMatchObject({ usageCostThb: 19.05 });
  });
  it('reports a missing provider base and a missing extra-group price without counting them', () => {
    const report = computeCostReport({ ...settings, lines: [],
      postingProvider: { baseMonthlyUsd: null, includedGroups: 4, extraGroupUsd: null } }, rows);
    expect(report.missing).toEqual(['posting-provider']);
    expect(report.provider).toMatchObject({ baseThb: null, extraThb: null, extraGroups: 2, extraGroupThb: null, averagePerGroupThb: 0 });
    expect(report.totals).toMatchObject({ costThb: 0, fixedCostThb: 0, usageCostThb: 0 });
    // An unset extra price only matters when groups go above the included count.
    const within = computeCostReport({ ...settings, lines: [], postingProvider: { baseMonthlyUsd: 10, includedGroups: 10, extraGroupUsd: null } }, rows);
    expect(within.missing).toEqual([]);
    expect(within.provider).toMatchObject({ extraGroups: 0, extraThb: 0, baseThb: 300, averagePerGroupThb: 50 });
  });
  it('treats an unknown included-group count as no extra groups', () => {
    const report = computeCostReport({ ...settings, lines: [], postingProvider: { baseMonthlyUsd: 10, includedGroups: null, extraGroupUsd: 2 } }, rows);
    expect(report.provider).toEqual({ groupsUsed: 6, includedGroups: null, extraGroups: 0, baseThb: 300, extraThb: 0,
      averagePerGroupThb: 50, extraGroupThb: 60, freeDeliveries: 30, paidDeliveries: 12 });
    expect(report.totals).toMatchObject({ fixedCostThb: 300, usageCostThb: 0 });
    expect(report.top).toEqual([]);
  });
  it('splits extra groups by each member’s share of all groups', () => {
    const report = computeCostReport({ ...settings, lines: [], postingProvider: { baseMonthlyUsd: 0, includedGroups: 1, extraGroupUsd: 1 } },
      [row('a', { plan: 'PRO', groups: 1 }), row('b', { plan: 'PRO', groups: 3 })]);
    // 4 groups, 1 included: 3 extra x 30 = 90 THB; a pays 1/4, b 3/4.
    expect(report.provider).toMatchObject({ extraGroups: 3, extraThb: 90, averagePerGroupThb: 22.5 });
    expect(report.top.map(m => [m.userId, m.usageCostThb])).toEqual([['b', 67.5], ['a', 22.5]]);
  });
  it('adds bought extra sets at the reference price, capped at nine sets', () => {
    const plain = { ...settings, vatPercent: 0, storeFeePercent: 0, lines: [], postingProvider: { baseMonthlyUsd: null, includedGroups: null, extraGroupUsd: null } };
    const report = computeCostReport(plain, [row('a', { plan: 'PRO', extraSets: 3 }), row('b', { plan: 'STARTER', extraSets: 9 }),
      row('c', { plan: 'STARTER', extraSets: 12 }), row('d', { extraSets: 1 })]);
    // PRO 300 + 3 sets 267; STARTER 200 + 741; STARTER 200 + 741 (capped); BASIC 0 + 99.
    expect(report.plans.map(p => [p.plan, p.revenueThb])).toEqual([['BASIC', 99], ['STARTER', 1882], ['PRO', 567], ['BUSINESS', 0]]);
    expect(report.totals.revenueThb).toBe(2548);
  });
  it('handles no members at all', () => {
    const report = computeCostReport(settings, []);
    expect(report.members).toEqual({ total: 0, active: 0, paying: 0 });
    expect(report.totals).toEqual({ costThb: 2460, costUsd: 82, fixedCostThb: 2460, usageCostThb: 0, revenueThb: 0, profitThb: -2460,
      costPerMemberThb: null, costPerActiveThb: null, costPerPayingThb: null });
    expect(report.breakEven).toEqual({ payingNow: 0, payingNeeded: null, contributionPerPayingThb: null, reason: 'NO_PAYING_MEMBERS' });
    expect(report.provider).toMatchObject({ groupsUsed: 0, extraGroups: 0, extraThb: 0, averagePerGroupThb: null });
    expect(report.lines.filter(l => l.basis !== 'FIXED').every(l => l.allocated === 'FIXED' && l.units === 0 && l.perUnitThb === null)).toBe(true);
    expect(report.plans.map(p => p.members)).toEqual([0, 0, 0, 0]);
    expect(report.plans.every(p => p.usageCostPerMemberThb === null && p.revenuePerMemberThb === null && p.contributionPerMemberThb === null)).toBe(true);
    expect(report.top).toEqual([]); expect(report.lossMakingPaying).toBe(0);
  });
  it('says NO_PAYING_MEMBERS when everyone is on the free plan', () => {
    const report = computeCostReport(settings, [row('a', { active: true, captionCredits: 2 }), row('b')]);
    expect(report.breakEven).toEqual({ payingNow: 0, payingNeeded: null, contributionPerPayingThb: null, reason: 'NO_PAYING_MEMBERS' });
    expect(report.totals.costPerPayingThb).toBeNull();
    expect(report.totals.costPerActiveThb).toBe(report.totals.costThb);
  });
  it('says NEGATIVE_CONTRIBUTION when paying members cost more than they bring', () => {
    const report = computeCostReport({ ...settings, planPriceThb: { STARTER: 200, PRO: 300, BUSINESS: 500 } }, rows);
    // s1 -528.64, p1 -68, z1 +320 -> -276.64 / 3.
    expect(report.breakEven).toEqual({ payingNow: 3, payingNeeded: null, contributionPerPayingThb: -92.21, reason: 'NEGATIVE_CONTRIBUTION' });
    const zero = computeCostReport({ ...settings, lines: [], postingProvider: { baseMonthlyUsd: 1, includedGroups: null, extraGroupUsd: null },
      planPriceThb: { STARTER: 0, PRO: 0, BUSINESS: 0 } }, [row('a', { plan: 'PRO' })]);
    expect(zero.breakEven).toMatchObject({ reason: 'NEGATIVE_CONTRIBUTION', payingNeeded: null, contributionPerPayingThb: 0 });
  });
  it('needs zero more paying members when nothing has to be carried', () => {
    const report = computeCostReport({ ...settings, lines: [], postingProvider: { baseMonthlyUsd: 0, includedGroups: null, extraGroupUsd: null } },
      [row('a', { plan: 'PRO' })]);
    expect(report.breakEven).toEqual({ payingNow: 1, payingNeeded: 0, contributionPerPayingThb: 192, reason: null });
  });
  it('does not add a paying member for float noise at an exact multiple', () => {
    // burden 0.3 THB, contribution 0.1 THB each -> exactly 3 (0.3 / 0.1 is 2.9999999999999996 in floating point).
    const s: CostSettings = { ...settings, vatPercent: 0, storeFeePercent: 0, thbPerUsd: 1, planPriceThb: { STARTER: 0.1, PRO: 0.1, BUSINESS: 0.1 },
      postingProvider: { baseMonthlyUsd: 0.3, includedGroups: null, extraGroupUsd: null }, lines: [] };
    expect(computeCostReport(s, [row('a', { plan: 'PRO' })]).breakEven.payingNeeded).toBe(3);
    // 1.1 / 0.1 is 11.000000000000002: without the guard this would say 12.
    const s2 = { ...s, postingProvider: { ...s.postingProvider, baseMonthlyUsd: 1.1 } };
    expect(computeCostReport(s2, [row('a', { plan: 'PRO' })]).breakEven.payingNeeded).toBe(11);
  });
  it('lists at most 20 members by usage cost, ties by user id, and counts loss-making paying members', () => {
    const many = Array.from({ length: 25 }, (_, i) => row(`m${String(i).padStart(2, '0')}`, {
      plan: i % 2 ? 'STARTER' : 'BASIC', captionCredits: i < 10 ? 5 : i
    }));
    const report = computeCostReport({ ...settings, lines: [{ id: 'ai', label: 'AI', amount: 1000, currency: 'THB', basis: 'CAPTION_CREDITS' }] }, many);
    expect(report.top).toHaveLength(20);
    const ids = report.top.map(m => m.userId);
    expect(ids.slice(0, 3)).toEqual(['m24', 'm23', 'm22']);
    // m00..m09 tie at 5 credits: user id ascending, cut after the 20th.
    expect(ids.slice(-6)).toEqual(['m10', 'm00', 'm01', 'm02', 'm03', 'm04']);
    const costs = report.top.map(m => m.usageCostThb);
    expect([...costs].sort((a, b) => b - a)).toEqual(costs);
    // STARTER revenue 128; units total 5*10 + (10+..+24) = 305 -> a STARTER cost > 128 needs more than 39 credits: none.
    expect(report.lossMakingPaying).toBe(0);
    const pricey = computeCostReport({ ...settings, lines: [{ id: 'ai', label: 'AI', amount: 10_000, currency: 'THB', basis: 'CAPTION_CREDITS' }] }, many);
    // 10000 * credits / 305 > 128 needs 4 or more credits: all 12 STARTER members.
    expect(pricey.lossMakingPaying).toBe(12);
  });
  it('excludes members with zero usage cost from the top list', () => {
    const report = computeCostReport(settings, [row('a', { plan: 'PRO' }), row('b', { botReplies: 0 })]);
    expect(report.top).toEqual([]);
  });
  it('keeps the books balanced and never emits NaN or Infinity (seeded random check)', () => {
    let seed = 42;
    const random = () => { seed = (seed * 1103515245 + 12345) % 2147483648; return seed / 2147483648; };
    const pick = <T>(items: readonly T[]) => items[Math.floor(random() * items.length)];
    for (let run = 0; run < 200; run++) {
      const nullable = (value: number) => random() < 0.2 ? null : value;
      const s: CostSettings = {
        thbPerUsd: 0.01 + random() * 999.99, storeFeePercent: random() * 100, vatPercent: random() * 100,
        planPriceThb: { STARTER: random() * 1000, PRO: random() * 5000, BUSINESS: pick([0, random() * 1_000_000]) },
        postingProvider: { baseMonthlyUsd: nullable(random() * 500), includedGroups: nullable(Math.floor(random() * 30)), extraGroupUsd: nullable(random() * 10) },
        lines: Array.from({ length: Math.floor(random() * 8) }, (_, i) => ({ id: `l${i}`, label: `Line ${i}`,
          amount: nullable(random() * 10_000), currency: pick(['USD', 'THB'] as const),
          basis: pick(['FIXED', 'CAPTION_CREDITS', 'FREE_DELIVERIES', 'UPLOAD_BYTES', 'BOT_REPLIES'] as const) }))
      };
      const members = Array.from({ length: Math.floor(random() * 20) }, (_, i) => row(`u${i}`, {
        plan: pick(['BASIC', 'STARTER', 'PRO', 'BUSINESS'] as const), active: random() < 0.5,
        groups: Math.floor(random() * 4), extraSets: pick([0, 0, 1, 5, 12]), captionCredits: pick([0, Math.floor(random() * 300)]),
        freeDeliveries: pick([0, Math.floor(random() * 100)]), paidDeliveries: Math.floor(random() * 100),
        uploadBytes: pick([0, Math.floor(random() * 50 * GiB)]), botReplies: pick([0, Math.floor(random() * 30)])
      }));
      const report = computeCostReport(readCostSettings(s), members);
      expect(numbersIn(report).every(Number.isFinite), `run ${run}`).toBe(true);
      expect(JSON.stringify(report)).not.toMatch(/NaN|Infinity/);
      const { totals } = report;
      expect(Math.abs(totals.usageCostThb + totals.fixedCostThb - totals.costThb)).toBeLessThanOrEqual(0.016);
      // With at most 19 members every member with a cost is in the top list.
      const memberUsage = report.top.reduce((sum, m) => sum + m.usageCostThb, 0);
      expect(Math.abs(memberUsage - totals.usageCostThb)).toBeLessThanOrEqual(0.005 * (report.top.length + 1));
      const planUsage = report.plans.reduce((sum, p) => sum + p.usageCostThb, 0);
      expect(Math.abs(planUsage - totals.usageCostThb)).toBeLessThanOrEqual(0.03);
      expect(Math.abs(totals.revenueThb - totals.costThb - totals.profitThb)).toBeLessThanOrEqual(0.016);
      expect(report.plans.reduce((sum, p) => sum + p.members, 0)).toBe(members.length);
    }
  });
});
