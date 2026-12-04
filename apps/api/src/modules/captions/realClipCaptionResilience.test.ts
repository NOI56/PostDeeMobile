import { describe, expect, it, vi } from 'vitest';

import { createGeminiRealClipCaptionProvider, type RealClipCaptionGenerateInput } from './realClipCaptionProvider.js';

// Regressions from a real Staging clip (2026-11-09): a Thai talking-head
// travel vlog with clear speech got no caption on any model.
const transcript = 'ในเมืองไทยมารวมที่จตุจักร ถ้าคนที่เคยไปรับรองว่าหนึ่งวันเนี่ยจะไม่พอ ต้องกลับมาอีก ' +
  'ส่วนวันหยุดเราอาจจะไปเที่ยวตามริมแม่น้ำ โดยส่วนตัวแล้วชอบนั่งเรือ ระยะทางใกล้ๆ ราคาไม่แพง';
const evidence = {
  transcript, detectedSpokenLanguage: 'th', visibleText: [],
  visualObservations: ['ผู้หญิงพูดหน้ากล้อง'], enoughEvidence: true
};
const caption = {
  caption: 'ใครเคยไปเดินตลาดนัดจตุจักรแล้วรู้สึกว่าวันเดียวไม่พอบ้างไหมคะ',
  captionOptions: ['เดินจตุจักรวันเดียวไม่พอจริง ๆ'],
  hashtags: ['#จตุจักร', '#นั่งเรือ', '#boatbus'],
  seoKeywords: ['จตุจักร', 'weekend market', 'นั่งเรือ'],
  detectedSpokenLanguage: 'th', captionLanguage: 'th', targetMarket: 'TH',
  platformCaptions: { TIKTOK: { caption: 'จตุจักรวันเดียวไม่พอจริง ๆ ค่ะ', hashtags: ['#จตุจักร', '#weekendmarket'] } }
};
const reply = (payload: unknown) => ({
  ok: true,
  json: async () => ({ candidates: [{ content: { parts: [{ text: JSON.stringify(payload) }] } }] })
});
const input = (): RealClipCaptionGenerateInput => ({
  request: {
    videoS3Key: 'uploads/owner/clip/clip.mp4', selectedFrameKeys: [], deleteAfterUse: false,
    platforms: ['TIKTOK'], appLanguage: 'th'
  },
  mode: 'AUDIO_WITH_FRAMES',
  audio: { data: new Uint8Array([1, 2, 3]), mimeType: 'video/mp4' }
});
const run = (evidenceAnswer: unknown, writeAnswer: unknown = caption, auditAnswer: unknown = { noChange: true }) => {
  const fetchImpl = vi.fn(async (_url: string, _init: RequestInit) => reply(auditAnswer));
  fetchImpl.mockResolvedValueOnce(reply(evidenceAnswer)).mockResolvedValueOnce(reply(writeAnswer));
  const provider = createGeminiRealClipCaptionProvider({ apiKey: 'test-key', model: 'test-model', fetchImpl });
  return { fetchImpl, pending: provider.generate(input()) };
};

describe('evidence judgement', () => {
  it('writes a caption when the model under-rates clear, substantial speech', async () => {
    const { fetchImpl, pending } = run({ ...evidence, enoughEvidence: false });
    const result = await pending;
    expect(fetchImpl).toHaveBeenCalledTimes(3);
    expect(result.caption).toContain('จตุจักร');
  });

  it.each([
    { transcript: 'อืม ค่ะ', detectedSpokenLanguage: 'th' },
    { transcript: transcript, detectedSpokenLanguage: 'und' },
    { transcript: '', detectedSpokenLanguage: 'und' }
  ])('still stops on thin or unidentified speech the model rejects: %j', async (speech) => {
    const { fetchImpl, pending } = run({ ...evidence, ...speech, visualObservations: [], enoughEvidence: false });
    await expect(pending).rejects.toMatchObject({ code: 'AI_CAPTION_INSUFFICIENT_EVIDENCE' });
    expect(fetchImpl).toHaveBeenCalledTimes(1);
  });

  it('tells the model that clear speech about any topic is enough, not only products', async () => {
    const { fetchImpl, pending } = run(evidence);
    await pending;
    const system = JSON.parse(fetchImpl.mock.calls[0]![1].body as string).systemInstruction.parts[0].text as string;
    expect(system).toContain('สถานที่');
    expect(system).toContain('ประสบการณ์');
    expect(system).toContain('ไม่จำเป็นต้องเป็นสินค้า');
  });
});

describe('labels in another script', () => {
  it('drops English hashtags and keywords from a Thai caption instead of rejecting it', async () => {
    const { pending } = run(evidence);
    const result = await pending;
    expect(result.caption).toBe(caption.caption);
    expect(result.hashtags).toEqual(['#จตุจักร', '#นั่งเรือ']);
    expect(result.seoKeywords).toEqual(['จตุจักร', 'นั่งเรือ']);
    // The channel's own English tag is dropped, then it takes the shared Thai one.
    expect(result.platformCaptions?.TIKTOK).toEqual({ caption: 'จตุจักรวันเดียวไม่พอจริง ๆ ค่ะ', hashtags: ['#จตุจักร', '#นั่งเรือ'] });
  });

  it('still rejects a caption whose text is in the wrong language', async () => {
    const { pending } = run(evidence, { ...caption, caption: 'Chatuchak market is too big for one day' });
    await expect(pending).rejects.toMatchObject({ code: 'AI_CAPTION_GROUNDING_FAILED' });
  });
});

describe('answers wrapped in a one-item array', () => {
  it('reads evidence, draft and audit answers that the model wrapped in [ ]', async () => {
    const { fetchImpl, pending } = run([evidence], [caption], [{ noChange: true }]);
    const result = await pending;
    expect(fetchImpl).toHaveBeenCalledTimes(3);
    expect(result.caption).toBe(caption.caption);
  });

  it.each([[[]], [[evidence, evidence]], [['text']]])('still rejects other arrays: %j', async (answer) => {
    const { pending } = run(answer);
    await expect(pending).rejects.toThrow('invalid JSON');
  });
});
