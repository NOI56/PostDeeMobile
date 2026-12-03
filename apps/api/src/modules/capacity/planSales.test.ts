import { describe, expect, it, vi } from 'vitest';
import type { SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { defaultCapacitySettings, type CapacitySettings, type PlanSalesMode, type SalesPlan } from './capacitySettings.js';
import { createMemoryCapacitySettingsStore, type CapacitySettingsState } from './capacitySettingsStore.js';
import {
  createMemorySalesCountsReader, createPlanSalesService, createPrismaSalesCountsReader, emptySalesPlanCounts, evaluatePlanSales,
  openPlanSales, readPurchasePlan, readPurchaseSalesRefusal, type MemberPlanSales, type PlanSalesEntry, type SalesCounts, type SalesPlanCounts
} from './planSales.js';

const open: PlanSalesEntry = { open: true, reason: null };
const closed: PlanSalesEntry = { open: false, reason: 'CLOSED' };
const full: PlanSalesEntry = { open: false, reason: 'FULL' };
const settingsWith = (sales: Partial<Record<SalesPlan, { mode: PlanSalesMode; cap: number | null }>>, extraSets: 'OPEN' | 'CLOSED' = 'OPEN') => {
  const settings = structuredClone(defaultCapacitySettings);
  Object.assign(settings.sales, sales, { EXTRA_ACCOUNT_SETS: { mode: extraSets } });
  return settings;
};
const counts = (paying: Partial<SalesPlanCounts> = {}): SalesPlanCounts => ({ ...emptySalesPlanCounts(), ...paying });
const memberPlans: SubscriptionPlan[] = ['BASIC', 'STARTER', 'PRO', 'BUSINESS'];
const salesPlans: SalesPlan[] = ['STARTER', 'PRO', 'BUSINESS'];
const rank = { BASIC: 0, STARTER: 1, PRO: 2, BUSINESS: 3 } as const;

describe('evaluatePlanSales', () => {
  it('opens everything with the defaults, for every member', () => {
    for (const purchasedPlan of memberPlans) {
      expect(evaluatePlanSales({ purchasedPlan, settings: defaultCapacitySettings, paying: counts({ PRO: 1_000_000 }) }))
        .toEqual(openPlanSales());
    }
    expect(openPlanSales()).toEqual({ STARTER: open, PRO: open, BUSINESS: open, EXTRA_ACCOUNT_SETS: open });
  });

  for (const plan of salesPlans) {
    describe(plan, () => {
      const evaluate = (purchasedPlan: SubscriptionPlan, mode: PlanSalesMode, cap: number | null, paying: number) =>
        evaluatePlanSales({ purchasedPlan, settings: settingsWith({ [plan]: { mode, cap } }), paying: counts({ [plan]: paying }) })[plan];
      const movingUp = memberPlans.filter(p => rank[p] < rank[plan]);
      const notMovingUp = memberPlans.filter(p => rank[p] >= rank[plan]);

      it('is open in OPEN mode', () => {
        for (const purchasedPlan of memberPlans) expect(evaluate(purchasedPlan, 'OPEN', null, 999)).toEqual(open);
      });
      it('is closed in CLOSED mode for a member moving up into it', () => {
        for (const purchasedPlan of movingUp) expect(evaluate(purchasedPlan, 'CLOSED', null, 0)).toEqual(closed);
      });
      it('is full in CAPPED mode at and above the cap, and open below it, for a member moving up into it', () => {
        for (const purchasedPlan of movingUp) {
          expect(evaluate(purchasedPlan, 'CAPPED', 10, 9)).toEqual(open);
          expect(evaluate(purchasedPlan, 'CAPPED', 10, 10)).toEqual(full);
          expect(evaluate(purchasedPlan, 'CAPPED', 10, 11)).toEqual(full);
          expect(evaluate(purchasedPlan, 'CAPPED', 1, 0)).toEqual(open);
        }
      });
      it('never blocks a member who already pays for it or for a higher plan (moving down)', () => {
        for (const purchasedPlan of notMovingUp) {
          expect(evaluate(purchasedPlan, 'CLOSED', null, 0)).toEqual(open);
          expect(evaluate(purchasedPlan, 'CAPPED', 10, 10)).toEqual(open);
          expect(evaluate(purchasedPlan, 'CAPPED', 1, 500)).toEqual(open);
        }
      });
    });
  }

  it('evaluates each plan on its own count and mode', () => {
    const sales = evaluatePlanSales({ purchasedPlan: 'STARTER',
      settings: settingsWith({ STARTER: { mode: 'CLOSED', cap: null }, PRO: { mode: 'CAPPED', cap: 5 }, BUSINESS: { mode: 'CAPPED', cap: 5 } }),
      paying: counts({ STARTER: 100, PRO: 5, BUSINESS: 4 }) });
    expect(sales).toEqual({ STARTER: open, PRO: full, BUSINESS: open, EXTRA_ACCOUNT_SETS: open });
  });

  it('opens or closes extra account sets for everyone', () => {
    for (const purchasedPlan of memberPlans) {
      expect(evaluatePlanSales({ purchasedPlan, settings: settingsWith({}, 'CLOSED'), paying: counts() }).EXTRA_ACCOUNT_SETS).toEqual(closed);
      expect(evaluatePlanSales({ purchasedPlan, settings: settingsWith({}, 'OPEN'), paying: counts() }).EXTRA_ACCOUNT_SETS).toEqual(open);
    }
  });
});

describe('readPurchasePlan', () => {
  it('accepts a missing plan and the four products', () => {
    expect(readPurchasePlan(undefined)).toEqual({ ok: true, plan: null });
    for (const plan of ['STARTER', 'PRO', 'BUSINESS', 'EXTRA_ACCOUNT_SETS']) expect(readPurchasePlan(plan)).toEqual({ ok: true, plan });
  });
  it('refuses any other present value', () => {
    for (const plan of [null, 'BASIC', 'pro', '', 'ENTERPRISE', 1, {}, ['PRO']]) expect(readPurchasePlan(plan)).toEqual({ ok: false });
  });
});

describe('readPurchaseSalesRefusal', () => {
  const sales = (overrides: Partial<MemberPlanSales> = {}): MemberPlanSales => ({ ...openPlanSales(), ...overrides });
  const refusal = (input: Partial<Parameters<typeof readPurchaseSalesRefusal>[0]>) =>
    readPurchaseSalesRefusal({ plan: null, salesProtocol: undefined, purchasedPlan: 'BASIC', sales: sales(), ...input });

  it('allows everything while every product is open', () => {
    for (const plan of [null, 'STARTER', 'PRO', 'BUSINESS', 'EXTRA_ACCOUNT_SETS'] as const) {
      for (const salesProtocol of [undefined, 1]) expect(refusal({ plan, salesProtocol })).toBeNull();
    }
  });
  it('names the plan and the reason for new builds', () => {
    expect(refusal({ plan: 'PRO', salesProtocol: 1, sales: sales({ PRO: full }) })).toEqual({ code: 'PLAN_SALES_FULL', plan: 'PRO' });
    expect(refusal({ plan: 'STARTER', salesProtocol: 1, sales: sales({ STARTER: closed }) })).toEqual({ code: 'PLAN_SALES_CLOSED', plan: 'STARTER' });
    expect(refusal({ plan: 'BUSINESS', salesProtocol: 1, sales: sales({ BUSINESS: full }) })).toEqual({ code: 'PLAN_SALES_FULL', plan: 'BUSINESS' });
    expect(refusal({ plan: 'EXTRA_ACCOUNT_SETS', salesProtocol: 1, sales: sales({ EXTRA_ACCOUNT_SETS: closed }) }))
      .toEqual({ code: 'PLAN_SALES_CLOSED', plan: 'EXTRA_ACCOUNT_SETS' });
    expect(refusal({ plan: 'PRO', salesProtocol: 1, sales: sales({ STARTER: closed, BUSINESS: full }) })).toBeNull();
  });
  it('keeps BUSINESS_PLAN_UNAVAILABLE for installed builds asking for Business', () => {
    expect(refusal({ plan: 'BUSINESS', sales: sales({ BUSINESS: closed }) })).toEqual({ code: 'BUSINESS_PLAN_UNAVAILABLE' });
    expect(refusal({ plan: 'BUSINESS', salesProtocol: 2, sales: sales({ BUSINESS: full }) })).toEqual({ code: 'BUSINESS_PLAN_UNAVAILABLE' });
  });
  it('refuses an installed build without a plan only when a free member can buy neither Starter nor Pro', () => {
    expect(refusal({ sales: sales({ STARTER: closed, PRO: full }) })).toEqual({ code: 'PLAN_SALES_CLOSED', plan: null });
    expect(refusal({ sales: sales({ STARTER: full, PRO: full, BUSINESS: closed, EXTRA_ACCOUNT_SETS: closed }) }))
      .toEqual({ code: 'PLAN_SALES_CLOSED', plan: null });
    expect(refusal({ sales: sales({ STARTER: closed }) })).toBeNull();
    expect(refusal({ sales: sales({ PRO: full }) })).toBeNull();
    for (const purchasedPlan of ['STARTER', 'PRO', 'BUSINESS'] as const) {
      expect(refusal({ purchasedPlan, sales: sales({ STARTER: closed, PRO: closed }) })).toBeNull();
    }
    expect(refusal({ salesProtocol: 1, sales: sales({ STARTER: closed, PRO: closed }) })).toEqual({ code: 'PLAN_SALES_CLOSED', plan: null });
  });
  it('refuses an explicit plan that is not open even without the sales protocol', () => {
    expect(refusal({ plan: 'PRO', sales: sales({ PRO: closed }) })).toEqual({ code: 'PLAN_SALES_CLOSED', plan: 'PRO' });
  });
});

describe('sales counts readers', () => {
  it('memory reader answers zeros by default, or the given counts', async () => {
    const now = new Date('2026-12-04T00:00:00.000Z');
    expect(await createMemorySalesCountsReader()(now)).toEqual({ paying: counts(), trials: counts() });
    const given: SalesCounts = { paying: counts({ PRO: 3 }), trials: counts({ STARTER: 2 }) };
    const reader = createMemorySalesCountsReader(given);
    const read = await reader(now);
    expect(read).toEqual(given);
    read.paying.PRO = 99;
    expect((await reader(now)).paying.PRO).toBe(3);
    const at = vi.fn((_now: Date) => given);
    await createMemorySalesCountsReader(at)(now);
    expect(at).toHaveBeenCalledWith(now);
  });
  it('Prisma reader maps one grouped query of paying members and active trials', async () => {
    const $queryRaw = vi.fn(async () => [
      { kind: 'paying', plan: 'PRO', n: 3n }, { kind: 'paying', plan: 'BUSINESS', n: 1 },
      { kind: 'trial', plan: 'STARTER', n: '2' }, { kind: 'trial', plan: 'PRO', n: 0n }
    ]);
    const read = await createPrismaSalesCountsReader({ $queryRaw } as never)(new Date('2026-12-04T00:00:00.000Z'));
    expect(read).toEqual({ paying: counts({ PRO: 3, BUSINESS: 1 }), trials: counts({ STARTER: 2 }) });
    expect($queryRaw).toHaveBeenCalledTimes(1);
    const sql = ($queryRaw.mock.calls[0] as unknown[])[0] as { sql: string; values: unknown[] };
    expect(sql.sql).toContain('"Subscription"');
    expect(sql.sql).toContain('"AdminTrialAccess"');
    expect(sql.sql).toContain("s.plan <> 'BASIC'");
    expect(sql.values).toContainEqual(new Date('2026-12-04T00:00:00.000Z'));
  });
  it('Prisma reader refuses rows it does not understand', async () => {
    for (const row of [{ kind: 'paying', plan: 'BASIC', n: 1 }, { kind: 'other', plan: 'PRO', n: 1 }, { kind: 'paying', plan: 'PRO', n: -1 },
      { kind: 'trial', plan: 'PRO', n: 'x' }]) {
      await expect(createPrismaSalesCountsReader({ $queryRaw: async () => [row] } as never)(new Date())).rejects.toThrow();
    }
  });
});

describe('createPlanSalesService', () => {
  const fixture = (initial: CapacitySettings = defaultCapacitySettings, paying: Partial<SalesPlanCounts> = {}) => {
    let time = Date.parse('2026-12-04T10:00:00.000Z');
    const store = createMemoryCapacitySettingsStore({ initial: { settings: initial, version: 1, updatedBy: 'owner-a',
      updatedAt: new Date(time) } });
    const read = vi.fn(store.read);
    let current: SalesCounts = { paying: counts(paying), trials: counts({ PRO: 1 }) };
    const readCounts = vi.fn(async (_now: Date) => structuredClone(current));
    const service = createPlanSalesService({ settings: { read }, readCounts, now: () => new Date(time) });
    return { service, store, read, readCounts, advance: (ms: number) => { time += ms; },
      setCounts: (next: Partial<SalesPlanCounts>) => { current = { ...current, paying: counts(next) }; } };
  };

  it('answers every product open with the defaults and never reads counts while nothing is capped', async () => {
    const { service, readCounts } = fixture(settingsWith({ PRO: { mode: 'CLOSED', cap: null } }));
    expect(await service.readForMember('BASIC')).toEqual({ ...openPlanSales(), PRO: closed });
    expect(await service.readForMember('PRO')).toEqual(openPlanSales());
    expect(readCounts).not.toHaveBeenCalled();
  });
  it('reads counts when a plan is capped and applies the cap for the member', async () => {
    const { service, readCounts } = fixture(settingsWith({ PRO: { mode: 'CAPPED', cap: 2 } }), { PRO: 2 });
    expect((await service.readForMember('STARTER')).PRO).toEqual(full);
    expect((await service.readForMember('PRO')).PRO).toEqual(open);
    expect((await service.readForMember('BUSINESS')).PRO).toEqual(open);
    expect(readCounts).toHaveBeenCalledTimes(1);
    expect(readCounts).toHaveBeenCalledWith(new Date('2026-12-04T10:00:00.000Z'));
  });
  it('keeps settings for 30 seconds and counts for 60 seconds', async () => {
    const { service, read, readCounts, store, advance, setCounts } = fixture(settingsWith({ STARTER: { mode: 'CAPPED', cap: 5 } }), { STARTER: 4 });
    expect((await service.readForMember('BASIC')).STARTER).toEqual(open);
    await store.save({ expectedVersion: 1, settings: settingsWith({ STARTER: { mode: 'CAPPED', cap: 5 } }, 'CLOSED'), actorId: 'owner-b' });
    setCounts({ STARTER: 5 });
    advance(29_999);
    expect(await service.readForMember('BASIC')).toEqual(openPlanSales());
    expect(read).toHaveBeenCalledTimes(1);
    advance(1);
    expect(await service.readForMember('BASIC')).toEqual({ ...openPlanSales(), EXTRA_ACCOUNT_SETS: closed });
    expect(read).toHaveBeenCalledTimes(2);
    expect(readCounts).toHaveBeenCalledTimes(1);
    advance(29_999);
    expect((await service.readForMember('BASIC')).STARTER).toEqual(open);
    advance(1);
    expect((await service.readForMember('BASIC')).STARTER).toEqual(full);
    expect(readCounts).toHaveBeenCalledTimes(2);
  });
  it('clears both caches at once on invalidate()', async () => {
    const { service, read, readCounts, store, setCounts } = fixture(settingsWith({ PRO: { mode: 'CAPPED', cap: 3 } }), { PRO: 1 });
    expect((await service.readForMember('BASIC')).PRO).toEqual(open);
    await store.save({ expectedVersion: 1, settings: settingsWith({ PRO: { mode: 'CAPPED', cap: 2 } }), actorId: 'owner-b' });
    setCounts({ PRO: 2 });
    service.invalidate();
    expect((await service.readForMember('BASIC')).PRO).toEqual(full);
    expect(read).toHaveBeenCalledTimes(2);
    expect(readCounts).toHaveBeenCalledTimes(2);
  });
  it('shares one read between concurrent callers', async () => {
    const { service, read, readCounts } = fixture(settingsWith({ BUSINESS: { mode: 'CAPPED', cap: 1 } }));
    await Promise.all([service.readForMember('BASIC'), service.readForMember('PRO'), service.readSettings(), service.readCounts()]);
    expect(read).toHaveBeenCalledTimes(1);
    expect(readCounts).toHaveBeenCalledTimes(1);
  });
  it('does not keep a failed read', async () => {
    const { service, read } = fixture();
    read.mockRejectedValueOnce(new Error('database unavailable'));
    await expect(service.readForMember('BASIC')).rejects.toThrow('database unavailable');
    expect(await service.readForMember('BASIC')).toEqual(openPlanSales());
    expect(read).toHaveBeenCalledTimes(2);
  });
  it('does not let a read started before invalidate() fill the cache', async () => {
    const { service, read } = fixture();
    let release!: (state: CapacitySettingsState) => void;
    read.mockImplementationOnce(() => new Promise(resolve => { release = resolve; }));
    const pending = service.readSettings();
    service.invalidate();
    release({ settings: settingsWith({ PRO: { mode: 'CLOSED', cap: null } }), saved: true, version: 1, updatedAt: null });
    await pending;
    expect((await service.readForMember('BASIC')).PRO).toEqual(open);
    expect(read).toHaveBeenCalledTimes(2);
  });
  it('reads the saved settings state and the counts for the admin page, fresh on request', async () => {
    const { service, readCounts, setCounts } = fixture(defaultCapacitySettings, { STARTER: 7 });
    expect(await service.readSettings()).toMatchObject({ saved: true, version: 1, settings: defaultCapacitySettings });
    expect(await service.readCounts()).toEqual({ paying: counts({ STARTER: 7 }), trials: counts({ PRO: 1 }) });
    setCounts({ STARTER: 8 });
    expect((await service.readCounts()).paying.STARTER).toBe(7);
    expect((await service.readCounts({ fresh: true })).paying.STARTER).toBe(8);
    expect((await service.readCounts()).paying.STARTER).toBe(8);
    expect(readCounts).toHaveBeenCalledTimes(2);
  });
  it('honours custom cache times', async () => {
    const read = vi.fn(async (): Promise<CapacitySettingsState> => ({ settings: defaultCapacitySettings, saved: false, version: 0, updatedAt: null }));
    let time = 0;
    const service = createPlanSalesService({ settings: { read }, readCounts: createMemorySalesCountsReader(), now: () => new Date(time),
      settingsTtlMs: 0 });
    await service.readSettings();
    await service.readSettings();
    expect(read).toHaveBeenCalledTimes(2);
    time += 1;
    await service.readSettings();
    expect(read).toHaveBeenCalledTimes(3);
  });
});
