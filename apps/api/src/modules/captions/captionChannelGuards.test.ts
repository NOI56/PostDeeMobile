import { describe, expect, it, vi } from 'vitest';

import type { Platform } from '../posts/postStore.js';
import { readRealClipPlatformCaptions } from './captionService.js';
import { createGeminiRealClipCaptionProvider, type RealClipCaptionGenerateInput } from './realClipCaptionProvider.js';

// Audit of 2026-12-15: these per-channel rules rested on the prompt alone.
// Plain Thai consonants: one visible character each.
const thai = (length: number) => 'ก'.repeat(length);
const read = (platform: Platform, caption: string, hashtags: unknown) =>
  readRealClipPlatformCaptions({ [platform]: { caption, hashtags } }, [platform])?.[platform];
const typedTags = (text: string) => text.match(/#[\p{L}\p{M}\p{N}_]+/gu) ?? [];

describe('channel hashtag lists', () => {
  it('drops an empty or non-text hashtag instead of failing the whole set', () => {
    expect(read('TIKTOK', 'ตลาดนี้ของเยอะ', ['#ตลาด', '', '   ', null, 7, '#เรือ']))
      .toEqual({ caption: 'ตลาดนี้ของเยอะ', hashtags: ['#ตลาด', '#เรือ'] });
    expect(read('INSTAGRAM_REELS', 'ตลาดนี้ของเยอะ', [''])).toEqual({ caption: 'ตลาดนี้ของเยอะ', hashtags: [] });
  });

  it('still refuses a missing caption or a hashtag field that is not a list', () => {
    expect(read('TIKTOK', '  ', [])).toBeUndefined();
    expect(read('TIKTOK', 'ตลาดนี้ของเยอะ', '#ตลาด')).toBeUndefined();
    expect(read('TIKTOK', 'ตลาดนี้ของเยอะ', undefined)).toBeUndefined();
  });

  it('keeps hashtags in the stored form, without repeats and at most five', () => {
    expect(read('FACEBOOK_REELS', 'ตลาดนี้ของเยอะ',
      ['ตลาด', '##เรือ', '#ตลาด', '#ของ กิน', '#a', '#b', '#c', '#d']))
      .toEqual({ caption: 'ตลาดนี้ของเยอะ', hashtags: ['#ตลาด', '#เรือ', '#a', '#b', '#c'] });
  });
});

describe('Threads topic tag', () => {
  it('keeps the first usable tag when an earlier one is unusable', () => {
    expect(read('THREADS', 'ร้านนี้มีเมนูอะไรน่าลองบ้าง?', ['#เมนู เด็ด', '#เมนูร้าน', '#อาหาร'])?.hashtags)
      .toEqual(['#เมนูร้าน']);
    expect(read('THREADS', 'ร้านนี้มีเมนูอะไรน่าลองบ้าง?', ['', '#เมนูร้าน'])?.hashtags).toEqual(['#เมนูร้าน']);
    expect(read('THREADS', 'ร้านนี้มีเมนูอะไรน่าลองบ้าง?', ['#a.b', '#R&D', '#เมนูร้าน'])?.hashtags).toEqual(['#เมนูร้าน']);
  });

  it('drops a topic longer than 50 characters and accepts one of exactly 50', () => {
    const tooLong = `#${thai(51)}`;
    const longest = `#${thai(50)}`;
    expect(read('THREADS', 'ร้านนี้มีเมนูอะไรน่าลองบ้าง?', [tooLong, '#เมนูร้าน'])?.hashtags).toEqual(['#เมนูร้าน']);
    expect(read('THREADS', 'ร้านนี้มีเมนูอะไรน่าลองบ้าง?', [tooLong]))
      .toEqual({ caption: 'ร้านนี้มีเมนูอะไรน่าลองบ้าง?', hashtags: [] });
    expect(read('THREADS', 'ร้านนี้มีเมนูอะไรน่าลองบ้าง?', [longest])?.hashtags).toEqual([longest]);
    // The 50-character rule is for the Threads topic only.
    expect(read('TIKTOK', 'ร้านนี้มีเมนูอะไรน่าลองบ้าง?', [tooLong])?.hashtags).toEqual([tooLong]);
  });
});

describe('hashtags typed inside a channel caption', () => {
  const list = ['#ตลาด', '#เรือ', '#แม่น้ำ', '#ของกิน', '#เที่ยว'];

  it('counts them, so the caption and its list never hold more than five', () => {
    const entry = read('INSTAGRAM_REELS', 'เดิน #ตลาดน้ำ แล้วนั่ง #เรือหางยาว ต่อ', list);
    expect(entry).toEqual({ caption: 'เดิน #ตลาดน้ำ แล้วนั่ง #เรือหางยาว ต่อ', hashtags: ['#ตลาด', '#เรือ', '#แม่น้ำ'] });
  });

  it('does not repeat in the list a hashtag the caption already has', () => {
    expect(read('INSTAGRAM_REELS', 'เดิน #ตลาด ริมน้ำ', ['#ตลาด', '#เรือ'])?.hashtags).toEqual(['#เรือ']);
  });

  it('removes a typed hashtag list past five from the end and empties the list', () => {
    const entry = read('INSTAGRAM_REELS', 'ตลาดนี้ของเยอะ\n#a #b #c #d #e #f #g', list);
    expect(entry).toEqual({ caption: 'ตลาดนี้ของเยอะ\n#a #b #c #d #e', hashtags: [] });
  });

  it('keeps the words of hashtags typed past five in the middle of the text', () => {
    const entry = read('TIKTOK', '#a #b #c #d #e #f แล้ว #g ก็มา', list);
    expect(entry?.hashtags).toEqual([]);
    expect(entry?.caption).toBe('#a #b #c #d #e f แล้ว g ก็มา');
    expect(typedTags(entry!.caption)).toHaveLength(5);
  });

  it('does not take the # of a link or an entity for a hashtag', () => {
    const withLink = 'ดูเมนูที่ #เมนูร้าน https://shop.example/p#reviews';
    expect(read('THREADS', withLink, ['#อาหาร'])).toEqual({ caption: withLink, hashtags: [] });
    const entity = 'ร้านนี้ไม่แพง &#39;จริง&#39; page#top';
    expect(read('THREADS', entity, ['#อาหาร'])).toEqual({ caption: entity, hashtags: ['#อาหาร'] });
    // A hashtag attached to Thai text still counts.
    expect(read('THREADS', 'ลอง#เมนูร้าน แล้วชอบ', ['#อาหาร'])?.hashtags).toEqual([]);
  });

  it('removes trailing hashtags past the limit across a long run of spaces quickly', () => {
    const started = Date.now();
    const entry = read('THREADS', `ร้านนี้ #เมนูร้าน${' '.repeat(60000)}#อาหาร`, []);
    expect(entry?.caption).toBe('ร้านนี้ #เมนูร้าน');
    expect(Date.now() - started).toBeLessThan(1000);
  });

  it('keeps the word of a typed Threads hashtag that Threads would refuse as a topic', () => {
    const long = thai(60);
    expect(read('THREADS', `ร้านนี้ #${long} น่าลอง`, ['#เมนูร้าน']))
      .toEqual({ caption: `ร้านนี้ ${long} น่าลอง`, hashtags: ['#เมนูร้าน'] });
  });

  it('leaves Threads one hashtag in all', () => {
    expect(read('THREADS', 'ร้านนี้มี #เมนูร้าน อะไรน่าลอง?', ['#อาหาร']))
      .toEqual({ caption: 'ร้านนี้มี #เมนูร้าน อะไรน่าลอง?', hashtags: [] });
    expect(read('THREADS', 'ร้านนี้มีอะไรน่าลอง? #เมนูร้าน #อาหาร', ['#ร้าน']))
      .toEqual({ caption: 'ร้านนี้มีอะไรน่าลอง? #เมนูร้าน', hashtags: [] });
  });
});

const evidence = {
  transcript: 'ตลาดนี้ของเยอะมาก หนึ่งวันไม่พอ ต้องกลับมาอีก วันหยุดชอบนั่งเรือริมแม่น้ำ ราคาไม่แพง',
  detectedSpokenLanguage: 'th', visibleText: [], visualObservations: [], enoughEvidence: true
};
const draft = (platformCaptions: Record<string, unknown>, overrides: Record<string, unknown> = {}) => ({
  caption: thai(60), captionOptions: [thai(50), thai(40)], hashtags: ['#ตลาด'], seoKeywords: ['ตลาด'],
  detectedSpokenLanguage: 'th', captionLanguage: 'th', targetMarket: 'TH', platformCaptions, ...overrides
});
const reply = (payload: unknown) => ({
  ok: true,
  json: async () => ({ candidates: [{ content: { parts: [{ text: JSON.stringify(payload) }] } }] })
});
const generate = (writeAnswer: ReturnType<typeof draft>, auditAnswer: unknown = { noChange: true }, length?: 'short' | 'medium') => {
  const fetchImpl = vi.fn(async (_url: string, _init: RequestInit) => reply(auditAnswer));
  fetchImpl.mockResolvedValueOnce(reply(evidence)).mockResolvedValueOnce(reply(writeAnswer));
  const input: RealClipCaptionGenerateInput = {
    request: {
      videoS3Key: 'uploads/channel-guard-owner/clip/clip.mp4', selectedFrameKeys: [], deleteAfterUse: false,
      platforms: Object.keys(writeAnswer.platformCaptions) as Platform[],
      ...(length ? { writingStyle: { tone: 'auto', length, emoji: 'auto', examples: [] } } : {})
    },
    mode: 'AUDIO_ONLY',
    audio: { data: new Uint8Array([1, 2, 3]), mimeType: 'video/mp4' }
  };
  return createGeminiRealClipCaptionProvider({ apiKey: 'test-key', model: 'test-model', fetchImpl }).generate(input);
};
const channel = (length: number, hashtags: string[] = ['#ตลาด']) => ({ caption: thai(length), hashtags });

describe('channel caption length guard', () => {
  it('replaces a first-draft channel caption past the guard with a shared text that fits', async () => {
    const result = await generate(draft({ TIKTOK: channel(400) }));
    expect(result.platformCaptions?.TIKTOK).toEqual({ caption: thai(50), hashtags: ['#ตลาด'] });
    // The shared texts are untouched.
    expect(result.caption).toBe(thai(60));
    expect(result.captionOptions).toEqual([thai(50), thai(40)]);
  });

  it('keeps a channel caption inside the guard as written', async () => {
    const result = await generate(draft({ TIKTOK: channel(180), INSTAGRAM_REELS: channel(45) }));
    expect(result.platformCaptions?.TIKTOK?.caption).toBe(thai(180));
    expect(result.platformCaptions?.INSTAGRAM_REELS?.caption).toBe(thai(45));
  });

  it('gives several channels past the guard different texts while unused ones remain', async () => {
    const result = await generate(draft({
      TIKTOK: channel(400), YOUTUBE_SHORTS: channel(55), INSTAGRAM_REELS: channel(410),
      FACEBOOK_REELS: channel(420), THREADS: channel(430)
    }));
    const captions = Object.fromEntries(Object.entries(result.platformCaptions ?? {})
      .map(([platform, entry]) => [platform, entry.caption]));
    expect(captions).toEqual({
      TIKTOK: thai(50), YOUTUBE_SHORTS: thai(55), INSTAGRAM_REELS: thai(40),
      FACEBOOK_REELS: thai(60), THREADS: thai(50)
    });
  });

  it('never fails or cuts a channel caption when no shared text fits', async () => {
    const result = await generate(draft({ TIKTOK: channel(400) }, { caption: thai(260), captionOptions: [thai(260), thai(250)] }));
    expect(result.platformCaptions?.TIKTOK?.caption).toBe(thai(400));
  });

  it('skips a replacement the channel cannot take', async () => {
    const withAngle = `${thai(30)} <3`;
    const result = await generate(draft({ YOUTUBE_SHORTS: channel(400) }, { captionOptions: [withAngle, thai(40)] }));
    expect(result.platformCaptions?.YOUTUBE_SHORTS?.caption).toBe(thai(40));
  });

  it('uses the larger guard for medium captions', async () => {
    const result = await generate(draft({ TIKTOK: channel(340), INSTAGRAM_REELS: channel(400) }), { noChange: true }, 'medium');
    expect(result.platformCaptions?.TIKTOK?.caption).toBe(thai(340));
    expect(result.platformCaptions?.INSTAGRAM_REELS?.caption).toBe(thai(50));
  });

  it('keeps an audit correction that brings the channel caption inside the guard', async () => {
    const result = await generate(draft({ TIKTOK: channel(400) }), {
      corrections: { platformCaptions: { TIKTOK: { caption: thai(120), hashtags: ['#ตลาด'] } } }
    });
    expect(result.platformCaptions?.TIKTOK?.caption).toBe(thai(120));
  });

  it('does not count hashtags typed in a channel caption as its length', async () => {
    const typed = `${thai(150)} #ตลาดน้ำ #เรือหางยาว #ของกินอร่อย #เที่ยวไทย`;
    const result = await generate(draft({ INSTAGRAM_REELS: { caption: typed, hashtags: [] } }));
    expect(result.platformCaptions?.INSTAGRAM_REELS?.caption).toBe(typed);
  });

  it('refits the hashtag list when the audit lengthened a caption and the draft text returns', async () => {
    const draftText = `${thai(40)} #เรือ #แม่น้ำ`;
    const result = await generate(draft({ TIKTOK: { caption: draftText, hashtags: ['#ตลาด'] } }), {
      corrections: { platformCaptions: { TIKTOK: { caption: thai(300), hashtags: ['#ตลาด', '#เรือ', '#ของกิน', '#เที่ยว', '#ริมน้ำ'] } } }
    });
    expect(result.platformCaptions?.TIKTOK).toEqual({ caption: draftText, hashtags: ['#ตลาด', '#ของกิน', '#เที่ยว'] });
  });

  it('refits the hashtag list when the replacement text has typed hashtags', async () => {
    const withTags = `${thai(30)} #เรือ #แม่น้ำ`;
    const result = await generate(draft(
      { INSTAGRAM_REELS: channel(400, ['#ตลาด', '#เรือ', '#ของกิน', '#เที่ยว', '#ริมน้ำ']) },
      { captionOptions: [withTags] }
    ));
    expect(result.platformCaptions?.INSTAGRAM_REELS).toEqual({ caption: withTags, hashtags: ['#ตลาด', '#ของกิน', '#เที่ยว'] });
  });
});

describe('channel hashtags through a whole generation', () => {
  it('answers with real captions when one channel lists an empty hashtag', async () => {
    const result = await generate(draft({ TIKTOK: channel(45, ['#ตลาด', '']), THREADS: channel(40, ['#ตลาด น้ำ', '#เรือ']) }));
    expect(result.platformCaptions).toEqual({
      TIKTOK: { caption: thai(45), hashtags: ['#ตลาด'] }, THREADS: { caption: thai(40), hashtags: ['#เรือ'] }
    });
  });

  it('does not top a channel up past three hashtags counting the ones typed in its caption', async () => {
    const shared = ['#ตลาด', '#เรือ', '#แม่น้ำ', '#ของกิน'];
    const threeTyped = `${thai(30)} #ตลาด #เรือ #แม่น้ำ`;
    const oneTyped = `${thai(30)} #ตลาด`;
    const result = await generate(draft(
      { TIKTOK: { caption: threeTyped, hashtags: [] }, INSTAGRAM_REELS: { caption: oneTyped, hashtags: [] } },
      { hashtags: shared }
    ));
    expect(result.platformCaptions?.TIKTOK).toEqual({ caption: threeTyped, hashtags: [] });
    expect(result.platformCaptions?.INSTAGRAM_REELS).toEqual({ caption: oneTyped, hashtags: ['#เรือ', '#แม่น้ำ'] });
  });
});
