import express from 'express';
import request from 'supertest';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { registerAdminConsole } from './adminRoutes.js';
import { createMemoryTrialAccessStore } from './trialAccess.js';
import type { AdminConsoleConfig } from './adminConfig.js';
import { createAdminNotesExtension } from './adminNotesRoutes.js';
import { createMemoryAdminNotesStore } from './adminNotesStore.js';
import { createMemoryAdminActionLog } from './adminActionLog.js';
import type { AdminNotesStore } from './adminNotes.js';

const config: AdminConsoleConfig = { origin: 'http://localhost:4174', environment: 'LOCAL', ownerUids: ['owner', 'owner-2'], viewerUids: ['viewer', 'viewer-2'],
  firebaseWeb: { apiKey: 'fixture', authDomain: 'fixture.firebaseapp.com', projectId: 'fixture', appId: 'fixture' } };
const now = () => new Date('2026-12-03T08:00:00.000Z');
const noteId = (n: number) => `2b7c4f10-8d3e-4a1b-9c2d-${String(n).padStart(12, '0')}`;
const members = ['member', 'other'];
const setup = (store?: AdminNotesStore) => {
  const app = express(); app.use(express.json());
  const actionLog = createMemoryAdminActionLog({ now });
  const notes = store ?? createMemoryAdminNotesStore({ now, actionLog });
  const member = vi.fn(async (id: string) => members.includes(id) ? { id, email: `${id}@example.com`, paidPlan: 'BASIC' } : null);
  registerAdminConsole(app, { config, trials: createMemoryTrialAccessStore({ now }), now,
    data: { member, view: async () => ({ rows: [] }) },
    extensions: [createAdminNotesExtension({ store: notes })],
    authenticate: (req, res, next) => { const id = req.get('authorization')?.replace('Bearer ', '');
      if (!id) { res.sendStatus(401); return; }
      res.locals.authUser = { id, provider: 'firebase', authenticatedAtSeconds: now().getTime() / 1000 };
      next(); } });
  return { app, actionLog, notes, member };
};
const post = (app: express.Express, role: string, path: string, body: unknown) => request(app)
  .post(`/admin/api/notes/${path}`).set('Authorization', `Bearer ${role}`).set('Origin', config.origin)
  .set('X-PostDee-Admin', '1').send(body as object);
afterEach(() => { vi.restoreAllMocks(); });

describe('admin member notes routes', () => {
  it('lets owners and viewers add notes and read them with author roles and delete rights', async () => {
    const { app, actionLog } = setup();
    const added = await post(app, 'viewer', 'add', { id: noteId(1).toUpperCase(), userId: 'member', body: ' โทรกลับ\r\nพรุ่งนี้ ' });
    expect(added.status).toBe(200);
    expect(added.body).toEqual({ status: 'ok', note: { id: noteId(1), body: 'โทรกลับ\nพรุ่งนี้', createdAt: now().toISOString(),
      author: { id: 'viewer', role: 'VIEWER', you: true }, canDelete: true } });
    await post(app, 'owner', 'add', { id: noteId(2), userId: 'member', body: 'owner note' }).expect(200);
    const asViewer2 = await post(app, 'viewer-2', 'list', { userId: 'member' });
    expect(asViewer2.status).toBe(200);
    expect(Object.keys(asViewer2.body)).toEqual(['notes', 'limit', 'checkedAt']);
    expect(asViewer2.body).toEqual({ limit: 100, checkedAt: now().toISOString(), notes: [
      { id: noteId(2), body: 'owner note', createdAt: now().toISOString(), author: { id: 'owner', role: 'OWNER', you: false }, canDelete: false },
      { id: noteId(1), body: 'โทรกลับ\nพรุ่งนี้', createdAt: now().toISOString(), author: { id: 'viewer', role: 'VIEWER', you: false }, canDelete: false }] });
    const asOwner2 = await post(app, 'owner-2', 'list', { userId: 'member' });
    expect(asOwner2.body.notes.map((n: { canDelete: boolean }) => n.canDelete)).toEqual([true, true]);
    expect((await post(app, 'owner', 'list', { userId: 'other' })).body.notes).toEqual([]);
    expect(actionLog.rows().map(r => r.kind)).toEqual(['MEMBER_NOTE_ADD', 'MEMBER_NOTE_ADD']);
  });
  it('shows a former administrator with no role', async () => {
    const { app, notes } = setup();
    await notes.add({ id: noteId(1), userId: 'member', authorId: 'former-admin', body: 'old note' });
    const r = await post(app, 'owner', 'list', { userId: 'member' });
    expect(r.body.notes[0].author).toEqual({ id: 'former-admin', role: null, you: false });
    expect(r.body.notes[0].canDelete).toBe(true);
  });
  it('replays an add and refuses a reused id with other content', async () => {
    const { app, actionLog } = setup();
    const first = await post(app, 'viewer', 'add', { id: noteId(1), userId: 'member', body: 'same' });
    const again = await post(app, 'viewer', 'add', { id: noteId(1), userId: 'member', body: 'same' });
    expect(again.status).toBe(200);
    expect(again.body).toEqual(first.body);
    await post(app, 'viewer', 'add', { id: noteId(1), userId: 'member', body: 'different' }).expect(409, { code: 'ADMIN_REQUEST_CONFLICT' });
    await post(app, 'owner', 'add', { id: noteId(1), userId: 'member', body: 'same' }).expect(409, { code: 'ADMIN_REQUEST_CONFLICT' });
    await post(app, 'viewer', 'add', { id: noteId(1), userId: 'other', body: 'same' }).expect(409, { code: 'ADMIN_REQUEST_CONFLICT' });
    expect(actionLog.rows()).toHaveLength(1);
  });
  it('answers ADMIN_NOTE_LIMIT once the member has 100 notes', async () => {
    const { app, notes } = setup();
    for (let n = 1; n <= 100; n++) await notes.add({ id: noteId(n), userId: 'member', authorId: 'owner', body: `n${n}` });
    await post(app, 'viewer', 'add', { id: noteId(101), userId: 'member', body: 'too many' }).expect(409, { code: 'ADMIN_NOTE_LIMIT' });
    expect((await post(app, 'viewer', 'list', { userId: 'member' })).body.notes).toHaveLength(100);
  });
  it('checks the member before reading or writing', async () => {
    const { app, notes } = setup();
    const add = vi.spyOn(notes, 'add'); const list = vi.spyOn(notes, 'list');
    await post(app, 'owner', 'list', { userId: 'ghost' }).expect(404, { code: 'ADMIN_MEMBER_NOT_FOUND' });
    await post(app, 'owner', 'add', { id: noteId(1), userId: 'ghost', body: 'x' }).expect(404, { code: 'ADMIN_MEMBER_NOT_FOUND' });
    expect(add).not.toHaveBeenCalled(); expect(list).not.toHaveBeenCalled();
  });
  it('lets viewers delete only their own notes and owners any note', async () => {
    const { app, actionLog } = setup();
    await post(app, 'viewer', 'add', { id: noteId(1), userId: 'member', body: 'viewer note' }).expect(200);
    await post(app, 'owner', 'add', { id: noteId(2), userId: 'member', body: 'owner note' }).expect(200);
    await post(app, 'viewer-2', 'delete', { id: noteId(1), userId: 'member' }).expect(403, { code: 'ADMIN_NOTE_FORBIDDEN' });
    await post(app, 'viewer', 'delete', { id: noteId(2), userId: 'member' }).expect(403, { code: 'ADMIN_NOTE_FORBIDDEN' });
    await post(app, 'viewer', 'delete', { id: noteId(1), userId: 'other' }).expect(404, { code: 'ADMIN_NOTE_NOT_FOUND' });
    await post(app, 'viewer', 'delete', { id: noteId(1).toUpperCase(), userId: 'member' }).expect(200, { status: 'ok' });
    await post(app, 'owner-2', 'delete', { id: noteId(2), userId: 'member' }).expect(200, { status: 'ok' });
    await post(app, 'owner', 'delete', { id: noteId(2), userId: 'member' }).expect(404, { code: 'ADMIN_NOTE_NOT_FOUND' });
    expect((await post(app, 'owner', 'list', { userId: 'member' })).body.notes).toEqual([]);
    expect(actionLog.rows().filter(r => r.kind === 'MEMBER_NOTE_DELETE').map(r => [r.actorId, r.detail])).toEqual([
      ['viewer', { noteId: noteId(1), noteAuthorId: 'viewer' }], ['owner-2', { noteId: noteId(2), noteAuthorId: 'owner' }]]);
  });
  it('rejects bad bodies with the documented codes', async () => {
    const { app } = setup();
    for (const body of [{ id: 'nope', userId: 'member', body: 'x' }, { id: noteId(1), userId: 'member', body: '' },
      { id: noteId(1), userId: 'member', body: 'a'.repeat(1001) }, { id: noteId(1), userId: 'member', body: 'x', author: 'owner' },
      { id: noteId(1), userId: 'member', body: 'x\u0000' }, [], { id: noteId(1), body: 'x' }]) {
      const r = await post(app, 'owner', 'add', body);
      expect(r.status, JSON.stringify(body)).toBe(400); expect(r.body).toEqual({ code: 'ADMIN_NOTE_INVALID' });
    }
    for (const [path, body] of [['list', {}], ['list', { userId: 'member', extra: 1 }], ['list', []], ['delete', { id: 'x', userId: 'member' }],
      ['delete', { id: noteId(1), userId: 'member', body: 'x' }]] as const) {
      const r = await post(app, 'owner', path, body);
      expect(r.status, `${path} ${JSON.stringify(body)}`).toBe(400); expect(r.body).toEqual({ code: 'ADMIN_FILTER_INVALID' });
    }
  });
  it('keeps strangers out and needs the admin origin', async () => {
    const { app, notes } = setup();
    const add = vi.spyOn(notes, 'add');
    await post(app, 'customer', 'add', { id: noteId(1), userId: 'member', body: 'x' }).expect(403, { code: 'ADMIN_ACCESS_DENIED' });
    await request(app).post('/admin/api/notes/add').set('Authorization', 'Bearer owner').send({ id: noteId(1), userId: 'member', body: 'x' })
      .expect(403, { code: 'ADMIN_ORIGIN_REQUIRED' });
    expect(add).not.toHaveBeenCalled();
  });
  it('answers ADMIN_NOTES_UNAVAILABLE without details when storage fails', async () => {
    const failing: AdminNotesStore = { list: async () => { throw new Error('db password=secret'); },
      add: async () => { throw new Error('db password=secret'); }, delete: async () => { throw new Error('db password=secret'); } };
    const { app } = setup(failing);
    for (const [path, body] of [['list', { userId: 'member' }], ['add', { id: noteId(1), userId: 'member', body: 'x' }],
      ['delete', { id: noteId(1), userId: 'member' }]] as const) {
      const r = await post(app, 'owner', path, body);
      expect(r.status).toBe(503); expect(r.body).toEqual({ code: 'ADMIN_NOTES_UNAVAILABLE' }); expect(r.text).not.toContain('secret');
    }
  });
});
