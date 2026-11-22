import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import { createUserStore } from '../users/userStore.js';
import { registerCaptionStyleMemoryRoutes } from './captionStyleMemoryRoutes.js';
import { createCaptionStyleMemoryStore, type CaptionStyleMemoryStore } from './captionStyleMemoryStore.js';

type App = ReturnType<typeof createApp>;

const style = { tone: 'friendly', length: 'short', emoji: 'none' };
const limits = { maxSlots: 30, maxExamples: 3, maxExampleLength: 500, maxAccountSet: 10 };
const isoPattern = /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/;

const readMemory = (app: App | express.Express, userId: string) =>
  request(app).get('/caption-style-memory').set('x-postdee-user-id', userId);
const putSlot = (app: App | express.Express, userId: string, accountSet: string | number, language: string, body: unknown) =>
  request(app)
    .put(`/caption-style-memory/slots/${accountSet}/${language}`)
    .set('x-postdee-user-id', userId)
    .send(body as object);
const putSettings = (app: App | express.Express, userId: string, body: unknown) =>
  request(app).put('/caption-style-memory/settings').set('x-postdee-user-id', userId).send(body as object);
const postImport = (app: App | express.Express, userId: string, body: unknown) =>
  request(app).post('/caption-style-memory/import').set('x-postdee-user-id', userId).send(body as object);

const createRouterApp = (
  store: CaptionStyleMemoryStore,
  authUser?: { id: string; provider: 'mock' },
  userStore?: Parameters<typeof registerCaptionStyleMemoryRoutes>[3]
) => {
  const app = express();
  app.use(express.json());
  const router = express.Router();
  registerCaptionStyleMemoryRoutes(
    router,
    (_request, response, next) => {
      if (authUser) {
        response.locals.authUser = authUser;
      }
      next();
    },
    store,
    userStore
  );
  app.use(router);
  return app;
};

describe('caption style memory routes', () => {
  it('requires authentication on every route in Firebase mode', async () => {
    const app = createApp({
      config: readServerConfig({ AUTH_PROVIDER: 'firebase', FIREBASE_PROJECT_ID: 'postdee-test' }),
      firebaseVerifier: { verifyIdToken: async () => ({ id: 'seller-firebase', provider: 'firebase' }) }
    });

    await request(app).get('/caption-style-memory').expect(401);
    await request(app).put('/caption-style-memory/slots/1/th').send({ ...style, examples: [] }).expect(401);
    await request(app).put('/caption-style-memory/settings').send({ rememberEdits: true }).expect(401);
    await request(app).post('/caption-style-memory/import').send({ rememberEdits: true }).expect(401);
  });

  it('answers 401 with the shared message when no user reaches the handler', async () => {
    const app = createRouterApp(createCaptionStyleMemoryStore());
    const expected = { status: 'error', message: 'Authenticated user is required' };

    await request(app).get('/caption-style-memory').expect(401, expected);
    await request(app).put('/caption-style-memory/slots/1/th').send({ ...style, examples: [] }).expect(401, expected);
    await request(app).put('/caption-style-memory/settings').send({ rememberEdits: true }).expect(401, expected);
    await request(app).post('/caption-style-memory/import').send({}).expect(401, expected);
  });

  it('returns the default memory for a new member', async () => {
    const response = await readMemory(createApp(), 'seller-style-empty').expect(200);

    expect(response.body).toEqual({
      status: 'ok',
      memory: { stored: false, rememberEdits: true, slots: [], updatedAt: null },
      limits
    });
  });

  it('saves one slot, cleans examples and returns sorted slots', async () => {
    const app = createApp();
    const userId = 'seller-style-slots';

    const first = await putSlot(app, userId, 2, 'en', {
      ...style,
      examples: ['Order at shop.example.com today', 'Hi @friend #ad'],
      pinnedExamples: ['Hi', 'not an example'],
      unknown: 'ignored'
    }).expect(200);

    expect(first.body).toEqual({
      status: 'ok',
      memory: {
        stored: true,
        rememberEdits: true,
        slots: [{
          accountSet: 2,
          captionLanguage: 'en',
          ...style,
          examples: ['Order at today', 'Hi'],
          pinnedExamples: ['Hi'],
          updatedAt: expect.stringMatching(isoPattern)
        }],
        updatedAt: expect.stringMatching(isoPattern)
      },
      limits
    });

    await putSlot(app, userId, 1, 'zh-Hant', { ...style, examples: ['好物推薦 #好物'] }).expect(200);
    await putSlot(app, userId, 1, 'auto', { ...style, examples: [] }).expect(200);
    await putSlot(app, userId, 2, 'en', { tone: 'auto', length: 'auto', emoji: 'auto', examples: ['Replaced'] })
      .expect(200);

    const memory = await readMemory(app, userId).expect(200);
    expect(memory.body.memory.slots.map((slot: { accountSet: number; captionLanguage: string }) =>
      `${slot.accountSet}:${slot.captionLanguage}`)).toEqual(['1:auto', '1:zh-Hant', '2:en']);
    expect(memory.body.memory.slots[1].examples).toEqual(['好物推薦']);
    expect(memory.body.memory.slots[2]).toMatchObject({ tone: 'auto', examples: ['Replaced'], pinnedExamples: [] });
  });

  it.each([
    ['accountSet 0', 0, 'th', { ...style, examples: [] }],
    ['accountSet 11', 11, 'th', { ...style, examples: [] }],
    ['a bad caption language', 1, 'th_TH', { ...style, examples: [] }],
    ['an unknown tone', 1, 'th', { ...style, tone: 'loud', examples: [] }],
    ['four examples', 1, 'th', { ...style, examples: ['a1', 'b2', 'c3', 'd4'] }],
    ['a non-string example', 1, 'th', { ...style, examples: [{}] }],
    ['a long example', 1, 'th', { ...style, examples: ['x'.repeat(501)] }]
  ])('rejects a slot with %s', async (_label, accountSet, language, body) => {
    const app = createApp();

    const response = await putSlot(app, 'seller-style-invalid', accountSet, language, body).expect(400);

    expect(response.body).toEqual({ status: 'error', code: 'CAPTION_STYLE_INVALID', message: expect.any(String) });
    expect((await readMemory(app, 'seller-style-invalid').expect(200)).body.memory.stored).toBe(false);
  });

  it('refuses a 31st slot with 409 but still updates an existing slot', async () => {
    const app = createApp();
    const userId = 'seller-style-limit';
    const languages = ['th', 'en', 'vi'];

    for (let index = 0; index < 30; index += 1) {
      await putSlot(app, userId, (index % 10) + 1, languages[Math.floor(index / 10)], { ...style, examples: [] })
        .expect(200);
    }

    const refused = await putSlot(app, userId, 1, 'auto', { ...style, examples: [] }).expect(409);
    expect(refused.body).toEqual({ status: 'error', code: 'CAPTION_STYLE_SLOT_LIMIT', message: expect.any(String) });

    const updated = await putSlot(app, userId, 10, 'vi', { ...style, tone: 'soft_sell', examples: [] }).expect(200);
    expect(updated.body.memory.slots).toHaveLength(30);
  });

  it('changes rememberEdits without touching slots', async () => {
    const app = createApp();
    const userId = 'seller-style-settings';

    const created = await putSettings(app, userId, { rememberEdits: false }).expect(200);
    expect(created.body.memory).toEqual({
      stored: true, rememberEdits: false, slots: [], updatedAt: expect.stringMatching(isoPattern)
    });

    await putSlot(app, userId, 1, 'th', { ...style, examples: ['เก็บไว้'] }).expect(200);
    const toggled = await putSettings(app, userId, { rememberEdits: true }).expect(200);
    expect(toggled.body.memory).toMatchObject({ rememberEdits: true, slots: [{ examples: ['เก็บไว้'] }] });

    const invalid = await putSettings(app, userId, { rememberEdits: 'yes' }).expect(400);
    expect(invalid.body.code).toBe('CAPTION_STYLE_INVALID');
  });

  it('imports a phone copy only when nothing is stored yet', async () => {
    const app = createApp();
    const userId = 'seller-style-import';
    const body = {
      rememberEdits: false,
      slot: { accountSet: 1, captionLanguage: 'th', ...style, examples: ['ทักไลน์ไอดี: shop_01 ได้ค่ะ'] }
    };

    const results = await Promise.all([postImport(app, userId, body), postImport(app, userId, {
      ...body, rememberEdits: true, slot: { ...body.slot, examples: ['อีกเครื่อง'] }
    })]);
    for (const result of results) {
      expect(result.status).toBe(200);
    }
    expect(results.map((result) => result.body.imported).sort()).toEqual([false, true]);

    const stored = (await readMemory(app, userId).expect(200)).body;
    const winner = results.find((result) => result.body.imported)!;
    expect(winner.body).toEqual({ status: 'ok', imported: true, memory: stored.memory, limits });
    expect(results.find((result) => !result.body.imported)!.body)
      .toEqual({ status: 'ok', imported: false, memory: stored.memory, limits });

    const later = await postImport(app, userId, body).expect(200);
    expect(later.body).toEqual({ status: 'ok', imported: false, memory: stored.memory, limits });
  });

  it('stores the cleaned example on import', async () => {
    const app = createApp();

    const response = await postImport(app, 'seller-style-import-clean', {
      rememberEdits: true,
      slot: { accountSet: 3, captionLanguage: 'th', ...style, examples: ['ทักไลน์ไอดี: shop_01 ได้ค่ะ'] }
    }).expect(200);

    expect(response.body.imported).toBe(true);
    expect(response.body.memory.slots).toEqual([expect.objectContaining({ accountSet: 3, examples: ['ทัก ได้ค่ะ'] })]);
  });

  it('rejects an invalid import body', async () => {
    const app = createApp();

    const response = await postImport(app, 'seller-style-import-bad', {
      rememberEdits: true,
      slot: { accountSet: '1', captionLanguage: 'th', ...style, examples: [] }
    }).expect(400);

    expect(response.body).toEqual({ status: 'error', code: 'CAPTION_STYLE_INVALID', message: expect.any(String) });
  });

  it('never shows or changes another member\'s memory', async () => {
    const app = createApp();
    await putSlot(app, 'seller-style-owner', 1, 'th', { ...style, examples: ['ของฉัน'] }).expect(200);

    const intruder = await readMemory(app, 'seller-style-intruder').expect(200);
    expect(intruder.body.memory).toEqual({ stored: false, rememberEdits: true, slots: [], updatedAt: null });

    await putSlot(app, 'seller-style-intruder', 1, 'th', { ...style, examples: ['ของคนอื่น'] }).expect(200);
    await putSettings(app, 'seller-style-intruder', { rememberEdits: false }).expect(200);

    const owner = await readMemory(app, 'seller-style-owner').expect(200);
    expect(owner.body.memory).toMatchObject({ rememberEdits: true, slots: [{ examples: ['ของฉัน'] }] });
  });

  it('ensures the user row before every write but not on reads', async () => {
    const userStore = { ...createUserStore(), ensure: vi.fn(createUserStore().ensure) };
    const app = createRouterApp(createCaptionStyleMemoryStore(), { id: 'seller-style-ensure', provider: 'mock' }, userStore);

    await request(app).get('/caption-style-memory').expect(200);
    expect(userStore.ensure).not.toHaveBeenCalled();

    await request(app).put('/caption-style-memory/slots/1/th').send({ ...style, examples: [] }).expect(200);
    await request(app).put('/caption-style-memory/settings').send({ rememberEdits: true }).expect(200);
    await request(app).post('/caption-style-memory/import')
      .send({ rememberEdits: true, slot: { accountSet: 1, captionLanguage: 'th', ...style, examples: [] } })
      .expect(200);
    expect(userStore.ensure).toHaveBeenCalledTimes(3);

    await request(app).put('/caption-style-memory/slots/1/th').send({ ...style, tone: 'x', examples: [] }).expect(400);
    expect(userStore.ensure).toHaveBeenCalledTimes(3);
  });
});
