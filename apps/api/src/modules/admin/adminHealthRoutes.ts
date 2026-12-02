// System health route for owners and viewers, installed as an admin console
// extension under /admin/api/health. Read only: one database snapshot, no
// call to any outside provider.
import { computeHealthReport } from './adminHealth.js';
import type { AdminHealthSource } from './adminHealthStore.js';
import type { AdminApiExtension } from './adminExtensions.js';
import { AdminError } from './trialAccess.js';

const isPlainBody = (value: unknown): value is Record<string, unknown> =>
  !!value && typeof value === 'object' && !Array.isArray(value);

export const createAdminHealthExtension = ({ source }: { source: AdminHealthSource }): AdminApiExtension =>
  (api, context) => {
    api.post('/health/report', async (req, res) => {
      try {
        const body: unknown = req.body ?? {};
        // The report takes no filters.
        if (!isPlainBody(body) || Object.keys(body).length > 0) throw new AdminError('ADMIN_FILTER_INVALID', 400);
        const snapshot = await source.read(context.now());
        const figures = computeHealthReport(snapshot);
        res.json({ asOf: snapshot.asOf, checkedAt: context.now().toISOString(), ...figures });
      } catch (error) { context.fail(res, error, 'ADMIN_HEALTH_UNAVAILABLE'); }
    });
  };
