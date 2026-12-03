import type { Response, Router } from 'express';
import { AdminError } from './trialAccess.js';
import {
  SupportChatError, isSupportTyping, type SupportChatStore, type SupportMessage, type SupportThread
} from '../supportChat/supportChat.js';
import type { SupportImageFiles } from '../supportChat/supportImageFiles.js';
import { isSupportStickerId, supportStickerSvgs } from '../supportChat/supportStickers.generated.js';
import { UploadSessionConflictError } from '../uploads/uploadSessionStore.js';

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

// Team replies show who answered only as "you" or "the team"; UIDs and
// storage keys stay server side.
export const adminSupportMessage = (m: SupportMessage, actorId: string) => ({ id: m.id, sender: m.sender, body: m.body,
  kind: m.kind,
  ...(m.kind === 'STICKER' && m.stickerId ? { sticker: m.stickerId } : {}),
  ...(m.kind === 'IMAGE' && m.image
    ? { image: { id: m.image.id, width: m.image.width, height: m.image.height, expired: m.image.expired } } : {}),
  createdAt: m.createdAt, byYou: m.sender === 'TEAM' && m.authorId === actorId });
export const adminSupportThread = (thread: SupportThread, now: Date) => ({ ...thread,
  memberTyping: isSupportTyping(thread.memberTypingAt, now) });
export const readSupportUserId = (value: unknown) => {
  if (typeof value !== 'string' || !value || value.length > 128) throw new AdminError('ADMIN_FILTER_INVALID', 400);
  return value;
};
export const supportFailure = (error: unknown) => error instanceof AdminError ? error
  : error instanceof SupportChatError ? new AdminError(error.code, error.status)
  : error instanceof UploadSessionConflictError ? new AdminError('ADMIN_SUPPORT_MEMBER_DELETING')
  : new AdminError('ADMIN_SUPPORT_UNAVAILABLE', 503);
const sendFailure = (res: Response, error: unknown) => {
  const safe = supportFailure(error);
  res.status(safe.status).json({ code: safe.code });
};

/** Sticker art for the console's chat log: app-owned SVGs, no sign-in needed. */
export const registerAdminSupportStickers = (root: Router) => {
  root.get('/stickers/:file', (req, res) => {
    const id = /^([a-z]+)\.svg$/.exec(req.params.file)?.[1];
    if (!id || !isSupportStickerId(id)) { res.sendStatus(404); return; }
    res.set('Cache-Control', 'public, max-age=86400');
    res.set('X-Content-Type-Options', 'nosniff');
    res.type('image/svg+xml').send(supportStickerSvgs[id]);
  });
};

/**
 * Chat extras behind the console's sign-in, role and origin checks:
 * - thread-state: the open chat checks it about every 3 seconds. It answers
 *   whether the member is typing and what the newest message is (the page
 *   reloads the whole thread only when that changes); typing: true records
 *   that the team is typing for the member's app.
 * - images: a member picture's bytes for the chat log. Never cached; the page
 *   keeps it as a blob only while the chat is open.
 */
export const registerAdminSupportMedia = (api: Router, { support, images, now }: {
  support?: SupportChatStore; images?: SupportImageFiles; now: () => Date;
}) => {
  api.post('/support/thread-state', async (req, res) => {
    try {
      const userId = readSupportUserId(req.body?.userId);
      const typing = req.body?.typing;
      if (typing !== undefined && typeof typing !== 'boolean') throw new AdminError('ADMIN_FILTER_INVALID', 400);
      if (!support) throw new AdminError('ADMIN_SUPPORT_UNAVAILABLE', 503);
      if (typing) await support.setTyping({ userId, side: 'TEAM' });
      const thread = await support.readThreadState(userId);
      if (!thread) throw new AdminError('ADMIN_SUPPORT_THREAD_NOT_FOUND', 404);
      const checkedAt = now();
      res.json({ thread: { lastMessageId: thread.lastMessageId, status: thread.status, teamRequested: thread.teamRequested,
        botEnabled: thread.botEnabled }, memberTyping: isSupportTyping(thread.memberTypingAt, checkedAt),
      checkedAt: checkedAt.toISOString() });
    } catch (error) { sendFailure(res, error); }
  });
  api.get('/support/images/:imageId', async (req, res) => {
    try {
      const userId = readSupportUserId(req.query.userId);
      if (!support || !images) throw new AdminError('ADMIN_SUPPORT_UNAVAILABLE', 503);
      const imageId = req.params.imageId;
      const record = uuidPattern.test(imageId) ? await support.readImage({ userId, imageId }) : null;
      if (!record) throw new AdminError('ADMIN_SUPPORT_IMAGE_NOT_FOUND', 404);
      if (record.purgedAt) throw new AdminError('ADMIN_SUPPORT_IMAGE_EXPIRED', 410);
      const bytes = await images.read(record.storageKey);
      res.set('Cache-Control', 'private, no-store');
      res.set('X-Content-Type-Options', 'nosniff');
      res.set('Content-Security-Policy', "default-src 'none'; sandbox");
      res.type(record.contentType).send(bytes);
    } catch (error) { sendFailure(res, error); }
  });
};
