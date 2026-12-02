import express from 'express';
import request from 'supertest';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { registerAdminConsole } from './adminRoutes.js';
import { createMemoryTrialAccessStore } from './trialAccess.js';
import type { AdminConsoleConfig } from './adminConfig.js';
import { createAdminDirectoryExtension, type DirectoryExportRecorder } from './adminDirectoryRoutes.js';
import { createMemoryDirectorySource, type DirectorySource, type DirectorySourceOptions } from './adminDirectoryStore.js';
import { DIRECTORY_EXPORT_LIMIT, type DirectoryRow } from './adminDirectory.js';

const config: AdminConsoleConfig = { origin: 'http://localhost:4174', environment: 'LOCAL', ownerUids: ['owner'], viewerUids: ['viewer'],
  firebaseWeb: { apiKey: 'fixture', authDomain: 'fixture.firebaseapp.com', projectId: 'fixture', appId: 'fixture' } };
const now = () => new Date('2026-12-03T08:00:00.000Z');
const member = (i: number, patch: Partial<DirectoryRow> = {}): DirectoryRow => ({
  id: `m${String(i).padStart(3, '0')}`, email: `member${i}@example.com`, displayName: `Member ${i}`,
  // Two members share each sign-up time, so paging must break ties by id.
  createdAt: new Date(now().getTime() - Math.floor(i / 2) * 3600000).toISOString(), lastActiveAt: null,
  paidPlan: i % 3 === 0 ? 'PRO' : 'BASIC', paidExpiresAt: null, trial: null, trialStatus: 'NONE',
  postCount: i % 2, channelCount: 0, channels: [], billingProblem: false, noteCount: 0, ...patch
});
const members = Array.from({ length: 120 }, (_, i) => member(i));
const setup = ({ source = createMemoryDirectorySource(members), options, recordAction }:
  { source?: DirectorySource; options?: DirectorySourceOptions; recordAction?: DirectoryExportRecorder } = {}) => {
  const app = express(); app.use(express.json());
  const directory = options ? createMemoryDirectorySource(members, options) : source;
  const search = vi.spyOn(directory, 'search');
  const exportRows = vi.spyOn(directory, 'exportRows');
  const recorded: Parameters<DirectoryExportRecorder>[0][] = [];
  const record = vi.fn<DirectoryExportRecorder>(recordAction ?? (async entry => { recorded.push(entry); }));
  registerAdminConsole(app, { config, trials: createMemoryTrialAccessStore({ now }), now,
    data: { member: async () => null, view: async () => ({ rows: [] }) },
    extensions: [createAdminDirectoryExtension({ source: directory, recordAction: record })],
    // "owner:stale" signs in as owner 16 minutes ago.
    authenticate: (req, res, next) => { const token = req.get('authorization')?.replace('Bearer ', '');
      if (!token) { res.sendStatus(401); return; }
      const [id, age] = token.split(':');
      res.locals.authUser = { id, provider: 'firebase', authenticatedAtSeconds: now().getTime() / 1000 - (age === 'stale' ? 960 : 0) };
      next(); } });
  return { app, search, exportRows, record, recorded };
};
const post = (app: express.Express, path: string, role: string, body: unknown) => request(app)
  .post(`/admin/api/directory/${path}`).set('Authorization', `Bearer ${role}`).set('Origin', config.origin)
  .set('X-PostDee-Admin', '1').send(body as object);
afterEach(() => { vi.restoreAllMocks(); });

describe('admin directory search route', () => {
  it('gives owners and viewers the first page with the spec response shape', async () => {
    const { app, search } = setup();
    for (const role of ['owner', 'viewer']) {
      const r = await post(app, 'search', role, {});
      expect(r.status).toBe(200);
      expect(r.headers['cache-control']).toContain('no-store');
      expect(Object.keys(r.body)).toEqual(['rows', 'total', 'totalCapped', 'nextCursor', 'filters', 'asOf', 'checkedAt']);
      expect(r.body).toMatchObject({ total: 120, totalCapped: false, filters: {}, asOf: now().toISOString(), checkedAt: now().toISOString() });
      expect(r.body.rows).toHaveLength(50);
      expect(r.body.rows[0]).toEqual({ id: 'm001', email: 'member1@example.com', displayName: 'Member 1', createdAt: now().toISOString(),
        lastActiveAt: null, paidPlan: 'BASIC', paidExpiresAt: null, trial: null, trialStatus: 'NONE', postCount: 1, channelCount: 0,
        channels: [], billingProblem: false, noteCount: 0 });
      expect(r.body.rows[1].id).toBe('m000');
    }
    expect(search).toHaveBeenCalledWith({ filters: {}, cursor: undefined, asOf: now() });
  });
  it('pages with the cursor without duplicates or gaps and drops nextCursor on the last page', async () => {
    const { app } = setup();
    const seen: string[] = [];
    let cursor: string | undefined; let pages = 0;
    do {
      const r = await post(app, 'search', 'viewer', cursor ? { cursor } : {});
      expect(r.status).toBe(200);
      seen.push(...r.body.rows.map((row: DirectoryRow) => row.id));
      cursor = r.body.nextCursor; pages += 1;
      if (!cursor) expect('nextCursor' in r.body).toBe(false);
    } while (cursor);
    expect(pages).toBe(3);
    expect(seen).toHaveLength(120);
    expect(new Set(seen).size).toBe(120);
  });
  it('passes validated filters, echoes only the set ones and filters the rows', async () => {
    const { app, search } = setup();
    const r = await post(app, 'search', 'owner', { plan: 'PRO', posts: 'SOME', query: ' member ', channel: '', notes: '' });
    expect(r.status).toBe(200);
    expect(r.body.filters).toEqual({ plan: 'PRO', posts: 'SOME', query: 'member' });
    expect(search).toHaveBeenCalledWith({ filters: { plan: 'PRO', posts: 'SOME', query: 'member' }, cursor: undefined, asOf: now() });
    expect(r.body.total).toBe(20);
    expect(r.body.rows.every((row: DirectoryRow) => row.paidPlan === 'PRO' && row.postCount > 0)).toBe(true);
  });
  it('caps the total', async () => {
    const { app } = setup({ options: { totalCap: 100 } });
    const r = await post(app, 'search', 'owner', {});
    expect(r.body).toMatchObject({ total: 100, totalCapped: true });
    const few = await post(app, 'search', 'owner', { plan: 'PRO' });
    expect(few.body).toMatchObject({ total: 40, totalCapped: false });
  });
  it('rejects unknown keys and bad values without reading', async () => {
    const { app, search } = setup();
    for (const body of [{ view: 'members' }, { plan: 'FREE' }, { trial: 'REVOKED' }, { channel: 'SHOPEE_VIDEO' }, { query: 5 },
      { signedUpFrom: '2026-02-30' }, { signedUpFrom: '2026-11-02', signedUpThrough: '2026-11-01' }, { cursor: 'bad' }, [], ['plan']]) {
      const r = await post(app, 'search', 'owner', body);
      expect(r.status, JSON.stringify(body)).toBe(400); expect(r.body).toEqual({ code: 'ADMIN_FILTER_INVALID' });
    }
    expect(search).not.toHaveBeenCalled();
  });
  it('keeps strangers out and needs the admin origin', async () => {
    const { app, search } = setup();
    const stranger = await post(app, 'search', 'customer', {});
    expect(stranger.status).toBe(403); expect(stranger.body).toEqual({ code: 'ADMIN_ACCESS_DENIED' });
    expect((await request(app).post('/admin/api/directory/search').send({})).status).toBe(401);
    const noOrigin = await request(app).post('/admin/api/directory/search').set('Authorization', 'Bearer owner').send({});
    expect(noOrigin.body).toEqual({ code: 'ADMIN_ORIGIN_REQUIRED' });
    expect(search).not.toHaveBeenCalled();
  });
  it('answers ADMIN_DIRECTORY_UNAVAILABLE without details when the source fails', async () => {
    const failing: DirectorySource = { search: async () => { throw new Error('db password=secret'); },
      exportRows: async () => { throw new Error('db password=secret'); } };
    const { app } = setup({ source: failing });
    const r = await post(app, 'search', 'owner', {});
    expect(r.status).toBe(503); expect(r.body).toEqual({ code: 'ADMIN_DIRECTORY_UNAVAILABLE' }); expect(r.text).not.toContain('secret');
    const e = await post(app, 'export', 'owner', {});
    expect(e.status).toBe(503); expect(e.body).toEqual({ code: 'ADMIN_DIRECTORY_UNAVAILABLE' }); expect(e.text).not.toContain('secret');
  });
});

describe('admin directory export route', () => {
  it('sends the whole filtered set as CSV after logging the export', async () => {
    const { app, exportRows, record, recorded } = setup();
    const r = await post(app, 'export', 'owner', { plan: 'PRO', signedUpFrom: '' });
    expect(r.status).toBe(200);
    expect(r.headers['content-type']).toMatch(/^text\/csv/);
    expect(r.headers['content-disposition']).toBe('attachment; filename="postdee-members-20261203.csv"');
    expect(r.headers['cache-control']).toContain('no-store');
    expect(exportRows).toHaveBeenCalledWith({ filters: { plan: 'PRO' }, asOf: now(), limit: DIRECTORY_EXPORT_LIMIT });
    const lines = r.text.replace(/^\ufeff/, '').split('\r\n');
    expect(lines).toHaveLength(41);
    expect(lines[0]).toMatch(/^"รหัสบัญชี","อีเมล","ชื่อ",/);
    expect(lines[1]).toMatch(/^"m001",|^"m003",|^"m000",/);
    expect(lines.slice(1).every(line => line.includes('"Pro"'))).toBe(true);
    expect(record).toHaveBeenCalledTimes(1);
    expect(recorded).toEqual([{ actorId: 'owner', kind: 'MEMBER_EXPORT', detail: { rows: 40, filters: { plan: 'PRO' } } }]);
  });
  it('answers a header-only file for an empty result and still logs it', async () => {
    const { app, recorded } = setup();
    const r = await post(app, 'export', 'owner', { query: 'nobody-here' });
    expect(r.status).toBe(200);
    expect(r.text.replace(/^\ufeff/, '').split('\r\n')).toHaveLength(1);
    expect(recorded).toEqual([{ actorId: 'owner', kind: 'MEMBER_EXPORT', detail: { rows: 0, filters: { query: 'nobody-here' } } }]);
  });
  it('refuses viewers', async () => {
    const { app, exportRows, record } = setup();
    const r = await post(app, 'export', 'viewer', {});
    expect(r.status).toBe(403); expect(r.body).toEqual({ code: 'ADMIN_OWNER_REQUIRED' });
    expect(exportRows).not.toHaveBeenCalled(); expect(record).not.toHaveBeenCalled();
  });
  it('needs a sign-in at most 15 minutes old', async () => {
    const { app, exportRows, record } = setup();
    const r = await post(app, 'export', 'owner:stale', {});
    expect(r.status).toBe(401); expect(r.body).toEqual({ code: 'ADMIN_REAUTH_REQUIRED' });
    expect(exportRows).not.toHaveBeenCalled(); expect(record).not.toHaveBeenCalled();
  });
  it('answers 409 for more than the limit, without a file or a log entry', async () => {
    const tooMany: DirectorySource = { search: async () => { throw new Error('unused'); },
      exportRows: async ({ asOf }) => ({ tooMany: true, asOf: asOf.toISOString() }) };
    const { app, record } = setup({ source: tooMany });
    const r = await post(app, 'export', 'owner', {});
    expect(r.status).toBe(409); expect(r.body).toEqual({ code: 'ADMIN_EXPORT_TOO_LARGE' });
    expect(r.headers['content-disposition']).toBeUndefined();
    expect(record).not.toHaveBeenCalled();
  });
  it('sends no file when the log write fails', async () => {
    const error = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const { app, record } = setup({ recordAction: async () => { throw new Error('db password=secret'); } });
    const r = await post(app, 'export', 'owner', {});
    expect(r.status).toBe(503); expect(r.body).toEqual({ code: 'ADMIN_DIRECTORY_UNAVAILABLE' });
    expect(r.headers['content-disposition']).toBeUndefined();
    expect(r.text).not.toContain('member'); expect(r.text).not.toContain('secret');
    expect(record).toHaveBeenCalledTimes(1);
    expect(error).toHaveBeenCalledTimes(1);
    expect(JSON.stringify(error.mock.calls)).not.toContain('secret');
  });
  it('rejects a cursor, unknown keys and bad values without reading or logging', async () => {
    const { app, exportRows, record } = setup();
    for (const body of [{ cursor: '' }, { cursor: 'abc' }, { csv: true }, { plan: 'pro' }, { billing: 'OK' }, { notes: 'NONE' }, []]) {
      const r = await post(app, 'export', 'owner', body);
      expect(r.status, JSON.stringify(body)).toBe(400); expect(r.body).toEqual({ code: 'ADMIN_FILTER_INVALID' });
    }
    expect(exportRows).not.toHaveBeenCalled(); expect(record).not.toHaveBeenCalled();
  });
});
