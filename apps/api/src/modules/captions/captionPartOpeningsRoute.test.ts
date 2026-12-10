import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from '../../app.js';
import { MediaDownloadError } from '../storage/mediaDownload.js';
import { generateLocalRealClipCaption, validateRealClipCaptionRequest } from './captionService.js';
import { createInMemoryRealClipCaptionUsageStore } from './captionUsageStore.js';
import type { GeneratedRealClipCaption, RealClipCaptionGenerateInput } from './realClipCaptionProvider.js';

const parts = [
  { id: 'p1', startSeconds: 0, endSeconds: 65.2 },
  { id: 'p2', startSeconds: 65.2, endSeconds: 130.4 },
  { id: 'p3', startSeconds: 130.4, endSeconds: 190 }
];
const clipKey = (userId: string) => `uploads/${userId}/clip/clip.mp4`;
const frameKey = (userId: string, index: number) => `uploads/${userId}/clip/frame_${index}.jpg`;

const aiCaption = (input: RealClipCaptionGenerateInput, extra: Partial<GeneratedRealClipCaption> = {}): GeneratedRealClipCaption => ({
  ...generateLocalRealClipCaption({ request: input.request, mode: input.mode }),
  model: 'gemini-test',
  caption: 'บุกเก้าหางกับทีม',
  captionOptions: ['บุกเก้าหางกับทีม'],
  searchTitle: 'บุกเก้าหางกับทีม',
  ...extra
});

const fixture = ({
  generate = vi.fn(async (input: RealClipCaptionGenerateInput) => aiCaption(input)),
  oversizedFrames = [] as string[]
}: {
  generate?: (input: RealClipCaptionGenerateInput) => Promise<GeneratedRealClipCaption>;
  oversizedFrames?: string[];
} = {}) => {
  const usage = createInMemoryRealClipCaptionUsageStore();
  const reserve = vi.spyOn(usage, 'reserve');
  const fetchClipMedia = vi.fn(async (key: string, options?: { kind: string; maxBytes: number }) => {
    if (oversizedFrames.includes(key)) {
      throw new MediaDownloadError('AI media is too large', 413, 'AI_MEDIA_TOO_LARGE', (options?.maxBytes ?? 0) + 1);
    }
    return options?.kind === 'frame'
      ? { data: new Uint8Array([7]), mimeType: 'image/jpeg' }
      : { data: new Uint8Array([1, 2, 3]), mimeType: 'video/mp4' };
  });
  const app = createApp({ realClipCaptionProvider: { generate }, fetchClipMedia, realClipCaptionUsageStore: usage });
  const post = (userId: string, body: Record<string, unknown>) => request(app)
    .post('/captions/generate-from-clip')
    .set('x-postdee-user-id', userId)
    .set('x-postdee-subscription-plan', 'STARTER')
    .send({ videoS3Key: clipKey(userId), ...body });
  return { app, usage, reserve, fetchClipMedia, generate, post };
};

describe('part openings: request validation', () => {
  it('keeps a request without parts exactly as before', () => {
    const videoS3Key = clipKey('validation-owner');
    expect(validateRealClipCaptionRequest({ videoS3Key, selectedFrameSeconds: [1, 2, 3] })).toEqual({
      ok: true, request: { videoS3Key, guidance: undefined, selectedFrameKeys: [], deleteAfterUse: false }
    });
  });

  it('accepts parts and aligns frame seconds with the de-duplicated frame keys', () => {
    const videoS3Key = clipKey('validation-owner');
    const [first, second] = [frameKey('validation-owner', 1), frameKey('validation-owner', 2)];
    const validated = validateRealClipCaptionRequest({
      videoS3Key, parts, selectedFrameKeys: [first, ` ${first} `, second], selectedFrameSeconds: [1, 2, 120.5]
    });
    expect(validated).toEqual({
      ok: true,
      request: {
        videoS3Key, guidance: undefined, parts, selectedFrameKeys: [first, second], selectedFrameSeconds: [1, 120.5],
        deleteAfterUse: false
      }
    });
  });

  it('accepts 30 parts and the six-hour edge', () => {
    const many = Array.from({ length: 30 }, (_unused, index) => ({ id: `p${index + 1}`, startSeconds: index * 720, endSeconds: (index + 1) * 720 }));
    const validated = validateRealClipCaptionRequest({ videoS3Key: clipKey('validation-owner'), parts: many });
    expect(validated.ok).toBe(true);
    expect(many.at(-1)!.endSeconds).toBe(21_600);
  });

  it.each([
    ['not an array', { p1: parts[0] }],
    ['one part', [parts[0]]],
    ['31 parts', Array.from({ length: 31 }, (_unused, index) => ({ id: `p${index}`, startSeconds: index, endSeconds: index + 1 }))],
    ['a null entry', [parts[0], null]],
    ['an array entry', [parts[0], ['p2', 1, 2]]],
    ['a bad id', [parts[0], { ...parts[1], id: 'x2' }]],
    ['a three-digit id', [parts[0], { ...parts[1], id: 'p100' }]],
    ['a padded id', [parts[0], { ...parts[1], id: ' p2' }]],
    ['duplicate ids', [parts[0], { ...parts[1], id: 'p1' }]],
    ['a negative start', [parts[0], { ...parts[1], startSeconds: -1 }]],
    ['an end before the start', [parts[0], { ...parts[1], endSeconds: 60 }]],
    ['an end equal to the start', [parts[0], { ...parts[1], endSeconds: 65.2 }]],
    ['an end past six hours', [parts[0], { ...parts[1], endSeconds: 21_601 }]],
    ['a string time', [parts[0], { ...parts[1], startSeconds: '65' }]],
    ['a missing end', [parts[0], { id: 'p2', startSeconds: 65.2 }]]
  ])('rejects parts with %s before media or credit work', async (_name, invalid) => {
    const { post, fetchClipMedia, generate, reserve } = fixture();
    const response = await post('parts-invalid-owner', { parts: invalid }).expect(400);
    expect(response.body).toMatchObject({ status: 'error' });
    expect(response.body).not.toHaveProperty('code');
    expect(response.body.message).toContain('parts');
    expect(fetchClipMedia).not.toHaveBeenCalled();
    expect(generate).not.toHaveBeenCalled();
    expect(reserve).not.toHaveBeenCalled();
  });

  it.each([
    ['fewer seconds than frame keys', [1]],
    ['more seconds than frame keys', [1, 2, 3]],
    ['a negative second', [1, -2]],
    ['a second past six hours', [1, 21_601]],
    ['a string second', [1, '2']],
    ['not an array', 1]
  ])('rejects selectedFrameSeconds with %s', async (_name, selectedFrameSeconds) => {
    const userId = 'frame-seconds-invalid-owner';
    const { post, fetchClipMedia, generate, reserve } = fixture();
    const response = await post(userId, {
      parts, selectedFrameKeys: [frameKey(userId, 1), frameKey(userId, 2)], selectedFrameSeconds
    }).expect(400);
    expect(response.body).toMatchObject({ status: 'error', code: 'AI_CAPTION_FRAME_INVALID' });
    expect(response.body.message).toContain('selectedFrameSeconds');
    expect(fetchClipMedia).not.toHaveBeenCalled();
    expect(generate).not.toHaveBeenCalled();
    expect(reserve).not.toHaveBeenCalled();
  });
});

describe('part openings: caption route', () => {
  it('passes parts and frame seconds to the provider and returns the openings', async () => {
    const userId = 'parts-route-owner';
    const generate = vi.fn(async (input: RealClipCaptionGenerateInput) => aiCaption(input, {
      partOpenings: { p1: 'เริ่มบุกเก้าหาง', p2: '  ทีมโจมตีพร้อมกัน ', p3: 'ก'.repeat(81), p9: 'ไม่รู้จัก' } as Record<string, string>
    }));
    const { post } = fixture({ generate });
    const response = await post(userId, {
      parts, selectedFrameKeys: [frameKey(userId, 1), frameKey(userId, 2)], selectedFrameSeconds: [1, 70]
    }).expect(200);
    const input = generate.mock.calls[0]![0];
    expect(input.request.parts).toEqual(parts);
    expect(input.frames).toHaveLength(2);
    expect(input.frameSeconds).toEqual([1, 70]);
    expect(response.body.partOpenings).toEqual({ p1: 'เริ่มบุกเก้าหาง', p2: 'ทีมโจมตีพร้อมกัน' });
    expect(response.body).toMatchObject({ status: 'ok', caption: 'บุกเก้าหางกับทีม',
      quota: { usedThisMonth: 1, requestedCredits: 1, chargedCredits: 1 } });
    expect(response.body.isFallback).toBeUndefined();
  });

  it('keeps each frame second with its frame when a frame is dropped', async () => {
    const userId = 'parts-route-dropped-frame';
    const { post, generate } = fixture({ oversizedFrames: [frameKey(userId, 2)] });
    await post(userId, {
      parts, selectedFrameKeys: [1, 2, 3].map((index) => frameKey(userId, index)), selectedFrameSeconds: [1, 60, 120]
    }).expect(200);
    const input = (generate as ReturnType<typeof vi.fn>).mock.calls[0]![0] as RealClipCaptionGenerateInput;
    expect(input.frames).toHaveLength(2);
    expect(input.frameSeconds).toEqual([1, 120]);
  });

  it('answers no partOpenings field without parts, even when the provider sends one', async () => {
    const userId = 'parts-route-legacy';
    const generate = vi.fn(async (input: RealClipCaptionGenerateInput) => aiCaption(input, { partOpenings: { p1: 'เริ่มบุก' } }));
    const { post } = fixture({ generate });
    const response = await post(userId, {
      selectedFrameKeys: [frameKey(userId, 1)], selectedFrameSeconds: [1]
    }).expect(200);
    const input = generate.mock.calls[0]![0];
    expect(input.request).not.toHaveProperty('parts');
    expect(input.request).not.toHaveProperty('selectedFrameSeconds');
    expect(input).not.toHaveProperty('frameSeconds');
    expect(response.body).not.toHaveProperty('partOpenings');
    expect(response.body.caption).toBe('บุกเก้าหางกับทีม');
  });

  it('answers empty openings when the provider writes none', async () => {
    const { post } = fixture();
    const response = await post('parts-route-none', { parts }).expect(200);
    expect(response.body.partOpenings).toEqual({});
    expect(response.body.isFallback).toBeUndefined();
  });

  it('answers empty openings on the uncharged fallback caption', async () => {
    const { post } = fixture({ generate: async () => { throw new Error('provider down'); } });
    const response = await post('parts-route-fallback', { parts }).expect(200);
    expect(response.body).toMatchObject({ isFallback: true, partOpenings: {}, quota: { chargedCredits: 0, charged: false } });
  });

  it('answers empty openings from the local template path', async () => {
    const userId = 'parts-route-local';
    const response = await request(createApp()).post('/captions/generate-from-clip')
      .set('x-postdee-user-id', userId).set('x-postdee-subscription-plan', 'STARTER')
      .send({ videoS3Key: clipKey(userId), parts }).expect(200);
    expect(response.body.model).toBe('local-real-clip-template');
    expect(response.body.partOpenings).toEqual({});
  });

  it('charges the same single credit with parts as without them', async () => {
    const { post, reserve } = fixture();
    await post('parts-price-plain', {}).expect(200);
    await post('parts-price-split', { parts, platforms: ['TIKTOK', 'YOUTUBE_SHORTS'] }).expect(200);
    await post('parts-price-shared', { platforms: ['TIKTOK', 'YOUTUBE_SHORTS'] }).expect(200);
    const [plain, split, shared] = reserve.mock.calls.map(([call]) => ({ ...call, userId: undefined, now: undefined }));
    expect(split).toEqual(plain);
    expect(split).toEqual(shared);
    expect(split).not.toHaveProperty('units');
  });

  it('logs part counts but never opening text in the trace', async () => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => {});
    try {
      const generate = vi.fn(async (input: RealClipCaptionGenerateInput) => aiCaption(input, {
        partOpenings: { p1: 'เริ่มบุกเก้าหาง', p2: 'ทีมโจมตีพร้อมกัน' }
      }));
      const { post } = fixture({ generate });
      await post('parts-route-trace', { parts }).expect(200);
      await vi.waitFor(() => expect(info.mock.calls.some((call) => call[0] === 'AI caption trace')).toBe(true));
      const line = String(info.mock.calls.find((call) => call[0] === 'AI caption trace')![1]);
      expect(JSON.parse(line)).toMatchObject({ outcome: 'ok', parts: 3, partOpenings: 2 });
      expect(line).not.toContain('เริ่มบุก');
    } finally {
      info.mockRestore();
    }
  });
});
