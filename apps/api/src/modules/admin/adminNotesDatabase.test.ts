import { randomUUID } from 'node:crypto';
import { PrismaClient, type Prisma } from '@prisma/client';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { createPrismaAdminNotesStore } from './adminNotesStore.js';
import { createPrismaAdminActionLog } from './adminActionLog.js';
import { AdminError } from './trialAccess.js';

// This suite owns synthetic fixtures only. Never accept an app/staging database.
const databaseUrl = process.env.ADMIN_TEST_DATABASE_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.protocol !== 'postgresql:' || url.hostname !== '127.0.0.1' ||
      url.port !== '55439' || url.pathname !== '/postdee_admin_fixture') {
    throw new Error('Admin notes tests require the dedicated loopback fixture database on port 55439');
  }
}

const code = async (run: () => Promise<unknown>) => {
  try { await run(); } catch (error) { return error instanceof AdminError ? `${error.status} ${error.code}` : `other: ${String(error)}`; }
  return 'ok';
};

// The fixture database is shared with other admin suites: every row here
// carries this run's random prefix (member ids, actor ids) and every read is
// scoped by member id or by that prefix.
describe.skipIf(!databaseUrl).sequential('admin member notes on isolated PostgreSQL', () => {
  const prisma = new PrismaClient({ datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55439/postdee_admin_fixture' } } });
  const prefix = `admin-notes-${randomUUID()}`;
  const owner = `${prefix}-owner`; const viewer = `${prefix}-viewer`;
  const users: string[] = [];
  let tick = Date.parse('2026-12-03T08:00:00.000Z');
  const now = () => new Date(tick += 1);
  const store = createPrismaAdminNotesStore(prisma, now);
  const user = async (label: string) => {
    const id = `${prefix}-${label}`; users.push(id);
    await prisma.user.create({ data: { id, firebaseUid: id, email: `${id}@example.test`, displayName: label } });
    return id;
  };
  const logRows = (where: Prisma.AdminActionLogWhereInput = {}) => prisma.adminActionLog.findMany({
    where: { actorId: { startsWith: prefix }, ...where }, orderBy: [{ createdAt: 'asc' }, { id: 'asc' }] });
  // A client whose transactions fail at the action log write, to prove the note change rolls back with it.
  const failingLog = new Proxy(prisma, { get(target, property) {
    if (property === '$transaction') {
      return (operation: (tx: Prisma.TransactionClient) => Promise<unknown>, options?: Parameters<PrismaClient['$transaction']>[1]) =>
        target.$transaction(tx => operation(new Proxy(tx, { get(inner, key) {
          if (key === 'adminActionLog') return { createMany: async () => { throw new Error('log write failed'); } };
          const value = Reflect.get(inner, key, inner);
          return typeof value === 'function' ? value.bind(inner) : value;
        } })), options);
    }
    const value = Reflect.get(target, property, target);
    return typeof value === 'function' ? value.bind(target) : value;
  } }) as PrismaClient;
  let mali = ''; let narin = '';
  beforeAll(async () => { mali = await user('mali'); narin = await user('narin'); });
  afterAll(async () => {
    try {
      if (users.length) await prisma.user.deleteMany({ where: { id: { in: users } } });
      await prisma.adminActionLog.deleteMany({ where: { actorId: { startsWith: prefix } } });
    } finally { await prisma.$disconnect(); }
  });

  it('adds, lists newest first and deletes, writing each log row with the change', async () => {
    const first = await store.add({ id: randomUUID(), userId: mali, authorId: owner, body: 'first note' });
    const second = await store.add({ id: randomUUID(), userId: mali, authorId: viewer, body: 'line one\nline two' });
    expect((await store.list(mali)).map(n => [n.id, n.body, n.authorId])).toEqual([[second.id, 'line one\nline two', viewer], [first.id, 'first note', owner]]);
    expect(await store.list(narin)).toEqual([]);
    const adds = await logRows({ id: { in: [`note-add:${first.id}`, `note-add:${second.id}`] } });
    expect(adds.map(r => [r.kind, r.actorId, r.targetUserId, r.detail, r.createdAt.toISOString()])).toEqual([
      ['MEMBER_NOTE_ADD', owner, mali, { noteId: first.id }, first.createdAt],
      ['MEMBER_NOTE_ADD', viewer, mali, { noteId: second.id }, second.createdAt]]);
    expect(await code(() => store.delete({ id: first.id, userId: mali, actorId: viewer, asOwner: false }))).toBe('403 ADMIN_NOTE_FORBIDDEN');
    expect(await code(() => store.delete({ id: first.id, userId: narin, actorId: owner, asOwner: true }))).toBe('404 ADMIN_NOTE_NOT_FOUND');
    await store.delete({ id: second.id, userId: mali, actorId: viewer, asOwner: false });
    await store.delete({ id: first.id, userId: mali, actorId: `${prefix}-owner-2`, asOwner: true });
    expect(await code(() => store.delete({ id: first.id, userId: mali, actorId: owner, asOwner: true }))).toBe('404 ADMIN_NOTE_NOT_FOUND');
    expect(await store.list(mali)).toEqual([]);
    const deletes = await logRows({ kind: 'MEMBER_NOTE_DELETE', targetUserId: mali });
    expect(deletes.map(r => [r.id, r.actorId, r.detail])).toEqual([
      [`note-delete:${second.id}`, viewer, { noteId: second.id, noteAuthorId: viewer }],
      [`note-delete:${first.id}`, `${prefix}-owner-2`, { noteId: first.id, noteAuthorId: owner }]]);
    expect(JSON.stringify(await logRows())).not.toMatch(/first note|line one/);
  });

  it('replays the same add, refuses a reused id and refuses an unknown member', async () => {
    const id = randomUUID();
    const added = await store.add({ id, userId: narin, authorId: viewer, body: 'same' });
    expect(await store.add({ id, userId: narin, authorId: viewer, body: 'same' })).toEqual(added);
    expect(await code(() => store.add({ id, userId: narin, authorId: viewer, body: 'other' }))).toBe('409 ADMIN_REQUEST_CONFLICT');
    expect(await code(() => store.add({ id, userId: mali, authorId: viewer, body: 'same' }))).toBe('409 ADMIN_REQUEST_CONFLICT');
    expect(await code(() => store.add({ id: randomUUID(), userId: `${prefix}-ghost`, authorId: owner, body: 'x' }))).toBe('404 ADMIN_MEMBER_NOT_FOUND');
    expect(await prisma.adminMemberNote.count({ where: { id } })).toBe(1);
    expect(await prisma.adminActionLog.count({ where: { id: `note-add:${id}` } })).toBe(1);
    expect(await prisma.adminActionLog.count({ where: { targetUserId: `${prefix}-ghost` } })).toBe(0);
    await store.delete({ id, userId: narin, actorId: viewer, asOwner: false });
  });

  it('rolls the note change back when its log row cannot be written', async () => {
    const id = randomUUID();
    const failing = createPrismaAdminNotesStore(failingLog, now);
    expect(await code(() => failing.add({ id, userId: narin, authorId: owner, body: 'never stored' }))).toMatch(/^other: .*log write failed/);
    expect(await prisma.adminMemberNote.count({ where: { id } })).toBe(0);
    await store.add({ id, userId: narin, authorId: owner, body: 'kept' });
    expect(await code(() => failing.delete({ id, userId: narin, actorId: owner, asOwner: true }))).toMatch(/^other: .*log write failed/);
    expect(await prisma.adminMemberNote.count({ where: { id } })).toBe(1);
    expect(await prisma.adminActionLog.count({ where: { id: `note-delete:${id}` } })).toBe(0);
    await store.delete({ id, userId: narin, actorId: owner, asOwner: true });
  });

  it('holds the 100-note limit under concurrent adds for one member', async () => {
    const crowded = await user('crowded');
    await prisma.adminMemberNote.createMany({ data: Array.from({ length: 95 }, (_, n) => ({ id: randomUUID(), userId: crowded, authorId: owner,
      body: `seed ${n}`, createdAt: new Date(Date.UTC(2026, 11, 1, 0, 0, 0, n)) })) });
    const results = await Promise.all(Array.from({ length: 10 }, (_, n) =>
      code(() => store.add({ id: randomUUID(), userId: crowded, authorId: viewer, body: `concurrent ${n}` }))));
    expect(results.filter(r => r === 'ok')).toHaveLength(5);
    expect(results.filter(r => r === '409 ADMIN_NOTE_LIMIT')).toHaveLength(5);
    expect(await prisma.adminMemberNote.count({ where: { userId: crowded } })).toBe(100);
    expect(await prisma.adminActionLog.count({ where: { targetUserId: crowded, kind: 'MEMBER_NOTE_ADD' } })).toBe(5);
    expect(await store.list(crowded)).toHaveLength(100);
  });

  it('removes a member\'s notes and the log rows about them with the account, keeping other rows', async () => {
    const leaving = await user('leaving');
    const note = await store.add({ id: randomUUID(), userId: leaving, authorId: owner, body: 'about to go' });
    const log = createPrismaAdminActionLog(prisma, now);
    await log.record({ actorId: owner, kind: 'STORE_PAGE_UNPUBLISH', targetUserId: leaving, detail: { slug: 'leaving-shop', reason: 'reported' } });
    const keptId = `${prefix}-kept-switch`;
    await log.record({ id: keptId, actorId: owner, kind: 'SUPPORT_BOT_SWITCH', detail: { enabled: true } });
    expect(await prisma.adminActionLog.count({ where: { targetUserId: leaving } })).toBe(2);
    await prisma.user.delete({ where: { id: leaving } });
    expect(await prisma.adminMemberNote.count({ where: { id: note.id } })).toBe(0);
    expect(await prisma.adminActionLog.count({ where: { targetUserId: leaving } })).toBe(0);
    expect(await prisma.adminActionLog.count({ where: { id: keptId } })).toBe(1);
    // A row about a member who is already gone is skipped without an error.
    await expect(log.record({ actorId: owner, kind: 'STORE_PAGE_UNPUBLISH', targetUserId: leaving, detail: { slug: 'x-y', reason: 'gone' } }))
      .resolves.toBeUndefined();
    expect(await prisma.adminActionLog.count({ where: { targetUserId: leaving } })).toBe(0);
    // A replayed id is ignored.
    await log.record({ id: keptId, actorId: owner, kind: 'SUPPORT_BOT_SWITCH', detail: { enabled: false } });
    expect((await prisma.adminActionLog.findUnique({ where: { id: keptId } }))?.detail).toEqual({ enabled: true });
  });
});
