import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp, createLinkMediaFromVideoStorage } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import { realClipCaptionClipMaxBytes } from '../storage/mediaDownload.js';
import type { VideoStorage } from '../storage/videoStorage.js';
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
const send = (app: ReturnType<typeof createApp>) => request(app)
  .post('/captions/generate-from-clip').set('x-postdee-user-id', userId)
  .set('x-postdee-subscription-plan', 'PRO')
  .send({ audioS3Key: clipKey, selectedFrameKeys: [frameKey(1), frameKey(2)] });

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
      const app = createApp({
        config: readServerConfig({ AI_CAPTION_MEDIA_INPUT: 'url' }),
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
