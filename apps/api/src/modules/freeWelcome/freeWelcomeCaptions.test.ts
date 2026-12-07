import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import type { AuthUser } from '../auth/authTypes.js';
import { registerCaptionRoutes } from '../captions/captionRoutes.js';
import { generateLocalAffiliateCaption, generateLocalRealClipCaption } from '../captions/captionService.js';
import { createInMemoryRealClipCaptionUsageStore } from '../captions/captionUsageStore.js';
import type { RealClipCaptionGenerateInput } from '../captions/realClipCaptionProvider.js';
import { createPostStore } from '../posts/postStore.js';
import { createSubscriptionStore, type SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import {
  createFreeWelcomeService,
  createInMemoryFreeWelcomeGrantStore,
  type FreeWelcomeGrantStore
} from './freeWelcomeGrant.js';

// Basic's welcome AI caption credits (owner decision 2026-12-07): the same
// mode and prices as paid plans (Standard 1, Smart 2), never add-on credits.
const userId = 'welcome-caption-owner';
const videoS3Key = `uploads/${userId}/clip/source.mp4`;
const frameKey = `uploads/${userId}/clip/frame_0.jpg`;
const paidMonthKey = '2026-12';
const welcomeKey = 'free-welcome';

const fixture = ({ plan = 'BASIC', phoneVerified = true, phoneNumber = '+66811112222', addonCredits = 10,
  grants = createInMemoryFreeWelcomeGrantStore() }: {
  plan?: SubscriptionPlan; phoneVerified?: boolean; phoneNumber?: string; addonCredits?: number;
  grants?: FreeWelcomeGrantStore;
} = {}) => {
  let clock = new Date('2026-12-07T10:00:00.000Z');
  const monthlyAddonStore = { readCredits: vi.fn(async () => ({ postUnits: 0, aiCaptions: addonCredits })) };
  const usage = createInMemoryRealClipCaptionUsageStore({ monthlyAddonStore, now: () => clock.toISOString() });
  const subscriptions = createSubscriptionStore();
  vi.spyOn(subscriptions, 'getPlan').mockResolvedValue(plan);
  const generate = vi.fn(async (input: RealClipCaptionGenerateInput) =>
    ({ ...generateLocalRealClipCaption(input), model: 'test-ai' }));
  const fetchMedia = vi.fn(async (_key: string, options?: { kind: string }) => options?.kind === 'frame'
    ? { data: new Uint8Array(1), mimeType: 'image/jpeg' } : { data: new Uint8Array(1), mimeType: 'video/mp4' });
  const ensure = vi.fn(async (user: AuthUser) => ({ id: user.id }));
  const postStore = createPostStore();
  let authUser: AuthUser = { id: userId, provider: 'mock', phoneVerified, phoneNumber };
  const app = express();
  const router = express.Router();
  app.use(express.json());
  registerCaptionRoutes(router, { generate: async () => generateLocalAffiliateCaption(['สินค้า']) },
    (_req, res, next) => { res.locals.authUser = authUser; next(); },
    subscriptions, undefined, usage, { generate }, fetchMedia, async () => {},
    { ensure } as never, {
      monthlyAddonStore,
      now: () => clock,
      smartCaptionsEnabled: true,
      freeWelcome: createFreeWelcomeService({ store: grants }),
      postStore
    });
  app.use(router);
  return {
    app, usage, generate, ensure, monthlyAddonStore, postStore,
    setClock: (value: string) => { clock = new Date(value); },
    setUser: (next: Partial<AuthUser>) => { authUser = { ...authUser, ...next }; },
    post: (body: object = {}) => request(app).post('/captions/generate-from-clip')
      .send({ videoS3Key, selectedFrameKeys: [frameKey], ...body }),
    quota: async () => (await request(app).get('/captions/quota').expect(200)).body,
    welcomeUsed: () => usage.countForMonth({ userId, monthKey: welcomeKey }),
    addonUsed: () => usage.countAddonUsages({ userId })
  };
};

describe('welcome AI caption credits', () => {
  it('lets an active Basic member write Standard and Smart captions from the welcome pool', async () => {
    const { post, generate, welcomeUsed, addonUsed, usage } = fixture();
    const standard = await post({ pricingModel: 'per_generation', expectedCredits: 1 }).expect(200);
    expect(standard.body).toMatchObject({ captionTier: 'standard', quota: {
      limit: 5, usedThisMonth: 1, remainingThisMonth: 4, addonRemaining: 0, availableGenerations: 4,
      requestedCredits: 1, chargedCredits: 1 } });
    // Same mode as paid plans: clip audio plus still frames.
    expect(generate.mock.calls[0]?.[0]).toMatchObject({ mode: 'AUDIO_WITH_FRAMES' });
    expect(generate.mock.calls[0]?.[0].frames).toHaveLength(1);
    const smart = await post({ captionTier: 'smart', pricingModel: 'per_generation', expectedCredits: 2 }).expect(200);
    expect(smart.body.quota).toMatchObject({ limit: 5, usedThisMonth: 3, remainingThisMonth: 2, chargedCredits: 2 });
    expect(await welcomeUsed()).toBe(3);
    expect(await addonUsed()).toBe(0);
    expect(await usage.countForMonth({ userId, monthKey: paidMonthKey })).toBe(0);
  });

  it('answers the existing quota-reached refusal when the welcome pool is too small, never using add-on credits', async () => {
    const { post, welcomeUsed, addonUsed, monthlyAddonStore } = fixture({ addonCredits: 50 });
    for (let index = 0; index < 2; index += 1) {
      await post({ captionTier: 'smart', pricingModel: 'per_generation', expectedCredits: 2 }).expect(200);
    }
    const refused = await post({ captionTier: 'smart', pricingModel: 'per_generation', expectedCredits: 2 }).expect(429);
    expect(refused.body).toMatchObject({ code: 'AI_CAPTION_QUOTA_REACHED', quota: {
      limit: 5, usedThisMonth: 4, remainingThisMonth: 1, addonRemaining: 0, availableGenerations: 1, requiredCredits: 2 } });
    await post({ pricingModel: 'per_generation', expectedCredits: 1 }).expect(200);
    await post({ pricingModel: 'per_generation', expectedCredits: 1 }).expect(429);
    expect(await welcomeUsed()).toBe(5);
    expect(await addonUsed()).toBe(0);
    expect(monthlyAddonStore.readCredits).not.toHaveBeenCalled();
  });

  it('refunds a generation the AI could not finish, as on paid plans', async () => {
    const { post, generate, welcomeUsed } = fixture();
    generate.mockRejectedValueOnce(new Error('provider down'));
    const errors = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const response = await post().expect(200);
    expect(response.body).toMatchObject({ isFallback: true, quota: { charged: false, chargedCredits: 0 } });
    expect(await welcomeUsed()).toBe(0);
    errors.mockRestore();
  });

  it.each([
    ['PHONE_REQUIRED', { phoneVerified: false }],
    ['PHONE_ALREADY_USED', {}]
  ] as const)('refuses %s with the paid-plan answer', async (status, options) => {
    const grants = createInMemoryFreeWelcomeGrantStore();
    if (status === 'PHONE_ALREADY_USED') {
      await createFreeWelcomeService({ store: grants }).read({
        authUser: { id: 'someone-else', provider: 'mock', phoneVerified: true, phoneNumber: '+66811112222' },
        plan: 'BASIC', now: new Date('2026-12-01T00:00:00.000Z')
      });
    }
    const { post, generate, welcomeUsed } = fixture({ grants, ...options });
    const response = await post().expect(402);
    expect(response.body).toEqual({ status: 'error', code: 'PAID_PLAN_REQUIRED',
      message: 'AI caption from a real clip requires Starter or Pro', freeWelcomeStatus: status });
    expect(generate).not.toHaveBeenCalled();
    expect(await welcomeUsed()).toBe(0);
  });

  it('refuses after the grant expires', async () => {
    const { post, quota, setClock } = fixture();
    await post().expect(200);
    setClock('2027-01-06T10:00:00.000Z');
    const response = await post().expect(402);
    expect(response.body).toMatchObject({ code: 'PAID_PLAN_REQUIRED', freeWelcomeStatus: 'EXPIRED' });
    expect((await quota()).quota).toEqual({ limit: 0, usedThisMonth: 1, remainingThisMonth: 0, addonRemaining: 0,
      availableGenerations: 0 });
  });

  it('fails closed when the grant cannot be checked', async () => {
    const { post, generate } = fixture({ grants: { claim: async () => { throw new Error('database down'); } } });
    const errors = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const response = await post().expect(503);
    expect(response.body.code).toBe('FREE_WELCOME_UNAVAILABLE');
    expect(generate).not.toHaveBeenCalled();
    errors.mockRestore();
  });

  it('reports the welcome pool in the quota answer', async () => {
    const { post, quota, ensure, postStore } = fixture({ addonCredits: 50 });
    const before = await quota();
    expect(ensure).toHaveBeenCalled();
    expect(before).toMatchObject({ plan: 'BASIC',
      quota: { limit: 5, usedThisMonth: 0, remainingThisMonth: 5, addonRemaining: 0, availableGenerations: 5,
        expiresAt: '2027-01-06T10:00:00.000Z' },
      freeWelcome: { postUnits: 5, aiCaptions: 5, days: 30, status: 'ACTIVE', startedAt: '2026-12-07T10:00:00.000Z',
        expiresAt: '2027-01-06T10:00:00.000Z', remainingPostUnits: 5, remainingAiCaptions: 5 } });
    await post({ captionTier: 'smart', pricingModel: 'per_generation', expectedCredits: 2 }).expect(200);
    await postStore.createWithinMonthlyLimit({ userId, caption: 'c', videoS3Key, platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
      monthlyPostUnitLimit: 5, quotaWindow: { start: '2026-12-07T10:00:00.000Z', end: '2027-01-06T10:00:00.000Z' },
      now: '2026-12-07T11:00:00.000Z' });
    expect(await quota()).toMatchObject({
      quota: { limit: 5, usedThisMonth: 2, remainingThisMonth: 3, addonRemaining: 0, availableGenerations: 3 },
      freeWelcome: { remainingPostUnits: 3, remainingAiCaptions: 3 } });
  });

  it('reports an unverified member without claiming anything', async () => {
    const grants = createInMemoryFreeWelcomeGrantStore();
    const claim = vi.spyOn(grants, 'claim');
    const { quota } = fixture({ grants, phoneVerified: false });
    expect(await quota()).toMatchObject({
      quota: { limit: 0, usedThisMonth: 0, remainingThisMonth: 0, addonRemaining: 0, availableGenerations: 0 },
      freeWelcome: { status: 'PHONE_REQUIRED', startedAt: null } });
    expect((await quota()).quota).not.toHaveProperty('expiresAt');
    expect(claim).not.toHaveBeenCalled();
  });

  it('charges a cancel before sending from the welcome pool, and nothing without a grant', async () => {
    const { app, welcomeUsed, addonUsed, setUser } = fixture();
    const cancel = (clientRequestId: string, body: object = {}) => request(app).post('/captions/generate-from-clip/cancel')
      .send({ clientRequestId, requestSent: false, captionTier: 'smart', pricingModel: 'per_generation',
        expectedCredits: 2, ...body }).expect(200);
    const charged = await cancel('welcome-cancel-request-01');
    expect(charged.body).toEqual({ status: 'ok', cancelled: true,
      quota: { requestedCredits: 2, chargedCredits: 2, charged: true } });
    expect(await welcomeUsed()).toBe(2);
    setUser({ phoneVerified: false });
    const free = await cancel('welcome-cancel-request-02', { captionTier: 'standard', expectedCredits: 1 });
    expect(free.body.quota).toEqual({ requestedCredits: 1, chargedCredits: 0, charged: false });
    expect(await welcomeUsed()).toBe(2);
    expect(await addonUsed()).toBe(0);
  });

  it('keeps paid plans on their monthly credits and add-ons', async () => {
    const grants = createInMemoryFreeWelcomeGrantStore();
    const claim = vi.spyOn(grants, 'claim');
    const { post, quota, usage, welcomeUsed } = fixture({ plan: 'STARTER', grants });
    await post().expect(200);
    expect(await usage.countForMonth({ userId, monthKey: paidMonthKey })).toBe(1);
    expect(await welcomeUsed()).toBe(0);
    const body = await quota();
    expect(body.quota).toEqual({ limit: 50, usedThisMonth: 1, remainingThisMonth: 49, addonRemaining: 10,
      availableGenerations: 59 });
    expect(body).not.toHaveProperty('freeWelcome');
    expect(claim).not.toHaveBeenCalled();
  });
});
