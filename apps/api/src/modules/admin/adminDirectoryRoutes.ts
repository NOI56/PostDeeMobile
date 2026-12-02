// Advanced member search (owners and viewers) and the whole-set CSV export
// (owners with a recent sign-in), installed as an admin console extension
// under /admin/api/directory.
import { DIRECTORY_EXPORT_LIMIT, directoryCsv, directoryCsvFilename, readDirectoryFilters } from './adminDirectory.js';
import type { DirectorySource } from './adminDirectoryStore.js';
import type { AdminApiExtension } from './adminExtensions.js';
import { AdminError } from './trialAccess.js';

/** Writes one MEMBER_EXPORT row to the admin action log; a rejection stops the export. */
export type DirectoryExportRecorder = (entry: { actorId: string; kind: 'MEMBER_EXPORT'; detail: Record<string, unknown> }) => Promise<void>;

export const createAdminDirectoryExtension = ({ source, recordAction }: { source: DirectorySource; recordAction: DirectoryExportRecorder }): AdminApiExtension =>
  (api, context) => {
    api.post('/directory/search', async (req, res) => {
      try {
        const { filters, cursor } = readDirectoryFilters(req.body, { allowCursor: true });
        const page = await source.search({ filters, cursor, asOf: context.now() });
        res.json({ rows: page.rows, total: page.total, totalCapped: page.totalCapped,
          ...(page.nextCursor ? { nextCursor: page.nextCursor } : {}), filters, asOf: page.asOf, checkedAt: context.now().toISOString() });
      } catch (error) { context.fail(res, error, 'ADMIN_DIRECTORY_UNAVAILABLE'); }
    });
    // Fail-closed: the file is sent only after the action log row is written,
    // and a set larger than the limit is neither sent nor logged.
    api.post('/directory/export', context.ownerOnly, context.recentSignIn, async (req, res) => {
      try {
        const { filters } = readDirectoryFilters(req.body, { allowCursor: false });
        const now = context.now();
        const result = await source.exportRows({ filters, asOf: now, limit: DIRECTORY_EXPORT_LIMIT });
        if (result.tooMany || result.rows.length > DIRECTORY_EXPORT_LIMIT) throw new AdminError('ADMIN_EXPORT_TOO_LARGE', 409);
        const csv = directoryCsv(result.rows);
        try {
          await recordAction({ actorId: context.actor(res).id, kind: 'MEMBER_EXPORT', detail: { rows: result.rows.length, filters } });
        } catch (error) {
          console.error('Admin action log write failed', JSON.stringify({ kind: 'MEMBER_EXPORT', error: error instanceof Error ? error.name : 'unknown' }));
          throw new AdminError('ADMIN_DIRECTORY_UNAVAILABLE', 503);
        }
        res.type('text/csv').set('Content-Disposition', `attachment; filename="${directoryCsvFilename(now)}"`).send(csv);
      } catch (error) { context.fail(res, error, 'ADMIN_DIRECTORY_UNAVAILABLE'); }
    });
  };
