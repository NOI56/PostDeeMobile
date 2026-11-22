import type { RequestHandler, Response, Router } from 'express';

import { readAuthUser } from '../auth/authTypes.js';
import type { UserStore } from '../users/userStore.js';
import {
  captionStyleLimits,
  captionStyleMaxSlots,
  toCaptionStyleMemoryResponse,
  type CaptionStyleMemoryStore,
  type StoredCaptionStyleMemory
} from './captionStyleMemoryStore.js';
import {
  parseCaptionStyleImportRequest,
  parseCaptionStyleSettingsRequest,
  parseCaptionStyleSlotRequest
} from './captionStyleMemoryValidation.js';

const readUserOrReject = (response: Response) => {
  const authUser = readAuthUser(response.locals);

  if (!authUser) {
    response.status(401).json({
      status: 'error',
      message: 'Authenticated user is required'
    });
  }

  return authUser;
};

const rejectInvalid = (response: Response, message: string) => {
  response.status(400).json({
    status: 'error',
    code: 'CAPTION_STYLE_INVALID',
    message
  });
};

const memoryBody = (memory: StoredCaptionStyleMemory | undefined) => ({
  memory: toCaptionStyleMemoryResponse(memory),
  limits: captionStyleLimits
});

/**
 * The member's saved AI-caption writing style, one copy per account split
 * into slots by account set and caption language, so it survives a phone
 * change. Every route reads and writes only the caller's row.
 */
export const registerCaptionStyleMemoryRoutes = (
  router: Router,
  authMiddleware: RequestHandler,
  store: CaptionStyleMemoryStore,
  userStore?: UserStore
) => {
  router.get('/caption-style-memory', authMiddleware, async (_request, response) => {
    const authUser = readUserOrReject(response);

    if (!authUser) {
      return;
    }

    response.json({ status: 'ok', ...memoryBody(await store.read(authUser.id)) });
  });

  router.put('/caption-style-memory/slots/:accountSet/:captionLanguage', authMiddleware, async (request, response) => {
    const authUser = readUserOrReject(response);

    if (!authUser) {
      return;
    }

    const input = parseCaptionStyleSlotRequest(
      { accountSet: request.params.accountSet, captionLanguage: request.params.captionLanguage },
      request.body
    );

    if (!input.ok) {
      rejectInvalid(response, input.message);
      return;
    }

    await userStore?.ensure(authUser);
    const result = await store.upsertSlot({ userId: authUser.id, slot: input.value });

    if (!result.ok) {
      response.status(409).json({
        status: 'error',
        code: 'CAPTION_STYLE_SLOT_LIMIT',
        message: `You can keep writing styles for up to ${captionStyleMaxSlots} account and language pairs.`
      });
      return;
    }

    response.json({ status: 'ok', ...memoryBody(result.memory) });
  });

  router.put('/caption-style-memory/settings', authMiddleware, async (request, response) => {
    const authUser = readUserOrReject(response);

    if (!authUser) {
      return;
    }

    const input = parseCaptionStyleSettingsRequest(request.body);

    if (!input.ok) {
      rejectInvalid(response, input.message);
      return;
    }

    await userStore?.ensure(authUser);
    const memory = await store.setRememberEdits({ userId: authUser.id, rememberEdits: input.value.rememberEdits });

    response.json({ status: 'ok', ...memoryBody(memory) });
  });

  router.post('/caption-style-memory/import', authMiddleware, async (request, response) => {
    const authUser = readUserOrReject(response);

    if (!authUser) {
      return;
    }

    const input = parseCaptionStyleImportRequest(request.body);

    if (!input.ok) {
      rejectInvalid(response, input.message);
      return;
    }

    await userStore?.ensure(authUser);
    const result = await store.importOnce({ userId: authUser.id, ...input.value });

    response.json({ status: 'ok', imported: result.imported, ...memoryBody(result.memory) });
  });
};
