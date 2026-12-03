// The unified admin action history: trial changes (AdminTrialAudit), operator
// account deletions (AdminAccountDeletion) and the action log (AdminActionLog)
// merged newest first. This file holds the request rules, the kind→category
// map, the cursor and the cross-source merge; adminHistoryStore.ts reads the
// three sources.
//
// Paging rule: rows are ordered by time desc, then source rank asc, then the
// source's own id desc as the database orders it. Ids are never compared in
// JavaScript, because the database collation decides their order: each source
// returns its rows already ordered and filtered after the cursor, and the merge
// is a stable sort on (time desc, rank asc) only.
import { adminActionKinds } from './adminActionLog.js';
import { AdminError } from './trialAccess.js';

export const historyCategories = ['TRIAL', 'ACCOUNT_DELETION', 'STORE_PAGE', 'NOTICE', 'SETTINGS', 'NOTE', 'EXPORT'] as const;
export type HistoryCategory = typeof historyCategories[number];
export const historySources = ['TRIAL', 'DELETION', 'LOG'] as const;
export type HistorySource = typeof historySources[number];
export const historySourceRank: Record<HistorySource, number> = { TRIAL: 0, DELETION: 1, LOG: 2 };
export const historyPageSize = 50;

const logCategoryKinds: Record<Exclude<HistoryCategory, 'TRIAL' | 'ACCOUNT_DELETION'>, string[]> = {
  STORE_PAGE: ['STORE_PAGE_UNPUBLISH'], NOTICE: ['INCIDENT_CREATE', 'INCIDENT_UPDATE', 'INCIDENT_RESOLVE'],
  SETTINGS: ['COST_SETTINGS_SAVE', 'SUPPORT_BOT_SWITCH', 'CAPACITY_SETTINGS_SAVE'], NOTE: ['MEMBER_NOTE_ADD', 'MEMBER_NOTE_DELETE'], EXPORT: ['MEMBER_EXPORT']
};
export const historyKindCategory = (kind: string): HistoryCategory | 'OTHER' => {
  if (['TRIAL_GRANT', 'TRIAL_EXTEND', 'TRIAL_REVOKE'].includes(kind)) return 'TRIAL';
  if (kind === 'ACCOUNT_DELETION') return 'ACCOUNT_DELETION';
  if (!(adminActionKinds as readonly string[]).includes(kind)) return 'OTHER';
  return (Object.keys(logCategoryKinds) as (keyof typeof logCategoryKinds)[]).find(category => logCategoryKinds[category].includes(kind)) ?? 'OTHER';
};

export type HistoryCursor = { time: Date; rank: number; id: string };
export type HistoryMember = { id: string; email: string; displayName: string | null };
export type HistoryEntry = { source: HistorySource; sourceId: string; createdAt: Date; kind: string; actorId: string;
  member: HistoryMember | null; memberId: string | null; detail: Record<string, unknown> };
/** What one source must return: rows matching the filters strictly after the cursor, ordered, at most `take`. */
export type HistoryQuery = { sources: HistorySource[]; logKinds?: string[]; actorId?: string; query?: string;
  from?: Date; until?: Date; cursor?: HistoryCursor; take: number };
export type HistoryFilters = { category?: HistoryCategory; actor?: 'ME'; query?: string; from?: string; through?: string };

const invalid = () => new AdminError('ADMIN_FILTER_INVALID', 400);
export const encodeHistoryCursor = (entry: Pick<HistoryEntry, 'createdAt' | 'source' | 'sourceId'>) =>
  Buffer.from(JSON.stringify([entry.createdAt.toISOString(), historySourceRank[entry.source], entry.sourceId])).toString('base64url');
export const readHistoryCursor = (cursor: string): HistoryCursor => {
  try {
    const parsed = JSON.parse(Buffer.from(cursor, 'base64url').toString('utf8')) as unknown;
    if (!Array.isArray(parsed) || parsed.length !== 3) throw new Error();
    const [time, rank, id] = parsed as unknown[];
    if (typeof time !== 'string' || new Date(time).toISOString() !== time || !Number.isInteger(rank) ||
        !Object.values(historySourceRank).includes(rank as number) || typeof id !== 'string' || !id || id.length > 200) throw new Error();
    return { time: new Date(time), rank: rank as number, id };
  } catch { throw invalid(); }
};
/**
 * Which rows of a source come after the cursor: every row before the cursor
 * time, plus at the cursor time all rows of a later source, or for the
 * cursor's own source the rows whose id the database orders below the cursor id.
 */
export type HistoryCursorBound = { before: Date; sameTime: 'ALL' | 'NONE' | { idBelow: string } };
export const historyCursorBound = (source: HistorySource, cursor: HistoryCursor | undefined): HistoryCursorBound | undefined => {
  if (!cursor) return undefined;
  const rank = historySourceRank[source];
  return { before: cursor.time, sameTime: rank > cursor.rank ? 'ALL' : rank < cursor.rank ? 'NONE' : { idBelow: cursor.id } };
};

/**
 * Merges the per-source lists (each one source, in its database order) into
 * one page. Array sort is stable, so a stable sort on (time desc, rank asc)
 * keeps each source's own id order for rows that share a time.
 */
export const mergeHistoryPage = (lists: HistoryEntry[][], pageSize = historyPageSize): { rows: HistoryEntry[]; nextCursor?: string } => {
  const merged = lists.flat()
    .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime() || historySourceRank[a.source] - historySourceRank[b.source]);
  const rows = merged.slice(0, pageSize);
  return { rows, ...(merged.length > pageSize ? { nextCursor: encodeHistoryCursor(rows[pageSize - 1]) } : {}) };
};

const isPlainBody = (value: unknown): value is Record<string, unknown> =>
  !!value && typeof value === 'object' && !Array.isArray(value);
const filterKeys = ['category', 'actor', 'query', 'from', 'through', 'cursor'];
const readDay = (value: unknown) => {
  if (value === undefined || value === '') return undefined;
  if (typeof value !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(value) || !Number.isFinite(Date.parse(value))) throw invalid();
  const parsed = new Date(`${value}T00:00:00.000Z`);
  if (parsed.toISOString().slice(0, 10) !== value) throw invalid();
  return { day: value, start: parsed };
};
/** Validates a /history/list body. An empty string means "not set". */
export const readHistoryRequest = (body: unknown, callerId: string): { filters: HistoryFilters; query: HistoryQuery } => {
  const b = body ?? {};
  if (!isPlainBody(b) || Object.keys(b).some(key => !filterKeys.includes(key))) throw invalid();
  const filters: HistoryFilters = {};
  if (b.category !== undefined && b.category !== '') {
    if (!historyCategories.includes(b.category as HistoryCategory)) throw invalid();
    filters.category = b.category as HistoryCategory;
  }
  if (b.actor !== undefined && b.actor !== '') {
    if (b.actor !== 'ME') throw invalid();
    filters.actor = 'ME';
  }
  if (b.query !== undefined) {
    if (typeof b.query !== 'string' || b.query.length > 120) throw invalid();
    if (b.query.trim()) filters.query = b.query.trim();
  }
  const from = readDay(b.from); const through = readDay(b.through);
  const until = through ? new Date(through.start.getTime() + 86400000) : undefined;
  if (from && until && from.start >= until) throw invalid();
  if (from) filters.from = from.day;
  if (through) filters.through = through.day;
  if (b.cursor !== undefined && (typeof b.cursor !== 'string' || b.cursor.length > 300)) throw invalid();
  const cursor = typeof b.cursor === 'string' && b.cursor ? readHistoryCursor(b.cursor) : undefined;
  const category = filters.category;
  const sources: HistorySource[] = !category ? [...historySources] : category === 'TRIAL' ? ['TRIAL']
    : category === 'ACCOUNT_DELETION' ? ['DELETION'] : ['LOG'];
  const logKinds = category && category !== 'TRIAL' && category !== 'ACCOUNT_DELETION' ? [...logCategoryKinds[category]] : undefined;
  return { filters, query: { sources, ...(logKinds ? { logKinds } : {}), ...(filters.actor ? { actorId: callerId } : {}),
    ...(filters.query ? { query: filters.query } : {}), ...(from ? { from: from.start } : {}), ...(until ? { until } : {}),
    ...(cursor ? { cursor } : {}), take: historyPageSize + 1 } };
};
