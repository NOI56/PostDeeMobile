import { once } from 'node:events';
import { request as httpRequest } from 'node:http';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from '../../app.js';
import type { AiMediaFetchOptions } from '../storage/mediaDownload.js';
import { captionClientResponseMarginMs, captionMinimumWorkMs } from './captionRoutes.js';
import { generateLocalRealClipCaption } from './captionService.js';
import { createInMemoryRealClipCaptionUsageStore } from './captionUsageStore.js';
import type { GeneratedRealClipCaption, RealClipCaptionGenerateInput } from './realClipCaptionProvider.js';

const userId = 'caption-slot-wait-owner';
const monthKey = new Date().toISOString().slice(0, 7);
const media = { data: new Uint8Array([1]), mimeType: 'video/mp4' };
const clipKey = (name: string) => `uploads/${userId}/${name}/video.mp4`;
const generated = (input: RealClipCaptionGenerateInput): GeneratedRealClipCaption => ({
  ...generateLocalRealClipCaption(input), model: 'test-ai', caption: 'พาดูเมนูที่เห็นในคลิปกัน'
});
const send = (app: ReturnType<typeof createApp>, name: string, body: Record<string, unknown> = {}) => request(app)
  .post('/captions/generate-from-clip').set('x-postdee-user-id', userId)
  .set('x-postdee-subscription-plan', 'PRO').send({ videoS3Key: clipKey(name), ...body });
const pause = (ms: number) => new Promise<void>((resolve) => { setTimeout(resolve, ms); });

// The first clip's download holds the only media slot until released.
const holdFirstDownload = () => {
  let releaseFirst!: () => void;
  const gate = new Promise<void>((release) => { releaseFirst = release; });
  let markStarted!: () => void;
  const firstStarted = new Promise<void>((started) => { markStarted = started; });
  const fetchedKeys: string[] = [];
  const fetchClipMedia = vi.fn(async (key: string, _options?: AiMediaFetchOptions) => {
    fetchedKeys.push(key);
    if (fetchedKeys.length === 1) { markStarted(); await gate; }
    return media;
  });
  return { fetchClipMedia, fetchedKeys, firstStarted, releaseFirst: () => releaseFirst() };
};

describe('AI caption media slot wait', () => {
  it('waits for a busy media slot and then writes the caption', async () => {
    const usage = createInMemoryRealClipCaptionUsageStore();
    const held = holdFirstDownload();
    const app = createApp({ realClipCaptionUsageStore: usage, fetchClipMedia: held.fetchClipMedia,
      realClipCaptionProvider: { generate: async (input) => generated(input) },
      maxConcurrentAiMediaRequests: 1, aiMediaSlotWaitMs: 5_000 });

    const first = send(app, 'first').then((response) => response);
    await held.firstStarted;
    const second = send(app, 'second').then((response) => response);
    await pause(50);
    // Still waiting: the second clip is not downloaded while the slot is held.
    expect(held.fetchClipMedia).toHaveBeenCalledTimes(1);

    held.releaseFirst();
    expect((await first).status).toBe(200);
    const secondResponse = await second;
    expect(secondResponse.status).toBe(200);
    expect(secondResponse.body).toMatchObject({ quota: { chargedCredits: 1, usedThisMonth: 2 } });
    expect(held.fetchedKeys).toEqual([clipKey('first'), clipKey('second')]);
    expect(await usage.countForMonth({ userId, monthKey })).toBe(2);
  });

  it('serves waiting requests in the order they arrived', async () => {
    const held = holdFirstDownload();
    const app = createApp({ fetchClipMedia: held.fetchClipMedia,
      realClipCaptionProvider: { generate: async (input) => generated(input) },
      maxConcurrentAiMediaRequests: 1, aiMediaSlotWaitMs: 5_000 });

    const first = send(app, 'first').then((response) => response);
    await held.firstStarted;
    const second = send(app, 'second').then((response) => response);
    await pause(30);
    const third = send(app, 'third').then((response) => response);
    await pause(30);

    held.releaseFirst();
    expect((await Promise.all([first, second, third])).map((response) => response.status)).toEqual([200, 200, 200]);
    expect(held.fetchedKeys).toEqual([clipKey('first'), clipKey('second'), clipKey('third')]);
  });

  it('answers AI_MEDIA_BUSY without charging when no slot frees within the wait', async () => {
    const usage = createInMemoryRealClipCaptionUsageStore();
    const held = holdFirstDownload();
    const app = createApp({ realClipCaptionUsageStore: usage, fetchClipMedia: held.fetchClipMedia,
      realClipCaptionProvider: { generate: async (input) => generated(input) },
      maxConcurrentAiMediaRequests: 1, aiMediaSlotWaitMs: 60 });

    const first = send(app, 'first').then((response) => response);
    await held.firstStarted;
    try {
      const busy = await send(app, 'second');
      expect(busy.status).toBe(503);
      expect(busy.headers['retry-after']).toBe('1');
      expect(busy.body).toMatchObject({ status: 'error', code: 'AI_MEDIA_BUSY' });
      expect(held.fetchClipMedia).toHaveBeenCalledTimes(1);
    } finally {
      held.releaseFirst();
    }
    expect((await first).status).toBe(200);
    expect(await usage.countForMonth({ userId, monthKey })).toBe(1);
  });

  it('answers AI_MEDIA_BUSY at once when waiting would leave too little time to write the caption', async () => {
    const usage = createInMemoryRealClipCaptionUsageStore();
    const held = holdFirstDownload();
    const app = createApp({ realClipCaptionUsageStore: usage, fetchClipMedia: held.fetchClipMedia,
      realClipCaptionProvider: { generate: async (input) => generated(input) },
      maxConcurrentAiMediaRequests: 1, aiMediaSlotWaitMs: 5_000 });

    const first = send(app, 'first').then((response) => response);
    await held.firstStarted;
    try {
      const startedAt = Date.now();
      // After the answer margin, the app's time only covers the AI work itself.
      const busy = await send(app, 'second', {
        clientTimeoutMs: captionClientResponseMarginMs + captionMinimumWorkMs.standard
      });
      expect(busy.status).toBe(503);
      expect(busy.body).toMatchObject({ code: 'AI_MEDIA_BUSY' });
      expect(Date.now() - startedAt).toBeLessThan(1_000);
      expect(held.fetchClipMedia).toHaveBeenCalledTimes(1);
    } finally {
      held.releaseFirst();
    }
    expect((await first).status).toBe(200);
    expect(await usage.countForMonth({ userId, monthKey })).toBe(1);
  });

  it('waits for a slot only while the caption could still be written in the app\'s time', async () => {
    const held = holdFirstDownload();
    const app = createApp({ fetchClipMedia: held.fetchClipMedia,
      realClipCaptionProvider: { generate: async (input) => generated(input) },
      maxConcurrentAiMediaRequests: 1, aiMediaSlotWaitMs: 5_000 });

    const first = send(app, 'first').then((response) => response);
    await held.firstStarted;
    try {
      const startedAt = Date.now();
      const busy = await send(app, 'second', {
        clientTimeoutMs: captionClientResponseMarginMs + captionMinimumWorkMs.standard + 300
      });
      expect(busy.status).toBe(503);
      // About 300 ms, far below the 5 s default wait.
      expect(Date.now() - startedAt).toBeLessThan(2_000);
    } finally {
      held.releaseFirst();
    }
    expect((await first).status).toBe(200);
  });

  it('lets an app that sends its time wait past the default wait, then writes the caption', async () => {
    const usage = createInMemoryRealClipCaptionUsageStore();
    const held = holdFirstDownload();
    const app = createApp({ realClipCaptionUsageStore: usage, fetchClipMedia: held.fetchClipMedia,
      realClipCaptionProvider: { generate: async (input) => generated(input) },
      maxConcurrentAiMediaRequests: 1, aiMediaSlotWaitMs: 60 });

    const first = send(app, 'first').then((response) => response);
    await held.firstStarted;
    const second = send(app, 'second', {
      clientTimeoutMs: captionClientResponseMarginMs + captionMinimumWorkMs.standard + 2_000
    }).then((response) => response);
    // Well past the 60 ms default wait: the app's own time keeps it waiting.
    await pause(300);
    expect(held.fetchClipMedia).toHaveBeenCalledTimes(1);

    held.releaseFirst();
    expect((await first).status).toBe(200);
    const secondResponse = await second;
    expect(secondResponse.status).toBe(200);
    expect(secondResponse.body).toMatchObject({ quota: { chargedCredits: 1 } });
    expect(await usage.countForMonth({ userId, monthKey })).toBe(2);
  });

  it('records how long a request waited for a slot in the caption trace', async () => {
    const held = holdFirstDownload();
    const app = createApp({ fetchClipMedia: held.fetchClipMedia,
      realClipCaptionProvider: { generate: async (input) => generated(input) },
      maxConcurrentAiMediaRequests: 1, aiMediaSlotWaitMs: 60 });
    const info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
    try {
      const first = send(app, 'first').then((response) => response);
      await held.firstStarted;
      const busy = await send(app, 'second');
      held.releaseFirst();
      expect(busy.status).toBe(503);
      expect((await first).status).toBe(200);
      const traces = info.mock.calls
        .filter(([label]) => label === 'AI caption trace')
        .map(([, line]) => JSON.parse(String(line)) as { outcome: string; slotWaitMs?: number });
      const busyTrace = traces.find((trace) => trace.outcome === 'media_busy');
      expect(busyTrace?.slotWaitMs).toBeGreaterThanOrEqual(50);
      expect(traces.find((trace) => trace.outcome === 'ok')?.slotWaitMs).toBeLessThan(50);
    } finally {
      info.mockRestore();
      held.releaseFirst();
    }
  });

  it('drops a request that disconnects while waiting, and does not lose the slot', async () => {
    const usage = createInMemoryRealClipCaptionUsageStore();
    const held = holdFirstDownload();
    const app = createApp({ realClipCaptionUsageStore: usage, fetchClipMedia: held.fetchClipMedia,
      realClipCaptionProvider: { generate: async (input) => generated(input) },
      maxConcurrentAiMediaRequests: 1, aiMediaSlotWaitMs: 5_000 });
    const server = app.listen(0, '127.0.0.1');
    await once(server, 'listening');
    const address = server.address();
    if (!address || typeof address === 'string') throw new Error('Missing test server port');
    const client = httpRequest({ host: '127.0.0.1', port: address.port, path: '/captions/generate-from-clip', method: 'POST',
      headers: { 'content-type': 'application/json', 'x-postdee-user-id': userId, 'x-postdee-subscription-plan': 'PRO' } });
    client.on('error', () => undefined);

    const first = send(app, 'first').then((response) => response);
    try {
      await held.firstStarted;
      client.end(JSON.stringify({ videoS3Key: clipKey('gone') }));
      await pause(50);
      client.destroy();
      await pause(50);

      held.releaseFirst();
      expect((await first).status).toBe(200);
      // The slot came back: a new request is served at once, and the closed
      // request never downloaded its clip or used credits.
      await send(app, 'after').expect(200);
      expect(held.fetchedKeys).toEqual([clipKey('first'), clipKey('after')]);
      expect(await usage.countForMonth({ userId, monthKey })).toBe(2);
    } finally {
      held.releaseFirst();
      client.destroy();
      await new Promise<void>((resolve, reject) => server.close((error) => error ? reject(error) : resolve()));
    }
  });
});
