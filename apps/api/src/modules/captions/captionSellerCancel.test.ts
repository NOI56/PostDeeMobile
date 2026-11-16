import { once } from 'node:events';
import { request as httpRequest } from 'node:http';
import express from 'express';
import request from 'supertest';
import { afterEach, describe, expect, it, vi } from 'vitest';

import { createApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import { createInMemoryMonthlyAddonStore } from '../billing/monthlyAddonStore.js';
import { createSubscriptionStore } from '../subscriptions/subscriptionStore.js';
import type { UserStore } from '../users/userStore.js';
import { createCaptionCancelRegistry, registerCaptionRoutes } from './captionRoutes.js';
import { generateLocalAffiliateCaption, generateLocalRealClipCaption } from './captionService.js';
import { createInMemoryRealClipCaptionUsageStore } from './captionUsageStore.js';
import type { GeneratedRealClipCaption, RealClipCaptionGenerateInput } from './realClipCaptionProvider.js';

// A seller's confirmed Cancel while the AI writes keeps the credits of the
// chosen mode; every other interruption (time limit, closed connection) still
// refunds.
const userId = 'caption-cancel-owner';
const otherUserId = 'caption-cancel-other';
const clientRequestId = 'cancel-test-request-0001';
const media = { data: new Uint8Array([1]), mimeType: 'video/mp4' };
const monthKey = new Date().toISOString().slice(0, 7);
const videoKeyFor = (owner: string) => `uploads/${owner}/clip/video.mp4`;
const generated = (input: RealClipCaptionGenerateInput): GeneratedRealClipCaption => ({
  ...generateLocalRealClipCaption(input), model: 'test-ai', caption: 'พาดูเมนูที่เห็นในคลิปกัน'
});
const generate = (app: express.Express, body: object = {}, owner = userId) => request(app)
  .post('/captions/generate-from-clip').set('x-postdee-user-id', owner)
  .set('x-postdee-subscription-plan', 'PRO').send({ videoS3Key: videoKeyFor(owner), ...body });
const cancel = (app: express.Express, body: object, owner = userId) => request(app)
  .post('/captions/generate-from-clip/cancel').set('x-postdee-user-id', owner)
  .set('x-postdee-subscription-plan', 'PRO').send(body);
// Supertest sends a request only once it is awaited or then-ed.
const start = (pending: request.Test) => pending.then(response => response);
const tick = () => new Promise<void>(resolve => setImmediate(resolve));

// Holds the first `hold` provider calls until settle(); later calls answer at once.
const pendingProvider = (hold = 1) => {
  let settle!: () => void;
  const pending = new Promise<void>(resolve => { settle = resolve; });
  const signals: AbortSignal[] = [];
  let startedCalls = 0;
  const generateCaption = vi.fn(async (input: RealClipCaptionGenerateInput) => {
    if (generateCaption.mock.calls.length <= hold) {
      if (input.signal) signals.push(input.signal);
      startedCalls += 1;
      await pending;
    }
    return generated(input);
  });
  const started = (count = 1) => vi.waitFor(() => { expect(startedCalls).toBeGreaterThanOrEqual(count); });
  return { generate: generateCaption, settle, signals, started };
};

const appWith = (provider: ReturnType<typeof pendingProvider>, overrides: Parameters<typeof createApp>[0] = {}) => {
  const usage = createInMemoryRealClipCaptionUsageStore();
  const app = createApp({ realClipCaptionUsageStore: usage, fetchClipMedia: async () => media,
    realClipCaptionProvider: { generate: provider.generate }, maxConcurrentAiMediaRequests: 1,
    captionGenerationTimeoutMs: 2000, ...overrides });
  const used = (owner = userId) => usage.countForMonth({ userId: owner, monthKey });
  return { app, usage, used };
};

const cancelledBody = (credits: number) => ({
  status: 'error', code: 'CAPTION_GENERATION_CANCELLED', message: 'Caption generation was cancelled.',
  quota: { requestedCredits: credits, chargedCredits: credits, charged: true }
});

afterEach(() => vi.restoreAllMocks());

describe('seller cancel of an AI caption generation', () => {
  it('keeps the Standard charge, stops the provider and admits the next generation at once', async () => {
    const provider = pendingProvider();
    const { app, used } = appWith(provider);
    const original = start(generate(app, { clientRequestId }));
    await provider.started();

    const cancelled = await cancel(app, { clientRequestId }).expect(200);
    expect(cancelled.body).toEqual({ status: 'ok', cancelled: true,
      quota: { requestedCredits: 1, chargedCredits: 1, charged: true } });
    const answered = await original;
    expect(answered.status).toBe(409);
    expect(answered.body).toEqual(cancelledBody(1));
    expect(provider.signals[0]?.aborted).toBe(true);
    expect(await used()).toBe(1);

    // The media slot (limit 1) and the account's operation ticket are free again
    // while the first provider call is still pending.
    const next = await generate(app).expect(200);
    expect(next.body.quota).toMatchObject({ chargedCredits: 1 });
    expect(await used()).toBe(2);
    await cancel(app, { clientRequestId }).expect(200, { status: 'ok', cancelled: false });

    provider.settle();
    await tick();
    expect(provider.generate).toHaveBeenCalledTimes(2);
    expect(await used()).toBe(2);
  });

  it('keeps both Smart credits', async () => {
    const provider = pendingProvider();
    const { app, used } = appWith(provider, {
      config: readServerConfig({ AI_CAPTION_SMART_ENABLED: 'true' }), smartCaptionGenerationTimeoutMs: 2000
    });
    const original = start(generate(app, { clientRequestId, captionTier: 'smart', expectedCredits: 2 }));
    await provider.started();

    const cancelled = await cancel(app, { clientRequestId }).expect(200);
    expect(cancelled.body).toEqual({ status: 'ok', cancelled: true,
      quota: { requestedCredits: 2, chargedCredits: 2, charged: true } });
    const answered = await original;
    expect(answered.status).toBe(409);
    expect(answered.body).toEqual(cancelledBody(2));
    expect(await used()).toBe(2);
    provider.settle();
  });

  it('never reaches another account, even with the same id', async () => {
    const provider = pendingProvider(2);
    const { app, used } = appWith(provider, { maxConcurrentAiMediaRequests: 2 });
    const first = start(generate(app, { clientRequestId }));
    await provider.started(1);
    const second = start(generate(app, { clientRequestId }, otherUserId));
    await provider.started(2);

    await cancel(app, { clientRequestId }, otherUserId).expect(200, { status: 'ok', cancelled: true,
      quota: { requestedCredits: 1, chargedCredits: 1, charged: true } });
    expect((await second).status).toBe(409);
    expect(provider.signals[0]?.aborted).toBe(false);

    provider.settle();
    const answered = await first;
    expect(answered.status).toBe(200);
    expect(answered.body.quota).toMatchObject({ chargedCredits: 1 });
    expect(await used()).toBe(1);
    expect(await used(otherUserId)).toBe(1);
  });

  it('answers not cancelled for an id that only another account is running', async () => {
    const provider = pendingProvider();
    const { app, used } = appWith(provider);
    const original = start(generate(app, { clientRequestId }));
    await provider.started();

    await cancel(app, { clientRequestId }, otherUserId).expect(200, { status: 'ok', cancelled: false });
    expect(provider.signals[0]?.aborted).toBe(false);
    provider.settle();
    const answered = await original;
    expect(answered.status).toBe(200);
    expect(answered.body.quota).toMatchObject({ chargedCredits: 1 });
    expect(await used()).toBe(1);
  });

  it('keeps the first registration when the same account reuses a running id', async () => {
    const provider = pendingProvider(2);
    const { app, used } = appWith(provider, { maxConcurrentAiMediaRequests: 2 });
    const first = start(generate(app, { clientRequestId }));
    await provider.started(1);
    const second = start(generate(app, { clientRequestId }));
    await provider.started(2);

    await cancel(app, { clientRequestId }).expect(200);
    expect((await first).status).toBe(409);
    expect(provider.signals[1]?.aborted).toBe(false);
    provider.settle();
    expect((await second).status).toBe(200);
    expect(await used()).toBe(2);
  });

  it('answers not cancelled for an unknown or finished generation and leaves usage alone', async () => {
    const provider = pendingProvider(0);
    const { app, used } = appWith(provider);
    await cancel(app, { clientRequestId }).expect(200, { status: 'ok', cancelled: false });

    await generate(app, { clientRequestId }).expect(200);
    await cancel(app, { clientRequestId }).expect(200, { status: 'ok', cancelled: false });
    expect(await used()).toBe(1);
  });

  it.each([
    ['missing', {}],
    ['too short', { clientRequestId: 'short' }],
    ['too long', { clientRequestId: 'a'.repeat(65) }],
    ['with a space', { clientRequestId: 'cancel test request 0001' }],
    ['not a string', { clientRequestId: 1234567890123456 }]
  ])('refuses a %s id', async (_label, body) => {
    const { app } = appWith(pendingProvider(0));
    const refused = await cancel(app, body).expect(400);
    expect(refused.body).toMatchObject({ status: 'error', code: 'CAPTION_CANCEL_REQUEST_INVALID' });
    expect(typeof refused.body.message).toBe('string');
  });

  it('requires a signed-in account', async () => {
    const app = createApp({ config: readServerConfig({ AUTH_PROVIDER: 'firebase', FIREBASE_PROJECT_ID: 'postdee-test' }),
      firebaseVerifier: { verifyIdToken: async () => ({ id: userId, provider: 'firebase' }) } });
    await request(app).post('/captions/generate-from-clip/cancel').send({ clientRequestId }).expect(401);

    const bare = express();
    bare.use(express.json());
    const router = express.Router();
    registerCaptionRoutes(router, { generate: async () => generateLocalAffiliateCaption(['สินค้า']) },
      (_request, _response, next) => next(), createSubscriptionStore());
    bare.use(router);
    await request(bare).post('/captions/generate-from-clip/cancel').send({ clientRequestId })
      .expect(401, { status: 'error', message: 'Authenticated user is required' });
  });

  it('keeps a reservation that completes after the cancel and never calls the provider', async () => {
    const provider = pendingProvider(0);
    const { app, usage, used } = appWith(provider);
    const reserve = usage.reserve;
    let completeReservation!: () => void;
    const reservationPending = new Promise<void>(resolve => { completeReservation = resolve; });
    let reservationStarted = false;
    vi.spyOn(usage, 'reserve').mockImplementationOnce(async input => {
      reservationStarted = true;
      await reservationPending;
      return reserve(input);
    });
    const original = start(generate(app, { clientRequestId }));
    await vi.waitFor(() => { expect(reservationStarted).toBe(true); });

    const cancelling = start(cancel(app, { clientRequestId }));
    await new Promise<void>(resolve => setTimeout(resolve, 20));
    completeReservation();
    const cancelled = await cancelling;
    expect(cancelled.status).toBe(200);
    expect(cancelled.body).toEqual({ status: 'ok', cancelled: true,
      quota: { requestedCredits: 1, chargedCredits: 1, charged: true } });
    expect((await original).body).toEqual(cancelledBody(1));
    expect(provider.generate).not.toHaveBeenCalled();
    expect(await used()).toBe(1);
  });

  it.each([
    { label: 'reserves the price itself', creditsLeft: true },
    { label: 'charges nothing without credits left', creditsLeft: false }
  ])('when the cancel lands before the reservation, $label and never calls the provider', async ({ creditsLeft }) => {
    const usage = createInMemoryRealClipCaptionUsageStore();
    const reserve = vi.spyOn(usage, 'reserve');
    let ensureStarted = false;
    let finishEnsure!: () => void;
    const ensurePending = new Promise<void>(resolve => { finishEnsure = resolve; });
    const ensure = vi.fn(async () => {
      if (ensure.mock.calls.length > 1) return;
      ensureStarted = true;
      await ensurePending;
    });
    const userStore = { ensure } as unknown as UserStore;
    const generateCaption = vi.fn(async (input: RealClipCaptionGenerateInput) => generated(input));
    const subscriptions = createSubscriptionStore();
    vi.spyOn(subscriptions, 'getPlan').mockResolvedValue('STARTER');
    const app = express();
    app.use(express.json());
    const router = express.Router();
    registerCaptionRoutes(router, { generate: async () => generateLocalAffiliateCaption(['สินค้า']) },
      (_request, response, next) => { response.locals.authUser = { id: userId, provider: 'mock' }; next(); },
      subscriptions, undefined, usage, { generate: generateCaption }, async () => media,
      undefined, userStore);
    app.use(router);

    const original = start(request(app).post('/captions/generate-from-clip').send({ videoS3Key: videoKeyFor(userId), clientRequestId }));
    await vi.waitFor(() => { expect(ensureStarted).toBe(true); });
    // Another device used the last Starter credits after the first quota check.
    if (!creditsLeft) for (let index = 0; index < 50; index += 1) await usage.record({ userId, monthKey });
    const cancelling = start(request(app).post('/captions/generate-from-clip/cancel').send({ clientRequestId }));
    await new Promise<void>(resolve => setTimeout(resolve, 20));
    finishEnsure();

    const quota = creditsLeft
      ? { requestedCredits: 1, chargedCredits: 1, charged: true }
      : { requestedCredits: 1, chargedCredits: 0, charged: false };
    expect((await cancelling).body).toEqual({ status: 'ok', cancelled: true, quota });
    const answered = await original;
    expect(answered.status).toBe(409);
    expect(answered.body).toMatchObject({ code: 'CAPTION_GENERATION_CANCELLED', quota });
    expect(reserve).toHaveBeenCalledOnce();
    expect(generateCaption).not.toHaveBeenCalled();
    expect(await usage.countForMonth({ userId, monthKey })).toBe(creditsLeft ? 1 : 50);
  });

  it.each([
    ['without an id', {}],
    ['with a malformed id', { clientRequestId: 'not valid!' }],
    ['with a non-string id', { clientRequestId: { id: clientRequestId } }]
  ])('runs and charges a generation %s exactly as before', async (_label, body) => {
    const { app, used } = appWith(pendingProvider(0));
    const answered = await generate(app, body).expect(200);
    expect(answered.body).toMatchObject({ status: 'ok', model: 'test-ai',
      quota: { requestedCredits: 1, chargedCredits: 1 } });
    expect(answered.body.quota).not.toHaveProperty('charged');
    expect(await used()).toBe(1);
  });

  it('still refunds a closed connection that carried an id, and a later cancel cannot keep the charge', async () => {
    const provider = pendingProvider();
    const { app, usage, used } = appWith(provider);
    const release = usage.release!.bind(usage);
    let releaseStarted = false;
    let finishRelease!: () => void;
    const releasePending = new Promise<void>(resolve => { finishRelease = resolve; });
    vi.spyOn(usage, 'release').mockImplementationOnce(async record => {
      releaseStarted = true;
      await releasePending;
      return release(record);
    });
    const server = app.listen(0, '127.0.0.1');
    await once(server, 'listening');
    const address = server.address();
    if (!address || typeof address === 'string') throw new Error('Missing test server port');
    const client = httpRequest({ host: '127.0.0.1', port: address.port, path: '/captions/generate-from-clip', method: 'POST',
      headers: { 'content-type': 'application/json', 'x-postdee-user-id': userId, 'x-postdee-subscription-plan': 'PRO' } });
    client.on('error', () => undefined);
    client.end(JSON.stringify({ videoS3Key: videoKeyFor(userId), clientRequestId }));
    try {
      await provider.started();
      client.destroy();
      await vi.waitFor(() => { expect(releaseStarted).toBe(true); });
      // The refund is still being written: the generation is registered but
      // already interrupted, so the cancel has nothing to keep.
      await cancel(app, { clientRequestId }).expect(200, { status: 'ok', cancelled: false });
      finishRelease();
      await vi.waitFor(async () => {
        expect(provider.signals[0]?.aborted).toBe(true);
        expect(await used()).toBe(0);
      });
    } finally {
      finishRelease();
      provider.settle();
      client.destroy();
      await new Promise<void>((resolve, reject) => server.close(error => error ? reject(error) : resolve()));
    }
  });

  it('logs seller_cancelled in the trace line', async () => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
    const provider = pendingProvider();
    const { app } = appWith(provider);
    const original = start(generate(app, { clientRequestId }));
    await provider.started();
    await cancel(app, { clientRequestId }).expect(200);
    await original;
    await vi.waitFor(() => {
      const traces = info.mock.calls.filter(call => call[0] === 'AI caption trace')
        .map(call => JSON.parse(String(call[1])) as { outcome: string; status: number | null });
      expect(traces).toContainEqual(expect.objectContaining({ outcome: 'seller_cancelled', status: 409 }));
    });
    provider.settle();
  });
});

// The paid request never left the phone: the seller still confirmed paying.
describe('seller cancel before the paid request was sent', () => {
  const notStarted = { clientRequestId, requestSent: false, captionTier: 'standard', expectedCredits: 1,
    pricingModel: 'per_generation' };
  const cancelBeforeSending = (app: express.Express, body: object = {}, owner = userId, plan = 'PRO') => request(app)
    .post('/captions/generate-from-clip/cancel').set('x-postdee-user-id', owner)
    .set('x-postdee-subscription-plan', plan).send({ ...notStarted, ...body });
  const charged = (credits: number) => ({ status: 'ok', cancelled: true,
    quota: { requestedCredits: credits, chargedCredits: credits, charged: true } });
  const uncharged = (requestedCredits: number) => ({ status: 'ok', cancelled: true,
    quota: { requestedCredits, chargedCredits: 0, charged: false } });

  it('charges the Standard price once, also for repeated and concurrent cancels', async () => {
    const { app, used } = appWith(pendingProvider(0));
    const [first, second] = await Promise.all([start(cancelBeforeSending(app)), start(cancelBeforeSending(app))]);
    expect(first.body).toEqual(charged(1));
    expect(second.body).toEqual(charged(1));
    expect(await used()).toBe(1);

    await cancelBeforeSending(app).expect(200, charged(1));
    expect(await used()).toBe(1);
  });

  it('charges both Smart credits when Smart is enabled', async () => {
    const { app, used } = appWith(pendingProvider(0), { config: readServerConfig({ AI_CAPTION_SMART_ENABLED: 'true' }) });
    await cancelBeforeSending(app, { captionTier: 'smart', expectedCredits: 2 }).expect(200, charged(2));
    expect(await used()).toBe(2);
  });

  it.each([
    { label: 'a plan without AI captions', body: {}, plan: 'BASIC', requested: 1 },
    { label: 'Smart while it is disabled', body: { captionTier: 'smart', expectedCredits: 2 }, plan: 'PRO', requested: 2 },
    { label: 'a wrong expected price', body: { expectedCredits: 2 }, plan: 'PRO', requested: 1 },
    { label: 'a missing pricing model', body: { pricingModel: undefined }, plan: 'PRO', requested: 1 },
    { label: 'an unknown pricing model', body: { pricingModel: 'per_channel' }, plan: 'PRO', requested: 1 },
    { label: 'an unknown tier', body: { captionTier: 'premium' }, plan: 'PRO', requested: 0 }
  ])('charges nothing for $label', async ({ body, plan, requested }) => {
    const { app, used } = appWith(pendingProvider(0));
    await cancelBeforeSending(app, body, userId, plan).expect(200, uncharged(requested));
    expect(await used()).toBe(0);
  });

  it('charges nothing when the account has no credits left', async () => {
    const { app, usage, used } = appWith(pendingProvider(0));
    for (let index = 0; index < 50; index += 1) await usage.record({ userId, monthKey });
    await cancelBeforeSending(app, {}, userId, 'STARTER').expect(200, uncharged(1));
    expect(await used()).toBe(50);
  });

  it('uses purchased credits once the monthly allowance is used up, like a generation', async () => {
    const monthlyAddonStore = createInMemoryMonthlyAddonStore();
    await monthlyAddonStore.applyPurchase({ userId, productId: 'postdee_post_ai_49', transactionId: 'cancel-addon',
      store: 'PLAY_STORE', environment: 'SANDBOX', purchasedAt: new Date(Date.now() - 60_000).toISOString() });
    const usage = createInMemoryRealClipCaptionUsageStore({ monthlyAddonStore });
    for (let index = 0; index < 50; index += 1) await usage.record({ userId, monthKey });
    const app = createApp({ realClipCaptionUsageStore: usage, monthlyAddonStore });
    await cancelBeforeSending(app, {}, userId, 'STARTER').expect(200, charged(1));
    expect(await usage.countAddonUsages({ userId })).toBe(1);
  });

  it('never charges an id that already reached the generate route', async () => {
    const { app, used } = appWith(pendingProvider(0));
    await generate(app, { clientRequestId }).expect(200);
    await cancelBeforeSending(app).expect(200, { status: 'ok', cancelled: false });
    expect(await used()).toBe(1);
  });

  it('lets a running generation win over a not-sent claim and charges once', async () => {
    const provider = pendingProvider();
    const { app, used } = appWith(provider);
    const original = start(generate(app, { clientRequestId }));
    await provider.started();
    await cancelBeforeSending(app).expect(200, charged(1));
    expect((await original).body).toEqual(cancelledBody(1));
    expect(await used()).toBe(1);
    provider.settle();
  });

  it('refuses to run a generation whose id was already charged by a cancel', async () => {
    const provider = pendingProvider(0);
    const deleteObject = vi.fn(async () => undefined);
    const { app, used } = appWith(provider, {
      config: readServerConfig({ VIDEO_STORAGE: 'r2', CLOUDFLARE_R2_BUCKET: 'caption-test' }),
      r2Client: { createPresignedUploadUrl: async () => 'https://r2.test/upload',
        createPresignedDownloadUrl: async () => 'https://r2.test/download', deleteObject }
    });
    await cancelBeforeSending(app).expect(200, charged(1));
    const refused = await generate(app, { clientRequestId, deleteAfterUse: true }).expect(409);
    expect(refused.body).toEqual({ status: 'error', code: 'CAPTION_GENERATION_CANCELLED',
      message: 'Caption generation was cancelled.', quota: { requestedCredits: 1, chargedCredits: 0, charged: false } });
    expect(provider.generate).not.toHaveBeenCalled();
    expect(deleteObject).toHaveBeenCalledOnce();
    expect(await used()).toBe(1);
  });

  it('forgets a remembered id after 15 minutes', async () => {
    let current = new Date('2026-11-16T10:00:00.000Z');
    const provider = pendingProvider(0);
    const { app, usage } = appWith(provider, { now: () => current });
    const novemberUsage = () => usage.countForMonth({ userId, monthKey: '2026-11' });
    await cancelBeforeSending(app).expect(200, charged(1));

    current = new Date('2026-11-16T10:14:59.000Z');
    await generate(app, { clientRequestId }).expect(409);
    await cancelBeforeSending(app).expect(200, charged(1));
    expect(await novemberUsage()).toBe(1);

    current = new Date('2026-11-16T10:15:01.000Z');
    await generate(app, { clientRequestId }).expect(200);
    expect(provider.generate).toHaveBeenCalledOnce();
    expect(await novemberUsage()).toBe(2);
  });

  it('keeps each account to its own charge with the same id', async () => {
    const { app, used } = appWith(pendingProvider(0));
    await generate(app, { clientRequestId }, otherUserId).expect(200);
    await cancelBeforeSending(app).expect(200, charged(1));
    await cancelBeforeSending(app, {}, otherUserId).expect(200, { status: 'ok', cancelled: false });
    expect(await used()).toBe(1);
    expect(await used(otherUserId)).toBe(1);

    const third = 'third-account';
    await cancelBeforeSending(app, {}, third).expect(200, charged(1));
    expect(await used(third)).toBe(1);
    expect(await used()).toBe(1);
  });

  it('writes one cancel trace line without account or request ids', async () => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
    const { app } = appWith(pendingProvider(0));
    await cancelBeforeSending(app).expect(200, charged(1));
    await cancelBeforeSending(app).expect(200, charged(1));
    const traces = info.mock.calls.filter(call => call[0] === 'AI caption cancel trace');
    expect(traces).toEqual([['AI caption cancel trace', JSON.stringify({ tier: 'standard', started: false, chargedCredits: 1 })]]);
    expect(JSON.stringify(info.mock.calls)).not.toContain(clientRequestId);
    expect(JSON.stringify(info.mock.calls)).not.toContain(userId);
  });

  it.each([
    ['missing', {}],
    ['true', { requestSent: true }],
    ['a string', { requestSent: 'false' }]
  ])('answers not cancelled for an unknown id when requestSent is %s', async (_label, body) => {
    const { app, used } = appWith(pendingProvider(0));
    await cancel(app, { clientRequestId, captionTier: 'standard', expectedCredits: 1,
      pricingModel: 'per_generation', ...body }).expect(200, { status: 'ok', cancelled: false });
    expect(await used()).toBe(0);
  });
});

describe('caption cancel registry', () => {
  it('answers not cancelled when the generation ends without settling the cancel', async () => {
    const registry = createCaptionCancelRegistry();
    const abort = vi.fn(() => true);
    const entry = registry.register(userId, clientRequestId, abort);
    const waiting = registry.cancel(userId, clientRequestId);
    expect(abort).toHaveBeenCalledOnce();
    entry?.finish();
    await expect(waiting).resolves.toEqual({ cancelled: false });
    await expect(registry.cancel(userId, clientRequestId)).resolves.toEqual({ cancelled: false });
  });

  it('gives a second cancel the same answer without aborting twice', async () => {
    const registry = createCaptionCancelRegistry();
    const abort = vi.fn(() => true);
    const entry = registry.register(userId, clientRequestId, abort);
    const first = registry.cancel(userId, clientRequestId);
    const second = registry.cancel(userId, clientRequestId);
    const quota = { requestedCredits: 1, chargedCredits: 1, charged: true };
    entry?.settleCancelled(quota);
    entry?.finish();
    await expect(first).resolves.toEqual({ cancelled: true, quota });
    await expect(second).resolves.toEqual({ cancelled: true, quota });
    expect(abort).toHaveBeenCalledOnce();
  });

  it('answers at once when the generation was already interrupted', async () => {
    const registry = createCaptionCancelRegistry();
    registry.register(userId, clientRequestId, () => false);
    await expect(registry.cancel(userId, clientRequestId)).resolves.toEqual({ cancelled: false });
  });

  it('keys by account and keeps the first registration of a key', () => {
    const registry = createCaptionCancelRegistry();
    expect(registry.register(userId, clientRequestId, () => true)).toBeDefined();
    expect(registry.register(userId, clientRequestId, () => true)).toBeUndefined();
    expect(registry.register(otherUserId, clientRequestId, () => true)).toBeDefined();
  });
});
