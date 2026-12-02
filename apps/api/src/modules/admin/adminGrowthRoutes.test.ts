import express from 'express';
import request from 'supertest';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { registerAdminConsole } from './adminRoutes.js';
import { createMemoryTrialAccessStore } from './trialAccess.js';
import type { AdminConsoleConfig } from './adminConfig.js';
import { createAdminGrowthExtension } from './adminGrowthRoutes.js';
import { createMemoryGrowthSource, type AdminGrowthSource } from './adminGrowthStore.js';
import { emptyGrowthSnapshot, growthReportNotes, type GrowthSnapshot } from './adminGrowth.js';

const config: AdminConsoleConfig = { origin: 'http://localhost:4174', environment: 'LOCAL', ownerUids: ['owner'], viewerUids: ['viewer'],
  firebaseWeb: { apiKey: 'fixture', authDomain: 'fixture.firebaseapp.com', projectId: 'fixture', appId: 'fixture' } };
const now = () => new Date('2026-12-02T08:00:00.000Z');
const filled = ({ asOf, days }: { asOf: Date; days: 30 | 90 }): GrowthSnapshot => {
  const snapshot = emptyGrowthSnapshot({ asOf, days });
  snapshot.totals = { signedUp: 4, ageConfirmed: 3, connected: 2, posted: 2, delivered: 1, paying: 1, onTrial: 1 };
  snapshot.signups = { last7: 2, previous7: 1, last30: 3, previous30: 0 };
  snapshot.active = { last24Hours: 1, last7Days: 2, last30Days: 3, tracked: 3 };
  snapshot.cohort = { signedUp: 3, ageConfirmed: 2, connected: 1, posted: 1, delivered: 1, paying: 0 };
  snapshot.series[days - 1] = { ...snapshot.series[days - 1], signups: 1, posts: 2, deliveries: 1, captions: 3 };
  snapshot.plans = { BASIC: 3, STARTER: 0, PRO: 1, BUSINESS: 0 };
  snapshot.channels = [{ platform: 'TIKTOK', connections: 3, members: 2 }];
  snapshot.devices = [{ platform: null, members: 2 }];
  snapshot.languages = [{ language: 'th', members: 2 }];
  snapshot.membersWithDevice = 2;
  return snapshot;
};
const setup = (source: AdminGrowthSource = createMemoryGrowthSource(filled)) => {
  const app = express(); app.use(express.json());
  const read = vi.spyOn(source, 'read');
  registerAdminConsole(app, { config, trials: createMemoryTrialAccessStore({ now }), now,
    data: { member: async () => null, view: async () => ({ rows: [] }) },
    extensions: [createAdminGrowthExtension({ source })],
    authenticate: (req, res, next) => { const id = req.get('authorization')?.replace('Bearer ', '');
      if (!id) { res.sendStatus(401); return; }
      res.locals.authUser = { id, provider: 'firebase', authenticatedAtSeconds: now().getTime() / 1000 };
      next(); } });
  return { app, read };
};
const post = (app: express.Express, role: string, body: unknown) => request(app)
  .post('/admin/api/growth/report').set('Authorization', `Bearer ${role}`).set('Origin', config.origin)
  .set('X-PostDee-Admin', '1').send(body as object);
afterEach(() => { vi.restoreAllMocks(); });

describe('admin growth route', () => {
  it('gives an owner the 30-day report with the spec response shape', async () => {
    const { app, read } = setup();
    const r = await post(app, 'owner', {});
    expect(r.status).toBe(200);
    expect(r.headers['cache-control']).toContain('no-store');
    expect(read).toHaveBeenCalledWith({ asOf: now(), days: 30 });
    expect(Object.keys(r.body)).toEqual(['asOf', 'checkedAt', 'days', 'totals', 'signups', 'active', 'series', 'seriesTotals', 'seriesPeaks',
      'funnel', 'weeks', 'plans', 'channels', 'devices', 'languages', 'membersWithDevice', 'notes']);
    expect(r.body).toMatchObject({ asOf: '2026-12-02T08:00:00.000Z', checkedAt: '2026-12-02T08:00:00.000Z', days: 30,
      totals: { signedUp: 4, onTrial: 1 }, signups: { change7: 1, change7Percent: 100, change30: 3, change30Percent: null },
      active: { last7DaysPercent: 50, last30DaysPercent: 75 }, seriesTotals: { signups: 1, posts: 2, deliveries: 1, captions: 3 },
      plans: { BASIC: 3, STARTER: 0, PRO: 1, BUSINESS: 0 }, channels: [{ platform: 'TIKTOK', connections: 3, members: 2 }],
      devices: [{ platform: null, members: 2 }], languages: [{ language: 'th', members: 2 }], membersWithDevice: 2,
      notes: [...growthReportNotes] });
    expect(r.body.series).toHaveLength(30);
    expect(r.body.series.at(-1)).toEqual({ day: '2026-12-02', signups: 1, posts: 2, deliveries: 1, captions: 3 });
    expect(r.body.weeks).toHaveLength(8);
    expect(r.body.funnel[0]).toEqual({ step: 'signedUp', cohort: 3, cohortPercent: 100, all: 4, allPercent: 100 });
    expect(r.text).not.toMatch(/NaN|Infinity|undefined/);
  });
  it('gives a viewer the same report and reads 90 days on request', async () => {
    const { app, read } = setup();
    const viewer = await post(app, 'viewer', { days: 90 });
    expect(viewer.status).toBe(200);
    expect(read).toHaveBeenCalledWith({ asOf: now(), days: 90 });
    expect(viewer.body.days).toBe(90);
    expect(viewer.body.series).toHaveLength(90);
    expect(viewer.body.series[0].day).toBe('2026-09-04');
    expect((await post(app, 'owner', { days: 30 })).body.days).toBe(30);
  });
  it('rejects any other period, type or key without reading', async () => {
    const { app, read } = setup();
    for (const body of [{ days: 60 }, { days: '30' }, { days: null }, { days: 30.5 }, { days: 30, extra: true }, { month: '2026-11' }, [], [30]]) {
      const r = await post(app, 'owner', body);
      expect(r.status, JSON.stringify(body)).toBe(400); expect(r.body).toEqual({ code: 'ADMIN_FILTER_INVALID' });
    }
    expect(read).not.toHaveBeenCalled();
  });
  it('keeps strangers and signed-out callers out', async () => {
    const { app, read } = setup();
    const stranger = await post(app, 'customer', {});
    expect(stranger.status).toBe(403); expect(stranger.body).toEqual({ code: 'ADMIN_ACCESS_DENIED' });
    expect((await request(app).post('/admin/api/growth/report').send({})).status).toBe(401);
    expect(read).not.toHaveBeenCalled();
  });
  it('requires the admin origin and header', async () => {
    const { app, read } = setup();
    for (const r of [request(app).post('/admin/api/growth/report').set('Authorization', 'Bearer owner').send({}),
      request(app).post('/admin/api/growth/report').set('Authorization', 'Bearer owner').set('Origin', 'https://other.example')
        .set('X-PostDee-Admin', '1').send({}),
      request(app).post('/admin/api/growth/report').set('Authorization', 'Bearer viewer').set('Origin', config.origin).send({})]) {
      const response = await r;
      expect(response.status).toBe(403); expect(response.body).toEqual({ code: 'ADMIN_ORIGIN_REQUIRED' });
    }
    expect(read).not.toHaveBeenCalled();
  });
  it('answers ADMIN_GROWTH_UNAVAILABLE without details when the source fails or answers nonsense', async () => {
    const failing: AdminGrowthSource = { read: async () => { throw new Error('db password=secret'); } };
    const wrongPeriod = createMemoryGrowthSource(({ asOf }) => filled({ asOf, days: 90 }));
    const badCount = createMemoryGrowthSource(input => ({ ...filled(input), membersWithDevice: -1 }));
    for (const source of [failing, wrongPeriod, badCount]) {
      const { app } = setup(source);
      const r = await post(app, 'owner', {});
      expect(r.status).toBe(503); expect(r.body).toEqual({ code: 'ADMIN_GROWTH_UNAVAILABLE' }); expect(r.text).not.toContain('secret');
    }
  });
  it('reports an empty service with nulls only where the spec allows them', async () => {
    const { app } = setup(createMemoryGrowthSource(emptyGrowthSnapshot));
    const r = await post(app, 'viewer', {});
    expect(r.status).toBe(200);
    expect(r.body.totals).toEqual({ signedUp: 0, ageConfirmed: 0, connected: 0, posted: 0, delivered: 0, paying: 0, onTrial: 0 });
    expect(r.body.signups).toMatchObject({ change7Percent: null, change30Percent: null });
    expect(r.body.funnel.every((f: { cohortPercent: unknown; allPercent: unknown }) => f.cohortPercent === null && f.allPercent === null)).toBe(true);
    expect(r.text).not.toMatch(/NaN|Infinity|undefined/);
  });
});
