import { describe, expect, it, vi } from 'vitest';
import { createMemoryCapacityAlertSource, createMemoryCapacityAlertStore } from './capacityAlertSource.js';
import { emptyCapacityMeasures } from './capacityAlerts.js';
import { createCapacityReportReader } from './capacityReportReader.js';
import { cloneCapacitySettings, defaultCapacitySettings } from './capacitySettings.js';
import { createMemoryCapacitySettingsStore } from './capacitySettingsStore.js';
import { createPlanSalesService, emptySalesPlanCounts, type SalesCounts } from './planSales.js';

const now = new Date('2026-12-04T12:00:00.000Z');

describe('capacity report reader', () => {
  it('builds the report from the measured numbers and the last pushes, without reading counts while no plan is capped', async () => {
    const readCounts = vi.fn(async (): Promise<SalesCounts> => ({ paying: emptySalesPlanCounts(), trials: emptySalesPlanCounts() }));
    const planSales = createPlanSalesService({ settings: createMemoryCapacitySettingsStore(), readCounts, now: () => now });
    const measures = emptyCapacityMeasures();
    measures.platforms.YOUTUBE_SHORTS.paid = 320;
    const alertStore = createMemoryCapacityAlertStore({ now: () => now });
    await alertStore.claim({ checkId: 'posts:YOUTUBE_SHORTS:PAID', level: 'WATCH', value: 300, sentAt: new Date('2026-12-04T06:00:00.000Z'), previous: null });
    const read = vi.fn(createMemoryCapacityAlertSource(measures).read);
    const report = await createCapacityReportReader({ planSales, source: { read }, alertStore })(now);
    expect(read).toHaveBeenCalledWith(now);
    expect(readCounts).not.toHaveBeenCalled();
    expect(report.checkedAt).toBe(now.toISOString());
    expect(report.windowHours).toBe(24);
    expect(report.checks.find(c => c.id === 'posts:YOUTUBE_SHORTS:PAID')).toMatchObject({
      value: 320, level: 'WATCH', lastSentLevel: 'WATCH', lastSentAt: '2026-12-04T06:00:00.000Z'
    });
    expect(report.checks.some(c => c.kind === 'PLAN_CAP')).toBe(false);
  });

  it('reads fresh paying counts for capped plans', async () => {
    let paying = { STARTER: 1, PRO: 95, BUSINESS: 0 };
    const readCounts = vi.fn(async (): Promise<SalesCounts> => ({ paying: { ...paying }, trials: emptySalesPlanCounts() }));
    const settings = createMemoryCapacitySettingsStore();
    const saved = cloneCapacitySettings(defaultCapacitySettings);
    saved.sales.PRO = { mode: 'CAPPED', cap: 100 };
    await settings.save({ expectedVersion: 0, settings: saved, actorId: 'owner' });
    const planSales = createPlanSalesService({ settings, readCounts, now: () => now });
    const reader = createCapacityReportReader({ planSales, source: createMemoryCapacityAlertSource(), alertStore: createMemoryCapacityAlertStore() });
    expect((await reader(now)).checks.find(c => c.id === 'planCap:PRO')).toMatchObject({ value: 95, watchAt: 90, problemAt: 100, level: 'WATCH' });
    paying = { STARTER: 1, PRO: 100, BUSINESS: 0 };
    // Within the counts cache time, the report still sees the new count.
    expect((await reader(now)).checks.find(c => c.id === 'planCap:PRO')).toMatchObject({ value: 100, level: 'PROBLEM' });
    expect(readCounts).toHaveBeenCalledTimes(2);
  });

  it('passes a failed read on to the caller', async () => {
    const planSales = createPlanSalesService({ settings: createMemoryCapacitySettingsStore(),
      readCounts: async () => ({ paying: emptySalesPlanCounts(), trials: emptySalesPlanCounts() }) });
    const reader = createCapacityReportReader({ planSales,
      source: { read: async () => { throw new Error('database down'); } }, alertStore: createMemoryCapacityAlertStore() });
    await expect(reader(now)).rejects.toThrow('database down');
  });
});
