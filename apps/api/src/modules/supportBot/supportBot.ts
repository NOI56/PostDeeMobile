import { randomUUID } from 'node:crypto';
import type { PrismaClient } from '@prisma/client';
import type { RunWithActiveOwner } from '../account/ownerOperationQueue.js';
import type { AuthUser } from '../auth/authTypes.js';
import type { DeviceTokenStore } from '../devices/deviceTokenStore.js';
import { normalizeAppLanguage, type AppLanguage } from '../shared/appLanguage.js';
import { maxSupportMessageLength, type SupportChatStore, type SupportMessage } from '../supportChat/supportChat.js';
import { scrubSupportText, type SupportBotContext } from './supportBotKnowledge.js';
import type { SupportBotAnswer, SupportBotProvider, SupportBotRequestTrace } from './supportBotProvider.js';

// Dot is the helper's name in code and docs. Members see it as น้องดี in Thai
// and Dee in other languages (owner, 2026-12-09).
// Dot replies allowed per member per rolling 24 hours; after that the thread
// goes to the team once, without calling the model, which also caps cost.
export const maxBotRepliesPerDay = 20;
export const botConversationTurns = 20;
export const botHandoffMessage = 'ขออภัยค่ะ ตอนนี้น้องดีตอบเรื่องนี้ไม่ได้ ส่งเรื่องให้ทีมงาน PostDee แล้ว '
  + 'ทีมงานจะตอบในแชทนี้โดยเร็วที่สุด และแจ้งเตือนเมื่อมีคำตอบค่ะ';
export const botLimitMessage = 'วันนี้น้องดีตอบครบจำนวนแล้วค่ะ ส่งเรื่องให้ทีมงาน PostDee แล้ว '
  + 'ทีมงานจะตอบในแชทนี้โดยเร็วที่สุด และแจ้งเตือนเมื่อมีคำตอบค่ะ';
// The fixed notices (model failure or blank reply, and the daily limit) in
// every interface language. Never name the AI provider or model.
export const supportBotNotices: Readonly<Record<AppLanguage, { handoff: string; limit: string }>> = {
  th: { handoff: botHandoffMessage, limit: botLimitMessage },
  en: {
    handoff: 'Dee cannot answer this right now. Your request has been sent to the PostDee team. '
      + 'The team will reply in this chat as soon as possible, and you will be notified.',
    limit: 'Dee has reached today’s reply limit. Your request has been sent to the PostDee team. '
      + 'The team will reply in this chat as soon as possible, and you will be notified.'
  },
  vi: {
    handoff: 'Xin lỗi, Dee chưa thể trả lời câu hỏi này lúc này. Yêu cầu của bạn đã được gửi đến đội ngũ PostDee. '
      + 'Đội ngũ sẽ trả lời trong cuộc trò chuyện này sớm nhất có thể và bạn sẽ nhận được thông báo.',
    limit: 'Hôm nay Dee đã trả lời đủ số lượt cho phép. Yêu cầu của bạn đã được gửi đến đội ngũ PostDee. '
      + 'Đội ngũ sẽ trả lời trong cuộc trò chuyện này sớm nhất có thể và bạn sẽ nhận được thông báo.'
  },
  tl: {
    handoff: 'Pasensya na, hindi pa ito masagot ni Dee ngayon. Naipadala na ang request mo sa PostDee team. '
      + 'Sasagot ang team sa chat na ito sa lalong madaling panahon, at aabisuhan ka.',
    limit: 'Naabot na ni Dee ang limit ng mga sagot para sa araw na ito. Naipadala na ang request mo sa PostDee team. '
      + 'Sasagot ang team sa chat na ito sa lalong madaling panahon, at aabisuhan ka.'
  },
  ja: {
    handoff: '申し訳ありません。Deeは今この内容にお答えできません。お問い合わせをPostDeeチームに送りました。'
      + 'チームができるだけ早くこのチャットで返信し、返信があればお知らせします。',
    limit: 'Deeは本日の返信数の上限に達しました。お問い合わせをPostDeeチームに送りました。'
      + 'チームができるだけ早くこのチャットで返信し、返信があればお知らせします。'
  },
  es: {
    handoff: 'Dee no puede responder esto en este momento. Enviamos tu solicitud al equipo de PostDee. '
      + 'El equipo te responderá en este chat lo antes posible y recibirás una notificación.',
    limit: 'Dee alcanzó el límite de respuestas de hoy. Enviamos tu solicitud al equipo de PostDee. '
      + 'El equipo te responderá en este chat lo antes posible y recibirás una notificación.'
  },
  pt: {
    handoff: 'Dee não consegue responder a isso agora. Sua solicitação foi enviada para a equipe PostDee. '
      + 'A equipe vai responder neste chat o mais rápido possível, e você receberá uma notificação.',
    limit: 'Dee atingiu o limite de respostas de hoje. Sua solicitação foi enviada para a equipe PostDee. '
      + 'A equipe vai responder neste chat o mais rápido possível, e você receberá uma notificação.'
  }
};

/**
 * The interface language a member's app registered for push messages
 * (DeviceToken.language): the newest device that sent one. A device from an
 * old build registered without a language and always used Thai, as push
 * messages assume. Null without any device (the bot then reads the message).
 */
export const createDeviceLanguageReader = (deviceTokenStore: Pick<DeviceTokenStore, 'listForUser'>) =>
  async (userId: string): Promise<AppLanguage | null> => {
    const devices = await deviceTokenStore.listForUser(userId);
    if (devices.length === 0) return null;
    const newest = devices.filter((device) => device.language !== null && device.language !== undefined)
      .sort((left, right) => Date.parse(right.updatedAt) - Date.parse(left.updatedAt))[0];
    return newest ? normalizeAppLanguage(newest.language) : 'th';
  };

export type SupportBotSettings = { enabled: boolean; updatedBy: string | null; updatedAt: string | null };
export type SupportBotSettingsStore = {
  read: () => Promise<SupportBotSettings>;
  set: (input: { enabled: boolean; actorId: string }) => Promise<SupportBotSettings>;
};
const off: SupportBotSettings = { enabled: false, updatedBy: null, updatedAt: null };

export const createMemorySupportBotSettingsStore = ({ now = () => new Date() }: { now?: () => Date } = {}): SupportBotSettingsStore => {
  let current = off;
  return {
    read: async () => ({ ...current }),
    set: async ({ enabled, actorId }) => ({ ...(current = { enabled, updatedBy: actorId, updatedAt: now().toISOString() }) })
  };
};
export const createPrismaSupportBotSettingsStore = (prisma: Pick<PrismaClient, 'supportBotSetting'>,
  now: () => Date = () => new Date()): SupportBotSettingsStore => {
  const map = (row: { enabled: boolean; updatedBy: string; updatedAt: Date } | null): SupportBotSettings =>
    row ? { enabled: row.enabled, updatedBy: row.updatedBy, updatedAt: row.updatedAt.toISOString() } : off;
  return {
    read: async () => map(await prisma.supportBotSetting.findUnique({ where: { id: 'global' } })),
    set: async ({ enabled, actorId }) => {
      const data = { enabled, updatedBy: actorId, updatedAt: now() };
      return map(await prisma.supportBotSetting.upsert({ where: { id: 'global' }, create: { id: 'global', ...data }, update: data }));
    }
  };
};
// Member polls read the switch every few seconds; a short cache keeps that off
// the database. Turning Dot off takes effect here immediately.
export const cacheSupportBotSettings = (store: SupportBotSettingsStore,
  { ttlMs = 10_000, now = Date.now }: { ttlMs?: number; now?: () => number } = {}): SupportBotSettingsStore => {
  let cached: { value: SupportBotSettings; at: number } | undefined;
  return {
    read: async () => {
      if (cached && now() - cached.at < ttlMs) return { ...cached.value };
      const value = await store.read();
      cached = { value, at: now() };
      return { ...value };
    },
    set: async input => {
      const value = await store.set(input);
      cached = { value, at: now() };
      return { ...value };
    }
  };
};

// Trims and removes control characters from a model reply.
const cleanBotReply = (reply: string) => reply.replace(/\r\n?/g, '\n')
  // eslint-disable-next-line no-control-regex -- strips control characters from bot answers
  .replace(/[\x00-\x09\x0b-\x1f\x7f]/g, '')
  .replace(/\n{3,}/g, '\n\n').trim();

// Cleans the reply and fits the chat's message limit; an empty reply becomes
// a handoff so the member is never left with nothing.
export const normalizeBotAnswer = (answer: SupportBotAnswer, language: AppLanguage = 'th'): SupportBotAnswer => {
  const reply = cleanBotReply(answer.reply);
  if (!reply) return { reply: supportBotNotices[language].handoff, handoff: true };
  return { reply: reply.length > maxSupportMessageLength ? `${reply.slice(0, maxSupportMessageLength - 1)}…` : reply,
    handoff: answer.handoff };
};

// Dot never receives a picture: the model only learns that one was sent.
const botTranscriptText = (message: SupportMessage) =>
  message.kind === 'STICKER' ? `[sticker: ${message.stickerId ?? 'unknown'}]`
    : message.kind === 'IMAGE' ? '[The member sent a picture. Only the PostDee team can see pictures.]'
      : scrubSupportText(message.body);

/**
 * One operations-log line per Dot answer: how it ended, how long it took and
 * every model request. Never holds the member id, message or reply text.
 * `answered` and `handed_off` are model replies; `empty_reply` (blank model
 * reply), `failed` (every model failed) and `daily_limit` send a fixed notice
 * and hand off. `stored` is false when the member wrote again meanwhile.
 */
export type SupportBotTraceOutcome = 'answered' | 'handed_off' | 'empty_reply' | 'failed' | 'daily_limit';
export type SupportBotTrace = {
  provider: SupportBotProvider['kind']; outcome: SupportBotTraceOutcome; language: AppLanguage; handoff: boolean;
  replyChars: number; totalMs: number; stored: boolean; requests: SupportBotRequestTrace[];
};
export const logSupportBotTrace = (event: SupportBotTrace) => {
  console.info('Support bot trace', JSON.stringify(event));
};

export type SupportBot = { respond: (member: AuthUser) => Promise<void> };
export const createSupportBot = ({ store, settings, provider, loadContext, runWithOwner, now = () => new Date(),
  newId = randomUUID, trace = logSupportBotTrace, clock = Date.now, readMemberLanguage }: {
  store: SupportChatStore; settings: SupportBotSettingsStore; provider?: SupportBotProvider;
  loadContext: (member: AuthUser) => Promise<Omit<SupportBotContext, 'teamAlreadyNotified'>>;
  runWithOwner?: RunWithActiveOwner; now?: () => Date; newId?: () => string;
  trace?: (event: SupportBotTrace) => void; clock?: () => number;
  // The member's interface language as the server stores it
  // (createDeviceLanguageReader); null or a failed read falls back to the
  // newest written message.
  readMemberLanguage?: (userId: string) => Promise<AppLanguage | null>;
}): SupportBot => ({
  respond: async member => {
    if (!provider || !(await settings.read()).enabled) return;
    const read = await store.readThread(member.id);
    const thread = read?.thread;
    if (!read || !thread || !thread.botEnabled || thread.lastSender !== 'MEMBER') return;
    // The language only picks the fixed notices. Do not translate customer
    // messages or change the model's normal answers. Without a stored
    // interface language, Thai letters in the newest written member message
    // mean Thai (a sticker or picture has no words), else English.
    const latest = read.messages.find(message => message.id === thread.lastMessageId);
    const latestMemberMessage = latest && latest.kind !== 'TEXT'
      ? [...read.messages].reverse().find(message => message.sender === 'MEMBER' && message.kind === 'TEXT')?.body ?? ''
      : latest?.body ?? thread.lastPreview;
    const storedLanguage = readMemberLanguage ? await readMemberLanguage(member.id).catch(() => null) : null;
    const language: AppLanguage = storedLanguage ?? (/[\u0E00-\u0E7F]/.test(latestMemberMessage) ? 'th' : 'en');
    const startedAt = clock();
    const requests: SupportBotRequestTrace[] = [];
    let outcome: SupportBotTraceOutcome;
    let answer: SupportBotAnswer;
    const since = new Date(now().getTime() - 86400000);
    if (await store.countSince({ userId: member.id, sender: 'BOT', since }) >= maxBotRepliesPerDay) {
      // Tell the member once; later messages simply wait for the team.
      if (thread.teamRequested) return;
      outcome = 'daily_limit';
      answer = { reply: supportBotNotices[language].limit, handoff: true };
    } else {
      try {
        const conversation = read.messages.slice(-botConversationTurns)
          .map(message => ({ sender: message.sender, body: botTranscriptText(message) }));
        const context = { ...await loadContext(member), teamAlreadyNotified: thread.teamRequested };
        const raw = await provider.answer({ conversation, context, onRequest: request => { requests.push(request); } });
        answer = normalizeBotAnswer(raw, language);
        outcome = !cleanBotReply(raw.reply) ? 'empty_reply' : answer.handoff ? 'handed_off' : 'answered';
      } catch {
        outcome = 'failed';
        answer = { reply: supportBotNotices[language].handoff, handoff: true };
      }
    }
    // Only the write holds the owner lifetime, so account deletion never waits on the model.
    const write = () => store.replyAsBot({ userId: member.id, id: newId(), body: answer.reply,
      handoff: answer.handoff, triggerMessageId: thread.lastMessageId });
    let stored = false;
    try {
      stored = (await (runWithOwner ? runWithOwner(member.id, write) : write())) !== null;
    } finally {
      trace({ provider: provider.kind, outcome, language, handoff: answer.handoff, replyChars: answer.reply.length,
        totalMs: Math.max(0, clock() - startedAt), stored, requests });
    }
  }
});

/**
 * Runs Dot after a member message without delaying the send. One reply runs
 * per member at a time; messages sent meanwhile trigger one more pass that
 * answers the newest message with the whole conversation.
 */
export const createSupportBotScheduler = (bot: SupportBot, { onError }: { onError?: (error: unknown) => void } = {}) => {
  const running = new Map<string, Promise<void>>();
  const again = new Map<string, AuthUser>();
  const run = async (member: AuthUser) => {
    let next: AuthUser | undefined = member;
    while (next) {
      again.delete(member.id);
      try { await bot.respond(next); } catch (error) { onError?.(error); }
      next = again.get(member.id);
    }
    running.delete(member.id);
  };
  return {
    schedule: (member: AuthUser) => {
      if (running.has(member.id)) { again.set(member.id, member); return; }
      running.set(member.id, run(member));
    },
    // Tests and shutdown wait for in-flight replies.
    drain: async () => { while (running.size) await Promise.all([...running.values()]); }
  };
};
