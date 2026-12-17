import type { Request, RequestHandler, Response, Router } from 'express';

import { readAuthUser, type AuthUser } from '../auth/authTypes.js';
import {
  isLegacyReminderPlatform,
  isReminderAccountKindFor,
  isReminderPlatform,
  readReminderDisplayName,
  reminderDisplayNameMaxLength,
  type ReminderPlatform
} from '../reminders/reminderChannels.js';
import { ManagedUploadServiceError } from '../uploads/managedUploadService.js';
import { UploadSessionConflictError } from '../uploads/uploadSessionStore.js';
import {
  buildSocialConnectionStatus,
  isSocialAccountSetNumber,
  isSocialConnectionPlatform,
  type SocialConnectionStore
} from './socialConnectionStore.js';
import { readClientReminderPlatforms } from './socialPlatformListing.js';

/**
 * Reminder channel routes (modules/reminders, 2026-12-16; reminder platforms
 * since 2026-12-18). A reminder channel is an Instagram personal account
 * (INSTAGRAM_PERSONAL), a Facebook profile (FACEBOOK_PROFILE) or a Facebook
 * group (FACEBOOK_GROUP), saved by name only: no sign-in and no provider
 * call. Open to every plan. Each account set holds at most one of each kind,
 * beside its automatic Instagram and Facebook Page (owner decision
 * 2026-12-17).
 *
 * - POST /social-connections/:platform/reminder {displayName, setNumber?,
 *   accountKind?}: saves one into the set's empty slot of the platform. 409
 *   SOCIAL_SLOT_OCCUPIED when the set already has that kind.
 * - PATCH /social-connections/:platform/reminder {displayName, setNumber?}:
 *   renames the slot's reminder channel (its id stays, so waiting posts stay
 *   bound to it); 404 REMINDER_CHANNEL_NOT_FOUND without one.
 * - Removal is DELETE /social-connections/:platform (socialConnectionRoutes.ts).
 *
 * The platform must be one the app names in X-PostDee-Platforms
 * (socialPlatformListing.ts): INSTAGRAM_REELS, FACEBOOK_REELS (where builds of
 * 2026-12-16 saved them) and unnamed reminder platforms answer 409
 * REMINDER_CHANNEL_APP_UPDATE_REQUIRED. Both answer 409
 * REMINDER_CHANNELS_DISABLED while REMINDER_CHANNELS is off, the same set
 * checks as a connect (400 SOCIAL_ACCOUNT_SET_INVALID, 409
 * SOCIAL_ACCOUNT_SET_LOCKED), and on success the channel plus the whole
 * connection list (GET /social-connections).
 */

type ConnectSet = { setNumber: number; accountSetLimit: number; locked: boolean };

export type ReminderConnectionRouteDependencies = {
  store: SocialConnectionStore;
  // REMINDER_CHANNELS=on.
  enabled: boolean;
  // Highest valid set number.
  accountSetMax: number;
  // The set a save goes to (the requested one, else the primary set) and
  // whether it is locked: the connect route's own reader.
  readConnectSet: (authUser: AuthUser, requested?: number) => Promise<ConnectSet>;
  // The GET /social-connections answer for this request.
  connectionsPayload: (authUser: AuthUser, request?: Pick<Request, 'get'>) => Promise<Record<string, unknown>>;
};

const reminderChannelsDisabledResponse = {
  status: 'error',
  code: 'REMINDER_CHANNELS_DISABLED',
  message: 'Reminder channels are not available right now.'
} as const;

const reminderPlatformUnsupportedResponse = {
  status: 'error',
  code: 'REMINDER_CHANNEL_PLATFORM_UNSUPPORTED',
  message: 'Reminder channels are available for Instagram and Facebook only.'
} as const;

const reminderAppUpdateRequiredResponse = {
  status: 'error',
  code: 'REMINDER_CHANNEL_APP_UPDATE_REQUIRED',
  message: 'Update PostDee to add this account'
} as const;

const reminderNameInvalidResponse = {
  status: 'error',
  code: 'REMINDER_CHANNEL_NAME_INVALID',
  message: `displayName must be 1-${reminderDisplayNameMaxLength} characters`
} as const;

const reminderKindInvalidResponse = {
  status: 'error',
  code: 'REMINDER_CHANNEL_KIND_INVALID',
  message: 'accountKind must be PERSONAL for INSTAGRAM_PERSONAL, PROFILE for FACEBOOK_PROFILE or GROUP for FACEBOOK_GROUP'
} as const;

const reminderChangeEmptyResponse = {
  status: 'error',
  code: 'REMINDER_CHANNEL_CHANGE_EMPTY',
  message: 'Send displayName to change'
} as const;

const slotOccupiedResponse = {
  status: 'error',
  code: 'SOCIAL_SLOT_OCCUPIED',
  message: 'This account set already has an account of this kind. Use another account set or remove it first.'
} as const;

const reminderNotFoundResponse = {
  status: 'error',
  code: 'REMINDER_CHANNEL_NOT_FOUND',
  message: 'This account set has no reminder channel on this platform.'
} as const;

const sendUnauthorized = (response: Response) => {
  response.status(401).json({ status: 'error', message: 'Authenticated user is required' });
};

const sendAccountSetInvalid = (response: Response, max: number) => {
  response.status(400).json({
    status: 'error',
    code: 'SOCIAL_ACCOUNT_SET_INVALID',
    message: `The account set must be a number from 1 to ${max}.`
  });
};

const sendAccountSetLocked = (response: Response, accountSetLimit: number) => {
  response.status(409).json({
    status: 'error',
    code: 'SOCIAL_ACCOUNT_SET_LOCKED',
    accountSetLimit,
    message: 'This account set is over your plan. Upgrade or choose it as an active set first.'
  });
};

// The member is being deleted: nothing more is saved.
const sendOwnerUnavailable = (response: Response, error: unknown) => {
  if (error instanceof UploadSessionConflictError) {
    response.status(409).json({ status: 'error', code: error.code, message: error.message });
    return true;
  }
  if (error instanceof ManagedUploadServiceError) {
    response.status(error.statusCode).json({ status: 'error', code: error.code, message: error.message });
    return true;
  }
  return false;
};

const readBody = (request: Request): Record<string, unknown> =>
  request.body && typeof request.body === 'object' && !Array.isArray(request.body)
    ? request.body as Record<string, unknown>
    : {};

export const registerReminderConnectionRoutes = (
  router: Router,
  authMiddleware: RequestHandler,
  { store, enabled, accountSetMax, readConnectSet, connectionsPayload }: ReminderConnectionRouteDependencies
) => {
  // The common checks; undefined when an answer was sent.
  const readRequest = async (request: Request, response: Response) => {
    const authUser = readAuthUser(response.locals);
    if (!authUser) {
      sendUnauthorized(response);
      return undefined;
    }
    const platform = request.params.platform;
    if (!isSocialConnectionPlatform(platform)) {
      response.status(400).json({ status: 'error', message: 'Unsupported social connection platform' });
      return undefined;
    }
    // Builds of 2026-12-16 saved reminder channels on the automatic
    // Instagram and Facebook platforms.
    if (isLegacyReminderPlatform(platform)) {
      response.status(409).json(reminderAppUpdateRequiredResponse);
      return undefined;
    }
    if (!isReminderPlatform(platform)) {
      response.status(400).json(reminderPlatformUnsupportedResponse);
      return undefined;
    }
    if (!readClientReminderPlatforms(request).includes(platform)) {
      response.status(409).json(reminderAppUpdateRequiredResponse);
      return undefined;
    }
    if (!enabled) {
      response.status(409).json(reminderChannelsDisabledResponse);
      return undefined;
    }
    const body = readBody(request);
    if (body.setNumber !== undefined && !isSocialAccountSetNumber(body.setNumber, accountSetMax)) {
      sendAccountSetInvalid(response, accountSetMax);
      return undefined;
    }
    // accountKind is optional; when sent it must be the platform's kind.
    if (body.accountKind !== undefined && !isReminderAccountKindFor(platform, body.accountKind)) {
      response.status(400).json(reminderKindInvalidResponse);
      return undefined;
    }
    return { authUser, platform, body, requestedSet: body.setNumber as number | undefined };
  };

  const save = async (
    request: Request,
    response: Response,
    authUser: AuthUser,
    input: { platform: ReminderPlatform; requestedSet?: number; displayName: string },
    mode: 'create' | 'update'
  ) => {
    if (!store.saveReminderConnection) {
      response.status(409).json(reminderChannelsDisabledResponse);
      return;
    }
    try {
      const connectSet = await readConnectSet(authUser, input.requestedSet);
      if (connectSet.locked) {
        sendAccountSetLocked(response, connectSet.accountSetLimit);
        return;
      }
      const result = await store.saveReminderConnection({
        userId: authUser.id, platform: input.platform, setNumber: connectSet.setNumber,
        displayName: input.displayName, mode
      });
      if (result.status === 'occupied') {
        response.status(409).json(slotOccupiedResponse);
        return;
      }
      if (result.status === 'not_found') {
        response.status(404).json(reminderNotFoundResponse);
        return;
      }
      response.status(result.created ? 201 : 200).json({
        status: 'ok',
        reminderChannel: {
          ...buildSocialConnectionStatus(input.platform, result.connection),
          setNumber: connectSet.setNumber
        },
        ...(await connectionsPayload(authUser, request))
      });
    } catch (error) {
      if (sendOwnerUnavailable(response, error)) return;
      throw error;
    }
  };

  router.post('/social-connections/:platform/reminder', authMiddleware, async (request, response) => {
    const read = await readRequest(request, response);
    if (!read) return;
    const displayName = readReminderDisplayName(read.body.displayName);
    if (!displayName) {
      response.status(400).json(reminderNameInvalidResponse);
      return;
    }
    await save(request, response, read.authUser, {
      platform: read.platform,
      ...(read.requestedSet !== undefined ? { requestedSet: read.requestedSet } : {}),
      displayName
    }, 'create');
  });

  // A rename: the kind is the platform's and never changes.
  router.patch('/social-connections/:platform/reminder', authMiddleware, async (request, response) => {
    const read = await readRequest(request, response);
    if (!read) return;
    if (read.body.displayName === undefined) {
      response.status(400).json(reminderChangeEmptyResponse);
      return;
    }
    const displayName = readReminderDisplayName(read.body.displayName);
    if (!displayName) {
      response.status(400).json(reminderNameInvalidResponse);
      return;
    }
    await save(request, response, read.authUser, {
      platform: read.platform,
      ...(read.requestedSet !== undefined ? { requestedSet: read.requestedSet } : {}),
      displayName
    }, 'update');
  });
};
