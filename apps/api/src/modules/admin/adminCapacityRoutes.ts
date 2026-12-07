// Capacity and sales routes, installed as an admin console extension under
// /admin/api/capacity. Owners and viewers read the plan sales switches, the
// paying members against each cap and the capacity alert checks; only owners
// save the switches and alert levels. A save clears the per-process sales
// cache at once, so members see the change on their next request. The push
// mode of the team's capacity alerts (ALL, PROBLEM_ONLY, OFF) is saved on its
// own route and row; it changes only the phone push, never the pages.
import { adminActionDetailLimit, recordAdminActionSafely, type AdminActionEntry } from './adminActionLog.js';
import { capacityPlanRows, capacitySettingsChanges } from './adminCapacity.js';
import type { AdminApiExtension } from './adminExtensions.js';
import { AdminError } from './trialAccess.js';
import { createMemoryCapacityAlertPushStore, readCapacityAlertPushSetting, type CapacityAlertPushState,
  type CapacityAlertPushStore } from '../capacity/capacityAlertPush.js';
import { readCapacitySettings } from '../capacity/capacitySettings.js';
import type { CapacitySettingsStore } from '../capacity/capacitySettingsStore.js';
import type { PlanSalesService } from '../capacity/planSales.js';
import type { CapacityReport, CapacityReportReader } from '../capacity/capacityReport.js';
import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';

const isPlainBody = (value: unknown): value is Record<string, unknown> =>
  !!value && typeof value === 'object' && !Array.isArray(value);
const alertPushAnswer = (state: CapacityAlertPushState) => ({ mode: state.mode, updatedAt: state.updatedAt });

export const createAdminCapacityExtension = ({ settings, planSales, readReport, recordAction, alertPush }: {
  settings: CapacitySettingsStore; planSales: Pick<PlanSalesService, 'readCounts' | 'invalidate'>;
  readReport?: CapacityReportReader; recordAction?: (entry: AdminActionEntry) => Promise<void>;
  /** The store the alert monitor reads; in memory when not given (local preview). */
  alertPush?: CapacityAlertPushStore;
}): AdminApiExtension =>
  (api, context) => {
    const pushStore = alertPush ?? createMemoryCapacityAlertPushStore({ now: context.now });
    // The alert report is extra: when it cannot be read the page still shows the sales switches and counts.
    const readReportSafely = async (now: Date): Promise<{ report: CapacityReport | null; failed: boolean }> => {
      if (!readReport) return { report: null, failed: false };
      try {
        return { report: await readReport(now), failed: false };
      } catch (error) {
        console.error('Admin capacity report could not be read');
        reportMonitoringError(error, { operation: 'admin.capacity.report' });
        return { report: null, failed: true };
      }
    };

    api.post('/capacity/report', async (req, res) => {
      try {
        const body: unknown = req.body ?? {};
        // The report takes no filters.
        if (!isPlainBody(body) || Object.keys(body).length > 0) throw new AdminError('ADMIN_FILTER_INVALID', 400);
        const now = context.now();
        // Settings straight from the store and counts read fresh, so the page never shows the 30/60-second member cache.
        const [stored, counts, alerts, push] = await Promise.all([settings.read(), planSales.readCounts({ fresh: true }), readReportSafely(now),
          pushStore.read()]);
        res.json({ checkedAt: now.toISOString(),
          settings: stored.settings, settingsSaved: stored.saved, settingsVersion: stored.version, settingsUpdatedAt: stored.updatedAt,
          plans: capacityPlanRows(stored.settings, counts),
          extraAccountSets: { mode: stored.settings.sales.EXTRA_ACCOUNT_SETS.mode },
          alertPush: alertPushAnswer(push),
          report: alerts.report,
          ...(alerts.failed ? { reportError: true } : {}) });
      } catch (error) { context.fail(res, error, 'ADMIN_CAPACITY_UNAVAILABLE'); }
    });

    api.post('/capacity/settings', context.ownerOnly, async (req, res) => {
      try {
        const body: unknown = req.body;
        if (!isPlainBody(body) || Object.keys(body).some(key => key !== 'expectedVersion' && key !== 'settings') ||
            !Number.isSafeInteger(body.expectedVersion) || (body.expectedVersion as number) < 0) {
          throw new AdminError('ADMIN_CAPACITY_INVALID', 400);
        }
        const expectedVersion = body.expectedVersion as number;
        const next = readCapacitySettings(body.settings);
        const actorId = context.actor(res).id;
        // Read first only to log what changed; the save itself still refuses a stale version atomically.
        const before = await settings.read();
        if (before.version !== expectedVersion) throw new AdminError('ADMIN_CAPACITY_CHANGED', 409);
        const saved = await settings.save({ expectedVersion, settings: next, actorId });
        planSales.invalidate();
        console.info('Admin capacity settings saved', JSON.stringify({ actorId, version: saved.version }));
        let detail: Record<string, unknown> = { version: saved.version, changes: capacitySettingsChanges(before.settings, saved.settings) };
        // Every field changed at once still fits; this only guards the log's size limit.
        if (JSON.stringify(detail).length > adminActionDetailLimit) detail = { version: saved.version, changesOmitted: true };
        await recordAdminActionSafely(recordAction, { id: `capacity-settings:v${saved.version}`, actorId, kind: 'CAPACITY_SETTINGS_SAVE', detail });
        res.json({ status: 'ok', settings: saved.settings, settingsVersion: saved.version, settingsUpdatedAt: saved.updatedAt });
      } catch (error) { context.fail(res, error, 'ADMIN_CAPACITY_UNAVAILABLE'); }
    });

    // Body exactly { mode }. Last write wins; an unchanged mode is answered without a write or a log row.
    // Logged with the existing CAPACITY_SETTINGS_SAVE kind (no new kind: older code and the history
    // filter already know it) and no detail.version, which counts saves of the global row.
    api.post('/capacity/alert-push', context.ownerOnly, async (req, res) => {
      try {
        const { mode } = readCapacityAlertPushSetting(req.body);
        const before = await pushStore.read();
        if (before.mode === mode) { res.json({ status: 'ok', alertPush: alertPushAnswer(before) }); return; }
        const actorId = context.actor(res).id;
        const saved = await pushStore.save({ mode, actorId });
        console.info('Admin capacity alert push saved', JSON.stringify({ actorId, mode: saved.mode, version: saved.version }));
        await recordAdminActionSafely(recordAction, { id: `capacity-alert-push:v${saved.version}`, actorId, kind: 'CAPACITY_SETTINGS_SAVE',
          detail: { changes: [{ field: 'alertPush.mode', from: before.mode, to: saved.mode }] } });
        res.json({ status: 'ok', alertPush: alertPushAnswer(saved) });
      } catch (error) { context.fail(res, error, 'ADMIN_CAPACITY_UNAVAILABLE'); }
    });
  };
