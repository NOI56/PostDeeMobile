import { describe, expect, it, vi } from 'vitest';

import {
  createGeminiRealClipCaptionProvider,
  createRealClipCaptionProviderFromConfig,
  isSmartCaptionModelConfigured,
  type RealClipCaptionGenerateInput
} from './realClipCaptionProvider.js';

const evidence = {
  transcript: 'สมุด60หน้า ราคา49บาท', detectedSpokenLanguage: 'th',
  visibleText: [], visualObservations: [], enoughEvidence: true
};
const caption = {
  caption: 'สมุด60หน้า ราคา49บาทค่ะ', captionOptions: ['สมุด60หน้า ราคา49บาทค่ะ'],
  hashtags: ['#สมุด'], seoKeywords: ['สมุด'],
  detectedSpokenLanguage: 'th', captionLanguage: 'th', targetMarket: 'Thailand'
};

type Behavior = { status?: number; delayMs?: number; stall?: boolean; evidence?: unknown };
type Plan = Record<string, Behavior | Behavior[]>;

const delay = (ms: number, signal?: AbortSignal) => new Promise<void>((resolve, reject) => {
  const timer = setTimeout(resolve, ms);
  // eslint-disable-next-line @typescript-eslint/prefer-promise-reject-errors -- mimics a timer rejecting with the abort reason
  signal?.addEventListener('abort', () => { clearTimeout(timer); reject(signal.reason); }, { once: true });
});

// Answers each model by its URL. A behavior list applies per call in order,
// repeating its last entry; evidence calls are the ones carrying inline media.
const scriptedFetch = (plan: Plan) => {
  const calls: Array<{ model: string; stage: 'evidence' | 'text'; signal?: AbortSignal | null }> = [];
  const counts = new Map<string, number>();
  const fetchImpl = vi.fn(async (url: string, init: RequestInit) => {
    const model = /models\/([^:]+):/u.exec(url)![1];
    const body = JSON.parse(init.body as string);
    const stage = body.contents[0].parts.some((part: { inlineData?: unknown }) => part.inlineData) ? 'evidence' : 'text';
    calls.push({ model, stage, signal: init.signal });
    const index = counts.get(model) ?? 0;
    counts.set(model, index + 1);
    const entry = plan[model] ?? {};
    const behavior = Array.isArray(entry) ? entry[Math.min(index, entry.length - 1)] : entry;
    if (behavior.stall) await new Promise<never>((_resolve, reject) => {
      // eslint-disable-next-line @typescript-eslint/prefer-promise-reject-errors -- mimics fetch rejecting with the abort reason
      init.signal?.addEventListener('abort', () => reject(init.signal!.reason), { once: true });
    });
    if (behavior.delayMs) await delay(behavior.delayMs, init.signal ?? undefined);
    if (behavior.status) return { ok: false, status: behavior.status, json: async () => ({}) };
    const payload = stage === 'evidence' ? behavior.evidence ?? evidence : caption;
    return { ok: true, json: async () => ({ candidates: [{ content: { parts: [{ text: JSON.stringify(payload) }] } }] }) };
  });
  return { fetchImpl, calls };
};

const input = (overrides: Partial<RealClipCaptionGenerateInput['request']> = {}, signal?: AbortSignal): RealClipCaptionGenerateInput => ({
  request: { videoS3Key: 'uploads/u/clip/audio.m4a', mediaKind: 'audio', selectedFrameKeys: [], deleteAfterUse: false, ...overrides },
  mode: 'AUDIO_WITH_FRAMES',
  audio: { data: new Uint8Array([1, 2, 3]), mimeType: 'audio/mp4' },
  ...(signal ? { signal } : {})
});

const hedged = (plan: Plan, options: { hedgeDelayMs?: number; requestTimeoutMs?: number } = {}) => {
  const scripted = scriptedFetch(plan);
  const onBackupStarted = vi.fn();
  const provider = createGeminiRealClipCaptionProvider({
    apiKey: 'test-key', model: 'primary', backupModel: 'backup', fetchImpl: scripted.fetchImpl,
    hedgeDelayMs: options.hedgeDelayMs ?? 20, requestTimeoutMs: options.requestTimeoutMs ?? 2_000,
    sleep: async () => {}, onBackupStarted
  });
  return { ...scripted, provider, onBackupStarted };
};

const modelsCalled = (calls: Array<{ model: string }>) => [...new Set(calls.map(call => call.model))];

describe('hedged backup model', () => {
  it('starts the backup immediately when the primary answers 503, without retrying the primary', async () => {
    const { provider, calls, onBackupStarted } = hedged({ primary: { status: 503 } }, { hedgeDelayMs: 1_000 });
    const result = await provider.generate(input());
    expect(result).toMatchObject({ model: 'backup', answeredBy: 'backup', caption: caption.caption });
    expect(calls.filter(call => call.model === 'primary')).toHaveLength(1);
    expect(onBackupStarted).toHaveBeenCalledWith(expect.objectContaining({ reason: 'error', model: 'primary', backupModel: 'backup' }));
  });

  it('starts the backup in parallel when the primary stalls past the hedge delay, and aborts the primary', async () => {
    const { provider, calls, onBackupStarted } = hedged({ primary: { stall: true } });
    const result = await provider.generate(input());
    expect(result).toMatchObject({ model: 'backup', answeredBy: 'backup' });
    expect(onBackupStarted).toHaveBeenCalledWith(expect.objectContaining({ reason: 'hedge' }));
    expect(calls.find(call => call.model === 'primary')!.signal!.aborted).toBe(true);
  });

  it('keeps the primary when it finishes first after the hedge started, and aborts the backup', async () => {
    const { provider, calls } = hedged({ primary: [{ delayMs: 40 }, {}], backup: { delayMs: 400 } });
    const result = await provider.generate(input());
    expect(result).toMatchObject({ model: 'primary', answeredBy: 'primary' });
    const backupCall = calls.find(call => call.model === 'backup');
    expect(backupCall?.signal?.aborted).toBe(true);
  });

  it('does not start the backup when every primary stage finishes inside the hedge delay', async () => {
    const { provider, calls, onBackupStarted } = hedged({ primary: {} }, { hedgeDelayMs: 1_000 });
    const result = await provider.generate(input());
    expect(result.answeredBy).toBe('primary');
    expect(modelsCalled(calls)).toEqual(['primary']);
    expect(calls).toHaveLength(3);
    expect(onBackupStarted).not.toHaveBeenCalled();
  });

  it('starts the backup when a later stage stalls, not only the evidence stage', async () => {
    const { provider, onBackupStarted } = hedged({ primary: [{}, { stall: true }] });
    const result = await provider.generate(input());
    expect(result.answeredBy).toBe('backup');
    expect(onBackupStarted).toHaveBeenCalledWith(expect.objectContaining({ reason: 'hedge' }));
  });

  it('starts the backup early enough to finish when a late stage stalls under the hedge delay', async () => {
    // Live probe 2026-11-08: a 2.5 audit stalled after two quick stages and the
    // per-stage hedge started the backup too late to finish inside the budget.
    const scripted = scriptedFetch({ primary: [{}, {}, { stall: true }], backup: { delayMs: 30 } });
    const onBackupStarted = vi.fn();
    const provider = createGeminiRealClipCaptionProvider({
      apiKey: 'test-key', model: 'primary', backupModel: 'backup', fetchImpl: scripted.fetchImpl,
      hedgeDelayMs: 5_000, requestTimeoutMs: 600, backupReserveMs: 400, sleep: async () => {}, onBackupStarted
    });
    const started = Date.now();
    const result = await provider.generate(input());
    expect(result.answeredBy).toBe('backup');
    expect(onBackupStarted).toHaveBeenCalledWith(expect.objectContaining({ reason: 'hedge' }));
    expect(Date.now() - started).toBeLessThan(600);
  });

  it('ends inside the overall budget when both models stall', async () => {
    const { provider, calls } = hedged({ primary: { stall: true }, backup: { stall: true } }, { requestTimeoutMs: 120 });
    const started = Date.now();
    await expect(provider.generate(input())).rejects.toThrow('timed out');
    expect(Date.now() - started).toBeLessThan(1_000);
    expect(calls.every(call => call.signal?.aborted)).toBe(true);
  });

  it('fails when both models fail', async () => {
    const { provider } = hedged({ primary: { status: 503 }, backup: { status: 500 } });
    await expect(provider.generate(input())).rejects.toThrow('status');
  });

  it('never asks the backup to write when the primary finds no usable evidence', async () => {
    const { provider, calls } = hedged({ primary: { evidence: { ...evidence, transcript: '', enoughEvidence: false } } },
      { hedgeDelayMs: 1_000 });
    await expect(provider.generate(input())).rejects.toMatchObject({ code: 'AI_CAPTION_INSUFFICIENT_EVIDENCE' });
    expect(modelsCalled(calls)).toEqual(['primary']);
  });

  it('aborts a running backup when the primary then reports insufficient evidence', async () => {
    const { provider, calls } = hedged({
      primary: { delayMs: 60, evidence: { ...evidence, transcript: '', enoughEvidence: false } },
      backup: { delayMs: 400 }
    });
    await expect(provider.generate(input())).rejects.toMatchObject({ code: 'AI_CAPTION_INSUFFICIENT_EVIDENCE' });
    expect(calls.find(call => call.model === 'backup')?.signal?.aborted).toBe(true);
  });

  it.each([401, 403])('does not call the backup when the key is rejected (%s)', async (status) => {
    const { provider, calls } = hedged({ primary: { status } }, { hedgeDelayMs: 1_000 });
    await expect(provider.generate(input())).rejects.toThrow(`status ${status}`);
    expect(modelsCalled(calls)).toEqual(['primary']);
  });

  it('lets the caller abort win over the backup', async () => {
    const controller = new AbortController();
    const { provider, calls } = hedged({ primary: { stall: true }, backup: { stall: true } });
    const pending = provider.generate(input({}, controller.signal));
    setTimeout(() => controller.abort(new Error('client left')), 60);
    await expect(pending).rejects.toThrow('client left');
    expect(calls.every(call => call.signal?.aborted)).toBe(true);
  });
});

describe('without a backup model', () => {
  const single = (plan: Plan, options: { maxAttempts?: number; stageTimeoutMs?: number } = {}) => {
    const scripted = scriptedFetch(plan);
    const provider = createGeminiRealClipCaptionProvider({
      apiKey: 'test-key', model: 'primary', fetchImpl: scripted.fetchImpl, sleep: async () => {},
      requestTimeoutMs: 2_000, ...options
    });
    return { ...scripted, provider };
  };

  it('retries a retryable status once by default', async () => {
    const { provider, calls } = single({ primary: [{ status: 503 }, {}] });
    const result = await provider.generate(input());
    expect(result.answeredBy).toBe('primary');
    expect(calls).toHaveLength(4);
  });

  it('does not retry a second time by default', async () => {
    const { provider, calls } = single({ primary: [{ status: 503 }, { status: 503 }, {}] });
    await expect(provider.generate(input())).rejects.toThrow('status 503');
    expect(calls).toHaveLength(2);
  });

  it('times out a stalled stage on its own and retries it inside the budget', async () => {
    const { provider, calls } = single({ primary: [{ stall: true }, {}] }, { stageTimeoutMs: 40 });
    const result = await provider.generate(input());
    expect(result.answeredBy).toBe('primary');
    expect(calls[0]!.signal!.aborted).toBe(true);
    expect(calls).toHaveLength(4);
  });
});

describe('createRealClipCaptionProviderFromConfig tiers', () => {
  const config = {
    captionProvider: 'gemini',
    geminiApiKey: 'gemini-key',
    geminiCaptionModel: 'gemini-2.5-flash-lite',
    geminiCaptionSmartModel: 'gemini-3.5-flash-lite',
    geminiCaptionFallbackModel: 'gemini-3.1-flash-lite',
    geminiCaptionHedgeDelayMs: 5_000,
    geminiCaptionSmartHedgeDelayMs: 5_000,
    captionGenerationTimeoutMs: 25_000,
    captionSmartGenerationTimeoutMs: 50_000
  };

  it.each([
    [undefined, 'gemini-2.5-flash-lite'],
    ['standard', 'gemini-2.5-flash-lite'],
    ['smart', 'gemini-3.5-flash-lite']
  ] as const)('uses the %s tier primary model %s', async (captionTier, expectedModel) => {
    const { fetchImpl, calls } = scriptedFetch({});
    const provider = createRealClipCaptionProviderFromConfig({ config, fetchImpl })!;
    const result = await provider.generate(input(captionTier ? { captionTier } : {}));
    expect(result).toMatchObject({ model: expectedModel, answeredBy: 'primary' });
    expect(modelsCalled(calls)).toEqual([expectedModel]);
  });

  it.each(['standard', 'smart'] as const)('falls back from the %s model to the shared backup model', async (captionTier) => {
    const { fetchImpl } = scriptedFetch({ 'gemini-2.5-flash-lite': { status: 503 }, 'gemini-3.5-flash-lite': { status: 503 } });
    const provider = createRealClipCaptionProviderFromConfig({ config, fetchImpl })!;
    const result = await provider.generate(input({ captionTier }));
    expect(result).toMatchObject({ model: 'gemini-3.1-flash-lite', answeredBy: 'backup' });
  });

  it('fails a Smart request uncharged instead of answering with Standard when no Smart model is set', async () => {
    const { fetchImpl, calls } = scriptedFetch({});
    const provider = createRealClipCaptionProviderFromConfig({
      config: { ...config, geminiCaptionSmartModel: 'none' }, fetchImpl })!;
    await expect(provider.generate(input({ captionTier: 'smart' }))).rejects.toThrow('Smart AI caption model is not configured');
    expect(calls).toHaveLength(0);
    expect(isSmartCaptionModelConfigured('none')).toBe(false);
    expect(isSmartCaptionModelConfigured('gemini-3.5-flash-lite')).toBe(true);
  });

  it.each(['none', 'gemini-2.5-flash-lite'])('skips the backup when it is %s for Standard', async (geminiCaptionFallbackModel) => {
    const { fetchImpl, calls } = scriptedFetch({ 'gemini-2.5-flash-lite': { status: 400 } });
    const provider = createRealClipCaptionProviderFromConfig({ config: { ...config, geminiCaptionFallbackModel }, fetchImpl })!;
    await expect(provider.generate(input())).rejects.toThrow('status 400');
    expect(modelsCalled(calls)).toEqual(['gemini-2.5-flash-lite']);
  });
});
