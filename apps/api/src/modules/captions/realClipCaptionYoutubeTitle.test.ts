import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from '../../app.js';
import { createGeminiRealClipCaptionProvider, type RealClipCaptionGenerateInput } from './realClipCaptionProvider.js';

const evidence = {
  transcript: 'สมุด60หน้า มีสีน้ำเงินและสีชมพู', detectedSpokenLanguage: 'th',
  visibleText: [], visualObservations: [], enoughEvidence: true
};
const draft = {
  caption: 'สมุด60หน้า มีสองสีให้เลือก', captionOptions: ['สมุด60หน้า สีน้ำเงินกับสีชมพู'],
  hashtags: ['#สมุด'], seoKeywords: ['สมุด'], detectedSpokenLanguage: 'th',
  captionLanguage: 'th', targetMarket: 'Thailand',
  youtubeTitle: 'รีวิวสมุด 60 หน้า สีน้ำเงินและสีชมพู'
};
const platformCaptions = {
  TIKTOK: { caption: 'สมุด60หน้า มีสองสี', hashtags: ['#สมุด'] },
  YOUTUBE_SHORTS: { caption: 'สมุด60หน้า สีน้ำเงินและสีชมพู', hashtags: ['#สมุด'] }
};
const jsonResponse = (payload: unknown) => ({
  ok: true,
  json: async () => ({ candidates: [{ content: { parts: [{ text: JSON.stringify(payload) }] } }] })
});
const input = (overrides: Partial<RealClipCaptionGenerateInput['request']> = {}): RealClipCaptionGenerateInput => ({
  request: {
    videoS3Key: 'uploads/title-owner/clip/audio.m4a', mediaKind: 'audio', selectedFrameKeys: [],
    deleteAfterUse: false, ...overrides
  },
  mode: 'AUDIO_WITH_FRAMES', audio: { data: new Uint8Array([1, 2, 3]), mimeType: 'audio/mp4' }
});
const fakeGemini = (writing: unknown, audit: unknown = { noChange: true }) => {
  const fetchImpl = vi.fn(async (_url: string, _init: RequestInit) => jsonResponse(audit));
  fetchImpl.mockResolvedValueOnce(jsonResponse(evidence)).mockResolvedValueOnce(jsonResponse(writing));
  return fetchImpl;
};
const run = async (
  writing: unknown = draft,
  audit: unknown = { noChange: true },
  overrides: Partial<RealClipCaptionGenerateInput['request']> = {}
) => {
  const fetchImpl = fakeGemini(writing, audit);
  const provider = createGeminiRealClipCaptionProvider({ apiKey: 'test-key', model: 'test-model', fetchImpl });
  return { fetchImpl, result: await provider.generate(input(overrides)) };
};
const promptAt = (fetchImpl: ReturnType<typeof fakeGemini>, call: number) =>
  JSON.parse(fetchImpl.mock.calls[call]![1].body as string).contents[0].parts[0].text as string;

describe('AI YouTube title', () => {
  it.each([
    ['shared caption', {}, draft],
    ['per-channel captions', { platforms: ['TIKTOK', 'YOUTUBE_SHORTS'] as const }, { ...draft, platformCaptions }]
  ])('asks the writing stage for youtubeTitle for a %s request', async (_name, overrides, writing) => {
    const { fetchImpl } = await run(writing, { noChange: true },
      overrides as Partial<RealClipCaptionGenerateInput['request']>);
    const writingPrompt = promptAt(fetchImpl, 1);
    expect(writingPrompt).toContain('"youtubeTitle": string');
    expect(writingPrompt).toContain('youtubeTitle คือชื่อวิดีโอ YouTube Shorts');
    expect(writingPrompt).toContain('ไม่เกิน 60 ตัวอักษร');
    expect(writingPrompt).toContain('ห้ามเกิน 100 ตัวอักษร');
  });

  it('lets the audit see and correct the title', async () => {
    const { fetchImpl } = await run();
    const auditPrompt = promptAt(fetchImpl, 2);
    expect(auditPrompt).toContain(`"youtubeTitle":"${draft.youtubeTitle}"`);
    expect(auditPrompt).toMatch(/\(caption, captionOptions, [^)]*youtubeTitle/u);
    expect(auditPrompt).toContain('youtubeTitle คือชื่อวิดีโอ YouTube Shorts');
  });

  it('returns a valid title trimmed with whitespace collapsed, and keeps searchTitle equal to the caption', async () => {
    const { result } = await run({ ...draft, youtubeTitle: '  รีวิวสมุด   60 หน้า\n สีน้ำเงิน\tและสีชมพู  ' });
    expect(result.youtubeTitle).toBe('รีวิวสมุด 60 หน้า สีน้ำเงิน และสีชมพู');
    expect(result.searchTitle).toBe(result.caption);
    expect(result.caption).toBe(draft.caption);
  });

  it('keeps a title of exactly 100 code points', async () => {
    const title = 'ก'.repeat(100);
    const { result } = await run({ ...draft, youtubeTitle: title });
    expect(result.youtubeTitle).toBe(title);
  });

  it('strips a leading or trailing hashtag list instead of dropping the title', async () => {
    const trailing = await run({ ...draft, youtubeTitle: 'รีวิวสมุด 60 หน้า #สมุด #เครื่องเขียน' });
    expect(trailing.result.youtubeTitle).toBe('รีวิวสมุด 60 หน้า');
    const leading = await run({ ...draft, youtubeTitle: '#สมุด #เครื่องเขียน รีวิวสมุด 60 หน้า' });
    expect(leading.result.youtubeTitle).toBe('รีวิวสมุด 60 หน้า');
  });

  it.each([
    ['over 100 code points', 'ก'.repeat(101)],
    ['an angle bracket', 'รีวิวสมุด <60 หน้า>'],
    ['only a greater-than sign', 'สมุด 60 หน้า > สมุดทั่วไป'],
    ['empty text', ''],
    ['only whitespace', '   \n '],
    ['only hashtags', '#สมุด #เครื่องเขียน'],
    ['a hashtag in the middle', 'รีวิว #สมุด 60 หน้า'],
    ['an emoji', 'รีวิวสมุด 60 หน้า 📒'],
    ['the wrong script', 'Sixty page notebook in two colours'],
    ['a non-string value', 42]
  ])('drops a title with %s without failing the caption', async (_name, youtubeTitle) => {
    const { result } = await run({ ...draft, youtubeTitle });
    expect(result).not.toHaveProperty('youtubeTitle');
    expect(result.caption).toBe(draft.caption);
    expect(result.searchTitle).toBe(draft.caption);
  });

  it('drops a title in another script than the caption language the seller chose', async () => {
    const { result } = await run({ ...draft, youtubeTitle: 'Sixty page notebook' }, { noChange: true },
      { captionLanguage: 'th' });
    expect(result).not.toHaveProperty('youtubeTitle');
    expect(result.caption).toBe(draft.caption);
  });

  it('applies an audit correction to the title', async () => {
    const { result } = await run(draft, { corrections: { youtubeTitle: '  สมุด 60 หน้า มีสองสี ' } });
    expect(result.youtubeTitle).toBe('สมุด 60 หน้า มีสองสี');
  });

  it('keeps the draft title when the audit corrects other fields only', async () => {
    const { result } = await run(draft, { corrections: { caption: 'สมุด60หน้า มีสีน้ำเงินกับสีชมพู' } });
    expect(result.caption).toBe('สมุด60หน้า มีสีน้ำเงินกับสีชมพู');
    expect(result.searchTitle).toBe(result.caption);
    expect(result.youtubeTitle).toBe(draft.youtubeTitle);
  });

  it('drops the title when the audit corrects it to an invalid one', async () => {
    const { result } = await run(draft, { corrections: { youtubeTitle: 'ก'.repeat(120) } });
    expect(result).not.toHaveProperty('youtubeTitle');
    expect(result.caption).toBe(draft.caption);
  });

  it('returns no title when the model did not write one', async () => {
    const { youtubeTitle: _omitted, ...withoutTitle } = draft;
    const { result } = await run(withoutTitle);
    expect(result).not.toHaveProperty('youtubeTitle');
  });
});

describe('AI YouTube title in the caption route', () => {
  const ownedClipKey = (userId: string) => `uploads/${userId}/clip/clip.mp4`;
  const fetchClipMedia = async () => ({ data: new Uint8Array([1, 2, 3]), mimeType: 'video/mp4' });
  const generateFromClip = (app: ReturnType<typeof createApp>, userId: string) => request(app)
    .post('/captions/generate-from-clip')
    .set('x-postdee-user-id', userId)
    .set('x-postdee-subscription-plan', 'STARTER')
    .send({ videoS3Key: ownedClipKey(userId) })
    .expect(200);
  const providerApp = (writing: unknown) => createApp({
    realClipCaptionProvider: createGeminiRealClipCaptionProvider({
      apiKey: 'test-key', model: 'test-model', fetchImpl: fakeGemini(writing)
    }),
    fetchClipMedia
  });

  it('returns the AI title with the caption and charges the usual credit', async () => {
    const response = await generateFromClip(providerApp(draft), 'title-route-valid');
    expect(response.body).toMatchObject({
      status: 'ok', caption: draft.caption, searchTitle: draft.caption, youtubeTitle: draft.youtubeTitle,
      quota: { usedThisMonth: 1, chargedCredits: 1 }
    });
    expect(response.body.isFallback).toBeUndefined();
  });

  it('omits an invalid title and charges the same as a valid one', async () => {
    const response = await generateFromClip(providerApp({ ...draft, youtubeTitle: 'รีวิว <สมุด>' }), 'title-route-invalid');
    expect(response.body).not.toHaveProperty('youtubeTitle');
    expect(response.body).toMatchObject({
      status: 'ok', caption: draft.caption, quota: { usedThisMonth: 1, chargedCredits: 1 }
    });
  });

  it('never adds a title to the uncharged fallback caption', async () => {
    const failing = createApp({
      realClipCaptionProvider: { generate: async () => { throw new Error('provider down'); } },
      fetchClipMedia
    });
    const response = await generateFromClip(failing, 'title-route-fallback');
    expect(response.body.isFallback).toBe(true);
    expect(response.body.quota).toMatchObject({ charged: false });
    expect(response.body).not.toHaveProperty('youtubeTitle');

    const local = await generateFromClip(createApp(), 'title-route-local');
    expect(local.body.model).toBe('local-real-clip-template');
    expect(local.body).not.toHaveProperty('youtubeTitle');
  });
});
