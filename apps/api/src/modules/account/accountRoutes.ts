import { randomBytes } from 'node:crypto';

import type { RequestHandler, Router } from 'express';

import { readAuthUser, type AuthUser } from '../auth/authTypes.js';
import type { AnalyticsStore } from '../analytics/analyticsStore.js';
import type { AiEditUsageStore } from '../aiEdits/aiEditUsageStore.js';
import type { RealClipCaptionUsageStore } from '../captions/captionUsageStore.js';
import type { ChannelPresetStore } from '../channelPresets/channelPresetStore.js';
import type { CaptionStyleMemoryStore } from '../captionStyles/captionStyleMemoryStore.js';
import type { MonthlyAddonStore } from '../billing/monthlyAddonStore.js';
import type { ExtraAccountSetStore } from '../billing/extraAccountSetStore.js';
import type { FreeWelcomeGrantStore } from '../freeWelcome/freeWelcomeGrant.js';
import type { DeviceTokenStore } from '../devices/deviceTokenStore.js';
import type { SupportChatStore } from '../supportChat/supportChat.js';
import type { LinkInBioStore } from '../linkInBio/linkInBioStore.js';
import type { LinkInBioImageStore } from '../linkInBio/linkInBioImageStore.js';
import type { PostStore } from '../posts/postStore.js';
import type { PublishQueue } from '../queue/publishQueue.js';
import type { PlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import type { PostProxyClient } from '../postProxy/postProxyClient.js';
import { describePostProxyError } from '../postProxy/postProxyPublishing.js';
import type { PostPeerConnectClient } from '../socialConnections/postPeerConnectClient.js';
import type { SocialConnectionStore } from '../socialConnections/socialConnectionStore.js';
import type { SubscriptionStore } from '../subscriptions/subscriptionStore.js';
import type { TemplateStore } from '../templates/templateStore.js';
import type { UserStore } from '../users/userStore.js';
import type { VideoStorage } from '../storage/videoStorage.js';
import {
  ManagedUploadServiceError,
  type ManagedUploadService
} from '../uploads/managedUploadService.js';
import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';
import { renderAccountDeletionPage } from './accountDeletionPage.js';
import type { AccountIdentityDeleter } from './firebaseIdentityDeleter.js';
import type { OwnerMutationCoordinator } from './ownerMutationLock.js';
import { OwnerOperationBusyError } from './ownerOperationQueue.js';
import {
  createStaleOwnerOperationReader,
  type OwnerOperationReviewDelegate,
  type StaleOwnerOperationReader,
  type StaleOwnerOperations
} from './ownerOperationReview.js';
import type { UploadSessionStore } from '../uploads/uploadSessionStore.js';

/**
 * Minimal Prisma surface needed to hard-delete an account. Removing the User row
 * cascades to posts, templates, channel presets, caption style memory, subscription, and usage rows via the schema's
 * `onDelete: Cascade` relations, so a single deleteMany clears everything.
 */
export type PrismaAccountClient = {
  user: {
    deleteMany: (args: { where: { id: string } }) => Promise<{ count: number }>;
  };
  // Read only: finds owner operation rows too old to be running work.
  managedOwnerOperation?: Partial<OwnerOperationReviewDelegate>;
};

export type AccountRouteDependencies = {
  postStore: PostStore;
  templateStore: TemplateStore;
  channelPresetStore: ChannelPresetStore;
  captionStyleMemoryStore: CaptionStyleMemoryStore;
  subscriptionStore: SubscriptionStore;
  analyticsStore: AnalyticsStore;
  realClipCaptionUsageStore: RealClipCaptionUsageStore;
  monthlyAddonStore?: Pick<MonthlyAddonStore, 'deleteAllForUser'>;
  // Paid extra account sets: the memory store is cleared here; the Prisma
  // row cascades from User.
  extraAccountSetStore?: Pick<ExtraAccountSetStore, 'deleteAllForUser'>;
  // Free-plan welcome grant: the memory store keeps the grant and drops only
  // its owner, so the same number never claims again; the Prisma row keeps
  // its phone code with userId set null by the User relation.
  freeWelcomeGrantStore?: Pick<FreeWelcomeGrantStore, 'deleteAllForUser'>;
  aiEditUsageStore: AiEditUsageStore;
  deviceTokenStore: DeviceTokenStore;
  supportChatStore?: Pick<SupportChatStore, 'deleteAllForUser'>;
  linkInBioStore?: LinkInBioStore;
  linkInBioImageStore?: LinkInBioImageStore;
  socialConnectionStore?: SocialConnectionStore;
  postPeerConnectClient?: PostPeerConnectClient;
  // Deletes the member's PostProxy profile groups (and their profiles). Any
  // stored group needs it, whatever SOCIAL_PUBLISHER is. With deletePost the
  // member's waiting PostProxy posts are deleted first (best effort).
  postProxyClient?: Pick<PostProxyClient, 'deleteProfileGroup'> & Partial<Pick<PostProxyClient, 'deletePost'>>;
  // SOCIAL_PUBLISHER=postproxy: a leftover PostPeer profile is cleaned at
  // PostPeer only when a PostPeer key is configured, and skipped otherwise
  // (its local rows are still deleted). Missing means PostPeer cleanup is
  // required, as before.
  postPeerCleanupOptional?: boolean;
  // TIKTOK_PUBLISHER=direct: gives every direct TikTok grant of the member
  // back to TikTok before the rows are deleted. Best effort; it never blocks
  // the deletion (the stored tokens are deleted with the rows either way).
  revokeTikTokCredentials?: (userId: string) => Promise<void>;
  userStore: UserStore;
  publishQueue: PublishQueue;
  platformPublishStore: PlatformPublishStore;
  videoStorage: VideoStorage;
  accountIdentityDeleter?: AccountIdentityDeleter;
  managedUploadService?: Pick<
    ManagedUploadService,
    'prepareOwnerDeletion' | 'finishOwnerDeletion'
  >;
  ownerMutationLock?: OwnerMutationCoordinator;
  ownerLifecycleStore?: Pick<UploadSessionStore,
    'beginOwnerDeletion' | 'finishOwnerDeletion' |
    'getOwnerDeletionAuthorization' | 'authorizeOwnerDeletion'> &
    Partial<Pick<UploadSessionStore, 'acquireOwnerDeletion'>>;
  prisma?: PrismaAccountClient;
  // Stale owner operation rows (older than staleOwnerOperationMinutes). Read
  // through `prisma` when it is not given; without either nothing is checked.
  readStaleOwnerOperations?: StaleOwnerOperationReader;
  nowSeconds?: () => number;
};

/** The response surface the deletion saga writes to: Express or a recorder. */
type AccountDeletionResponder = {
  status: (code: number) => AccountDeletionResponder;
  json: (body: unknown) => unknown;
};

export type AccountDeletionOutcome = { status: number; body: Record<string, unknown> };

export type AccountRoutes = {
  /**
   * Runs the same saga as `DELETE /account` for a Firebase UID after an
   * administrator has verified the request; it skips the owner's recent
   * sign-in check but keeps every other gate, drain and cleanup step.
   */
  deleteAccountAsOperator: (userId: string) => Promise<AccountDeletionOutcome>;
};

const recentAuthenticationWindowSeconds = 5 * 60;
const allowedAuthenticationClockSkewSeconds = 60;

/**
 * Registers `DELETE /account`, the store-compliance account deletion endpoint.
 * It permanently removes every piece of data owned by the authenticated user.
 */
export const registerAccountRoutes = (
  router: Router,
  authMiddleware: RequestHandler,
  dependencies: AccountRouteDependencies
): AccountRoutes => {
  const {
    postStore,
    templateStore,
    channelPresetStore,
    captionStyleMemoryStore,
    subscriptionStore,
    analyticsStore,
    realClipCaptionUsageStore,
    monthlyAddonStore,
    extraAccountSetStore,
    freeWelcomeGrantStore,
    aiEditUsageStore,
    deviceTokenStore,
    supportChatStore,
    linkInBioStore,
    linkInBioImageStore,
    socialConnectionStore,
    postPeerConnectClient,
    postProxyClient,
    postPeerCleanupOptional = false,
    revokeTikTokCredentials,
    userStore,
    publishQueue,
    platformPublishStore,
    videoStorage,
    accountIdentityDeleter,
    managedUploadService,
    ownerMutationLock,
    ownerLifecycleStore,
    prisma,
    nowSeconds = () => Math.floor(Date.now() / 1000)
  } = dependencies;

  const reviewDelegate = prisma?.managedOwnerOperation;
  const readStaleOwnerOperations = dependencies.readStaleOwnerOperations ??
    (typeof reviewDelegate?.findMany === 'function'
      ? createStaleOwnerOperationReader({
          delegate: reviewDelegate as OwnerOperationReviewDelegate,
          now: () => new Date(nowSeconds() * 1000)
        })
      : undefined);

  const canCleanPostPeer = Boolean(
    postPeerConnectClient?.supportsIntegrationCleanup && postPeerConnectClient.disconnectIntegration
  );

  // What provider-side cleanup the member's account needs.
  type SocialCleanupScope = { postPeerProfileId?: string; postProxyGroupIds: string[] };

  const readDeletionUnavailableCode = (
    authUser: ReturnType<typeof readAuthUser>,
    scope: SocialCleanupScope
  ) => {
    if (authUser?.provider === 'firebase' && !accountIdentityDeleter) {
      return 'ACCOUNT_DELETION_UNAVAILABLE';
    }

    if (!videoStorage.supportsOwnerCleanup) {
      return 'ACCOUNT_MEDIA_CLEANUP_UNAVAILABLE';
    }

    if (scope.postPeerProfileId && !canCleanPostPeer && !postPeerCleanupOptional) {
      return 'ACCOUNT_SOCIAL_CLEANUP_UNAVAILABLE';
    }

    // Groups are billed while they hold a profile: never leave them behind.
    if (scope.postProxyGroupIds.length > 0 && !postProxyClient) {
      return 'ACCOUNT_SOCIAL_CLEANUP_UNAVAILABLE';
    }

    return undefined;
  };

  const readSocialCleanupScope = async (userId: string): Promise<SocialCleanupScope> => {
    const postPeerProfileId = await socialConnectionStore?.getProfileId(userId);
    const groups = await socialConnectionStore?.listPostProxyGroups?.(userId) ?? [];
    return {
      ...(postPeerProfileId ? { postPeerProfileId } : {}),
      postProxyGroupIds: [...new Set(groups.map(({ groupId }) => groupId))]
    };
  };

  const hasRecentAuthentication = (authUser: AuthUser) => {
    const authenticatedAt = authUser.authenticatedAtSeconds;
    const currentSeconds = nowSeconds();
    return typeof authenticatedAt === 'number' &&
      Number.isFinite(authenticatedAt) &&
      authenticatedAt <= currentSeconds + allowedAuthenticationClockSkewSeconds &&
      currentSeconds - authenticatedAt <= recentAuthenticationWindowSeconds;
  };

  const hasDeletionAuthorization = async (userId: string) => {
    const store = ownerLifecycleStore;
    if (!store || typeof store.getOwnerDeletionAuthorization !== 'function' ||
      typeof store.authorizeOwnerDeletion !== 'function' ||
      typeof store.beginOwnerDeletion !== 'function' ||
      typeof store.finishOwnerDeletion !== 'function' ||
      typeof store.acquireOwnerDeletion !== 'function') {
      throw new Error('Account deletion authorization storage is unavailable');
    }
    const proof = await store.getOwnerDeletionAuthorization(userId);
    const authorizedAt = typeof proof === 'string' ? Date.parse(proof) / 1000 : Number.NaN;
    return Number.isFinite(authorizedAt) &&
      authorizedAt <= nowSeconds() + allowedAuthenticationClockSkewSeconds;
  };

  const requireReauthentication = (response: AccountDeletionResponder) => {
    response.status(403).json({
      status: 'error', code: 'ACCOUNT_REAUTHENTICATION_REQUIRED',
      message: 'Sign in again before permanently deleting your account.'
    });
  };

  const authorizationUnavailable = (response: AccountDeletionResponder, error: unknown) => {
    const busy = error instanceof OwnerOperationBusyError;
    response.status(503).json({
      status: 'error',
      code: busy ? 'ACCOUNT_WRITE_DRAIN_FAILED' : 'ACCOUNT_DELETION_AUTHORIZATION_UNAVAILABLE',
      message: busy
        ? 'Could not finish active account writes. Please try again.'
        : 'Could not verify or save account deletion authorization. Please try again.'
    });
  };

  // A retained owner operation is reconciled only by an operator, so a
  // deletion behind one would seal the account and then wait forever. Stop
  // before anything is written instead; fresh rows are running work and still
  // drain below. Returns true when it answered.
  const stopForStaleOwnerOperations = async (userId: string, response: AccountDeletionResponder) => {
    if (!readStaleOwnerOperations) return false;
    let stale: StaleOwnerOperations | undefined;
    try {
      stale = await readStaleOwnerOperations(userId);
    } catch {
      response.status(503).json({
        status: 'error', code: 'ACCOUNT_WRITE_DRAIN_FAILED',
        message: 'Could not check active account work. Please try again.'
      });
      return true;
    }
    if (!stale) return false;
    const sealed = stale.ownerStatus !== 'ACTIVE';
    // Codes and counts only; `npm run owner-operations -- list` names the owner.
    console.error('Account deletion needs review', {
      code: 'ACCOUNT_DELETION_NEEDS_REVIEW', staleOperations: stale.count,
      oldestAgeMinutes: Math.floor((nowSeconds() * 1000 - stale.oldestStartedAt.getTime()) / 60_000),
      ownerState: stale.ownerStatus
    });
    reportMonitoringError(new Error('Account deletion needs review'), { operation: 'account.deletionReview' });
    response.status(409).json({
      status: 'error', code: 'ACCOUNT_DELETION_NEEDS_REVIEW',
      message: sealed
        ? 'Account deletion needs a quick check by support. Please contact support to finish the deletion.'
        : 'Account deletion needs a quick check by support. Your account keeps working; please contact support to finish the deletion.'
    });
    return true;
  };

  // Public, static deletion request page for store listings; no sign-in.
  router.get('/account-deletion', (_request, response) => {
    const nonce = randomBytes(18).toString('base64');
    response.set('Cache-Control', 'public, max-age=300');
    response.set('Content-Security-Policy', `default-src 'none'; script-src 'none'; style-src 'nonce-${nonce}'; img-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'`);
    response.type('html').send(renderAccountDeletionPage(nonce));
  });

  router.get('/account/deletion-readiness', authMiddleware, async (_request, response) => {
    const authUser = readAuthUser(response.locals);

    if (!authUser) {
      response.status(401).json({
        status: 'error',
        message: 'Authenticated user is required'
      });
      return;
    }

    if (authUser.provider === 'firebase') {
      try {
        const authorized = await hasDeletionAuthorization(authUser.id);
        if (authUser.identityAlreadyDeleted && !authorized) {
          requireReauthentication(response);
          return;
        }
      } catch (error) {
        authorizationUnavailable(response, error);
        return;
      }
    }

    let socialCleanupScope: SocialCleanupScope;
    try {
      socialCleanupScope = await readSocialCleanupScope(authUser.id);
    } catch {
      response.status(503).json({
        status: 'error',
        code: 'ACCOUNT_SOCIAL_CLEANUP_UNAVAILABLE',
        message: 'Account deletion is temporarily unavailable. Please try again later.'
      });
      return;
    }

    const unavailableCode = readDeletionUnavailableCode(authUser, socialCleanupScope);

    if (unavailableCode) {
      response.status(503).json({
        status: 'error',
        code: unavailableCode,
        message: 'Account deletion is temporarily unavailable. Please try again later.'
      });
      return;
    }

    // An error, not a field on the OK answer: installed apps stop here, before
    // revoking Sign in with Apple, only when readiness fails.
    if (await stopForStaleOwnerOperations(authUser.id, response)) return;

    response.json({
      status: 'ok',
      identityAlreadyDeleted: authUser.identityAlreadyDeleted === true
    });
  });

  const runAccountDeletion = async (
    authUser: AuthUser,
    response: AccountDeletionResponder,
    operatorAuthorized = false
  ) => {
    const userId = authUser.id;
    // A verified operator request stands in for the owner's recent sign-in.
    const needsOwnerReauthentication = (authorized: boolean) =>
      !operatorAuthorized && !authorized &&
      (authUser.identityAlreadyDeleted === true || !hasRecentAuthentication(authUser));

    if (authUser.provider === 'firebase') {
      try {
        const authorized = await hasDeletionAuthorization(userId);
        if (needsOwnerReauthentication(authorized)) {
          requireReauthentication(response);
          return;
        }
      } catch (error) {
        authorizationUnavailable(response, error);
        return;
      }
    }

    const releaseOwnerMutationLock = ownerMutationLock
      ? await ownerMutationLock.acquire(userId)
      : () => undefined;
    let releaseSharedDeletion: (() => Promise<void>) | undefined;

    try {

    // Recheck after waiting for the owner lock. Readiness never creates proof.
    let previouslyAuthorized = false;
    if (authUser.provider === 'firebase') {
      try {
        previouslyAuthorized = await hasDeletionAuthorization(userId);
        if (needsOwnerReauthentication(previouslyAuthorized)) {
          requireReauthentication(response);
          return;
        }
      } catch (error) {
        authorizationUnavailable(response, error);
        return;
      }
    }

    let socialCleanupScope: SocialCleanupScope;
    try {
      socialCleanupScope = await readSocialCleanupScope(userId);
    } catch {
      response.status(503).json({
        status: 'error',
        code: 'ACCOUNT_SOCIAL_CLEANUP_UNAVAILABLE',
        message: 'Account deletion is temporarily unavailable. Please try again later.'
      });
      return;
    }

    const unavailableCode = readDeletionUnavailableCode(authUser, socialCleanupScope);

    if (unavailableCode) {
      response.status(503).json({
        status: 'error',
        code: unavailableCode,
        message: 'Account deletion is temporarily unavailable. Please try again later.'
      });
      return;
    }

    // Before the consent/DELETING write below: never seal into a drain that
    // cannot finish. An owner sealed earlier gets the same answer on retry.
    if (await stopForStaleOwnerOperations(userId, response)) return;

    if (authUser.provider === 'firebase') {
      try {
        if (!previouslyAuthorized) {
          if (needsOwnerReauthentication(previouslyAuthorized)) {
            requireReauthentication(response);
            return;
          }
          // The UID-bound proof and DELETING marker are one durable write.
          await ownerLifecycleStore!.authorizeOwnerDeletion(
            userId, new Date(nowSeconds() * 1000).toISOString()
          );
        } else {
          await ownerLifecycleStore!.beginOwnerDeletion(userId);
        }
      } catch (error) {
        authorizationUnavailable(response, error);
        return;
      }
      ownerMutationLock?.markDeleting(userId);
    } else {
      ownerMutationLock?.markDeleting(userId);

      // Mock/service cleanup seals the owner without creating Firebase consent.
      try {
        await ownerLifecycleStore?.beginOwnerDeletion(userId);
      } catch (error) {
        response.status(503).json({
          status: 'error',
          code: error instanceof OwnerOperationBusyError ? error.code : 'ACCOUNT_WRITE_DRAIN_FAILED',
          message: 'Could not finish active account work. Please try again.'
        });
        return;
      }
    }

    // The durable claim waits for work in every upgraded process, before any
    // provider/queue/media snapshot or cleanup. A crash leaves a private claim.
    try {
      releaseSharedDeletion = await ownerLifecycleStore?.acquireOwnerDeletion?.(userId);
    } catch {
      response.status(503).json({
        status: 'error', code: 'ACCOUNT_WRITE_DRAIN_FAILED',
        message: 'Could not finish active account work. Please try again.'
      });
      return;
    }

    // A profile admitted before sealing may have finished while we drained.
    // Refresh its cleanup scope and capability check after that work settles.
    try {
      socialCleanupScope = await readSocialCleanupScope(userId);
    } catch {
      response.status(503).json({
        status: 'error', code: 'ACCOUNT_SOCIAL_CLEANUP_UNAVAILABLE',
        message: 'Could not verify connected account cleanup. Please try again.'
      });
      return;
    }
    const drainedUnavailableCode = readDeletionUnavailableCode(authUser, socialCleanupScope);
    const { postPeerProfileId, postProxyGroupIds } = socialCleanupScope;
    if (drainedUnavailableCode) {
      response.status(503).json({ status: 'error', code: drainedUnavailableCode,
        message: 'Account deletion is temporarily unavailable. Please try again later.' });
      return;
    }

    // Seal the owner before draining queued/external work so concurrent upload
    // and post requests cannot recreate work after the cleanup snapshots it.
    if (managedUploadService) {
      try {
        await managedUploadService.prepareOwnerDeletion(userId);
      } catch (error) {
        if (
          error instanceof ManagedUploadServiceError &&
          error.code === 'ACCOUNT_UPLOADS_DRAINING'
        ) {
          response.status(409).json({
            status: 'error',
            code: error.code,
            message: error.message
          });
          return;
        }

        response.status(503).json({
          status: 'error',
          code: 'ACCOUNT_MEDIA_CLEANUP_FAILED',
          message: 'Could not stop active account uploads. Please try again.'
        });
        return;
      }
    }

    // Stop queued work before external cleanup so a worker cannot publish while
    // deletion is in progress. Posts remain intact until cleanup succeeds.
    const posts = await postStore.list({ userId });
    try {
      // Jobs may outlive their original row after a failed/late queue add.
      const queuedJobs = await publishQueue.list({ userId });
      const ownedPostIds = new Set([
        ...posts.map((post) => post.id),
        ...queuedJobs.filter((job) => job.userId === userId).map((job) => job.postId)
      ]);
      for (const postId of ownedPostIds) await publishQueue.remove(postId);
    } catch {
      response.status(503).json({
        status: 'error', code: 'ACCOUNT_PUBLISH_CLEANUP_FAILED',
        message: 'Could not remove account publishing work. Please try again.'
      });
      return;
    }

    // Direct TikTok grants go back to TikTok while the stored tokens still
    // exist. Best effort: TikTok being down never stops a deletion.
    if (revokeTikTokCredentials) {
      try {
        await revokeTikTokCredentials(userId);
      } catch {
        // The tokens are deleted with the rows below.
      }
    }

    // PostProxy first: deleting a group deletes its profiles, so nothing
    // stays billed or able to post for a deleted owner. Already gone is fine
    // (a retry repeats every group). It runs before the PostPeer cleanup,
    // whose success drops all social rows, group records included: a later
    // PostProxy failure would then leave groups no retry could find.
    if (postProxyGroupIds.length > 0 && postProxyClient) {
      // Waiting PostProxy posts go first, so nothing scheduled publishes for a
      // deleted owner. Best effort ('not_found' is fine): deleting a group
      // stops its posts as well, and that step below must succeed, so a
      // PostProxy outage here never blocks the deletion on its own.
      if (postProxyClient.deletePost && platformPublishStore.provider) {
        for (const post of posts) {
          if (post.publishProvider !== 'POSTPROXY' || (post.status !== 'QUEUED' && post.status !== 'PUBLISHING')) continue;
          try {
            for (const row of await platformPublishStore.provider.listForPost(post.id)) {
              // Direct TikTok rows hold TikTok's publish ids, never PostProxy's.
              if (row.status !== 'PENDING' || !row.providerPostId || row.deliveryProvider === 'TIKTOK') continue;
              await postProxyClient.deletePost(row.providerPostId).catch(() => undefined);
            }
          } catch {
            // Rows unreadable: the group deletion below still stops the posts.
          }
        }
      }
      let cleanupFailed = false;
      for (const groupId of postProxyGroupIds) {
        try {
          await postProxyClient.deleteProfileGroup(groupId);
        } catch (error) {
          cleanupFailed = true;
          // The member only reads "try again"; a group PostProxy keeps
          // refusing needs the team, who find out why here.
          console.error('Account deletion could not delete a channel group', {
            code: 'ACCOUNT_SOCIAL_CLEANUP_FAILED', groupId, reason: describePostProxyError(error)
          });
        }
      }

      if (cleanupFailed) {
        response.status(503).json({
          status: 'error',
          code: 'ACCOUNT_SOCIAL_CLEANUP_FAILED',
          message: 'Could not remove connected social accounts. Please try again.'
        });
        return;
      }

      // PostProxy is finished. Drop only the group records, so a retry after
      // a later failure does not ask for the deleted groups again. Every other
      // local row (the PostPeer profile above all) stays until its own
      // cleanup succeeded: deleting it here would let a retry skip PostPeer.
      if (socialConnectionStore?.deletePostProxyGroup) {
        const groups = await socialConnectionStore.listPostProxyGroups?.(userId) ?? [];
        for (const group of groups) {
          if (postProxyGroupIds.includes(group.groupId)) {
            await socialConnectionStore.deletePostProxyGroup({ userId, setNumber: group.setNumber, groupId: group.groupId });
          }
        }
      }
    }

    // Disconnect provider-side accounts before deleting local account data.
    // Attempt every id for maximum cleanup; 404 remains safe to retry. In
    // postproxy mode without a PostPeer key the PostPeer side is skipped.
    if (postPeerProfileId && canCleanPostPeer && postPeerConnectClient?.disconnectIntegration) {
      let cleanupFailed = false;

      try {
        const integrations = await postPeerConnectClient.listIntegrations({
          profileId: postPeerProfileId
        });
        const integrationIds = new Set(integrations.map(({ id }) => id));

        for (const integrationId of integrationIds) {
          try {
            await postPeerConnectClient.disconnectIntegration({ integrationId });
          } catch {
            cleanupFailed = true;
          }
        }
      } catch {
        cleanupFailed = true;
      }

      // Delete the emptied profile so a connect flow still open in a browser
      // cannot attach a new social account after the owner is gone.
      if (!cleanupFailed && postPeerConnectClient.deleteProfile) {
        try {
          await postPeerConnectClient.deleteProfile({ profileId: postPeerProfileId });
        } catch {
          cleanupFailed = true;
        }
      }

      if (cleanupFailed) {
        response.status(503).json({
          status: 'error',
          code: 'ACCOUNT_SOCIAL_CLEANUP_FAILED',
          message: 'Could not remove connected social accounts. Please try again.'
        });
        return;
      }

      // Both providers are finished (PostProxy ran first). Drop the local
      // mapping now so a retry after a later failure does not query the
      // deleted profile again.
      await socialConnectionStore?.deleteAllForUser?.(userId);
    }

    try {
      await videoStorage.deleteAllVideosForOwner(userId);
    } catch {
      response.status(503).json({
        status: 'error',
        code: 'ACCOUNT_MEDIA_CLEANUP_FAILED',
        message: 'Could not remove account media. Please try again.'
      });
      return;
    }

    if (platformPublishStore.deleteAllForPosts) {
      await platformPublishStore.deleteAllForPosts(posts.map((post) => post.id));
    }

    // Stores with explicit cleanup remove their user-scoped data. The User
    // cascade below also clears all Prisma child rows, including Link in Bio.
    const deleters = [
      postStore.deleteAllForUser,
      templateStore.deleteAllForUser,
      channelPresetStore.deleteAllForUser,
      captionStyleMemoryStore.deleteAllForUser,
      subscriptionStore.deleteAllForUser,
      analyticsStore.deleteAllForUser,
      realClipCaptionUsageStore.deleteAllForUser,
      monthlyAddonStore?.deleteAllForUser,
      extraAccountSetStore?.deleteAllForUser,
      freeWelcomeGrantStore?.deleteAllForUser,
      aiEditUsageStore.deleteAllForUser,
      deviceTokenStore.deleteAllForUser,
      supportChatStore?.deleteAllForUser,
      linkInBioStore?.deleteAllForUser,
      linkInBioImageStore?.deleteAllForUser,
      socialConnectionStore?.deleteAllForUser,
      userStore.deleteAllForUser
    ];

    for (const deleter of deleters) {
      if (deleter) {
        await deleter(userId);
      }
    }

    // Prisma-backed stores: deleting the User row cascades to every child table.
    if (prisma) {
      await prisma.user.deleteMany({ where: { id: userId } });
    }

    if (accountIdentityDeleter) {
      try {
        await accountIdentityDeleter.deleteIdentity(authUser);
      } catch {
        response.status(503).json({
          status: 'error',
          code: 'ACCOUNT_IDENTITY_DELETE_FAILED',
          message:
            'Account data was removed, but sign-in removal is not complete. Please try again.'
        });
        return;
      }
    }

    if (managedUploadService) {
      try {
        await managedUploadService.finishOwnerDeletion(userId);
      } catch {
        response.status(503).json({
          status: 'error',
          code: 'ACCOUNT_UPLOAD_STATE_CLEANUP_FAILED',
          message: 'Account deletion is almost complete. Please try again.'
        });
        return;
      }
    }

    try {
      await ownerLifecycleStore?.finishOwnerDeletion(userId);
    } catch {
      response.status(503).json({
        status: 'error', code: 'ACCOUNT_UPLOAD_STATE_CLEANUP_FAILED',
        message: 'Account deletion is almost complete. Please try again.'
      });
      return;
    }
    ownerMutationLock?.markDeleted(userId);
    response.json({ status: 'ok' });
    } finally {
      try {
        // Never erase a claim by owner alone, and never release on disconnect.
        await releaseSharedDeletion?.();
      } catch {
        // Its durable claim remains fail-closed if release is unconfirmed.
        console.error('Account cleanup claim release failed', { code: 'ACCOUNT_WRITE_DRAIN_FAILED' });
      } finally {
        releaseOwnerMutationLock();
      }
    }
  };

  router.delete('/account', authMiddleware, async (_request, response) => {
    const authUser = readAuthUser(response.locals);

    if (!authUser) {
      response.status(401).json({
        status: 'error',
        message: 'Authenticated user is required'
      });
      return;
    }

    await runAccountDeletion(authUser, response);
  });

  return {
    deleteAccountAsOperator: async (userId) => {
      let status = 200;
      let body: Record<string, unknown> = {};
      const recorder: AccountDeletionResponder = {
        status: (code) => {
          status = code;
          return recorder;
        },
        json: (value) => {
          body = value as Record<string, unknown>;
          return recorder;
        }
      };
      // The admin console only runs with Firebase auth, so targets are Firebase UIDs.
      await runAccountDeletion({ id: userId, provider: 'firebase' }, recorder, true);
      return { status, body };
    }
  };
};
