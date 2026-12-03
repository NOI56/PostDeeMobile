// The capacity report the admin "capacity and sales" page, the health page
// and the team push read: every check with its level and its last push.
// Read only; pushing is the monitor's job (capacityAlertMonitor.ts).
import { buildCapacityChecks } from './capacityAlerts.js';
import type { CapacityAlertSource, CapacityAlertStore } from './capacityAlertSource.js';
import type { CapacityReportReader } from './capacityReport.js';
import { salesPlans } from './capacitySettings.js';
import { emptySalesPlanCounts, type PlanSalesService } from './planSales.js';

export const createCapacityReportReader = ({ planSales, source, alertStore }: {
  planSales: Pick<PlanSalesService, 'readSettings' | 'readCounts'>;
  source: CapacityAlertSource;
  alertStore: Pick<CapacityAlertStore, 'list'>;
}): CapacityReportReader => async now => {
  const [state, measures, records] = await Promise.all([planSales.readSettings(), source.read(now), alertStore.list()]);
  const { settings } = state;
  // Paying members are counted only while a plan is capped, and fresh, so
  // the report and the push never show a number up to a minute old.
  const capped = salesPlans.some(plan => settings.sales[plan].mode === 'CAPPED');
  const paying = capped ? (await planSales.readCounts({ fresh: true })).paying : emptySalesPlanCounts();
  return { checkedAt: now.toISOString(), windowHours: 24, checks: buildCapacityChecks({ measures, settings, paying, records }) };
};
