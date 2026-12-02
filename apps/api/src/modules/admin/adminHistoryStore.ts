// Readers for the unified admin history (rules in adminHistory.ts). Each
// source returns its rows after the cursor in its own order; mergeHistoryPage
// makes the page. The PostgreSQL reader runs its three reads in one read-only
// snapshot.
import type { Prisma, PrismaClient } from '@prisma/client';
import type { AdminAccountDeletionStore } from './adminAccountDeletion.js';
import type { MemoryAdminActionLog } from './adminActionLog.js';
import { readSnapshot } from './adminDataSource.js';
import { historyCursorBound, mergeHistoryPage, type HistoryCursorBound, type HistoryEntry, type HistoryMember,
  type HistoryQuery, type HistorySource } from './adminHistory.js';
import type { TrialAccessStore } from './trialAccess.js';

export type AdminHistoryPage = { rows: HistoryEntry[]; nextCursor?: string };
export type AdminHistoryReader = { read: (query: HistoryQuery, asOf: Date) => Promise<AdminHistoryPage> };

const plainObject = (value: unknown): Record<string, unknown> =>
  value && typeof value === 'object' && !Array.isArray(value) ? value as Record<string, unknown> : {};

// --- Memory ---------------------------------------------------------------
// The memory reader plays the database: its own id order is plain string order.
type MemberLookup = (id: string) => Promise<{ id: string; email: string; displayName?: string | null } | null>;
const byIdDesc = (a: HistoryEntry, b: HistoryEntry) => a.sourceId < b.sourceId ? 1 : a.sourceId > b.sourceId ? -1 : 0;
const afterBound = (entry: HistoryEntry, bound: HistoryCursorBound | undefined) => {
  if (!bound) return true;
  const time = entry.createdAt.getTime(); const at = bound.before.getTime();
  if (time !== at) return time < at;
  return bound.sameTime === 'ALL' ? true : bound.sameTime === 'NONE' ? false : entry.sourceId < bound.sameTime.idBelow;
};
const memberMatches = (member: HistoryMember | null, memberId: string | null, query: string) => {
  const needle = query.toLowerCase();
  return memberId === query || !!member && (member.email.toLowerCase().includes(needle) || (member.displayName ?? '').toLowerCase().includes(needle));
};

/**
 * Memory history for the local preview and tests. Rows of a member the lookup
 * no longer finds are left out, like the database cascade does.
 */
export const createMemoryAdminHistoryReader = ({ trials, accountDeletions, actionLog, members }: {
  trials?: Pick<TrialAccessStore, 'history'>; accountDeletions?: Pick<AdminAccountDeletionStore, 'history'>;
  actionLog?: Pick<MemoryAdminActionLog, 'rows'>; members?: MemberLookup } = {}): AdminHistoryReader => {
  const lookup = async (id: string): Promise<HistoryMember | null | undefined> => {
    if (!members) return undefined;
    const found = await members(id);
    return found ? { id: found.id, email: found.email, displayName: found.displayName ?? null } : null;
  };
  const load = async (source: HistorySource): Promise<HistoryEntry[]> => {
    if (source === 'TRIAL') {
      const rows = await Promise.all((await trials?.history() ?? []).map(async audit => {
        const member = await lookup(audit.userId);
        if (member === null) return null;
        return { source, sourceId: audit.requestId, createdAt: new Date(audit.createdAt), kind: `TRIAL_${audit.action}`, actorId: audit.actorId,
          member: member ?? { id: audit.userId, email: '', displayName: null }, memberId: audit.userId,
          detail: { plan: audit.plan, days: audit.days, reason: audit.reason, before: audit.before, after: audit.after } } satisfies HistoryEntry;
      }));
      return rows.filter(row => row !== null);
    }
    if (source === 'DELETION') {
      return (await accountDeletions?.history() ?? []).map(record => ({ source, sourceId: record.requestId, createdAt: new Date(record.createdAt),
        kind: 'ACCOUNT_DELETION', actorId: record.actorId, member: null, memberId: record.userId,
        detail: { status: record.status, reason: record.reason, lastErrorCode: record.lastErrorCode, completedAt: record.completedAt } }));
    }
    const rows = await Promise.all((actionLog?.rows() ?? []).map(async row => {
      const member = row.targetUserId ? await lookup(row.targetUserId) : null;
      if (row.targetUserId && member === null) return null;
      return { source, sourceId: row.id, createdAt: new Date(row.createdAt), kind: row.kind, actorId: row.actorId,
        member: row.targetUserId ? member ?? { id: row.targetUserId, email: '', displayName: null } : null, memberId: row.targetUserId,
        detail: plainObject(row.detail) } satisfies HistoryEntry;
    }));
    return rows.filter(row => row !== null);
  };
  return {
    read: async query => {
      const lists = await Promise.all(query.sources.map(async source => (await load(source))
        .filter(entry => (!query.logKinds || query.logKinds.includes(entry.kind)) &&
          (!query.actorId || entry.actorId === query.actorId) &&
          (!query.from || entry.createdAt >= query.from) && (!query.until || entry.createdAt < query.until) &&
          (!query.query || (source === 'DELETION' ? entry.memberId === query.query : memberMatches(entry.member, entry.memberId, query.query))) &&
          afterBound(entry, historyCursorBound(source, query.cursor)))
        .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime() || byIdDesc(a, b))
        .slice(0, query.take)));
      return mergeHistoryPage(lists);
    }
  };
};

// --- PostgreSQL -------------------------------------------------------------
const literal = (query: string) => query.replace(/[\\%_]/g, '\\$&');
const memberSearch = (query: string) => [{ email: { contains: literal(query), mode: 'insensitive' as const } },
  { displayName: { contains: literal(query), mode: 'insensitive' as const } }];
// Cursor and window conditions; the id comparison runs in the database.
const timeConditions = (query: HistoryQuery, source: HistorySource, idField: 'requestId' | 'id') => {
  const bound = historyCursorBound(source, query.cursor);
  const conditions: Record<string, unknown>[] = [];
  if (query.from || query.until) conditions.push({ createdAt: { ...(query.from ? { gte: query.from } : {}), ...(query.until ? { lt: query.until } : {}) } });
  if (bound) {
    conditions.push({ OR: [{ createdAt: { lt: bound.before } },
      ...(bound.sameTime === 'ALL' ? [{ createdAt: bound.before }]
        : bound.sameTime === 'NONE' ? [] : [{ createdAt: bound.before, [idField]: { lt: bound.sameTime.idBelow } }])] });
  }
  if (query.actorId) conditions.push({ actorId: query.actorId });
  return conditions;
};
const memberSelect = { select: { id: true, email: true, displayName: true } } as const;

const readTrials = async (tx: Prisma.TransactionClient, query: HistoryQuery): Promise<HistoryEntry[]> => {
  const conditions = timeConditions(query, 'TRIAL', 'requestId');
  if (query.query) conditions.push({ OR: [{ userId: query.query }, ...memberSearch(query.query).map(match => ({ user: match }))] });
  const rows = await tx.adminTrialAudit.findMany({ where: { AND: conditions as Prisma.AdminTrialAuditWhereInput[] },
    orderBy: [{ createdAt: 'desc' }, { requestId: 'desc' }], take: query.take,
    select: { requestId: true, actorId: true, userId: true, action: true, plan: true, days: true, reason: true, before: true, after: true,
      createdAt: true, user: memberSelect } });
  return rows.map(r => ({ source: 'TRIAL', sourceId: r.requestId, createdAt: r.createdAt, kind: `TRIAL_${r.action}`, actorId: r.actorId,
    member: { id: r.user.id, email: r.user.email, displayName: r.user.displayName ?? null }, memberId: r.userId,
    detail: { plan: r.plan, days: r.days, reason: r.reason, before: r.before ?? null, after: r.after } }));
};
const readDeletions = async (tx: Prisma.TransactionClient, query: HistoryQuery): Promise<HistoryEntry[]> => {
  const conditions = timeConditions(query, 'DELETION', 'requestId');
  // Deleted members have no User row, so search means the exact stored UID.
  if (query.query) conditions.push({ userId: query.query });
  const rows = await tx.adminAccountDeletion.findMany({ where: { AND: conditions as Prisma.AdminAccountDeletionWhereInput[] },
    orderBy: [{ createdAt: 'desc' }, { requestId: 'desc' }], take: query.take,
    select: { requestId: true, actorId: true, userId: true, reason: true, status: true, lastErrorCode: true, createdAt: true, completedAt: true } });
  return rows.map(r => ({ source: 'DELETION', sourceId: r.requestId, createdAt: r.createdAt, kind: 'ACCOUNT_DELETION', actorId: r.actorId,
    member: null, memberId: r.userId,
    detail: { status: r.status, reason: r.reason, lastErrorCode: r.lastErrorCode, completedAt: r.completedAt?.toISOString() ?? null } }));
};
const readLog = async (tx: Prisma.TransactionClient, query: HistoryQuery): Promise<HistoryEntry[]> => {
  const conditions = timeConditions(query, 'LOG', 'id');
  if (query.logKinds) conditions.push({ kind: { in: query.logKinds } });
  if (query.query) conditions.push({ OR: [{ targetUserId: query.query }, ...memberSearch(query.query).map(match => ({ target: { is: match } }))] });
  const rows = await tx.adminActionLog.findMany({ where: { AND: conditions as Prisma.AdminActionLogWhereInput[] },
    orderBy: [{ createdAt: 'desc' }, { id: 'desc' }], take: query.take,
    select: { id: true, actorId: true, kind: true, targetUserId: true, detail: true, createdAt: true, target: memberSelect } });
  return rows.map(r => ({ source: 'LOG', sourceId: r.id, createdAt: r.createdAt, kind: r.kind, actorId: r.actorId,
    member: r.target ? { id: r.target.id, email: r.target.email, displayName: r.target.displayName ?? null } : null,
    memberId: r.targetUserId, detail: plainObject(r.detail) }));
};
const readers: Record<HistorySource, (tx: Prisma.TransactionClient, query: HistoryQuery) => Promise<HistoryEntry[]>> =
  { TRIAL: readTrials, DELETION: readDeletions, LOG: readLog };

export const createPrismaAdminHistoryReader = (prisma: PrismaClient): AdminHistoryReader => ({
  read: (query, asOf) => readSnapshot(prisma, () => asOf, async tx =>
    mergeHistoryPage(await Promise.all(query.sources.map(source => readers[source](tx, query)))))
});
