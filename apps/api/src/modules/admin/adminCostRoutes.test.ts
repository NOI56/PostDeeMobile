import express from 'express';
import request from 'supertest';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { registerAdminConsole } from './adminRoutes.js';
import { createMemoryTrialAccessStore } from './trialAccess.js';
import type { AdminConsoleConfig } from './adminConfig.js';
import { createAdminCostExtension } from './adminCostRoutes.js';
import { createMemoryCostSettingsStore, createMemoryCostUsageSource, type AdminCostSettingsStore, type AdminCostUsageSource } from './adminCostStore.js';
import { costReportNotes, defaultCostSettings, type CostSettings, type CostUsageRow } from './adminCosts.js';
import { createMemoryAdminActionLog, type AdminActionEntry } from './adminActionLog.js';

const config: AdminConsoleConfig = { origin: 'http://localhost:4174', environment: 'LOCAL', ownerUids: ['owner'], viewerUids: ['viewer'],
  firebaseWeb: { apiKey: 'fixture', authDomain: 'fixture.firebaseapp.com', projectId: 'fixture', appId: 'fixture' } };
const now = () => new Date('2026-12-02T08:00:00.000Z');
const rows: CostUsageRow[] = [
  { userId: 'u-basic', email: 'basic@example.com', displayName: null, plan: 'BASIC', active: true, groups: 0, extraSets: 0,
    captionCredits: 4, freeDeliveries: 6, paidDeliveries: 0, uploadBytes: 1024 ** 3, botReplies: 2 },
  { userId: 'u-pro', email: 'pro@example.com', displayName: 'Pro', plan: 'PRO', active: true, groups: 2, extraSets: 1,
    captionCredits: 6, freeDeliveries: 0, paidDeliveries: 9, uploadBytes: 0, botReplies: 0 }
];
const setup = ({ settings = createMemoryCostSettingsStore({ now }), usage = createMemoryCostUsageSource(rows), recordAction }:
  { settings?: AdminCostSettingsStore; usage?: AdminCostUsageSource; recordAction?: (entry: AdminActionEntry) => Promise<void> } = {}) => {
  const app = express(); app.use(express.json());
  const read = vi.spyOn(usage, 'read');
  registerAdminConsole(app, { config, trials: createMemoryTrialAccessStore({ now }), now,
    data: { member: async () => null, view: async () => ({ rows: [] }) },
    extensions: [createAdminCostExtension({ settings, usage, recordAction })],
    authenticate: (req, res, next) => { const id = req.get('authorization')?.replace('Bearer ', '');
      if (!id) { res.sendStatus(401); return; }
      res.locals.authUser = { id, provider: 'firebase', authenticatedAtSeconds: now().getTime() / 1000 };
      next(); } });
  return { app, settings, read };
};
const post = (app: express.Express, role: string, path: string, body: unknown) => request(app)
  .post(`/admin/api/costs/${path}`).set('Authorization', `Bearer ${role}`).set('Origin', config.origin)
  .set('X-PostDee-Admin', '1').send(body as object);
const typed = (): CostSettings => ({ ...structuredClone(defaultCostSettings),
  lines: defaultCostSettings.lines.map(line => ({ ...line, amount: line.id === 'ai' ? 20 : line.id === 'server' ? 1000 : line.id === 'storage' ? 3 : 5,
    currency: line.id === 'server' ? 'THB' : 'USD' })) });
// Spec fields that are always numbers, and those that may be null.
const alwaysNumbers = (body: Record<string, unknown>) => {
  const totals = body.totals as Record<string, unknown>;
  const values = [body.settingsVersion, ...['costThb', 'costUsd', 'fixedCostThb', 'usageCostThb', 'revenueThb', 'profitThb'].map(k => totals[k]),
    ...Object.values(body.members as object), (body.breakEven as Record<string, unknown>).payingNow, body.lossMakingPaying,
    ...['groupsUsed', 'extraGroups', 'freeDeliveries', 'paidDeliveries'].map(k => (body.provider as Record<string, unknown>)[k]),
    ...(body.plans as Record<string, unknown>[]).flatMap(p => [p.members, p.active, p.usageCostThb, p.revenueThb, p.contributionThb]),
    ...(body.top as Record<string, unknown>[]).flatMap(t => ['groups', 'captionCredits', 'freeDeliveries', 'paidDeliveries', 'uploadGb',
      'botReplies', 'usageCostThb', 'revenueThb', 'contributionThb'].map(k => t[k]))];
  return values.every(v => typeof v === 'number' && Number.isFinite(v));
};
afterEach(() => { vi.restoreAllMocks(); });

describe('admin cost and profit routes', () => {
  it('gives an owner the current-month report on starting values', async () => {
    const { app, read } = setup();
    const r = await post(app, 'owner', 'report', {});
    expect(r.status).toBe(200);
    expect(r.headers['cache-control']).toContain('no-store');
    expect(read).toHaveBeenCalledWith({ from: new Date('2026-12-01T00:00:00.000Z'), until: now() }, now());
    expect(Object.keys(r.body)).toEqual(['month', 'currentMonth', 'window', 'asOf', 'checkedAt', 'settings', 'settingsSaved', 'settingsVersion',
      'settingsUpdatedAt', 'missing', 'members', 'totals', 'breakEven', 'provider', 'lines', 'plans', 'top', 'lossMakingPaying', 'notes']);
    expect(r.body).toMatchObject({ month: '2026-12', currentMonth: true,
      window: { from: '2026-12-01T00:00:00.000Z', until: '2026-12-02T08:00:00.000Z', timezone: 'UTC' },
      asOf: '2026-12-02T08:00:00.000Z', checkedAt: '2026-12-02T08:00:00.000Z',
      settings: defaultCostSettings, settingsSaved: false, settingsVersion: 0, settingsUpdatedAt: null,
      missing: ['ai', 'free-posting', 'storage', 'server'], members: { total: 2, active: 2, paying: 1 },
      notes: [...costReportNotes] });
    // Only the provider base (49 USD x 34) is counted until amounts are typed in.
    expect(r.body.totals).toMatchObject({ costThb: 1666, fixedCostThb: 1666, usageCostThb: 0, costPerActiveThb: 833 });
    expect(r.body.provider).toMatchObject({ groupsUsed: 2, includedGroups: 20, baseThb: 1666, extraGroupThb: 68, averagePerGroupThb: 833 });
    expect(r.body.lines.every((l: { amountThb: unknown; perUnitThb: unknown }) => l.amountThb === null && l.perUnitThb === null)).toBe(true);
    expect(r.body.plans.map((p: { plan: string }) => p.plan)).toEqual(['BASIC', 'STARTER', 'PRO', 'BUSINESS']);
    expect(r.body.plans[1]).toMatchObject({ members: 0, usageCostPerMemberThb: null, revenuePerMemberThb: null, contributionPerMemberThb: null });
    expect(alwaysNumbers(r.body)).toBe(true);
  });
  it('reads an earlier month as a whole month', async () => {
    const { app, read } = setup();
    const r = await post(app, 'owner', 'report', { month: '2026-11' });
    expect(r.status).toBe(200);
    expect(r.body).toMatchObject({ month: '2026-11', currentMonth: false,
      window: { from: '2026-11-01T00:00:00.000Z', until: '2026-12-01T00:00:00.000Z', timezone: 'UTC' } });
    expect(read).toHaveBeenCalledWith({ from: new Date('2026-11-01T00:00:00.000Z'), until: new Date('2026-12-01T00:00:00.000Z') }, now());
  });
  it('rejects a bad month without reading usage', async () => {
    const { app, read } = setup();
    for (const month of ['2025-12', '2027-01', '2026-1', '', null, 202611]) {
      const r = await post(app, 'owner', 'report', { month });
      expect(r.status, String(month)).toBe(400); expect(r.body).toEqual({ code: 'ADMIN_FILTER_INVALID' });
    }
    expect((await post(app, 'owner', 'report', [])).body).toEqual({ code: 'ADMIN_FILTER_INVALID' });
    expect(read).not.toHaveBeenCalled();
  });
  it('keeps both routes away from viewers, strangers and signed-out callers', async () => {
    const { app, settings, read } = setup();
    for (const path of ['report', 'settings']) {
      const viewer = await post(app, 'viewer', path, { expectedVersion: 0, settings: typed() });
      expect(viewer.status).toBe(403); expect(viewer.body).toEqual({ code: 'ADMIN_OWNER_REQUIRED' });
      expect((await post(app, 'customer', path, {})).body).toEqual({ code: 'ADMIN_ACCESS_DENIED' });
      expect((await request(app).post(`/admin/api/costs/${path}`).send({})).status).toBe(401);
    }
    expect(read).not.toHaveBeenCalled();
    expect((await settings.read()).version).toBe(0);
  });
  it('saves validated settings, bumps the version and reports with them', async () => {
    const { app } = setup();
    const info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
    const s = typed(); s.lines[0].label = '  AI รายเดือน  ';
    const saved = await post(app, 'owner', 'settings', { expectedVersion: 0, settings: s });
    expect(saved.status).toBe(200);
    expect(saved.body).toEqual({ status: 'ok', settings: { ...s, lines: [{ ...s.lines[0], label: 'AI รายเดือน' }, ...s.lines.slice(1)] },
      settingsVersion: 1, settingsUpdatedAt: now().toISOString() });
    expect(info).toHaveBeenCalledWith('Admin cost settings saved', JSON.stringify({ actorId: 'owner', version: 1 }));
    expect(JSON.stringify(info.mock.calls)).not.toContain('1000');
    const report = await post(app, 'owner', 'report', {});
    expect(report.body).toMatchObject({ settingsSaved: true, settingsVersion: 1, settingsUpdatedAt: now().toISOString(), missing: [] });
    // ai 20 USD = 680, free-posting 5 USD = 170, storage 3 USD = 102 split by usage; server 1000 THB + base 1666 fixed.
    expect(report.body.totals).toMatchObject({ fixedCostThb: 2666, usageCostThb: 952, costThb: 3618 });
    expect(report.body.lines.find((l: { id: string }) => l.id === 'server')).toMatchObject({ amountThb: 1000, amountUsd: 29.41, allocated: 'FIXED' });
    expect(report.body.top.map((m: { userId: string; usageCostThb: number }) => [m.userId, m.usageCostThb])).toEqual([['u-basic', 544], ['u-pro', 408]]);
    expect(alwaysNumbers(report.body)).toBe(true);
    const second = await post(app, 'owner', 'settings', { expectedVersion: 1, settings: { ...s, thbPerUsd: 35 } });
    expect(second.body).toMatchObject({ status: 'ok', settingsVersion: 2 });
  });
  it('refuses a stale version with ADMIN_COSTS_CHANGED and keeps the newer settings', async () => {
    const { app, settings } = setup();
    vi.spyOn(console, 'info').mockImplementation(() => undefined);
    await post(app, 'owner', 'settings', { expectedVersion: 0, settings: typed() }).expect(200);
    for (const expectedVersion of [0, 2]) {
      const stale = await post(app, 'owner', 'settings', { expectedVersion, settings: { ...typed(), thbPerUsd: 40 } });
      expect(stale.status).toBe(409); expect(stale.body).toEqual({ code: 'ADMIN_COSTS_CHANGED' });
    }
    expect(await settings.read()).toMatchObject({ version: 1, settings: { thbPerUsd: 34 } });
  });
  it('rejects invalid bodies with ADMIN_COSTS_INVALID and stores nothing', async () => {
    const { app, settings } = setup();
    const bad: unknown[] = [{}, [], { expectedVersion: 0 }, { settings: typed() }, { expectedVersion: -1, settings: typed() },
      { expectedVersion: 1.5, settings: typed() }, { expectedVersion: '0', settings: typed() }, { expectedVersion: 0, settings: typed(), extra: true },
      { expectedVersion: 0, settings: { ...typed(), thbPerUsd: 0 } }, { expectedVersion: 0, settings: { ...typed(), unknown: 1 } },
      { expectedVersion: 0, settings: { ...typed(), lines: [typed().lines[0], typed().lines[0]] } }];
    for (const body of bad) {
      const r = await post(app, 'owner', 'settings', body);
      expect(r.status, JSON.stringify(body)).toBe(400); expect(r.body).toEqual({ code: 'ADMIN_COSTS_INVALID' });
    }
    expect((await settings.read()).saved).toBe(false);
  });
  it('requires the admin origin and header for the settings write', async () => {
    const { app, settings } = setup();
    for (const r of [request(app).post('/admin/api/costs/settings').set('Authorization', 'Bearer owner').send({ expectedVersion: 0, settings: typed() }),
      request(app).post('/admin/api/costs/settings').set('Authorization', 'Bearer owner').set('Origin', 'https://other.example')
        .set('X-PostDee-Admin', '1').send({ expectedVersion: 0, settings: typed() }),
      request(app).post('/admin/api/costs/settings').set('Authorization', 'Bearer owner').set('Origin', config.origin).send({ expectedVersion: 0, settings: typed() })]) {
      const response = await r;
      expect(response.status).toBe(403); expect(response.body).toEqual({ code: 'ADMIN_ORIGIN_REQUIRED' });
    }
    expect((await settings.read()).saved).toBe(false);
  });
  it('answers ADMIN_COSTS_UNAVAILABLE without details when a store fails', async () => {
    const failingSettings: AdminCostSettingsStore = { read: async () => { throw new Error('db password=secret'); },
      save: async () => { throw new Error('db password=secret'); } };
    const failingUsage: AdminCostUsageSource = { read: async () => { throw new Error('db password=secret'); } };
    for (const stores of [{ settings: failingSettings }, { usage: failingUsage }]) {
      const { app } = setup(stores);
      const r = await post(app, 'owner', 'report', {});
      expect(r.status).toBe(503); expect(r.body).toEqual({ code: 'ADMIN_COSTS_UNAVAILABLE' }); expect(r.text).not.toContain('secret');
    }
    const { app } = setup({ settings: failingSettings });
    const r = await post(app, 'owner', 'settings', { expectedVersion: 0, settings: typed() });
    expect(r.status).toBe(503); expect(r.body).toEqual({ code: 'ADMIN_COSTS_UNAVAILABLE' });
  });
  it('reports an empty service with nulls only where the spec allows them', async () => {
    const { app } = setup({ usage: createMemoryCostUsageSource([]) });
    const r = await post(app, 'owner', 'report', {});
    expect(r.status).toBe(200);
    expect(r.body.members).toEqual({ total: 0, active: 0, paying: 0 });
    expect(r.body.totals).toMatchObject({ costPerMemberThb: null, costPerActiveThb: null, costPerPayingThb: null });
    expect(r.body.breakEven).toEqual({ payingNow: 0, payingNeeded: null, contributionPerPayingThb: null, reason: 'NO_PAYING_MEMBERS' });
    expect(r.body.provider.averagePerGroupThb).toBeNull();
    expect(r.body.top).toEqual([]);
    expect(alwaysNumbers(r.body)).toBe(true);
    expect(r.text).not.toMatch(/NaN|Infinity|undefined/);
  });
  it('logs each saved version without amounts, and nothing for a refused save', async () => {
    const actionLog = createMemoryAdminActionLog({ now });
    const { app } = setup({ recordAction: entry => actionLog.record(entry) });
    const info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
    await post(app, 'owner', 'settings', { expectedVersion: 0, settings: typed() }).expect(200);
    await post(app, 'owner', 'settings', { expectedVersion: 0, settings: typed() }).expect(409);
    await post(app, 'viewer', 'settings', { expectedVersion: 1, settings: typed() }).expect(403);
    await post(app, 'owner', 'settings', { expectedVersion: 1, settings: { ...typed(), thbPerUsd: 35 } }).expect(200);
    expect(actionLog.rows().map(r => [r.id, r.kind, r.actorId, r.targetUserId, r.detail])).toEqual([
      ['cost-settings:v1', 'COST_SETTINGS_SAVE', 'owner', null, { version: 1 }], ['cost-settings:v2', 'COST_SETTINGS_SAVE', 'owner', null, { version: 2 }]]);
    expect(info).toHaveBeenCalledWith('Admin cost settings saved', JSON.stringify({ actorId: 'owner', version: 2 }));
  });
  it('keeps a saved version saved when the log write fails', async () => {
    vi.spyOn(console, 'info').mockImplementation(() => undefined);
    const error = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const { app, settings } = setup({ recordAction: async () => { throw new Error('log down'); } });
    expect((await post(app, 'owner', 'settings', { expectedVersion: 0, settings: typed() })).body).toMatchObject({ status: 'ok', settingsVersion: 1 });
    expect(await settings.read()).toMatchObject({ saved: true, version: 1 });
    expect(error).toHaveBeenCalledWith('Admin action log write failed', expect.stringContaining('COST_SETTINGS_SAVE'));
  });
  it('falls back to starting values when the stored settings no longer validate', async () => {
    const settings = createMemoryCostSettingsStore({ now, initial: { settings: { thbPerUsd: 'old' }, version: 3, updatedBy: 'owner',
      updatedAt: new Date('2026-11-01T00:00:00.000Z') } });
    const { app } = setup({ settings });
    const r = await post(app, 'owner', 'report', {});
    expect(r.body).toMatchObject({ settings: defaultCostSettings, settingsSaved: false, settingsVersion: 3, settingsUpdatedAt: null });
    vi.spyOn(console, 'info').mockImplementation(() => undefined);
    expect((await post(app, 'owner', 'settings', { expectedVersion: 3, settings: typed() })).body).toMatchObject({ settingsVersion: 4 });
  });
});
