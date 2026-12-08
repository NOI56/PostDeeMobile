import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';
import { registerAdminConsole } from './adminRoutes.js';
import { AdminError, createMemoryTrialAccessStore } from './trialAccess.js';
import { toCsv } from './adminReports.js';
import type { AdminConsoleConfig } from './adminConfig.js';
import { createMemoryServiceIncidentStore } from '../serviceStatus/serviceIncident.js';
import { createMemorySupportChatStore } from '../supportChat/supportChat.js';
import { createMemorySupportBotSettingsStore } from '../supportBot/supportBot.js';
import { createAdminExtensions, type AdminApiExtension } from './adminExtensions.js';
import { createMemoryAdminActionLog, type AdminActionRecorder } from './adminActionLog.js';
import { createMemoryCapacitySettingsStore } from '../capacity/capacitySettingsStore.js';
import { createMemorySalesCountsReader, createPlanSalesService } from '../capacity/planSales.js';

const config: AdminConsoleConfig = { origin: 'http://localhost:4174', environment: 'LOCAL', ownerUids: ['owner'], viewerUids: ['viewer'],
  firebaseWeb: { apiKey: 'fixture', authDomain: 'fixture.firebaseapp.com', projectId: 'fixture', appId: 'fixture' } };
const member = { id: 'member', email: 'mali@example.com', displayName: 'Mali', paidPlan: 'BASIC' };
const now = () => new Date('2026-10-18T00:00:00Z');
const setup = (enabled = true, botProvider: 'off' | 'mock' | 'openai' = 'openai', extensions?: AdminApiExtension[], actionLog?: AdminActionRecorder) => {
  const app = express(); app.use(express.json());
  const trials = createMemoryTrialAccessStore({ now });
  const incidents = createMemoryServiceIncidentStore({ now });
  const support = createMemorySupportChatStore({ now });
  const notifySupportReply = vi.fn(async (_userId: string) => undefined);
  const botSettings = createMemorySupportBotSettingsStore({ now });
  const view = vi.fn(async () => ({ rows: [member], total: 1,
    asOf: '2026-10-17T23:59:59.000Z', summary: { memberCount: 1, captionRequests: 0, editMinutes: 0,
      quotaPostUnits: 0, refundedPostUnits: 0, postUnits: 0, livePostUnits: 0, draftPostUnits: 0, otherDeliveredPostUnits: 0,
      failedPostUnits: 0, pendingPostUnits: 0, estimatedUsd: null } }));
  registerAdminConsole(app, { config: enabled ? config : undefined, trials, now, incidents, support, notifySupportReply,
    supportBot: { provider: botProvider, settings: botSettings },
    signals: { read: async () => ({ configured: true, checkedAt: now().toISOString(), failed: false,
      signals: [{ key: 'uploads' as const, label: 'การอัปโหลดวิดีโอ', lastSeen: now().toISOString(),
        issues: [{ shortId: 'API-3', title: 'Error: upload', permalink: 'https://postdee.sentry.io/issues/3/', lastSeen: now().toISOString(), count: 4 }] }] }) },
    data: { member: async id => id === member.id ? member : null, view }, extensions, actionLog,
    authenticate: (req, res, next) => { const id = req.get('authorization')?.replace('Bearer ', '');
      if (!id) { res.sendStatus(401); return; }
      res.locals.authUser = { id: id === 'old-owner' ? 'owner' : id, provider: id === 'mock-owner' ? 'mock' : 'firebase', authenticatedAtSeconds: id === 'old-owner' ? 1 : now().getTime() / 1000 };
      next(); }
  }); return { app, trials, view, incidents, support, notifySupportReply, botSettings };
};
const adminPost = (app: express.Express, role: string, path: string, body: Record<string, unknown>) => request(app)
  .post(`/admin/api/${path}`).set('Authorization', `Bearer ${role}`).set('Origin', config.origin)
  .set('X-PostDee-Admin', '1').send(body);
const chatId = (n: number) => `7d1f9c3a-2b4e-4c8a-9f10-${String(n).padStart(12, '0')}`;
const incident = { action: 'CREATE', id: '0f7c2a51-3b8d-4e7a-9c1f-5d2e6b8a9c01', title: 'TikTok ส่งช้า',
  message: 'ทีมงานกำลังตรวจสอบ', platforms: ['TIKTOK'], stage: 'INVESTIGATING' };
const postIncident = (app: express.Express, role: string, body: Record<string, unknown> = incident) => request(app)
  .post('/admin/api/incidents').set('Authorization', `Bearer ${role}`).set('Origin', config.origin)
  .set('X-PostDee-Admin', '1').send(body);
const command = { requestId: '54ce1fea-78bc-4c8e-a4e2-01bed4234420', userId: 'member', expectedEmail: 'mali@example.com',
  action: 'GRANT', plan: 'PRO', days: 7, expectedVersion: 0, reason: 'ทดลองลูกค้า' };
const post = (app: express.Express, role: string, body = command) => request(app).post('/admin/api/trials')
  .set('Authorization', `Bearer ${role}`).set('Origin', config.origin).set('X-PostDee-Admin', '1').send(body);
describe('private administrator console', () => {
  it('accepts the additive Business trial plan through the owner-only schema', async () => {
    const { app, trials } = setup();
    await post(app, 'owner', { ...command, plan: 'BUSINESS' }).expect(200);
    expect(await trials.find('member')).toMatchObject({ plan: 'BUSINESS', version: 1 });
    await post(app, 'viewer', { ...command, plan: 'BUSINESS' }).expect(403);
  });

  it('is absent by default', async () => {
    const { app } = setup(false); expect((await request(app).get('/admin')).status).toBe(404);
    expect((await post(app, 'owner')).status).toBe(404);
  });
  it('rejects ordinary users and viewer writes without touching trials', async () => {
    const { app, trials } = setup();
    expect((await post(app, 'customer')).status).toBe(403);
    expect((await post(app, 'viewer')).status).toBe(403);
    expect(await trials.history()).toHaveLength(0);
  });
  it('allows viewer reads but sends private no-store data', async () => {
    const { app } = setup();
    const r = await request(app).post('/admin/api/view').set('Authorization', 'Bearer viewer')
      .set('Origin', config.origin).set('X-PostDee-Admin', '1').send({ view: 'members' });
    expect(r.status).toBe(200); expect(r.headers['cache-control']).toContain('no-store');
    expect(r.body.rows[0].email).toBe(member.email);
  });
  it('returns only the pending support count to authenticated owners and viewers', async () => {
    const { app, support, view, notifySupportReply } = setup();
    const count = vi.spyOn(support, 'countWaitingForTeam').mockResolvedValue(6);
    for (const role of ['owner', 'viewer']) {
      const r = await request(app).get('/admin/api/support/pending-count').set('Authorization', `Bearer ${role}`);
      expect(r.status).toBe(200); expect(r.headers['cache-control']).toContain('private, no-store');
      expect(r.body).toEqual({ count: 6, checkedAt: now().toISOString() });
    }
    expect((await request(app).get('/admin/api/support/pending-count')).status).toBe(401);
    expect((await request(app).get('/admin/api/support/pending-count').set('Authorization', 'Bearer customer')).status).toBe(403);
    expect(count).toHaveBeenCalledTimes(2); expect(view).not.toHaveBeenCalled(); expect(notifySupportReply).not.toHaveBeenCalled();
  });
  it('does not misreport an unavailable pending count as zero or leak store errors', async () => {
    const { app, support } = setup();
    vi.spyOn(support, 'countWaitingForTeam').mockRejectedValue(new Error('private storage detail'));
    const r = await request(app).get('/admin/api/support/pending-count').set('Authorization', 'Bearer owner');
    expect(r.status).toBe(503); expect(r.body).toEqual({ code: 'ADMIN_SUPPORT_UNAVAILABLE' });
    expect(r.text).not.toContain('private storage detail');
  });
  it('requires the same origin and explicit JSON admin request header', async () => {
    const { app, trials } = setup();
    const r = await request(app).post('/admin/api/trials').set('Authorization', 'Bearer owner')
      .set('Origin', 'https://other.example').set('X-PostDee-Admin', '1').send(command);
    expect(r.status).toBe(403);
    expect((await request(app).post('/admin/api/trials').set('Authorization', 'Bearer owner').send(command)).status).toBe(403);
    expect(await trials.history()).toHaveLength(0);
  });
  it('binds the reviewed identity, audits once, and rejects stale or altered replays', async () => {
    const { app, trials } = setup();
    expect((await post(app, 'owner', { ...command, expectedEmail: 'other@example.com' })).status).toBe(409);
    expect((await post(app, 'owner')).status).toBe(200);
    expect((await post(app, 'owner')).status).toBe(200);
    expect((await post(app, 'owner', { ...command, days: 14 })).status).toBe(409);
    expect((await post(app, 'owner', { ...command, requestId: 'd6a5b748-6088-48fb-9116-d92459d0b00e' })).status).toBe(409);
    expect(await trials.history()).toHaveLength(1);
  });
  it('never accepts browser supplied actor roles or unsupported grant durations', async () => {
    const { app, trials } = setup();
    expect((await post(app, 'customer', { ...command, actorId: 'owner' } as typeof command)).status).toBe(403);
    expect((await post(app, 'owner', { ...command, days: 999 })).status).toBe(400);
    expect(await trials.history()).toHaveLength(0);
  });
  it('serves a restrictive CSP and only public Firebase configuration', async () => {
    const { app } = setup(); const page = await request(app).get('/admin');
    expect(page.status).toBe(200); expect(page.headers['content-security-policy']).toContain("object-src 'none'");
    const scriptSources = String(page.headers['content-security-policy']).split(';')
      .find(directive => directive.trim().startsWith('script-src '))!.trim().split(/\s+/).slice(1);
    // Firebase's popup resolver loads Google's api.js before opening the sign-in window.
    expect(scriptSources).toContain('https://apis.google.com');
    for (const unsafe of ['*', "'unsafe-inline'", "'unsafe-eval'"]) expect(scriptSources).not.toContain(unsafe);
    const boot = await request(app).get('/admin/config');
    expect(boot.body).not.toHaveProperty('ownerUids'); expect(boot.body).not.toHaveProperty('viewerUids');
  });
  it('requires recent owner authentication and never writes as a mock principal', async () => {
    const { app, trials } = setup();
    expect((await post(app, 'old-owner')).status).toBe(401);
    expect((await post(app, 'mock-owner')).status).toBe(403);
    expect((await request(app).get('/admin/api/session')).status).toBe(401);
    expect(await trials.history()).toHaveLength(0);
  });
  it('rejects rolled dates and reversed date windows', async () => {
    const { app } = setup();
    for (const dates of [{from:'2026-02-31'}, {from:'2026-10-20',through:'2026-10-18'}]) {
      const r = await request(app).post('/admin/api/view').set('Authorization','Bearer owner')
        .set('Origin',config.origin).set('X-PostDee-Admin','1').send({view:'posts',...dates});
      expect(r.status).toBe(400);
    }
  });
  it('validates report scope before accessing data and preserves snapshot metadata', async () => {
    const { app, view } = setup();
    const read = (body: Record<string, unknown>) => request(app).post('/admin/api/view')
      .set('Authorization', 'Bearer viewer').set('Origin', config.origin).set('X-PostDee-Admin', '1').send(body);
    for (const reportScope of ['PAID_ONLY', 1, {}, null]) {
      expect((await read({ view: 'reports', reportScope })).status).toBe(400);
    }
    expect(view).not.toHaveBeenCalled();
    const response = await read({ view: 'reports', reportScope: 'ALL_ACCOUNTS', from: '2026-10-01', through: '2026-10-18' });
    expect(response.status).toBe(200);
    expect(response.body).toMatchObject({ total: 1, asOf: '2026-10-17T23:59:59.000Z',
      checkedAt: now().toISOString(), summary: { memberCount: 1 } });
    expect(view).toHaveBeenCalledWith('reports', expect.objectContaining({ reportScope: 'ALL_ACCOUNTS',
      from: new Date('2026-10-01T00:00:00Z'), until: new Date('2026-10-19T00:00:00Z') }));
    expect((await read({ view: 'reports', reportScope: 'LATEST_TRIAL', csv: true })).headers['content-disposition'])
      .toContain('postdee-trial-report.csv');
    expect((await read({ view: 'reports', reportScope: 'ALL_ACCOUNTS', csv: true })).headers['content-disposition'])
      .toContain('postdee-usage-report.csv');
    expect((await read({ view: 'reports', csv: true })).headers['content-disposition'])
      .toContain('postdee-trial-report.csv');
  });
  it('lets owners publish and update service notices while viewers only read them', async () => {
    const { app, incidents, view } = setup();
    expect((await postIncident(app, 'viewer')).status).toBe(403);
    expect((await postIncident(app, 'customer')).status).toBe(403);
    expect(await incidents.active()).toEqual([]);
    const created = await postIncident(app, 'owner');
    expect(created.status).toBe(200);
    expect(created.body.incident).toMatchObject({ id: incident.id, version: 1, createdBy: 'owner', stage: 'INVESTIGATING' });
    expect((await postIncident(app, 'owner')).body.incident).toEqual(created.body.incident);
    const resolved = await postIncident(app, 'owner', { ...incident, action: 'UPDATE', expectedVersion: 1, stage: 'RESOLVED' });
    expect(resolved.body.incident).toMatchObject({ version: 2, resolvedAt: now().toISOString() });
    expect((await postIncident(app, 'owner', { ...incident, action: 'UPDATE', expectedVersion: 1 })).body.code).toBe('ADMIN_INCIDENT_RESOLVED');
    const read = await request(app).post('/admin/api/view').set('Authorization', 'Bearer viewer')
      .set('Origin', config.origin).set('X-PostDee-Admin', '1').send({ view: 'incidents' });
    expect(read.status).toBe(200);
    expect(read.body).toMatchObject({ rows: [{ id: incident.id, stage: 'RESOLVED' }], checkedAt: now().toISOString(),
      signals: { configured: true, signals: [{ key: 'uploads', issues: [{ shortId: 'API-3' }] }] } });
    expect(view).not.toHaveBeenCalled();
  });
  // The optional English version (2026-12-08) is stored with the notice and
  // shown back to the console so an edit keeps it.
  it('stores an optional English version of a service notice', async () => {
    const { app, incidents } = setup();
    const english = { titleEn: 'TikTok posts are slow', messageEn: 'We are checking.' };
    const created = await postIncident(app, 'owner', { ...incident, ...english });
    expect(created.status).toBe(200);
    expect(created.body.incident).toMatchObject({ id: incident.id, version: 1, ...english });
    expect((await incidents.active())[0]).toMatchObject(english);
    const read = await request(app).post('/admin/api/view').set('Authorization', 'Bearer viewer')
      .set('Origin', config.origin).set('X-PostDee-Admin', '1').send({ view: 'incidents' });
    expect(read.body.rows[0]).toMatchObject({ id: incident.id, ...english });
    const updated = await postIncident(app, 'owner', { ...incident, action: 'UPDATE', expectedVersion: 1, stage: 'IDENTIFIED',
      titleEn: '', messageEn: '' });
    expect(updated.body.incident).toMatchObject({ version: 2, titleEn: null, messageEn: null });
  });
  it('validates service notice commands before writing', async () => {
    const { app, incidents } = setup();
    for (const body of [{ ...incident, id: 'not-a-uuid' }, { ...incident, action: 'DELETE' }, { ...incident, title: 'x' },
      { ...incident, action: 'UPDATE' }, { ...incident, action: 'UPDATE', expectedVersion: -1 }, { ...incident, platforms: ['MYSPACE'] },
      { ...incident, titleEn: 'English title only' }, { ...incident, titleEn: 'x', messageEn: 'We are checking.' }]) {
      expect((await postIncident(app, 'owner', body)).status).toBe(400);
    }
    const csv = await request(app).post('/admin/api/view').set('Authorization', 'Bearer owner')
      .set('Origin', config.origin).set('X-PostDee-Admin', '1').send({ view: 'incidents', csv: true });
    expect(csv.status).toBe(400);
    expect(await incidents.active()).toEqual([]);
  });
  it('lets owners and viewers read and answer support chats, notifying the member', async () => {
    const { app, support, notifySupportReply } = setup();
    await support.postFromMember({ userId: 'member', id: chatId(1), body: 'โพสต์ไม่ขึ้น' });
    expect((await adminPost(app, 'customer', 'support/reply', { userId: 'member', id: chatId(2), body: 'x' })).status).toBe(403);
    const list = await adminPost(app, 'viewer', 'view', { view: 'support', status: 'WAITING_TEAM' });
    expect(list.status).toBe(200);
    expect(list.body.rows).toMatchObject([{ userId: 'member', status: 'WAITING_TEAM', lastPreview: 'โพสต์ไม่ขึ้น' }]);
    const reply = await adminPost(app, 'viewer', 'support/reply', { userId: 'member', id: chatId(2), body: 'ทีมงานกำลังดูให้ครับ' });
    expect(reply.status).toBe(200);
    expect(reply.body.message).toMatchObject({ sender: 'TEAM', byYou: true });
    expect(reply.body.message).not.toHaveProperty('authorId');
    expect(notifySupportReply).toHaveBeenCalledWith('member');
    expect((await adminPost(app, 'viewer', 'support/reply', { userId: 'member', id: chatId(2), body: 'ทีมงานกำลังดูให้ครับ' })).status).toBe(200);
    expect(notifySupportReply).toHaveBeenCalledTimes(1);
    const thread = await adminPost(app, 'owner', 'support/thread', { userId: 'member' });
    expect(thread.status).toBe(200);
    expect(thread.body).toMatchObject({ thread: { status: 'WAITING_MEMBER' }, member: { email: member.email }, hasEarlier: false });
    expect(thread.body.messages.map((m: { sender: string; byYou: boolean }) => [m.sender, m.byYou])).toEqual([['MEMBER', false], ['TEAM', false]]);
  });
  it('closes only the conversation the administrator saw and validates chat commands', async () => {
    const { app, support, notifySupportReply } = setup();
    await support.postFromMember({ userId: 'member', id: chatId(1), body: 'ช่วยด้วย' });
    expect((await adminPost(app, 'owner', 'support/close', { userId: 'member', lastMessageId: chatId(9) })).body.code).toBe('ADMIN_SUPPORT_THREAD_CHANGED');
    expect((await adminPost(app, 'viewer', 'support/close', { userId: 'member', lastMessageId: chatId(1) })).body.thread.status).toBe('CLOSED');
    for (const [path, body] of [['support/reply', { userId: 'member', id: 'bad', body: 'x' }], ['support/reply', { userId: 'member', id: chatId(3), body: ' ' }],
      ['support/thread', { userId: '' }], ['support/close', { userId: 'member' }], ['view', { view: 'support', status: 'OPEN' }]] as const) {
      expect((await adminPost(app, 'owner', path, body)).status).toBe(400);
    }
    expect((await adminPost(app, 'owner', 'support/reply', { userId: 'nobody', id: chatId(4), body: 'สวัสดี' })).status).toBe(404);
    expect((await adminPost(app, 'owner', 'support/thread', { userId: 'nobody' })).status).toBe(404);
    expect(notifySupportReply).not.toHaveBeenCalled();
  });
  it('lets only owners switch Dot on, and only when a provider is configured', async () => {
    const { app, botSettings } = setup();
    expect((await adminPost(app, 'viewer', 'support/bot-settings', { enabled: true })).status).toBe(403);
    expect((await adminPost(app, 'owner', 'support/bot-settings', { enabled: 'yes' })).status).toBe(400);
    const on = await adminPost(app, 'owner', 'support/bot-settings', { enabled: true });
    expect(on.body.bot).toEqual({ provider: 'openai', enabled: true, updatedAt: now().toISOString() });
    expect(await botSettings.read()).toMatchObject({ enabled: true, updatedBy: 'owner' });
    expect((await adminPost(app, 'viewer', 'view', { view: 'support' })).body.bot).toMatchObject({ provider: 'openai', enabled: true });
    const unconfigured = setup(true, 'off');
    expect((await adminPost(unconfigured.app, 'owner', 'support/bot-settings', { enabled: true })).body.code).toBe('ADMIN_SUPPORT_BOT_UNCONFIGURED');
    expect((await adminPost(unconfigured.app, 'owner', 'support/bot-settings', { enabled: false })).status).toBe(200);
  });
  it('lets any administrator switch Dot off or on for one conversation', async () => {
    const { app, support } = setup();
    await support.postFromMember({ userId: 'member', id: chatId(1), body: 'ช่วยด้วย' });
    expect((await adminPost(app, 'viewer', 'support/thread-bot', { userId: 'member', enabled: false })).body.thread.botEnabled).toBe(false);
    expect((await adminPost(app, 'owner', 'support/thread-bot', { userId: 'member', enabled: true })).body.thread.botEnabled).toBe(true);
    expect((await adminPost(app, 'owner', 'support/thread-bot', { userId: 'nobody', enabled: true })).status).toBe(404);
    expect((await adminPost(app, 'owner', 'support/thread-bot', { userId: 'member' })).status).toBe(400);
  });
  it('serves only existing admin scripts and styles from the web folder', async () => {
    const { app } = setup();
    const script = await request(app).get('/admin/assets/admin.js');
    expect(script.status).toBe(200); expect(script.headers['content-type']).toContain('text/javascript');
    expect(script.text).toContain('PostDeeAdminPages');
    const style = await request(app).get('/admin/assets/admin.css');
    expect(style.status).toBe(200); expect(style.headers['content-type']).toContain('text/css');
    expect((await request(app).get('/admin/assets/anuphan-regular.ttf')).headers['content-type']).toContain('font/ttf');
    for (const name of ['admin-doesnotexist.js', 'admin-missing.css', '..%2Fadmin.js', '..%2F..%2Fpackage.json', '%2E%2E%2Fadmin.js',
      'admin.js.map', 'admin-UPPER.js', 'admin-two-parts.js', 'admin.html', 'admin.ts', 'package.json', 'adminRoutes.ts']) {
      expect((await request(app).get(`/admin/assets/${name}`)).status, name).toBe(404);
    }
  });
  it('composes the cost extension for the server, on memory stores without a database', async () => {
    const extensions = createAdminExtensions({ now });
    // Cost, revenue, growth, health, capacity, notes, history and the member directory.
    expect(extensions).toHaveLength(8);
    const { app } = setup(true, 'openai', extensions);
    const r = await adminPost(app, 'owner', 'costs/report', {});
    expect(r.status).toBe(200);
    expect(r.body).toMatchObject({ month: '2026-10', settingsSaved: false, settingsVersion: 0, members: { total: 0, active: 0, paying: 0 } });
  });
  it('composes the revenue, growth and health reports for the server, empty without a database', async () => {
    const { app } = setup(true, 'openai', createAdminExtensions({ now }));
    const asOf = now().toISOString();
    const revenue = await adminPost(app, 'owner', 'revenue/report', {});
    expect(revenue.status).toBe(200);
    expect(revenue.body).toMatchObject({ asOf, settingsSaved: false, members: { total: 0, paying: 0, payingPercent: null },
      monthly: { grossThb: 0, netThb: 0 } });
    expect((await adminPost(app, 'viewer', 'revenue/report', {})).body).toEqual({ code: 'ADMIN_OWNER_REQUIRED' });
    for (const days of [30, 90]) {
      const growth = await adminPost(app, 'viewer', 'growth/report', { days });
      expect(growth.status).toBe(200);
      expect(growth.body).toMatchObject({ asOf, days, totals: { signedUp: 0 }, seriesTotals: { signups: 0, posts: 0, deliveries: 0, captions: 0 } });
      expect(growth.body.series).toHaveLength(days); expect(growth.body.weeks).toHaveLength(8);
    }
    const health = await adminPost(app, 'viewer', 'health/report', {});
    expect(health.status).toBe(200);
    expect(health.body).toMatchObject({ asOf, overall: { level: 'OK', watch: 0, problem: 0 }, failureReasons: [] });
    expect(health.body.checks).toHaveLength(10);
    expect(health.body.checks.every((check: { level: string }) => check.level === 'OK')).toBe(true);
  });
  it('composes the capacity page on memory stores without a database, logging saves to the shared log', async () => {
    const actionLog = createMemoryAdminActionLog({ now });
    const { app } = setup(true, 'openai', createAdminExtensions({ now, actionLog }), actionLog);
    const page = await adminPost(app, 'viewer', 'capacity/report', {});
    expect(page.status).toBe(200);
    expect(page.body).toMatchObject({ settingsSaved: false, settingsVersion: 0, report: null, extraAccountSets: { mode: 'OPEN' } });
    expect(page.body.plans.map((p: { paying: number }) => p.paying)).toEqual([0, 0, 0]);
    const settings = { ...page.body.settings, sales: { ...page.body.settings.sales, PRO: { mode: 'CLOSED', cap: null } } };
    expect((await adminPost(app, 'viewer', 'capacity/settings', { expectedVersion: 0, settings })).body).toEqual({ code: 'ADMIN_OWNER_REQUIRED' });
    const info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
    try { await adminPost(app, 'owner', 'capacity/settings', { expectedVersion: 0, settings }).expect(200); } finally { info.mockRestore(); }
    expect((await adminPost(app, 'viewer', 'capacity/report', {})).body.plans[1]).toMatchObject({ plan: 'PRO', mode: 'CLOSED' });
    expect(actionLog.rows().map(r => r.kind)).toEqual(['CAPACITY_SETTINGS_SAVE']);
  });
  it('uses the capacity store, sales service and report the server passes, on the capacity and health pages', async () => {
    const store = createMemoryCapacitySettingsStore({ now });
    const planSales = createPlanSalesService({ settings: store, now,
      readCounts: createMemorySalesCountsReader({ paying: { STARTER: 0, PRO: 3, BUSINESS: 0 }, trials: { STARTER: 0, PRO: 0, BUSINESS: 0 } }) });
    const invalidate = vi.spyOn(planSales, 'invalidate');
    const readReport = vi.fn(async (at: Date) => ({ checkedAt: at.toISOString(), windowHours: 24 as const, checks: [
      { id: 'credits:FREE', kind: 'FREE_CREDITS' as const, platform: null, provider: 'FREE' as const, plan: null, value: 18, attempts: null,
        watchAt: 16, problemAt: 20, level: 'WATCH' as const, lastSentLevel: null, lastSentAt: null }] }));
    const { app } = setup(true, 'openai', createAdminExtensions({ now, capacity: { settings: store, planSales, readReport } }));
    const page = await adminPost(app, 'owner', 'capacity/report', {});
    expect(page.body.plans[1]).toMatchObject({ plan: 'PRO', paying: 3 });
    expect(page.body.report.checks).toHaveLength(1);
    const info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
    try { await adminPost(app, 'owner', 'capacity/settings', { expectedVersion: 0, settings: page.body.settings }).expect(200); } finally { info.mockRestore(); }
    expect(invalidate).toHaveBeenCalledTimes(1);
    expect((await store.read()).version).toBe(1);
    const health = await adminPost(app, 'viewer', 'health/report', {});
    expect(health.body.checks).toHaveLength(11);
    expect(health.body.checks[10]).toMatchObject({ id: 'capacity:credits:FREE', level: 'WATCH' });
    expect(readReport).toHaveBeenCalledWith(now());
  });
  it('shares the cost page prices with the revenue report', async () => {
    const { app } = setup(true, 'openai', createAdminExtensions({ now }));
    const costs = (await adminPost(app, 'owner', 'costs/report', {})).body;
    const before = (await adminPost(app, 'owner', 'revenue/report', {})).body;
    expect(before.settingsSaved).toBe(false);
    expect(before.prices.planPriceThb).toEqual(costs.settings.planPriceThb);
    const settings = { ...costs.settings, planPriceThb: { ...costs.settings.planPriceThb, PRO: costs.settings.planPriceThb.PRO + 100 }, vatPercent: 10 };
    const saved = await adminPost(app, 'owner', 'costs/settings', { expectedVersion: 0, settings });
    expect(saved.status).toBe(200);
    const after = (await adminPost(app, 'owner', 'revenue/report', {})).body;
    expect(after.settingsSaved).toBe(true);
    expect(after.prices).toMatchObject({ planPriceThb: settings.planPriceThb, vatPercent: 10 });
  });
  describe('admin action log', () => {
    it('logs a service notice create once, even when the create is replayed, and each later version', async () => {
      const actionLog = createMemoryAdminActionLog({ now });
      const { app } = setup(true, 'openai', undefined, actionLog);
      await postIncident(app, 'owner').expect(200);
      await postIncident(app, 'owner').expect(200);
      await postIncident(app, 'owner', { ...incident, action: 'UPDATE', expectedVersion: 1, stage: 'MONITORING', platforms: ['TIKTOK', 'THREADS'] }).expect(200);
      // A replayed update returns the stored version and is not logged again.
      await postIncident(app, 'owner', { ...incident, action: 'UPDATE', expectedVersion: 1, stage: 'MONITORING', platforms: ['TIKTOK', 'THREADS'] }).expect(200);
      await postIncident(app, 'owner', { ...incident, action: 'UPDATE', expectedVersion: 2, stage: 'RESOLVED' }).expect(200);
      await postIncident(app, 'viewer').expect(403);
      expect(actionLog.rows().map(r => [r.id, r.kind, r.actorId, r.targetUserId, r.detail])).toEqual([
        [`incident-create:${incident.id}`, 'INCIDENT_CREATE', 'owner', null, { incidentId: incident.id, title: incident.title, stage: 'INVESTIGATING', platforms: ['TIKTOK'] }],
        [`incident:${incident.id}:v2`, 'INCIDENT_UPDATE', 'owner', null, { incidentId: incident.id, title: incident.title, stage: 'MONITORING', platforms: ['TIKTOK', 'THREADS'] }],
        [`incident:${incident.id}:v3`, 'INCIDENT_RESOLVE', 'owner', null, { incidentId: incident.id, title: incident.title, stage: 'RESOLVED', platforms: ['TIKTOK'] }]]);
    });
    it('logs nothing for a refused notice or Dot switch', async () => {
      const actionLog = createMemoryAdminActionLog({ now });
      const { app } = setup(true, 'off', undefined, actionLog);
      await postIncident(app, 'owner', { ...incident, title: 'x' }).expect(400);
      await adminPost(app, 'owner', 'support/bot-settings', { enabled: true }).expect(409);
      await adminPost(app, 'viewer', 'support/bot-settings', { enabled: false }).expect(403);
      expect(actionLog.rows()).toEqual([]);
    });
    it('logs each Dot switch', async () => {
      const actionLog = createMemoryAdminActionLog({ now });
      const { app } = setup(true, 'openai', undefined, actionLog);
      await adminPost(app, 'owner', 'support/bot-settings', { enabled: true }).expect(200);
      await adminPost(app, 'owner', 'support/bot-settings', { enabled: false }).expect(200);
      expect(actionLog.rows().map(r => [r.kind, r.actorId, r.detail])).toEqual([
        ['SUPPORT_BOT_SWITCH', 'owner', { enabled: true }], ['SUPPORT_BOT_SWITCH', 'owner', { enabled: false }]]);
    });
    it('keeps a completed notice or Dot switch successful when the log write fails', async () => {
      const error = vi.spyOn(console, 'error').mockImplementation(() => undefined);
      try {
        const { app, incidents, botSettings } = setup(true, 'openai', undefined, { record: async () => { throw new Error('log down'); } });
        expect((await postIncident(app, 'owner')).body.incident).toMatchObject({ id: incident.id, version: 1 });
        expect(await incidents.active()).toHaveLength(1);
        await adminPost(app, 'owner', 'support/bot-settings', { enabled: true }).expect(200);
        expect(await botSettings.read()).toMatchObject({ enabled: true });
        expect(error).toHaveBeenCalledWith('Admin action log write failed', expect.stringContaining('INCIDENT_CREATE'));
        expect(error).toHaveBeenCalledWith('Admin action log write failed', expect.stringContaining('SUPPORT_BOT_SWITCH'));
      } finally { error.mockRestore(); }
    });
    it('shares one action log between notes, history and the cost page when no database is configured', async () => {
      const actionLog = createMemoryAdminActionLog({ now });
      const { app } = setup(true, 'openai', createAdminExtensions({ now, actionLog }), actionLog);
      const noteId = '3c9d0e21-7a4b-4c5d-8e6f-000000000001';
      await adminPost(app, 'viewer', 'notes/add', { id: noteId, userId: 'member', body: 'โทรกลับ' }).expect(200);
      expect((await adminPost(app, 'viewer', 'notes/list', { userId: 'member' })).body.notes).toHaveLength(1);
      const costs = (await adminPost(app, 'owner', 'costs/report', {})).body;
      await adminPost(app, 'owner', 'costs/settings', { expectedVersion: 0, settings: costs.settings }).expect(200);
      await adminPost(app, 'owner', 'support/bot-settings', { enabled: true }).expect(200);
      const history = await adminPost(app, 'viewer', 'history/list', {});
      expect(history.status).toBe(200);
      expect(history.body.rows.map((r: { kind: string }) => r.kind).sort()).toEqual(['COST_SETTINGS_SAVE', 'MEMBER_NOTE_ADD', 'SUPPORT_BOT_SWITCH']);
    });
    it('composes the member directory: empty search without a database, export owner-only and logged before the file', async () => {
      const actionLog = createMemoryAdminActionLog({ now });
      const { app } = setup(true, 'openai', createAdminExtensions({ now, actionLog }), actionLog);
      const search = await adminPost(app, 'viewer', 'directory/search', {});
      expect(search.status).toBe(200);
      expect(search.body).toMatchObject({ rows: [], total: 0, totalCapped: false });
      expect((await adminPost(app, 'viewer', 'directory/export', {})).body).toEqual({ code: 'ADMIN_OWNER_REQUIRED' });
      expect((await adminPost(app, 'old-owner', 'directory/export', {})).body).toEqual({ code: 'ADMIN_REAUTH_REQUIRED' });
      const file = await adminPost(app, 'owner', 'directory/export', { plan: 'PRO' });
      expect(file.status).toBe(200);
      expect(file.headers['content-type']).toMatch(/^text\/csv/);
      expect(actionLog.rows().map(r => [r.kind, r.actorId, r.detail])).toEqual([['MEMBER_EXPORT', 'owner', { rows: 0, filters: { plan: 'PRO' } }]]);
      const history = await adminPost(app, 'viewer', 'history/list', { category: 'EXPORT' });
      expect(history.body.rows.map((r: { kind: string }) => r.kind)).toEqual(['MEMBER_EXPORT']);
    });
    it('answers notes and history with empty memory stores when no database or log is given', async () => {
      const { app } = setup(true, 'openai', createAdminExtensions({ now }));
      expect((await adminPost(app, 'viewer', 'history/list', {})).body.rows).toEqual([]);
      expect((await adminPost(app, 'viewer', 'notes/list', { userId: 'member' })).body.notes).toEqual([]);
    });
  });
  describe('extension routes', () => {
    const calls = { probe: 0, install: 0 };
    const probe: AdminApiExtension = (api, context) => {
      calls.install++;
      api.get('/probe/whoami', (_req, res) => { calls.probe++;
        res.json({ role: context.role(res), actor: context.actor(res).id, now: context.now().toISOString(), environment: context.config.environment }); });
      api.post('/probe/owner', context.ownerOnly, context.recentSignIn, (_req, res) => { calls.probe++; res.json({ status: 'ok' }); });
      api.post('/probe/write', (_req, res) => { calls.probe++; res.json({ status: 'ok' }); });
      api.post('/probe/fail', (req, res) => context.fail(res, req.body?.known
        ? new AdminError('ADMIN_PROBE_INVALID', 400) : new Error('private storage detail'), 'ADMIN_PROBE_UNAVAILABLE'));
      api.post('/probe/member', async (req, res) => {
        try { res.json({ member: await context.data.member(String(req.body?.userId)) }); } catch (error) { context.fail(res, error, 'ADMIN_PROBE_UNAVAILABLE'); }
      });
      // Built-in routes are registered first and keep answering.
      api.get('/session', (_req, res) => { res.json({ hijacked: true }); });
    };
    const extended = () => { calls.probe = 0; calls.install = 0; return setup(true, 'openai', [probe]); };

    it('installs each extension once behind admin authentication and passes the role', async () => {
      const { app } = extended(); expect(calls.install).toBe(1);
      expect((await request(app).get('/admin/api/probe/whoami')).status).toBe(401);
      expect((await request(app).get('/admin/api/probe/whoami').set('Authorization', 'Bearer customer')).body).toEqual({ code: 'ADMIN_ACCESS_DENIED' });
      expect((await request(app).get('/admin/api/probe/whoami').set('Authorization', 'Bearer mock-owner')).status).toBe(403);
      expect(calls.probe).toBe(0);
      const owner = await request(app).get('/admin/api/probe/whoami').set('Authorization', 'Bearer owner');
      expect(owner.status).toBe(200); expect(owner.headers['cache-control']).toContain('no-store');
      expect(owner.body).toEqual({ role: 'OWNER', actor: 'owner', now: now().toISOString(), environment: 'LOCAL' });
      expect((await request(app).get('/admin/api/probe/whoami').set('Authorization', 'Bearer viewer')).body.role).toBe('VIEWER');
      expect((await adminPost(app, 'viewer', 'probe/member', { userId: 'member' })).body.member.email).toBe(member.email);
      expect((await request(app).get('/admin/api/session').set('Authorization', 'Bearer owner')).body).toMatchObject({ role: 'OWNER' });
    });
    it('offers owner-only and recent sign-in guards with the console error codes', async () => {
      const { app } = extended();
      const viewer = await adminPost(app, 'viewer', 'probe/owner', {});
      expect(viewer.status).toBe(403); expect(viewer.body).toEqual({ code: 'ADMIN_OWNER_REQUIRED' });
      const old = await adminPost(app, 'old-owner', 'probe/owner', {});
      expect(old.status).toBe(401); expect(old.body).toEqual({ code: 'ADMIN_REAUTH_REQUIRED' });
      expect(calls.probe).toBe(0);
      expect((await adminPost(app, 'owner', 'probe/owner', {})).body).toEqual({ status: 'ok' });
    });
    it('refuses extension writes without the admin origin and header', async () => {
      const { app } = extended();
      for (const r of [request(app).post('/admin/api/probe/write').set('Authorization', 'Bearer owner').send({}),
        request(app).post('/admin/api/probe/write').set('Authorization', 'Bearer owner').set('Origin', 'https://other.example').set('X-PostDee-Admin', '1').send({}),
        request(app).post('/admin/api/probe/write').set('Authorization', 'Bearer owner').set('Origin', config.origin).send({})]) {
        const response = await r;
        expect(response.status).toBe(403); expect(response.body).toEqual({ code: 'ADMIN_ORIGIN_REQUIRED' });
      }
      expect(calls.probe).toBe(0);
      expect((await adminPost(app, 'owner', 'probe/write', {})).status).toBe(200);
    });
    it('maps failures to the admin error code or a safe fallback', async () => {
      const { app } = extended();
      const known = await adminPost(app, 'owner', 'probe/fail', { known: true });
      expect(known.status).toBe(400); expect(known.body).toEqual({ code: 'ADMIN_PROBE_INVALID' });
      const unknown = await adminPost(app, 'owner', 'probe/fail', {});
      expect(unknown.status).toBe(503); expect(unknown.body).toEqual({ code: 'ADMIN_PROBE_UNAVAILABLE' });
      expect(unknown.text).not.toContain('private storage detail');
    });
  });
  it('neutralizes spreadsheet formulas and quotes CSV fields', () => {
    const csv = toCsv([{ email: '=HYPERLINK("https://evil.example")', reason: '\t+cmd', text: 'a,"b"' }]);
    expect(csv).toContain("'=HYPERLINK"); expect(csv).toContain("'\t+cmd"); expect(csv).toContain('"a,""b"""');
  });
});
