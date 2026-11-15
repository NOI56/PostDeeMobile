import type { RequestHandler, Response, Router } from 'express';

import { readAuthUser } from '../auth/authTypes.js';
import type { UserStore } from '../users/userStore.js';
import { maxChannelPresetsPerOwner, type ChannelPresetStore } from './channelPresetStore.js';
import { parseChannelPresetInput } from './channelPresetValidation.js';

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
    code: 'CHANNEL_PRESET_INVALID',
    message
  });
};

const rejectNotFound = (response: Response) => {
  response.status(404).json({
    status: 'error',
    code: 'CHANNEL_PRESET_NOT_FOUND',
    message: 'Channel preset not found'
  });
};

/**
 * Saved channel setups for the create-post flow, stored per account so they
 * survive a phone change. Every route reads and writes only the caller's rows.
 */
export const registerChannelPresetRoutes = (
  router: Router,
  authMiddleware: RequestHandler,
  store: ChannelPresetStore,
  userStore?: UserStore
) => {
  router.get('/channel-presets', authMiddleware, async (_request, response) => {
    const authUser = readUserOrReject(response);

    if (!authUser) {
      return;
    }

    response.json({
      status: 'ok',
      presets: await store.list({ userId: authUser.id }),
      limit: maxChannelPresetsPerOwner
    });
  });

  router.post('/channel-presets', authMiddleware, async (request, response) => {
    const authUser = readUserOrReject(response);

    if (!authUser) {
      return;
    }

    const input = parseChannelPresetInput(request.body);

    if (!input.ok) {
      rejectInvalid(response, input.message);
      return;
    }

    // The limit only blocks new creates: an account that saved more presets
    // under the earlier limit of 5 keeps, lists, updates and deletes them all.
    // The count check is not transactional: concurrent creates by one owner can
    // pass it together. The list query reads past the limit, so any extra row
    // stays visible and deletable, and the collection remains bounded.
    if ((await store.count({ userId: authUser.id })) >= maxChannelPresetsPerOwner) {
      response.status(409).json({
        status: 'error',
        code: 'CHANNEL_PRESET_LIMIT_REACHED',
        message: `You can keep up to ${maxChannelPresetsPerOwner} channel presets.`
      });
      return;
    }

    await userStore?.ensure(authUser);
    const preset = await store.create({ userId: authUser.id, ...input.value });

    response.status(201).json({
      status: 'ok',
      preset
    });
  });

  router.put('/channel-presets/:id', authMiddleware, async (request, response) => {
    const authUser = readUserOrReject(response);

    if (!authUser) {
      return;
    }

    const input = parseChannelPresetInput(request.body);

    if (!input.ok) {
      rejectInvalid(response, input.message);
      return;
    }

    const preset = await store.update({
      userId: authUser.id,
      presetId: String(request.params.id),
      ...input.value
    });

    if (!preset) {
      rejectNotFound(response);
      return;
    }

    response.json({
      status: 'ok',
      preset
    });
  });

  router.delete('/channel-presets/:id', authMiddleware, async (request, response) => {
    const authUser = readUserOrReject(response);

    if (!authUser) {
      return;
    }

    const removed = await store.remove({
      userId: authUser.id,
      presetId: String(request.params.id)
    });

    if (!removed) {
      rejectNotFound(response);
      return;
    }

    response.json({ status: 'ok' });
  });
};
