// Owner-only cost and profit routes, installed as an admin console extension
// under /admin/api/costs. Financial figures are never shown to viewers.
import { recordAdminActionSafely, type AdminActionEntry } from './adminActionLog.js';
import { computeCostReport, readCostMonth, readCostSettings } from './adminCosts.js';
import type { AdminCostSettingsStore, AdminCostUsageSource } from './adminCostStore.js';
import type { AdminApiExtension } from './adminExtensions.js';
import { AdminError } from './trialAccess.js';

const isPlainBody = (value: unknown): value is Record<string, unknown> =>
  !!value && typeof value === 'object' && !Array.isArray(value);

export const createAdminCostExtension = ({ settings, usage, recordAction }: { settings: AdminCostSettingsStore; usage: AdminCostUsageSource;
  recordAction?: (entry: AdminActionEntry) => Promise<void> }): AdminApiExtension =>
  (api, context) => {
    api.post('/costs/report', context.ownerOnly, async (req, res) => {
      try {
        const now = context.now();
        const body: unknown = req.body ?? {};
        if (!isPlainBody(body)) throw new AdminError('ADMIN_FILTER_INVALID', 400);
        const month = readCostMonth(body.month, now);
        const [stored, read] = await Promise.all([settings.read(), usage.read({ from: month.from, until: month.until }, now)]);
        const figures = computeCostReport(stored.settings, read.rows);
        res.json({ month: month.month, currentMonth: month.currentMonth,
          window: { from: month.from.toISOString(), until: month.until.toISOString(), timezone: 'UTC' },
          asOf: read.asOf, checkedAt: context.now().toISOString(),
          settings: stored.settings, settingsSaved: stored.saved, settingsVersion: stored.version, settingsUpdatedAt: stored.updatedAt,
          ...figures });
      } catch (error) { context.fail(res, error, 'ADMIN_COSTS_UNAVAILABLE'); }
    });
    api.post('/costs/settings', context.ownerOnly, async (req, res) => {
      try {
        const body: unknown = req.body;
        if (!isPlainBody(body) || Object.keys(body).some(key => key !== 'expectedVersion' && key !== 'settings') ||
            !Number.isSafeInteger(body.expectedVersion) || (body.expectedVersion as number) < 0) {
          throw new AdminError('ADMIN_COSTS_INVALID', 400);
        }
        const actorId = context.actor(res).id;
        const saved = await settings.save({ expectedVersion: body.expectedVersion as number, settings: readCostSettings(body.settings), actorId });
        // No amounts in the log: who saved and which version only.
        console.info('Admin cost settings saved', JSON.stringify({ actorId, version: saved.version }));
        await recordAdminActionSafely(recordAction, { id: `cost-settings:v${saved.version}`, actorId, kind: 'COST_SETTINGS_SAVE',
          detail: { version: saved.version } });
        res.json({ status: 'ok', settings: saved.settings, settingsVersion: saved.version, settingsUpdatedAt: saved.updatedAt });
      } catch (error) { context.fail(res, error, 'ADMIN_COSTS_UNAVAILABLE'); }
    });
  };
