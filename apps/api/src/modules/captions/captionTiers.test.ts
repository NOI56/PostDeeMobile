import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { MediaDownloadError, realClipCaptionClipMaxBytes } from '../storage/mediaDownload.js';
import { createSubscriptionStore, type SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { captionClientResponseMarginMs, registerCaptionRoutes } from './captionRoutes.js';
import { generateLocalAffiliateCaption, generateLocalRealClipCaption } from './captionService.js';
import { createInMemoryRealClipCaptionUsageStore } from './captionUsageStore.js';
import { realClipMediaSize, type RealClipCaptionGenerateInput } from './realClipCaptionProvider.js';

const platforms = ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'];
const userId = 'tier-owner';
const monthKey = '2026-11';
const videoS3Key = `uploads/${userId}/clip/source.mp4`;
const frameKey = (index: number) => `uploads/${userId}/clip/frame_${index}.jpg`;

type FixtureOptions = {
  plan?: SubscriptionPlan;
  addonCredits?: number;
  smartEnabled?: boolean;
  answeredBy?: 'primary' | 'backup';
  providerDelayMs?: number;
  mediaBytes?: number;
  frameBytes?: number;
  oversizedFrames?: string[];
  timeouts?: { standard?: number; smart?: number };
};

const fixture = ({
  plan = 'STARTER', addonCredits = 0, smartEnabled = true, answeredBy, providerDelayMs = 0,
  mediaBytes = 1, frameBytes = 1, oversizedFrames = [], timeouts = {}
}: FixtureOptions = {}) => {
  const monthlyAddonStore = { readCredits: async () => ({ postUnits: 0, aiCaptions: addonCredits }) };
  const usage = createInMemoryRealClipCaptionUsageStore({ monthlyAddonStore });
  const subscriptions = createSubscriptionStore();
  vi.spyOn(subscriptions, 'getPlan').mockResolvedValue(plan);
  const generate = vi.fn(async (input: RealClipCaptionGenerateInput) => {
    if (providerDelayMs) await new Promise(resolve => setTimeout(resolve, providerDelayMs));
    return {
      ...generateLocalRealClipCaption(input),
      model: answeredBy === 'backup' ? 'gemini-backup' : 'gemini-primary',
      ...(answeredBy ? { answeredBy } : {})
    };
  });
  const fetchMedia = vi.fn(async (key: string, options?: { kind: string; maxBytes: number }) => {
    if (oversizedFrames.includes(key)) {
      throw new MediaDownloadError('AI media is too large', 413, 'AI_MEDIA_TOO_LARGE', (options?.maxBytes ?? 0) + 1);
    }
    return options?.kind === 'frame'
      ? { data: new Uint8Array(frameBytes), mimeType: 'image/jpeg' }
      : { data: new Uint8Array(mediaBytes), mimeType: 'video/mp4' };
  });
  const cleanup = vi.fn(async (_key: string) => {});
  const app = express();
  const router = express.Router();
  app.use(express.json());
  registerCaptionRoutes(router, { generate: async () => generateLocalAffiliateCaption(['สินค้า']) },
    (_req, res, next) => { res.locals.authUser = { id: userId, provider: 'mock' }; next(); },
    subscriptions, undefined, usage, { generate }, fetchMedia, cleanup, undefined, {
      monthlyAddonStore,
      now: () => new Date('2026-11-08T00:00:00.000Z'),
      smartCaptionsEnabled: smartEnabled,
      ...(timeouts.standard ? { captionGenerationTimeoutMs: timeouts.standard } : {}),
      ...(timeouts.smart ? { smartCaptionGenerationTimeoutMs: timeouts.smart } : {})
    });
  app.use(router);
  const seed = async (count: number) => {
    for (let index = 0; index < count; index++) await usage.record({ userId, monthKey });
  };
  const post = (body: object) => request(app).post('/captions/generate-from-clip').send({ videoS3Key, ...body });
  return { app, usage, generate, fetchMedia, cleanup, seed, post };
};

describe('caption tiers: request and credits', () => {
  it('treats an absent tier as Standard at one credit per generation', async () => {
    const { post, generate } = fixture();
    const response = await post({ platforms: platforms.slice(0, 2), expectedCredits: 2 }).expect(200);
    expect(response.body).toMatchObject({ captionTier: 'standard', answeredBy: 'primary',
      quota: { requestedCredits: 1, chargedCredits: 1 } });
    expect(generate.mock.calls[0]?.[0].request.captionTier).toBeUndefined();
  });

  it.each(['fast', 1, null, 'SMART'])('rejects an invalid tier %j without charging or calling AI', async (captionTier) => {
    const { post, usage, generate, fetchMedia } = fixture();
    const response = await post({ captionTier }).expect(400);
    expect(response.body.code).toBe('AI_CAPTION_TIER_INVALID');
    expect(await usage.countForMonth({ userId, monthKey })).toBe(0);
    expect(generate).not.toHaveBeenCalled();
    expect(fetchMedia).not.toHaveBeenCalled();
  });

  it.each([1, 2, 3, 4])('charges Smart two credits for all %s channels in one provider call', async (count) => {
    const { post, usage, generate } = fixture();
    const response = await post({ captionTier: 'smart', platforms: platforms.slice(0, count),
      expectedCredits: count * 2 }).expect(200);
    expect(response.body).toMatchObject({ captionTier: 'smart', answeredBy: 'primary',
      quota: { requestedCredits: 2, chargedCredits: 2, usedThisMonth: 2 } });
    expect(await usage.countForMonth({ userId, monthKey })).toBe(2);
    expect(generate).toHaveBeenCalledOnce();
    expect(generate.mock.calls[0]?.[0].request.captionTier).toBe('smart');
  });

  it.each([undefined, 1, 4])('asks for cost confirmation when a Smart price of 2 is not confirmed (%s)', async (expectedCredits) => {
    const { post, usage, generate } = fixture();
    const response = await post({ captionTier: 'smart', expectedCredits }).expect(409);
    expect(response.body).toMatchObject({ code: 'AI_CAPTION_COST_CONFIRMATION_REQUIRED',
      quota: { requiredCredits: 2, chargedCredits: 0 } });
    expect(await usage.countForMonth({ userId, monthKey })).toBe(0);
    expect(generate).not.toHaveBeenCalled();
  });

  it('rejects Smart while the server switch is off, charges nothing and cleans the media', async () => {
    const { post, usage, generate, cleanup } = fixture({ smartEnabled: false });
    const response = await post({ captionTier: 'smart', expectedCredits: 2, deleteAfterUse: true }).expect(409);
    expect(response.body).toMatchObject({ code: 'AI_CAPTION_TIER_UNAVAILABLE', quota: { chargedCredits: 0 } });
    expect(await usage.countForMonth({ userId, monthKey })).toBe(0);
    expect(generate).not.toHaveBeenCalled();
    expect(cleanup).toHaveBeenCalledWith(videoS3Key);
  });

  it.each(['standard', 'smart'])('keeps the Basic paid-plan gate for %s', async (captionTier) => {
    const { post, generate } = fixture({ plan: 'BASIC' });
    await post({ captionTier, expectedCredits: captionTier === 'smart' ? 2 : 1 }).expect(402);
    expect(generate).not.toHaveBeenCalled();
  });

  it('reports insufficient credits for the doubled Smart price without reserving', async () => {
    const { seed, post, usage, generate } = fixture();
    await seed(49);
    const response = await post({ captionTier: 'smart', platforms: platforms.slice(0, 2), expectedCredits: 4 }).expect(429);
    expect(response.body.quota).toMatchObject({ requiredCredits: 2, availableGenerations: 1 });
    expect(await usage.countForMonth({ userId, monthKey })).toBe(49);
    expect(generate).not.toHaveBeenCalled();
  });

  it('reserves two units for four Smart channels from monthly then purchased credits', async () => {
    const { seed, post, usage } = fixture({ plan: 'BUSINESS', addonCredits: 5 });
    await seed(219);
    const response = await post({ captionTier: 'smart', platforms, expectedCredits: 8 }).expect(200);
    expect(response.body.quota).toMatchObject({ requestedCredits: 2, chargedCredits: 2, usedThisMonth: 220 });
    expect(await usage.countAddonUsages({ userId })).toBe(1);
  });
});

describe('caption tiers: billing when the backup answers', () => {
  // Owner decision 2026-11-08: Smart keeps its 2-credit price when the backup
  // writes the caption; the backup still receives the Smart preview video.
  it('charges Smart answered by the backup the full Smart price without releasing rows', async () => {
    const { seed, post, usage } = fixture({ answeredBy: 'backup', addonCredits: 3 });
    await seed(49);
    const release = vi.spyOn(usage, 'releaseMany');
    const response = await post({ captionTier: 'smart', platforms: platforms.slice(0, 2), expectedCredits: 4 }).expect(200);
    expect(response.body).toMatchObject({ captionTier: 'smart', answeredBy: 'backup', model: 'gemini-backup',
      quota: { requestedCredits: 2, chargedCredits: 2, usedThisMonth: 50, addonRemaining: 2 } });
    expect(await usage.countForMonth({ userId, monthKey })).toBe(50);
    expect(await usage.countAddonUsages({ userId })).toBe(1);
    expect(release).not.toHaveBeenCalled();
  });

  it('charges Standard answered by the backup the normal Standard price', async () => {
    const { post, usage } = fixture({ answeredBy: 'backup' });
    const response = await post({ platforms: platforms.slice(0, 3), expectedCredits: 3 }).expect(200);
    expect(response.body).toMatchObject({ answeredBy: 'backup', quota: { chargedCredits: 1 } });
    expect(await usage.countForMonth({ userId, monthKey })).toBe(1);
  });
});

describe('caption tiers: time limits', () => {
  it('uses the longer Smart deadline while Standard times out uncharged', async () => {
    const standard = fixture({ providerDelayMs: 80, timeouts: { standard: 30, smart: 400 } });
    const timedOut = await standard.post({}).expect(504);
    expect(timedOut.body).toMatchObject({ code: 'CAPTION_GENERATION_TIMEOUT', quota: { chargedCredits: 0 } });
    expect(await standard.usage.countForMonth({ userId, monthKey })).toBe(0);

    const smart = fixture({ providerDelayMs: 80, timeouts: { standard: 30, smart: 400 } });
    const answered = await smart.post({ captionTier: 'smart', expectedCredits: 2 }).expect(200);
    expect(answered.body.quota).toMatchObject({ chargedCredits: 2 });
  });

  it('answers uncharged before the app stops waiting, when the app has less time left', async () => {
    // The app's own limit counts from the tap, so it may have far less left
    // than the tier budget. 50 ms remain after the response margin.
    const shortened = fixture({ providerDelayMs: 150, timeouts: { standard: 5000 } });
    const timedOut = await shortened.post({ clientTimeoutMs: captionClientResponseMarginMs + 50 }).expect(504);
    expect(timedOut.body).toMatchObject({ code: 'CAPTION_GENERATION_TIMEOUT',
      quota: { chargedCredits: 0, charged: false } });
    expect(await shortened.usage.countForMonth({ userId, monthKey })).toBe(0);

    const roomy = fixture({ providerDelayMs: 40, timeouts: { standard: 5000 } });
    const answered = await roomy.post({ clientTimeoutMs: captionClientResponseMarginMs + 2000 }).expect(200);
    expect(answered.body.quota).toMatchObject({ chargedCredits: 1 });
  });

  it('never extends the tier budget and ignores unusable client time limits', async () => {
    const capped = fixture({ providerDelayMs: 80, timeouts: { standard: 30 } });
    await capped.post({ clientTimeoutMs: 60_000 }).expect(504);

    for (const clientTimeoutMs of ['20', -5, 0, null, true, { ms: 20 }]) {
      const ignored = fixture({ providerDelayMs: 20, timeouts: { standard: 2000 } });
      await ignored.post({ clientTimeoutMs }).expect(200);
    }
  });
});

describe('caption tiers: visual evidence', () => {
  it('gives Starter frames and sends them to the provider', async () => {
    const { post, generate } = fixture({ plan: 'STARTER' });
    const keys = [frameKey(1), frameKey(2)];
    await post({ selectedFrameKeys: keys }).expect(200);
    const input = generate.mock.calls[0]![0];
    expect(input.mode).toBe('AUDIO_WITH_FRAMES');
    expect(input.frames).toHaveLength(2);
  });

  it('accepts ten frames and rejects eleven before any download or charge', async () => {
    const accepted = fixture();
    await accepted.post({ selectedFrameKeys: Array.from({ length: 10 }, (_, i) => frameKey(i + 1)) }).expect(200);
    expect(accepted.generate.mock.calls[0]![0].frames).toHaveLength(10);

    const rejected = fixture();
    const response = await rejected.post({ selectedFrameKeys: Array.from({ length: 11 }, (_, i) => frameKey(i + 1)) }).expect(400);
    expect(response.body.code).toBe('AI_CAPTION_FRAME_INVALID');
    expect(rejected.fetchMedia).not.toHaveBeenCalled();
    expect(await rejected.usage.countForMonth({ userId, monthKey })).toBe(0);
  });

  it('drops frames from the end to keep all inline media within the Gemini budget', async () => {
    const frameBytes = 100_000;
    const mediaBytes = realClipCaptionClipMaxBytes - 3 * frameBytes - 10;
    const { post, generate } = fixture({ mediaBytes, frameBytes });
    const response = await post({ selectedFrameKeys: Array.from({ length: 10 }, (_, i) => frameKey(i + 1)) }).expect(200);
    expect(response.body.isFallback).toBeUndefined();
    const input = generate.mock.calls[0]![0];
    expect(input.frames).toHaveLength(3);
    const total = realClipMediaSize(input.audio) + input.frames!.reduce((sum, frame) => sum + frame.data.length, 0);
    expect(total).toBeLessThanOrEqual(realClipCaptionClipMaxBytes);
  });

  it('drops an oversized frame instead of failing the caption', async () => {
    const { post, generate } = fixture({ oversizedFrames: [frameKey(2)] });
    const response = await post({ selectedFrameKeys: [frameKey(1), frameKey(2), frameKey(3)] }).expect(200);
    expect(response.body.quota).toMatchObject({ chargedCredits: 1 });
    expect(generate.mock.calls[0]![0].frames).toHaveLength(2);
  });

  it('cleans Starter frames and the clip after use', async () => {
    const { post, cleanup } = fixture({ plan: 'STARTER' });
    await post({ selectedFrameKeys: [frameKey(1), frameKey(2)], deleteAfterUse: true }).expect(200);
    expect(cleanup.mock.calls.map(([key]) => key).sort()).toEqual([videoS3Key, frameKey(1), frameKey(2)].sort());
  });
});

describe('caption tiers: quota endpoint', () => {
  it.each([true, false])('advertises Standard and Smart with Smart enabled=%s', async (smartEnabled) => {
    const { app } = fixture({ smartEnabled });
    const response = await request(app).get('/captions/quota').expect(200);
    expect(response.body.captionTiers).toEqual([
      { id: 'standard', creditsPerChannel: 1, creditsPerGeneration: 1, enabled: true },
      { id: 'smart', creditsPerChannel: 2, creditsPerGeneration: 2, enabled: smartEnabled }
    ]);
  });
});
