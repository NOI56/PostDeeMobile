import { describe, expect, it, vi } from 'vitest';

import { createGeminiRealClipCaptionProvider, type RealClipCaptionGenerateInput } from './realClipCaptionProvider.js';

const evidence = {
  transcript: 'สมุด60หน้า ราคา49บาท มีสีน้ำเงินและสีชมพู', detectedSpokenLanguage: 'th',
  visibleText: [], visualObservations: [], enoughEvidence: true
};
const draft = {
  caption: 'สมุด60หน้า ราคา49บาท ส่งฟรีวันนี้ 🎉', captionOptions: ['สมุด60หน้า มีสองสีให้เลือก'],
  hashtags: ['#สมุด', '#ส่งฟรี'], seoKeywords: ['สมุด'], detectedSpokenLanguage: 'th',
  captionLanguage: 'th', targetMarket: 'Thailand',
  platformCaptions: {
    TIKTOK: { caption: 'สมุด60หน้า ส่งฟรี', hashtags: ['#สมุด'] },
    INSTAGRAM_REELS: { caption: 'สมุด60หน้า ราคา49บาท', hashtags: ['#สมุด'] }
  }
};
const jsonResponse = (payload: unknown) => ({
  ok: true,
  json: async () => ({ candidates: [{ content: { parts: [{ text: JSON.stringify(payload) }] } }] })
});
const input = (overrides: Partial<RealClipCaptionGenerateInput['request']> = {}): RealClipCaptionGenerateInput => ({
  request: {
    videoS3Key: 'uploads/audit-owner/clip/audio.m4a', mediaKind: 'audio', selectedFrameKeys: [],
    deleteAfterUse: false, platforms: ['TIKTOK', 'INSTAGRAM_REELS'], ...overrides
  },
  mode: 'AUDIO_WITH_FRAMES', audio: { data: new Uint8Array([1, 2, 3]), mimeType: 'audio/mp4' }
});
const run = async (audit: unknown, overrides: Partial<RealClipCaptionGenerateInput['request']> = {}, writing: unknown = draft) => {
  const fetchImpl = vi.fn(async (_url: string, _init: RequestInit) => jsonResponse(audit));
  fetchImpl.mockResolvedValueOnce(jsonResponse(evidence)).mockResolvedValueOnce(jsonResponse(writing));
  const provider = createGeminiRealClipCaptionProvider({ apiKey: 'test-key', model: 'test-model', fetchImpl });
  return { fetchImpl, pending: provider.generate(input(overrides)) };
};

describe('slim audit stage', () => {
  it('asks for "no change" or only the corrected fields instead of a full rewrite', async () => {
    const { fetchImpl, pending } = await run({ noChange: true });
    await pending;
    const audit = JSON.parse(fetchImpl.mock.calls[2]![1].body as string).contents[0].parts[0].text as string;
    expect(audit).toContain('{"noChange": true}');
    expect(audit).toContain('{"corrections": {...}}');
    expect(audit).toContain('ลบสินค้าหรือสิ่งของ');
    expect(audit).toContain(draft.platformCaptions.TIKTOK.caption);
    expect(audit).not.toContain('ครบทุกฟิลด์');
    // The writing stage's own output format is not repeated in the audit.
    expect(audit).not.toContain('ตอบเฉพาะ JSON object โดยใช้ชื่อฟิลด์เหล่านี้เท่านั้น');
  });

  it('keeps the draft when the audit says nothing needs to change', async () => {
    const { pending } = await run({ noChange: true });
    const result = await pending;
    expect(result.caption).toBe(draft.caption);
    expect(result.captionOptions).toEqual(draft.captionOptions);
    // Channel captions stay; each channel's single hashtag is filled from the
    // shared list (see captionQualityGuards.test.ts, 2026-12-04).
    expect(result.platformCaptions).toEqual({
      TIKTOK: { caption: draft.platformCaptions.TIKTOK.caption, hashtags: ['#สมุด', '#ส่งฟรี'] },
      INSTAGRAM_REELS: { caption: draft.platformCaptions.INSTAGRAM_REELS.caption, hashtags: ['#สมุด', '#ส่งฟรี'] }
    });
    expect(result.hashtags).toEqual(draft.hashtags);
  });

  it('merges only the corrected fields and channels, removing an invented claim', async () => {
    const { pending } = await run({ corrections: {
      caption: 'สมุด60หน้า ราคา49บาท มีสีน้ำเงินกับสีชมพู', hashtags: ['#สมุด'],
      platformCaptions: { TIKTOK: { caption: 'สมุด60หน้า มีสองสี' } }
    } });
    const result = await pending;
    expect(result.caption).toBe('สมุด60หน้า ราคา49บาท มีสีน้ำเงินกับสีชมพู');
    expect(result.hashtags).toEqual(['#สมุด']);
    expect(result.captionOptions).toEqual(draft.captionOptions);
    expect(result.platformCaptions).toEqual({
      TIKTOK: { caption: 'สมุด60หน้า มีสองสี', hashtags: ['#สมุด'] },
      INSTAGRAM_REELS: draft.platformCaptions.INSTAGRAM_REELS
    });
    expect(JSON.stringify({ caption: result.caption, tiktok: result.platformCaptions?.TIKTOK })).not.toContain('ส่งฟรี');
  });

  it('still removes emoji after merging when the style forbids them', async () => {
    const { pending } = await run({ corrections: { captionOptions: ['สองสีให้เลือก ✨'] } },
      { writingStyle: { tone: 'auto', length: 'auto', emoji: 'none', examples: [] } });
    const result = await pending;
    expect(result.caption).toBe('สมุด60หน้า ราคา49บาท ส่งฟรีวันนี้');
    expect(result.captionOptions).toEqual(['สองสีให้เลือก']);
  });

  it('still enforces the output language after merging', async () => {
    const { pending } = await run({ corrections: { caption: 'Sixty-page notebook for 49 baht' } });
    await expect(pending).rejects.toMatchObject({ code: 'AI_CAPTION_GROUNDING_FAILED' });
  });

  it.each([{ corrections: { caption: '' } }, { corrections: [] }, { noChange: 'yes' }, {}])(
    'rejects an unusable audit answer %j', async (audit) => {
      const { pending } = await run(audit);
      await expect(pending).rejects.toMatchObject({ code: 'AI_CAPTION_GROUNDING_FAILED' });
    });

  it('still accepts an older full corrected caption', async () => {
    const corrected = { ...draft, caption: 'สมุด60หน้า ราคา49บาทค่ะ',
      platformCaptions: { ...draft.platformCaptions, TIKTOK: { caption: 'สมุด60หน้า', hashtags: [] } } };
    const { pending } = await run(corrected);
    const result = await pending;
    expect(result.caption).toBe('สมุด60หน้า ราคา49บาทค่ะ');
    expect(result.platformCaptions?.TIKTOK).toEqual({ caption: 'สมุด60หน้า', hashtags: ['#สมุด', '#ส่งฟรี'] });
  });
});
