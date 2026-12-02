import { describe, expect, it } from 'vitest';
import { adminRoleOf, readNoteAddBody, readNoteBody, readNoteDeleteBody, readNotesListBody } from './adminNotes.js';
import { createMemoryAdminNotesStore } from './adminNotesStore.js';
import { createMemoryAdminActionLog } from './adminActionLog.js';
import { AdminError } from './trialAccess.js';

const noteId = (n: number) => `2b7c4f10-8d3e-4a1b-9c2d-${String(n).padStart(12, '0')}`;
const code = async (run: () => unknown) => {
  try { await run(); } catch (error) { return error instanceof AdminError ? `${error.status} ${error.code}` : 'other'; }
  return 'ok';
};

describe('note validation', () => {
  it('normalizes the body and keeps line breaks', () => {
    expect(readNoteBody('  ลูกค้าขอคืนเงิน\r\nโทรกลับพรุ่งนี้  ')).toBe('ลูกค้าขอคืนเงิน\nโทรกลับพรุ่งนี้');
    expect(readNoteBody('a'.repeat(1000))).toBe('a'.repeat(1000));
    // Counted in characters, not UTF-16 units.
    expect(readNoteBody('😀'.repeat(1000))).toHaveLength(2000);
  });
  it('rejects an empty, too long or control-character body', async () => {
    for (const body of ['', '   ', '\n\n', 'a'.repeat(1001), '😀'.repeat(1001), 'tab\there', 'bell\x07', 'cr\ronly', 'del\x7f', 'c1\x85',
      12, null, ['x']]) {
      expect(await code(() => readNoteBody(body)), JSON.stringify(body)).toBe('400 ADMIN_NOTE_INVALID');
    }
  });
  it('reads add bodies strictly and lower-cases the id', async () => {
    expect(readNoteAddBody({ id: noteId(1).toUpperCase(), userId: 'member', body: ' hi ' })).toEqual({ id: noteId(1), userId: 'member', body: 'hi' });
    for (const body of [null, [], 'x', { id: 'not-a-uuid', userId: 'member', body: 'hi' }, { id: noteId(1), userId: '', body: 'hi' },
      { id: noteId(1), userId: 'x'.repeat(129), body: 'hi' }, { id: noteId(1), userId: 'member', body: 'hi', extra: 1 },
      { id: noteId(1), userId: 'member' }]) {
      expect(await code(() => readNoteAddBody(body)), JSON.stringify(body)).toBe('400 ADMIN_NOTE_INVALID');
    }
  });
  it('reads list and delete bodies strictly', async () => {
    expect(readNotesListBody({ userId: 'member' })).toEqual({ userId: 'member' });
    expect(readNoteDeleteBody({ id: noteId(2).toUpperCase(), userId: 'member' })).toEqual({ id: noteId(2), userId: 'member' });
    for (const body of [null, [], { userId: 1 }, { userId: '' }, { userId: 'member', cursor: 'x' }]) {
      expect(await code(() => readNotesListBody(body)), JSON.stringify(body)).toBe('400 ADMIN_FILTER_INVALID');
    }
    for (const body of [{ id: 'x', userId: 'member' }, { id: noteId(1) }, { id: noteId(1), userId: 'member', body: 'x' }]) {
      expect(await code(() => readNoteDeleteBody(body)), JSON.stringify(body)).toBe('400 ADMIN_FILTER_INVALID');
    }
  });
  it('names the administrator role from the configured lists', () => {
    const config = { ownerUids: ['owner'], viewerUids: ['viewer'] };
    expect([adminRoleOf(config, 'owner'), adminRoleOf(config, 'viewer'), adminRoleOf(config, 'former')]).toEqual(['OWNER', 'VIEWER', null]);
  });
});

describe('memory notes store', () => {
  let tick = 0;
  const now = () => new Date(Date.UTC(2026, 11, 3, 8, 0, 0, tick++));
  const setup = () => {
    const actionLog = createMemoryAdminActionLog({ now });
    return { actionLog, store: createMemoryAdminNotesStore({ now, actionLog }) };
  };
  it('adds, lists newest first, counts and logs each add without the note text', async () => {
    const { store, actionLog } = setup();
    const first = await store.add({ id: noteId(1), userId: 'member', authorId: 'owner', body: 'first' });
    await store.add({ id: noteId(2), userId: 'member', authorId: 'viewer', body: 'second' });
    await store.add({ id: noteId(3), userId: 'other', authorId: 'viewer', body: 'elsewhere' });
    expect(first).toEqual({ id: noteId(1), userId: 'member', authorId: 'owner', body: 'first', createdAt: expect.any(String) });
    expect((await store.list('member')).map(n => n.id)).toEqual([noteId(2), noteId(1)]);
    expect([store.count('member'), store.count('other'), store.count('nobody')]).toEqual([2, 1, 0]);
    expect(actionLog.rows().map(r => [r.id, r.kind, r.actorId, r.targetUserId, r.detail])).toEqual([
      [`note-add:${noteId(1)}`, 'MEMBER_NOTE_ADD', 'owner', 'member', { noteId: noteId(1) }],
      [`note-add:${noteId(2)}`, 'MEMBER_NOTE_ADD', 'viewer', 'member', { noteId: noteId(2) }],
      [`note-add:${noteId(3)}`, 'MEMBER_NOTE_ADD', 'viewer', 'other', { noteId: noteId(3) }]]);
    expect(JSON.stringify(actionLog.rows())).not.toMatch(/first|second|elsewhere/);
  });
  it('orders notes that share a time by id, newest id first', async () => {
    const actionLog = createMemoryAdminActionLog();
    const fixed = () => new Date('2026-12-03T08:00:00.000Z');
    const store = createMemoryAdminNotesStore({ now: fixed, actionLog });
    for (const n of [5, 9, 7]) await store.add({ id: noteId(n), userId: 'member', authorId: 'owner', body: `n${n}` });
    expect((await store.list('member')).map(n => n.id)).toEqual([noteId(9), noteId(7), noteId(5)]);
  });
  it('replays the same add and refuses a reused id with anything different', async () => {
    const { store, actionLog } = setup();
    const added = await store.add({ id: noteId(1), userId: 'member', authorId: 'owner', body: 'hello' });
    expect(await store.add({ id: noteId(1), userId: 'member', authorId: 'owner', body: 'hello' })).toEqual(added);
    for (const input of [{ body: 'changed' }, { authorId: 'viewer' }, { userId: 'other' }]) {
      expect(await code(() => store.add({ id: noteId(1), userId: 'member', authorId: 'owner', body: 'hello', ...input })))
        .toBe('409 ADMIN_REQUEST_CONFLICT');
    }
    expect(store.count('member')).toBe(1);
    expect(store.count('other')).toBe(0);
    expect(actionLog.rows()).toHaveLength(1);
  });
  it('stops at 100 notes per member but still replays a stored one', async () => {
    const { store, actionLog } = setup();
    for (let n = 1; n <= 100; n++) await store.add({ id: noteId(n), userId: 'member', authorId: 'owner', body: `note ${n}` });
    expect(await code(() => store.add({ id: noteId(101), userId: 'member', authorId: 'owner', body: 'one more' }))).toBe('409 ADMIN_NOTE_LIMIT');
    expect(await code(() => store.add({ id: noteId(100), userId: 'member', authorId: 'owner', body: 'note 100' }))).toBe('ok');
    expect(await code(() => store.add({ id: noteId(101), userId: 'other', authorId: 'owner', body: 'fine' }))).toBe('ok');
    expect(store.count('member')).toBe(100);
    expect(actionLog.rows()).toHaveLength(101);
  });
  it('lets the author or an owner delete, logs it, and answers not found afterwards', async () => {
    const { store, actionLog } = setup();
    await store.add({ id: noteId(1), userId: 'member', authorId: 'viewer', body: 'mine' });
    await store.add({ id: noteId(2), userId: 'member', authorId: 'owner', body: 'owner note' });
    expect(await code(() => store.delete({ id: noteId(2), userId: 'member', actorId: 'viewer', asOwner: false }))).toBe('403 ADMIN_NOTE_FORBIDDEN');
    expect(await code(() => store.delete({ id: noteId(1), userId: 'other', actorId: 'viewer', asOwner: false }))).toBe('404 ADMIN_NOTE_NOT_FOUND');
    await store.delete({ id: noteId(1), userId: 'member', actorId: 'viewer', asOwner: false });
    await store.delete({ id: noteId(2), userId: 'member', actorId: 'other-owner', asOwner: true });
    expect(await code(() => store.delete({ id: noteId(1), userId: 'member', actorId: 'viewer', asOwner: false }))).toBe('404 ADMIN_NOTE_NOT_FOUND');
    expect(await store.list('member')).toEqual([]);
    expect(actionLog.rows().filter(r => r.kind === 'MEMBER_NOTE_DELETE').map(r => [r.id, r.actorId, r.targetUserId, r.detail])).toEqual([
      [`note-delete:${noteId(1)}`, 'viewer', 'member', { noteId: noteId(1), noteAuthorId: 'viewer' }],
      [`note-delete:${noteId(2)}`, 'other-owner', 'member', { noteId: noteId(2), noteAuthorId: 'owner' }]]);
  });
  it('keeps its own log when none is given and hands out copies', async () => {
    const store = createMemoryAdminNotesStore();
    const added = await store.add({ id: noteId(1), userId: 'member', authorId: 'owner', body: 'hello' });
    added.body = 'changed';
    (await store.list('member'))[0].body = 'changed too';
    expect((await store.list('member'))[0].body).toBe('hello');
  });
});
