import { createHash, randomBytes } from 'node:crypto';

import type { RequestHandler, Response, Router } from 'express';

import { readAuthUser, type AuthUser } from '../auth/authTypes.js';
import type { UserStore } from '../users/userStore.js';
import {
  PostPeerConnectProviderError,
  PostPeerConnectUnavailableError,
  postPeerReturnUriByTarget,
  type PostPeerConnectClient
} from './postPeerConnectClient.js';
import {
  PostPeerProfileOwnershipConflictError,
  SocialAccountAlreadyLinkedError,
  isSocialConnectionPlatform,
  supportedSocialConnectionPlatforms,
  type SocialConnectionStore
} from './socialConnectionStore.js';
import { socialConnectionErrorTrace, startSocialConnectionTrace } from './socialConnectionTrace.js';

export type SocialConnectionRouteDependencies = {
  store: SocialConnectionStore;
  connectClient: PostPeerConnectClient;
  userStore: UserStore;
  now?: () => Date;
};

// PostPeer connect URLs are single-use and expire after 10 minutes.
const connectAttemptLifetimeMs = 10 * 60 * 1_000;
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
  { store, connectClient, userStore, now = () => new Date() }: SocialConnectionRouteDependencies
) => {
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

  router.get('/social-connections', authMiddleware, async (_request, response) => {
    const authUser = readAuthUser(response.locals);

    if (!authUser) {
      sendUnauthorized(response);
      return;
    }

    response.json({
      status: 'ok',
      connections: await store.listForUser(authUser.id)
    });
  });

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

      try {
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
          const savedIntegrationId = await store.getAccountId({ userId: authUser.id, platform });
          const leftoverIds = integrations
            .filter((integration) =>
              integration.platform === platform &&
              integration.id !== savedIntegrationId &&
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
        (typeof nonce !== 'string' || !/^[A-Za-z0-9_-]{43}$/.test(nonce))) {
      trace.set({ outcome: 'invalid_nonce' });
      response.status(400).json({
        status: 'error',
        code: 'SOCIAL_CONNECTION_ATTEMPT_INVALID',
        message: 'A valid connection attempt nonce is required.'
      });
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
      if (profileId) {
        // Capture known identities before polling. A provider response can be
        // stale by the time it arrives; never apply it to a connection that
        // completed while this refresh was awaiting PostPeer.
        const existingConnections = await Promise.all(
          supportedSocialConnectionPlatforms.map((platform) =>
            store.getConnection({ userId: authUser.id, platform })
          )
        );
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
          if (integration) {
            const completed = await store.completeConnectAttempt({
              userId: authUser.id,
              platform: attempt.platform,
              profileId,
              nonceHash,
              integration: {
                postPeerAccountId: integration.id,
                displayName: integration.displayName,
                externalAccountId: integration.platformUserId
              },
              now: now().toISOString()
            });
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
          if (!existing || (connectAttemptConsumed && existing.platform === attempt?.platform)) {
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
        connections: await store.listForUser(authUser.id),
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
      const connectionInput = { userId: authUser.id, platform };
      // Snapshot both identities before waiting for the provider. Conditional
      // cleanup below cannot remove a later connection or connect attempt.
      const { connection, nonceHash } = await store.getDisconnectSnapshot(connectionInput);
      const cancelCapturedAttempt = async () => {
        if (nonceHash) {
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
};
