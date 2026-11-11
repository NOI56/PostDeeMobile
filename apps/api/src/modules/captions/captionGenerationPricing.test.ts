import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createSubscriptionStore } from '../subscriptions/subscriptionStore.js';
import { registerCaptionRoutes } from './captionRoutes.js';
import { generateLocalAffiliateCaption, generateLocalRealClipCaption } from './captionService.js';
import { createInMemoryRealClipCaptionUsageStore } from './captionUsageStore.js';
import type { RealClipCaptionGenerateInput } from './realClipCaptionProvider.js';

const platforms = ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'];
const userId = 'generation-price-owner';
const monthKey = '2026-11';
const videoS3Key = `uploads/${userId}/clip/source.mp4`;

const fixture = ({ fail = false, addonCredits = 0 } = {}) => {
  const monthlyAddonStore = { readCredits: async () => ({ postUnits: 0, aiCaptions: addonCredits }) };
  const usage = createInMemoryRealClipCaptionUsageStore({ monthlyAddonStore });
  const subscriptions = createSubscriptionStore();
  vi.spyOn(subscriptions, 'getPlan').mockResolvedValue('STARTER');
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
    { monthlyAddonStore, now: () => new Date('2026-11-11T00:00:00.000Z'), smartCaptionsEnabled: true });
  app.use(router);
  const seed = async (count: number) => {
    for (let index = 0; index < count; index++) await usage.record({ userId, monthKey });
  };
  const post = (body: object) => request(app).post('/captions/generate-from-clip').send({ videoS3Key, ...body });
  return { app, usage, generate, fetchMedia, cleanup, seed, post };
};

describe('AI caption price per generation', () => {
  it.each(['standard', 'smart'] as const)('advertises the %s price per generation without dropping legacy fields', async tier => {
    const { app } = fixture();
    const response = await request(app).get('/captions/quota').expect(200);
    expect(response.body.captionPricingModel).toBe('per_generation');
    expect(response.body.captionTiers).toContainEqual({ id: tier, enabled: true,
      creditsPerGeneration: tier === 'smart' ? 2 : 1, creditsPerChannel: tier === 'smart' ? 2 : 1 });
  });

  it.each(['standard', 'smart'] as const)('charges one %s generation for any number of channels', async captionTier => {
    const cost = captionTier === 'smart' ? 2 : 1;
    for (const count of [0, 1, 2, 3, 4]) {
      const { usage, generate, post } = fixture();
      const response = await post({ captionTier, ...(count ? { platforms: platforms.slice(0, count) } : {}),
        pricingModel: 'per_generation', expectedCredits: cost }).expect(200);
      expect(response.body.quota).toMatchObject({ requestedCredits: cost, chargedCredits: cost,
        usedThisMonth: cost, remainingThisMonth: 50 - cost });
      expect(await usage.countForMonth({ userId, monthKey })).toBe(cost);
      expect(generate).toHaveBeenCalledOnce();
      expect(Object.keys(response.body.platformCaptions ?? {})).toHaveLength(count);
    }
  });

  it.each(['standard', 'smart'] as const)('accepts installed apps quoting the former %s price but charges the lower current price', async captionTier => {
    const cost = captionTier === 'smart' ? 2 : 1;
    const { post, usage } = fixture();
    const response = await post({ captionTier, platforms, expectedCredits: cost * 4 }).expect(200);
    expect(response.body.quota).toMatchObject({ requestedCredits: cost, chargedCredits: cost });
    expect(await usage.countForMonth({ userId, monthKey })).toBe(cost);
  });

  it.each([
    { pricingModel: 'per_generation', expectedCredits: 4 },
    { pricingModel: 'per_generation' },
    { pricingModel: 'unknown', expectedCredits: 1 },
    { pricingModel: null, expectedCredits: 1 },
    { expectedCredits: 3 },
    { expectedCredits: '1' },
    { expectedCredits: 0 },
  ])('rejects an unsupported or mismatched quote %j before AI or debit', async quote => {
    const { post, usage, generate, fetchMedia, cleanup } = fixture();
    const response = await post({ platforms, deleteAfterUse: true, ...quote }).expect(409);
    expect(response.body).toMatchObject({ code: 'AI_CAPTION_COST_CONFIRMATION_REQUIRED',
      quota: { requiredCredits: 1, chargedCredits: 0 } });
    expect(await usage.countForMonth({ userId, monthKey })).toBe(0);
    expect(generate).not.toHaveBeenCalled();
    expect(fetchMedia).not.toHaveBeenCalled();
    expect(cleanup).toHaveBeenCalledExactlyOnceWith(videoS3Key);
  });

  it('allows four Standard captions with the final monthly credit', async () => {
    const { seed, post, usage } = fixture();
    await seed(49);
    const response = await post({ platforms, pricingModel: 'per_generation', expectedCredits: 1 }).expect(200);
    expect(response.body.quota).toMatchObject({ chargedCredits: 1, remainingThisMonth: 0 });
    expect(await usage.countForMonth({ userId, monthKey })).toBe(50);
  });

  it('still requires two credits for Smart and leaves a one-credit balance untouched', async () => {
    const { seed, post, usage, generate } = fixture();
    await seed(49);
    const response = await post({ platforms, captionTier: 'smart', pricingModel: 'per_generation', expectedCredits: 2 }).expect(429);
    expect(response.body.message).toBe('Starter has insufficient AI caption credits for this generation (2 required)');
    expect(response.body.quota).toMatchObject({ requiredCredits: 2, remainingThisMonth: 1 });
    expect(await usage.countForMonth({ userId, monthKey })).toBe(49);
    expect(generate).not.toHaveBeenCalled();
  });

  it('refunds both Smart credits across monthly and purchased balances on failure', async () => {
    const { seed, post, usage } = fixture({ fail: true, addonCredits: 1 });
    await seed(49);
    const response = await post({ platforms, captionTier: 'smart', pricingModel: 'per_generation', expectedCredits: 2 }).expect(200);
    expect(response.body).toMatchObject({ isFallback: true, quota: { requestedCredits: 2,
      chargedCredits: 0, charged: false, usedThisMonth: 49, addonRemaining: 1 } });
    expect(await usage.countAddonUsages({ userId })).toBe(0);
  });

  it('lets only one concurrent Standard request reserve the final credit', async () => {
    const { seed, post, usage, generate } = fixture();
    await seed(49);
    const body = { platforms, pricingModel: 'per_generation', expectedCredits: 1 };
    const responses = await Promise.all([post(body), post(body)]);
    expect(responses.map(response => response.status).sort()).toEqual([200, 429]);
    expect(await usage.countForMonth({ userId, monthKey })).toBe(50);
    expect(generate).toHaveBeenCalledOnce();
  });
});
