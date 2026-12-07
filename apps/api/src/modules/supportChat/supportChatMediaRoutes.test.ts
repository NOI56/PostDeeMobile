import { randomUUID } from 'node:crypto';
import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';
import type { UserStore } from '../users/userStore.js';
import { createMemorySupportChatStore, maxMemberImagesPerDay, supportTypingWindowMs } from './supportChat.js';
import { supportImageMaxBytes } from './supportImage.js';
import { jpegWithExif, progressiveJpeg, pngWithText } from './supportImage.fixtures.js';
import type { SupportImageFiles } from './supportImageFiles.js';
import { registerSupportChatRoutes } from './supportChatRoutes.js';

const mp4 = Buffer.concat([Buffer.from([0, 0, 0, 0x18]), Buffer.from('ftypmp42', 'latin1'), Buffer.alloc(64, 1)]);
const setup = ({ failStore = false } = {}) => {
  let time = new Date('2026-12-03T03:00:00.000Z');
  const app = express(); app.use(express.json()); const router = express.Router();
  const store = createMemorySupportChatStore({ now: () => time });
  if (failStore) store.postFromMemberWithReceipt = async () => { throw new Error('database down'); };
  const saved = new Map<string, Buffer>();
  const files: SupportImageFiles & { save: ReturnType<typeof vi.fn>; remove: ReturnType<typeof vi.fn> } = {
    save: vi.fn(async ({ userId, image }) => {
      const id = randomUUID(); const storageKey = `uploads/${userId}/${id}/support-image.${image.extension}`;
      saved.set(storageKey, Buffer.from(image.bytes)); return { id, storageKey };
    }),
    read: async key => { const bytes = saved.get(key); if (!bytes) throw new Error('missing'); return bytes; },
    remove: vi.fn(async key => { saved.delete(key); })
  };
  const userStore: UserStore = { exists: async () => true, readAgeConfirmation: vi.fn(), confirmAge: vi.fn(),
    ensure: async user => ({ id: user.id, firebaseUid: user.id, email: `${user.id}@example.com`, createdAt: '', updatedAt: '' }) };
  const auth: express.RequestHandler = (req, res, next) => {
    const id = req.get('x-test-user');
    if (!id) { res.status(401).json({ status: 'error' }); return; }
    res.locals.authUser = { id, provider: 'mock' }; next();
  };
  const notifySupportTeam = vi.fn(async () => undefined);
  const onMemberMessage = vi.fn();
  registerSupportChatRoutes(router, auth, { store, userStore, notifySupportTeam, images: files, now: () => time,
    bot: { available: async () => false, onMemberMessage } });
  app.use(router);
  return { app, store, files, saved, notifySupportTeam, onMemberMessage, setTime: (next: Date) => { time = next; } };
};
const sendImage = (app: express.Express, user: string, id: string, bytes: Buffer, type = 'image/jpeg') =>
  request(app).post(`/support/chat/images?id=${id}`).set('x-test-user', user).set('Content-Type', type).send(bytes);
const settle = () => new Promise(resolve => setImmediate(resolve));

describe('support chat stickers', () => {
  it('sends a listed sticker as a message and refuses others', async () => {
    const { app, store, notifySupportTeam, onMemberMessage } = setup();
    const id = randomUUID();
    const sent = await request(app).post('/support/chat/messages').set('x-test-user', 'member').send({ id, sticker: 'thanks' }).expect(201);
    // Older app builds draw only `body`, so members get an emoji stand-in; the stored message keeps an empty body.
    expect(sent.body.message).toEqual({ id, sender: 'MEMBER', body: '🙏', kind: 'STICKER', sticker: 'thanks', createdAt: '2026-12-03T03:00:00.000Z' });
    const retried = await request(app).post('/support/chat/messages').set('x-test-user', 'member').send({ id, sticker: 'thanks' }).expect(201);
    expect(retried.body.message).toEqual(sent.body.message);
    expect((await store.findMessage(id))?.body).toBe('');
    await settle();
    expect(notifySupportTeam).toHaveBeenCalledTimes(1);
    expect(onMemberMessage).toHaveBeenCalled();
    for (const body of [{ id: randomUUID(), sticker: 'line-bear' }, { id: randomUUID(), sticker: 7 }]) {
      const refused = await request(app).post('/support/chat/messages').set('x-test-user', 'member').send(body).expect(400);
      expect(refused.body.code).toBe('SUPPORT_STICKER_INVALID');
    }
    const both = await request(app).post('/support/chat/messages').set('x-test-user', 'member')
      .send({ id: randomUUID(), sticker: 'thanks', body: 'and text' }).expect(400);
    expect(both.body.code).toBe('SUPPORT_MESSAGE_INVALID');
    const read = await request(app).get('/support/chat').set('x-test-user', 'member').expect(200);
    expect(read.body.messages.map((message: { kind: string; body: string }) => [message.kind, message.body])).toEqual([['STICKER', '🙏']]);
  });
});

describe('support chat pictures', () => {
  it('stores a cleaned picture and serves it back only to its member', async () => {
    const { app, store, files, saved } = setup();
    const id = randomUUID();
    const sent = await sendImage(app, 'member', id, jpegWithExif).expect(201);
    expect(sent.body.message).toMatchObject({ id, sender: 'MEMBER', body: '📷', kind: 'IMAGE',
      image: { width: 24, height: 16, expired: false } });
    expect((await store.findMessage(id))?.body).toBe('');
    const read = await request(app).get('/support/chat').set('x-test-user', 'member').expect(200);
    expect(read.body.messages).toMatchObject([{ id, body: '📷', kind: 'IMAGE' }]);
    expect(files.save).toHaveBeenCalledTimes(1);
    const [stored] = [...saved.values()];
    expect(stored!.includes(Buffer.from('TestCam'))).toBe(false);
    const imageId = sent.body.message.image.id as string;
    const shown = await request(app).get(`/support/chat/images/${imageId}`).set('x-test-user', 'member').buffer(true)
      .parse((res, done) => { const chunks: Buffer[] = []; res.on('data', c => chunks.push(c)); res.on('end', () => done(null, Buffer.concat(chunks))); })
      .expect(200);
    expect(shown.headers['content-type']).toBe('image/jpeg');
    expect(shown.headers['x-content-type-options']).toBe('nosniff');
    expect(shown.headers['cache-control']).toContain('private');
    expect(Buffer.compare(shown.body as Buffer, stored!)).toBe(0);
    await request(app).get(`/support/chat/images/${imageId}`).set('x-test-user', 'someone-else').expect(404);
    await request(app).get('/support/chat/images/not-an-id').set('x-test-user', 'member').expect(404);
  });

  it('replays a retried picture without storing it twice and refuses a different picture under the same id', async () => {
    const { app, files } = setup();
    const id = randomUUID();
    const first = await sendImage(app, 'member', id, jpegWithExif).expect(201);
    const again = await sendImage(app, 'member', id, jpegWithExif).expect(201);
    expect(again.body.message).toEqual(first.body.message);
    expect(files.save).toHaveBeenCalledTimes(1);
    const other = await sendImage(app, 'member', id, pngWithText, 'image/png').expect(409);
    expect(other.body.code).toBe('SUPPORT_MESSAGE_CONFLICT');
    expect(files.save).toHaveBeenCalledTimes(1);
  });

  it('refuses videos, other files and pictures over the size limit before storing anything', async () => {
    const { app, files } = setup();
    expect((await sendImage(app, 'member', randomUUID(), mp4).expect(400)).body.code).toBe('SUPPORT_IMAGE_INVALID');
    expect((await sendImage(app, 'member', randomUUID(), mp4, 'video/mp4').expect(400)).body.code).toBe('SUPPORT_IMAGE_INVALID');
    expect((await sendImage(app, 'member', randomUUID(), jpegWithExif, 'application/octet-stream').expect(400)).body.code)
      .toBe('SUPPORT_IMAGE_INVALID');
    const huge = Buffer.concat([progressiveJpeg, Buffer.alloc(supportImageMaxBytes)]);
    expect((await sendImage(app, 'member', randomUUID(), huge).expect(413)).body.code).toBe('SUPPORT_IMAGE_TOO_LARGE');
    expect((await sendImage(app, 'member', 'not-a-uuid', jpegWithExif).expect(400)).body.code).toBe('SUPPORT_MESSAGE_INVALID');
    expect(files.save).not.toHaveBeenCalled();
  });

  it('stops at the daily picture limit before storing the file', async () => {
    const { app, files } = setup();
    for (let n = 0; n < maxMemberImagesPerDay; n += 1) await sendImage(app, 'member', randomUUID(), progressiveJpeg).expect(201);
    const refused = await sendImage(app, 'member', randomUUID(), progressiveJpeg).expect(429);
    expect(refused.body.code).toBe('SUPPORT_IMAGE_LIMIT');
    expect(files.save).toHaveBeenCalledTimes(maxMemberImagesPerDay);
  });

  it('removes the stored file when the message cannot be saved', async () => {
    const { app, files, saved } = setup({ failStore: true });
    await sendImage(app, 'member', randomUUID(), jpegWithExif).expect(500);
    expect(files.save).toHaveBeenCalledTimes(1);
    expect(files.remove).toHaveBeenCalledTimes(1);
    expect(saved.size).toBe(0);
  });

  it('answers 410 for a picture whose file was deleted after the retention period', async () => {
    const { app, store } = setup();
    const sent = await sendImage(app, 'member', randomUUID(), jpegWithExif).expect(201);
    await store.markImagePurged({ id: sent.body.message.image.id });
    const gone = await request(app).get(`/support/chat/images/${sent.body.message.image.id}`).set('x-test-user', 'member').expect(410);
    expect(gone.body.code).toBe('SUPPORT_IMAGE_EXPIRED');
    const read = await request(app).get('/support/chat').set('x-test-user', 'member').expect(200);
    expect(read.body.messages[0].image.expired).toBe(true);
  });
});

describe('support chat typing', () => {
  it('records the member typing and shows the team typing only while the signal is fresh', async () => {
    const { app, store, setTime } = setup();
    await request(app).post('/support/chat/typing').set('x-test-user', 'member').expect(204);
    await request(app).post('/support/chat/messages').set('x-test-user', 'member').send({ id: randomUUID(), body: 'Hello' }).expect(201);
    await request(app).post('/support/chat/typing').set('x-test-user', 'member').expect(204);
    expect((await store.readThreadState('member'))?.memberTypingAt).toBe('2026-12-03T03:00:00.000Z');
    expect((await request(app).get('/support/chat').set('x-test-user', 'member')).body.thread.teamTyping).toBe(false);
    await store.setTyping({ userId: 'member', side: 'TEAM' });
    expect((await request(app).get('/support/chat').set('x-test-user', 'member')).body.thread.teamTyping).toBe(true);
    setTime(new Date(Date.parse('2026-12-03T03:00:00.000Z') + supportTypingWindowMs));
    expect((await request(app).get('/support/chat').set('x-test-user', 'member')).body.thread.teamTyping).toBe(false);
    await request(app).post('/support/chat/typing').expect(401);
  });
});
