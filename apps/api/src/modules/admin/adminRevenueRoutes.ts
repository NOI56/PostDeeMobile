// Owner-only revenue route, installed as an admin console extension under
// /admin/api/revenue. Money figures are never shown to viewers. Prices, VAT,
// the store fee and the exchange rate are the cost page's saved settings.
import type { AdminCostSettingsStore } from './adminCostStore.js';
import type { AdminApiExtension } from './adminExtensions.js';
import { computeRevenueReport } from './adminRevenue.js';
import type { AdminRevenueSource } from './adminRevenueStore.js';
import { AdminError } from './trialAccess.js';

const isPlainBody = (value: unknown): value is Record<string, unknown> =>
  !!value && typeof value === 'object' && !Array.isArray(value);

export const createAdminRevenueExtension = ({ source, settings }: { source: AdminRevenueSource; settings: AdminCostSettingsStore }): AdminApiExtension =>
  (api, context) => {
    api.post('/revenue/report', context.ownerOnly, async (req, res) => {
      try {
        const body: unknown = req.body ?? {};
        if (!isPlainBody(body)) throw new AdminError('ADMIN_FILTER_INVALID', 400);
        const [stored, snapshot] = await Promise.all([settings.read(), source.read(context.now())]);
        const { planPriceThb, vatPercent, storeFeePercent, thbPerUsd } = stored.settings;
        const figures = computeRevenueReport(stored.settings, snapshot);
        res.json({ asOf: snapshot.asOf, checkedAt: context.now().toISOString(), settingsSaved: stored.saved,
          prices: { planPriceThb: { ...planPriceThb }, vatPercent, storeFeePercent, thbPerUsd }, ...figures });
      } catch (error) { context.fail(res, error, 'ADMIN_REVENUE_UNAVAILABLE'); }
    });
  };
