import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import { createUserStore, type UserStore } from '../users/userStore.js';
import { UploadSessionConflictError } from '../uploads/uploadSessionStore.js';
import { registerAgeConfirmationRoutes } from './ageConfirmationRoutes.js';

const mockAuth: express.RequestHandler = (req, response, next) => {
  response.locals.authUser = { id: req.header('x-user') ?? 'seller-age', provider: 'mock' };
  next();
};

const createRouteApp = (userStore: UserStore, now = () => new Date('2026-11-13T05:00:00.000Z')) => {
  const app = express();
  const router = express.Router();
  app.use(express.json());
  registerAgeConfirmationRoutes(router, mockAuth, { userStore, now });
  app.use(router);
  return app;
};

describe('age confirmation routes', () => {
  it('requires authentication for both routes', async () => {
    const verifyIdToken = vi.fn();
    const app = createApp({
      config: readServerConfig({ AUTH_PROVIDER: 'firebase', FIREBASE_PROJECT_ID: 'postdee-test' }),
      firebaseVerifier: { verifyIdToken }
    });

    await request(app).get('/account/age-confirmation').expect(401);
    await request(app).post('/account/age-confirmation').send({ confirmed: true }).expect(401);
    expect(verifyIdToken).not.toHaveBeenCalled();
  });

  it('reports a new account as not confirmed without creating its user row', async () => {
    const userStore = createUserStore();
    const ensure = vi.spyOn(userStore, 'ensure');

    const response = await request(createRouteApp(userStore))
      .get('/account/age-confirmation')
      .expect(200)
      .expect('Cache-Control', 'private, no-store');

    expect(response.body).toEqual({ status: 'ok', confirmed: false });
    expect(ensure).not.toHaveBeenCalled();
    await expect(userStore.exists('seller-age')).resolves.toBe(false);
  });

  it.each([
    ['an empty body', undefined],
    ['confirmed false', { confirmed: false }],
    ['a string flag', { confirmed: 'true' }],
    ['an extra field', { confirmed: true, confirmedAt: '2000-01-01T00:00:00.000Z' }],
    ['an array', [{ confirmed: true }]]
  ])('rejects %s and stores nothing', async (_label, body) => {
    const userStore = createUserStore();
    const ensure = vi.spyOn(userStore, 'ensure');
    const confirmAge = vi.spyOn(userStore, 'confirmAge');
    const app = createRouteApp(userStore);

    const post = request(app).post('/account/age-confirmation');
    const response = await (body === undefined ? post : post.send(body))
      .expect(400)
      .expect('Cache-Control', 'private, no-store');

    expect(response.body).toEqual({
      status: 'error',
      code: 'INVALID_AGE_CONFIRMATION',
      message: expect.any(String)
    });
    expect(ensure).not.toHaveBeenCalled();
    expect(confirmAge).not.toHaveBeenCalled();
    await expect(userStore.exists('seller-age')).resolves.toBe(false);
  });

  it('records the server time once and keeps the first confirmation', async () => {
    const userStore = createUserStore();
    const now = vi.fn()
      .mockReturnValueOnce(new Date('2026-11-13T05:00:00.000Z'))
      .mockReturnValueOnce(new Date('2026-11-14T09:30:00.000Z'));
    const app = createRouteApp(userStore, now);

    const first = await request(app)
      .post('/account/age-confirmation')
      .send({ confirmed: true })
      .expect(200)
      .expect('Cache-Control', 'private, no-store');
    expect(first.body).toEqual({ status: 'ok', confirmed: true, confirmedAt: '2026-11-13T05:00:00.000Z' });
    await expect(userStore.exists('seller-age')).resolves.toBe(true);

    const repeat = await request(app).post('/account/age-confirmation').send({ confirmed: true }).expect(200);
    expect(repeat.body).toEqual({ status: 'ok', confirmed: true, confirmedAt: '2026-11-13T05:00:00.000Z' });

    const read = await request(app)
      .get('/account/age-confirmation')
      .expect(200)
      .expect('Cache-Control', 'private, no-store');
    expect(read.body).toEqual({ status: 'ok', confirmed: true, confirmedAt: '2026-11-13T05:00:00.000Z' });
  });

  it('keeps each account scoped to its own confirmation', async () => {
    const userStore = createUserStore();
    const app = createRouteApp(userStore);

    await request(app).post('/account/age-confirmation').set('x-user', 'seller-a').send({ confirmed: true }).expect(200);

    const other = await request(app).get('/account/age-confirmation').set('x-user', 'seller-b').expect(200);
    expect(other.body).toEqual({ status: 'ok', confirmed: false });
    await expect(userStore.exists('seller-b')).resolves.toBe(false);
  });

  it('answers a fixed 503 when the store fails', async () => {
    const internal = new Error('connection to db-internal.example:5432 refused');
    const failing: UserStore = {
      ...createUserStore(),
      readAgeConfirmation: vi.fn(async () => { throw internal; }),
      confirmAge: vi.fn(async () => { throw internal; })
    };
    const app = createRouteApp(failing);
    const expected = {
      status: 'error',
      code: 'AGE_CONFIRMATION_UNAVAILABLE',
      message: 'Age confirmation is temporarily unavailable. Please try again.'
    };

    const read = await request(app).get('/account/age-confirmation').expect(503).expect('Cache-Control', 'private, no-store');
    expect(read.body).toEqual(expected);
    const write = await request(app).post('/account/age-confirmation').send({ confirmed: true }).expect(503);
    expect(write.body).toEqual(expected);
    expect(JSON.stringify(write.body)).not.toContain('db-internal');
  });

  it('passes the account deletion refusal through instead of answering 503', async () => {
    const deleting = new UploadSessionConflictError(
      'ACCOUNT_DELETION_IN_PROGRESS',
      'Account deletion is in progress. New account writes are disabled.'
    );
    const userStore: UserStore = { ...createUserStore(), ensure: vi.fn(async () => { throw deleting; }) };
    const app = createRouteApp(userStore);
    app.use(((error, _request, response, _next) => {
      response.status(409).json({ code: (error as UploadSessionConflictError).code });
    }) as express.ErrorRequestHandler);

    const response = await request(app).post('/account/age-confirmation').send({ confirmed: true }).expect(409);
    expect(response.body).toEqual({ code: 'ACCOUNT_DELETION_IN_PROGRESS' });
  });

  it('works through the full app with the mock auth header', async () => {
    const app = createApp();

    await request(app)
      .get('/account/age-confirmation')
      .set('x-postdee-user-id', 'seller-age-app')
      .expect(200, { status: 'ok', confirmed: false });
    const confirmed = await request(app)
      .post('/account/age-confirmation')
      .set('x-postdee-user-id', 'seller-age-app')
      .send({ confirmed: true })
      .expect(200)
      .expect('Cache-Control', 'private, no-store');
    expect(confirmed.body).toEqual({ status: 'ok', confirmed: true, confirmedAt: expect.any(String) });
    expect(new Date(confirmed.body.confirmedAt).toISOString()).toBe(confirmed.body.confirmedAt);

    await request(app)
      .get('/account/age-confirmation')
      .set('x-postdee-user-id', 'seller-age-app')
      .expect(200, { status: 'ok', confirmed: true, confirmedAt: confirmed.body.confirmedAt });
  });

  it('cannot recreate the user row of a deleted account', async () => {
    const app = createApp();
    const userId = 'seller-age-deleted';

    await request(app).post('/account/age-confirmation').set('x-postdee-user-id', userId).send({ confirmed: true }).expect(200);
    await request(app).delete('/account').set('x-postdee-user-id', userId).expect(200);

    // Deletion removed the row, so the declaration went with it.
    await request(app)
      .get('/account/age-confirmation')
      .set('x-postdee-user-id', userId)
      .expect(200, { status: 'ok', confirmed: false });
    const refused = await request(app)
      .post('/account/age-confirmation')
      .set('x-postdee-user-id', userId)
      .send({ confirmed: true })
      .expect(409);
    expect(refused.body.code).toBe('ACCOUNT_DELETION_IN_PROGRESS');
    await request(app)
      .get('/account/age-confirmation')
      .set('x-postdee-user-id', userId)
      .expect(200, { status: 'ok', confirmed: false });
  });
});
