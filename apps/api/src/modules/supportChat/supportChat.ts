import { AdminError } from '../admin/trialAccess.js';
import { isSupportStickerId, type SupportStickerId } from './supportStickers.generated.js';

// One continuous support conversation per member, like a shop chat. A member
// message reopens a closed thread; replies come from the PostDee team or from
// Dot, the AI helper. Dot answers most messages; asking for a person flags the
// thread for the team without silencing Dot, since the team may be one person.
export const supportThreadStatuses = ['WAITING_TEAM', 'WAITING_MEMBER', 'CLOSED'] as const;
export type SupportThreadStatus = typeof supportThreadStatuses[number];
export type SupportSender = 'MEMBER' | 'TEAM' | 'BOT';
export const maxSupportMessageLength = 1000;
// Member messages allowed per rolling 24 hours, so one account cannot flood the inbox.
export const maxMemberMessagesPerDay = 100;
export const supportReadPageSize = 100;
export const supportAdminThreadMessages = 200;
export const supportThreadPageSize = 50;
// Member pictures allowed per rolling 24 hours; they also count as messages.
export const maxMemberImagesPerDay = 20;
// A typing signal shows the other side's dots for this long; the app and the
// admin console repeat it every few seconds while someone types.
export const supportTypingWindowMs = 8_000;
// Thread list previews for messages without text (the admin console is Thai).
export const supportStickerPreview = '[สติกเกอร์]';
export const supportImagePreview = '[รูปภาพ]';

export type SupportMessageKind = 'TEXT' | 'STICKER' | 'IMAGE';
// A picture as a message carries it. sha256 is of the stored bytes; expired
// means its file was deleted after the retention period.
export type SupportImageInfo = { id: string; contentType: string; width: number; height: number; sizeBytes: number;
  sha256: string; expired: boolean };
export type SupportImageRecord = { id: string; userId: string; messageId: string; storageKey: string; contentType: string;
  sizeBytes: number; width: number; height: number; sha256: string; createdAt: string; purgedAt: string | null };
export type NewSupportImage = Pick<SupportImageRecord, 'id' | 'storageKey' | 'contentType' | 'sizeBytes' | 'width' | 'height' | 'sha256'>;
// What a member message holds besides text; its body is then empty.
export type SupportAttachment = { kind: 'STICKER'; stickerId: string } | { kind: 'IMAGE'; image: NewSupportImage };
export type SupportMemberInput = { userId: string; id: string; body: string; attachment?: SupportAttachment };

export type SupportMessage = { id: string; userId: string; sender: SupportSender;
  // Administrator Firebase UID for team replies; never sent to members.
  authorId: string | null; body: string; createdAt: string;
  kind: SupportMessageKind; stickerId: string | null; image: SupportImageInfo | null };
export type SupportThread = { userId: string; status: SupportThreadStatus; lastSender: SupportSender;
  lastMessageId: string; lastPreview: string; lastMessageAt: string; createdAt: string; updatedAt: string;
  // Dot may answer this thread. Only an administrator's switch turns it off; closing turns it back on.
  botEnabled: boolean;
  // Someone asked for a person. The thread stays WAITING_TEAM through Dot's
  // replies until the team answers or closes it.
  teamRequested: boolean;
  // Last typing signal from each side; see isSupportTyping.
  memberTypingAt: string | null; teamTypingAt: string | null;
  email?: string; displayName?: string | null };
export type SupportMemberRead = { thread: SupportThread | null; messages: SupportMessage[]; cursor?: string };
export type SupportThreadPage = { rows: SupportThread[]; nextCursor?: string };
export type SupportChatStore = {
  readForMember: (userId: string, options: { after?: string }) => Promise<SupportMemberRead>;
  postFromMember: (input: SupportMemberInput) => Promise<SupportMessage>;
  // Internal receipt lets notification callers distinguish a new message from a retry,
  // and see whether it moved the thread into WAITING_TEAM (previousStatus; null = new
  // thread) and whether the in-app bot may answer it. Only meaningful when created.
  postFromMemberWithReceipt: (input: SupportMemberInput) => Promise<{
    message: SupportMessage; created: boolean; previousStatus: SupportThreadStatus | null; botEnabled: boolean }>;
  // Pending replies, not unread messages; independent of inbox filters or pages.
  countWaitingForTeam: () => Promise<number>;
  listThreads: (options: { status?: SupportThreadStatus; query?: string; cursor?: string }) => Promise<SupportThreadPage>;
  readThread: (userId: string) => Promise<{ thread: SupportThread; messages: SupportMessage[]; hasEarlier: boolean } | null>;
  // `created` is false when a retried reply already landed, so callers notify once.
  replyAsTeam: (input: { userId: string; id: string; actorId: string; body: string }) => Promise<{ message: SupportMessage; created: boolean }>;
  close: (input: { userId: string; lastMessageId: string }) => Promise<SupportThread>;
  // Stores Dot's reply only if `triggerMessageId` is still the newest message
  // and the thread's bot is on; returns null when the conversation moved on.
  replyAsBot: (input: { userId: string; id: string; body: string; handoff: boolean; triggerMessageId: string }) => Promise<SupportMessage | null>;
  // The member asked for a person: the thread waits for the team; Dot keeps helping.
  requestTeam: (userId: string) => Promise<SupportThread>;
  setBotEnabled: (input: { userId: string; enabled: boolean }) => Promise<SupportThread>;
  countSince: (input: { userId: string; sender: SupportSender; since: Date }) => Promise<number>;
  // Any member's message by id, so a retried picture can be answered before
  // its file is stored again.
  findMessage: (id: string) => Promise<SupportMessage | null>;
  countMemberImagesSince: (input: { userId: string; since: Date }) => Promise<number>;
  // Records a typing signal now; a missing thread is ignored.
  setTyping: (input: { userId: string; side: 'MEMBER' | 'TEAM' }) => Promise<void>;
  // The thread row alone, for the admin console's frequent state check.
  readThreadState: (userId: string) => Promise<SupportThread | null>;
  readImage: (input: { userId: string; imageId: string }) => Promise<SupportImageRecord | null>;
  // Pictures sent before `before` whose file is not yet deleted, oldest first.
  listImagesToPurge: (input: { before: Date; limit: number }) => Promise<SupportImageRecord[]>;
  markImagePurged: (input: { id: string }) => Promise<void>;
  // Used by account deletion. Optional because the Prisma store relies on the User cascade.
  deleteAllForUser?: (userId: string) => Promise<void>;
};
export class SupportChatError extends Error {
  constructor(readonly code: string, readonly status = 409) { super(code); }
}

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
export const readSupportMessageId = (value: unknown) => {
  if (typeof value !== 'string' || !uuidPattern.test(value)) throw new SupportChatError('SUPPORT_MESSAGE_INVALID', 400);
  return value.toLowerCase();
};
// Keeps newlines (normalized to \n) and rejects every other control character.
export const readSupportMessageBody = (value: unknown) => {
  if (typeof value !== 'string') throw new SupportChatError('SUPPORT_MESSAGE_INVALID', 400);
  const body = value.replace(/\r\n?/g, '\n').trim();
  // eslint-disable-next-line no-control-regex -- rejects control characters in support messages
  if (!body || body.length > maxSupportMessageLength || /[\x00-\x09\x0b-\x1f\x7f]/.test(body)) {
    throw new SupportChatError('SUPPORT_MESSAGE_INVALID', 400);
  }
  return body;
};
export const supportPreview = (body: string, kind: SupportMessageKind = 'TEXT') =>
  kind === 'STICKER' ? supportStickerPreview : kind === 'IMAGE' ? supportImagePreview : body.replace(/\s+/g, ' ').slice(0, 120);
export const isSupportTyping = (at: string | null | undefined, now: Date) => {
  const time = at ? Date.parse(at) : Number.NaN;
  return Number.isFinite(time) && now.getTime() - time < supportTypingWindowMs && time <= now.getTime() + 1_000;
};
export const supportMessageCursor = (message: Pick<SupportMessage, 'createdAt' | 'id'>) =>
  Buffer.from(JSON.stringify([message.createdAt, message.id])).toString('base64url');
export const readSupportCursor = (cursor: string | undefined, invalid: () => Error) => {
  if (cursor === undefined) return;
  try {
    const [time, id] = JSON.parse(Buffer.from(cursor, 'base64url').toString('utf8')) as unknown[];
    if (typeof time !== 'string' || typeof id !== 'string' || !id || id.length > 128 || new Date(time).toISOString() !== time) throw new Error();
    return { time: new Date(time), id };
  } catch { throw invalid(); }
};
export const readMemberCursor = (cursor?: string) =>
  readSupportCursor(cursor, () => new SupportChatError('SUPPORT_CURSOR_INVALID', 400));
export const readAdminThreadCursor = (cursor?: string) =>
  readSupportCursor(cursor, () => new AdminError('ADMIN_FILTER_INVALID', 400));
export const supportThreadCursor = (thread: Pick<SupportThread, 'lastMessageAt' | 'userId'>) =>
  supportMessageCursor({ createdAt: thread.lastMessageAt, id: thread.userId });
// What a retried send must match: the same kind, text, sticker or picture bytes.
export type SupportReplayKey = Pick<SupportMessage, 'userId' | 'sender' | 'body'> & {
  kind?: SupportMessageKind; stickerId?: string | null; imageSha256?: string | null };
export const supportReplayKey = ({ userId, body, attachment }: SupportMemberInput, sender: SupportSender = 'MEMBER'): SupportReplayKey =>
  ({ userId, sender, body, kind: attachment?.kind ?? 'TEXT', stickerId: attachment?.kind === 'STICKER' ? attachment.stickerId : null,
    imageSha256: attachment?.kind === 'IMAGE' ? attachment.image.sha256 : null });
// A retried send returns the stored message; a reused id with other content is a conflict.
export const replaySupportMessage = (existing: SupportMessage, expected: SupportReplayKey) => {
  if (existing.userId !== expected.userId || existing.sender !== expected.sender || existing.body !== expected.body ||
      existing.kind !== (expected.kind ?? 'TEXT') || existing.stickerId !== (expected.stickerId ?? null) ||
      (existing.image?.sha256 ?? null) !== (expected.imageSha256 ?? null)) {
    throw new SupportChatError('SUPPORT_MESSAGE_CONFLICT');
  }
  return existing;
};
// Each message in a thread is stamped at least 1 ms after the one before it.
// Times keep milliseconds and ties sort by the random message id, so a reply
// stored in the same millisecond as the message it answers (Dot can be that
// fast) could otherwise sort before it and be skipped by a poll whose cursor
// already passed the question.
export const nextSupportMessageTime = (time: Date, lastMessageAt?: Date | string) => {
  const floor = lastMessageAt === undefined ? undefined : new Date(lastMessageAt).getTime() + 1;
  return floor !== undefined && time.getTime() < floor ? new Date(floor) : time;
};
// Stand-in text members receive as `body` for a sticker or a picture, whose
// stored body is empty. App builds from before stickers and pictures draw only
// `body` and would show an empty bubble; apps that read `kind` ignore it for
// these kinds. Emoji, because the request does not say the member's language.
export const supportStickerStandIns: Record<SupportStickerId, string> = {
  hello: '👋', thanks: '🙏', ok: '👌', waiting: '⏳', problem: '😥', question: '❓', please: '🥺', yay: '🎉'
};
export const supportStickerStandInFallback = '💬';
export const supportImageStandIn = '📷';
export const supportStickerStandIn = (stickerId: string | null) =>
  stickerId && isSupportStickerId(stickerId) ? supportStickerStandIns[stickerId] : supportStickerStandInFallback;
const memberBody = (message: SupportMessage) =>
  message.kind === 'STICKER' ? supportStickerStandIn(message.stickerId)
    : message.kind === 'IMAGE' ? supportImageStandIn : message.body;
// Text messages keep the shape installed apps read; `kind` is new. Only the
// member's view gets the stand-in; stores, replays and the admin console keep the empty body.
export const memberMessageView = (message: SupportMessage) =>
  ({ id: message.id, sender: message.sender, body: memberBody(message), kind: message.kind,
    ...(message.kind === 'STICKER' && message.stickerId ? { sticker: message.stickerId } : {}),
    ...(message.kind === 'IMAGE' && message.image ? { image: { id: message.image.id, width: message.image.width,
      height: message.image.height, expired: message.image.expired } } : {}),
    createdAt: message.createdAt });

const after = (a: { createdAt: string; id: string }, b: { time: Date; id: string }) =>
  a.createdAt > b.time.toISOString() || (a.createdAt === b.time.toISOString() && a.id > b.id);
const oldestFirst = (a: SupportMessage, b: SupportMessage) => a.createdAt.localeCompare(b.createdAt) || a.id.localeCompare(b.id);

export const createMemorySupportChatStore = ({ now = () => new Date() }: { now?: () => Date } = {}): SupportChatStore => {
  const threads = new Map<string, SupportThread>();
  const messages = new Map<string, SupportMessage>();
  const images = new Map<string, SupportImageRecord>();
  const threadMessages = (userId: string) => [...messages.values()].filter(m => m.userId === userId).sort(oldestFirst);
  // Messages keep the picture's current expiry, like a database join.
  const withImage = (message: SupportMessage): SupportMessage => {
    const image = message.image ? images.get(message.image.id) : undefined;
    return structuredClone(image ? { ...message, image: { ...message.image!, expired: image.purgedAt !== null } } : message);
  };
  const append = (input: Omit<SupportMessage, 'createdAt'>, time: Date, status: SupportThreadStatus, teamRequested?: boolean) => {
    const previous = threads.get(input.userId);
    const message = { ...input, createdAt: nextSupportMessageTime(time, previous?.lastMessageAt).toISOString() };
    messages.set(message.id, message);
    threads.set(message.userId, { userId: message.userId, status, lastSender: message.sender, lastMessageId: message.id,
      lastPreview: supportPreview(message.body, message.kind), lastMessageAt: message.createdAt,
      createdAt: previous?.createdAt ?? message.createdAt, updatedAt: message.createdAt,
      botEnabled: previous?.botEnabled ?? true, teamRequested: teamRequested ?? previous?.teamRequested ?? false,
      // A sent message ends its sender's typing signal.
      memberTypingAt: message.sender === 'MEMBER' ? null : previous?.memberTypingAt ?? null,
      teamTypingAt: message.sender === 'TEAM' ? null : previous?.teamTypingAt ?? null });
    return withImage(message);
  };
  const update = (userId: string, change: Partial<SupportThread>) => {
    const thread = threads.get(userId);
    if (!thread) throw new SupportChatError('SUPPORT_THREAD_NOT_FOUND', 404);
    const next = { ...thread, ...change, updatedAt: now().toISOString() };
    threads.set(userId, next);
    return structuredClone(next);
  };
  const text = { kind: 'TEXT' as const, stickerId: null, image: null };
  const postFromMemberWithReceipt: SupportChatStore['postFromMemberWithReceipt'] = async input => {
    const { userId, id, body, attachment } = input;
    const existing = messages.get(id);
    const previous = threads.get(userId);
    const before = { previousStatus: previous?.status ?? null, botEnabled: previous?.botEnabled ?? true };
    if (existing) return { message: withImage(replaySupportMessage(existing, supportReplayKey(input))), created: false, ...before };
    const time = now();
    const since = new Date(time.getTime() - 86400000).toISOString();
    if (threadMessages(userId).filter(m => m.sender === 'MEMBER' && m.createdAt > since).length >= maxMemberMessagesPerDay) {
      throw new SupportChatError('SUPPORT_MESSAGE_LIMIT', 429);
    }
    if (attachment?.kind === 'IMAGE' &&
        [...images.values()].filter(image => image.userId === userId && image.createdAt > since).length >= maxMemberImagesPerDay) {
      throw new SupportChatError('SUPPORT_IMAGE_LIMIT', 429);
    }
    const content = attachment?.kind === 'STICKER' ? { kind: 'STICKER' as const, stickerId: attachment.stickerId, image: null }
      : attachment?.kind === 'IMAGE' ? { kind: 'IMAGE' as const, stickerId: null,
        image: { id: attachment.image.id, contentType: attachment.image.contentType, width: attachment.image.width,
          height: attachment.image.height, sizeBytes: attachment.image.sizeBytes, sha256: attachment.image.sha256, expired: false } }
        : text;
    const message = append({ id, userId, sender: 'MEMBER', authorId: null, body, ...content }, time, 'WAITING_TEAM');
    if (attachment?.kind === 'IMAGE') {
      images.set(attachment.image.id, { ...attachment.image, userId, messageId: id, createdAt: message.createdAt, purgedAt: null });
    }
    return { message, created: true, ...before };
  };
  return {
    readForMember: async (userId, options) => {
      const cursor = readMemberCursor(options.after);
      const all = threadMessages(userId);
      const page = cursor ? all.filter(m => after(m, cursor)).slice(0, supportReadPageSize) : all.slice(-supportReadPageSize);
      const last = page.at(-1);
      return structuredClone({ thread: threads.get(userId) ?? null, messages: page.map(withImage),
        ...(last ? { cursor: supportMessageCursor(last) } : options.after ? { cursor: options.after } : {}) });
    },
    postFromMember: async input => (await postFromMemberWithReceipt(input)).message,
    postFromMemberWithReceipt,
    countWaitingForTeam: async () => [...threads.values()].filter(thread => thread.status === 'WAITING_TEAM').length,
    listThreads: async ({ status, query, cursor }) => {
      const before = readAdminThreadCursor(cursor);
      const text = query?.trim().toLowerCase();
      const rows = [...threads.values()]
        .filter(t => (!status || t.status === status) && (!text || t.userId.toLowerCase().includes(text)))
        .sort((a, b) => b.lastMessageAt.localeCompare(a.lastMessageAt) || b.userId.localeCompare(a.userId))
        .filter(t => !before || t.lastMessageAt < before.time.toISOString() ||
          (t.lastMessageAt === before.time.toISOString() && t.userId < before.id));
      const page = rows.slice(0, supportThreadPageSize);
      return structuredClone({ rows: page,
        ...(rows.length > supportThreadPageSize ? { nextCursor: supportThreadCursor(page.at(-1)!) } : {}) });
    },
    readThread: async userId => {
      const thread = threads.get(userId);
      if (!thread) return null;
      const all = threadMessages(userId);
      return structuredClone({ thread, messages: all.slice(-supportAdminThreadMessages).map(withImage),
        hasEarlier: all.length > supportAdminThreadMessages });
    },
    replyAsTeam: async ({ userId, id, actorId, body }) => {
      const existing = messages.get(id);
      if (existing) return { message: withImage(replaySupportMessage(existing, { userId, sender: 'TEAM', body })), created: false };
      if (!threads.has(userId)) throw new AdminError('ADMIN_SUPPORT_THREAD_NOT_FOUND', 404);
      return { message: append({ id, userId, sender: 'TEAM', authorId: actorId, body, ...text }, now(), 'WAITING_MEMBER', false), created: true };
    },
    close: async ({ userId, lastMessageId }) => {
      const thread = threads.get(userId);
      if (!thread) throw new AdminError('ADMIN_SUPPORT_THREAD_NOT_FOUND', 404);
      if (thread.lastMessageId !== lastMessageId) throw new AdminError('ADMIN_SUPPORT_THREAD_CHANGED');
      return update(userId, { status: 'CLOSED', botEnabled: true, teamRequested: false });
    },
    replyAsBot: async ({ userId, id, body, handoff, triggerMessageId }) => {
      const thread = threads.get(userId);
      if (!thread || !thread.botEnabled || thread.lastMessageId !== triggerMessageId || messages.has(id)) return null;
      const teamRequested = handoff || thread.teamRequested;
      return append({ id, userId, sender: 'BOT', authorId: null, body, ...text }, now(),
        teamRequested ? 'WAITING_TEAM' : 'WAITING_MEMBER', teamRequested);
    },
    requestTeam: async userId => update(userId, { status: 'WAITING_TEAM', teamRequested: true }),
    setBotEnabled: async ({ userId, enabled }) => {
      if (!threads.has(userId)) throw new AdminError('ADMIN_SUPPORT_THREAD_NOT_FOUND', 404);
      return update(userId, { botEnabled: enabled });
    },
    countSince: async ({ userId, sender, since }) =>
      threadMessages(userId).filter(m => m.sender === sender && m.createdAt > since.toISOString()).length,
    findMessage: async id => { const message = messages.get(id); return message ? withImage(message) : null; },
    countMemberImagesSince: async ({ userId, since }) =>
      [...images.values()].filter(image => image.userId === userId && image.createdAt > since.toISOString()).length,
    // The signal does not touch updatedAt, so it never reorders the inbox.
    setTyping: async ({ userId, side }) => {
      const thread = threads.get(userId);
      if (thread) threads.set(userId, { ...thread, [side === 'MEMBER' ? 'memberTypingAt' : 'teamTypingAt']: now().toISOString() });
    },
    readThreadState: async userId => structuredClone(threads.get(userId) ?? null),
    readImage: async ({ userId, imageId }) => {
      const image = images.get(imageId);
      return image && image.userId === userId ? structuredClone(image) : null;
    },
    listImagesToPurge: async ({ before, limit }) => structuredClone([...images.values()]
      .filter(image => image.purgedAt === null && image.createdAt < before.toISOString())
      .sort((a, b) => a.createdAt.localeCompare(b.createdAt) || a.id.localeCompare(b.id)).slice(0, limit)),
    markImagePurged: async ({ id }) => {
      const image = images.get(id);
      if (image && image.purgedAt === null) images.set(id, { ...image, purgedAt: now().toISOString() });
    },
    deleteAllForUser: async userId => {
      threads.delete(userId);
      for (const [id, message] of messages) if (message.userId === userId) messages.delete(id);
      for (const [id, image] of images) if (image.userId === userId) images.delete(id);
    }
  };
};
