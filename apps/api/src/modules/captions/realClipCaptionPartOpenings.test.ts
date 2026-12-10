import { Buffer } from 'node:buffer';

import { describe, expect, it, vi } from 'vitest';

import type { RealClipCaptionPart } from './captionService.js';
import {
  CaptionInsufficientEvidenceError,
  createGeminiRealClipCaptionProvider,
  encodeEvidenceRequestBody,
  type RealClipCaptionGenerateInput,
  type RealClipCaptionTraceEvent,
  type RealClipMediaPart
} from './realClipCaptionProvider.js';

// A long clip split into three parts; the AI sees the whole clip and is told
// each part's time range (owner request 2026-12-10).
const parts: RealClipCaptionPart[] = [
  { id: 'p1', startSeconds: 0, endSeconds: 65.2 },
  { id: 'p2', startSeconds: 65.2, endSeconds: 130.4 },
  { id: 'p3', startSeconds: 130.4, endSeconds: 190 }
];
const partNotes = {
  p1: ['ทีมรวมพลังเริ่มบุกเก้าหาง'],
  p2: ['ทีมโจมตีบอสพร้อมกันทุกคน'],
  p3: ['บอสล้มลง แต่หมอตายก่อน']
};
const evidence = {
  transcript: 'วันนี้พาบุกเก้าหาง ทีมรวมพลังโจมตีพร้อมกัน แล้วบอสก็ล้ม แต่หมอตายก่อน',
  detectedSpokenLanguage: 'th', visibleText: [], visualObservations: [], enoughEvidence: true,
  partNotes
};
const openings = {
  p1: 'เริ่มบุกเก้าหาง ทีมรวมพลังกัน',
  p2: 'ทีมโจมตีบอสพร้อมกันทุกคน',
  p3: 'บอสล้มแล้ว แต่หมอไปก่อน'
};
const draft = {
  caption: 'บุกเก้าหางกับทีม รวมพลังจนบอสล้ม แต่หมอตายก่อน',
  captionOptions: ['ทีมรวมพลังบุกเก้าหางจนบอสล้ม แต่หมอตายก่อน'],
  hashtags: ['#เก้าหาง'], seoKeywords: ['เก้าหาง'], detectedSpokenLanguage: 'th',
  captionLanguage: 'th', targetMarket: 'Thailand', partOpenings: openings
};
const legacyAudioEvidenceInstruction =
  'สื่อนี้มีเฉพาะเสียง ไม่มีภาพ ห้ามอ้างภาพ หน้าจอ เมนู สี หรือสิ่งที่มองเห็น ให้ visibleText และ visualObservations เป็น [] ' +
  'และ onScreenTextLanguage เป็น "und" ถ้าไม่มีเสียงพูดที่เข้าใจและไม่มีภาพหรือข้อความที่ใช้ได้ ให้ enoughEvidence เป็น false ' +
  'ตอบ JSON: {"transcript": string, "detectedSpokenLanguage": string, "visibleText": string[], "visualObservations": string[], ' +
  '"onScreenTextLanguage": string (ISO code like "th", or "und"), "enoughEvidence": boolean}';

const jsonResponse = (payload: unknown) => ({
  ok: true,
  json: async () => ({ candidates: [{ content: { parts: [{ text: JSON.stringify(payload) }] } }] })
});
const input = (
  overrides: Partial<RealClipCaptionGenerateInput['request']> = {},
  extra: Partial<RealClipCaptionGenerateInput> = {}
): RealClipCaptionGenerateInput => ({
  request: {
    videoS3Key: 'uploads/part-owner/clip/audio.m4a', mediaKind: 'audio', selectedFrameKeys: [],
    deleteAfterUse: false, ...overrides
  },
  mode: 'AUDIO_WITH_FRAMES', audio: { data: new Uint8Array([1, 2, 3]), mimeType: 'audio/mp4' },
  ...extra
});
const fakeGemini = (writing: unknown, audit: unknown = { noChange: true }, clipEvidence: unknown = evidence) => {
  const fetchImpl = vi.fn(async (_url: string, _init: RequestInit) => jsonResponse(audit));
  fetchImpl.mockResolvedValueOnce(jsonResponse(clipEvidence)).mockResolvedValueOnce(jsonResponse(writing));
  return fetchImpl;
};
const run = async ({
  writing = draft as unknown,
  audit = { noChange: true } as unknown,
  clipEvidence = evidence as unknown,
  request = { parts } as Partial<RealClipCaptionGenerateInput['request']>,
  extra = {} as Partial<RealClipCaptionGenerateInput>
} = {}) => {
  const fetchImpl = fakeGemini(writing, audit, clipEvidence);
  const provider = createGeminiRealClipCaptionProvider({ apiKey: 'test-key', model: 'test-model', fetchImpl });
  return { fetchImpl, result: await provider.generate(input(request, extra)) };
};
type GeminiBody = {
  systemInstruction: { parts: Array<{ text: string }> };
  contents: Array<{ parts: Array<{ text?: string; inlineData?: { mimeType: string; data: string } }> }>;
};
const bodyAt = (fetchImpl: ReturnType<typeof fakeGemini>, call: number): GeminiBody => {
  const body = fetchImpl.mock.calls[call]![1].body;
  return JSON.parse(typeof body === 'string' ? body : Buffer.from(body as Uint8Array).toString('utf8')) as GeminiBody;
};
const promptAt = (fetchImpl: ReturnType<typeof fakeGemini>, call: number) =>
  bodyAt(fetchImpl, call).contents[0]!.parts.at(-1)!.text!;

describe('part openings: requests without parts stay as before', () => {
  it('keeps the evidence, writing and audit prompts free of part fields', async () => {
    const { fetchImpl, result } = await run({ request: {}, writing: { ...draft, partOpenings: undefined } });
    expect(promptAt(fetchImpl, 0)).toBe(legacyAudioEvidenceInstruction);
    expect(bodyAt(fetchImpl, 0).contents[0]!.parts).toHaveLength(2);
    for (const call of [1, 2]) {
      const prompt = promptAt(fetchImpl, call);
      expect(prompt).not.toContain('partOpenings');
      expect(prompt).not.toContain('partNotes');
      expect(prompt).not.toContain('ตอนตามช่วงเวลา');
    }
    expect(promptAt(fetchImpl, 1)).toContain('"captionLanguage": string, "targetMarket": string}\n');
    expect(result).not.toHaveProperty('partOpenings');
  });

  it('ignores partNotes and partOpenings the model sends anyway', async () => {
    const { fetchImpl, result } = await run({ request: {} });
    expect(promptAt(fetchImpl, 1)).not.toContain('partNotes');
    expect(result).not.toHaveProperty('partOpenings');
  });

  it('does not label frames when no frame seconds are given', async () => {
    const frames: RealClipMediaPart[] = [{ data: new Uint8Array([9]), mimeType: 'image/jpeg' }];
    const { fetchImpl } = await run({ request: { parts }, extra: { frames } });
    const evidenceParts = bodyAt(fetchImpl, 0).contents[0]!.parts;
    expect(evidenceParts).toHaveLength(3);
    expect(evidenceParts[1]).toHaveProperty('inlineData');
    expect(promptAt(fetchImpl, 0)).not.toContain('นาทีในคลิป');
  });
});

describe('part openings: evidence stage', () => {
  it('asks for partNotes per part with each part time range', async () => {
    const { fetchImpl } = await run();
    const prompt = promptAt(fetchImpl, 0);
    expect(prompt.startsWith(legacyAudioEvidenceInstruction.slice(0, -1))).toBe(true);
    expect(prompt).toContain('"enoughEvidence": boolean, "partNotes": {"p1": string[0..3], "p2": string[0..3], "p3": string[0..3]}}');
    expect(prompt).toContain('p1 = 0:00–1:06, p2 = 1:05–2:11, p3 = 2:10–3:10');
    expect(prompt).toContain('ไม่เกิน 3 ข้อ');
    expect(prompt).toContain('ให้เป็น []');
  });

  it('labels each still frame with its minute in the clip before its media part', async () => {
    const frames: RealClipMediaPart[] = [
      { data: new Uint8Array([9]), mimeType: 'image/jpeg' },
      { data: new Uint8Array([8]), mimeType: 'image/jpeg' }
    ];
    const { fetchImpl } = await run({ extra: { frames, frameSeconds: [1, 65.9] } });
    const evidenceParts = bodyAt(fetchImpl, 0).contents[0]!.parts;
    expect(evidenceParts).toHaveLength(6);
    expect(evidenceParts[0]!.inlineData).toEqual({ mimeType: 'audio/mp4', data: Buffer.from([1, 2, 3]).toString('base64') });
    expect(evidenceParts[1]).toEqual({ text: 'ภาพที่ 1 (นาที 0:01)' });
    expect(evidenceParts[2]!.inlineData).toEqual({ mimeType: 'image/jpeg', data: Buffer.from([9]).toString('base64') });
    expect(evidenceParts[3]).toEqual({ text: 'ภาพที่ 2 (นาที 1:05)' });
    expect(evidenceParts[4]!.inlineData).toEqual({ mimeType: 'image/jpeg', data: Buffer.from([8]).toString('base64') });
    expect(evidenceParts[5]!.text).toContain('นาทีในคลิป');
  });

  it('leaves frames unlabeled when the frame seconds do not match the frames', () => {
    const frames: RealClipMediaPart[] = [{ data: new Uint8Array([9]), mimeType: 'image/jpeg' }];
    const body = JSON.parse(encodeEvidenceRequestBody(input({ parts }, { frames, frameSeconds: [1, 2] })).toString('utf8')) as GeminiBody;
    expect(body.contents[0]!.parts).toHaveLength(3);
    expect(body.contents[0]!.parts.at(-1)!.text).not.toContain('นาทีในคลิป');
  });

  it('reads partNotes defensively and passes them to the writing stage', async () => {
    const { fetchImpl } = await run({
      clipEvidence: { ...evidence, partNotes: { p1: ['  เริ่มบุก  ', 5, 'ทีมรวมพลัง', 'บอสโผล่', 'เกินสาม'], p2: 'ไม่ใช่รายการ', p9: ['ไม่รู้จัก'] } }
    });
    const writingPrompt = promptAt(fetchImpl, 1);
    expect(writingPrompt).toContain('"partNotes":{"p1":["เริ่มบุก","ทีมรวมพลัง","บอสโผล่"],"p2":[],"p3":[]}');
    expect(writingPrompt).not.toContain('ไม่รู้จัก');
    expect(writingPrompt).not.toContain('เกินสาม');
  });

  it('does not count partNotes as enough evidence', async () => {
    await expect(run({
      clipEvidence: { transcript: '', detectedSpokenLanguage: 'und', visibleText: [], visualObservations: [],
        enoughEvidence: true, partNotes }
    })).rejects.toBeInstanceOf(CaptionInsufficientEvidenceError);
  });
});

describe('part openings: writing and audit prompts', () => {
  it('asks the writing stage for one grounded opening per part', async () => {
    const { fetchImpl } = await run({
      request: { parts, writingStyle: { tone: 'auto', length: 'auto', emoji: 'none', examples: [] } }
    });
    const prompt = promptAt(fetchImpl, 1);
    expect(prompt).toContain('"targetMarket": string, "partOpenings": object}');
    expect(prompt).toContain('เพิ่ม partOpenings เป็น object โดยใช้เฉพาะ keys: p1, p2, p3.');
    expect(prompt).toContain('p1 = 0:00–1:06, p2 = 1:05–2:11, p3 = 2:10–3:10');
    expect(prompt).toContain('ห้ามเกิน 80 ตัวอักษร');
    expect(prompt).toContain('partNotes ของตอนนั้น');
    expect(prompt).toContain('ไม่ใส่เลขตอน');
    expect(prompt).toContain('ประโยคเปิดไม่ใส่อีโมจิ');
  });

  it('lets the audit see the openings and check them against each part notes', async () => {
    const { fetchImpl } = await run();
    const prompt = promptAt(fetchImpl, 2);
    expect(prompt).toContain(`"partOpenings":${JSON.stringify(openings)}`);
    expect(prompt).toContain('ตรวจ partOpenings ทุกตอนกับ partNotes ของตอนนั้น');
    expect(prompt).toContain('partOpenings ใส่เฉพาะตอนที่แก้');
  });

  it('tells the audit which openings are past the length limit', async () => {
    const { fetchImpl } = await run({ writing: { ...draft, partOpenings: { ...openings, p2: 'ก'.repeat(90) } } });
    expect(promptAt(fetchImpl, 2)).toContain('partOpenings.p2 (90 ตัวอักษร)');
  });
});

describe('part openings: result checks', () => {
  it('returns a grounded opening for every part', async () => {
    const { result } = await run();
    expect(result.partOpenings).toEqual(openings);
    expect(result.caption).toBe(draft.caption);
  });

  it.each([
    ['over 80 characters', 'ก'.repeat(81)],
    ['a hashtag', 'ทีมโจมตีบอส #เก้าหาง'],
    ['an angle bracket', 'ทีม <บุก> บอส'],
    ['the wrong script', 'The whole team attacks the boss together'],
    ['an unclear part number', 'ตอน 2 ทีมโจมตีบอส'],
    ['a bare fraction', '2/3 ทีมโจมตีบอส'],
    ['only a part number', '(ตอน 2/3)'],
    ['empty text', '   '],
    ['a non-string value', 5]
  ])('drops an opening with %s and keeps the others', async (_name, value) => {
    const { result } = await run({ writing: { ...draft, partOpenings: { ...openings, p2: value } } });
    expect(result.partOpenings).toEqual({ p1: openings.p1, p3: openings.p3 });
    expect(result.caption).toBe(draft.caption);
  });

  it('keeps an opening of exactly 80 characters', async () => {
    const { result } = await run({ writing: { ...draft, partOpenings: { ...openings, p2: 'ก'.repeat(80) } } });
    expect(result.partOpenings?.p2).toBe('ก'.repeat(80));
  });

  it.each([
    ['(ตอน 1/3) เริ่มบุกเก้าหาง', 'เริ่มบุกเก้าหาง'],
    ['ตอน 1/3 เริ่มบุกเก้าหาง', 'เริ่มบุกเก้าหาง'],
    ['ตอนที่ 1: เริ่มบุกเก้าหาง', 'เริ่มบุกเก้าหาง'],
    ['ตอน 1 - เริ่มบุกเก้าหาง', 'เริ่มบุกเก้าหาง'],
    ['(1/3) เริ่มบุกเก้าหาง', 'เริ่มบุกเก้าหาง'],
    ['[Part 1] เริ่มบุกเก้าหาง', 'เริ่มบุกเก้าหาง'],
    ['1. เริ่มบุกเก้าหาง', 'เริ่มบุกเก้าหาง'],
    ['ตอนนี้ทีมเริ่มบุกเก้าหาง', 'ตอนนี้ทีมเริ่มบุกเก้าหาง']
  ])('strips a clean part number from %s', async (value, expected) => {
    const { result } = await run({ writing: { ...draft, partOpenings: { ...openings, p1: value } } });
    expect(result.partOpenings?.p1).toBe(expected);
  });

  it('collapses whitespace inside an opening', async () => {
    const { result } = await run({ writing: { ...draft, partOpenings: { ...openings, p1: '  เริ่มบุก\n  เก้าหาง  ' } } });
    expect(result.partOpenings?.p1).toBe('เริ่มบุก เก้าหาง');
  });

  it('keeps the first of two identical openings', async () => {
    const { result } = await run({ writing: { ...draft, partOpenings: { ...openings, p3: ` ${openings.p1} ` } } });
    expect(result.partOpenings).toEqual({ p1: openings.p1, p2: openings.p2 });
  });

  it('drops unknown part ids', async () => {
    const { result } = await run({ writing: { ...draft, partOpenings: { ...openings, p9: 'ตอนเกิน' } } });
    expect(result.partOpenings).toEqual(openings);
  });

  it('drops an opening for a part whose notes are empty', async () => {
    const { result } = await run({ clipEvidence: { ...evidence, partNotes: { ...partNotes, p3: [] } } });
    expect(result.partOpenings).toEqual({ p1: openings.p1, p2: openings.p2 });
  });

  it('strips emoji when the seller chose no emoji, and drops an opening left empty', async () => {
    const { result } = await run({
      request: { parts, writingStyle: { tone: 'auto', length: 'auto', emoji: 'none', examples: [] } },
      writing: { ...draft, partOpenings: { p1: `${openings.p1} 🔥`, p2: '🔥🔥', p3: openings.p3 } }
    });
    expect(result.partOpenings).toEqual({ p1: openings.p1, p3: openings.p3 });
  });

  it('keeps emoji when the seller allows them', async () => {
    const { result } = await run({
      request: { parts, writingStyle: { tone: 'auto', length: 'auto', emoji: 'light', examples: [] } },
      writing: { ...draft, partOpenings: { ...openings, p1: `${openings.p1} 🔥` } }
    });
    expect(result.partOpenings?.p1).toBe(`${openings.p1} 🔥`);
  });

  it('drops openings in another script than the language the seller chose', async () => {
    const english = {
      ...draft, caption: 'The team raids the nine-tailed boss until it falls, but the healer dies first.',
      captionOptions: ['The team raids the nine-tailed boss and wins, but the healer dies first.'],
      hashtags: ['#raid'], seoKeywords: ['raid'], captionLanguage: 'en', targetMarket: 'Global',
      partOpenings: { p1: 'The raid on the nine-tailed boss begins', p2: openings.p2, p3: 'The boss falls, but the healer goes first' }
    };
    const { result } = await run({ request: { parts, captionLanguage: 'en' }, writing: english });
    expect(result.partOpenings).toEqual({ p1: english.partOpenings.p1, p3: english.partOpenings.p3 });
  });

  it.each([['a string', 'เปิดตอน'], ['an array', ['เปิดตอน']], ['null', null], ['missing', undefined]])(
    'answers no openings without failing the caption when partOpenings is %s', async (_name, value) => {
      const { result } = await run({ writing: { ...draft, partOpenings: value } });
      expect(result.partOpenings).toEqual({});
      expect(result.caption).toBe(draft.caption);
    }
  );
});

describe('part openings: audit corrections', () => {
  it('merges corrected openings per part and keeps the others', async () => {
    const { result } = await run({
      audit: { corrections: { partOpenings: { p2: 'ทีมรวมพลังโจมตีบอส', p9: 'ไม่รู้จัก' } } }
    });
    expect(result.partOpenings).toEqual({ ...openings, p2: 'ทีมรวมพลังโจมตีบอส' });
  });

  it('removes an opening the audit corrects to an empty string', async () => {
    const { result } = await run({ audit: { corrections: { partOpenings: { p3: '' } } } });
    expect(result.partOpenings).toEqual({ p1: openings.p1, p2: openings.p2 });
  });

  it('never lets the audit add an opening the draft did not have', async () => {
    const { result } = await run({
      writing: { ...draft, partOpenings: { p1: openings.p1, p2: openings.p2 } },
      audit: { corrections: { partOpenings: { p3: openings.p3 } } }
    });
    expect(result.partOpenings).toEqual({ p1: openings.p1, p2: openings.p2 });
  });

  it('keeps the draft openings when the correction is not an object', async () => {
    const { result } = await run({ audit: { corrections: { partOpenings: 'แก้ทั้งหมด', caption: draft.captionOptions[0] } } });
    expect(result.partOpenings).toEqual(openings);
    expect(result.caption).toBe(draft.captionOptions[0]);
  });

  it('keeps the draft openings when the audit corrects other fields only', async () => {
    const { result } = await run({ audit: { corrections: { hashtags: ['#เก้าหาง', '#บุกบอส'] } } });
    expect(result.partOpenings).toEqual(openings);
  });

  it('answers no openings when a whole-caption audit leaves them out', async () => {
    const { partOpenings: _omitted, ...withoutOpenings } = draft;
    const { result } = await run({ audit: withoutOpenings });
    expect(result.partOpenings).toEqual({});
    expect(result.caption).toBe(draft.caption);
  });

  it('drops an opening the audit lengthens past the limit', async () => {
    const { result } = await run({ audit: { corrections: { partOpenings: { p1: 'ก'.repeat(85) } } } });
    expect(result.partOpenings).toEqual({ p2: openings.p2, p3: openings.p3 });
  });
});

// A clip split differently per channel: TikTok in three parts (t1–t3) and
// Instagram in two (i1, i2), so parts of different channels overlap
// (Staging run 2026-12-11: both Instagram parts lost their lines as repeats).
const channelParts: RealClipCaptionPart[] = [
  { id: 'p1', startSeconds: 0, endSeconds: 500 },
  { id: 'p2', startSeconds: 0, endSeconds: 750 },
  { id: 'p3', startSeconds: 500, endSeconds: 1000 },
  { id: 'p4', startSeconds: 750, endSeconds: 1500 },
  { id: 'p5', startSeconds: 1000, endSeconds: 1500 }
];
const channelNotes = {
  p1: ['ตอกไข่ใส่แป้งในชาม'],
  p2: ['ตอกไข่ใส่แป้งในชาม', 'เริ่มนวดแป้ง'],
  p3: ['นวดแป้งสิบนาที'],
  p4: ['นวดแป้งต่อ', 'อบขนมปังจนเหลือง'],
  p5: ['อบขนมปังจนเหลือง']
};
const channelEvidence = { ...evidence, partNotes: channelNotes };
const channelOpenings = {
  p1: 'ตอกไข่ใส่แป้งในชามใบใหญ่',
  p2: 'ตอกไข่ใส่แป้งในชามใบใหญ่',
  p3: 'นวดแป้งสิบนาทีจนเนียน',
  p4: 'นวดแป้งสิบนาทีจนเนียน',
  p5: 'อบขนมปังจนเหลืองทอง'
};

describe('part openings: parts of different channels overlap', () => {
  it('keeps the same opening on overlapping parts, which go to different channels', async () => {
    const { result } = await run({
      request: { parts: channelParts },
      clipEvidence: channelEvidence,
      writing: { ...draft, partOpenings: channelOpenings }
    });
    expect(result.partOpenings).toEqual(channelOpenings);
  });

  it('still drops a repeat on a part that does not overlap the earlier one', async () => {
    const { result } = await run({
      request: { parts: channelParts },
      clipEvidence: channelEvidence,
      writing: { ...draft, partOpenings: { ...channelOpenings, p5: channelOpenings.p1 } }
    });
    // p5 (1000–1500) does not overlap p1 (0–500), so it is the same channel's
    // later part; p2 overlaps p1 and keeps the line.
    expect(result.partOpenings).toEqual({
      p1: channelOpenings.p1, p2: channelOpenings.p2, p3: channelOpenings.p3, p4: channelOpenings.p4
    });
  });

  it('treats parts that only touch at a boundary as not overlapping', async () => {
    const touching: RealClipCaptionPart[] = [
      { id: 'p1', startSeconds: 0, endSeconds: 500 },
      { id: 'p2', startSeconds: 500, endSeconds: 1000 }
    ];
    const { result } = await run({
      request: { parts: touching },
      clipEvidence: { ...evidence, partNotes: { p1: ['ตอกไข่'], p2: ['นวดแป้ง'] } },
      writing: { ...draft, partOpenings: { p1: 'ตอกไข่ใส่แป้ง', p2: 'ตอกไข่ใส่แป้ง' } }
    });
    expect(result.partOpenings).toEqual({ p1: 'ตอกไข่ใส่แป้ง' });
  });

  it('tells the writing stage that overlapping parts may share an opening', async () => {
    const { fetchImpl } = await run({ request: { parts: channelParts }, clipEvidence: channelEvidence });
    const prompt = promptAt(fetchImpl, 1);
    expect(prompt).toContain('ตอนที่ช่วงเวลาทับกันจะโพสต์คนละช่องทาง จึงใช้ประโยคเปิดเดียวกันได้');
    expect(prompt).toContain('ตอนที่ช่วงเวลาไม่ทับกันต้องมีประโยคเปิดไม่ซ้ำกัน');
    expect(prompt).toContain('ทุกประโยคเปิดต้องไม่ซ้ำประโยคแรกของ caption');
  });

  it('keeps the earlier writing rule when no parts overlap', async () => {
    const { fetchImpl } = await run();
    const prompt = promptAt(fetchImpl, 1);
    expect(prompt).toContain('ประโยคเปิดของแต่ละตอนต้องไม่ซ้ำกันและไม่ซ้ำประโยคแรกของ caption');
    expect(prompt).not.toContain('ทับกัน');
  });
});

describe('part openings: trace counts', () => {
  const traced = async (options: Parameters<typeof run>[0] = {}) => {
    const events: RealClipCaptionTraceEvent[] = [];
    const { result } = await run({ ...options, extra: { onTrace: (event) => events.push(event) } });
    return { result, events };
  };

  it('counts the openings written and why the final check left some out', async () => {
    const { events } = await traced({
      clipEvidence: { ...evidence, partNotes: { ...partNotes, p2: [] } },
      writing: { ...draft, partOpenings: { p1: openings.p1, p2: openings.p2, p3: ` ${openings.p1} ` } }
    });
    expect(events.filter((event) => event.type === 'openings')).toEqual([{
      type: 'openings', model: 'test-model', atMs: expect.any(Number),
      written: 3, withoutNotes: 1, rejected: 0, repeats: 1
    }]);
  });

  it('counts openings that break a content rule', async () => {
    const { events } = await traced({ writing: { ...draft, partOpenings: { ...openings, p2: '#แท็ก', p3: 'ก'.repeat(81) } } });
    expect(events.find((event) => event.type === 'openings')).toMatchObject({
      written: 3, withoutNotes: 0, rejected: 2, repeats: 0
    });
  });

  it('does not count empty answers as written', async () => {
    const { events } = await traced({ writing: { ...draft, partOpenings: { p1: openings.p1, p2: '', p3: '   ' } } });
    expect(events.find((event) => event.type === 'openings')).toMatchObject({ written: 1, rejected: 0 });
  });

  it('never traces opening text', async () => {
    const { events } = await traced();
    const serialized = JSON.stringify(events);
    for (const line of Object.values(openings)) expect(serialized).not.toContain(line);
    for (const notes of Object.values(partNotes)) for (const note of notes) expect(serialized).not.toContain(note);
  });

  it('sends no opening counts for a request without parts', async () => {
    const { events } = await traced({ request: {} });
    expect(events.some((event) => event.type === 'openings')).toBe(false);
  });
});
