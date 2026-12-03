// System health route for owners and viewers, installed as an admin console
// extension under /admin/api/health. Read only: one database snapshot, no
// call to any outside provider. When the capacity alert report is wired, its
// WATCH and PROBLEM checks are added as rows after the fixed checks.
import { addHealthChecks, computeHealthReport, type HealthCheck } from './adminHealth.js';
import type { AdminHealthSource } from './adminHealthStore.js';
import type { AdminApiExtension } from './adminExtensions.js';
import { capacityHealthChecks, capacityUnavailableHealthCheck } from './adminCapacity.js';
import { AdminError } from './trialAccess.js';
import type { CapacityReportReader } from '../capacity/capacityReport.js';
import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';

const isPlainBody = (value: unknown): value is Record<string, unknown> =>
  !!value && typeof value === 'object' && !Array.isArray(value);

export const createAdminHealthExtension = ({ source, readCapacityReport }: { source: AdminHealthSource;
  readCapacityReport?: CapacityReportReader }): AdminApiExtension =>
  (api, context) => {
    // A failed capacity read never fails the page: it shows as one WATCH row, so broken alerts are not silent.
    const capacityChecks = async (now: Date): Promise<HealthCheck[]> => {
      if (!readCapacityReport) return [];
      try {
        return capacityHealthChecks(await readCapacityReport(now));
      } catch (error) {
        console.error('Admin capacity report could not be read for the health page');
        reportMonitoringError(error, { operation: 'admin.health.capacity' });
        return [capacityUnavailableHealthCheck()];
      }
    };
    api.post('/health/report', async (req, res) => {
      try {
        const body: unknown = req.body ?? {};
        // The report takes no filters.
        if (!isPlainBody(body) || Object.keys(body).length > 0) throw new AdminError('ADMIN_FILTER_INVALID', 400);
        const now = context.now();
        const [snapshot, capacity] = await Promise.all([source.read(now), capacityChecks(now)]);
        const figures = addHealthChecks(computeHealthReport(snapshot), capacity);
        res.json({ asOf: snapshot.asOf, checkedAt: context.now().toISOString(), ...figures });
      } catch (error) { context.fail(res, error, 'ADMIN_HEALTH_UNAVAILABLE'); }
    });
  };
