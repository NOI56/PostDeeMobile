import { describe, expect, it, vi } from 'vitest';
import { createGeminiSupportBotProvider, supportBotGeminiContents } from './geminiSupportBotProvider.js';
import type { SupportBotContext } from './supportBotKnowledge.js';

const context: SupportBotContext = { plan: 'PRO', incidents: [{ title: 'TikTok ส่งช้า', message: 'โพสต์ที่ตั้งเวลาไว้จะส่งต่ออัตโนมัติ',
  platforms: ['TIKTOK'], stage: 'IDENTIFIED' }], automaticSignals: [], recentPosts: [] };
const conversation = [{ sender: 'MEMBER' as const, body: 'โพสต์ไม่ขึ้น' }, { sender: 'TEAM' as const, body: 'ลองใหม่ค่ะ' }];
const geminiReply = (text: string, extra: Record<string, unknown>[] = []) => new Response(JSON.stringify({
  candidates: [{ content: { parts: [...extra, { text }] } }] }), { status: 200 });
type Call = [url: string, init?: RequestInit];

describe('Gemini support bot provider', () => {
  it('sends the facts as a system instruction with the key in a header and returns the parsed answer', async () => {
    const fetchImpl = vi.fn(async (..._args: Call) =>
      geminiReply(JSON.stringify({ reply: 'TikTok ส่งช้าอยู่ค่ะ', handoff: false }), [{ text: 'thinking about it', thought: true }]));
    const provider = createGeminiSupportBotProvider({ apiKey: 'gemini-test', model: 'gemini-3.5-flash-lite',
      fetchImpl: fetchImpl as unknown as typeof fetch });
    expect(provider.kind).toBe('gemini');
    expect(await provider.answer({ conversation, context })).toEqual({ reply: 'TikTok ส่งช้าอยู่ค่ะ', handoff: false });
    const [url, init] = fetchImpl.mock.calls[0];
    expect(url).toBe('https://generativelanguage.googleapis.com/v1beta/models/gemini-3.5-flash-lite:generateContent');
    expect(url).not.toContain('gemini-test');
    expect((init!.headers as Record<string, string>)['x-goog-api-key']).toBe('gemini-test');
    const body = JSON.parse(init!.body as string);
    expect(body.systemInstruction.parts[0].text).toContain('TikTok ส่งช้า');
    expect(body.generationConfig).toMatchObject({ responseMimeType: 'application/json', maxOutputTokens: 1024,
      responseSchema: { required: ['reply', 'handoff'] } });
    expect(body.contents).toEqual([
      { role: 'user', parts: [{ text: 'โพสต์ไม่ขึ้น' }] },
      { role: 'model', parts: [{ text: '(ทีมงาน PostDee) ลองใหม่ค่ะ' }] }
    ]);
  });

  it('joins turns in a row from one side and never opens on a model turn', () => {
    expect(supportBotGeminiContents([
      { sender: 'BOT', body: 'สวัสดีค่ะ' },
      { sender: 'MEMBER', body: 'โพสต์ไม่ขึ้น' },
      { sender: 'MEMBER', body: '[sticker: thanks]' },
      { sender: 'BOT', body: 'ลองเช็กช่องทางค่ะ' },
      { sender: 'TEAM', body: 'ทีมงานดูให้แล้วค่ะ' }
    ])).toEqual([
      { role: 'user', parts: [{ text: '(earlier messages not shown)' }] },
      { role: 'model', parts: [{ text: 'สวัสดีค่ะ' }] },
      { role: 'user', parts: [{ text: 'โพสต์ไม่ขึ้น\n[sticker: thanks]' }] },
      { role: 'model', parts: [{ text: 'ลองเช็กช่องทางค่ะ\n(ทีมงาน PostDee) ทีมงานดูให้แล้วค่ะ' }] }
    ]);
  });

  it('asks the backup model once when the main model fails or answers in the wrong shape', async () => {
    for (const failure of [new Response('{}', { status: 503 }), geminiReply('{"reply":1}'), geminiReply('not json'),
      new Response(JSON.stringify({ candidates: [] }), { status: 200 })]) {
      const fetchImpl = vi.fn(async (..._args: Call) => fetchImpl.mock.calls.length === 1
        ? failure.clone() : geminiReply(JSON.stringify({ reply: 'ขอส่งต่อให้ทีมงานนะคะ', handoff: true })));
      const provider = createGeminiSupportBotProvider({ apiKey: 'gemini-test', model: 'gemini-3.5-flash-lite',
        fallbackModel: 'gemini-3.1-flash-lite', fetchImpl: fetchImpl as unknown as typeof fetch });
      expect(await provider.answer({ conversation, context })).toEqual({ reply: 'ขอส่งต่อให้ทีมงานนะคะ', handoff: true });
      expect(fetchImpl.mock.calls.map(([url]) => url.split('/models/')[1])).toEqual([
        'gemini-3.5-flash-lite:generateContent', 'gemini-3.1-flash-lite:generateContent']);
    }
  });

  it('throws when every model fails, so the helper hands the chat to the team', async () => {
    const fetchImpl = vi.fn(async () => new Response('{}', { status: 500 }));
    const provider = createGeminiSupportBotProvider({ apiKey: 'gemini-test', model: 'gemini-3.5-flash-lite',
      fallbackModel: 'gemini-3.1-flash-lite', fetchImpl: fetchImpl as unknown as typeof fetch });
    await expect(provider.answer({ conversation, context })).rejects.toThrow('Gemini support bot request failed with 500');
    expect(fetchImpl).toHaveBeenCalledTimes(2);
    const single = createGeminiSupportBotProvider({ apiKey: 'gemini-test', model: 'gemini-3.5-flash-lite',
      fetchImpl: fetchImpl as unknown as typeof fetch });
    await expect(single.answer({ conversation, context })).rejects.toThrow();
    expect(fetchImpl).toHaveBeenCalledTimes(3);
  });

  it('reports every request with its model, result and time for the trace log', async () => {
    const cases: [() => Promise<Response>, string][] = [
      [async () => new Response('{}', { status: 503 }), 'http_503'],
      [async () => geminiReply('not json'), 'bad_response'],
      [async () => { throw new TypeError('fetch failed'); }, 'network_error'],
      [async () => { throw new DOMException('The operation timed out.', 'TimeoutError'); }, 'timeout']
    ];
    for (const [fail, result] of cases) {
      const fetchImpl = vi.fn(async (..._args: Call) => fetchImpl.mock.calls.length === 1
        ? fail() : geminiReply(JSON.stringify({ reply: 'ได้ค่ะ', handoff: false })));
      let clock = 1_000;
      const provider = createGeminiSupportBotProvider({ apiKey: 'gemini-test', model: 'gemini-3.5-flash-lite',
        fallbackModel: 'gemini-3.1-flash-lite', fetchImpl: fetchImpl as unknown as typeof fetch, now: () => (clock += 100) });
      const onRequest = vi.fn();
      expect(await provider.answer({ conversation, context, onRequest })).toEqual({ reply: 'ได้ค่ะ', handoff: false });
      expect(onRequest.mock.calls.map(([request]) => request)).toEqual([
        { model: 'gemini-3.5-flash-lite', result, ms: 100 },
        { model: 'gemini-3.1-flash-lite', result: 'ok', ms: 100 }
      ]);
    }
  });

  it('skips the backup when too little of the reply time is left', async () => {
    let clock = 0;
    const fetchImpl = vi.fn(async () => { clock += 19_000; return new Response('{}', { status: 504 }); });
    const provider = createGeminiSupportBotProvider({ apiKey: 'gemini-test', model: 'gemini-3.5-flash-lite',
      fallbackModel: 'gemini-3.1-flash-lite', fetchImpl: fetchImpl as unknown as typeof fetch, now: () => clock });
    await expect(provider.answer({ conversation, context })).rejects.toThrow('504');
    expect(fetchImpl).toHaveBeenCalledTimes(1);
  });
});
