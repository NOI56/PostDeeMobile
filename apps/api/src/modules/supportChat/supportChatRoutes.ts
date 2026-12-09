import express, { type RequestHandler, type Response, type Router } from 'express';
import { readAuthUser, type AuthUser } from '../auth/authTypes.js';
import type { UserStore } from '../users/userStore.js';
import {
  SupportChatError, isSupportTyping, maxMemberImagesPerDay, memberMessageView, readSupportMessageBody, readSupportMessageId,
  replaySupportMessage, supportReplayKey, type SupportAttachment, type SupportChatStore, type SupportMessage, type SupportThread
} from './supportChat.js';
import { supportEmail, type SupportChatAccess } from './supportChatAccess.js';
import { readSupportImage, supportImageContentTypes, supportImageMaxBytes } from './supportImage.js';
import type { SupportImageFiles } from './supportImageFiles.js';
import { isSupportStickerId } from './supportStickers.generated.js';

const messages: Record<string, string> = {
  SUPPORT_MESSAGE_INVALID: 'Write a message of 1-1000 characters.',
  SUPPORT_MESSAGE_CONFLICT: 'This message id was already used for another message.',
  SUPPORT_MESSAGE_LIMIT: 'Too many support messages today. Please wait for the team to reply.',
  SUPPORT_CURSOR_INVALID: 'The chat position is invalid. Reload the chat.',
  SUPPORT_THREAD_NOT_FOUND: 'Send a message first.',
  SUPPORT_STICKER_INVALID: 'Choose one of the stickers in the app.',
  SUPPORT_IMAGE_INVALID: 'Send a JPEG, PNG or WebP picture. Videos and other files are not accepted.',
  SUPPORT_IMAGE_TOO_LARGE: 'The picture is larger than 1 MB.',
  SUPPORT_IMAGE_LIMIT: 'Too many pictures today. Please wait for the team to reply.',
  SUPPORT_IMAGE_NOT_FOUND: 'Picture not found.',
  SUPPORT_IMAGE_EXPIRED: 'This picture was deleted after the storage period.',
  SUPPORT_IMAGES_UNAVAILABLE: 'Pictures cannot be sent right now. Please try again later.',
  // Thai on purpose: builds from before 2026-12-09 show a Thai server message
  // as it is, and know nothing else about this rule.
  SUPPORT_CHAT_PAID_PLAN_REQUIRED: `แชทกับทีมงานใช้ได้ในแพ็กเกจที่ชำระเงิน แพ็กเกจฟรีติดต่อทีมงานทางอีเมล ${supportEmail}`
};
const sendError = (response: Response, error: unknown) => {
  if (!(error instanceof SupportChatError)) throw error;
  response.status(error.status).json({ status: 'error', code: error.code, message: messages[error.code] ?? 'Support chat request failed.' });
};

const threadView = (thread: SupportThread, now: Date) => ({ status: thread.status, lastMessageAt: thread.lastMessageAt,
  botEnabled: thread.botEnabled, teamRequested: thread.teamRequested,
  // A team member is typing a reply in the admin console right now.
  teamTyping: isSupportTyping(thread.teamTypingAt, now) });
// The picture body is read raw; any other content type leaves no Buffer and is refused.
const readPictureBody = express.raw({ type: [...supportImageContentTypes], limit: supportImageMaxBytes });
const pictureBody: RequestHandler = (request, response, next) => readPictureBody(request, response, error => {
  if (!error) { next(); return; }
  const tooLarge = (error as { type?: string }).type === 'entity.too.large';
  sendError(response, new SupportChatError(tooLarge ? 'SUPPORT_IMAGE_TOO_LARGE' : 'SUPPORT_IMAGE_INVALID', tooLarge ? 413 : 400));
});
const imageIdPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/**
 * Registers the member side of the support chat: `GET /support/chat` reads
 * the member's own conversation (only messages after `after` when polling),
 * `POST /support/chat/messages` sends one text or sticker message with a
 * client-made id, `POST /support/chat/images?id=` sends one picture (the raw
 * JPEG, PNG or WebP bytes), `GET /support/chat/images/:imageId` shows the
 * member's own picture, `POST /support/chat/typing` says the member is typing,
 * and `POST /support/chat/handoff` asks for a person instead of Dot. With
 * [chatAccess], a member it refuses (the free plan) can still read the chat
 * but every writing route answers 403 SUPPORT_CHAT_PAID_PLAN_REQUIRED.
 */
export const registerSupportChatRoutes = (router: Router, authMiddleware: RequestHandler,
  { store, userStore, sendRateLimit, typingRateLimit, bot, notifySupportTeam, images, chatAccess, now = () => new Date() }: {
    store: SupportChatStore; userStore: UserStore; sendRateLimit?: RequestHandler; typingRateLimit?: RequestHandler;
    notifySupportTeam?: () => Promise<void>;
    // Who may write in the chat; everyone when it is not given.
    chatAccess?: SupportChatAccess;
    // Dot, when configured: whether it answers now, and the hook that wakes it.
    bot?: { available: () => Promise<boolean>; onMemberMessage: (member: AuthUser) => void };
    // Where pictures are kept; without it pictures are refused.
    images?: SupportImageFiles; now?: () => Date }) => {
  const botAvailable = async () => { try { return await bot?.available() ?? false; } catch { return false; } };
  const canWrite = async (member: AuthUser) => chatAccess ? chatAccess(member) : true;
  const requireWrite = async (member: AuthUser) => {
    if (!(await canWrite(member))) throw new SupportChatError('SUPPORT_CHAT_PAID_PLAN_REQUIRED', 403);
  };
  const sendLimit = sendRateLimit ? [sendRateLimit] : [];
  // Answers the send, then wakes Dot and alerts the team after the response.
  const finishMemberSend = (response: Response, authUser: AuthUser, userId: string,
    receipt: { message: SupportMessage; created: boolean; previousStatus: string | null; botEnabled: boolean }) => {
    // Dot answers after the response, so a slow model never delays the send.
    bot?.onMemberMessage({ ...authUser, id: userId });
    response.status(201).json({ status: 'ok', message: memberMessageView(receipt.message) });
    // Alert only when the chat starts waiting for a person (new, answered or closed
    // before), not on every follow-up, and not while the in-app bot will answer it.
    // Delivery is best-effort after the response, never a chat-send dependency.
    if (receipt.created && receipt.previousStatus !== 'WAITING_TEAM' && notifySupportTeam) {
      void (async () => {
        if (receipt.botEnabled && await botAvailable()) return;
        await notifySupportTeam();
      })().catch(() => undefined);
    }
  };
  router.get('/support/chat', authMiddleware, async (request, response) => {
    const authUser = readAuthUser(response.locals);
    if (!authUser) { response.status(401).json({ status: 'error', message: 'Authenticated user is required' }); return; }
    const after = request.query.after;
    if (after !== undefined && (typeof after !== 'string' || after.length > 200)) {
      sendError(response, new SupportChatError('SUPPORT_CURSOR_INVALID', 400)); return;
    }
    try {
      const [read, available, canSend] = await Promise.all([
        store.readForMember(authUser.id, { after }), botAvailable(), canWrite(authUser)]);
      response.set('Cache-Control', 'private, no-store');
      response.json({ status: 'ok',
        thread: read.thread ? threadView(read.thread, now()) : null,
        bot: { available },
        // Whether the member may write here; otherwise the app shows the email.
        access: { canSend, supportEmail, ...(canSend ? {} : { reason: 'PAID_PLAN_REQUIRED' }) },
        messages: read.messages.map(memberMessageView), ...(read.cursor ? { cursor: read.cursor } : {}) });
    } catch (error) { sendError(response, error); }
  });

  // A message is text (`body`) or one of the app's stickers (`sticker`), never both.
  router.post('/support/chat/messages', authMiddleware, ...sendLimit, async (request, response) => {
    const authUser = readAuthUser(response.locals);
    if (!authUser) { response.status(401).json({ status: 'error', message: 'Authenticated user is required' }); return; }
    try {
      await requireWrite(authUser);
      const id = readSupportMessageId(request.body?.id);
      const sticker: unknown = request.body?.sticker;
      let body = '';
      let attachment: SupportAttachment | undefined;
      if (sticker === undefined) {
        body = readSupportMessageBody(request.body?.body);
      } else {
        if (request.body?.body !== undefined) throw new SupportChatError('SUPPORT_MESSAGE_INVALID', 400);
        if (!isSupportStickerId(sticker)) throw new SupportChatError('SUPPORT_STICKER_INVALID', 400);
        attachment = { kind: 'STICKER', stickerId: sticker };
      }
      const user = await userStore.ensure(authUser);
      finishMemberSend(response, authUser, user.id, await store.postFromMemberWithReceipt({ userId: user.id, id, body, attachment }));
    } catch (error) { sendError(response, error); }
  });

  // One picture per request, the raw bytes with Content-Type image/jpeg,
  // image/png or image/webp, and the message id in `?id=`. The server checks
  // the file itself and removes its metadata before storing it.
  router.post('/support/chat/images', authMiddleware, ...sendLimit, pictureBody, async (request, response) => {
    const authUser = readAuthUser(response.locals);
    if (!authUser) { response.status(401).json({ status: 'error', message: 'Authenticated user is required' }); return; }
    try {
      await requireWrite(authUser);
      const id = readSupportMessageId(request.query.id);
      if (!Buffer.isBuffer(request.body)) throw new SupportChatError('SUPPORT_IMAGE_INVALID', 400);
      const image = readSupportImage(request.body);
      if (!images) throw new SupportChatError('SUPPORT_IMAGES_UNAVAILABLE', 503);
      const user = await userStore.ensure(authUser);
      const input = { userId: user.id, id, body: '' };
      // A retry after a lost response is answered without storing the file again.
      const existing = await store.findMessage(id);
      if (existing) {
        const message = replaySupportMessage(existing, { ...supportReplayKey(input), kind: 'IMAGE', imageSha256: image.sha256 });
        finishMemberSend(response, authUser, user.id, { message, created: false, previousStatus: null, botEnabled: true });
        return;
      }
      // Checked again when the message is written; this only avoids storing a file for nothing.
      if (await store.countMemberImagesSince({ userId: user.id, since: new Date(now().getTime() - 86_400_000) }) >= maxMemberImagesPerDay) {
        throw new SupportChatError('SUPPORT_IMAGE_LIMIT', 429);
      }
      const file = await images.save({ userId: user.id, image });
      let receipt;
      try {
        receipt = await store.postFromMemberWithReceipt({ ...input, attachment: { kind: 'IMAGE', image: { id: file.id,
          storageKey: file.storageKey, contentType: image.contentType, sizeBytes: image.bytes.length,
          width: image.width, height: image.height, sha256: image.sha256 } } });
      } catch (error) {
        await images.remove(file.storageKey).catch(() => undefined);
        throw error;
      }
      // A concurrent retry stored the message first: this copy of the file is not needed.
      if (!receipt.created) await images.remove(file.storageKey).catch(() => undefined);
      finishMemberSend(response, authUser, user.id, receipt);
    } catch (error) { sendError(response, error); }
  });

  router.get('/support/chat/images/:imageId', authMiddleware, async (request, response) => {
    const authUser = readAuthUser(response.locals);
    if (!authUser) { response.status(401).json({ status: 'error', message: 'Authenticated user is required' }); return; }
    response.set('Cache-Control', 'private, no-store');
    try {
      const imageId = request.params.imageId;
      const record = typeof imageId === 'string' && imageIdPattern.test(imageId)
        ? await store.readImage({ userId: authUser.id, imageId: imageId.toLowerCase() }) : null;
      if (!record) throw new SupportChatError('SUPPORT_IMAGE_NOT_FOUND', 404);
      if (record.purgedAt) throw new SupportChatError('SUPPORT_IMAGE_EXPIRED', 410);
      if (!images) throw new SupportChatError('SUPPORT_IMAGES_UNAVAILABLE', 503);
      const bytes = await images.read(record.storageKey).catch(() => { throw new SupportChatError('SUPPORT_IMAGES_UNAVAILABLE', 503); });
      response.set('Cache-Control', 'private, max-age=3600').set('X-Content-Type-Options', 'nosniff')
        .set('Content-Security-Policy', "default-src 'none'; sandbox").type(record.contentType).send(bytes);
    } catch (error) { sendError(response, error); }
  });

  // The member's app calls this every few seconds while the member types; the
  // admin console shows typing dots while the latest call is fresh.
  router.post('/support/chat/typing', authMiddleware, ...(typingRateLimit ? [typingRateLimit] : []), async (_request, response) => {
    const authUser = readAuthUser(response.locals);
    if (!authUser) { response.status(401).json({ status: 'error', message: 'Authenticated user is required' }); return; }
    try {
      await requireWrite(authUser);
      await store.setTyping({ userId: authUser.id, side: 'MEMBER' });
      response.status(204).end();
    } catch (error) { sendError(response, error); }
  });

  router.post('/support/chat/handoff', authMiddleware, ...sendLimit, async (_request, response) => {
    const authUser = readAuthUser(response.locals);
    if (!authUser) { response.status(401).json({ status: 'error', message: 'Authenticated user is required' }); return; }
    try {
      await requireWrite(authUser);
      const thread = await store.requestTeam(authUser.id);
      response.json({ status: 'ok', thread: threadView(thread, now()) });
    } catch (error) { sendError(response, error); }
  });
};
