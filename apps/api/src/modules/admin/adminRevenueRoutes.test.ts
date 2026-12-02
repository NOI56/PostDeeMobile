import express from 'express';
import request from 'supertest';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { registerAdminConsole } from './adminRoutes.js';
import { createMemoryTrialAccessStore } from './trialAccess.js';
import type { AdminConsoleConfig } from './adminConfig.js';
import { defaultCostSettings, type CostSettings } from './adminCosts.js';
import { createMemoryCostSettingsStore, type AdminCostSettingsStore } from './adminCostStore.js';
import { emptyRevenueSnapshot, revenueReportNotes, type RevenueSnapshot } from './adminRevenue.js';
import { createAdminRevenueExtension } from './adminRevenueRoutes.js';
import { createMemoryRevenueSource, type AdminRevenueSource } from './adminRevenueStore.js';

const config: AdminConsoleConfig = { origin: 'http://localhost:4174', environment: 'LOCAL', ownerUids: ['owner'], viewerUids: ['viewer'],
  firebaseWeb: { apiKey: 'fixture', authDomain: 'fixture.firebaseapp.com', projectId: 'fixture', appId: 'fixture' } };
const now = () => new Date('2026-12-02T08:00:00.000Z');
const snapshot = (asOf: Date): RevenueSnapshot => ({ ...emptyRevenueSnapshot(asOf.toISOString()), members: 4,
  paying: { STARTER: 1, PRO: 1, BUSINESS: 0 }, dueIn7Days: { STARTER: 1, PRO: 0, BUSINESS: 0 }, dueIn30Days: { STARTER: 1, PRO: 1, BUSINESS: 0 },
  dueSoon: [{ userId: 'u-starter', email: 'starter@example.com', displayName: null, plan: 'STARTER', at: '2026-12-04T00:00:00.000Z' }],
  extraSets: { active: [{ boughtSets: 2, members: 1 }], billingIssue: 1, notRenewing: 0, expired30Days: 0 } });
const setup = ({ settings = createMemoryCostSettingsStore({ now }), source = createMemoryRevenueSource(snapshot) }:
  { settings?: AdminCostSettingsStore; source?: AdminRevenueSource } = {}) => {
  const app = express(); app.use(express.json());
  const read = vi.spyOn(source, 'read');
  registerAdminConsole(app, { config, trials: createMemoryTrialAccessStore({ now }), now,
    data: { member: async () => null, view: async () => ({ rows: [] }) },
    extensions: [createAdminRevenueExtension({ source, settings })],
    authenticate: (req, res, next) => { const id = req.get('authorization')?.replace('Bearer ', '');
      if (!id) { res.sendStatus(401); return; }
      res.locals.authUser = { id, provider: 'firebase', authenticatedAtSeconds: now().getTime() / 1000 };
      next(); } });
  return { app, settings, read };
};
const report = (app: express.Express, role: string, body?: unknown) => {
  const r = request(app).post('/admin/api/revenue/report').set('Authorization', `Bearer ${role}`).set('Origin', config.origin)
    .set('X-PostDee-Admin', '1');
  return body === undefined ? r : r.send(body as object);
};
afterEach(() => { vi.restoreAllMocks(); });

describe('admin revenue route', () => {
  it('gives an owner the report on starting prices, read at the request time', async () => {
    const { app, read } = setup();
    const r = await report(app, 'owner', {});
    expect(r.status).toBe(200);
    expect(r.headers['cache-control']).toContain('no-store');
    expect(read).toHaveBeenCalledTimes(1);
    expect(read).toHaveBeenCalledWith(now());
    expect(Object.keys(r.body)).toEqual(['asOf', 'checkedAt', 'settingsSaved', 'prices', 'members', 'monthly', 'plans', 'extraSets',
      'dueSoon', 'lapsed', 'trials', 'notes']);
    expect(r.body).toMatchObject({ asOf: '2026-12-02T08:00:00.000Z', checkedAt: '2026-12-02T08:00:00.000Z', settingsSaved: false,
      prices: { planPriceThb: { STARTER: 199, PRO: 299, BUSINESS: 399 }, vatPercent: 7, storeFeePercent: 15, thbPerUsd: 34 },
      members: { total: 4, paying: 2, payingPercent: 50 }, notes: [...revenueReportNotes] });
    // 199 + 299 plans and 188 for two extra sets; the billing problem is not revenue.
    expect(r.body.monthly).toMatchObject({ grossThb: 686, plansGrossThb: 498, extraSetsGrossThb: 188 });
    expect(r.body.extraSets).toMatchObject({ members: 1, sets: 2, billingIssue: 1 });
    expect(r.body.dueSoon.list).toEqual([{ userId: 'u-starter', email: 'starter@example.com', displayName: null, plan: 'STARTER',
      at: '2026-12-04T00:00:00.000Z', priceThb: 199 }]);
    expect(r.body.plans.map((p: { plan: string }) => p.plan)).toEqual(['STARTER', 'PRO', 'BUSINESS']);
    expect(r.text).not.toMatch(/NaN|Infinity|undefined/);
  });
  it('uses the saved cost settings so both pages agree', async () => {
    const saved: CostSettings = { ...structuredClone(defaultCostSettings), thbPerUsd: 40, vatPercent: 0, storeFeePercent: 50,
      planPriceThb: { STARTER: 100, PRO: 200, BUSINESS: 400 } };
    const settings = createMemoryCostSettingsStore({ now });
    await settings.save({ expectedVersion: 0, settings: saved, actorId: 'owner' });
    const { app } = setup({ settings });
    const r = await report(app, 'owner', {});
    expect(r.body).toMatchObject({ settingsSaved: true,
      prices: { planPriceThb: { STARTER: 100, PRO: 200, BUSINESS: 400 }, vatPercent: 0, storeFeePercent: 50, thbPerUsd: 40 } });
    // Plans 300 + extra sets 188 = 488 gross, half of it net, 244 / 40 = 6.1 USD.
    expect(r.body.monthly).toMatchObject({ grossThb: 488, netThb: 244, netUsd: 6.1, netPerPayingThb: 122, yearlyNetThb: 2928 });
    expect(Object.keys(r.body.prices)).toEqual(['planPriceThb', 'vatPercent', 'storeFeePercent', 'thbPerUsd']);
  });
  it('treats a missing body as an empty filter and refuses anything that is not an object', async () => {
    const { app, read } = setup();
    // The console refuses a POST that is not JSON, so "missing" is an empty JSON request.
    expect((await report(app, 'owner').set('Content-Type', 'application/json')).status).toBe(200);
    expect((await report(app, 'owner', { unused: true })).status).toBe(200);
    read.mockClear();
    for (const body of [[], [{}]]) {
      const r = await report(app, 'owner', body);
      expect(r.status, JSON.stringify(body)).toBe(400); expect(r.body).toEqual({ code: 'ADMIN_FILTER_INVALID' });
    }
    const text = await request(app).post('/admin/api/revenue/report').set('Authorization', 'Bearer owner').set('Origin', config.origin)
      .set('X-PostDee-Admin', '1').set('Content-Type', 'application/json').send('"text"');
    expect(text.status).toBe(400);
    expect(read).not.toHaveBeenCalled();
  });
  it('keeps the report away from viewers, strangers and signed-out callers', async () => {
    const { app, read } = setup();
    const viewer = await report(app, 'viewer', {});
    expect(viewer.status).toBe(403); expect(viewer.body).toEqual({ code: 'ADMIN_OWNER_REQUIRED' });
    expect((await report(app, 'customer', {})).body).toEqual({ code: 'ADMIN_ACCESS_DENIED' });
    expect((await request(app).post('/admin/api/revenue/report').send({})).status).toBe(401);
    expect(read).not.toHaveBeenCalled();
  });
  it('requires the admin origin and header', async () => {
    const { app, read } = setup();
    for (const r of [request(app).post('/admin/api/revenue/report').set('Authorization', 'Bearer owner').send({}),
      request(app).post('/admin/api/revenue/report').set('Authorization', 'Bearer owner').set('Origin', 'https://other.example')
        .set('X-PostDee-Admin', '1').send({}),
      request(app).post('/admin/api/revenue/report').set('Authorization', 'Bearer owner').set('Origin', config.origin).send({})]) {
      const response = await r;
      expect(response.status).toBe(403); expect(response.body).toEqual({ code: 'ADMIN_ORIGIN_REQUIRED' });
    }
    expect(read).not.toHaveBeenCalled();
  });
  it('answers ADMIN_REVENUE_UNAVAILABLE without details when a store fails', async () => {
    const failingSettings: AdminCostSettingsStore = { read: async () => { throw new Error('db password=secret'); },
      save: async () => { throw new Error('db password=secret'); } };
    const failingSource: AdminRevenueSource = { read: async () => { throw new Error('db password=secret'); } };
    for (const stores of [{ settings: failingSettings }, { source: failingSource }]) {
      const { app } = setup(stores);
      const r = await report(app, 'owner', {});
      expect(r.status).toBe(503); expect(r.body).toEqual({ code: 'ADMIN_REVENUE_UNAVAILABLE' }); expect(r.text).not.toContain('secret');
    }
    const broken = createMemoryRevenueSource(asOf => ({ ...snapshot(asOf), members: Number.NaN }));
    const r = await report(setup({ source: broken }).app, 'owner', {});
    expect(r.status).toBe(503); expect(r.body).toEqual({ code: 'ADMIN_REVENUE_UNAVAILABLE' });
  });
  it('reports a service without members with nulls only where the spec allows them', async () => {
    const { app } = setup({ source: createMemoryRevenueSource(asOf => emptyRevenueSnapshot(asOf.toISOString())) });
    const r = await report(app, 'owner', {});
    expect(r.status).toBe(200);
    expect(r.body.members).toEqual({ total: 0, paying: 0, payingPercent: null });
    expect(r.body.monthly).toMatchObject({ netThb: 0, netPerPayingThb: null });
    expect(r.body.trials).toMatchObject({ conversion30DaysPercent: null, conversionEverPercent: null });
    expect(r.text).not.toMatch(/NaN|Infinity|undefined/);
  });
  it('takes the request time as asOf over the one in a fixed memory snapshot', async () => {
    const { app } = setup({ source: createMemoryRevenueSource(emptyRevenueSnapshot('2019-01-01T00:00:00.000Z')) });
    expect((await report(app, 'owner', {})).body.asOf).toBe(now().toISOString());
  });
});
