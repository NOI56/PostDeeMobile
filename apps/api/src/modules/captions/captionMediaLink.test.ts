import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp, createLinkMediaFromVideoStorage } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import { realClipCaptionClipMaxBytes } from '../storage/mediaDownload.js';
import type { VideoStorage } from '../storage/videoStorage.js';
import { captionModelTakesClipLinks, readCaptionTiersTakingClipLinks } from './captionClipLinks.js';
import { generateLocalRealClipCaption } from './captionService.js';
import {
  encodeEvidenceRequestBody,
  type GeneratedRealClipCaption,
  type RealClipCaptionGenerateInput,
  type RealClipMediaLink
} from './realClipCaptionProvider.js';

const userId = 'caption-link-owner';
const clipKey = `uploads/${userId}/clip/audio.m4a`;
const frameKey = (index: number) => `uploads/${userId}/clip/frame_${index}.jpg`;
const generated = (input: RealClipCaptionGenerateInput): GeneratedRealClipCaption => ({
  ...generateLocalRealClipCaption(input), model: 'test-ai', caption: 'พาดูเมนูที่เห็นในคลิปกัน'
});
const link = (sizeBytes = 2_000_000): RealClipMediaLink => ({
  uri: `https://storage.test/${clipKey}?X-Amz-Signature=signed`, mimeType: 'audio/mp4', sizeBytes
});
const send = (app: ReturnType<typeof createApp>, captionTier?: 'standard' | 'smart') => request(app)
  .post('/captions/generate-from-clip').set('x-postdee-user-id', userId)
  .set('x-postdee-subscription-plan', 'PRO')
  .send({
    audioS3Key: clipKey, selectedFrameKeys: [frameKey(1), frameKey(2)],
    ...(captionTier ? { captionTier } : {}),
    // Smart costs 2 credits, which the app confirms.
    ...(captionTier === 'smart' ? { pricingModel: 'per_generation', expectedCredits: 2 } : {})
  });
const readTrace = (info: { mock: { calls: unknown[][] } }) => {
  const trace = info.mock.calls.find(([label]) => label === 'AI caption trace');
  return JSON.parse(String(trace?.[1])) as Record<string, unknown>;
};

describe('AI_CAPTION_MEDIA_INPUT', () => {
  it('defaults to inline and accepts url only as the other value', () => {
    expect(readServerConfig({}).aiCaptionMediaInput).toBe('inline');
    expect(readServerConfig({ AI_CAPTION_MEDIA_INPUT: 'url' }).aiCaptionMediaInput).toBe('url');
    expect(() => readServerConfig({ AI_CAPTION_MEDIA_INPUT: 'link' }))
      .toThrow('AI_CAPTION_MEDIA_INPUT must be inline or url');
  });

  it('with url, sends the clip as a link and still downloads only the frames', async () => {
    const generate = vi.fn(async (input: RealClipCaptionGenerateInput) => generated(input));
    const linkClipMedia = vi.fn(async () => link());
    const fetchClipMedia = vi.fn(async (_key: string) => ({ data: new Uint8Array([1, 2, 3]), mimeType: 'image/jpeg' }));
    const info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
    try {
      // A Gemini 3 Standard model takes the link (see captionClipLinks.ts).
      const app = createApp({
        config: readServerConfig({ AI_CAPTION_MEDIA_INPUT: 'url', GEMINI_CAPTION_MODEL: 'gemini-3.1-flash-lite' }),
        realClipCaptionProvider: { generate }, fetchClipMedia, linkClipMedia
      });
      const response = await send(app).expect(200);

      expect(response.body.quota).toMatchObject({ chargedCredits: 1 });
      expect(linkClipMedia).toHaveBeenCalledExactlyOnceWith(clipKey, expect.objectContaining({
        kind: 'audio', maxBytes: realClipCaptionClipMaxBytes
      }));
      expect(fetchClipMedia.mock.calls.map(([key]) => key)).toEqual([frameKey(1), frameKey(2)]);
      const input = generate.mock.calls[0]![0];
      expect(input.audio).toEqual(link());
      expect(input.frames).toHaveLength(2);
      const trace = info.mock.calls.find(([label]) => label === 'AI caption trace');
      const traced = JSON.parse(String(trace?.[1])) as Record<string, unknown>;
      expect(traced).toMatchObject({ mediaInput: 'url', mediaBytes: 2_000_006 });
      // The signed link never reaches the operations log.
      expect(String(trace?.[1])).not.toContain('X-Amz-Signature');
    } finally {
      info.mockRestore();
    }
  });

  // Live probe 2026-12-12: gemini-2.5-flash-lite reads a linked clip but took
  // 9.8 s where the same clip inline took 3.0 s, and on Staging the slower
  // evidence stage started the pricier hedge backup almost every time.
  it('with url, still downloads the clip for Standard on its default 2.5 model', async () => {
    const generate = vi.fn(async (input: RealClipCaptionGenerateInput) => generated(input));
    const linkClipMedia = vi.fn(async () => link());
    const fetchClipMedia = vi.fn(async (key: string) => ({
      data: new Uint8Array([1]), mimeType: key.endsWith('.jpg') ? 'image/jpeg' : 'audio/mp4'
    }));
    const info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
    try {
      const app = createApp({
        config: readServerConfig({ AI_CAPTION_MEDIA_INPUT: 'url', AI_CAPTION_SMART_ENABLED: 'true' }),
        realClipCaptionProvider: { generate }, fetchClipMedia, linkClipMedia
      });
      await send(app, 'standard').expect(200);

      expect(linkClipMedia).not.toHaveBeenCalled();
      expect(fetchClipMedia.mock.calls.map(([key]) => key)).toEqual([clipKey, frameKey(1), frameKey(2)]);
      expect('data' in generate.mock.calls[0]![0].audio).toBe(true);
      expect(readTrace(info)).toMatchObject({ tier: 'standard', mediaInput: 'inline' });
    } finally {
      info.mockRestore();
    }
  });

  it('with url, sends the clip as a link for Smart on its default 3.5 model', async () => {
    const generate = vi.fn(async (input: RealClipCaptionGenerateInput) => generated(input));
    const linkClipMedia = vi.fn(async () => link());
    const fetchClipMedia = vi.fn(async (_key: string) => ({ data: new Uint8Array([1, 2, 3]), mimeType: 'image/jpeg' }));
    const info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
    try {
      const app = createApp({
        config: readServerConfig({ AI_CAPTION_MEDIA_INPUT: 'url', AI_CAPTION_SMART_ENABLED: 'true' }),
        realClipCaptionProvider: { generate }, fetchClipMedia, linkClipMedia
      });
      await send(app, 'smart').expect(200);

      expect(linkClipMedia).toHaveBeenCalledOnce();
      expect(fetchClipMedia.mock.calls.map(([key]) => key)).toEqual([frameKey(1), frameKey(2)]);
      expect(generate.mock.calls[0]![0].audio).toEqual(link());
      expect(readTrace(info)).toMatchObject({ tier: 'smart', mediaInput: 'url' });
    } finally {
      info.mockRestore();
    }
  });

  it('with the default, downloads the clip as before', async () => {
    const generate = vi.fn(async (input: RealClipCaptionGenerateInput) => generated(input));
    const linkClipMedia = vi.fn(async () => link());
    const fetchClipMedia = vi.fn(async (key: string) => ({
      data: new Uint8Array([1]), mimeType: key.endsWith('.jpg') ? 'image/jpeg' : 'audio/mp4'
    }));
    const app = createApp({ realClipCaptionProvider: { generate }, fetchClipMedia, linkClipMedia });
    await send(app).expect(200);

    expect(linkClipMedia).not.toHaveBeenCalled();
    expect(fetchClipMedia.mock.calls.map(([key]) => key)).toEqual([clipKey, frameKey(1), frameKey(2)]);
    expect('data' in generate.mock.calls[0]![0].audio).toBe(true);
  });

  it('sends links only to models outside the Gemini 1 and 2 families', () => {
    for (const model of ['gemini-2.5-flash-lite', 'models/gemini-2.5-flash-lite-preview-09-2025', 'gemini-2.5-flash',
      'gemini-2.0-flash', 'Gemini-1.5-pro']) {
      expect(captionModelTakesClipLinks(model), model).toBe(false);
    }
    for (const model of ['gemini-3.1-flash-lite', 'gemini-3.5-flash-lite', 'models/gemini-3-flash-preview',
      'gemini-4-hydrogen', 'gemini-20-flash', 'custom-model']) {
      expect(captionModelTakesClipLinks(model), model).toBe(true);
    }
  });

  it('names the tiers whose primary model takes links', () => {
    expect(readCaptionTiersTakingClipLinks({ geminiCaptionModel: 'gemini-2.5-flash-lite', geminiCaptionSmartModel: 'gemini-3.5-flash-lite' }))
      .toEqual(['smart']);
    expect(readCaptionTiersTakingClipLinks({ geminiCaptionModel: 'gemini-3.1-flash-lite', geminiCaptionSmartModel: 'gemini-3.5-flash-lite' }))
      .toEqual(['standard', 'smart']);
    expect(readCaptionTiersTakingClipLinks({ geminiCaptionModel: 'gemini-2.5-flash-lite', geminiCaptionSmartModel: 'none' }))
      .toEqual([]);
  });

  it('puts a linked clip in the evidence request as fileData, frames still inline', () => {
    const body = JSON.parse(encodeEvidenceRequestBody({
      request: { videoS3Key: clipKey, selectedFrameKeys: [], deleteAfterUse: false },
      mode: 'AUDIO_WITH_FRAMES',
      audio: link(),
      frames: [{ data: new Uint8Array([255, 216, 255]), mimeType: 'image/jpeg' }]
    }).toString('utf8'));
    expect(body.contents[0].parts.slice(0, 2)).toEqual([
      { fileData: { mimeType: 'audio/mp4', fileUri: link().uri } },
      { inlineData: { mimeType: 'image/jpeg', data: '/9j/' } }
    ]);
  });
});

const signedStorage = (): VideoStorage => ({
  createUpload: vi.fn(),
  createDownloadAccess: async (videoS3Key) => ({
    videoS3Key, storageProvider: 'r2', accessType: 'signed-url',
    downloadUrl: `https://storage.test/${videoS3Key}?signed`, downloadMethod: 'GET'
  }),
  deleteVideo: vi.fn(),
  deleteAllVideosForOwner: vi.fn()
});

describe('createLinkMediaFromVideoStorage', () => {
  const audioOptions = { kind: 'audio', maxBytes: realClipCaptionClipMaxBytes } as const;

  it('reads one byte for the type and size and returns the signed link', async () => {
    const cancel = vi.fn();
    const fetchImpl = vi.fn(async () => new Response(new ReadableStream({ cancel }), {
      status: 206, headers: { 'content-type': 'audio/mp4', 'content-range': 'bytes 0-0/4321987' }
    }));
    const media = await createLinkMediaFromVideoStorage(signedStorage(), fetchImpl)(clipKey, audioOptions);

    expect(media).toEqual({ uri: `https://storage.test/${clipKey}?signed`, mimeType: 'audio/mp4', sizeBytes: 4_321_987 });
    expect(fetchImpl).toHaveBeenCalledWith(`https://storage.test/${clipKey}?signed`, { headers: { Range: 'bytes=0-0' } });
    expect(cancel).toHaveBeenCalled();
  });

  it('uses the full length when storage ignores the range', async () => {
    const fetchImpl = vi.fn(async () => new Response(new Uint8Array(10), {
      status: 200, headers: { 'content-type': 'video/mp4', 'content-length': '10' }
    }));
    await expect(createLinkMediaFromVideoStorage(signedStorage(), fetchImpl)(clipKey, { kind: 'video', maxBytes: 100 }))
      .resolves.toMatchObject({ sizeBytes: 10, mimeType: 'video/mp4' });
  });

  it('refuses a clip over the limit with the download error, and a wrong type', async () => {
    const tooLarge = vi.fn(async () => new Response(null, {
      status: 206, headers: { 'content-type': 'audio/mp4', 'content-range': `bytes 0-0/${realClipCaptionClipMaxBytes + 1}` }
    }));
    await expect(createLinkMediaFromVideoStorage(signedStorage(), tooLarge)(clipKey, audioOptions)).rejects.toMatchObject({
      statusCode: 413, code: 'AI_MEDIA_TOO_LARGE', declaredSizeBytes: realClipCaptionClipMaxBytes + 1
    });
    const wrongType = vi.fn(async () => new Response(null, {
      status: 206, headers: { 'content-type': 'video/mp4', 'content-range': 'bytes 0-0/10' }
    }));
    await expect(createLinkMediaFromVideoStorage(signedStorage(), wrongType)(clipKey, audioOptions)).rejects.toMatchObject({
      statusCode: 415, code: 'AI_CAPTION_MEDIA_TYPE_INVALID'
    });
  });

  it('refuses a clip whose size storage does not say', async () => {
    const fetchImpl = vi.fn(async () => new Response(null, { status: 206, headers: { 'content-type': 'audio/mp4' } }));
    await expect(createLinkMediaFromVideoStorage(signedStorage(), fetchImpl)(clipKey, audioOptions))
      .rejects.toThrow('AI caption media size could not be read');
  });
});
