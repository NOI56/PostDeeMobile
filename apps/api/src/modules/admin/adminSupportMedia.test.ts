import { randomUUID } from 'node:crypto';
import express from 'express';
import request from 'supertest';
import { describe, expect, it } from 'vitest';
import { registerAdminConsole } from './adminRoutes.js';
import { createMemoryTrialAccessStore } from './trialAccess.js';
import type { AdminConsoleConfig } from './adminConfig.js';
import { createMemorySupportChatStore, supportTypingWindowMs } from '../supportChat/supportChat.js';
import type { SupportImageFiles } from '../supportChat/supportImageFiles.js';

const config: AdminConsoleConfig = { origin: 'http://localhost:4174', environment: 'LOCAL', ownerUids: ['owner'], viewerUids: ['viewer'],
  firebaseWeb: { apiKey: 'fixture', authDomain: 'fixture.firebaseapp.com', projectId: 'fixture', appId: 'fixture' } };
const setup = ({ withImages = true } = {}) => {
  let time = new Date('2026-12-03T03:00:00.000Z');
  const now = () => time;
  const app = express(); app.use(express.json());
  const support = createMemorySupportChatStore({ now });
  const files = new Map<string, Buffer>();
  const supportImages: SupportImageFiles = {
    save: async () => { throw new Error('not used'); },
    read: async key => { const bytes = files.get(key); if (!bytes) throw new Error('missing'); return bytes; },
    remove: async key => { files.delete(key); }
  };
  registerAdminConsole(app, { config, trials: createMemoryTrialAccessStore({ now }), now, support,
    ...(withImages ? { supportImages } : {}),
    data: { member: async () => null, view: async () => ({ rows: [], total: 0 }) } as never,
    authenticate: (req, res, next) => {
      const id = req.get('authorization')?.replace('Bearer ', '');
      if (!id) { res.sendStatus(401); return; }
      res.locals.authUser = { id, provider: 'firebase', authenticatedAtSeconds: now().getTime() / 1000 }; next();
    } });
  const sendPicture = async (userId: string) => {
    const imageId = randomUUID();
    const storageKey = `uploads/${userId}/${imageId}/support-image.png`;
    files.set(storageKey, Buffer.from('fixture picture bytes'));
    return support.postFromMember({ userId, id: randomUUID(), body: '', attachment: { kind: 'IMAGE', image: {
      id: imageId, storageKey, contentType: 'image/png', sizeBytes: 21, width: 40, height: 30, sha256: 'b'.repeat(64) } } });
  };
  return { app, support, sendPicture, setTime: (next: Date) => { time = next; } };
};
const adminPost = (app: express.Express, role: string, path: string, body: Record<string, unknown>) => request(app)
  .post(`/admin/api/${path}`).set('Authorization', `Bearer ${role}`).set('Origin', config.origin)
  .set('X-PostDee-Admin', '1').send(body);
const adminGet = (app: express.Express, role: string, path: string) => request(app)
  .get(`/admin/api/${path}`).set('Authorization', `Bearer ${role}`);

describe('admin support chat stickers and pictures', () => {
  it('shows sticker and picture messages without storage keys', async () => {
    const { app, support, sendPicture } = setup();
    await support.postFromMember({ userId: 'member', id: randomUUID(), body: '', attachment: { kind: 'STICKER', stickerId: 'thanks' } });
    const picture = await sendPicture('member');
    const thread = await adminPost(app, 'viewer', 'support/thread', { userId: 'member' }).expect(200);
    expect(thread.body.messages).toMatchObject([
      { sender: 'MEMBER', kind: 'STICKER', sticker: 'thanks', body: '' },
      { sender: 'MEMBER', kind: 'IMAGE', body: '', image: { id: picture.image!.id, width: 40, height: 30, expired: false } }
    ]);
    expect(JSON.stringify(thread.body)).not.toContain('uploads/');
    expect(thread.body.thread.lastPreview).toBe('[รูปภาพ]');
  });

  it('serves a member picture to administrators only, with safe headers', async () => {
    const { app, sendPicture, support } = setup();
    const picture = await sendPicture('member');
    const path = `support/images/${picture.image!.id}?userId=member`;
    const shown = await adminGet(app, 'viewer', path).buffer(true).parse((res, done) => {
      const chunks: Buffer[] = []; res.on('data', c => chunks.push(c)); res.on('end', () => done(null, Buffer.concat(chunks)));
    }).expect(200);
    expect(shown.headers['content-type']).toBe('image/png');
    expect(shown.headers['x-content-type-options']).toBe('nosniff');
    expect(shown.headers['cache-control']).toBe('private, no-store');
    expect(String(shown.body)).toBe('fixture picture bytes');
    await adminGet(app, 'customer', path).expect(403);
    await request(app).get(`/admin/api/${path}`).expect(401);
    expect((await adminGet(app, 'owner', `support/images/${picture.image!.id}?userId=someone-else`).expect(404)).body.code)
      .toBe('ADMIN_SUPPORT_IMAGE_NOT_FOUND');
    await adminGet(app, 'owner', 'support/images/not-an-id?userId=member').expect(404);
    await adminGet(app, 'owner', `support/images/${picture.image!.id}`).expect(400);
    await support.markImagePurged({ id: picture.image!.id });
    expect((await adminGet(app, 'owner', path).expect(410)).body.code).toBe('ADMIN_SUPPORT_IMAGE_EXPIRED');
  });

  it('answers 503 for pictures when picture storage is not configured', async () => {
    const { app, sendPicture } = setup({ withImages: false });
    const picture = await sendPicture('member');
    expect((await adminGet(app, 'owner', `support/images/${picture.image!.id}?userId=member`).expect(503)).body.code)
      .toBe('ADMIN_SUPPORT_UNAVAILABLE');
  });

  it('serves listed sticker art only', async () => {
    const { app } = setup();
    const sticker = await request(app).get('/admin/stickers/thanks.svg').expect(200);
    expect(sticker.headers['content-type']).toContain('image/svg+xml');
    expect(sticker.headers['x-content-type-options']).toBe('nosniff');
    expect(String(sticker.body)).toContain('<svg');
    for (const name of ['line-bear.svg', 'thanks.png', 'thanks', '..%2Fthanks.svg']) await request(app).get(`/admin/stickers/${name}`).expect(404);
  });

  it('allows blob pictures in the console page policy', async () => {
    const { app } = setup();
    const page = await request(app).get('/admin/').expect(200);
    expect(page.headers['content-security-policy']).toContain("img-src 'self' data: blob:");
  });
});

describe('admin support chat typing', () => {
  it('reports the member typing and records the team typing through one light check', async () => {
    const { app, support, setTime } = setup();
    const first = await support.postFromMember({ userId: 'member', id: randomUUID(), body: 'Hello' });
    await support.setTyping({ userId: 'member', side: 'MEMBER' });
    const state = await adminPost(app, 'viewer', 'support/thread-state', { userId: 'member' }).expect(200);
    expect(state.body).toEqual({ thread: { lastMessageId: first.id, status: 'WAITING_TEAM', teamRequested: false, botEnabled: true },
      memberTyping: true, checkedAt: '2026-12-03T03:00:00.000Z' });
    expect((await support.readThreadState('member'))?.teamTypingAt).toBeNull();
    await adminPost(app, 'owner', 'support/thread-state', { userId: 'member', typing: true }).expect(200);
    expect((await support.readThreadState('member'))?.teamTypingAt).toBe('2026-12-03T03:00:00.000Z');
    setTime(new Date(Date.parse('2026-12-03T03:00:00.000Z') + supportTypingWindowMs));
    expect((await adminPost(app, 'owner', 'support/thread-state', { userId: 'member' })).body.memberTyping).toBe(false);
    expect((await adminPost(app, 'owner', 'support/thread-state', { userId: 'member', typing: 'yes' })).status).toBe(400);
    expect((await adminPost(app, 'owner', 'support/thread-state', { userId: '' })).status).toBe(400);
    expect((await adminPost(app, 'owner', 'support/thread-state', { userId: 'nobody', typing: true })).status).toBe(404);
    expect((await adminPost(app, 'customer', 'support/thread-state', { userId: 'member' })).status).toBe(403);
  });
});
