import { randomUUID } from 'node:crypto';
import { PrismaClient, type Prisma } from '@prisma/client';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { createPrismaAdminHistoryReader } from './adminHistoryStore.js';
import { historySourceRank, readHistoryRequest, type HistoryEntry, type HistorySource } from './adminHistory.js';

// This suite owns synthetic fixtures only. Never accept an app/staging database.
const databaseUrl = process.env.ADMIN_TEST_DATABASE_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.protocol !== 'postgresql:' || url.hostname !== '127.0.0.1' ||
      url.port !== '55439' || url.pathname !== '/postdee_admin_fixture') {
    throw new Error('Admin history tests require the dedicated loopback fixture database on port 55439');
  }
}

// The fixture database is shared with other admin suites. Every row here is
// made by this run's own actor id, and every read is scoped with actor = ME
// for that actor, so rows of other suites never appear.
describe.skipIf(!databaseUrl).sequential('admin unified history on isolated PostgreSQL', () => {
  const prisma = new PrismaClient({ datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55439/postdee_admin_fixture' } } });
  const prefix = `admin-history-${randomUUID()}`;
  const actor = `${prefix}-actor`; const other = `${prefix}-other`;
  const users: string[] = []; const deletionIds: string[] = [];
  const reader = createPrismaAdminHistoryReader(prisma);
  const asOf = new Date('2026-12-03T12:00:00.000Z');
  const shared = new Date('2026-12-02T10:00:00.000Z');
  const ms = (offset: number) => new Date(shared.getTime() + offset);
  const user = async (label: string, displayName: string | null = label) => {
    const id = `${prefix}-${label}`; users.push(id);
    await prisma.user.create({ data: { id, firebaseUid: id, email: `${label}-${prefix}@example.test`, displayName } });
    return id;
  };
  const trial = (requestId: string, userId: string, createdAt: Date, by = actor) => prisma.adminTrialAudit.create({ data: { requestId, actorId: by,
    userId, action: 'GRANT', plan: 'PRO', days: 7, reason: 'fixture trial', intentHash: 'h', before: Prisma_DbNull,
    after: { userId, plan: 'PRO', startsAt: createdAt.toISOString(), expiresAt: createdAt.toISOString(), revokedAt: null, version: 1 }, createdAt } });
  const deletion = (requestId: string, userId: string, createdAt: Date, by = actor) => {
    deletionIds.push(requestId);
    return prisma.adminAccountDeletion.create({ data: { requestId, actorId: by, userId, reason: 'fixture deletion', intentHash: 'h',
      status: 'COMPLETED', createdAt, completedAt: createdAt } });
  };
  const log = (id: string, kind: string, createdAt: Date, targetUserId: string | null = null, by = actor, detail: Prisma.InputJsonValue = { fixture: true }) =>
    prisma.adminActionLog.create({ data: { id, actorId: by, kind, targetUserId, detail, createdAt } });
  const read = (body: Record<string, unknown> = {}, as = actor) => reader.read(readHistoryRequest({ actor: 'ME', ...body }, as).query, asOf);
  const walk = async (body: Record<string, unknown> = {}) => {
    const seen: HistoryEntry[] = []; const sizes: number[] = []; let cursor: string | undefined;
    for (let guard = 0; guard < 20; guard++) {
      const page = await read({ ...body, ...(cursor ? { cursor } : {}) });
      seen.push(...page.rows); sizes.push(page.rows.length);
      if (!page.nextCursor) return { seen, sizes };
      cursor = page.nextCursor;
    }
    throw new Error('paging did not end');
  };
  // Ids that mix case and punctuation, so the database collation decides their order.
  const idFor = (source: string, n: number) => `${prefix}-${source}-${['Ab', 'aB', 'a-b', 'a_b', 'AB'][n % 5]}${String((n * 7) % 30).padStart(2, '0')}`;
  let mali = ''; let narin = '';
  const sourceIds: Record<HistorySource, string[]> = { TRIAL: [], DELETION: [], LOG: [] };

  beforeAll(async () => {
    mali = await user('mali', 'Mali 100%'); narin = await user('narin', null);
    // 30 rows per source at one shared time, plus one row 1 ms after and one 1 ms before.
    for (let n = 0; n < 30; n++) {
      sourceIds.TRIAL.push(idFor('trial', n)); await trial(idFor('trial', n), n % 2 ? mali : narin, shared);
      sourceIds.DELETION.push(idFor('deletion', n)); await deletion(idFor('deletion', n), `${prefix}-gone-${n}`, shared);
      sourceIds.LOG.push(idFor('log', n)); await log(idFor('log', n), n % 3 ? 'MEMBER_NOTE_ADD' : 'SUPPORT_BOT_SWITCH', shared, n % 3 ? mali : null);
    }
    await trial(`${prefix}-trial-later`, mali, ms(1)); await deletion(`${prefix}-deletion-later`, `${prefix}-gone-later`, ms(1));
    await log(`${prefix}-log-later`, 'STORE_PAGE_UNPUBLISH', ms(1), narin, actor, { slug: 'narin-shop', reason: 'reported' });
    await trial(`${prefix}-trial-earlier`, narin, ms(-1)); await deletion(`${prefix}-deletion-earlier`, `${prefix}-gone-earlier`, ms(-1));
    await log(`${prefix}-log-earlier`, 'INCIDENT_CREATE', ms(-1));
    // Other days, for the day filter, and one row by another actor.
    await log(`${prefix}-log-dec-01`, 'COST_SETTINGS_SAVE', new Date('2026-12-01T23:59:59.999Z'), null, actor, { version: 4 });
    await log(`${prefix}-log-dec-03`, 'MEMBER_EXPORT', new Date('2026-12-03T00:00:00.000Z'), null, actor, { rows: 3, filters: {} });
    await log(`${prefix}-log-other`, 'SOMETHING_NEW', ms(0), mali, other);
  });
  afterAll(async () => {
    try {
      if (users.length) await prisma.user.deleteMany({ where: { id: { in: users } } });
      await prisma.adminActionLog.deleteMany({ where: { actorId: { startsWith: prefix } } });
      if (deletionIds.length) await prisma.adminAccountDeletion.deleteMany({ where: { requestId: { in: deletionIds } } });
    } finally { await prisma.$disconnect(); }
  });

  it('pages across the three sources with rows sharing one time, each row once and in database order', async () => {
    // The database's own id order per source at the shared time.
    const dbOrder: Record<HistorySource, string[]> = {
      TRIAL: (await prisma.adminTrialAudit.findMany({ where: { requestId: { in: sourceIds.TRIAL } }, orderBy: { requestId: 'desc' },
        select: { requestId: true } })).map(r => r.requestId),
      DELETION: (await prisma.adminAccountDeletion.findMany({ where: { requestId: { in: sourceIds.DELETION } }, orderBy: { requestId: 'desc' },
        select: { requestId: true } })).map(r => r.requestId),
      LOG: (await prisma.adminActionLog.findMany({ where: { id: { in: sourceIds.LOG } }, orderBy: { id: 'desc' }, select: { id: true } })).map(r => r.id) };
    const { seen, sizes } = await walk({ from: '2026-12-02', through: '2026-12-02' });
    expect(sizes).toEqual([50, 46]);
    const keys = seen.map(e => `${e.source}:${e.sourceId}`);
    expect(keys).toEqual([`TRIAL:${prefix}-trial-later`, `DELETION:${prefix}-deletion-later`, `LOG:${prefix}-log-later`,
      ...dbOrder.TRIAL.map(id => `TRIAL:${id}`), ...dbOrder.DELETION.map(id => `DELETION:${id}`), ...dbOrder.LOG.map(id => `LOG:${id}`),
      `TRIAL:${prefix}-trial-earlier`, `DELETION:${prefix}-deletion-earlier`, `LOG:${prefix}-log-earlier`]);
    expect(new Set(keys).size).toBe(96);
    // The first page ends in the middle of the DELETION rows at the shared time.
    expect([seen[49].source, seen[49].createdAt.toISOString(), seen[50].source]).toEqual(['DELETION', shared.toISOString(), 'DELETION']);
    // Ranks never go backwards within one time.
    for (let i = 1; i < seen.length; i++) {
      if (seen[i].createdAt.getTime() === seen[i - 1].createdAt.getTime()) {
        expect(historySourceRank[seen[i].source]).toBeGreaterThanOrEqual(historySourceRank[seen[i - 1].source]);
      }
    }
  });

  it('returns each source with its member, member id and detail', async () => {
    const top = (await read({ from: '2026-12-02', through: '2026-12-02' })).rows.slice(0, 3);
    expect(top[0]).toMatchObject({ source: 'TRIAL', kind: 'TRIAL_GRANT', actorId: actor, memberId: mali,
      member: { id: mali, email: `mali-${prefix}@example.test`, displayName: 'Mali 100%' },
      detail: { plan: 'PRO', days: 7, reason: 'fixture trial', before: null, after: { userId: mali, version: 1 } } });
    expect(top[1]).toMatchObject({ source: 'DELETION', kind: 'ACCOUNT_DELETION', member: null, memberId: `${prefix}-gone-later`,
      detail: { status: 'COMPLETED', reason: 'fixture deletion', lastErrorCode: null, completedAt: ms(1).toISOString() } });
    expect(top[2]).toMatchObject({ source: 'LOG', kind: 'STORE_PAGE_UNPUBLISH', memberId: narin,
      member: { id: narin, displayName: null }, detail: { slug: 'narin-shop', reason: 'reported' } });
  });

  it('filters by category, member, day and caller', async () => {
    const kinds = async (body: Record<string, unknown>, as = actor) => (await walk({ ...body })).seen.length === 0 && as === actor
      ? [] : (await reader.read(readHistoryRequest({ actor: 'ME', ...body }, as).query, asOf)).rows.map(r => r.kind);
    const count = async (body: Record<string, unknown>) => (await walk(body)).seen.length;
    expect(await count({ category: 'TRIAL' })).toBe(32);
    expect(await count({ category: 'ACCOUNT_DELETION' })).toBe(32);
    expect(await count({ category: 'NOTE' })).toBe(20);
    expect(await count({ category: 'SETTINGS' })).toBe(11);
    expect(await kinds({ category: 'STORE_PAGE' })).toEqual(['STORE_PAGE_UNPUBLISH']);
    expect(await kinds({ category: 'NOTICE' })).toEqual(['INCIDENT_CREATE']);
    expect(await kinds({ category: 'EXPORT' })).toEqual(['MEMBER_EXPORT']);
    // Member search: email or display name, case-insensitive and literal, or the exact id.
    expect(await count({ query: 'MALI-' })).toBe(15 + 1 + 20);
    expect(await count({ query: '100%' })).toBe(36);
    expect(await count({ query: '1_0' })).toBe(0);
    expect(await count({ query: narin })).toBe(15 + 1 + 1);
    expect(await kinds({ query: `${prefix}-gone-later` })).toEqual(['ACCOUNT_DELETION']);
    expect(await count({ query: 'gone-later' })).toBe(0);
    // Days are whole UTC days, through inclusive.
    expect(await kinds({ from: '2026-12-03' })).toEqual(['MEMBER_EXPORT']);
    expect(await kinds({ through: '2026-12-01' })).toEqual(['COST_SETTINGS_SAVE']);
    expect(await count({})).toBe(98);
    // actor = ME: the other actor's row is only theirs.
    expect((await reader.read(readHistoryRequest({ actor: 'ME' }, other).query, asOf)).rows.map(r => [r.kind, r.memberId]))
      .toEqual([['SOMETHING_NEW', mali]]);
  });

  it('reads all three sources in one read-only snapshot', async () => {
    const seen: string[] = [];
    const probe = new Proxy(prisma, { get(target, property) {
      if (property === '$transaction') {
        return (operation: (tx: Prisma.TransactionClient) => Promise<unknown>, options?: Parameters<PrismaClient['$transaction']>[1]) =>
          target.$transaction(async tx => {
            const result = await operation(tx);
            seen.push((await tx.$queryRaw<{ mode: string }[]>`SELECT current_setting('transaction_read_only') AS mode`)[0].mode);
            return result;
          }, options);
      }
      const value = Reflect.get(target, property, target);
      return typeof value === 'function' ? value.bind(target) : value;
    } }) as PrismaClient;
    const page = await createPrismaAdminHistoryReader(probe).read(readHistoryRequest({ actor: 'ME' }, actor).query, asOf);
    expect(page.rows).toHaveLength(50);
    expect(seen).toEqual(['on']);
  });

  it('drops a deleted member\'s trial and log rows with the account but keeps the deletion record', async () => {
    const leaving = await user('leaving');
    await trial(`${prefix}-trial-leaving`, leaving, ms(5));
    await log(`${prefix}-log-leaving`, 'MEMBER_NOTE_ADD', ms(5), leaving);
    await deletion(`${prefix}-deletion-leaving`, leaving, ms(6));
    expect((await read({ query: leaving })).rows.map(r => r.source)).toEqual(['DELETION', 'TRIAL', 'LOG']);
    await prisma.user.delete({ where: { id: leaving } });
    expect((await read({ query: leaving })).rows.map(r => r.source)).toEqual(['DELETION']);
  });
});
const Prisma_DbNull = undefined;
