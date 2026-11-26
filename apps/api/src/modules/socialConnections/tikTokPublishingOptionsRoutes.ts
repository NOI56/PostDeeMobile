import type { RequestHandler, Router } from 'express';

import type { RunWithActiveOwner } from '../account/ownerOperationQueue.js';
import { readAuthUser, type AuthUser } from '../auth/authTypes.js';
import { buildPlatformTarget, isSamePlatformTarget } from '../posts/platformTargets.js';
import {
  buildPostProxyTikTokCreatorInfo,
  buildTikTokConnectionRevision,
  createTikTokDirectPostDisabledError
} from '../posts/tikTokDirectSettings.js';
import { ManagedUploadServiceError } from '../uploads/managedUploadService.js';
import { TikTokApiError, type TikTokClient } from '../tikTok/tikTokClient.js';
import { TikTokReconnectRequiredError, type TikTokTokenService } from '../tikTok/tikTokTokenService.js';
import { TikTokPublishingError, type PostPeerTikTokClient, type TikTokCreatorInfo } from './postPeerTikTokClient.js';
import {
  isSocialAccountSetLocked,
  primarySocialAccountSet,
  rankSocialAccountSets,
  readConnectionProvider,
  readConnectionSetNumber,
  type SocialConnection,
  type SocialConnectionStore
} from './socialConnectionStore.js';

const maxConnectionIdLength = 256;

export const registerTikTokPublishingOptionsRoutes = (
  router: Router,
  authMiddleware: RequestHandler,
  { store, client, assertOwnerActive, runWithOwnerLifetime, tikTokDirectPostEnabled = false, readAccountLimit,
    publisher = 'postpeer', direct }: {
    store: SocialConnectionStore;
    client: PostPeerTikTokClient;
    /**
     * 'postproxy' with SOCIAL_PUBLISHER=postproxy: PostProxy has no TikTok
     * creator info, so the options are the fixed public-only ones built from
     * the saved PostProxy connection (buildPostProxyTikTokCreatorInfo) and
     * PostPeer is never called. Missing means PostPeer.
     */
    publisher?: 'postpeer' | 'postproxy';
    /**
     * TIKTOK_PUBLISHER=direct (with publisher 'postproxy'): TikTok accounts are
     * direct TikTok rows, and the options are TikTok's own creator info, read
     * with a fresh access token. While the app is not audited TikTok accepts
     * only private posts, so only SELF_ONLY is offered.
     */
    direct?: {
      tokens: Pick<TikTokTokenService, 'getAccessToken'>;
      client: Pick<TikTokClient, 'queryCreatorInfo'>;
      appAudited: boolean;
    };
    assertOwnerActive: (userId: string) => Promise<void>;
    runWithOwnerLifetime: RunWithActiveOwner;
    /** These options exist only for Direct Post; missing means off (fail closed). */
    tikTokDirectPostEnabled?: boolean;
    /** Number of account sets the member's plan allows; missing means 1. */
    readAccountLimit?: (authUser: AuthUser) => Promise<number>;
  }
) => {
  const directMode = publisher === 'postproxy' ? direct : undefined;
  const reconnectRequired = () => new TikTokPublishingError(
    'SOCIAL_ACCOUNT_RECONNECT_REQUIRED', 409, 'Connect this account again before posting to it.'
  );
  // TikTok's creator info for a direct TikTok account. A refused token or a
  // missing permission needs a reconnect; anything else is retried later.
  const readDirectCreatorInfo = async (connection: SocialConnection): Promise<TikTokCreatorInfo> => {
    let info: TikTokCreatorInfo;
    try {
      info = await directMode!.client.queryCreatorInfo(await directMode!.tokens.getAccessToken(connection));
    } catch (error) {
      if (error instanceof TikTokReconnectRequiredError) throw reconnectRequired();
      if (error instanceof TikTokApiError && (error.kind === 'auth' || error.kind === 'scope')) throw reconnectRequired();
      if (error instanceof TikTokApiError && error.kind === 'bad_response') throw new TikTokPublishingError(
        'TIKTOK_CREATOR_INFO_INVALID', 502, 'TikTok publishing options could not be verified. Please try again.'
      );
      throw new TikTokPublishingError(
        'TIKTOK_CREATOR_INFO_UNAVAILABLE', 503, 'TikTok publishing options could not be checked. Please try again.'
      );
    }
    if (directMode!.appAudited) return info;
    // An unaudited app may only post privately (SELF_ONLY).
    if (!info.privacyLevelOptions.includes('SELF_ONLY')) throw new TikTokPublishingError(
      'TIKTOK_CREATOR_INFO_UNAVAILABLE', 503, 'TikTok publishing options could not be checked. Please try again.'
    );
    return { ...info, privacyLevelOptions: ['SELF_ONLY'] };
  };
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
    // The requested TikTok account (any set), else the primary set's.
    const readAccount = async (accountLimit = 0): Promise<{ connection?: SocialConnection; ranked: number[] }> => {
      const [connections, sets] = await Promise.all([
        store.listConnections({ userId: user.id }),
        store.listAccountSets(user.id)
      ]);
      const ranked = rankSocialAccountSets(sets, connections, accountLimit);
      const primary = primarySocialAccountSet(ranked);
      const connection = connections.find((account) => account.platform === 'TIKTOK' && (
        typeof requestedConnectionId === 'string'
          ? account.id === requestedConnectionId
          : readConnectionSetNumber(account) === primary
      ));
      return { ...(connection ? { connection } : {}), ranked };
    };
    try {
      const outcome = await runWithOwnerLifetime(user.id, async () => {
        try {
          await assertOwnerActive(user.id);
          const accountLimit = readAccountLimit ? Math.max(1, await readAccountLimit(user)) : 1;
          const { connection, ranked } = await readAccount(accountLimit);
          if (!connection?.id) throw new TikTokPublishingError(
            'TIKTOK_CONNECTION_UNAVAILABLE', 409, 'Connect a TikTok account before reviewing publishing options.'
          );
          if (isSocialAccountSetLocked(ranked, readConnectionSetNumber(connection), accountLimit)) throw new TikTokPublishingError(
            'SOCIAL_ACCOUNT_LOCKED', 409, 'This account set is over your plan. Choose another set.'
          );
          // An account saved through the other publisher needs a reconnect:
          // PostPeer mode after a rollback never sends PostPeer a PostProxy
          // id, and PostProxy mode cannot post to a PostPeer account.
          // With direct TikTok only a direct TikTok row can post.
          const expectedProvider = directMode ? 'TIKTOK' : publisher === 'postproxy' ? 'POSTPROXY' : 'POSTPEER';
          if (readConnectionProvider(connection) !== expectedProvider) throw new TikTokPublishingError(
            'SOCIAL_ACCOUNT_RECONNECT_REQUIRED', 409, 'Connect this account again before posting to it.'
          );
          const target = buildPlatformTarget(connection);
          const creatorInfoRevision = buildTikTokConnectionRevision({ userId: user.id, target });
          const creatorInfo = directMode
            ? await readDirectCreatorInfo(connection)
            : publisher === 'postproxy'
              ? buildPostProxyTikTokCreatorInfo(connection.displayName)
              : await client.getCreatorInfo({ accountId: target.accountId });
          await assertOwnerActive(user.id);
          const { connection: current } = await readAccount(accountLimit);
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
