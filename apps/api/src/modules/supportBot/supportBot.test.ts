import { describe, expect, it, vi, type Mock } from 'vitest';
import type { AuthUser } from '../auth/authTypes.js';
import type { DeviceToken } from '../devices/deviceTokenStore.js';
import { APP_LANGUAGES, type AppLanguage } from '../shared/appLanguage.js';
import { createMemorySupportChatStore } from '../supportChat/supportChat.js';
import {
  botHandoffMessage, botLimitMessage, cacheSupportBotSettings, createDeviceLanguageReader, createMemorySupportBotSettingsStore,
  createSupportBot, createSupportBotScheduler, logSupportBotTrace, maxBotRepliesPerDay, normalizeBotAnswer, supportBotNotices,
  type SupportBotTrace
} from './supportBot.js';
import { scrubSupportText, supportBotFaq, supportBotSystemPrompt, type SupportBotContext } from './supportBotKnowledge.js';
import { createOpenAiSupportBotProvider, type SupportBotProvider } from './supportBotProvider.js';

const member: AuthUser = { id: 'member', provider: 'mock' };
const id = (n: number) => `7d1f9c3a-2b4e-4c8a-9f10-${String(n).padStart(12, '0')}`;
const context: SupportBotContext = { plan: 'STARTER', incidents: [{ title: 'TikTok ส่งช้า', message: 'โพสต์ที่ตั้งเวลาไว้จะส่งต่ออัตโนมัติ',
  platforms: ['TIKTOK'], stage: 'IDENTIFIED' }], automaticSignals: [{ area: 'การส่งโพสต์ไป TikTok', lastSeen: '2026-10-28T02:55:00.000Z' }],
  recentPosts: [] };
const setup = async ({ enabled = true, answer = vi.fn<SupportBotProvider['answer']>(async () => ({ reply: 'ตอนนี้ TikTok ส่งช้าค่ะ', handoff: false })) }:
  { enabled?: boolean; answer?: Mock<SupportBotProvider['answer']> } = {}) => {
  const trace = vi.fn<(event: SupportBotTrace) => void>();
  let second = 0;
  const now = () => new Date(Date.UTC(2026, 9, 28, 3, 0, second++));
  const store = createMemorySupportChatStore({ now });
  const settings = createMemorySupportBotSettingsStore({ now });
  if (enabled) await settings.set({ enabled: true, actorId: 'owner' });
  const provider: SupportBotProvider = { kind: 'mock', answer };
  let next = 100;
  const bot = createSupportBot({ store, settings, provider, now, loadContext: async () => context, newId: () => id(next++), trace });
  return { store, settings, bot, answer, trace };
};

describe('Dot data protection', () => {
  it('removes emails, phone numbers and long number runs but keeps times and short numbers', () => {
    expect(scrubSupportText('ติดต่อ mali@example.com หรือ 081-234-5678 / +66 81 234 5678'))
      .toBe('ติดต่อ [อีเมล] หรือ [เบอร์โทร] / [เบอร์โทร]');
    expect(scrubSupportText('บัตร 4111 1111 1111 1111 โพสต์ตอน 14:05 ไป 3 ช่อง')).toBe('บัตร [ตัวเลข] โพสต์ตอน 14:05 ไป 3 ช่อง');
  });
  it.each([
    ['Japan', '090-1234-5678'], ['Japan, international', '+81 90-1234-5678'],
    ['Philippines', '0917 123 4567'], ['Philippines, international', '+63 917 123 4567'],
    ['Brazil', '(11) 91234-5678'], ['Brazil, international', '+55 (11) 91234-5678'],
    ['Mexico', '55 1234 5678'], ['Colombia', '321 123 4567'], ['dotted', '090.1234.5678'],
    ['digits only', '09012345678'], ['Thailand', '081-234-5678'], ['Thailand, international', '+66 81 234 5678'],
    ['Thailand, digits only', '0812345678'], ['Bangkok landline', '02-123-4567']
  ])('masks a %s phone number before it leaves PostDee: %s', (_country, phone) => {
    expect(scrubSupportText(`call me on ${phone} please`)).toBe('call me on [เบอร์โทร] please');
    expect(scrubSupportText(`โทร${phone}ได้`)).toBe('โทร[เบอร์โทร]ได้');
  });
  it.each([
    ['dates', 'posted 2026-12-10, not 10/12/2026 or 10.12.2026'],
    ['a date with a time', 'scheduled 2026-12-10 14:05 and 10-12-2026 09:30'],
    ['times', 'between 09:00 - 10:30 or 09.00-10.30'],
    ['prices', 'paid 1,250.00 then ฿12,500,000.00, 1.250.000 đ and 150.000.000đ'],
    ['short numbers', 'ไป 3 ช่อง แพ็กเกจ 120 โพสต์ order 12345678 plan 2']
  ])('keeps %s readable', (_kind, text) => {
    expect(scrubSupportText(text)).toBe(text);
  });
  it('states plan facts from the enforced limits and never the retired editor', () => {
    const faq = supportBotFaq.join('\n');
    expect(faq).toContain('Monthly post credits on paid plans: Starter 120, Pro 250');
    // Basic: the one-time welcome grant, never a monthly allowance (2026-12-07).
    expect(faq).toContain('5 post credits and 5 AI caption credits once, usable for 30 days');
    expect(faq).toContain('Each phone number can receive them only once');
    expect(faq).not.toMatch(/(post credits|AI captions)[^.]*Basic \d/);
    expect(faq).toContain('Monthly post credits on paid plans: Starter 120, Pro 250, Business 700.');
    expect(faq).not.toMatch(/unlimited/i);
    expect(faq).toContain('at most 15 posts per platform in any 24 hours');
    expect(faq).toContain('at most 5 inbox drafts');
    expect(faq).not.toMatch(/add-on|top-up|แพ็กเติม|แพ็กเกจเสริม/i);
    expect(faq).toContain('Business 220');
    expect(faq).toContain('Business 50');
    expect(faq).toContain('Business up to 30 days');
    expect(faq).toContain('Starter up to 10 days');
    expect(faq).toContain('Pro up to 15 days');
    // Paid plans are monthly only at launch; yearly is not sold (2026-12-08).
    expect(faq).toContain('Starter, Pro and Business are paid monthly');
    expect(faq).toContain('there is no yearly plan');
    expect(faq).not.toMatch(/monthly or yearly|yearly option/i);
    expect(faq).toContain('reset every calendar month');
    // Threads is the fifth channel, on paid plans only.
    expect(faq).toContain('Facebook Page Reels and Threads');
    expect(faq).toContain('Basic) posts to TikTok and YouTube Shorts only');
    expect(faq).toContain('Facebook Reels and Threads)');
    // The feature's one name: never "Shop link" or "link in bio".
    expect(faq).toContain('Store link (in Thai: ลิงก์ร้าน)');
    expect(faq).not.toMatch(/shop link|link in bio/i);
    expect(faq).not.toMatch(/post units?\b/i);
    expect(faq).not.toMatch(/THB|฿|\d[\d,]*\s*baht|revenuecat/i);
    expect(faq).not.toMatch(/\bedit(or|ing)?\b|ตัดต่อ|subtitle/i);
    // Any clip shape can be posted; the facts must not say only 9:16 works.
    expect(faq).not.toMatch(/vertical \(9:16\)|only 9:16|must be 9:16/i);
    expect(faq).toContain('Any orientation works');
    expect(faq).toContain('black bars');
    expect(faq).not.toMatch(/postpeer|gemini|openai|elevenlabs/i);
    const prompt = supportBotSystemPrompt(context);
    expect(prompt).toContain('TikTok ส่งช้า');
    expect(prompt).toContain('"memberPlan":"STARTER"');
    expect(prompt).toContain('"automaticSignals":[{"area":"การส่งโพสต์ไป TikTok"');
    expect(prompt).toContain('"teamAlreadyNotified":false');
    // Owner 2026-12-09: sound like a person on the team, but never claim to be one.
    expect(prompt).toContain('friendly, experienced member of the PostDee team');
    expect(prompt).toContain('No headings, bold text, bullet lists or emoji');
    expect(prompt).toContain('Never say or suggest that you are a person');
    expect(prompt).toContain("น้องดี (Dee in other languages), PostDee's AI helper, and offer to pass the chat to the team");
    expect(prompt).toContain('Your name is น้องดี when you write in Thai and Dee in every other language.');
    expect(prompt).toContain('Older messages in this chat may call you Dot, your earlier name.');
    expect(prompt).not.toMatch(/You are Dot\b/);
    expect(faq).toContain('support chat (the AI helper and the team) is part of Starter, Pro and Business');
    expect(faq).toContain('free members contact the team by email at postdee.support@gmail.com');
    expect(prompt).not.toMatch(/sentry/i);
  });
  it('fits replies to the chat limit and turns an empty reply into a handoff', () => {
    expect(normalizeBotAnswer({ reply: '  ok\u0000\n\n\n\nok  ', handoff: false })).toEqual({ reply: 'ok\n\nok', handoff: false });
    expect(normalizeBotAnswer({ reply: 'x'.repeat(1200), handoff: false }).reply).toHaveLength(1000);
    expect(normalizeBotAnswer({ reply: '   ', handoff: false })).toEqual({ reply: botHandoffMessage, handoff: true });
  });
});

describe('Dot replies', () => {
  it('uses the triggering member message when timestamps tie and UUID order differs', async () => {
    const now = () => new Date('2026-11-12T00:00:00.000Z');
    const store = createMemorySupportChatStore({ now });
    const settings = createMemorySupportBotSettingsStore({ now });
    await settings.set({ enabled: true, actorId: 'owner' });
    const bot = createSupportBot({ store, settings, now, newId: () => id(1000),
      loadContext: async () => context,
      provider: { kind: 'mock', answer: async () => { throw new Error('provider unavailable'); } } });
    await store.postFromMember({ userId: 'member', id: id(999), body: 'คำถามแรก' });
    await store.postFromMember({ userId: 'member', id: id(1), body: 'Please help with this latest question' });
    await bot.respond(member);
    const reply = (await store.readThread('member'))!.messages.find(message => message.sender === 'BOT')!;
    expect(reply.body).toContain('Dee cannot answer this right now.');
    expect(reply.body).not.toMatch(/[\u0E00-\u0E7F]/);
  });

  for (const body of ['Please help with my post', 'ช่วยดูโพสต์ให้หน่อย']) {
    const thai = /[\u0E00-\u0E7F]/.test(body);
    for (const empty of [false, true]) {
      it(`localizes a ${empty ? 'blank answer' : 'provider failure'} from the latest member message: ${body}`, async () => {
        const { store, bot } = await setup({ answer: vi.fn<SupportBotProvider['answer']>(async () => {
          if (!empty) throw new Error('provider error');
          return { reply: '  ', handoff: false };
        }) });
        await store.postFromMember({ userId: 'member', id: id(1), body });
        await bot.respond(member);
        const reply = (await store.readThread('member'))!.messages.at(-1)!;
        expect(reply.sender).toBe('BOT');
        expect(/[\u0E00-\u0E7F]/.test(reply.body)).toBe(thai);
        expect(reply.body).toBe(thai ? botHandoffMessage
          : 'Dee cannot answer this right now. Your request has been sent to the PostDee team. '
            + 'The team will reply in this chat as soon as possible, and you will be notified.');
        expect((await store.readThread('member'))!.thread.teamRequested).toBe(true);
      });
    }
  }

  it('uses the newest English member message for the daily limit notice', async () => {
    const { store, bot, answer } = await setup();
    for (let n = 0; n < maxBotRepliesPerDay; n += 1) {
      await store.postFromMember({ userId: 'member', id: id(n + 1), body: 'คำถามภาษาไทย' });
      await bot.respond(member);
    }
    await store.postFromMember({ userId: 'member', id: id(999), body: 'One more question, please' });
    await bot.respond(member);
    expect(answer).toHaveBeenCalledTimes(maxBotRepliesPerDay);
    expect((await store.readThread('member'))!.messages.at(-1)!.body).toBe(
      'Dee has reached today’s reply limit. Your request has been sent to the PostDee team. '
        + 'The team will reply in this chat as soon as possible, and you will be notified.');
    expect((await store.readThread('member'))!.thread.teamRequested).toBe(true);
  });

  it('tells the model about stickers and pictures without sending the picture', async () => {
    const { store, bot, answer } = await setup({ answer: vi.fn<SupportBotProvider['answer']>(async () => {
      throw new Error('provider error');
    }) });
    await store.postFromMember({ userId: 'member', id: id(1), body: 'My post did not go out' });
    await store.postFromMember({ userId: 'member', id: id(2), body: '', attachment: { kind: 'STICKER', stickerId: 'problem' } });
    await store.postFromMember({ userId: 'member', id: id(3), body: '', attachment: { kind: 'IMAGE', image: {
      id: id(50), storageKey: 'uploads/member/x/support-image.jpg', contentType: 'image/jpeg', sizeBytes: 10, width: 1, height: 1,
      sha256: 'a'.repeat(64) } } });
    await bot.respond(member);
    expect(answer.mock.calls[0]![0].conversation).toEqual([
      { sender: 'MEMBER', body: 'My post did not go out' },
      { sender: 'MEMBER', body: '[sticker: problem]' },
      { sender: 'MEMBER', body: '[The member sent a picture. Only the PostDee team can see pictures.]' }
    ]);
    // The fixed notice follows the newest written message, not the picture.
    expect((await store.readThread('member'))!.messages.at(-1)!.body).toContain('Dee cannot answer this right now.');
  });

  it('stays silent while the global switch is off', async () => {
    const { store, bot, answer } = await setup({ enabled: false });
    await store.postFromMember({ userId: 'member', id: id(1), body: 'โพสต์ไม่ขึ้น' });
    await bot.respond(member);
    expect(answer).not.toHaveBeenCalled();
    expect((await store.readThread('member'))!.messages).toHaveLength(1);
  });
  it('answers the member from context with scrubbed text and waits for the member', async () => {
    const { store, bot, answer } = await setup();
    await store.postFromMember({ userId: 'member', id: id(1), body: 'โพสต์ไม่ขึ้น โทร 0812345678 ได้' });
    await bot.respond(member);
    expect(answer).toHaveBeenCalledWith({ context: { ...context, teamAlreadyNotified: false },
      conversation: [{ sender: 'MEMBER', body: 'โพสต์ไม่ขึ้น โทร [เบอร์โทร] ได้' }], onRequest: expect.any(Function) });
    const read = (await store.readThread('member'))!;
    expect(read.messages.map(m => [m.sender, m.body])).toEqual([['MEMBER', 'โพสต์ไม่ขึ้น โทร 0812345678 ได้'], ['BOT', 'ตอนนี้ TikTok ส่งช้าค่ะ']]);
    expect(read.thread).toMatchObject({ status: 'WAITING_MEMBER', lastSender: 'BOT', botEnabled: true, teamRequested: false });
    await bot.respond(member);
    expect(answer).toHaveBeenCalledTimes(1);
  });
  it('flags the team on a handoff and keeps helping while the chat waits for a person', async () => {
    const answer = vi.fn<SupportBotProvider['answer']>(async () => ({ reply: 'ส่งต่อให้ทีมงานแล้วค่ะ', handoff: true }));
    const { store, bot } = await setup({ answer });
    await store.postFromMember({ userId: 'member', id: id(1), body: 'ขอคืนเงิน' });
    await bot.respond(member);
    expect((await store.readThread('member'))!.thread).toMatchObject({ status: 'WAITING_TEAM', botEnabled: true, teamRequested: true });
    answer.mockResolvedValueOnce({ reply: 'ระหว่างรอ ตรวจในแอปได้ค่ะ', handoff: false });
    await store.postFromMember({ userId: 'member', id: id(2), body: 'ระหว่างรอทำอะไรได้บ้าง' });
    await bot.respond(member);
    expect(answer).toHaveBeenCalledTimes(2);
    expect(answer.mock.calls[1][0].context.teamAlreadyNotified).toBe(true);
    // Dot answered, but the chat still waits for a person.
    expect((await store.readThread('member'))!.thread).toMatchObject({ status: 'WAITING_TEAM', lastSender: 'BOT', teamRequested: true });
    const closed = await store.close({ userId: 'member', lastMessageId: (await store.readThread('member'))!.thread.lastMessageId });
    expect(closed).toMatchObject({ botEnabled: true, teamRequested: false });
  });
  it('keeps helping after a team reply; only the per-chat switch silences Dot', async () => {
    const { store, bot, answer } = await setup();
    await store.postFromMember({ userId: 'member', id: id(1), body: 'สวัสดี' });
    expect(await store.requestTeam('member')).toMatchObject({ status: 'WAITING_TEAM', botEnabled: true, teamRequested: true });
    await store.replyAsTeam({ userId: 'member', id: id(2), actorId: 'owner', body: 'ทีมงานดูให้ค่ะ' });
    expect((await store.readThread('member'))!.thread).toMatchObject({ status: 'WAITING_MEMBER', teamRequested: false, botEnabled: true });
    await store.postFromMember({ userId: 'member', id: id(3), body: 'อีกเรื่องค่ะ' });
    await bot.respond(member);
    expect(answer).toHaveBeenCalledTimes(1);
    await store.setBotEnabled({ userId: 'member', enabled: false });
    await store.postFromMember({ userId: 'member', id: id(4), body: 'อีกครั้ง' });
    await bot.respond(member);
    expect(answer).toHaveBeenCalledTimes(1);
  });
  it('hands off with a fixed message when the model fails or the daily cap is reached', async () => {
    const failing = await setup({ answer: vi.fn<SupportBotProvider['answer']>(async () => { throw new Error('timeout'); }) });
    await failing.store.postFromMember({ userId: 'member', id: id(1), body: 'ช่วยด้วย' });
    await failing.bot.respond(member);
    expect((await failing.store.readThread('member'))!.messages.at(-1)).toMatchObject({ sender: 'BOT', body: botHandoffMessage });

    const capped = await setup();
    for (let n = 0; n < maxBotRepliesPerDay; n += 1) {
      await capped.store.postFromMember({ userId: 'member', id: id(n * 2 + 1), body: `คำถาม ${n}` });
      await capped.bot.respond(member);
    }
    await capped.store.postFromMember({ userId: 'member', id: id(999), body: 'อีกคำถาม' });
    await capped.bot.respond(member);
    expect(capped.answer).toHaveBeenCalledTimes(maxBotRepliesPerDay);
    expect((await capped.store.readThread('member'))!.messages.at(-1)).toMatchObject({ sender: 'BOT', body: botLimitMessage });
    expect((await capped.store.readThread('member'))!.thread).toMatchObject({ status: 'WAITING_TEAM', teamRequested: true });
    // The limit message is sent once; later messages just wait for the team.
    await capped.store.postFromMember({ userId: 'member', id: id(1000), body: 'ยังอยู่ไหม' });
    await capped.bot.respond(member);
    expect((await capped.store.readThread('member'))!.messages.at(-1)).toMatchObject({ sender: 'MEMBER' });
  });
  it('drops a reply when the member wrote again meanwhile, and the scheduler answers the newest message', async () => {
    let release!: () => void;
    let started!: () => void;
    const gate = new Promise<void>(resolve => { release = resolve; });
    const firstCall = new Promise<void>(resolve => { started = resolve; });
    const answer = vi.fn<SupportBotProvider['answer']>(async ({ conversation }) => {
      if (answer.mock.calls.length === 1) { started(); await gate; }
      return { reply: `ตอบ: ${conversation.at(-1)!.body}`, handoff: false };
    });
    const { store, bot } = await setup({ answer });
    const scheduler = createSupportBotScheduler(bot);
    await store.postFromMember({ userId: 'member', id: id(1), body: 'ข้อแรก' });
    scheduler.schedule(member);
    await firstCall;
    await store.postFromMember({ userId: 'member', id: id(2), body: 'ข้อสอง' });
    scheduler.schedule(member);
    scheduler.schedule(member);
    release();
    await scheduler.drain();
    expect(answer).toHaveBeenCalledTimes(2);
    expect((await store.readThread('member'))!.messages.map(m => m.body)).toEqual(['ข้อแรก', 'ข้อสอง', 'ตอบ: ข้อสอง']);
  });
  it('caches the global switch but applies a change at once', async () => {
    let time = 0;
    const inner = createMemorySupportBotSettingsStore();
    const read = vi.spyOn(inner, 'read');
    const cached = cacheSupportBotSettings(inner, { ttlMs: 1000, now: () => time });
    await cached.read(); await cached.read();
    expect(read).toHaveBeenCalledTimes(1);
    expect((await cached.set({ enabled: true, actorId: 'owner' })).enabled).toBe(true);
    expect((await cached.read()).enabled).toBe(true);
    time = 2000; await cached.read();
    expect(read).toHaveBeenCalledTimes(2);
  });
});

describe('OpenAI support bot provider', () => {
  const conversation = [{ sender: 'MEMBER' as const, body: 'โพสต์ไม่ขึ้น' }, { sender: 'TEAM' as const, body: 'ลองใหม่ค่ะ' }];
  it('sends a JSON chat request with the facts and returns the parsed answer', async () => {
    const fetchImpl = vi.fn(async (_url: string | URL | Request, _init?: RequestInit) => new Response(JSON.stringify({
      choices: [{ message: { content: JSON.stringify({ reply: 'TikTok ส่งช้าค่ะ', handoff: false }) } }] }), { status: 200 }));
    const provider = createOpenAiSupportBotProvider({ apiKey: 'sk-test', model: 'gpt-4o-mini', fetchImpl: fetchImpl as unknown as typeof fetch });
    expect(await provider.answer({ conversation, context })).toEqual({ reply: 'TikTok ส่งช้าค่ะ', handoff: false });
    const [url, init] = fetchImpl.mock.calls[0];
    expect(url).toBe('https://api.openai.com/v1/chat/completions');
    expect((init!.headers as Record<string, string>).Authorization).toBe('Bearer sk-test');
    const body = JSON.parse(init!.body as string);
    expect(body).toMatchObject({ model: 'gpt-4o-mini', response_format: { type: 'json_object' }, max_tokens: 500 });
    expect(body.messages[0].content).toContain('TikTok ส่งช้า');
    expect(body.messages.slice(1)).toEqual([{ role: 'user', content: 'โพสต์ไม่ขึ้น' }, { role: 'assistant', content: '(ทีมงาน PostDee) ลองใหม่ค่ะ' }]);
  });
  it('throws on an error status or a reply that is not the expected JSON', async () => {
    for (const response of [new Response('{}', { status: 429 }),
      new Response(JSON.stringify({ choices: [{ message: { content: '{"reply":1}' } }] }), { status: 200 }),
      new Response(JSON.stringify({ choices: [{ message: { content: 'not json' } }] }), { status: 200 })]) {
      const provider = createOpenAiSupportBotProvider({ apiKey: 'sk-test', model: 'gpt-4o-mini',
        fetchImpl: (async () => response) as unknown as typeof fetch });
      await expect(provider.answer({ conversation, context })).rejects.toThrow();
    }
  });
});

describe('Dot fixed notices in the member interface language', () => {
  const languageSetup = async (readMemberLanguage: (userId: string) => Promise<AppLanguage | null>,
    answer = vi.fn<SupportBotProvider['answer']>(async () => { throw new Error('provider error'); })) => {
    const trace = vi.fn<(event: SupportBotTrace) => void>();
    let second = 0;
    const now = () => new Date(Date.UTC(2026, 9, 28, 3, 0, second++));
    const store = createMemorySupportChatStore({ now });
    const settings = createMemorySupportBotSettingsStore({ now });
    await settings.set({ enabled: true, actorId: 'owner' });
    let next = 100;
    const bot = createSupportBot({ store, settings, provider: { kind: 'mock', answer }, now, loadContext: async () => context,
      newId: () => id(next++), trace, readMemberLanguage });
    return { store, bot, trace, answer };
  };
  const lastBody = async (store: Awaited<ReturnType<typeof languageSetup>>['store']) =>
    (await store.readThread('member'))!.messages.at(-1)!.body;

  it('has both notices in every interface language, named น้องดี in Thai and Dee elsewhere', () => {
    expect(Object.keys(supportBotNotices).sort()).toEqual([...APP_LANGUAGES].sort());
    expect(supportBotNotices.th).toEqual({ handoff: botHandoffMessage, limit: botLimitMessage });
    for (const language of APP_LANGUAGES) {
      const { handoff, limit } = supportBotNotices[language];
      expect(handoff).not.toBe(limit);
      for (const notice of [handoff, limit]) {
        expect(notice).toContain(language === 'th' ? 'น้องดี' : 'Dee');
        if (language !== 'th') expect(notice).not.toMatch(/[฀-๿]/);
        expect(notice).toContain('PostDee');
        expect(notice).not.toMatch(/Dot|Gemini|OpenAI|Google|GPT|model/i);
        expect(notice.length).toBeLessThan(400);
      }
    }
  });

  it.each(APP_LANGUAGES.map((language) => [language]))('answers a provider failure and the daily limit in %s', async (language) => {
    const failing = await languageSetup(async () => language);
    // Written in English on purpose: the stored interface language wins.
    await failing.store.postFromMember({ userId: 'member', id: id(1), body: 'Please help with my post' });
    await failing.bot.respond(member);
    expect(await lastBody(failing.store)).toBe(supportBotNotices[language].handoff);
    expect(failing.trace.mock.calls[0]![0]).toMatchObject({ outcome: 'failed', language });

    const capped = await languageSetup(async () => language,
      vi.fn<SupportBotProvider['answer']>(async () => ({ reply: 'OK', handoff: false })));
    for (let n = 0; n <= maxBotRepliesPerDay; n += 1) {
      await capped.store.postFromMember({ userId: 'member', id: id(n * 2 + 1), body: `คำถาม ${n}` });
      await capped.bot.respond(member);
    }
    expect(await lastBody(capped.store)).toBe(supportBotNotices[language].limit);
  });

  it('turns a blank model reply into the handoff notice in the stored language', async () => {
    const { store, bot } = await languageSetup(async () => 'ja',
      vi.fn<SupportBotProvider['answer']>(async () => ({ reply: '  ', handoff: false })));
    await store.postFromMember({ userId: 'member', id: id(1), body: 'ช่วยด้วย' });
    await bot.respond(member);
    expect(await lastBody(store)).toBe(supportBotNotices.ja.handoff);
  });

  it('answers a Thai member who sent only a sticker in Thai', async () => {
    const { store, bot } = await languageSetup(async () => 'th');
    await store.postFromMember({ userId: 'member', id: id(1), body: '', attachment: { kind: 'STICKER', stickerId: 'problem' } });
    await bot.respond(member);
    expect(await lastBody(store)).toBe(botHandoffMessage);
  });

  it('falls back to the written message, then English, when no language is stored or the read fails', async () => {
    for (const readMemberLanguage of [async () => null, async () => { throw new Error('database down'); }]) {
      const thai = await languageSetup(readMemberLanguage);
      await thai.store.postFromMember({ userId: 'member', id: id(1), body: 'ช่วยดูโพสต์ให้หน่อย' });
      await thai.bot.respond(member);
      expect(await lastBody(thai.store)).toBe(botHandoffMessage);

      const sticker = await languageSetup(readMemberLanguage);
      await sticker.store.postFromMember({ userId: 'member', id: id(1), body: '', attachment: { kind: 'STICKER', stickerId: 'hi' } });
      await sticker.bot.respond(member);
      expect(await lastBody(sticker.store)).toBe(supportBotNotices.en.handoff);
    }
  });

  it('reads the language the member’s newest device registered for push messages', async () => {
    const devices = (rows: Array<{ language: string | null; updatedAt: string }>) =>
      createDeviceLanguageReader({ listForUser: async () => rows.map((row, index) => ({
        userId: 'member', token: `token-${index}`, platform: 'ANDROID' as const, ...row
      })) as DeviceToken[] });
    await expect(devices([
      { language: 'th', updatedAt: '2026-12-01T00:00:00.000Z' },
      { language: 'ja', updatedAt: '2026-12-05T00:00:00.000Z' },
      { language: null, updatedAt: '2026-12-09T00:00:00.000Z' }
    ])('member')).resolves.toBe('ja');
    await expect(devices([{ language: 'fil', updatedAt: '2026-12-01T00:00:00.000Z' }])('member')).resolves.toBe('tl');
    // Old builds registered without a language and always used Thai, as push messages assume.
    await expect(devices([{ language: null, updatedAt: '2026-12-01T00:00:00.000Z' }])('member')).resolves.toBe('th');
    await expect(devices([])('member')).resolves.toBeNull();
  });
});

describe('Support bot trace', () => {
  it('names the helper น้องดี in Thai notices and Dee in English ones', () => {
    expect(botHandoffMessage).toContain('น้องดี');
    expect(botLimitMessage).toContain('น้องดี');
    expect(`${botHandoffMessage}${botLimitMessage}`).not.toContain('Dot');
  });

  it('logs one line per answer with the outcome, size and model requests, but no member data', async () => {
    const answer = vi.fn<SupportBotProvider['answer']>(async ({ onRequest }) => {
      onRequest?.({ model: 'main-model', result: 'http_503', ms: 40 });
      onRequest?.({ model: 'backup-model', result: 'ok', ms: 900 });
      return { reply: 'ตอนนี้ TikTok ส่งช้าค่ะ', handoff: false };
    });
    const { store, bot, trace } = await setup({ answer });
    await store.postFromMember({ userId: 'member', id: id(1), body: 'โพสต์ไม่ขึ้น โทร 0812345678 ได้' });
    await bot.respond(member);
    expect(trace).toHaveBeenCalledTimes(1);
    const event = trace.mock.calls[0]![0];
    expect(event).toEqual({ provider: 'mock', outcome: 'answered', language: 'th', handoff: false,
      replyChars: 'ตอนนี้ TikTok ส่งช้าค่ะ'.length, totalMs: expect.any(Number), stored: true,
      requests: [{ model: 'main-model', result: 'http_503', ms: 40 }, { model: 'backup-model', result: 'ok', ms: 900 }] });
    const line = JSON.stringify(event);
    for (const secret of ['member', 'โพสต์ไม่ขึ้น', '0812345678', 'ส่งช้าค่ะ']) expect(line).not.toContain(secret);
  });

  it('tells a model handoff, a blank reply, a failure and the daily limit apart', async () => {
    const handed = await setup({ answer: vi.fn<SupportBotProvider['answer']>(async () => ({ reply: 'ขอส่งต่อค่ะ', handoff: true })) });
    await handed.store.postFromMember({ userId: 'member', id: id(1), body: 'ขอคืนเงิน' });
    await handed.bot.respond(member);
    expect(handed.trace.mock.calls[0]![0]).toMatchObject({ outcome: 'handed_off', handoff: true });

    const blank = await setup({ answer: vi.fn<SupportBotProvider['answer']>(async () => ({ reply: ' \u0007 ', handoff: false })) });
    await blank.store.postFromMember({ userId: 'member', id: id(1), body: 'Hello' });
    await blank.bot.respond(member);
    expect(blank.trace.mock.calls[0]![0]).toMatchObject({ outcome: 'empty_reply', language: 'en', handoff: true });

    const failing = await setup({ answer: vi.fn<SupportBotProvider['answer']>(async () => { throw new Error('down'); }) });
    await failing.store.postFromMember({ userId: 'member', id: id(1), body: 'ช่วยด้วย' });
    await failing.bot.respond(member);
    expect(failing.trace.mock.calls[0]![0]).toMatchObject({ outcome: 'failed', handoff: true, stored: true,
      replyChars: botHandoffMessage.length });

    const capped = await setup();
    for (let n = 0; n <= maxBotRepliesPerDay; n += 1) {
      await capped.store.postFromMember({ userId: 'member', id: id(n * 2 + 1), body: `คำถาม ${n}` });
      await capped.bot.respond(member);
    }
    expect(capped.trace.mock.calls.at(-1)![0]).toMatchObject({ outcome: 'daily_limit', requests: [] });
    expect(capped.trace).toHaveBeenCalledTimes(maxBotRepliesPerDay + 1);
  });

  it('logs stored false when the member wrote again before the answer was saved', async () => {
    let store!: Awaited<ReturnType<typeof setup>>['store'];
    const answer = vi.fn<SupportBotProvider['answer']>(async () => {
      await store.postFromMember({ userId: 'member', id: id(2), body: 'อีกคำถาม' });
      return { reply: 'คำตอบเก่า', handoff: false };
    });
    const ready = await setup({ answer });
    store = ready.store;
    await store.postFromMember({ userId: 'member', id: id(1), body: 'คำถามแรก' });
    await ready.bot.respond(member);
    expect(ready.trace.mock.calls[0]![0]).toMatchObject({ outcome: 'answered', stored: false });
  });

  it('writes nothing while the switch is off', async () => {
    const { store, bot, trace } = await setup({ enabled: false });
    await store.postFromMember({ userId: 'member', id: id(1), body: 'โพสต์ไม่ขึ้น' });
    await bot.respond(member);
    expect(trace).not.toHaveBeenCalled();
  });

  it('prints the trace as one JSON line on stdout', () => {
    const info = vi.spyOn(console, 'info').mockImplementation(() => undefined);
    try {
      logSupportBotTrace({ provider: 'gemini', outcome: 'answered', language: 'th', handoff: false, replyChars: 12,
        totalMs: 950, stored: true, requests: [{ model: 'gemini-3.5-flash-lite', result: 'ok', ms: 940 }] });
      expect(info).toHaveBeenCalledWith('Support bot trace', JSON.stringify({ provider: 'gemini', outcome: 'answered',
        language: 'th', handoff: false, replyChars: 12, totalMs: 950, stored: true,
        requests: [{ model: 'gemini-3.5-flash-lite', result: 'ok', ms: 940 }] }));
    } finally {
      info.mockRestore();
    }
  });
});
