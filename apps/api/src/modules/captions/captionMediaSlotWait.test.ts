import { once } from 'node:events';
import { request as httpRequest } from 'node:http';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from '../../app.js';
import type { AiMediaFetchOptions } from '../storage/mediaDownload.js';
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
const send = (app: ReturnType<typeof createApp>, name: string) => request(app)
  .post('/captions/generate-from-clip').set('x-postdee-user-id', userId)
  .set('x-postdee-subscription-plan', 'PRO').send({ videoS3Key: clipKey(name) });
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
