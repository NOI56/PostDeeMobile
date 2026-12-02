// The unified admin history under /admin/api/history/list, for owners and viewers.
import type { AdminApiExtension } from './adminExtensions.js';
import { historyKindCategory, readHistoryRequest } from './adminHistory.js';
import type { AdminHistoryReader } from './adminHistoryStore.js';
import { adminRoleOf } from './adminNotes.js';

export const createAdminHistoryExtension = ({ reader }: { reader: AdminHistoryReader }): AdminApiExtension => (api, context) => {
  api.post('/history/list', async (req, res) => {
    try {
      const callerId = context.actor(res).id;
      const { query } = readHistoryRequest(req.body, callerId);
      const asOf = context.now();
      const page = await reader.read(query, asOf);
      res.json({ rows: page.rows.map(entry => ({ id: `${entry.source}:${entry.sourceId}`, source: entry.source, kind: entry.kind,
        category: historyKindCategory(entry.kind), createdAt: entry.createdAt.toISOString(),
        actor: { id: entry.actorId, role: adminRoleOf(context.config, entry.actorId), you: entry.actorId === callerId },
        member: entry.member, memberId: entry.memberId, detail: entry.detail })),
      ...(page.nextCursor ? { nextCursor: page.nextCursor } : {}), asOf: asOf.toISOString(), checkedAt: context.now().toISOString() });
    } catch (error) { context.fail(res, error, 'ADMIN_HISTORY_UNAVAILABLE'); }
  });
};
