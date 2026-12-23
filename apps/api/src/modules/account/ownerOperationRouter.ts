import type { RequestHandler, Router } from 'express';

import { readAuthUser } from '../auth/authTypes.js';
import type { RunWithActiveOwner } from './ownerOperationQueue.js';
import { retainCurrentOwnerOperation } from './prismaOwnerOperationCoordinator.js';

// These GET/HEAD routes write only local bootstrap state (the user row, an
// upload completion check). None starts a publish or a provider post, so a
// thrown error or a 5xx answer releases their ticket instead of retaining it.
const mutatingRead = (path: string) =>
  path === '/auth/me' || path === '/social-connections' ||
  path === '/billing/subscription' || /^\/uploads\/[^/]+$/.test(path);

// Writes that never reach a social network. They store rows, and files in the
// member's own storage folder, that account deletion removes itself, so a
// failed one leaves no unknown post behind and releases its ticket like a
// mutating read. Keeping it (as every write did until 2026-12-23) let one
// failed purchase check or upload block account deletion two hours later,
// until support released the ticket. Any path not listed here, a new route
// included, still keeps its ticket.
const networkFreeWritePaths = [
  '/billing', '/uploads', '/link-in-bio', '/support/chat', '/devices', '/channel-presets',
  '/caption-style-memory', '/templates'
];
const networkFreeWrite = (path: string) =>
  networkFreeWritePaths.some((prefix) => path === prefix || path.startsWith(`${prefix}/`));

// These checks cannot have created a remote post. TikTok creator-info GETs
// only read capabilities before any post, quota, queue or publish mutation.
// SOCIAL_CONNECTION_FAILED comes only from the social connection routes
// (connect, refresh, Page choice, transfer, disconnect), which never post.
// POST /posts answers SOCIAL_PUBLISHING_UNAVAILABLE,
// PLATFORM_TARGET_LOOKUP_FAILED and FREE_WELCOME_UNAVAILABLE before it stores
// or sends anything.
const unavailableBeforeRemoteWork = new Set([
  'SOCIAL_CONNECTION_UNAVAILABLE', 'SOCIAL_CONNECTION_FAILED', 'STORE_VERIFIER_NOT_CONFIGURED',
  'REVENUECAT_RESYNC_NOT_CONFIGURED', 'GOOGLE_PLAY_ACCESS_TOKEN_NOT_CONFIGURED',
  'APPLE_ROOT_CERTIFICATES_NOT_CONFIGURED',
  'TIKTOK_PUBLISHING_UNAVAILABLE', 'TIKTOK_CREATOR_INFO_UNAVAILABLE',
  'TIKTOK_CREATOR_INFO_INVALID', 'AI_MEDIA_BUSY', 'AGE_CONFIRMATION_UNAVAILABLE',
  'SOCIAL_PUBLISHING_UNAVAILABLE', 'PLATFORM_TARGET_LOOKUP_FAILED', 'FREE_WELCOME_UNAVAILABLE'
]);

// Wrap the final registered handler, not the socket/response lifetime. Some
// handlers send a response before awaiting their finally cleanup.
export const createOwnerOperationRouter = (router: Router, runWithActiveOwner: RunWithActiveOwner): Router => {
  const verbs = new Set(['get', 'head', 'post', 'put', 'patch', 'delete']);
  const protectedRouter = new Proxy(router, {
    get(target, property, receiver) {
      const registrar = Reflect.get(target, property, receiver);
      if (typeof property !== 'string' || !verbs.has(property)) return registrar;
      return (...args: unknown[]) => {
        const handler = args.at(-1);
        if (args.length < 2 || typeof handler !== 'function') {
          throw new Error('An owner-aware route must end with a request handler.');
        }
        const wrapped: RequestHandler = (request, response, next) => {
          const path = request.path.toLowerCase().replace(/\/+$/, '');
          const user = readAuthUser(response.locals);
          const readOnly = request.method === 'GET' || request.method === 'HEAD';
          const deletion = (request.method === 'DELETE' && path === '/account') ||
            (readOnly && path === '/account/deletion-readiness');
          if (!user || deletion || (readOnly && !mutatingRead(path))) {
            return (handler as RequestHandler)(request, response, next);
          }
          // Past this point a GET/HEAD is a mutating read.
          const alwaysReleases = readOnly || networkFreeWrite(path);
          let releasedFailure: { error: unknown } | undefined;
          void runWithActiveOwner(user.id, async () => {
            let code: string | undefined;
            let captionCreditsRefunded = false;
            const originalJson = response.json;
            response.json = function (body: unknown) {
              if (body && typeof body === 'object' && 'code' in body && typeof body.code === 'string') code = body.code;
              const quota = body && typeof body === 'object' && 'quota' in body ? body.quota : undefined;
              captionCreditsRefunded = Boolean(quota && typeof quota === 'object' &&
                'charged' in quota && quota.charged === false && 'chargedCredits' in quota && quota.chargedCredits === 0);
              return originalJson.call(this, body);
            };
            try { await (handler as RequestHandler)(request, response, next); }
            catch (error) {
              // A throw inside the lifetime retains it. A route that always
              // releases hands its error to Express only after that.
              if (!alwaysReleases) throw error;
              releasedFailure = { error };
            } finally { response.json = originalJson; }
            // See mutatingRead and networkFreeWritePaths.
            if (alwaysReleases) return;
            // A provider request may have been accepted before a server error.
            // Keep its private blocker until the operator reconciles the result.
            // This POST carries a private lookup intent in the body but never
            // mutates or contacts a publisher. Keep its lifetime admission and
            // completion while exempting only its exact path from write ambiguity.
            const readOnlyRecovery = request.method === 'POST' && path === '/posts/submissions/recover';
            // AI caption generation cannot create a social post. Its timeout
            // only finishes the owner ticket after the route confirms that its
            // reservation was refunded (or that no credits were reserved).
            const refundedCaptionTimeout = request.method === 'POST' && path === '/captions/generate-from-clip' &&
              response.statusCode === 504 && code === 'CAPTION_GENERATION_TIMEOUT' && captionCreditsRefunded;
            // PostProxy post changes (PATCH/DELETE of a post PostProxy already
            // holds) mark their 503 themselves: no social post was created.
            const noRemoteCreate = response.locals.ownerOperationNoRemoteCreate === true;
            if (response.statusCode >= 500 && !readOnlyRecovery && !refundedCaptionTimeout && !noRemoteCreate &&
              (!code || !unavailableBeforeRemoteWork.has(code))) {
              retainCurrentOwnerOperation(user.id);
            }
          }).then(() => { if (releasedFailure) next(releasedFailure.error); }, next);
        };
        const result = Reflect.apply(registrar, target, [...args.slice(0, -1), wrapped]);
        return result === target ? protectedRouter : result;
      };
    }
  });
  return protectedRouter;
};
