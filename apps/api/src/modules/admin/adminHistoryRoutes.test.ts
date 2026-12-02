import express from 'express';
import request from 'supertest';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { registerAdminConsole } from './adminRoutes.js';
import { createMemoryTrialAccessStore } from './trialAccess.js';
import type { AdminConsoleConfig } from './adminConfig.js';
import { createAdminHistoryExtension } from './adminHistoryRoutes.js';
import { createMemoryAdminHistoryReader, type AdminHistoryReader } from './adminHistoryStore.js';
import { createMemoryAdminActionLog } from './adminActionLog.js';
import { createMemoryAdminAccountDeletionStore } from './adminAccountDeletion.js';

const config: AdminConsoleConfig = { origin: 'http://localhost:4174', environment: 'LOCAL', ownerUids: ['owner'], viewerUids: ['viewer'],
  firebaseWeb: { apiKey: 'fixture', authDomain: 'fixture.firebaseapp.com', projectId: 'fixture', appId: 'fixture' } };
let clock = Date.parse('2026-12-03T08:00:00.000Z');
const tick = () => new Date(clock += 1000);
const now = () => new Date('2026-12-03T09:00:00.000Z');
const members: Record<string, { id: string; email: string; displayName: string | null }> = {
  mali: { id: 'mali', email: 'mali@example.com', displayName: 'Mali S.' },
  narin: { id: 'narin', email: 'narin@example.com', displayName: null }
};
const setup = async (reader?: AdminHistoryReader) => {
  const trials = createMemoryTrialAccessStore({ now: tick });
  const accountDeletions = createMemoryAdminAccountDeletionStore({ now: tick });
  const actionLog = createMemoryAdminActionLog({ now: tick });
  await trials.mutate({ requestId: '11111111-1111-4111-8111-111111111111', actorId: 'owner', userId: 'mali', action: 'GRANT', plan: 'PRO',
    days: 7, reason: 'ทดลองให้ลูกค้า', expectedVersion: 0 });
  await accountDeletions.start({ requestId: '22222222-2222-4222-8222-222222222222', actorId: 'owner', userId: 'deleted-uid',
    reason: 'ลูกค้าขอลบทางอีเมล', intentHash: 'h' });
  await accountDeletions.complete('22222222-2222-4222-8222-222222222222');
  await actionLog.record({ id: 'note-add:n1', actorId: 'viewer', kind: 'MEMBER_NOTE_ADD', targetUserId: 'narin', detail: { noteId: 'n1' } });
  await actionLog.record({ actorId: 'former-admin', kind: 'SUPPORT_BOT_SWITCH', detail: { enabled: false } });
  await actionLog.record({ actorId: 'owner', kind: 'STORE_PAGE_UNPUBLISH', targetUserId: 'mali', detail: { slug: 'tea-shop', reason: 'scam links' } });
  const history = reader ?? createMemoryAdminHistoryReader({ trials, accountDeletions, actionLog, members: async id => members[id] ?? null });
  const app = express(); app.use(express.json());
  registerAdminConsole(app, { config, trials, now, data: { member: async () => null, view: async () => ({ rows: [] }) },
    extensions: [createAdminHistoryExtension({ reader: history })],
    authenticate: (req, res, next) => { const id = req.get('authorization')?.replace('Bearer ', '');
      if (!id) { res.sendStatus(401); return; }
      res.locals.authUser = { id, provider: 'firebase', authenticatedAtSeconds: now().getTime() / 1000 };
      next(); } });
  return { app, history };
};
const post = (app: express.Express, role: string, body: unknown) => request(app)
  .post('/admin/api/history/list').set('Authorization', `Bearer ${role}`).set('Origin', config.origin)
  .set('X-PostDee-Admin', '1').send(body as object);
afterEach(() => { vi.restoreAllMocks(); });

describe('admin history route', () => {
  it('merges the three sources newest first with the spec row shape', async () => {
    const { app } = await setup();
    const r = await post(app, 'viewer', {});
    expect(r.status).toBe(200);
    expect(Object.keys(r.body)).toEqual(['rows', 'asOf', 'checkedAt']);
    expect(r.body.asOf).toBe(now().toISOString());
    expect(r.body.rows.map((row: { kind: string }) => row.kind)).toEqual(['STORE_PAGE_UNPUBLISH', 'SUPPORT_BOT_SWITCH', 'MEMBER_NOTE_ADD',
      'ACCOUNT_DELETION', 'TRIAL_GRANT']);
    const [takedown, bot, note, deletion, trial] = r.body.rows;
    expect(takedown).toEqual({ id: `LOG:${takedown.id.slice(4)}`, source: 'LOG', kind: 'STORE_PAGE_UNPUBLISH', category: 'STORE_PAGE',
      createdAt: expect.any(String), actor: { id: 'owner', role: 'OWNER', you: false },
      member: { id: 'mali', email: 'mali@example.com', displayName: 'Mali S.' }, memberId: 'mali', detail: { slug: 'tea-shop', reason: 'scam links' } });
    expect(bot).toMatchObject({ category: 'SETTINGS', actor: { id: 'former-admin', role: null, you: false }, member: null, memberId: null,
      detail: { enabled: false } });
    expect(note).toMatchObject({ id: 'LOG:note-add:n1', category: 'NOTE', actor: { id: 'viewer', role: 'VIEWER', you: true },
      member: { id: 'narin', email: 'narin@example.com', displayName: null }, memberId: 'narin' });
    expect(deletion).toEqual({ id: 'DELETION:22222222-2222-4222-8222-222222222222', source: 'DELETION', kind: 'ACCOUNT_DELETION',
      category: 'ACCOUNT_DELETION', createdAt: expect.any(String), actor: { id: 'owner', role: 'OWNER', you: false }, member: null,
      memberId: 'deleted-uid', detail: { status: 'COMPLETED', reason: 'ลูกค้าขอลบทางอีเมล', lastErrorCode: null, completedAt: expect.any(String) } });
    expect(trial).toMatchObject({ id: 'TRIAL:11111111-1111-4111-8111-111111111111', source: 'TRIAL', kind: 'TRIAL_GRANT', category: 'TRIAL',
      member: { id: 'mali', email: 'mali@example.com' }, memberId: 'mali',
      detail: { plan: 'PRO', days: 7, reason: 'ทดลองให้ลูกค้า', before: null, after: { userId: 'mali', plan: 'PRO', version: 1 } } });
    expect(Object.keys(trial.detail)).toEqual(['plan', 'days', 'reason', 'before', 'after']);
  });
  it('filters by category, by the caller, by member and by day', async () => {
    const { app } = await setup();
    const kinds = async (role: string, body: Record<string, unknown>) =>
      (await post(app, role, body)).body.rows.map((row: { kind: string }) => row.kind);
    expect(await kinds('owner', { category: 'TRIAL' })).toEqual(['TRIAL_GRANT']);
    expect(await kinds('owner', { category: 'ACCOUNT_DELETION' })).toEqual(['ACCOUNT_DELETION']);
    expect(await kinds('owner', { category: 'SETTINGS' })).toEqual(['SUPPORT_BOT_SWITCH']);
    expect(await kinds('owner', { category: 'EXPORT' })).toEqual([]);
    expect(await kinds('viewer', { actor: 'ME' })).toEqual(['MEMBER_NOTE_ADD']);
    expect(await kinds('owner', { actor: 'ME' })).toEqual(['STORE_PAGE_UNPUBLISH', 'ACCOUNT_DELETION', 'TRIAL_GRANT']);
    expect(await kinds('owner', { query: 'MALI@EXAMPLE' })).toEqual(['STORE_PAGE_UNPUBLISH', 'TRIAL_GRANT']);
    expect(await kinds('owner', { query: 'narin' })).toEqual(['MEMBER_NOTE_ADD']);
    expect(await kinds('owner', { query: 'deleted-uid' })).toEqual(['ACCOUNT_DELETION']);
    expect(await kinds('owner', { query: 'deleted' })).toEqual([]);
    expect(await kinds('owner', { from: '2026-12-04' })).toEqual([]);
    expect(await kinds('owner', { from: '2026-12-03', through: '2026-12-03' })).toHaveLength(5);
  });
  it('rejects bad filters without reading', async () => {
    const reader: AdminHistoryReader = { read: vi.fn(async () => ({ rows: [] })) };
    const { app } = await setup(reader);
    for (const body of [[], { category: 'OTHER' }, { actor: 'owner' }, { from: '2026-12-03', through: '2026-12-02' }, { cursor: 'nope' },
      { query: 'x'.repeat(121) }, { page: 2 }]) {
      const r = await post(app, 'owner', body);
      expect(r.status, JSON.stringify(body)).toBe(400); expect(r.body).toEqual({ code: 'ADMIN_FILTER_INVALID' });
    }
    expect(reader.read).not.toHaveBeenCalled();
  });
  it('passes the cursor on and returns the next one', async () => {
    const cursor = Buffer.from(JSON.stringify(['2026-12-03T08:00:00.000Z', 2, 'log-1'])).toString('base64url');
    const reader: AdminHistoryReader = { read: vi.fn(async () => ({ rows: [], nextCursor: 'next' })) };
    const { app } = await setup(reader);
    const r = await post(app, 'owner', { cursor });
    expect(r.body).toEqual({ rows: [], nextCursor: 'next', asOf: now().toISOString(), checkedAt: now().toISOString() });
    expect(reader.read).toHaveBeenCalledWith({ sources: ['TRIAL', 'DELETION', 'LOG'], take: 51,
      cursor: { time: new Date('2026-12-03T08:00:00.000Z'), rank: 2, id: 'log-1' } }, now());
  });
  it('keeps strangers out and answers ADMIN_HISTORY_UNAVAILABLE when the read fails', async () => {
    const { app } = await setup({ read: async () => { throw new Error('db password=secret'); } });
    expect((await post(app, 'customer', {})).body).toEqual({ code: 'ADMIN_ACCESS_DENIED' });
    const r = await post(app, 'viewer', {});
    expect(r.status).toBe(503); expect(r.body).toEqual({ code: 'ADMIN_HISTORY_UNAVAILABLE' }); expect(r.text).not.toContain('secret');
  });
  it('leaves out rows of a member who is gone, like the database cascade', async () => {
    const { app } = await setup();
    delete members.narin;
    try {
      expect((await post(app, 'owner', {})).body.rows.map((row: { kind: string }) => row.kind)).not.toContain('MEMBER_NOTE_ADD');
    } finally { members.narin = { id: 'narin', email: 'narin@example.com', displayName: null }; }
  });
});
