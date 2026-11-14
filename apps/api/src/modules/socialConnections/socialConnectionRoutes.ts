import { createHash, randomBytes } from 'node:crypto';

import type { RequestHandler, Response, Router } from 'express';

import { readAuthUser, type AuthUser } from '../auth/authTypes.js';
import type { NotifySocialConnectionMoved } from '../notifications/socialConnectionMovedNotifier.js';
import type { CancelPendingPlatformPosts } from '../posts/pendingPlatformPostCanceller.js';
import type { UserStore } from '../users/userStore.js';
import {
  PostPeerConnectProviderError,
  PostPeerConnectUnavailableError,
  postPeerReturnUriByTarget,
  type PostPeerConnectClient,
  type PostPeerIntegration
} from './postPeerConnectClient.js';
import {
  PostPeerProfileOwnershipConflictError,
  SocialAccountAlreadyLinkedError,
  isSocialConnectionLocked,
  isSocialConnectionPlatform,
  type SocialConnection,
  type SocialConnectAttempt,
  type SocialConnectionPlatform,
  type SocialConnectionStore
} from './socialConnectionStore.js';
import { socialConnectionErrorTrace, startSocialConnectionTrace } from './socialConnectionTrace.js';

export type SocialConnectionRouteDependencies = {
  store: SocialConnectionStore;
  connectClient: PostPeerConnectClient;
  userStore: UserStore;
  now?: () => Date;
  // Transfer support. Without assertOwnerActive no transfer is offered.
  assertOwnerActive?: (userId: string) => Promise<void>;
  cancelPendingPlatformPosts?: CancelPendingPlatformPosts;
  notifyConnectionMoved?: NotifySocialConnectionMoved;
  // Member-chosen TikTok Direct Post. Missing means off (fail closed).
  tikTokDirectPostEnabled?: boolean;
  // Multi-account (SOCIAL_MULTI_ACCOUNT_ENABLED). The limit reader answers
  // the member's accounts-per-platform limit; missing means 1 for everyone.
  multiAccountEnabled?: boolean;
  readAccountLimit?: (authUser: AuthUser) => Promise<number>;
};

// PostPeer connect URLs are single-use and expire after 10 minutes.
const connectAttemptLifetimeMs = 10 * 60 * 1_000;
// The previous holder sees the "moved" notice for this long.
const movedAwayNoticeLifetimeMs = 30 * 24 * 60 * 60 * 1_000;
const noncePattern = /^[A-Za-z0-9_-]{43}$/;
const hashNonce = (nonce: string): string =>
  createHash('sha256').update(nonce).digest('hex');

const sendAttemptExpired = (response: Response) => {
  response.status(409).json({
    status: 'error',
    code: 'SOCIAL_CONNECTION_ATTEMPT_EXPIRED',
    message: 'This connection attempt is no longer available. Please connect again.'
  });
};

const sendUnauthorized = (response: Response) => {
  response.status(401).json({
    status: 'error',
    message: 'Authenticated user is required'
  });
};

const sendTransferChanged = (response: Response) => {
  response.status(409).json({
    status: 'error',
    code: 'SOCIAL_CONNECTION_TRANSFER_CHANGED',
    message: 'The connection changed. Please connect again.'
  });
};

const sendTransferUnavailable = (response: Response) => {
  response.status(409).json({
    status: 'error',
    code: 'SOCIAL_CONNECTION_TRANSFER_UNAVAILABLE',
    message: 'This social account cannot be moved here. Please contact support.'
  });
};

const sendInvalidNonce = (response: Response) => {
  response.status(400).json({
    status: 'error',
    code: 'SOCIAL_CONNECTION_ATTEMPT_INVALID',
    message: 'A valid connection attempt nonce is required.'
  });
};

const sendAccountLimitReached = (response: Response, accountLimit: number) => {
  response.status(409).json({
    status: 'error',
    code: 'SOCIAL_ACCOUNT_LIMIT_REACHED',
    accountLimit,
    message: `Your plan connects up to ${accountLimit} account${accountLimit === 1 ? '' : 's'} per channel.`
  });
};

// True when `integration` is not one of `accounts` (same provider integration
// or same platform account) and the platform already has `accountLimit`.
const isNewAccountOverLimit = (
  accounts: SocialConnection[],
  integration: PostPeerIntegration,
  accountLimit: number
) => {
  const externalAccountId = integration.platformUserId?.trim();
  const known = accounts.some((account) => account.postPeerAccountId === integration.id ||
    (externalAccountId !== undefined && externalAccountId !== '' && account.externalAccountId === externalAccountId));
  return !known && accounts.length >= accountLimit;
};

const maxConnectionIdLength = 256;
const readConnectionId = (value: unknown): { ok: true; value?: string } | { ok: false } => {
  if (value === undefined) return { ok: true };
  if (typeof value !== 'string' || value.trim() === '' || value.length > maxConnectionIdLength) return { ok: false };
  return { ok: true, value };
};

const sendUnsupportedPlatform = (response: Response) => {
  response.status(400).json({
    status: 'error',
    message: 'Unsupported social connection platform'
  });
};

// Maps PostPeer connect failures to API responses. Returns true when handled.
const sendConnectError = (response: Response, error: unknown): boolean => {
  if (error instanceof SocialAccountAlreadyLinkedError) {
    response.status(409).json({
      status: 'error',
      code: 'SOCIAL_ACCOUNT_ALREADY_LINKED',
      message: 'This social account is already linked to another user.'
    });
    return true;
  }

  if (error instanceof PostPeerProfileOwnershipConflictError) {
    response.status(409).json({
      status: 'error',
      code: 'SOCIAL_CONNECTION_CONFLICT',
      message: 'Social account linking could not be completed. Please contact support.'
    });
    return true;
  }

  if (error instanceof PostPeerConnectUnavailableError) {
    response.status(503).json({
      status: 'error',
      code: 'SOCIAL_CONNECTION_UNAVAILABLE',
      message: 'Social account linking is not available. Please try again later.'
    });
    return true;
  }

  if (error instanceof PostPeerConnectProviderError) {
    response.status(502).json({
      status: 'error',
      code: 'SOCIAL_CONNECTION_FAILED',
      message: 'Social account linking failed. Please try again later.'
    });
    return true;
  }

  return false;
};

// PostPeer groups a user's connected accounts under one profile id. Create it
// once per user and reuse it for connect URLs and integration polling.
const ensureProfileId = async (
  store: SocialConnectionStore,
  connectClient: PostPeerConnectClient,
  userStore: UserStore,
  authUser: AuthUser,
  inFlightCreations: Map<string, Promise<string>>
): Promise<string> => {
  const existing = await store.getProfileId(authUser.id);

  if (existing) {
    return existing;
  }

  const inFlight = inFlightCreations.get(authUser.id);

  if (inFlight) {
    return inFlight;
  }

  const creation = (async () => {
    // PostPeerProfile has a foreign key to User in Prisma. Persist the fresh
    // Firebase identity before creating the external profile so an FK failure
    // cannot leave an avoidable orphan at PostPeer.
    await userStore.ensure(authUser);

    // Another API instance may have saved a profile while the user upsert was
    // running. Re-check before making the external request.
    const profileCreatedElsewhere = await store.getProfileId(authUser.id);

    if (profileCreatedElsewhere) {
      return profileCreatedElsewhere;
    }

    const { profileId } = await connectClient.createProfile({ userId: authUser.id });
    return store.setProfileId({ userId: authUser.id, profileId });
  })();

  inFlightCreations.set(authUser.id, creation);

  try {
    return await creation;
  } finally {
    if (inFlightCreations.get(authUser.id) === creation) {
      inFlightCreations.delete(authUser.id);
    }
  }
};

export const registerSocialConnectionRoutes = (
  router: Router,
  authMiddleware: RequestHandler,
  {
    store,
    connectClient,
    userStore,
    now = () => new Date(),
    assertOwnerActive,
    cancelPendingPlatformPosts,
    notifyConnectionMoved,
    tikTokDirectPostEnabled = false,
    multiAccountEnabled = false,
    readAccountLimit
  }: SocialConnectionRouteDependencies
) => {
  const accountLimitFor = async (authUser: AuthUser) =>
    multiAccountEnabled && readAccountLimit ? Math.max(1, await readAccountLimit(authUser)) : 1;

  // Coalesce same-user connect requests inside this API instance. This avoids
  // duplicate external profiles when a user double-taps or two platforms are
  // opened at nearly the same time.
  const inFlightProfileCreations = new Map<string, Promise<string>>();
  // PostPeer integration deletes running in this API instance, so a new
  // connect attempt does not repeat a delete an explicit disconnect owns.
  const integrationDeletesInFlight = new Set<string>();
  const deleteIntegration = async (
    disconnectIntegration: NonNullable<PostPeerConnectClient['disconnectIntegration']>,
    integrationId: string
  ) => {
    integrationDeletesInFlight.add(integrationId);
    try {
      await disconnectIntegration({ integrationId });
    } finally {
      integrationDeletesInFlight.delete(integrationId);
    }
  };
  // Best effort: an unsaved integration is also removed by the next connect's
  // leftover cleanup.
  const removeUnsavedIntegration = async (integrationId: string) => {
    if (connectClient.supportsIntegrationCleanup === false || !connectClient.disconnectIntegration) return;
    try {
      await deleteIntegration(connectClient.disconnectIntegration, integrationId);
    } catch {
      // Left for the next connect's cleanup.
    }
  };

  // Connection statuses. A platform that is not connected and whose account
  // moved to another PostDee account within the notice window carries
  // `movedAway`, so existing clients keep reading the same status list.
  // The TIKTOK entry always carries `directPostEnabled`, connected or not.
  // Top-level fields of each entry describe the primary account; `accounts`
  // lists every account in rank order with its `locked` state.
  const connectionsPayload = async (authUser: AuthUser) => {
    const userId = authUser.id;
    const accountLimit = await accountLimitFor(authUser);
    const connections = (await store.listForUser(userId)).map((status) => {
      const accounts = (status.accounts ?? []).map((account, rank) => ({
        ...account,
        locked: isSocialConnectionLocked(rank, accountLimit)
      }));
      const withAccounts = status.connected ? {
        ...status,
        accounts,
        canAddAccount: multiAccountEnabled && accounts.length < accountLimit
      } : status;
      return status.platform === 'TIKTOK' ? { ...withAccounts, directPostEnabled: tikTokDirectPostEnabled } : withAccounts;
    });
    const limits = { accountLimit, multiAccountEnabled };
    if (!store.listMovedAway) return { ...limits, connections };
    const since = new Date(now().getTime() - movedAwayNoticeLifetimeMs).toISOString();
    // Newest first, so find() picks the latest move for each platform.
    const notices = await store.listMovedAway({ userId, since });
    return {
      ...limits,
      connections: connections.map((status) => {
        const notice = status.connected ? undefined : notices.find(({ platform }) => platform === status.platform);
        return notice ? {
          ...status,
          movedAway: { movedAt: notice.movedAt, ...(notice.displayName ? { displayName: notice.displayName } : {}) }
        } : status;
      })
    };
  };

  const transferSupported = () => Boolean(
    assertOwnerActive && store.findExternalAccountHolder && store.transferConnection
  );

  // The member whose saved connection claims this integration's platform
  // account, when a transfer to `userId` could be offered. Undefined when the
  // conflict is anything else (for example a reused provider integration id).
  const findTransferableHolder = async (
    userId: string,
    platform: SocialConnectionPlatform,
    integration: PostPeerIntegration
  ): Promise<(SocialConnection & { externalAccountId: string }) | undefined> => {
    const externalAccountId = integration.platformUserId?.trim();
    if (!transferSupported() || !externalAccountId) return undefined;
    const holder = await store.findExternalAccountHolder!({ platform, externalAccountId });
    if (!holder || holder.userId === userId || holder.externalAccountId !== externalAccountId ||
        holder.postPeerAccountId === integration.id) {
      return undefined;
    }
    try {
      await assertOwnerActive!(holder.userId);
    } catch {
      return undefined;
    }
    return { ...holder, externalAccountId };
  };

  router.get('/social-connections', authMiddleware, async (_request, response) => {
    const authUser = readAuthUser(response.locals);

    if (!authUser) {
      sendUnauthorized(response);
      return;
    }

    response.json({
      status: 'ok',
      ...(await connectionsPayload(authUser))
    });
  });

  // Reads the caller's attempt from a raw nonce. Undefined means expired,
  // replaced, consumed or not the caller's.
  const readLiveAttempt = async (userId: string, nonceHash: string): Promise<SocialConnectAttempt | undefined> => {
    const attempt = await store.getConnectAttempt({ userId, nonceHash });
    if (!attempt || !Number.isFinite(Date.parse(attempt.expiresAt)) ||
        Date.parse(attempt.expiresAt) <= now().getTime()) {
      return undefined;
    }
    return attempt;
  };

  router.post(
    '/social-connections/:platform/connect',
    authMiddleware,
    async (request, response) => {
      const trace = startSocialConnectionTrace(response, 'connect');
      const authUser = readAuthUser(response.locals);
      const platform = request.params.platform;

      if (!authUser) {
        trace.set({ outcome: 'unauthorized' });
        sendUnauthorized(response);
        return;
      }

      if (!isSocialConnectionPlatform(platform)) {
        trace.set({ outcome: 'unsupported_platform' });
        sendUnsupportedPlatform(response);
        return;
      }

      trace.set({ platform });
      const payload =
        request.body && typeof request.body === 'object'
          ? (request.body as Record<string, unknown>)
          : {};
      const returnTarget = payload.returnTarget;

      if (
        returnTarget !== undefined &&
        returnTarget !== 'android' &&
        returnTarget !== 'android-staging'
      ) {
        trace.set({ outcome: 'invalid_return_target' });
        response.status(400).json({
          status: 'error',
          code: 'SOCIAL_CONNECTION_RETURN_TARGET_INVALID',
          message: 'returnTarget must be android or android-staging when provided'
        });
        return;
      }

      const redirectUri =
        returnTarget === undefined ? undefined : postPeerReturnUriByTarget[returnTarget];
      if (returnTarget !== undefined) trace.set({ returnTarget });

      // Optional: the saved account the member is signing in again (for example
      // after the platform asked to reconnect). It skips the limit check below;
      // the refresh still refuses a different new account over the limit.
      const reconnectResult = readConnectionId(payload.reconnectConnectionId);
      if (!reconnectResult.ok) {
        trace.set({ outcome: 'invalid_connection_id' });
        response.status(400).json({
          status: 'error',
          code: 'SOCIAL_CONNECTION_ID_INVALID',
          message: 'reconnectConnectionId must be a non-empty string when provided'
        });
        return;
      }

      try {
        // One saved account on a one-account plan is replaced by the new one
        // (legacy). Otherwise a completed connect adds an account, so stop
        // here once the plan's limit is reached.
        const savedAccounts = await store.listConnections({ userId: authUser.id, platform });
        const accountLimit = await accountLimitFor(authUser);
        const isReconnect = reconnectResult.value !== undefined &&
          savedAccounts.some((account) => account.id === reconnectResult.value);
        if (!isReconnect && savedAccounts.length >= accountLimit &&
            !(savedAccounts.length === 1 && accountLimit === 1)) {
          trace.set({ outcome: 'account_limit_reached' });
          sendAccountLimitReached(response, accountLimit);
          return;
        }

        const profileId = await ensureProfileId(
          store,
          connectClient,
          userStore,
          authUser,
          inFlightProfileCreations
        );
        // Snapshot before issuing the URL. Pre-existing integrations cannot
        // prove completion of this authenticated user's new connect attempt.
        let integrations = await connectClient.listIntegrations({ profileId });
        trace.set({
          existingIntegrations: integrations.filter((integration) => integration.platform === platform).length,
          removedLeftovers: 0
        });

        // PostPeer saves an integration before redirecting and reuses its id
        // when the same account reconnects to the same profile. A leftover from
        // an abandoned attempt would sit in every later baseline and block that
        // account for good, so remove this platform's unsaved integrations
        // before taking the baseline. The profile belongs to this user only.
        if (
          connectClient.supportsIntegrationCleanup !== false &&
          connectClient.disconnectIntegration
        ) {
          const savedIntegrationIds = new Set(
            (await store.listConnections({ userId: authUser.id, platform })).map(({ postPeerAccountId }) => postPeerAccountId)
          );
          const leftoverIds = integrations
            .filter((integration) =>
              integration.platform === platform &&
              !savedIntegrationIds.has(integration.id) &&
              // An explicit disconnect already owns this delete.
              !integrationDeletesInFlight.has(integration.id)
            )
            .map(({ id }) => id);
          for (const integrationId of leftoverIds) {
            await deleteIntegration(connectClient.disconnectIntegration, integrationId);
          }
          trace.set({ removedLeftovers: leftoverIds.length });
          integrations = integrations.filter(({ id }) => !leftoverIds.includes(id));
        }

        const nonce = randomBytes(32).toString('base64url');
        const nonceHash = hashNonce(nonce);
        const expiresAt = new Date(now().getTime() + connectAttemptLifetimeMs).toISOString();
        await store.beginConnectAttempt({
          userId: authUser.id,
          platform,
          profileId,
          nonceHash,
          expiresAt,
          baselineIntegrationIds: [...new Set(integrations.map(({ id }) => id))]
        });

        try {
          const { connectUrl } = await connectClient.createConnectUrl({
            platform,
            profileId,
            ...(redirectUri === undefined ? {} : { redirectUri })
          });

          trace.set({ outcome: 'connect_url_issued' });
          response.set('Cache-Control', 'private, no-store');
          response.json({ status: 'ok', connectUrl, nonce, expiresAt });
        } catch (error) {
          // A failed older request must not cancel a newer concurrent attempt.
          await store.cancelConnectAttempt({ userId: authUser.id, platform, nonceHash });
          throw error;
        }
      } catch (error) {
        const errorTrace = socialConnectionErrorTrace(error);
        if (errorTrace) trace.set(errorTrace);

        if (sendConnectError(response, error)) {
          return;
        }

        throw error;
      }
    }
  );

  // The app retains the nonce from connect in its authenticated session. A
  // browser return URI alone never authorizes importing an integration.
  router.post('/social-connections/refresh', authMiddleware, async (request, response) => {
    const trace = startSocialConnectionTrace(response, 'refresh');
    const authUser = readAuthUser(response.locals);

    if (!authUser) {
      trace.set({ outcome: 'unauthorized' });
      sendUnauthorized(response);
      return;
    }

    const payload = request.body && typeof request.body === 'object'
      ? request.body as Record<string, unknown> : {};
    const nonce = payload.nonce;
    trace.set({ attempt: nonce !== undefined });
    if (nonce !== undefined &&
        (typeof nonce !== 'string' || !noncePattern.test(nonce))) {
      trace.set({ outcome: 'invalid_nonce' });
      sendInvalidNonce(response);
      return;
    }

    try {
      const nonceHash = typeof nonce === 'string' ? hashNonce(nonce) : undefined;
      const attempt = nonceHash === undefined ? undefined :
        await store.getConnectAttempt({ userId: authUser.id, nonceHash });
      if (attempt) trace.set({ platform: attempt.platform });
      if (nonceHash !== undefined &&
          (!attempt || !Number.isFinite(Date.parse(attempt.expiresAt)) ||
            Date.parse(attempt.expiresAt) <= now().getTime())) {
        trace.set({ outcome: attempt ? 'attempt_expired' : 'attempt_not_found' });
        sendAttemptExpired(response);
        return;
      }

      let profileId = await store.getProfileId(authUser.id);

      if (!profileId && connectClient.findProfile) {
        const recoveredProfile = await connectClient.findProfile({ userId: authUser.id });

        if (recoveredProfile) {
          await userStore.ensure(authUser);
          profileId = await store.setProfileId({
            userId: authUser.id,
            profileId: recoveredProfile.profileId
          });
        }
      }

      if (attempt && attempt.profileId !== profileId) {
        trace.set({ outcome: 'attempt_profile_changed' });
        sendAttemptExpired(response);
        return;
      }

      let connectAttemptConsumed = false;
      // With more than one account allowed a completed connect adds an
      // account; otherwise it replaces the platform's saved account.
      const accountLimit = await accountLimitFor(authUser);
      const addAccount = accountLimit > 1;
      if (profileId) {
        // Capture known identities before polling. A provider response can be
        // stale by the time it arrives; never apply it to a connection that
        // completed while this refresh was awaiting PostPeer.
        const existingConnections = await store.listConnections({ userId: authUser.id });
        const integrations = (await connectClient.listIntegrations({ profileId })).filter(
          (integration) => integration.platform !== undefined
        );
        if (attempt && nonceHash) {
          const candidates = integrations.filter((integration) =>
            integration.platform === attempt.platform &&
            !attempt.baselineIntegrationIds.includes(integration.id)
          );
          trace.set({ newIntegrations: candidates.length });
          if (candidates.length > 1) {
            trace.set({ outcome: 'ambiguous' });
            response.status(409).json({
              status: 'error',
              code: 'SOCIAL_CONNECTION_COMPLETION_AMBIGUOUS',
              message: 'More than one new social account was found. Please connect again.'
            });
            return;
          }

          const integration = candidates[0];
          // A new account beyond the limit (for example a reconnect that signed
          // in to a different account) is refused; signing in again to a saved
          // account only updates it.
          if (integration && addAccount && isNewAccountOverLimit(
            existingConnections.filter(({ platform }) => platform === attempt.platform), integration, accountLimit
          )) {
            await store.cancelConnectAttempt({ userId: authUser.id, platform: attempt.platform, nonceHash });
            await removeUnsavedIntegration(integration.id);
            trace.set({ outcome: 'account_limit_reached' });
            sendAccountLimitReached(response, accountLimit);
            return;
          }
          if (integration) {
            let completed: SocialConnection | undefined;
            try {
              completed = await store.completeConnectAttempt({
                userId: authUser.id,
                platform: attempt.platform,
                profileId,
                nonceHash,
                integration: {
                  postPeerAccountId: integration.id,
                  displayName: integration.displayName,
                  externalAccountId: integration.platformUserId
                },
                now: now().toISOString(),
                ...(addAccount ? { addAccount: true } : {})
              });
            } catch (error) {
              // The attempt stays pending. When another member's saved
              // connection holds this platform account, a newer app may ask
              // the caller to confirm a transfer with the same nonce.
              if (error instanceof SocialAccountAlreadyLinkedError &&
                  await findTransferableHolder(authUser.id, attempt.platform, integration)) {
                trace.set({ outcome: 'transfer_available' });
                response.status(409).json({
                  status: 'error',
                  code: 'SOCIAL_ACCOUNT_ALREADY_LINKED',
                  message: 'This social account is already linked to another user.',
                  transferAvailable: true,
                  platform: attempt.platform
                });
                return;
              }
              throw error;
            }
            if (!completed) {
              trace.set({ outcome: 'attempt_consume_failed' });
              sendAttemptExpired(response);
              return;
            }
            connectAttemptConsumed = true;
          }
        }
        trace.set({
          outcome: !attempt ? 'reconciled' : connectAttemptConsumed ? 'completed' : 'no_new_integration'
        });

        // Legacy refreshes remain useful for known connections, but cannot
        // import or silently replace any provider/external account identity.
        for (const existing of existingConnections) {
          // A replacing connect already retired this platform's old account.
          if (connectAttemptConsumed && !addAccount && existing.platform === attempt?.platform) {
            continue;
          }
          const integration = integrations.find((candidate) =>
            candidate.platform === existing.platform &&
            candidate.id === existing.postPeerAccountId &&
            candidate.platformUserId === existing.externalAccountId
          );
          // The store compares the current identity atomically. An older
          // refresh cannot overwrite/remove a newer completed connection or
          // cancel a pending connect attempt during ordinary reconciliation.
          await store.reconcileExistingConnection({
            userId: authUser.id,
            platform: existing.platform,
            expectedPostPeerAccountId: existing.postPeerAccountId,
            expectedExternalAccountId: existing.externalAccountId,
            ...(integration ? {
              integration: {
                postPeerAccountId: existing.postPeerAccountId,
                externalAccountId: existing.externalAccountId,
                displayName: integration.displayName
              }
            } : {})
          });
        }
      } else {
        trace.set({ outcome: 'no_profile' });
      }

      response.set('Cache-Control', 'private, no-store');
      response.json({
        status: 'ok',
        ...(await connectionsPayload(authUser)),
        ...(nonceHash === undefined ? {} : { connectAttemptConsumed })
      });
    } catch (error) {
      const errorTrace = socialConnectionErrorTrace(error);
      // A store or provider failure replaces any outcome set before it threw.
      trace.set({ outcome: undefined, ...errorTrace });

      if (sendConnectError(response, error)) {
        return;
      }

      throw error;
    }
  });

  // Moves a social account that another member's saved connection holds to
  // the caller, after the caller completed OAuth for it (refresh answered
  // `transferAvailable`) and confirmed in the app. Everything is checked again
  // here; the previous holder learns nothing about the caller.
  router.post('/social-connections/transfer', authMiddleware, async (request, response) => {
    const trace = startSocialConnectionTrace(response, 'transfer');
    const authUser = readAuthUser(response.locals);

    if (!authUser) {
      trace.set({ outcome: 'unauthorized' });
      sendUnauthorized(response);
      return;
    }

    const payload = request.body && typeof request.body === 'object'
      ? request.body as Record<string, unknown> : {};
    const nonce = payload.nonce;
    trace.set({ attempt: true });
    if (typeof nonce !== 'string' || !noncePattern.test(nonce)) {
      trace.set({ outcome: 'invalid_nonce' });
      sendInvalidNonce(response);
      return;
    }

    try {
      const nonceHash = hashNonce(nonce);
      const attempt = await readLiveAttempt(authUser.id, nonceHash);
      if (attempt) trace.set({ platform: attempt.platform });
      const profileId = await store.getProfileId(authUser.id);
      if (!attempt || !profileId || attempt.profileId !== profileId) {
        trace.set({ outcome: attempt ? 'attempt_profile_changed' : 'attempt_not_found' });
        sendAttemptExpired(response);
        return;
      }

      const candidates = (await connectClient.listIntegrations({ profileId })).filter((integration) =>
        integration.platform === attempt.platform &&
        !attempt.baselineIntegrationIds.includes(integration.id)
      );
      trace.set({ newIntegrations: candidates.length });
      const integration = candidates.length === 1 ? candidates[0] : undefined;
      if (!integration) {
        trace.set({ outcome: 'transfer_changed' });
        sendTransferChanged(response);
        return;
      }

      const integrationInput = {
        postPeerAccountId: integration.id,
        displayName: integration.displayName,
        externalAccountId: integration.platformUserId
      };
      const accountLimit = await accountLimitFor(authUser);
      const addAccount = accountLimit > 1;
      if (addAccount && isNewAccountOverLimit(
        await store.listConnections({ userId: authUser.id, platform: attempt.platform }), integration, accountLimit
      )) {
        await store.cancelConnectAttempt({ userId: authUser.id, platform: attempt.platform, nonceHash });
        trace.set({ outcome: 'account_limit_reached' });
        sendAccountLimitReached(response, accountLimit);
        return;
      }
      const holder = await findTransferableHolder(authUser.id, attempt.platform, integration);
      if (!holder) {
        const externalAccountId = integration.platformUserId?.trim();
        const currentHolder = externalAccountId && store.findExternalAccountHolder
          ? await store.findExternalAccountHolder({ platform: attempt.platform, externalAccountId })
          : undefined;
        if (currentHolder && currentHolder.userId !== authUser.id) {
          // Still held, but not transferable (support off, inactive holder,
          // reused provider id). Nothing is written.
          trace.set({ outcome: 'transfer_unavailable' });
          sendTransferUnavailable(response);
          return;
        }
        // The holder disconnected meanwhile: finish as an ordinary connect.
        const completed = await store.completeConnectAttempt({
          userId: authUser.id,
          platform: attempt.platform,
          profileId,
          nonceHash,
          integration: integrationInput,
          now: now().toISOString(),
          ...(addAccount ? { addAccount: true } : {})
        });
        if (!completed) {
          trace.set({ outcome: 'attempt_consume_failed' });
          sendAttemptExpired(response);
          return;
        }
        trace.set({ outcome: 'completed' });
        response.set('Cache-Control', 'private, no-store');
        response.json({ status: 'ok', ...(await connectionsPayload(authUser)), connectAttemptConsumed: true });
        return;
      }

      const result = await store.transferConnection!({
        userId: authUser.id,
        platform: attempt.platform,
        profileId,
        nonceHash,
        integration: { ...integrationInput, externalAccountId: holder.externalAccountId },
        now: now().toISOString(),
        ...(addAccount ? { addAccount: true } : {}),
        expectedHolder: {
          userId: holder.userId,
          ...(holder.id ? { connectionId: holder.id } : {}),
          postPeerAccountId: holder.postPeerAccountId,
          externalAccountId: holder.externalAccountId
        }
      });
      if (result.status === 'attempt_expired') {
        trace.set({ outcome: 'attempt_consume_failed' });
        sendAttemptExpired(response);
        return;
      }
      if (result.status === 'holder_changed') {
        trace.set({ outcome: 'transfer_changed' });
        sendTransferChanged(response);
        return;
      }

      const { previous } = result;
      // The move is committed. The previous holder's PostDee row is gone, so
      // publish-time revalidation already stops their old posts; the steps
      // below are cleanup and must not fail the caller's response.
      if (connectClient.supportsIntegrationCleanup !== false && connectClient.disconnectIntegration) {
        try {
          await deleteIntegration(connectClient.disconnectIntegration, previous.postPeerAccountId);
          trace.set({ holderCleanup: 'ok' });
        } catch {
          trace.set({ holderCleanup: 'failed' });
        }
      } else {
        trace.set({ holderCleanup: 'skipped' });
      }
      if (cancelPendingPlatformPosts) {
        try {
          const cancelled = await cancelPendingPlatformPosts({
            userId: previous.userId, platform: previous.platform, accountId: previous.postPeerAccountId
          });
          trace.set({ postCancel: 'ok', removedPosts: cancelled.removedPosts, trimmedPosts: cancelled.trimmedPosts });
        } catch {
          trace.set({ postCancel: 'failed' });
        }
      } else {
        trace.set({ postCancel: 'skipped' });
      }
      try {
        await notifyConnectionMoved?.({
          userId: previous.userId,
          platform: previous.platform,
          ...(previous.displayName ? { displayName: previous.displayName } : {})
        });
      } catch {
        // Push is best effort; the moved notice in the app still shows.
      }

      trace.set({ outcome: 'transferred' });
      response.set('Cache-Control', 'private, no-store');
      response.json({ status: 'ok', ...(await connectionsPayload(authUser)), connectAttemptConsumed: true });
    } catch (error) {
      const errorTrace = socialConnectionErrorTrace(error);
      trace.set({ outcome: undefined, ...errorTrace });

      if (sendConnectError(response, error)) {
        return;
      }

      throw error;
    }
  });

  router.delete(
    '/social-connections/:platform',
    authMiddleware,
    async (request, response) => {
      const trace = startSocialConnectionTrace(response, 'disconnect');
      const authUser = readAuthUser(response.locals);
      const platform = request.params.platform;

      if (!authUser) {
        trace.set({ outcome: 'unauthorized' });
        sendUnauthorized(response);
        return;
      }

      if (!isSocialConnectionPlatform(platform)) {
        trace.set({ outcome: 'unsupported_platform' });
        sendUnsupportedPlatform(response);
        return;
      }

      trace.set({ platform });
      // Optional: one account of the platform. Without it the primary account
      // is disconnected and a pending connect attempt is cancelled (legacy).
      const connectionIdResult = readConnectionId(request.query.connectionId);
      if (!connectionIdResult.ok) {
        trace.set({ outcome: 'invalid_connection_id' });
        response.status(400).json({
          status: 'error',
          code: 'SOCIAL_CONNECTION_ID_INVALID',
          message: 'connectionId must be a non-empty string when provided'
        });
        return;
      }
      const connectionInput = { userId: authUser.id, platform };
      // Snapshot both identities before waiting for the provider. Conditional
      // cleanup below cannot remove a later connection or connect attempt.
      const { connection, nonceHash } = await store.getDisconnectSnapshot({
        ...connectionInput,
        ...(connectionIdResult.value ? { connectionId: connectionIdResult.value } : {})
      });
      const cancelCapturedAttempt = async () => {
        if (nonceHash && !connectionIdResult.value) {
          await store.cancelConnectAttempt({ ...connectionInput, nonceHash });
        }
      };

      // A repeated DELETE is a successful no-op. More importantly, do not
      // remove a saved connection until PostPeer confirms that the external
      // integration is gone; otherwise the next refresh can recreate it.
      if (!connection) {
        await cancelCapturedAttempt();
        trace.set({ outcome: 'not_connected' });
        response.json({ status: 'ok' });
        return;
      }

      if (
        connectClient.supportsIntegrationCleanup === false ||
        !connectClient.disconnectIntegration
      ) {
        trace.set({ outcome: 'provider_unavailable' });
        sendConnectError(response, new PostPeerConnectUnavailableError());
        return;
      }

      try {
        await deleteIntegration(connectClient.disconnectIntegration, connection.postPeerAccountId);
        await store.reconcileExistingConnection({
          ...connectionInput,
          expectedPostPeerAccountId: connection.postPeerAccountId,
          expectedExternalAccountId: connection.externalAccountId
        });
        await cancelCapturedAttempt();
      } catch (error) {
        const errorTrace = socialConnectionErrorTrace(error);
        if (errorTrace) trace.set(errorTrace);

        if (sendConnectError(response, error)) {
          return;
        }

        throw error;
      }

      trace.set({ outcome: 'disconnected' });
      response.json({ status: 'ok' });
    }
  );

  // Multi-account: the member picks which accounts of a platform stay active
  // (used after a downgrade leaves some accounts over the plan limit).
  router.put('/social-connections/:platform/active-accounts', authMiddleware, async (request, response) => {
    const authUser = readAuthUser(response.locals);
    const platform = request.params.platform;

    if (!authUser) {
      sendUnauthorized(response);
      return;
    }

    if (!isSocialConnectionPlatform(platform)) {
      sendUnsupportedPlatform(response);
      return;
    }

    const sendInvalid = () => {
      response.status(400).json({
        status: 'error',
        code: 'SOCIAL_ACTIVE_ACCOUNTS_INVALID',
        message: 'connectionIds must list your accounts on this channel, up to your plan limit.'
      });
    };
    const payload = request.body && typeof request.body === 'object'
      ? request.body as Record<string, unknown> : {};
    const connectionIds = payload.connectionIds;
    const accountLimit = await accountLimitFor(authUser);
    if (!Array.isArray(connectionIds) || connectionIds.length < 1 || connectionIds.length > accountLimit ||
        connectionIds.some((id) => id === undefined || !readConnectionId(id).ok)) {
      sendInvalid();
      return;
    }

    if (!store.setActiveConnections) {
      sendConnectError(response, new PostPeerConnectUnavailableError());
      return;
    }

    const updated = await store.setActiveConnections({
      userId: authUser.id,
      platform,
      connectionIds: connectionIds as string[],
      now: now().toISOString()
    });
    if (!updated) {
      sendInvalid();
      return;
    }

    response.set('Cache-Control', 'private, no-store');
    response.json({ status: 'ok', ...(await connectionsPayload(authUser)) });
  });
};
