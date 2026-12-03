import { describe, expect, it } from 'vitest';
import { cloneCapacitySettings, defaultCapacitySettings, readCapacitySettings, type CapacitySettings } from './capacitySettings.js';

const valid = (): CapacitySettings => structuredClone(defaultCapacitySettings);
const expectInvalid = (value: unknown) => {
  let caught: unknown;
  try { readCapacitySettings(value); } catch (error) { caught = error; }
  expect(caught).toMatchObject({ code: 'ADMIN_CAPACITY_INVALID', status: 400 });
};
const withSales = (sales: Record<string, unknown>) => ({ ...valid(), sales: { ...valid().sales, ...sales } });
const withAlerts = (alerts: Record<string, unknown>) => ({ ...valid(), alerts: { ...valid().alerts, ...alerts } });

describe('capacity settings defaults', () => {
  it('opens every plan and extra sets and uses the planned alert levels', () => {
    expect(defaultCapacitySettings).toEqual({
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
  });
  it('cannot be changed in place, and clones are independent', () => {
    expect(() => { (defaultCapacitySettings.sales.PRO as { mode: string }).mode = 'CLOSED'; }).toThrow();
    expect(() => { (defaultCapacitySettings.alerts.youtubePaid as { watch: number }).watch = 1; }).toThrow();
    const copy = cloneCapacitySettings(defaultCapacitySettings);
    copy.sales.PRO = { mode: 'CLOSED', cap: null };
    expect(defaultCapacitySettings.sales.PRO.mode).toBe('OPEN');
  });
});

describe('capacity settings validation', () => {
  it('accepts the defaults and returns a fresh copy', () => {
    const read = readCapacitySettings(valid());
    expect(read).toEqual(defaultCapacitySettings);
    expect(read).not.toBe(defaultCapacitySettings);
    expect(read.sales).not.toBe(defaultCapacitySettings.sales);
  });
  it('accepts every mode, caps at the boundaries and the alert boundaries', () => {
    const s = valid();
    s.sales = { STARTER: { mode: 'CAPPED', cap: 1 }, PRO: { mode: 'CAPPED', cap: 1_000_000 }, BUSINESS: { mode: 'CLOSED', cap: null },
      EXTRA_ACCOUNT_SETS: { mode: 'CLOSED' } };
    s.alerts = {
      youtubePaid: { watch: 1, problem: 1_000_000 }, youtubeFree: { dailyCap: 1_000_000, watchPercent: 1 },
      freeCredits: { monthlyCredits: 1, watchPercent: 100 }, otherChannels: { watch: 999_999, problem: 1_000_000 },
      failures: { watchCount: 5, watchPercent: 25, problemCount: 5, problemPercent: 25 }, planCapWatchPercent: 100
    };
    expect(readCapacitySettings(s)).toEqual(s);
    expect(readCapacitySettings(JSON.parse(JSON.stringify(s)))).toEqual(s);
  });
  it('rejects anything that is not a settings object', () => {
    for (const value of [undefined, null, 'x', 3, [], [valid()], new Date()]) expectInvalid(value);
  });
  it('rejects unknown and missing keys at every level', () => {
    expectInvalid({ ...valid(), extra: 1 });
    const { alerts: _alerts, ...withoutAlerts } = valid(); expectInvalid(withoutAlerts);
    expectInvalid(withSales({ BASIC: { mode: 'OPEN', cap: null } }));
    const { PRO: _pro, ...withoutPro } = valid().sales; expectInvalid({ ...valid(), sales: withoutPro });
    expectInvalid(withSales({ PRO: { mode: 'OPEN' } }));
    expectInvalid(withSales({ PRO: { mode: 'OPEN', cap: null, note: 'x' } }));
    expectInvalid(withSales({ EXTRA_ACCOUNT_SETS: { mode: 'OPEN', cap: null } }));
    expectInvalid(withSales({ EXTRA_ACCOUNT_SETS: {} }));
    expectInvalid(withAlerts({ youtubePaid: { watch: 1 } }));
    expectInvalid(withAlerts({ youtubeFree: { dailyCap: 5, watchPercent: 80, problemPercent: 100 } }));
    expectInvalid(withAlerts({ failures: { watchCount: 10, watchPercent: 10, problemCount: 30 } }));
    const { planCapWatchPercent: _cap, ...withoutCapPercent } = valid().alerts; expectInvalid({ ...valid(), alerts: withoutCapPercent });
  });
  it('rejects unknown modes and the wrong mode set for extra sets', () => {
    for (const mode of ['open', 'PAUSED', '', null, 1]) expectInvalid(withSales({ STARTER: { mode, cap: null } }));
    expectInvalid(withSales({ EXTRA_ACCOUNT_SETS: { mode: 'CAPPED' } }));
    expectInvalid(withSales({ EXTRA_ACCOUNT_SETS: { mode: 'FULL' } }));
  });
  it('requires a whole-number cap of 1..1,000,000 only when CAPPED, and null otherwise', () => {
    for (const cap of [null, 0, -1, 1_000_001, 1.5, NaN, Infinity, '10', undefined]) {
      expectInvalid(withSales({ PRO: { mode: 'CAPPED', cap } }));
    }
    for (const mode of ['OPEN', 'CLOSED']) expectInvalid(withSales({ BUSINESS: { mode, cap: 10 } }));
    expect(readCapacitySettings(withSales({ STARTER: { mode: 'CAPPED', cap: 250 } })).sales.STARTER).toEqual({ mode: 'CAPPED', cap: 250 });
  });
  it('rejects counts and percents that are not whole numbers in range', () => {
    for (const count of [0, -1, 1_000_001, 1.5, NaN, null, '300']) {
      expectInvalid(withAlerts({ youtubePaid: { watch: count, problem: 800 } }));
      expectInvalid(withAlerts({ youtubeFree: { dailyCap: count, watchPercent: 80 } }));
      expectInvalid(withAlerts({ freeCredits: { monthlyCredits: count, watchPercent: 80 } }));
      expectInvalid(withAlerts({ failures: { watchCount: count, watchPercent: 10, problemCount: 30, problemPercent: 25 } }));
    }
    for (const percent of [0, -1, 101, 50.5, NaN, null, '80']) {
      expectInvalid(withAlerts({ youtubeFree: { dailyCap: 5, watchPercent: percent } }));
      expectInvalid(withAlerts({ freeCredits: { monthlyCredits: 20, watchPercent: percent } }));
      expectInvalid(withAlerts({ failures: { watchCount: 10, watchPercent: 10, problemCount: 30, problemPercent: percent } }));
      expectInvalid(withAlerts({ planCapWatchPercent: percent }));
    }
  });
  it('requires watch below problem and the failure watch numbers at or below the problem numbers', () => {
    expectInvalid(withAlerts({ youtubePaid: { watch: 800, problem: 800 } }));
    expectInvalid(withAlerts({ youtubePaid: { watch: 801, problem: 800 } }));
    expectInvalid(withAlerts({ otherChannels: { watch: 3000, problem: 3000 } }));
    expectInvalid(withAlerts({ failures: { watchCount: 31, watchPercent: 10, problemCount: 30, problemPercent: 25 } }));
    expectInvalid(withAlerts({ failures: { watchCount: 10, watchPercent: 26, problemCount: 30, problemPercent: 25 } }));
  });
});
