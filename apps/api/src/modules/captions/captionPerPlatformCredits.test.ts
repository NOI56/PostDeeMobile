import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createSubscriptionStore, type SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { registerCaptionRoutes } from './captionRoutes.js';
import { generateLocalAffiliateCaption, generateLocalRealClipCaption } from './captionService.js';
import { createInMemoryRealClipCaptionUsageStore } from './captionUsageStore.js';
import type { RealClipCaptionGenerateInput } from './realClipCaptionProvider.js';

const platforms = ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'];
const userId = 'credit-owner';
const monthKey = '2026-10';
const videoS3Key = `uploads/${userId}/clip/source.mp4`;
const fixture = ({ addonCredits = 0, fail = false, plan = 'STARTER' as SubscriptionPlan } = {}) => {
  const monthlyAddonStore = { readCredits: async () => ({ postUnits: 0, aiCaptions: addonCredits }) };
  const usage = createInMemoryRealClipCaptionUsageStore({ monthlyAddonStore });
  const subscriptions = createSubscriptionStore();
  vi.spyOn(subscriptions, 'getPlan').mockResolvedValue(plan);
  const generate = vi.fn(async (input: RealClipCaptionGenerateInput) => {
    if (fail) throw new Error('provider unavailable');
    return { ...generateLocalRealClipCaption(input), model: 'test-ai' };
  });
  const fetchMedia = vi.fn(async () => ({ data: new Uint8Array([1]), mimeType: 'video/mp4' }));
  const cleanup = vi.fn(async (_key: string) => {});
  const app = express();
  const router = express.Router();
  app.use(express.json());
  registerCaptionRoutes(router, { generate: async () => generateLocalAffiliateCaption(['สินค้า']) },
    (_req, res, next) => { res.locals.authUser = { id: userId, provider: 'mock' }; next(); },
    subscriptions, undefined, usage, { generate }, fetchMedia, cleanup, undefined,
    { monthlyAddonStore, now: () => new Date('2026-10-25T00:00:00.000Z'), smartCaptionsEnabled: true });
  app.use(router);
  const seed = async (count: number) => {
    for (let index = 0; index < count; index++) await usage.record({ userId, monthKey });
  };
  const post = (body: object) => request(app).post('/captions/generate-from-clip').send({ videoS3Key, ...body });
  return { app, usage, generate, fetchMedia, cleanup, seed, post };
};

describe('caption credits for installed per-channel clients', () => {
  it('uses all 220 Business credits before retained top-ups at the lower generation price', async () => {
    const { seed, post, usage, generate } = fixture({ plan: 'BUSINESS', addonCredits: 3 });
    await seed(219);
    const response = await post({ platforms, expectedCredits: 4 }).expect(200);
    expect(response.body.quota).toMatchObject({ limit: 220, usedThisMonth: 220,
      remainingThisMonth: 0, addonRemaining: 3, requestedCredits: 1, chargedCredits: 1 });
    expect(await usage.countAddonUsages({ userId })).toBe(0);
    expect(generate.mock.calls[0]?.[0].mode).toBe('AUDIO_WITH_FRAMES');
    for (let index = 0; index < 3; index++) await post({ platforms, expectedCredits: 4 }).expect(200);
    await post({ platforms, expectedCredits: 4 }).expect(429);
    expect(generate).toHaveBeenCalledTimes(4);
    expect(await usage.countForMonth({ userId, monthKey })).toBe(220);
  });

  it.each([1, 2, 3, 4])('accepts a former quote of %s credits and charges one in one provider call', async cost => {
    const { usage, generate, post } = fixture();
    const response = await post({ platforms: platforms.slice(0, cost), expectedCredits: cost }).expect(200);
    expect(response.body.quota).toMatchObject({ requestedCredits: 1, chargedCredits: 1,
      usedThisMonth: 1, remainingThisMonth: 49 });
    expect(await usage.countForMonth({ userId, monthKey })).toBe(1);
    expect(generate).toHaveBeenCalledOnce();
  });

  it('keeps shared captions and old single-channel requests at one credit', async () => {
    const { post } = fixture();
    for (const body of [{}, { platforms: ['TIKTOK'] }]) {
      const response = await post(body).expect(200);
      expect(response.body.quota).toMatchObject({ requestedCredits: 1, chargedCredits: 1 });
    }
  });

  it.each([0, 2, 3, 5, '4', null])('rejects mismatched multi-channel cost %s without debit', async expectedCredits => {
    const { post, usage, generate, fetchMedia, cleanup } = fixture();
    const response = await post({ platforms, expectedCredits, deleteAfterUse: true }).expect(409);
    expect(response.body).toMatchObject({ code: 'AI_CAPTION_COST_CONFIRMATION_REQUIRED',
      quota: { requiredCredits: 1, chargedCredits: 0 } });
    expect(await usage.countForMonth({ userId, monthKey })).toBe(0);
    expect(generate).not.toHaveBeenCalled();
    expect(fetchMedia).not.toHaveBeenCalled();
    expect(cleanup).toHaveBeenCalledExactlyOnceWith(videoS3Key);
  });

  it('also rejects a supplied incorrect shared-caption price', async () => {
    const { post, usage, generate } = fixture();
    await post({ expectedCredits: 4 }).expect(409);
    expect(await usage.countForMonth({ userId, monthKey })).toBe(0);
    expect(generate).not.toHaveBeenCalled();
  });

  it('reports an exhausted balance and reserves nothing for a generation', async () => {
    const { seed, post, usage, generate, fetchMedia } = fixture();
    await seed(50);
    const response = await post({ platforms, expectedCredits: 4 }).expect(429);
    expect(response.body.quota).toMatchObject({ requiredCredits: 1, usedThisMonth: 50,
      remainingThisMonth: 0, addonRemaining: 0, availableGenerations: 0 });
    expect(await usage.countForMonth({ userId, monthKey })).toBe(50);
    expect(generate).not.toHaveBeenCalled();
    expect(fetchMedia).not.toHaveBeenCalled();
  });

  it('spends the monthly balance first and completes the batch from purchased credits', async () => {
    const { seed, post, usage } = fixture({ addonCredits: 1 });
    await seed(49);
    const response = await post({ platforms, captionTier: 'smart', expectedCredits: 8 }).expect(200);
    expect(response.body.quota).toMatchObject({ requestedCredits: 2, chargedCredits: 2,
      usedThisMonth: 50, remainingThisMonth: 0, addonRemaining: 0, availableGenerations: 0 });
    expect(await usage.countAddonUsages({ userId })).toBe(1);
  });

  it('can fund all four channels from retained purchased credits after monthly exhaustion', async () => {
    const { seed, post, usage } = fixture({ addonCredits: 1 });
    await seed(50);
    const response = await post({ platforms, expectedCredits: 4 }).expect(200);
    expect(response.body.quota).toMatchObject({ chargedCredits: 1, usedThisMonth: 50,
      remainingThisMonth: 0, addonRemaining: 0, availableGenerations: 0 });
    expect(await usage.countAddonUsages({ userId })).toBe(1);
  });

  it('leaves purchased credits untouched when the remaining one cannot fund Smart', async () => {
    const { seed, post, usage, generate } = fixture({ addonCredits: 1 });
    await seed(50);
    const response = await post({ platforms, captionTier: 'smart', expectedCredits: 8 }).expect(429);
    expect(response.body.quota).toMatchObject({ requiredCredits: 2, remainingThisMonth: 0,
      addonRemaining: 1, availableGenerations: 1 });
    expect(await usage.countForMonth({ userId, monthKey })).toBe(50);
    expect(await usage.countAddonUsages({ userId })).toBe(0);
    expect(generate).not.toHaveBeenCalled();
  });

  it('refunds both mixed Smart credits after provider failure while preserving previous usage', async () => {
    const { seed, post, usage, generate } = fixture({ addonCredits: 1, fail: true });
    await seed(49);
    const response = await post({ platforms, captionTier: 'smart', expectedCredits: 8 }).expect(200);
    expect(response.body).toMatchObject({ isFallback: true, quota: { requestedCredits: 2,
      chargedCredits: 0, charged: false, usedThisMonth: 49, remainingThisMonth: 1, addonRemaining: 1 } });
    expect(await usage.countForMonth({ userId, monthKey })).toBe(49);
    expect(await usage.countAddonUsages({ userId })).toBe(0);
    expect(generate).toHaveBeenCalledOnce();
  });

  it('does not claim a refund when the atomic batch release fails', async () => {
    const { post, usage } = fixture({ fail: true });
    vi.spyOn(usage, 'release').mockRejectedValue(new Error('database unavailable'));
    const response = await post({ platforms, expectedCredits: 4 }).expect(200);
    expect(response.body).toMatchObject({ isFallback: true, quota: { requestedCredits: 1,
      chargedCredits: 1, charged: true, usedThisMonth: 1, remainingThisMonth: 49 } });
    expect(await usage.countForMonth({ userId, monthKey })).toBe(1);
  });

  it('allows only one concurrent four-channel request to spend the final credit', async () => {
    const { seed, post, usage, generate } = fixture();
    await seed(49);
    const responses = await Promise.all([post({ platforms, expectedCredits: 4 }), post({ platforms, expectedCredits: 4 })]);
    expect(responses.map(response => response.status).sort()).toEqual([200, 429]);
    expect(await usage.countForMonth({ userId, monthKey })).toBe(50);
    expect(generate).toHaveBeenCalledOnce();
  });
});
