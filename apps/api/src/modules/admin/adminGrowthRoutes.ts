// Growth report route (owner and viewer), installed as an admin console
// extension under /admin/api/growth. Counts only, no money.
import { computeGrowthReport, readGrowthDays } from './adminGrowth.js';
import type { AdminGrowthSource } from './adminGrowthStore.js';
import type { AdminApiExtension } from './adminExtensions.js';
import { AdminError } from './trialAccess.js';

const isPlainBody = (value: unknown): value is Record<string, unknown> =>
  !!value && typeof value === 'object' && !Array.isArray(value);

export const createAdminGrowthExtension = ({ source }: { source: AdminGrowthSource }): AdminApiExtension =>
  (api, context) => {
    api.post('/growth/report', async (req, res) => {
      try {
        const body: unknown = req.body ?? {};
        if (!isPlainBody(body) || Object.keys(body).some(key => key !== 'days')) throw new AdminError('ADMIN_FILTER_INVALID', 400);
        const days = readGrowthDays(body.days);
        const snapshot = await source.read({ asOf: context.now(), days });
        if (snapshot.days !== days) throw new Error('Growth source answered another period');
        res.json({ asOf: snapshot.asOf, checkedAt: context.now().toISOString(), ...computeGrowthReport(snapshot) });
      } catch (error) { context.fail(res, error, 'ADMIN_GROWTH_UNAVAILABLE'); }
    });
  };
