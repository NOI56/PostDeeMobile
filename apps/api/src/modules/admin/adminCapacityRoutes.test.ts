import express from 'express';
import request from 'supertest';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { registerAdminConsole } from './adminRoutes.js';
import { createMemoryTrialAccessStore } from './trialAccess.js';
import type { AdminConsoleConfig } from './adminConfig.js';
import { createAdminCapacityExtension } from './adminCapacityRoutes.js';
import { createMemoryAdminActionLog, type AdminActionEntry } from './adminActionLog.js';
import { cloneCapacitySettings, defaultCapacitySettings, type CapacitySettings } from '../capacity/capacitySettings.js';
import { createMemoryCapacitySettingsStore, type CapacitySettingsStore } from '../capacity/capacitySettingsStore.js';
import { createMemorySalesCountsReader, createPlanSalesService, type PlanSalesService, type SalesCounts } from '../capacity/planSales.js';
import type { CapacityReport, CapacityReportReader } from '../capacity/capacityReport.js';
import { createMemoryCapacityAlertPushStore, type CapacityAlertPushStore } from '../capacity/capacityAlertPush.js';

const config: AdminConsoleConfig = { origin: 'http://localhost:4174', environment: 'LOCAL', ownerUids: ['owner'], viewerUids: ['viewer'],
  firebaseWeb: { apiKey: 'fixture', authDomain: 'fixture.firebaseapp.com', projectId: 'fixture', appId: 'fixture' } };
const now = () => new Date('2026-12-04T08:00:00.000Z');
const counts: SalesCounts = { paying: { STARTER: 4, PRO: 12, BUSINESS: 1 }, trials: { STARTER: 0, PRO: 2, BUSINESS: 1 } };
const sampleReport = (at: Date): CapacityReport => ({ checkedAt: at.toISOString(), windowHours: 24, checks: [
  { id: 'posts:YOUTUBE_SHORTS:PAID', kind: 'POSTS', platform: 'YOUTUBE_SHORTS', provider: 'PAID', plan: null, value: 320, attempts: null,
    watchAt: 300, problemAt: 800, level: 'WATCH', lastSentLevel: 'WATCH', lastSentAt: '2026-12-04T06:00:00.000Z' }] });
const capped = (): CapacitySettings => {
  const next = cloneCapacitySettings(defaultCapacitySettings);
  next.sales.PRO = { mode: 'CAPPED', cap: 10 };
  return next;
};

const setup = ({ settings = createMemoryCapacitySettingsStore({ now }), readCounts = createMemorySalesCountsReader(counts),
  readReport, recordAction, alertPush = createMemoryCapacityAlertPushStore({ now }) }: { settings?: CapacitySettingsStore;
  readCounts?: (at: Date) => Promise<SalesCounts>; readReport?: CapacityReportReader; recordAction?: (entry: AdminActionEntry) => Promise<void>;
  alertPush?: CapacityAlertPushStore } = {}) => {
  const planSales: PlanSalesService = createPlanSalesService({ settings, readCounts, now });
  const invalidate = vi.spyOn(planSales, 'invalidate');
  const readCountsSpy = vi.spyOn(planSales, 'readCounts');
  const app = express(); app.use(express.json());
  registerAdminConsole(app, { config, trials: createMemoryTrialAccessStore({ now }), now,
    data: { member: async () => null, view: async () => ({ rows: [] }) },
    extensions: [createAdminCapacityExtension({ settings, planSales, readReport, recordAction, alertPush })],
    authenticate: (req, res, next) => { const id = req.get('authorization')?.replace('Bearer ', '');
      if (!id) { res.sendStatus(401); return; }
      res.locals.authUser = { id, provider: 'firebase', authenticatedAtSeconds: now().getTime() / 1000 };
      next(); } });
  return { app, settings, planSales, invalidate, readCounts: readCountsSpy, alertPush };
};
const post = (app: express.Express, role: string, path: string, body?: unknown) => {
  const r = request(app).post(`/admin/api/capacity/${path}`).set('Authorization', `Bearer ${role}`).set('Origin', config.origin)
    .set('X-PostDee-Admin', '1');
  return body === undefined ? r.set('Content-Type', 'application/json') : r.send(body as object);
};
afterEach(() => { vi.restoreAllMocks(); });

describe('admin capacity and sales report', () => {
  it('gives an owner and a viewer the settings, fresh counts per plan and the alert report', async () => {
    const readReport = vi.fn(async (at: Date) => sampleReport(at));
    const { app, readCounts } = setup({ readReport });
    for (const role of ['owner', 'viewer']) {
      const r = await post(app, role, 'report', {});
      expect(r.status, role).toBe(200);
      expect(r.headers['cache-control']).toContain('no-store');
      expect(Object.keys(r.body)).toEqual(['checkedAt', 'settings', 'settingsSaved', 'settingsVersion', 'settingsUpdatedAt',
        'plans', 'extraAccountSets', 'alertPush', 'report']);
      expect(r.body).toEqual({ checkedAt: now().toISOString(), settings: defaultCapacitySettings, settingsSaved: false, settingsVersion: 0,
        settingsUpdatedAt: null,
        plans: [{ plan: 'STARTER', mode: 'OPEN', cap: null, paying: 4, trials: 0, overshoot: 0 },
          { plan: 'PRO', mode: 'OPEN', cap: null, paying: 12, trials: 2, overshoot: 0 },
          { plan: 'BUSINESS', mode: 'OPEN', cap: null, paying: 1, trials: 1, overshoot: 0 }],
        extraAccountSets: { mode: 'OPEN' }, alertPush: { mode: 'ALL', updatedAt: null }, report: sampleReport(now()) });
    }
    expect(readCounts).toHaveBeenCalledWith({ fresh: true });
    expect(readReport).toHaveBeenCalledWith(now());
  });

  it('shows the overshoot only for a capped plan over its cap', async () => {
    const settings = createMemoryCapacitySettingsStore({ now });
    const next = capped(); next.sales.STARTER = { mode: 'CAPPED', cap: 10 }; next.sales.BUSINESS = { mode: 'CLOSED', cap: null };
    next.sales.EXTRA_ACCOUNT_SETS = { mode: 'CLOSED' };
    await settings.save({ expectedVersion: 0, settings: next, actorId: 'owner' });
    const { app } = setup({ settings });
    const r = await post(app, 'viewer', 'report', {});
    expect(r.body.plans).toEqual([{ plan: 'STARTER', mode: 'CAPPED', cap: 10, paying: 4, trials: 0, overshoot: 0 },
      { plan: 'PRO', mode: 'CAPPED', cap: 10, paying: 12, trials: 2, overshoot: 2 },
      { plan: 'BUSINESS', mode: 'CLOSED', cap: null, paying: 1, trials: 1, overshoot: 0 }]);
    expect(r.body).toMatchObject({ settingsSaved: true, settingsVersion: 1, settingsUpdatedAt: now().toISOString(),
      extraAccountSets: { mode: 'CLOSED' }, report: null });
    expect(r.body).not.toHaveProperty('reportError');
  });

  it('keeps the page when the alert report fails, without details', async () => {
    const error = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const { app } = setup({ readReport: async () => { throw new Error('db password=secret'); } });
    const r = await post(app, 'owner', 'report', {});
    expect(r.status).toBe(200);
    expect(r.body).toMatchObject({ report: null, reportError: true });
    expect(r.body.plans).toHaveLength(3);
    expect(r.text).not.toContain('secret');
    expect(error).toHaveBeenCalledWith('Admin capacity report could not be read');
  });

  it('answers ADMIN_CAPACITY_UNAVAILABLE without details when settings or counts fail', async () => {
    const failingSettings: CapacitySettingsStore = { read: async () => { throw new Error('db password=secret'); },
      save: async () => { throw new Error('db password=secret'); } };
    for (const options of [{ settings: failingSettings }, { readCounts: async () => { throw new Error('db password=secret'); } }]) {
      const { app } = setup(options);
      const r = await post(app, 'viewer', 'report', {});
      expect(r.status).toBe(503); expect(r.body).toEqual({ code: 'ADMIN_CAPACITY_UNAVAILABLE' }); expect(r.text).not.toContain('secret');
    }
  });

  it('takes an empty body only and keeps strangers out', async () => {
    const readReport = vi.fn(async (at: Date) => sampleReport(at));
    const { app, readCounts } = setup({ readReport });
    expect((await post(app, 'owner', 'report')).status).toBe(200);
    for (const body of [[], { month: '2026-12' }]) {
      const r = await post(app, 'owner', 'report', body);
      expect(r.status, JSON.stringify(body)).toBe(400); expect(r.body).toEqual({ code: 'ADMIN_FILTER_INVALID' });
    }
    expect((await post(app, 'customer', 'report', {})).body).toEqual({ code: 'ADMIN_ACCESS_DENIED' });
    expect((await request(app).post('/admin/api/capacity/report').send({})).status).toBe(401);
    expect(readCounts).toHaveBeenCalledTimes(1); expect(readReport).toHaveBeenCalledTimes(1);
  });
});

describe('admin capacity and sales settings', () => {
  it('lets an owner save, clears the sales cache and answers the saved version', async () => {
    const { app, settings, invalidate } = setup();
    vi.spyOn(console, 'info').mockImplementation(() => undefined);
    const r = await post(app, 'owner', 'settings', { expectedVersion: 0, settings: capped() });
    expect(r.status).toBe(200);
    expect(r.body).toEqual({ status: 'ok', settings: capped(), settingsVersion: 1, settingsUpdatedAt: now().toISOString() });
    expect(await settings.read()).toMatchObject({ saved: true, version: 1, settings: capped() });
    expect(invalidate).toHaveBeenCalledTimes(1);
  });

  it('refuses a viewer with ADMIN_OWNER_REQUIRED and writes nothing', async () => {
    const actionLog = createMemoryAdminActionLog({ now });
    const { app, settings, invalidate } = setup({ recordAction: entry => actionLog.record(entry) });
    const r = await post(app, 'viewer', 'settings', { expectedVersion: 0, settings: capped() });
    expect(r.status).toBe(403); expect(r.body).toEqual({ code: 'ADMIN_OWNER_REQUIRED' });
    expect((await settings.read()).saved).toBe(false);
    expect(invalidate).not.toHaveBeenCalled(); expect(actionLog.rows()).toEqual([]);
  });

  it('answers ADMIN_CAPACITY_CHANGED for a stale version and keeps the other save', async () => {
    const { app, settings, invalidate } = setup();
    vi.spyOn(console, 'info').mockImplementation(() => undefined);
    await post(app, 'owner', 'settings', { expectedVersion: 0, settings: capped() }).expect(200);
    const closed = cloneCapacitySettings(defaultCapacitySettings); closed.sales.BUSINESS = { mode: 'CLOSED', cap: null };
    for (const expectedVersion of [0, 2]) {
      const r = await post(app, 'owner', 'settings', { expectedVersion, settings: closed });
      expect(r.status).toBe(409); expect(r.body).toEqual({ code: 'ADMIN_CAPACITY_CHANGED' });
    }
    expect(await settings.read()).toMatchObject({ version: 1, settings: capped() });
    expect(invalidate).toHaveBeenCalledTimes(1);
  });

  it('answers ADMIN_CAPACITY_INVALID for a body or settings that break the rules', async () => {
    const { app, settings, invalidate } = setup();
    const noCap = capped(); noCap.sales.PRO = { mode: 'CAPPED', cap: null };
    const reversed = capped(); reversed.alerts.youtubePaid = { watch: 800, problem: 300 };
    const extra = { ...capped(), waitlist: true };
    const bad = [[], { expectedVersion: 0 }, { settings: capped() }, { expectedVersion: -1, settings: capped() },
      { expectedVersion: 1.5, settings: capped() }, { expectedVersion: '0', settings: capped() },
      { expectedVersion: 0, settings: capped(), note: 'x' }, { expectedVersion: 0, settings: noCap },
      { expectedVersion: 0, settings: reversed }, { expectedVersion: 0, settings: extra }];
    for (const body of bad) {
      const r = await post(app, 'owner', 'settings', body);
      expect(r.status, JSON.stringify(body)).toBe(400); expect(r.body).toEqual({ code: 'ADMIN_CAPACITY_INVALID' });
    }
    expect((await settings.read()).saved).toBe(false);
    expect(invalidate).not.toHaveBeenCalled();
  });

  it('logs each saved version with the changed fields, and nothing for a refused save', async () => {
    const actionLog = createMemoryAdminActionLog({ now });
    const { app } = setup({ recordAction: entry => actionLog.record(entry) });
    const info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
    await post(app, 'owner', 'settings', { expectedVersion: 0, settings: capped() }).expect(200);
    await post(app, 'owner', 'settings', { expectedVersion: 0, settings: capped() }).expect(409);
    const second = capped(); second.sales.PRO = { mode: 'CLOSED', cap: null }; second.sales.EXTRA_ACCOUNT_SETS = { mode: 'CLOSED' };
    second.alerts.youtubePaid = { watch: 250, problem: 800 }; second.alerts.planCapWatchPercent = 80;
    await post(app, 'owner', 'settings', { expectedVersion: 1, settings: second }).expect(200);
    await post(app, 'owner', 'settings', { expectedVersion: 2, settings: second }).expect(200);
    expect(actionLog.rows().map(r => [r.id, r.kind, r.actorId, r.targetUserId, r.detail])).toEqual([
      ['capacity-settings:v1', 'CAPACITY_SETTINGS_SAVE', 'owner', null,
        { version: 1, changes: [{ field: 'sales.PRO.mode', from: 'OPEN', to: 'CAPPED' }, { field: 'sales.PRO.cap', from: null, to: 10 }] }],
      ['capacity-settings:v2', 'CAPACITY_SETTINGS_SAVE', 'owner', null,
        { version: 2, changes: [{ field: 'sales.PRO.mode', from: 'CAPPED', to: 'CLOSED' }, { field: 'sales.PRO.cap', from: 10, to: null },
          { field: 'sales.EXTRA_ACCOUNT_SETS.mode', from: 'OPEN', to: 'CLOSED' }, { field: 'alerts.youtubePaid.watch', from: 300, to: 250 },
          { field: 'alerts.planCapWatchPercent', from: 90, to: 80 }] }],
      ['capacity-settings:v3', 'CAPACITY_SETTINGS_SAVE', 'owner', null, { version: 3, changes: [] }]]);
    expect(info).toHaveBeenCalledWith('Admin capacity settings saved', JSON.stringify({ actorId: 'owner', version: 3 }));
  });

  it('keeps a saved version saved when the log write fails', async () => {
    vi.spyOn(console, 'info').mockImplementation(() => undefined);
    const error = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const { app, settings, invalidate } = setup({ recordAction: async () => { throw new Error('log down'); } });
    expect((await post(app, 'owner', 'settings', { expectedVersion: 0, settings: capped() })).body).toMatchObject({ status: 'ok', settingsVersion: 1 });
    expect(await settings.read()).toMatchObject({ saved: true, version: 1 });
    expect(invalidate).toHaveBeenCalledTimes(1);
    expect(error).toHaveBeenCalledWith('Admin action log write failed', expect.stringContaining('CAPACITY_SETTINGS_SAVE'));
  });

  it('answers ADMIN_CAPACITY_UNAVAILABLE without details when the store fails', async () => {
    const failing: CapacitySettingsStore = { read: async () => { throw new Error('db password=secret'); },
      save: async () => { throw new Error('db password=secret'); } };
    const { app, invalidate } = setup({ settings: failing });
    const r = await post(app, 'owner', 'settings', { expectedVersion: 0, settings: capped() });
    expect(r.status).toBe(503); expect(r.body).toEqual({ code: 'ADMIN_CAPACITY_UNAVAILABLE' }); expect(r.text).not.toContain('secret');
    expect(invalidate).not.toHaveBeenCalled();
  });

  it('requires the admin origin and header for the settings write', async () => {
    const { app, settings } = setup();
    for (const r of [request(app).post('/admin/api/capacity/settings').set('Authorization', 'Bearer owner').send({ expectedVersion: 0, settings: capped() }),
      request(app).post('/admin/api/capacity/settings').set('Authorization', 'Bearer owner').set('Origin', 'https://other.example')
        .set('X-PostDee-Admin', '1').send({ expectedVersion: 0, settings: capped() })]) {
      const response = await r;
      expect(response.status).toBe(403); expect(response.body).toEqual({ code: 'ADMIN_ORIGIN_REQUIRED' });
    }
    expect((await settings.read()).saved).toBe(false);
  });

  it('replaces stored settings that no longer validate when the version matches', async () => {
    vi.spyOn(console, 'info').mockImplementation(() => undefined);
    const settings = createMemoryCapacitySettingsStore({ now, initial: { settings: { sales: 'old' }, version: 3, updatedBy: 'owner',
      updatedAt: new Date('2026-11-01T00:00:00.000Z') } });
    const { app } = setup({ settings });
    expect((await post(app, 'owner', 'report', {})).body).toMatchObject({ settingsSaved: false, settingsVersion: 3, settings: defaultCapacitySettings });
    expect((await post(app, 'owner', 'settings', { expectedVersion: 3, settings: capped() })).body).toMatchObject({ settingsVersion: 4 });
  });
});

describe('admin capacity alert push mode', () => {
  it('shows owners and viewers the saved mode in the report', async () => {
    const alertPush = createMemoryCapacityAlertPushStore({ now });
    await alertPush.save({ mode: 'PROBLEM_ONLY', actorId: 'owner' });
    const { app } = setup({ alertPush });
    for (const role of ['owner', 'viewer']) {
      expect((await post(app, role, 'report', {})).body.alertPush, role).toEqual({ mode: 'PROBLEM_ONLY', updatedAt: now().toISOString() });
    }
  });

  it('reads a stored mode that does not validate as ALL', async () => {
    const alertPush = createMemoryCapacityAlertPushStore({ now, initial: { settings: { mode: 'LOUD' }, version: 2, updatedBy: 'owner',
      updatedAt: new Date('2026-12-01T00:00:00.000Z') } });
    const { app } = setup({ alertPush });
    expect((await post(app, 'owner', 'report', {})).body.alertPush).toEqual({ mode: 'ALL', updatedAt: null });
  });

  it('lets an owner change the mode, logs it with the existing kind and leaves the sales settings alone', async () => {
    const actionLog = createMemoryAdminActionLog({ now });
    const { app, settings, alertPush, invalidate } = setup({ recordAction: entry => actionLog.record(entry) });
    const info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
    const r = await post(app, 'owner', 'alert-push', { mode: 'PROBLEM_ONLY' });
    expect(r.status).toBe(200);
    expect(r.headers['cache-control']).toContain('no-store');
    expect(r.body).toEqual({ status: 'ok', alertPush: { mode: 'PROBLEM_ONLY', updatedAt: now().toISOString() } });
    expect(await alertPush.read()).toMatchObject({ mode: 'PROBLEM_ONLY', saved: true, version: 1 });
    await post(app, 'owner', 'alert-push', { mode: 'OFF' }).expect(200);
    expect(actionLog.rows().map(row => [row.id, row.kind, row.actorId, row.targetUserId, row.detail])).toEqual([
      ['capacity-alert-push:v1', 'CAPACITY_SETTINGS_SAVE', 'owner', null, { changes: [{ field: 'alertPush.mode', from: 'ALL', to: 'PROBLEM_ONLY' }] }],
      ['capacity-alert-push:v2', 'CAPACITY_SETTINGS_SAVE', 'owner', null, { changes: [{ field: 'alertPush.mode', from: 'PROBLEM_ONLY', to: 'OFF' }] }]]);
    expect(info).toHaveBeenCalledWith('Admin capacity alert push saved', JSON.stringify({ actorId: 'owner', mode: 'OFF', version: 2 }));
    // The global row (sales switches and alert levels) is not written and the sales cache is not cleared.
    expect(await settings.read()).toMatchObject({ saved: false, version: 0, settings: defaultCapacitySettings });
    expect(invalidate).not.toHaveBeenCalled();
  });

  it('answers ok without writing or logging when the mode is unchanged', async () => {
    const actionLog = createMemoryAdminActionLog({ now });
    const { app, alertPush } = setup({ recordAction: entry => actionLog.record(entry) });
    const save = vi.spyOn(alertPush, 'save');
    expect((await post(app, 'owner', 'alert-push', { mode: 'ALL' })).body).toEqual({ status: 'ok', alertPush: { mode: 'ALL', updatedAt: null } });
    expect(save).not.toHaveBeenCalled(); expect(actionLog.rows()).toEqual([]);
  });

  it('refuses a viewer with ADMIN_OWNER_REQUIRED and writes nothing', async () => {
    const actionLog = createMemoryAdminActionLog({ now });
    const { app, alertPush } = setup({ recordAction: entry => actionLog.record(entry) });
    const r = await post(app, 'viewer', 'alert-push', { mode: 'OFF' });
    expect(r.status).toBe(403); expect(r.body).toEqual({ code: 'ADMIN_OWNER_REQUIRED' });
    expect((await alertPush.read()).saved).toBe(false); expect(actionLog.rows()).toEqual([]);
    expect((await post(app, 'customer', 'alert-push', { mode: 'OFF' })).body).toEqual({ code: 'ADMIN_ACCESS_DENIED' });
    const foreign = await request(app).post('/admin/api/capacity/alert-push').set('Authorization', 'Bearer owner').set('Origin', 'https://other.example')
      .set('X-PostDee-Admin', '1').send({ mode: 'OFF' });
    expect(foreign.status).toBe(403); expect(foreign.body).toEqual({ code: 'ADMIN_ORIGIN_REQUIRED' });
    expect((await alertPush.read()).saved).toBe(false);
  });

  it('takes exactly { mode } with a known mode', async () => {
    const { app, alertPush } = setup();
    for (const body of [[], {}, { mode: 'all' }, { mode: 'WATCH_ONLY' }, { mode: null }, { mode: 2 }, { mode: 'OFF', expectedVersion: 0 }, { modes: 'OFF' }]) {
      const r = await post(app, 'owner', 'alert-push', body);
      expect(r.status, JSON.stringify(body)).toBe(400); expect(r.body).toEqual({ code: 'ADMIN_CAPACITY_INVALID' });
    }
    expect((await post(app, 'owner', 'alert-push')).body).toEqual({ code: 'ADMIN_CAPACITY_INVALID' });
    expect((await alertPush.read()).saved).toBe(false);
  });

  it('answers ADMIN_CAPACITY_UNAVAILABLE without details when the store fails, and keeps a save when the log fails', async () => {
    const failing: CapacityAlertPushStore = { read: async () => { throw new Error('db password=secret'); },
      save: async () => { throw new Error('db password=secret'); } };
    const broken = setup({ alertPush: failing });
    for (const [path, body] of [['alert-push', { mode: 'OFF' }], ['report', {}]] as const) {
      const r = await post(broken.app, 'owner', path, body);
      expect(r.status, path).toBe(503); expect(r.body).toEqual({ code: 'ADMIN_CAPACITY_UNAVAILABLE' }); expect(r.text).not.toContain('secret');
    }
    vi.spyOn(console, 'info').mockImplementation(() => undefined);
    const error = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const logless = setup({ recordAction: async () => { throw new Error('log down'); } });
    expect((await post(logless.app, 'owner', 'alert-push', { mode: 'OFF' })).body).toMatchObject({ status: 'ok', alertPush: { mode: 'OFF' } });
    expect((await logless.alertPush.read()).mode).toBe('OFF');
    expect(error).toHaveBeenCalledWith('Admin action log write failed', expect.stringContaining('CAPACITY_SETTINGS_SAVE'));
  });
});
