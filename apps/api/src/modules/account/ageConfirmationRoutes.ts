import type { RequestHandler, Response, Router } from 'express';

import { readAuthUser } from '../auth/authTypes.js';
import { UploadSessionConflictError } from '../uploads/uploadSessionStore.js';
import type { UserStore } from '../users/userStore.js';
import { OwnerOperationBusyError } from './ownerOperationQueue.js';

const route = '/account/age-confirmation';

const sendUnavailable = (response: Response) => {
  response.status(503).json({
    status: 'error',
    code: 'AGE_CONFIRMATION_UNAVAILABLE',
    message: 'Age confirmation is temporarily unavailable. Please try again.'
  });
};

// The only accepted body is exactly { "confirmed": true }.
const isConfirmationBody = (body: unknown) =>
  typeof body === 'object' &&
  body !== null &&
  !Array.isArray(body) &&
  Object.keys(body).length === 1 &&
  (body as { confirmed?: unknown }).confirmed === true;

/**
 * Records the member's one-time adult self-declaration (no date of birth).
 * The server sets the time; the first confirmation wins. Nothing else is
 * gated on it.
 */
export const registerAgeConfirmationRoutes = (
  router: Router,
  authMiddleware: RequestHandler,
  { userStore, now = () => new Date() }: { userStore: UserStore; now?: () => Date }
) => {
  router.get(route, authMiddleware, async (_request, response) => {
    response.set('Cache-Control', 'private, no-store');
    const authUser = readAuthUser(response.locals);
    if (!authUser) {
      response.status(401).json({ status: 'error', message: 'Authenticated user is required' });
      return;
    }

    let confirmedAt: string | undefined;
    try {
      confirmedAt = await userStore.readAgeConfirmation(authUser.id);
    } catch {
      sendUnavailable(response);
      return;
    }
    response.json(confirmedAt
      ? { status: 'ok', confirmed: true, confirmedAt }
      : { status: 'ok', confirmed: false });
  });

  router.post(route, authMiddleware, async (request, response) => {
    response.set('Cache-Control', 'private, no-store');
    const authUser = readAuthUser(response.locals);
    if (!authUser) {
      response.status(401).json({ status: 'error', message: 'Authenticated user is required' });
      return;
    }
    if (!isConfirmationBody(request.body)) {
      response.status(400).json({
        status: 'error',
        code: 'INVALID_AGE_CONFIRMATION',
        message: 'Body must be exactly {"confirmed": true}.'
      });
      return;
    }

    let confirmedAt: string;
    try {
      const user = await userStore.ensure(authUser);
      confirmedAt = await userStore.confirmAge(user.id, now());
    } catch (error) {
      // Account deletion and owner-operation refusals keep their usual answer.
      if (error instanceof UploadSessionConflictError || error instanceof OwnerOperationBusyError) throw error;
      sendUnavailable(response);
      return;
    }
    response.json({ status: 'ok', confirmed: true, confirmedAt });
  });
};
