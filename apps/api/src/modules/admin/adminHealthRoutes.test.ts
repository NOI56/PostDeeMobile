import express from 'express';
import request from 'supertest';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { registerAdminConsole } from './adminRoutes.js';
import { createMemoryTrialAccessStore } from './trialAccess.js';
import type { AdminConsoleConfig } from './adminConfig.js';
import { createAdminHealthExtension } from './adminHealthRoutes.js';
import { createMemoryHealthSource, type AdminHealthSource } from './adminHealthStore.js';
import { emptyHealthSnapshot, healthReportNotes, type HealthSnapshot } from './adminHealth.js';
import type { CapacityReport, CapacityReportReader } from '../capacity/capacityReport.js';

const config: AdminConsoleConfig = { origin: 'http://localhost:4174', environment: 'LOCAL', ownerUids: ['owner'], viewerUids: ['viewer'],
  firebaseWeb: { apiKey: 'fixture', authDomain: 'fixture.firebaseapp.com', projectId: 'fixture', appId: 'fixture' } };
const now = () => new Date('2026-12-02T08:00:00.000Z');
const ago = (ms: number) => new Date(now().getTime() - ms).toISOString();
const sample = (asOf: Date): HealthSnapshot => ({ ...emptyHealthSnapshot(asOf),
  scheduled: { count: 1, items: [{ at: ago(42 * 60_000), userId: 'u1', email: 'u1@example.test', platforms: ['TIKTOK', 'INSTAGRAM_REELS'] }] },
  support: { count: 1, items: [{ at: ago(50 * 3600_000), userId: 'u2', email: 'u2@example.test' }] },
  deliveries: [{ platform: 'TIKTOK', published24h: 3, failed24h: 1, published7d: 10, failed7d: 2 }],
  failedMessages24h: ['SOCIAL_ACCOUNT_RECONNECT_REQUIRED'],
  statsCheckedAt: ago(3600_000) });
const setup = (source: AdminHealthSource = createMemoryHealthSource(sample), readCapacityReport?: CapacityReportReader) => {
  const app = express(); app.use(express.json());
  const read = vi.spyOn(source, 'read');
  registerAdminConsole(app, { config, trials: createMemoryTrialAccessStore({ now }), now,
    data: { member: async () => null, view: async () => ({ rows: [] }) },
    extensions: [createAdminHealthExtension({ source, readCapacityReport })],
    authenticate: (req, res, next) => { const id = req.get('authorization')?.replace('Bearer ', '');
      if (!id) { res.sendStatus(401); return; }
      res.locals.authUser = { id, provider: 'firebase', authenticatedAtSeconds: now().getTime() / 1000 };
      next(); } });
  return { app, read };
};
const post = (app: express.Express, role: string, body?: unknown) => {
  const r = request(app).post('/admin/api/health/report').set('Authorization', `Bearer ${role}`).set('Origin', config.origin)
    .set('X-PostDee-Admin', '1');
  // The console requires a JSON content type on every POST; an empty JSON request has no body.
  return body === undefined ? r.set('Content-Type', 'application/json') : r.send(body as object);
};
afterEach(() => { vi.restoreAllMocks(); });

describe('admin system health route', () => {
  it('gives an owner the report with the fixed response shape', async () => {
    const { app, read } = setup();
    const r = await post(app, 'owner', {});
    expect(r.status).toBe(200);
    expect(r.headers['cache-control']).toContain('no-store');
    expect(read).toHaveBeenCalledWith(now());
    expect(Object.keys(r.body)).toEqual(['asOf', 'checkedAt', 'overall', 'checks', 'deliveries', 'failureReasons',
      'failureReasonsSampled', 'info', 'notes']);
    expect(r.body).toMatchObject({ asOf: now().toISOString(), checkedAt: now().toISOString(),
      overall: { level: 'PROBLEM', watch: 1, problem: 1 }, failureReasonsSampled: false, notes: [...healthReportNotes] });
    expect(r.body.checks).toHaveLength(10);
    expect(r.body.checks[0]).toEqual({ id: 'scheduled', title: 'โพสต์ที่เลยเวลาแล้วยังไม่ถูกส่ง', level: 'WATCH', value: '1 โพสต์',
      detail: expect.any(String),
      items: [{ text: 'TikTok, Instagram Reels · ช้าไป 42 นาที', at: ago(42 * 60_000), userId: 'u1', email: 'u1@example.test' }] });
    expect(r.body.checks.find((c: { id: string }) => c.id === 'support')).toMatchObject({ level: 'PROBLEM', value: '1 แชต' });
    expect(r.body.deliveries[0]).toEqual({ platform: 'ALL', published24h: 3, failed24h: 1, successPercent24h: 75,
      published7d: 10, failed7d: 2, successPercent7d: 83.3 });
    expect(r.body.failureReasons).toEqual([{ reason: 'บัญชีนี้ต้องเชื่อมต่อใหม่ ยังไม่ได้ส่ง', count: 1 }]);
    expect(r.body.info[1]).toMatchObject({ value: 'ดึงล่าสุด', at: ago(3600_000) });
    expect(r.text).not.toMatch(/NaN|Infinity|undefined/);
  });

  it('gives a viewer the same report and treats a missing body as empty', async () => {
    const { app } = setup();
    const viewer = await post(app, 'viewer', {});
    expect(viewer.status).toBe(200);
    expect(viewer.body.checks).toHaveLength(10);
    const noBody = await post(app, 'owner');
    expect(noBody.status).toBe(200);
  });

  it('keeps strangers and signed-out callers out without reading', async () => {
    const { app, read } = setup();
    expect((await post(app, 'customer', {})).body).toEqual({ code: 'ADMIN_ACCESS_DENIED' });
    expect((await request(app).post('/admin/api/health/report').send({})).status).toBe(401);
    expect(read).not.toHaveBeenCalled();
  });

  it('rejects a body that is not an empty plain object', async () => {
    const { app, read } = setup();
    for (const body of [[], { days: 30 }, { asOf: '2026-01-01T00:00:00.000Z' }]) {
      const r = await post(app, 'owner', body);
      expect(r.status, JSON.stringify(body)).toBe(400); expect(r.body).toEqual({ code: 'ADMIN_FILTER_INVALID' });
    }
    expect(read).not.toHaveBeenCalled();
  });

  it('refuses a POST without the admin origin and header', async () => {
    const { app, read } = setup();
    for (const r of [request(app).post('/admin/api/health/report').set('Authorization', 'Bearer owner').send({}),
      request(app).post('/admin/api/health/report').set('Authorization', 'Bearer owner').set('Origin', 'https://other.example')
        .set('X-PostDee-Admin', '1').send({}),
      request(app).post('/admin/api/health/report').set('Authorization', 'Bearer owner').set('Origin', config.origin).send({})]) {
      const response = await r;
      expect(response.status).toBe(403); expect(response.body).toEqual({ code: 'ADMIN_ORIGIN_REQUIRED' });
    }
    expect(read).not.toHaveBeenCalled();
  });

  it('answers ADMIN_HEALTH_UNAVAILABLE without details when the source fails', async () => {
    for (const source of [{ read: async () => { throw new Error('db password=secret'); } },
      { read: async () => ({ ...emptyHealthSnapshot(now()), asOf: 'broken' }) }] as AdminHealthSource[]) {
      const { app } = setup(source);
      const r = await post(app, 'viewer', {});
      expect(r.status).toBe(503); expect(r.body).toEqual({ code: 'ADMIN_HEALTH_UNAVAILABLE' }); expect(r.text).not.toContain('secret');
    }
  });

  it('adds WATCH and PROBLEM capacity checks as rows after the fixed checks', async () => {
    const capacity = (at: Date): CapacityReport => ({ checkedAt: at.toISOString(), windowHours: 24, checks: [
      { id: 'posts:YOUTUBE_SHORTS:PAID', kind: 'POSTS', platform: 'YOUTUBE_SHORTS', provider: 'PAID', plan: null, value: 320, attempts: null,
        watchAt: 300, problemAt: 800, level: 'WATCH', lastSentLevel: 'WATCH', lastSentAt: null },
      { id: 'posts:TIKTOK', kind: 'POSTS', platform: 'TIKTOK', provider: null, plan: null, value: 12, attempts: null,
        watchAt: 1000, problemAt: 3000, level: 'OK', lastSentLevel: null, lastSentAt: null },
      { id: 'planCap:PRO', kind: 'PLAN_CAP', platform: null, provider: null, plan: 'PRO', value: 50, attempts: null,
        watchAt: 45, problemAt: 50, level: 'PROBLEM', lastSentLevel: 'PROBLEM', lastSentAt: null }] });
    const reader = vi.fn(async (at: Date) => capacity(at));
    const { app } = setup(createMemoryHealthSource(emptyHealthSnapshot(new Date(0))), reader);
    const r = await post(app, 'viewer', {});
    expect(r.status).toBe(200);
    expect(reader).toHaveBeenCalledWith(now());
    expect(r.body.checks).toHaveLength(12);
    expect(r.body.checks.slice(10)).toEqual([
      { id: 'capacity:posts:YOUTUBE_SHORTS:PAID', title: 'โพสต์ YouTube Shorts ผ่านผู้ให้บริการโพสต์ของลูกค้าเสียเงิน ใน 24 ชั่วโมง', level: 'WATCH',
        value: '320 โพสต์ (ควรดูที่ 300 · มีปัญหาที่ 800)', detail: expect.stringContaining('ยื่นขอเพิ่มโควตา YouTube'), items: [] },
      { id: 'capacity:planCap:PRO', title: 'สมาชิกที่จ่ายเงินแพ็กเกจ Pro เทียบกับจำนวนสูงสุดที่ตั้งไว้', level: 'PROBLEM',
        value: '50 คน (ควรดูที่ 45 · มีปัญหาที่ 50)', detail: expect.stringContaining('สมาชิกใหม่ซื้อแพ็กเกจนี้ไม่ได้'), items: [] }]);
    expect(r.body.overall).toEqual({ level: 'PROBLEM', watch: 1, problem: 1 });
    expect(r.text).not.toMatch(/PostProxy|PostPeer/);
  });

  it('shows one WATCH row instead of failing when the capacity report cannot be read', async () => {
    const error = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const { app } = setup(createMemoryHealthSource(emptyHealthSnapshot(new Date(0))), async () => { throw new Error('db password=secret'); });
    const r = await post(app, 'owner', {});
    expect(r.status).toBe(200);
    expect(r.body.checks.at(-1)).toMatchObject({ id: 'capacity:unavailable', level: 'WATCH', value: 'อ่านไม่ได้' });
    expect(r.body.overall).toEqual({ level: 'WATCH', watch: 1, problem: 0 });
    expect(r.text).not.toContain('secret');
    expect(error).toHaveBeenCalledWith('Admin capacity report could not be read for the health page');
  });

  it('reports an empty service as all OK', async () => {
    const { app } = setup(createMemoryHealthSource(emptyHealthSnapshot(new Date(0))));
    const r = await post(app, 'owner', {});
    expect(r.status).toBe(200);
    expect(r.body.asOf).toBe(now().toISOString());
    expect(r.body.overall).toEqual({ level: 'OK', watch: 0, problem: 0 });
    expect(r.body.deliveries).toEqual([{ platform: 'ALL', published24h: 0, failed24h: 0, successPercent24h: null,
      published7d: 0, failed7d: 0, successPercent7d: null }]);
  });
});
