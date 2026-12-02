import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { registerAdminConsole } from './adminRoutes.js';
import { createMemoryTrialAccessStore } from './trialAccess.js';
import type { AdminConsoleConfig } from './adminConfig.js';
import { createInMemoryLinkInBioStore, type LinkInBioStore } from '../linkInBio/linkInBioStore.js';
import type { RunWithActiveOwner } from '../account/ownerOperationQueue.js';
import { createMemoryAdminActionLog, type AdminActionRecorder } from './adminActionLog.js';

const config: AdminConsoleConfig = { origin: 'http://localhost:4174', environment: 'LOCAL', ownerUids: ['owner'], viewerUids: ['viewer'],
  firebaseWeb: { apiKey: 'fixture', authDomain: 'fixture.firebaseapp.com', projectId: 'fixture', appId: 'fixture' } };
const now = () => new Date('2026-11-16T00:00:00Z');

const setup = async (withStorePages = true, actionLog?: AdminActionRecorder) => {
  const storePages: LinkInBioStore | undefined = withStorePages ? createInMemoryLinkInBioStore({ now }) : undefined;
  const app = express(); app.use(express.json());
  const calls: string[] = [];
  const runWithTarget: RunWithActiveOwner = async (userId, run) => { calls.push(userId); return run(); };
  if (storePages) {
    await storePages.publish({ userId: 'member', storeName: 'Tea shop', slug: 'tea-shop',
      links: [{ id: 'buy', title: 'Buy', url: 'https://shopee.co.th/shop' }] });
  }
  registerAdminConsole(app, { config, now, trials: createMemoryTrialAccessStore({ now }), runWithTarget, storePages, actionLog,
    data: { member: async () => null, view: async () => ({ rows: [], total: 0 }) } as never,
    authenticate: (req, res, next) => {
      const id = req.get('authorization')?.replace('Bearer ', '');
      if (!id) { res.sendStatus(401); return; }
      res.locals.authUser = { id, provider: 'firebase', authenticatedAtSeconds: now().getTime() / 1000 };
      next();
    } });
  return { app, storePages, calls };
};
const takedown = (app: express.Express, role: string, body: Record<string, unknown>) => request(app)
  .post('/admin/api/store-pages/unpublish').set('Authorization', `Bearer ${role}`).set('Origin', config.origin)
  .set('X-PostDee-Admin', '1').send(body);

// App Store guideline 1.2: a reported public store page can be taken down.
describe('admin store page takedown', () => {
  it('lets an owner take a reported page offline by its pasted address', async () => {
    const { app, storePages, calls } = await setup();
    const info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
    try {
      const response = await takedown(app, 'owner', { slug: ' https://postdee-api.onrender.com/p/Tea-Shop?ref=mail ', reason: 'scam links reported' })
        .expect(200);
      expect(response.body).toEqual({ status: 'ok', page: { slug: 'tea-shop', isPublished: false } });
      expect(await storePages!.getPublishedBySlug('tea-shop')).toBeNull();
      expect((await storePages!.getForUser('member'))?.storeName).toBe('Tea shop');
      expect(calls).toEqual(['member']);
      expect(info).toHaveBeenCalledWith('Store page takedown', JSON.stringify({ actorId: 'owner', userId: 'member',
        slug: 'tea-shop', reason: 'scam links reported' }));
    } finally { info.mockRestore(); }
  });

  it('is owner only and leaves the page published for viewers', async () => {
    const { app, storePages } = await setup();
    await takedown(app, 'viewer', { slug: 'tea-shop', reason: 'scam links reported' }).expect(403, { code: 'ADMIN_OWNER_REQUIRED' });
    await takedown(app, 'stranger', { slug: 'tea-shop', reason: 'scam links reported' }).expect(403, { code: 'ADMIN_ACCESS_DENIED' });
    expect((await storePages!.getPublishedBySlug('tea-shop'))?.isPublished).toBe(true);
  });

  it('rejects a bad address or reason and reports a page that is not live', async () => {
    const { app } = await setup();
    for (const body of [{ slug: 'x', reason: 'scam links reported' }, { slug: 'tea-shop', reason: 'no' },
      { slug: 'tea-shop', reason: 'ask buyer@example.com' }, { slug: 'tea-shop' }]) {
      await takedown(app, 'owner', body).expect(400, { code: 'ADMIN_STORE_PAGE_INVALID' });
    }
    await takedown(app, 'owner', { slug: 'other-shop', reason: 'scam links reported' }).expect(404, { code: 'ADMIN_STORE_PAGE_NOT_FOUND' });
    await takedown(app, 'owner', { slug: 'https://postdee-api.onrender.com/admin', reason: 'scam links reported' })
      .expect(404, { code: 'ADMIN_STORE_PAGE_NOT_FOUND' });
    await takedown(app, 'owner', { slug: 'https://postdee.link/p/tea-shop/extra', reason: 'scam links reported' })
      .expect(400, { code: 'ADMIN_STORE_PAGE_INVALID' });
    await takedown(app, 'owner', { slug: '/p/tea-shop', reason: 'scam links reported' }).expect(200);
    await takedown(app, 'owner', { slug: 'tea-shop', reason: 'scam links reported' }).expect(404, { code: 'ADMIN_STORE_PAGE_NOT_FOUND' });
  });

  it('accepts the short public link from a report', async () => {
    const { app, storePages } = await setup();
    await takedown(app, 'owner', { slug: 'https://postdee.link/Tea-Shop/?utm_source=ig', reason: 'scam links reported' })
      .expect(200, { status: 'ok', page: { slug: 'tea-shop', isPublished: false } });
    expect(await storePages!.getPublishedBySlug('tea-shop')).toBeNull();
  });

  it('logs a takedown against the page owner, and nothing for a refused one', async () => {
    const actionLog = createMemoryAdminActionLog({ now });
    const { app } = await setup(true, actionLog);
    vi.spyOn(console, 'info').mockImplementation(() => undefined);
    try {
      await takedown(app, 'viewer', { slug: 'tea-shop', reason: 'scam links reported' }).expect(403);
      await takedown(app, 'owner', { slug: 'other-shop', reason: 'scam links reported' }).expect(404);
      await takedown(app, 'owner', { slug: 'https://postdee.link/tea-shop', reason: ' scam links reported ' }).expect(200);
      await takedown(app, 'owner', { slug: 'tea-shop', reason: 'scam links reported' }).expect(404);
      expect(actionLog.rows().map(r => [r.kind, r.actorId, r.targetUserId, r.detail, r.createdAt])).toEqual([
        ['STORE_PAGE_UNPUBLISH', 'owner', 'member', { slug: 'tea-shop', reason: 'scam links reported' }, now().toISOString()]]);
    } finally { vi.restoreAllMocks(); }
  });

  it('keeps a completed takedown successful when the log write fails', async () => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
    const error = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    try {
      const { app, storePages } = await setup(true, { record: async () => { throw new Error('log down'); } });
      await takedown(app, 'owner', { slug: 'tea-shop', reason: 'scam links reported' })
        .expect(200, { status: 'ok', page: { slug: 'tea-shop', isPublished: false } });
      expect(await storePages!.getPublishedBySlug('tea-shop')).toBeNull();
      expect(info).toHaveBeenCalledWith('Store page takedown', expect.any(String));
      expect(error).toHaveBeenCalledWith('Admin action log write failed', expect.stringContaining('STORE_PAGE_UNPUBLISH'));
    } finally { vi.restoreAllMocks(); }
  });

  it('answers unavailable when the server has no store page store', async () => {
    const { app } = await setup(false);
    await takedown(app, 'owner', { slug: 'tea-shop', reason: 'scam links reported' }).expect(503, { code: 'ADMIN_STORE_PAGE_UNAVAILABLE' });
  });
});
