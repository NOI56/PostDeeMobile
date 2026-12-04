import { Buffer } from 'node:buffer';

import { describe, expect, it, vi } from 'vitest';

import { createGeminiRealClipCaptionProvider, type RealClipCaptionGenerateInput } from './realClipCaptionProvider.js';

// Live check on a phone (2026-12-04, Staging, 32 captions over 15 clips in 10
// languages). Standard wrote main captions of 226 characters against the 150
// limit, added praise the clip never said, dropped the drawback in other
// options, and lost a brand hashtag; a clip with on-screen text and no speech
// got its language by chance; a Thai hashtag came back with Korean letters in
// it; and automatic mode checked the script only for Thai and English.

type Evidence = {
  transcript: string;
  detectedSpokenLanguage: string;
  visibleText: string[];
  visualObservations: string[];
  enoughEvidence: boolean;
  onScreenTextLanguage?: string;
};
const speech = (transcript: string, detectedSpokenLanguage: string, visibleText: string[] = []): Evidence => ({
  transcript, detectedSpokenLanguage, visibleText, visualObservations: [], enoughEvidence: true
});
const textOnly = (visibleText: string[], onScreenTextLanguage?: string): Evidence => ({
  transcript: '', detectedSpokenLanguage: 'und', visibleText, visualObservations: ['text on a plain background'],
  enoughEvidence: true, ...(onScreenTextLanguage ? { onScreenTextLanguage } : {})
});
const draft = (caption: string, captionLanguage: string, overrides: Record<string, unknown> = {}) => ({
  caption, captionOptions: [caption], hashtags: [], seoKeywords: [],
  detectedSpokenLanguage: 'und', captionLanguage, targetMarket: 'auto', ...overrides
});
const reply = (payload: unknown) => ({
  ok: true,
  json: async () => ({ candidates: [{ content: { parts: [{ text: JSON.stringify(payload) }] } }] })
});
const run = (
  evidence: Evidence,
  writeAnswer: unknown,
  options: { auditAnswer?: unknown; request?: Partial<RealClipCaptionGenerateInput['request']> } = {}
) => {
  const fetchImpl = vi.fn(async (_url: string, _init: RequestInit) => reply(options.auditAnswer ?? { noChange: true }));
  fetchImpl.mockResolvedValueOnce(reply(evidence)).mockResolvedValueOnce(reply(writeAnswer));
  const input: RealClipCaptionGenerateInput = {
    request: {
      videoS3Key: 'uploads/quality-owner/clip/clip.mp4', selectedFrameKeys: ['frame-1.jpg'], deleteAfterUse: false,
      appLanguage: 'th', captionLanguage: 'auto', ...options.request
    },
    mode: 'AUDIO_WITH_FRAMES',
    audio: { data: new Uint8Array([1, 2, 3]), mimeType: 'video/mp4' },
    frames: [{ data: new Uint8Array([1, 2, 3]), mimeType: 'image/jpeg' }]
  };
  const provider = createGeminiRealClipCaptionProvider({ apiKey: 'test-key', model: 'test-model', fetchImpl });
  return { fetchImpl, pending: provider.generate(input) };
};
type Run = ReturnType<typeof run>;
const bodyOf = (fetchImpl: Run['fetchImpl'], call: number) => {
  const body = fetchImpl.mock.calls[call]![1].body as string | Uint8Array;
  return JSON.parse(typeof body === 'string' ? body : Buffer.from(body).toString('utf8')) as {
    systemInstruction: { parts: Array<{ text: string }> };
    contents: Array<{ parts: Array<{ text?: string }> }>;
  };
};
const promptOf = (fetchImpl: Run['fetchImpl'], call: number) => bodyOf(fetchImpl, call).contents[0]!.parts.at(-1)!.text!;
const groundingFailed = { code: 'AI_CAPTION_GROUNDING_FAILED' };

const englishSpeech = speech(
  'Unboxing the AirBeat Mini wireless earbuds. The case feels a bit plastic, but the earbuds are really light. They cost 39 dollars.',
  'en'
);
const english = (length: number) => 'earbuds '.repeat(40).slice(0, length - 1) + '.';

describe('main caption length', () => {
  it('uses the longest option that fits when the main caption is past the limit', async () => {
    const { pending } = run(englishSpeech, draft(english(226), 'en', {
      captionOptions: [english(226), english(122), english(176)]
    }));
    const result = await pending;
    expect(result.caption).toBe(english(176));
    expect(result.searchTitle).toBe(english(176));
    expect(result.captionOptions).toEqual([english(122), english(176)]);
  });

  it('keeps a long main caption when no option fits, and still answers', async () => {
    const { pending } = run(englishSpeech, draft(english(226), 'en', { captionOptions: [english(226), english(210)] }));
    const result = await pending;
    expect(result.caption).toBe(english(226));
    expect(result.captionOptions).toEqual([english(226)]);
  });

  it('leaves a main caption inside the limit alone, even when an option is longer', async () => {
    const { pending } = run(englishSpeech, draft(english(170), 'en', { captionOptions: [english(170), english(178)] }));
    expect((await pending).caption).toBe(english(170));
  });

  it('tells the audit which texts are past the limit and how long they are', async () => {
    const { fetchImpl, pending } = run(englishSpeech, draft(english(226), 'en', {
      captionOptions: [english(226), english(122), english(200)],
      platformCaptions: { TIKTOK: { caption: english(190), hashtags: [] }, THREADS: { caption: english(90), hashtags: [] } }
    }), { request: { platforms: ['TIKTOK', 'THREADS'] } });
    await pending;
    const audit = promptOf(fetchImpl, 2);
    expect(audit).toContain('ข้อความต่อไปนี้ยาวเกิน 150 ตัวอักษร ต้องเขียนใหม่ให้สั้นลงโดยคงข้อเท็จจริงสำคัญและข้อเสียหลัก');
    expect(audit).toContain('caption (226 ตัวอักษร)');
    expect(audit).toContain('captionOptions ข้อที่ 1 (226 ตัวอักษร)');
    expect(audit).toContain('captionOptions ข้อที่ 3 (200 ตัวอักษร)');
    expect(audit).toContain('platformCaptions.TIKTOK (190 ตัวอักษร)');
    expect(audit).not.toContain('captionOptions ข้อที่ 2 (');
    expect(audit).not.toContain('platformCaptions.THREADS (');
  });

  it('does not ask the audit to shorten anything when every text fits', async () => {
    const { fetchImpl, pending } = run(englishSpeech, draft(english(140), 'en', { captionOptions: [english(140), english(176)] }));
    await pending;
    expect(promptOf(fetchImpl, 2)).not.toContain('ข้อความต่อไปนี้ยาวเกิน');
  });

  it.each([
    { length: undefined, words: 25, points: '1–2' },
    { length: 'medium' as const, words: 50, points: '2–3' }
  ])('gives a word budget for languages that put spaces between words ($words words)', async ({ length, words, points }) => {
    const { fetchImpl, pending } = run(englishSpeech, draft(english(120), 'en'), {
      request: length ? { writingStyle: { tone: 'auto', length, emoji: 'none', examples: [] } } : {}
    });
    await pending;
    for (const call of [1, 2]) {
      const prompt = promptOf(fetchImpl, call);
      expect(prompt).toContain(`ไม่เกินราว ${words} คำ`);
      expect(prompt).toContain(`เลือกเล่าเฉพาะ ${points} จุดสำคัญกับข้อเสียหลัก ไม่ต้องเล่าครบทุกอย่างในคลิป`);
      expect(prompt).toContain('caption หลักต้องสั้นตามกำหนดเช่นเดียวกับ captionOptions');
    }
  });
});

describe('praise and drawbacks in the prompts', () => {
  it('keeps the main drawback in every text and adds no praise the clip did not say', async () => {
    const { fetchImpl, pending } = run(englishSpeech, draft(english(120), 'en'));
    await pending;
    for (const call of [1, 2]) {
      const prompt = promptOf(fetchImpl, call);
      expect(prompt).toContain('ถ้าหลักฐานมีข้อเสียหรือข้อจำกัด ทุกข้อความต้องบอกข้อเสียหลักอย่างน้อยหนึ่งข้อ');
      expect(prompt).toContain('ห้ามเติมคำชม คำตัดสินคุณค่า หรือคำเชียร์ที่หลักฐานไม่ได้บอก');
      expect(prompt).toContain('บอกราคาเป็นตัวเลขตามหลักฐานโดยไม่ตัดสินว่าถูกหรือแพง');
    }
    const audit = promptOf(fetchImpl, 2);
    expect(audit).toContain('ลบคำชมหรือคำตัดสินคุณค่าที่หลักฐานไม่ได้บอก');
    expect(audit).toContain('ถ้าข้อความใดตัดข้อเสียหลักที่หลักฐานมี ให้เติมกลับแบบสั้น');
  });

  it('asks for the brand or model name seen in the clip as one hashtag', async () => {
    const { fetchImpl, pending } = run(englishSpeech, draft(english(120), 'en'));
    await pending;
    expect(promptOf(fetchImpl, 1)).toContain('ถ้าหลักฐานมีชื่อแบรนด์หรือชื่อรุ่น ให้มีแฮชแท็กชื่อนั้น 1 รายการ สะกดตามหลักฐาน');
  });
});

describe('reading text on the screen', () => {
  it('asks for exact spelling and for the language of the text the creator added', async () => {
    const { fetchImpl, pending } = run(englishSpeech, draft(english(120), 'en'));
    await pending;
    const evidenceBody = bodyOf(fetchImpl, 0);
    const system = evidenceBody.systemInstruction.parts[0]!.text;
    expect(system).toContain('คัดลอกตัวสะกดตามที่เห็นทีละตัวอักษร ห้ามแก้เป็นคำที่คุ้นกว่า');
    expect(system).toContain('คำที่อ่านไม่ชัดให้ข้าม ไม่เดา');
    expect(system).toContain('onScreenTextLanguage คือรหัสภาษาของข้อความที่ผู้สร้างคลิปใส่ไว้ให้คนดูอ่าน');
    expect(system).toContain('ไม่นับชื่อแบรนด์ ราคา ตัวเลข ข้อความบนสินค้า บรรจุภัณฑ์ ป้าย หรือหน้าจอแอปและเว็บ');
    expect(promptOf(fetchImpl, 0)).toContain('"onScreenTextLanguage": string');
  });
});

const japaneseSlides = ['京都の小さなカフェ', '抹茶ラテ 650円', '朝は静かで、窓際の席から庭が見えます', '席が少ないので、週末は少し待つかもしれません'];
const japaneseCaption = '京都の小さなカフェ。抹茶ラテは650円です。席が少ないので、週末は少し待つかもしれません。';
const thaiCafeCaption = 'คาเฟ่เล็ก ๆ ในเกียวโต มัทฉะลาเต้ 650 เยน ที่นั่งน้อย วันหยุดอาจต้องรอหน่อย';
const forcedLanguage = (code: string) => `ภาษาที่ต้องใช้ในข้อความทั้งหมดคือ ${code}`;

describe('caption language for a clip with on-screen text and no speech', () => {
  it('writes in the language of the text the creator added, whatever the app language', async () => {
    const { fetchImpl, pending } = run(textOnly(japaneseSlides, 'ja'), draft(japaneseCaption, 'ja', { hashtags: ['#京都カフェ'] }));
    const result = await pending;
    expect(result.caption).toBe(japaneseCaption);
    expect(result.hashtags).toEqual(['#京都カフェ']);
    expect(result.context).toMatchObject({ selectedCaptionLanguage: 'ja', detectedSpokenLanguage: 'und' });
    for (const call of [1, 2]) {
      expect(promptOf(fetchImpl, call)).toContain(forcedLanguage('ja'));
      expect(promptOf(fetchImpl, call)).toContain('ตามข้อความที่ผู้สร้างใส่บนคลิป เพราะคลิปไม่มีเสียงพูด');
    }
  });

  it('refuses an app-language caption for that clip instead of returning the wrong language', async () => {
    const { pending } = run(textOnly(japaneseSlides, 'ja'), draft(thaiCafeCaption, 'th'));
    await expect(pending).rejects.toMatchObject(groundingFailed);
  });

  it.each([
    { name: 'a price tag and a product name', visibleText: ['抹茶ラテ 650円'], language: 'ja' },
    { name: 'a few English heading words', visibleText: ['NEW ARRIVAL', 'SALE 50% OFF', 'FREE SHIPPING'], language: 'en' },
    { name: 'a language whose letters are not on screen', visibleText: ['เดรสลินิน ลด 20% ถึงวันอาทิตย์นี้ มี 3 สี ขาว ครีม เขียวมะกอก'], language: 'ja' },
    { name: 'no language from the evidence stage', visibleText: japaneseSlides, language: undefined },
    { name: 'an undetermined language', visibleText: japaneseSlides, language: 'und' }
  ])('leaves the choice to the writing stage for $name', async ({ visibleText, language }) => {
    const { fetchImpl, pending } = run(textOnly(visibleText, language), draft(thaiCafeCaption, 'th'));
    expect((await pending).caption).toBe(thaiCafeCaption);
    expect(promptOf(fetchImpl, 1)).not.toContain('ภาษาที่ต้องใช้ในข้อความทั้งหมดคือ');
    expect(promptOf(fetchImpl, 1)).toContain('เลือกภาษาโดยเรียงหลักฐาน');
  });

  it('keeps speech first when the clip has both speech and on-screen text in another language', async () => {
    const evidence = { ...speech('วันนี้พามาคาเฟ่เล็ก ๆ ที่เกียวโตค่ะ มัทฉะลาเต้แก้วละหกร้อยห้าสิบเยน', 'th', japaneseSlides), onScreenTextLanguage: 'ja' };
    const { fetchImpl, pending } = run(evidence, draft(thaiCafeCaption, 'th'));
    expect((await pending).caption).toBe(thaiCafeCaption);
    expect(promptOf(fetchImpl, 1)).toContain(forcedLanguage('th'));
    expect(promptOf(fetchImpl, 1)).toContain('ตามคำพูดจริง');
  });

  it('keeps the language the seller chose above the on-screen text', async () => {
    const { fetchImpl, pending } = run(textOnly(japaneseSlides, 'ja'), draft(thaiCafeCaption, 'th'), {
      request: { captionLanguage: 'th' }
    });
    expect((await pending).caption).toBe(thaiCafeCaption);
    expect(promptOf(fetchImpl, 1)).toContain(forcedLanguage('th'));
    expect(promptOf(fetchImpl, 1)).toContain('ตามที่ผู้ใช้เลือก');
  });

  it('ignores on-screen language for a clip sent as audio only', async () => {
    const fetchImpl = vi.fn(async (_url: string, _init: RequestInit) => reply({ noChange: true }));
    fetchImpl.mockResolvedValueOnce(reply({ ...speech('สวัสดีค่ะ วันนี้มารีวิวคาเฟ่', 'th'), visibleText: japaneseSlides, onScreenTextLanguage: 'ja' }))
      .mockResolvedValueOnce(reply(draft(thaiCafeCaption, 'th')));
    const provider = createGeminiRealClipCaptionProvider({ apiKey: 'test-key', model: 'test-model', fetchImpl });
    const result = await provider.generate({
      request: { videoS3Key: 'uploads/quality-owner/clip/clip.m4a', selectedFrameKeys: [], deleteAfterUse: false },
      mode: 'AUDIO_ONLY', audio: { data: new Uint8Array([1, 2, 3]), mimeType: 'audio/mp4' }
    });
    expect(result.caption).toBe(thaiCafeCaption);
    expect(promptOf(fetchImpl, 1)).toContain('"onScreenTextLanguage":"und"');
  });
});

// Re-test on Staging (2026-12-04): Tagalog text on a milk tea clip came back
// as English captions three times of three, where it was Tagalog before the
// on-screen rule. The evidence stage calls such text English, and the script
// check cannot tell two Latin-script languages apart.
describe('on-screen text the evidence stage calls English', () => {
  const tagalogSlides = ['Bagong milk tea shop sa Quezon City', 'Brown Sugar Milk Tea – ₱120', 'Malambot ang pearls, mabango ang tsaa',
    'Medyo matamis para sa akin', 'Next time, kalahating sugar na lang'];
  const tagalogCaption = 'Bagong milk tea shop sa Quezon City. Malambot ang pearls, pero medyo matamis para sa akin.';
  const englishSlides = ['Handmade soy candles', 'Lavender, cedar and citrus scents', 'Burn time 40 hours each'];
  const englishCaption = 'Handmade soy candles in lavender, cedar and citrus. Each one burns for 40 hours.';
  const openLanguage = 'ให้ใช้ภาษาของข้อความที่ผู้สร้างใส่บนคลิปกับข้อความทั้งหมด';
  const brandCaution = 'ไม่เลือกภาษาอังกฤษเพราะชื่อแบรนด์';
  const systemOf = (fetchImpl: Run['fetchImpl'], call: number) => bodyOf(fetchImpl, call).systemInstruction.parts[0]!.text!;

  it('lets the writing stage choose the language of that text, with English as the default', async () => {
    const { fetchImpl, pending } = run(textOnly(tagalogSlides, 'en'), draft(tagalogCaption, 'tl', { hashtags: ['#milktea'] }));
    const result = await pending;
    expect(result.caption).toBe(tagalogCaption);
    expect(result.hashtags).toEqual(['#milktea']);
    expect(result.context).toMatchObject({ selectedCaptionLanguage: 'tl' });
    for (const call of [1, 2]) {
      const prompt = promptOf(fetchImpl, call);
      // Naming English made Standard translate Tagalog text into English.
      expect(prompt).not.toContain('ภาษาที่ต้องใช้ในข้อความทั้งหมดคือ');
      expect(prompt).toContain(openLanguage);
      expect(prompt).toContain('ถ้าประโยคบนคลิปเป็นภาษาอื่นที่มีคำอังกฤษปน ให้ใช้ภาษานั้น ไม่ใช่ภาษาอังกฤษ');
      // With the app language as the default, Standard wrote English text in Thai.
      expect(prompt).toContain('→ คำแนะนำผู้ขาย → ภาษาอังกฤษ ');
      expect(prompt).not.toContain('อย่าให้ชื่อแบรนด์ภาษาอังกฤษเปลี่ยนภาษา');
      expect(systemOf(fetchImpl, call)).toContain('ใช้ภาษาอังกฤษเป็นค่าเริ่มต้น');
      expect(systemOf(fetchImpl, call)).not.toContain(brandCaution);
    }
  });

  it('still writes English for text that is English', async () => {
    const { pending } = run(textOnly(englishSlides, 'en'), draft(englishCaption, 'en'));
    const result = await pending;
    expect(result.caption).toBe(englishCaption);
    expect(result.context).toMatchObject({ selectedCaptionLanguage: 'en' });
  });

  it('refuses an app-language caption in another script for that clip', async () => {
    const thaiCandleCaption = 'เทียนหอมไขถั่วเหลืองทำมือ มีกลิ่นลาเวนเดอร์ ซีดาร์ และซิตรัส จุดได้ 40 ชั่วโมง';
    await expect(run(textOnly(englishSlides, 'en'), draft(thaiCandleCaption, 'th')).pending).rejects.toMatchObject(groundingFailed);
    await expect(run(textOnly(tagalogSlides, 'en'), draft(thaiCandleCaption, 'tl')).pending).rejects.toMatchObject(groundingFailed);
  });

  it('keeps fixing a language the evidence stage names other than English', async () => {
    const portugueseSlides = ['Brigadeiro de 3 ingredientes', 'Leite condensado, chocolate em pó e manteiga', 'Mexa em fogo baixo por 10 minutos'];
    const { fetchImpl, pending } = run(textOnly(portugueseSlides, 'pt'),
      draft('Brigadeiro de 3 ingredientes: leite condensado, chocolate em pó e manteiga.', 'pt'));
    await pending;
    expect(promptOf(fetchImpl, 1)).toContain(forcedLanguage('pt'));
    expect(promptOf(fetchImpl, 1)).not.toContain(openLanguage);
    // Every other clip keeps the app language as the default and the brand caution.
    for (const call of [1, 2]) {
      expect(promptOf(fetchImpl, call)).toContain('→ คำแนะนำผู้ขาย → ภาษาไทย ');
      expect(promptOf(fetchImpl, call)).toContain('อย่าให้ชื่อแบรนด์ภาษาอังกฤษเปลี่ยนภาษา');
      expect(systemOf(fetchImpl, call)).toContain('ใช้ภาษาไทยเป็นค่าเริ่มต้น');
      expect(systemOf(fetchImpl, call)).toContain(brandCaution);
    }
  });

  it('asks the evidence stage for the sentence language when English words are mixed in', async () => {
    const { fetchImpl, pending } = run(textOnly(tagalogSlides, 'tl'), draft(tagalogCaption, 'tl'));
    await pending;
    expect(bodyOf(fetchImpl, 0).systemInstruction.parts[0]!.text)
      .toContain('ประโยคภาษาอื่นที่มีคำอังกฤษปนให้ใช้รหัสของภาษานั้น ไม่ใช่ "en"');
    // The catalog code for Tagalog is "fil".
    expect(promptOf(fetchImpl, 1)).toContain(forcedLanguage('fil'));
  });
});

// Same re-test: one Standard caption of four for a text-only clip ended with
// "ข้อความสีเข้มบนพื้นหลังอ่อน" (dark text on a light background).
describe('how the clip looks is not caption content', () => {
  it('tells the writing and audit stages not to describe the look of the clip', async () => {
    const { fetchImpl, pending } = run(englishSpeech, draft(english(120), 'en'));
    await pending;
    for (const call of [1, 2]) {
      expect(promptOf(fetchImpl, call)).toContain('ห้ามบรรยายหน้าตาของคลิปเอง เช่น สีตัวอักษร สีพื้นหลัง แบบอักษร หรือการจัดวางข้อความ');
    }
  });
});

describe('script check for every language in automatic mode', () => {
  const japaneseSpeech = speech('京都の小さなカフェに来ました。抹茶ラテは六百五十円です。朝は静かで、窓際の席から庭が見えます。', 'ja');
  const vietnameseSpeech = speech('Hôm nay mình thử áo sơ mi linen này nha. Vải mát, mặc rất thoải mái, có bốn size từ S đến XL.', 'vi');
  const arabicSpeech = speech('هذا عطر عود جديد بحجم خمسين مل وسعره مئة وعشرون درهما والرائحة تدوم حوالي ست ساعات', 'ar');
  const thaiShirtCaption = 'เสื้อเชิ้ตลินินตัวนี้ผ้าเย็น ใส่สบาย มี 4 ไซซ์';

  it.each([
    { name: 'Japanese speech, Thai caption labelled ja', evidence: japaneseSpeech, answer: draft(thaiCafeCaption, 'ja') },
    { name: 'Vietnamese speech, Thai caption labelled vi', evidence: vietnameseSpeech, answer: draft(thaiShirtCaption, 'vi') },
    { name: 'Vietnamese speech, Thai caption with a Latin brand labelled vi', evidence: vietnameseSpeech,
      answer: draft(`${thaiShirtCaption} จากแบรนด์ LinenLab`, 'vi') },
    { name: 'Arabic speech, English caption labelled ar', evidence: arabicSpeech,
      answer: draft('New oud perfume, 50 ml for 120 dirhams. Lasts about 6 hours.', 'ar') },
    { name: 'Thai speech, mostly Japanese caption labelled th',
      evidence: speech('วันนี้พามาคาเฟ่เล็ก ๆ ที่เกียวโตค่ะ มัทฉะลาเต้แก้วละหกร้อยห้าสิบเยน', 'th'),
      answer: draft(`คาเฟ่ ${japaneseCaption}`, 'th') }
  ])('refuses $name', async ({ evidence, answer }) => {
    await expect(run(evidence, answer).pending).rejects.toMatchObject(groundingFailed);
  });

  it.each([
    { name: 'a Japanese caption with a Latin brand', evidence: japaneseSpeech,
      answer: draft('京都の小さなカフェ。抹茶ラテは650円。KyotoCafeで朝の静かな時間を。', 'ja') },
    { name: 'a Vietnamese caption', evidence: vietnameseSpeech,
      answer: draft('Áo sơ mi linen vải mát, mặc rất thoải mái, có bốn size từ S đến XL.', 'vi') },
    { name: 'an Arabic caption with a number', evidence: arabicSpeech,
      answer: draft('عطر عود جديد بحجم 50 مل، والرائحة تدوم حوالي ست ساعات.', 'ar') },
    { name: 'a Thai caption naming Latin-letter products',
      evidence: speech('วันนี้เทียบ iPhone 16 Pro Max กับ Samsung Galaxy S25 Ultra ค่ะ กล้องต่างกันพอสมควร', 'th'),
      answer: draft('เทียบ iPhone 16 Pro Max กับ Samsung Galaxy S25 Ultra กล้องต่างกันพอสมควร', 'th') },
    { name: 'an English caption that quotes a Thai place name',
      evidence: speech('Today we are at Amphawa floating market, the sign says ตลาดน้ำอัมพวา and the boat noodles are great.', 'en'),
      answer: draft('A morning at Amphawa floating market (ตลาดน้ำอัมพวา) with a bowl of boat noodles.', 'en') }
  ])('accepts $name', async ({ evidence, answer }) => {
    expect((await run(evidence, answer).pending).caption).toBe(answer.caption);
  });
});

describe('hashtags and keywords', () => {
  const thaiSunscreen = speech('กันแดดตัวนี้ใช้มาสองอาทิตย์แล้วค่ะ เนื้อบางเบา ซึมไว ไม่ทิ้งคราบขาว แต่กลิ่นแรงไปนิดหนึ่ง', 'th');
  const thaiSunscreenCaption = 'กันแดดตัวนี้ใช้มาสองอาทิตย์ เนื้อบางเบา ซึมไว แต่กลิ่นแรงไปนิด';

  it('drops a hashtag that mixes in letters of another script', async () => {
    const { pending } = run(thaiSunscreen, draft(thaiSunscreenCaption, 'th', {
      hashtags: ['#กันแดด', '#สกิน케어', '#SPF50', '#รีวิวกันแดด'], seoKeywords: ['กันแดด', '스킨케어 รีวิว']
    }));
    const result = await pending;
    expect(result.hashtags).toEqual(['#กันแดด', '#SPF50', '#รีวิวกันแดด']);
    expect(result.seoKeywords).toEqual(['กันแดด']);
  });

  it('drops it from per-channel hashtags too', async () => {
    const { pending } = run(thaiSunscreen, draft(thaiSunscreenCaption, 'th', {
      platformCaptions: { TIKTOK: { caption: thaiSunscreenCaption, hashtags: ['#กันแดด', '#สกิน케어'] } }
    }), { request: { platforms: ['TIKTOK'] } });
    expect((await pending).platformCaptions?.TIKTOK?.hashtags).toEqual(['#กันแดด']);
  });

  it('keeps a name in another script when the clip shows exactly that text', async () => {
    const evidence = speech(thaiSunscreen.transcript, 'th', ['쿠션', 'SPF50 PA++++']);
    const { pending } = run(evidence, draft(thaiSunscreenCaption, 'th', { hashtags: ['#กันแดด', '#쿠션'] }));
    expect((await pending).hashtags).toEqual(['#กันแดด', '#쿠션']);
  });

  it('drops a mixed-script hashtag when the writing stage chose the language itself', async () => {
    const { pending } = run(textOnly(['抹茶ラテ 650円']), draft(thaiCafeCaption, 'th', { hashtags: ['#คาเฟ่เกียวโต', '#มัทฉะ라떼'] }));
    expect((await pending).hashtags).toEqual(['#คาเฟ่เกียวโต']);
  });

  const headphones = speech(
    'วันนี้แกะกล่องหูฟังค่ะ ตัดเสียงรบกวนได้ดีมาก แบตใช้ได้สามสิบชั่วโมงตามที่กล่องบอก แต่เคสค่อนข้างใหญ่',
    'th', ['NovaSound Pro', 'Active Noise Cancelling', '30h battery']
  );
  const headphonesCaption = 'แกะกล่องหูฟัง ตัดเสียงรบกวนได้ดีมาก แบต 30 ชั่วโมงตามที่กล่องบอก แต่เคสค่อนข้างใหญ่';

  // "#unboxing" is not in the clip, so it still goes. A short Latin tag such as
  // "#ANC" stays in automatic mode and goes when the seller chose Thai, as before.
  it.each([
    { name: 'automatic language', request: {}, kept: ['#NovaSoundPro', '#หูฟัง', '#ANC'] },
    { name: 'a chosen language', request: { captionLanguage: 'th' as const }, kept: ['#NovaSoundPro', '#หูฟัง'] }
  ])('keeps a brand hashtag written without the spaces the clip shows ($name)', async ({ request, kept }) => {
    const { pending } = run(headphones, draft(headphonesCaption, 'th', {
      hashtags: ['#NovaSoundPro', '#หูฟัง', '#unboxing', '#ANC']
    }), { request });
    expect((await pending).hashtags).toEqual(kept);
  });

  it('still drops a made-up Latin hashtag that only looks like words from the clip', async () => {
    const { pending } = run(headphones, draft(headphonesCaption, 'th', { hashtags: ['#NovaSoundMax', '#หูฟัง'] }));
    expect((await pending).hashtags).toEqual(['#หูฟัง']);
  });
});

// Search wording (owner request 2026-12-04, from the same 32 live captions):
// Standard wrote hashtags nobody searches for ("#ของถูกและไม่ดี"), a channel
// caption came back with one or two hashtags, and the two tiers spelled the
// same product word differently.
describe('search wording in the prompts', () => {
  it('asks for three to five hashtags that are real search terms, never a sentence', async () => {
    const { fetchImpl, pending } = run(englishSpeech, draft(english(120), 'en'));
    await pending;
    for (const call of [1, 2]) {
      const prompt = promptOf(fetchImpl, call);
      expect(prompt).toContain('เมื่อหลักฐานพอ ให้มี hashtags 3–5 รายการ แต่ละรายการเป็นคำที่คนใช้ค้นหาจริง');
      expect(prompt).toContain('เลือกคำที่เจาะจงกับคลิปก่อนคำกว้าง');
      expect(prompt).toContain('ห้ามแฮชแท็กที่เป็นประโยค คำบรรยาย ความเห็น หรือวลีที่แต่งขึ้นเอง');
    }
  });

  it('asks for the main search word in the first sentence of every text', async () => {
    const { fetchImpl, pending } = run(englishSpeech, draft(english(120), 'en'));
    await pending;
    for (const call of [1, 2]) {
      expect(promptOf(fetchImpl, call)).toContain(
        'ประโยคแรกของ caption, captionOptions ทุกข้อ และทุก platformCaptions ต้องมีคำหลักที่คนใช้ค้นหาเรื่องนี้'
      );
    }
  });

  it('asks for the common spelling of a product word, the same in every field, and the clip spelling for names', async () => {
    const { fetchImpl, pending } = run(englishSpeech, draft(english(120), 'en'));
    await pending;
    for (const call of [1, 2]) {
      const prompt = promptOf(fetchImpl, call);
      expect(prompt).toContain('คำทับศัพท์และชื่อประเภทสินค้าให้สะกดแบบที่คนใช้ค้นหาทั่วไปในภาษานั้น');
      expect(prompt).toContain('สะกดแบบเดียวกันทั้ง caption, captionOptions, hashtags และ seoKeywords');
      expect(prompt).toContain('ส่วนชื่อแบรนด์ ชื่อรุ่น และข้อความที่อ่านได้จากคลิปให้สะกดตามหลักฐาน');
    }
  });

  it('asks every channel for three to five hashtags only when channel captions are requested', async () => {
    const perChannel = 'hashtags ของแต่ละช่องให้มี 3–5 รายการตามกฎแฮชแท็กเดียวกับ hashtags หลัก';
    const shared = run(englishSpeech, draft(english(120), 'en'));
    await shared.pending;
    expect(promptOf(shared.fetchImpl, 1)).not.toContain(perChannel);
    const channels = run(englishSpeech, draft(english(120), 'en', {
      platformCaptions: { TIKTOK: { caption: english(100), hashtags: ['#earbuds'] } }
    }), { request: { platforms: ['TIKTOK'] } });
    await channels.pending;
    expect(promptOf(channels.fetchImpl, 1)).toContain(perChannel);
  });
});

describe('channel hashtags topped up from the shared list', () => {
  const shared = ['#AirBeatMini', '#WirelessEarbuds', '#Unboxing', '#Earbuds'];
  const channelRun = (platformCaptions: Record<string, { caption: string; hashtags: string[] }>, hashtags = shared) =>
    run(englishSpeech, draft(english(120), 'en', { hashtags, platformCaptions }), {
      request: { platforms: Object.keys(platformCaptions) as NonNullable<RealClipCaptionGenerateInput['request']['platforms']> }
    }).pending;

  it('fills a channel that has fewer than three, its own hashtags first and none twice', async () => {
    const result = await channelRun({
      TIKTOK: { caption: english(100), hashtags: ['#airbeatmini', '#Tech'] },
      YOUTUBE_SHORTS: { caption: english(110), hashtags: [] }
    });
    expect(result.platformCaptions?.TIKTOK?.hashtags).toEqual(['#airbeatmini', '#Tech', '#WirelessEarbuds']);
    expect(result.platformCaptions?.YOUTUBE_SHORTS?.hashtags).toEqual(['#AirBeatMini', '#WirelessEarbuds', '#Unboxing']);
  });

  it('leaves a channel that already has three or more as the AI wrote it', async () => {
    const own = ['#Earbuds', '#TechReview', '#BudgetAudio', '#Unboxing'];
    const result = await channelRun({ INSTAGRAM_REELS: { caption: english(100), hashtags: own } });
    expect(result.platformCaptions?.INSTAGRAM_REELS?.hashtags).toEqual(own);
  });

  it('keeps the single topic tag on Threads', async () => {
    const result = await channelRun({
      TIKTOK: { caption: english(100), hashtags: ['#AirBeatMini'] },
      THREADS: { caption: english(100), hashtags: ['#AirBeatMini'] }
    });
    expect(result.platformCaptions?.THREADS?.hashtags).toEqual(['#AirBeatMini']);
    expect(result.platformCaptions?.TIKTOK?.hashtags).toEqual(['#AirBeatMini', '#WirelessEarbuds', '#Unboxing']);
  });

  it('never invents a hashtag when the shared list is short', async () => {
    const result = await channelRun({ TIKTOK: { caption: english(100), hashtags: ['#Tech'] } }, ['#AirBeatMini']);
    expect(result.platformCaptions?.TIKTOK?.hashtags).toEqual(['#Tech', '#AirBeatMini']);
  });

  it('does not bring back a hashtag the script check dropped', async () => {
    const sunscreen = speech('กันแดดตัวนี้ใช้มาสองอาทิตย์แล้วค่ะ เนื้อบางเบา ซึมไว แต่กลิ่นแรงไปนิดหนึ่ง', 'th');
    const sunscreenCaption = 'กันแดดตัวนี้ใช้มาสองอาทิตย์ เนื้อบางเบา ซึมไว แต่กลิ่นแรงไปนิด';
    const { pending } = run(sunscreen, draft(sunscreenCaption, 'th', {
      hashtags: ['#กันแดด', '#สกิน케어', '#รีวิวกันแดด'],
      platformCaptions: { TIKTOK: { caption: sunscreenCaption, hashtags: ['#กันแดด'] } }
    }), { request: { platforms: ['TIKTOK'] } });
    expect((await pending).platformCaptions?.TIKTOK?.hashtags).toEqual(['#กันแดด', '#รีวิวกันแดด']);
  });
});
