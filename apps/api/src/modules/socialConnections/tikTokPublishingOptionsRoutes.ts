import type { RequestHandler, Router } from 'express';

import type { RunWithActiveOwner } from '../account/ownerOperationQueue.js';
import { readAuthUser, type AuthUser } from '../auth/authTypes.js';
import { buildPlatformTarget, isSamePlatformTarget } from '../posts/platformTargets.js';
import { buildTikTokConnectionRevision, createTikTokDirectPostDisabledError } from '../posts/tikTokDirectSettings.js';
import { ManagedUploadServiceError } from '../uploads/managedUploadService.js';
import { TikTokPublishingError, type PostPeerTikTokClient } from './postPeerTikTokClient.js';
import { isSocialConnectionLocked, type SocialConnection, type SocialConnectionStore } from './socialConnectionStore.js';

const maxConnectionIdLength = 256;

export const registerTikTokPublishingOptionsRoutes = (
  router: Router,
  authMiddleware: RequestHandler,
  { store, client, assertOwnerActive, runWithOwnerLifetime, tikTokDirectPostEnabled = false, readAccountLimit }: {
    store: SocialConnectionStore;
    client: PostPeerTikTokClient;
    assertOwnerActive: (userId: string) => Promise<void>;
    runWithOwnerLifetime: RunWithActiveOwner;
    /** These options exist only for Direct Post; missing means off (fail closed). */
    tikTokDirectPostEnabled?: boolean;
    /** Accounts-per-platform limit of the member's plan; missing means 1. */
    readAccountLimit?: (authUser: AuthUser) => Promise<number>;
  }
) => {
  router.get('/social-connections/TIKTOK/publishing-options', authMiddleware, async (request, response) => {
    response.setHeader('Cache-Control', 'private, no-store');
    const user = readAuthUser(response.locals);
    if (!user) {
      response.status(401).json({ status: 'error', message: 'Authenticated user is required' });
      return;
    }
    // Optional: one TikTok account of the member. Without it the primary.
    const requestedConnectionId = request.query.connectionId;
    if (requestedConnectionId !== undefined && (
      typeof requestedConnectionId !== 'string' || requestedConnectionId.trim() === '' ||
      requestedConnectionId.length > maxConnectionIdLength
    )) {
      response.status(400).json({
        status: 'error', code: 'SOCIAL_CONNECTION_ID_INVALID',
        message: 'connectionId must be a non-empty string when provided'
      });
      return;
    }
    if (!tikTokDirectPostEnabled) {
      const disabled = createTikTokDirectPostDisabledError();
      response.status(disabled.statusCode)
        .json({ status: 'error', code: disabled.code, message: disabled.message });
      return;
    }
    const sendError = (error: unknown) => {
      if (error instanceof TikTokPublishingError || error instanceof ManagedUploadServiceError) {
        response.status(error.statusCode)
          .json({ status: 'error', code: error.code, message: error.message });
        return;
      }
      response.status(503).json({
        status: 'error', code: 'TIKTOK_CREATOR_INFO_UNAVAILABLE',
        message: 'TikTok publishing options could not be checked. Please try again.'
      });
    };
    const readAccount = async (): Promise<{ connection?: SocialConnection; rank: number }> => {
      const accounts = await store.listConnections({ userId: user.id, platform: 'TIKTOK' });
      const rank = typeof requestedConnectionId === 'string'
        ? accounts.findIndex((account) => account.id === requestedConnectionId)
        : 0;
      return { ...(rank >= 0 && accounts[rank] ? { connection: accounts[rank] } : {}), rank };
    };
    try {
      const outcome = await runWithOwnerLifetime(user.id, async () => {
        try {
          await assertOwnerActive(user.id);
          const { connection, rank } = await readAccount();
          if (!connection?.id) throw new TikTokPublishingError(
            'TIKTOK_CONNECTION_UNAVAILABLE', 409, 'Connect a TikTok account before reviewing publishing options.'
          );
          const accountLimit = readAccountLimit ? Math.max(1, await readAccountLimit(user)) : 1;
          if (isSocialConnectionLocked(rank, accountLimit)) throw new TikTokPublishingError(
            'SOCIAL_ACCOUNT_LOCKED', 409, 'This TikTok account is over your plan. Choose another account.'
          );
          const target = buildPlatformTarget(connection);
          const creatorInfoRevision = buildTikTokConnectionRevision({ userId: user.id, target });
          const creatorInfo = await client.getCreatorInfo({ accountId: target.accountId });
          await assertOwnerActive(user.id);
          const { connection: current } = await readAccount();
          if (
            !current || current.id !== connection.id ||
            !isSamePlatformTarget(target, buildPlatformTarget(current)) ||
            creatorInfoRevision !== buildTikTokConnectionRevision({ userId: user.id, target: buildPlatformTarget(current) })
          ) {
            throw new TikTokPublishingError(
              'TIKTOK_CONNECTION_CHANGED', 409, 'The connected TikTok account changed. Review the post again.'
            );
          }
          return { value: { status: 'ok', connectionId: connection.id, creatorInfoRevision, creatorInfo } };
        } catch (error) {
          // This lookup only reads provider capabilities. Complete the lifetime
          // normally so a failed GET never retains a publish-uncertainty ticket.
          return { error };
        }
      });
      if ('error' in outcome) sendError(outcome.error);
      else response.json(outcome.value);
    } catch (error) {
      sendError(error);
    }
  });
};
