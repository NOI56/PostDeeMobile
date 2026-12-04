import { describe, expect, it, vi } from 'vitest';

import { createGeminiRealClipCaptionProvider, type RealClipCaptionGenerateInput } from './realClipCaptionProvider.js';

// Owner report (2026-11-09): Standard (2.5) captions came back as long as the
// clip's speech. The 2.5 audit rewrote a short draft toward the transcript.
const evidence = {
  transcript: 'ตลาดนี้ของเยอะมาก หนึ่งวันไม่พอ ต้องกลับมาอีก วันหยุดชอบนั่งเรือริมแม่น้ำ ราคาไม่แพง',
  detectedSpokenLanguage: 'th', visibleText: [], visualObservations: [], enoughEvidence: true
};
// Plain Thai consonants: one visible character each.
const thai = (length: number) => 'ก'.repeat(length);
const draft = (overrides: Record<string, unknown> = {}) => ({
  caption: thai(60), captionOptions: [thai(50), thai(40)], hashtags: ['#ตลาด'], seoKeywords: ['ตลาด'],
  detectedSpokenLanguage: 'th', captionLanguage: 'th', targetMarket: 'TH',
  platformCaptions: { TIKTOK: { caption: thai(45), hashtags: ['#ตลาด'] } },
  ...overrides
});
const reply = (payload: unknown) => ({
  ok: true,
  json: async () => ({ candidates: [{ content: { parts: [{ text: JSON.stringify(payload) }] } }] })
});
const run = (writeAnswer: unknown, auditAnswer: unknown, length?: 'short' | 'medium') => {
  const fetchImpl = vi.fn(async (_url: string, _init: RequestInit) => reply(auditAnswer));
  fetchImpl.mockResolvedValueOnce(reply(evidence)).mockResolvedValueOnce(reply(writeAnswer));
  const input: RealClipCaptionGenerateInput = {
    request: {
      videoS3Key: 'uploads/length-owner/clip/clip.mp4', selectedFrameKeys: [], deleteAfterUse: false,
      platforms: ['TIKTOK'],
      ...(length ? { writingStyle: { tone: 'auto', length, emoji: 'auto', examples: [] } } : {})
    },
    mode: 'AUDIO_ONLY',
    audio: { data: new Uint8Array([1, 2, 3]), mimeType: 'video/mp4' }
  };
  const provider = createGeminiRealClipCaptionProvider({ apiKey: 'test-key', model: 'test-model', fetchImpl });
  return { fetchImpl, pending: provider.generate(input) };
};
const promptOf = (fetchImpl: ReturnType<typeof run>['fetchImpl'], call: number) =>
  JSON.parse(fetchImpl.mock.calls[call]![1].body as string).contents[0].parts[0].text as string;

describe('caption length in the prompts', () => {
  it('gives short and automatic captions a 150-character limit in writing and audit', async () => {
    const { fetchImpl, pending } = run(draft(), { noChange: true });
    await pending;
    for (const call of [1, 2]) {
      const prompt = promptOf(fetchImpl, call);
      expect(prompt).toContain('ยาวไม่เกิน 150 ตัวอักษร');
      expect(prompt).not.toContain('ยาวไม่เกิน 300 ตัวอักษร');
      expect(prompt).toContain('ไม่คัดลอกคำพูดในคลิปมาทั้งท่อน');
    }
  });

  it('gives medium captions a 300-character limit', async () => {
    const { fetchImpl, pending } = run(draft(), { noChange: true }, 'medium');
    await pending;
    expect(promptOf(fetchImpl, 1)).toContain('ยาวไม่เกิน 300 ตัวอักษร');
    expect(promptOf(fetchImpl, 1)).not.toContain('ยาวไม่เกิน 150 ตัวอักษร');
  });

  it('tells the audit to keep a correct paraphrase and never lengthen or add content', async () => {
    const { fetchImpl, pending } = run(draft(), { noChange: true });
    await pending;
    const audit = promptOf(fetchImpl, 2);
    expect(audit).toContain('ถ้าร่างถูกต้องตามหลักฐานแม้ใช้คำต่างจากคำพูดในคลิป ให้ถือว่าถูกต้อง');
    expect(audit).toContain('ห้ามเติมเนื้อหาที่ร่างไม่มี ยกเว้นข้อเสียหรือข้อจำกัดที่ร่างตัดหายไป');
    expect(audit).toContain('ห้ามทำให้ข้อความยาวเกินกำหนด');
    // Restoring a dropped negative stays the audit's job.
    expect(audit).toContain('รักษาข้อเสียและข้อจำกัดของผู้พูด');
  });
});

describe('length guard after the audit', () => {
  it('keeps the draft caption when the audit lengthens it past the limit', async () => {
    const { pending } = run(draft(), { corrections: { caption: thai(240) } });
    expect((await pending).caption).toBe(thai(60));
  });

  it('keeps an audit correction that stays within the limit, even when longer', async () => {
    const { pending } = run(draft(), { corrections: { caption: thai(120) } });
    expect((await pending).caption).toBe(thai(120));
  });

  it('keeps an audit correction that shortens an over-long draft', async () => {
    const { pending } = run(draft({ caption: thai(260) }), { corrections: { caption: thai(90) } });
    expect((await pending).caption).toBe(thai(90));
  });

  it('keeps the draft channel caption when the audit lengthens it past the limit', async () => {
    const { pending } = run(draft(), {
      corrections: { platformCaptions: { TIKTOK: { caption: thai(300), hashtags: ['#ตลาด'] } } }
    });
    expect((await pending).platformCaptions?.TIKTOK?.caption).toBe(thai(45));
  });

  it('drops caption options past the limit and keeps the main caption as the only option if none remain', async () => {
    const some = run(draft(), { corrections: { captionOptions: [thai(70), thai(250)] } });
    expect((await some.pending).captionOptions).toEqual([thai(70)]);
    const none = run(draft({ captionOptions: [thai(260)] }), { noChange: true });
    expect((await none.pending).captionOptions).toEqual([thai(60)]);
  });

  it('never fails a caption only because the main text is long', async () => {
    const { pending } = run(draft({ caption: thai(260), captionOptions: [thai(260), thai(250)] }), { noChange: true });
    expect((await pending).caption).toBe(thai(260));
  });

  // Since 2026-12-04 (see captionQualityGuards.test.ts): the app shows the main
  // caption as the first choice, so it gives way to an option that fits.
  it('replaces a main caption past the limit with the longest option that fits', async () => {
    const { pending } = run(draft({ caption: thai(260) }), { noChange: true });
    const result = await pending;
    expect(result.caption).toBe(thai(50));
    expect(result.captionOptions).toEqual([thai(50), thai(40)]);
  });

  it('allows medium captions up to their larger limit', async () => {
    const { pending } = run(draft(), { corrections: { caption: thai(280) } }, 'medium');
    expect((await pending).caption).toBe(thai(280));
  });
});
