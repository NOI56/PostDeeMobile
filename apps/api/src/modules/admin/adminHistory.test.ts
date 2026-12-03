import { describe, expect, it } from 'vitest';
import { encodeHistoryCursor, historyCursorBound, historyKindCategory, historySourceRank, mergeHistoryPage, readHistoryCursor,
  readHistoryRequest, type HistoryEntry, type HistoryQuery, type HistorySource } from './adminHistory.js';
import { createMemoryAdminHistoryReader } from './adminHistoryStore.js';
import { AdminError, type TrialAudit } from './trialAccess.js';
import type { AdminAccountDeletion } from './adminAccountDeletion.js';
import type { AdminActionLogRow } from './adminActionLog.js';

const code = (run: () => unknown) => {
  try { run(); } catch (error) { return error instanceof AdminError ? `${error.status} ${error.code}` : 'other'; }
  return 'ok';
};
const cursorOf = (value: unknown) => Buffer.from(JSON.stringify(value)).toString('base64url');

describe('history kinds and categories', () => {
  it('maps every kind to its category and unknown log kinds to OTHER', () => {
    expect(Object.fromEntries(['TRIAL_GRANT', 'TRIAL_EXTEND', 'TRIAL_REVOKE', 'ACCOUNT_DELETION', 'STORE_PAGE_UNPUBLISH', 'INCIDENT_CREATE',
      'INCIDENT_UPDATE', 'INCIDENT_RESOLVE', 'COST_SETTINGS_SAVE', 'SUPPORT_BOT_SWITCH', 'MEMBER_NOTE_ADD', 'MEMBER_NOTE_DELETE',
      'MEMBER_EXPORT', 'CAPACITY_SETTINGS_SAVE', 'SOMETHING_NEW'].map(kind => [kind, historyKindCategory(kind)]))).toEqual({
      TRIAL_GRANT: 'TRIAL', TRIAL_EXTEND: 'TRIAL', TRIAL_REVOKE: 'TRIAL', ACCOUNT_DELETION: 'ACCOUNT_DELETION',
      STORE_PAGE_UNPUBLISH: 'STORE_PAGE', INCIDENT_CREATE: 'NOTICE', INCIDENT_UPDATE: 'NOTICE', INCIDENT_RESOLVE: 'NOTICE',
      COST_SETTINGS_SAVE: 'SETTINGS', SUPPORT_BOT_SWITCH: 'SETTINGS', MEMBER_NOTE_ADD: 'NOTE', MEMBER_NOTE_DELETE: 'NOTE',
      MEMBER_EXPORT: 'EXPORT', CAPACITY_SETTINGS_SAVE: 'SETTINGS', SOMETHING_NEW: 'OTHER' });
  });
});

describe('history request', () => {
  it('reads every source with no filters and treats empty strings as not set', () => {
    for (const body of [undefined, {}, { category: '', actor: '', query: '  ', from: '', through: '', cursor: '' }]) {
      expect(readHistoryRequest(body, 'me')).toEqual({ filters: {}, query: { sources: ['TRIAL', 'DELETION', 'LOG'], take: 51 } });
    }
  });
  it('turns filters into one query', () => {
    expect(readHistoryRequest({ category: 'NOTICE', actor: 'ME', query: ' mali ', from: '2026-12-01', through: '2026-12-02' }, 'me')).toEqual({
      filters: { category: 'NOTICE', actor: 'ME', query: 'mali', from: '2026-12-01', through: '2026-12-02' },
      query: { sources: ['LOG'], logKinds: ['INCIDENT_CREATE', 'INCIDENT_UPDATE', 'INCIDENT_RESOLVE'], actorId: 'me', query: 'mali',
        from: new Date('2026-12-01T00:00:00.000Z'), until: new Date('2026-12-03T00:00:00.000Z'), take: 51 } });
    expect(readHistoryRequest({ category: 'TRIAL' }, 'me').query.sources).toEqual(['TRIAL']);
    expect(readHistoryRequest({ category: 'ACCOUNT_DELETION' }, 'me').query.sources).toEqual(['DELETION']);
    expect(readHistoryRequest({ category: 'SETTINGS' }, 'me').query.logKinds).toEqual(['COST_SETTINGS_SAVE', 'SUPPORT_BOT_SWITCH', 'CAPACITY_SETTINGS_SAVE']);
    expect(readHistoryRequest({ category: 'NOTE' }, 'me').query.logKinds).toEqual(['MEMBER_NOTE_ADD', 'MEMBER_NOTE_DELETE']);
    expect(readHistoryRequest({ category: 'EXPORT' }, 'me').query.logKinds).toEqual(['MEMBER_EXPORT']);
    expect(readHistoryRequest({ category: 'STORE_PAGE' }, 'me').query.logKinds).toEqual(['STORE_PAGE_UNPUBLISH']);
    // The same day as from and through is one whole day.
    expect(readHistoryRequest({ from: '2026-12-01', through: '2026-12-01' }, 'me').query.until).toEqual(new Date('2026-12-02T00:00:00.000Z'));
  });
  it('rejects unknown keys, wrong types and values, bad days and bad cursors', () => {
    for (const body of [[], 'x', { extra: 1 }, { category: 'OTHER' }, { category: 'trial' }, { category: 1 }, { actor: 'YOU' }, { actor: true },
      { query: 'x'.repeat(121) }, { query: 3 }, { from: '2026-02-30' }, { from: '2026/12/01' }, { through: '20261201' },
      { from: '2026-12-02', through: '2026-12-01' }, { cursor: 7 }, { cursor: 'x'.repeat(301) }, { cursor: 'not-a-cursor' },
      { cursor: cursorOf(['2026-12-01T00:00:00.000Z', 3, 'id']) }, { cursor: cursorOf(['2026-12-01T00:00:00.000Z', 1.5, 'id']) },
      { cursor: cursorOf(['2026-12-01', 0, 'id']) }, { cursor: cursorOf(['2026-12-01T00:00:00.000Z', 0, '']) },
      { cursor: cursorOf(['2026-12-01T00:00:00.000Z', 0, 'x'.repeat(201)]) }, { cursor: cursorOf(['2026-12-01T00:00:00.000Z', 0]) },
      { cursor: cursorOf({ time: 1 }) }]) {
      expect(code(() => readHistoryRequest(body, 'me')), JSON.stringify(body)).toBe('400 ADMIN_FILTER_INVALID');
    }
  });
  it('round-trips a cursor and says which rows of each source come after it', () => {
    const entry = { createdAt: new Date('2026-12-01T05:00:00.000Z'), source: 'DELETION' as const, sourceId: 'req-1' };
    const cursor = readHistoryCursor(encodeHistoryCursor(entry));
    expect(cursor).toEqual({ time: entry.createdAt, rank: 1, id: 'req-1' });
    expect(historyCursorBound('TRIAL', cursor)).toEqual({ before: entry.createdAt, sameTime: 'NONE' });
    expect(historyCursorBound('DELETION', cursor)).toEqual({ before: entry.createdAt, sameTime: { idBelow: 'req-1' } });
    expect(historyCursorBound('LOG', cursor)).toEqual({ before: entry.createdAt, sameTime: 'ALL' });
    expect(historyCursorBound('LOG', undefined)).toBeUndefined();
  });
});

// A fake database whose text collation is NOT JavaScript's string order
// (it compares the reversed id), so a merge that compared ids in JavaScript
// would put rows in the wrong order or skip and repeat them across pages.
const collate = (a: string, b: string) => {
  const ra = [...a].reverse().join(''); const rb = [...b].reverse().join('');
  return ra < rb ? -1 : ra > rb ? 1 : 0;
};
const entry = (source: HistorySource, sourceId: string, iso: string): HistoryEntry => ({ source, sourceId, createdAt: new Date(iso),
  kind: source === 'TRIAL' ? 'TRIAL_GRANT' : source === 'DELETION' ? 'ACCOUNT_DELETION' : 'MEMBER_NOTE_ADD', actorId: 'owner',
  member: null, memberId: null, detail: {} });
const fakeDatabaseRead = (rows: HistoryEntry[], query: HistoryQuery) => mergeHistoryPage(query.sources.map(source => {
  const bound = historyCursorBound(source, query.cursor);
  return rows.filter(r => r.source === source).filter(r => {
    if (!bound) return true;
    if (r.createdAt.getTime() !== bound.before.getTime()) return r.createdAt < bound.before;
    return bound.sameTime === 'ALL' ? true : bound.sameTime === 'NONE' ? false : collate(r.sourceId, bound.sameTime.idBelow) < 0;
  }).sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime() || collate(b.sourceId, a.sourceId)).slice(0, query.take);
}));
const walk = async (read: (query: HistoryQuery) => Promise<{ rows: HistoryEntry[]; nextCursor?: string }> | { rows: HistoryEntry[]; nextCursor?: string }) => {
  const seen: HistoryEntry[] = []; const pageSizes: number[] = [];
  let cursor: string | undefined;
  for (let guard = 0; guard < 20; guard++) {
    const page = await read(readHistoryRequest(cursor ? { cursor } : {}, 'owner').query);
    seen.push(...page.rows); pageSizes.push(page.rows.length);
    if (!page.nextCursor) return { seen, pageSizes };
    cursor = page.nextCursor;
  }
  throw new Error('paging did not end');
};
// 37 rows per source share one time, so page 1 ends in the middle of the
// DELETION rows at that time and page 2 in the middle of the LOG rows; a few
// rows before and after make the edges of that time visible.
const shared = '2026-12-02T10:00:00.000Z';
const fixtureRows = () => {
  const rows: HistoryEntry[] = [];
  for (const source of ['TRIAL', 'DELETION', 'LOG'] as const) {
    for (let n = 0; n < 37; n++) rows.push(entry(source, `${source.toLowerCase()}-${String(n * 7 % 37).padStart(2, '0')}${'abc'[n % 3]}`, shared));
    rows.push(entry(source, `${source.toLowerCase()}-later`, '2026-12-02T10:00:00.001Z'));
    rows.push(entry(source, `${source.toLowerCase()}-earlier`, '2026-12-02T09:59:59.999Z'));
  }
  return rows;
};
const expectedOrder = (rows: HistoryEntry[], idOrder: (a: string, b: string) => number) => [...rows].sort((a, b) =>
  b.createdAt.getTime() - a.createdAt.getTime() || historySourceRank[a.source] - historySourceRank[b.source] || idOrder(b.sourceId, a.sourceId));
const key = (e: HistoryEntry) => `${e.source}:${e.sourceId}`;

describe('history paging across sources', () => {
  it('walks every page in order with each row exactly once, using the database id order', async () => {
    const rows = fixtureRows();
    const { seen, pageSizes } = await walk(query => fakeDatabaseRead(rows, query));
    expect(pageSizes).toEqual([50, 50, 17]);
    expect(seen.map(key)).toEqual(expectedOrder(rows, collate).map(key));
    expect(new Set(seen.map(key)).size).toBe(rows.length);
    // The first page boundary falls inside the shared time.
    expect(seen[49].createdAt.toISOString()).toBe(shared);
    expect(seen[50].createdAt.toISOString()).toBe(shared);
  });
  it('merges by time and source rank only, keeping each source order', () => {
    const t = '2026-12-02T10:00:00.000Z';
    // Each list is in its database order; z before a would be wrong in JavaScript order.
    const page = mergeHistoryPage([[entry('LOG', 'z', t), entry('LOG', 'a', t)], [entry('TRIAL', 'y', t), entry('TRIAL', 'b', t)],
      [entry('DELETION', 'q', '2026-12-02T10:00:00.001Z')]], 3);
    expect(page.rows.map(key)).toEqual(['DELETION:q', 'TRIAL:y', 'TRIAL:b']);
    expect(readHistoryCursor(page.nextCursor!)).toEqual({ time: new Date(t), rank: 0, id: 'b' });
    expect(mergeHistoryPage([[entry('LOG', 'a', t)]], 1).nextCursor).toBeUndefined();
  });
  it('walks the memory reader the same way', async () => {
    const rows = fixtureRows();
    const trials = rows.filter(r => r.source === 'TRIAL').map(r => ({ requestId: r.sourceId, actorId: 'owner', userId: 'member',
      action: 'GRANT', plan: 'PRO', days: 7, reason: 'fixture', expectedVersion: 0, intentHash: 'h', before: null,
      after: { userId: 'member', plan: 'PRO', startsAt: shared, expiresAt: shared, revokedAt: null, version: 1 },
      createdAt: r.createdAt.toISOString() }) as TrialAudit);
    const deletions = rows.filter(r => r.source === 'DELETION').map(r => ({ requestId: r.sourceId, actorId: 'owner', userId: 'gone',
      reason: 'fixture', intentHash: 'h', status: 'COMPLETED', lastErrorCode: null, createdAt: r.createdAt.toISOString(),
      completedAt: r.createdAt.toISOString() }) as AdminAccountDeletion);
    const logRows: AdminActionLogRow[] = rows.filter(r => r.source === 'LOG').map(r => ({ id: r.sourceId, actorId: 'owner',
      kind: 'MEMBER_NOTE_ADD', targetUserId: null, detail: {}, createdAt: r.createdAt.toISOString() }));
    const reader = createMemoryAdminHistoryReader({ trials: { history: async () => trials }, accountDeletions: { history: async () => deletions },
      actionLog: { rows: () => logRows } });
    const { seen, pageSizes } = await walk(query => reader.read(query, new Date()));
    expect(pageSizes).toEqual([50, 50, 17]);
    expect(seen.map(key)).toEqual(expectedOrder(rows, (a, b) => a < b ? -1 : a > b ? 1 : 0).map(key));
  });
});
