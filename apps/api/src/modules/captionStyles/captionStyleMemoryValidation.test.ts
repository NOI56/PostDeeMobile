import { describe, expect, it } from 'vitest';

import {
  captionStyleMaxRawExampleLength,
  cleanCaptionStyleExample,
  parseCaptionStyleImportRequest,
  parseCaptionStyleSettingsRequest,
  parseCaptionStyleSlotRequest,
  readStoredCaptionStyleSlots
} from './captionStyleMemoryValidation.js';

const cleaningVectors: Array<[string, string]> = [
  ['ของดีบอกต่อ #รีวิว #ของดี', 'ของดีบอกต่อ'],
  ['ข้อความจาก AI\n\n#review', 'ข้อความจาก AI'],
  ['สั่งได้ที่ https://shopee.co.th/abc?x=1 นะคะ', 'สั่งได้ที่ นะคะ'],
  ['ดูเพิ่มที่ www.example.com', 'ดูเพิ่มที่'],
  ['ร้านเรา shopee.co.th/myshop', 'ร้านเรา'],
  ['ติดต่อ hello@shop.com ได้เลย', 'ติดต่อ ได้เลย'],
  ['โทร 081-234-5678 หรือ +66 81 234 5678', 'โทร หรือ'],
  ['โทร 0812345678', 'โทร'],
  ['แอดไลน์ @myshop เลย', 'แอด เลย'],
  ['ทักไลน์ไอดี: shop_01 ได้ค่ะ', 'ทัก ได้ค่ะ'],
  ['Line: myshop123', ''],
  ['LINE ID: my.shop', ''],
  ['ฝากกดติดตาม @creator ด้วยนะ', 'ฝากกดติดตาม ด้วยนะ'],
  ['บรรทัดแรก\n#tag1 #tag2\nบรรทัดสาม', 'บรรทัดแรก\n\nบรรทัดสาม']
];

const unchanged = [
  'ราคา 199 บาท ส่งฟรี',
  '2 ชิ้น 350 คุ้มมาก',
  'Online shopping is fun',
  'ลด 50% วันนี้วันเดียว',
  'ไลน์สินค้าใหม่มาแล้ว',
  'ตัวที่ 1 จาก 3 สี'
];

const style = { tone: 'friendly', length: 'short', emoji: 'none' };
const slotParams = { accountSet: '1', captionLanguage: 'th' };

describe('cleanCaptionStyleExample', () => {
  it.each(cleaningVectors)('cleans %j', (input, expected) => {
    expect(cleanCaptionStyleExample(input)).toBe(expected);
  });

  it.each(unchanged)('keeps %j unchanged', (input) => {
    expect(cleanCaptionStyleExample(input)).toBe(input);
  });

  it('is idempotent', () => {
    for (const input of [
      ...cleaningVectors.map(([value]) => value),
      ...unchanged,
      'สวัสดี\n\n\n\nบรรทัด   ห่าง  มาก\t\tนะ  ',
      'ติดตาม @a.b.c #x ไลน์ @shop www.a.com'
    ]) {
      const once = cleanCaptionStyleExample(input);
      expect(cleanCaptionStyleExample(once)).toBe(once);
    }
  });

  it('collapses spacing per line and blank-line runs', () => {
    expect(cleanCaptionStyleExample('  หนึ่ง \t สอง  \n\n\n\n  สาม  ')).toBe('หนึ่ง สอง\n\nสาม');
  });
});

describe('parseCaptionStyleSlotRequest', () => {
  it('cleans, de-duplicates and drops emptied examples, keeping order', () => {
    const result = parseCaptionStyleSlotRequest(slotParams, {
      ...style,
      examples: ['ใหม่สุด #tag', 'Line: myshop123', 'ใหม่สุด'],
      pinnedExamples: ['ใหม่สุด', 'ไม่มีในรายการ']
    });

    expect(result).toEqual({
      ok: true,
      value: {
        accountSet: 1,
        captionLanguage: 'th',
        ...style,
        examples: ['ใหม่สุด'],
        pinnedExamples: ['ใหม่สุด']
      }
    });
  });

  it('treats missing pinnedExamples as empty and ignores unknown fields', () => {
    const result = parseCaptionStyleSlotRequest(
      { accountSet: '10', captionLanguage: 'mni-Mtei' },
      { ...style, examples: [], extra: 'ignored' }
    );

    expect(result).toEqual({
      ok: true,
      value: { accountSet: 10, captionLanguage: 'mni-Mtei', ...style, examples: [], pinnedExamples: [] }
    });
  });

  it('matches pinned examples after cleaning them too', () => {
    const result = parseCaptionStyleSlotRequest(slotParams, {
      ...style,
      examples: ['ของดี #รีวิว', 'ตัวที่สอง'],
      pinnedExamples: ['ของดี   #อื่น', 'ของดี']
    });

    expect(result.ok && result.value.pinnedExamples).toEqual(['ของดี']);
  });

  it('accepts the documented caption language codes', () => {
    for (const captionLanguage of ['auto', 'th', 'en', 'vi', 'zh-Hant', 'mni-Mtei', 'fil']) {
      expect(parseCaptionStyleSlotRequest({ accountSet: '2', captionLanguage }, { ...style, examples: [] }).ok)
        .toBe(true);
    }
  });

  it.each([
    [{ accountSet: '0', captionLanguage: 'th' }],
    [{ accountSet: '11', captionLanguage: 'th' }],
    [{ accountSet: '01', captionLanguage: 'th' }],
    [{ accountSet: '1.5', captionLanguage: 'th' }],
    [{ accountSet: 'x', captionLanguage: 'th' }],
    [{ accountSet: '1', captionLanguage: 't' }],
    [{ accountSet: '1', captionLanguage: 'thai-' }],
    [{ accountSet: '1', captionLanguage: 'zh-Hant-TW' }],
    [{ accountSet: '1', captionLanguage: 'zh_Hant' }],
    [{ accountSet: '1', captionLanguage: 'zh-Hantabcde' }]
  ])('rejects bad path values %j', (params) => {
    expect(parseCaptionStyleSlotRequest(params, { ...style, examples: [] }).ok).toBe(false);
  });

  it.each([
    ['a non-object body', null],
    ['an unknown tone', { ...style, tone: 'angry', examples: [] }],
    ['a missing length', { tone: 'auto', emoji: 'auto', examples: [] }],
    ['an unknown emoji', { ...style, emoji: 'lots', examples: [] }],
    ['missing examples', { ...style }],
    ['four examples', { ...style, examples: ['a1', 'b2', 'c3', 'd4'] }],
    ['four emptied examples', { ...style, examples: ['#a', '#b', '#c', '#d'] }],
    ['a non-string example', { ...style, examples: ['ok', 3] }],
    ['an example over 500 characters', { ...style, examples: ['ก'.repeat(501)] }],
    ['an example with a NUL', { ...style, examples: ['a\u0000b'] }],
    ['an example with a lone surrogate', { ...style, examples: ['a\uD800b'] }],
    ['pinnedExamples that is not an array', { ...style, examples: [], pinnedExamples: 'x' }],
    ['four pinned examples', { ...style, examples: ['a1'], pinnedExamples: ['a1', 'a1', 'a1', 'a1'] }],
    ['a non-string pinned example', { ...style, examples: ['a1'], pinnedExamples: [1] }]
  ])('rejects %s', (_label, body) => {
    expect(parseCaptionStyleSlotRequest(slotParams, body)).toEqual({ ok: false, message: expect.any(String) });
  });

  it('measures the 500-character limit after cleaning', () => {
    const example = 'ก'.repeat(500);
    const result = parseCaptionStyleSlotRequest(slotParams, { ...style, examples: [example + ' #longtag'] });

    expect(result.ok && result.value.examples).toEqual([example]);
  });
});

describe('parseCaptionStyleSettingsRequest', () => {
  it('reads a boolean rememberEdits', () => {
    expect(parseCaptionStyleSettingsRequest({ rememberEdits: false, other: 1 }))
      .toEqual({ ok: true, value: { rememberEdits: false } });
  });

  it.each([[undefined], [{}], [{ rememberEdits: 'true' }], [{ rememberEdits: null }]])('rejects %j', (body) => {
    expect(parseCaptionStyleSettingsRequest(body).ok).toBe(false);
  });
});

describe('parseCaptionStyleImportRequest', () => {
  const slot = (overrides: Record<string, unknown> = {}) => ({
    accountSet: 1, captionLanguage: 'th', ...style, examples: [], ...overrides
  });

  it('reads the setting and one slot', () => {
    expect(parseCaptionStyleImportRequest({
      rememberEdits: true,
      slot: slot({ accountSet: 3, captionLanguage: 'en', examples: ['Hello @friend'] })
    })).toEqual({
      ok: true,
      value: {
        rememberEdits: true,
        slot: { accountSet: 3, captionLanguage: 'en', ...style, examples: ['Hello'], pinnedExamples: [] }
      }
    });
  });

  it.each([
    ['no body', undefined],
    ['no rememberEdits', { slot: slot() }],
    ['no slot', { rememberEdits: true }],
    ['a string accountSet', { rememberEdits: true, slot: slot({ accountSet: '1' }) }],
    ['accountSet 11', { rememberEdits: true, slot: slot({ accountSet: 11 }) }],
    ['accountSet 1.5', { rememberEdits: true, slot: slot({ accountSet: 1.5 }) }],
    ['a bad language', { rememberEdits: true, slot: slot({ captionLanguage: 'th!' }) }],
    ['a bad tone', { rememberEdits: true, slot: slot({ tone: 'loud' }) }]
  ])('rejects %s', (_label, body) => {
    expect(parseCaptionStyleImportRequest(body).ok).toBe(false);
  });
});

describe('readStoredCaptionStyleSlots', () => {
  const stored = (overrides: Record<string, unknown> = {}) => ({
    accountSet: 1,
    captionLanguage: 'th',
    ...style,
    examples: ['ตัวอย่าง'],
    pinnedExamples: ['ตัวอย่าง'],
    updatedAt: '2026-11-22T01:00:00.000Z',
    ...overrides
  });

  it('keeps valid slots and drops malformed or duplicate ones', () => {
    expect(readStoredCaptionStyleSlots([
      stored(),
      stored({ tone: 'angry', captionLanguage: 'en' }),
      stored({ updatedAt: 'not a date', captionLanguage: 'vi' }),
      stored({ examples: 'x', captionLanguage: 'vi' }),
      stored({ examples: ['อื่น'] }),
      'junk',
      stored({ accountSet: 2, examples: ['โทร 0812345678 นะ'], pinnedExamples: ['หาย'] })
    ])).toEqual([
      stored(),
      stored({ accountSet: 2, examples: ['โทร นะ'], pinnedExamples: [] })
    ]);
  });

  it('returns no slots for a non-array value and caps the list at 30', () => {
    expect(readStoredCaptionStyleSlots({})).toEqual([]);
    const many = Array.from({ length: 35 }, (_, index) => stored({
      accountSet: (index % 10) + 1,
      captionLanguage: 'l' + String.fromCharCode(97 + Math.floor(index / 10))
    }));
    expect(readStoredCaptionStyleSlots(many)).toHaveLength(30);
  });

  it('rejects an oversized entry quickly, before any cleaning pattern runs', () => {
    const huge = 'a'.repeat(1_000_000);
    const body = {
      tone: 'auto',
      length: 'auto',
      emoji: 'none',
      examples: [huge, huge, huge],
      pinnedExamples: [huge, huge, huge]
    };
    const started = Date.now();
    const result = parseCaptionStyleSlotRequest({ accountSet: '1', captionLanguage: 'th' }, body);
    expect(result.ok).toBe(false);
    // Loose bounds: an uncapped entry took about 1.2 s per pattern at 40,000
    // letters, so a full body took minutes.
    expect(Date.now() - started).toBeLessThan(1000);
    // The longest accepted raw entry still cleans quickly.
    const longest = `${'a'.repeat(captionStyleMaxRawExampleLength - 1)}#`;
    const startedLongest = Date.now();
    cleanCaptionStyleExample(longest);
    expect(Date.now() - startedLongest).toBeLessThan(2000);
  });
});
