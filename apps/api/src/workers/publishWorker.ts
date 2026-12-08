import {
  platformVideoStorageKeys,
  readPlatformVideoS3Key,
  type Platform,
  type PlatformVideoS3Keys,
  type PostStatus,
  type PostStore
} from '../modules/posts/postStore.js';
import {
  type PublishNotifier,
  createNoopPublishNotifier,
  readDraftPlatforms
} from '../modules/notifications/publishNotifier.js';
import {
  type DeliveryOutcome,
  type PlatformPublishStore,
  createInMemoryPlatformPublishStore
} from '../modules/platformPublishes/platformPublishStore.js';
import { readEffectivePlatformCaption, type PlatformSettings } from '../modules/posts/platformSettings.js';
import type { PlatformTargets } from '../modules/posts/platformTargets.js';
import { PlatformNotAvailableError } from '../modules/posts/threadsPlatform.js';
import { TikTokPublishingError } from '../modules/socialConnections/postPeerTikTokClient.js';
import {
  SocialAccountLockedError,
  SocialAccountReconnectRequiredError
} from '../modules/socialConnections/socialConnectionStore.js';
import type { BullMqPublishJobData } from '../modules/queue/bullMqPublishQueue.js';
import type { RunWithActiveOwner } from '../modules/account/ownerOperationQueue.js';
import { retainCurrentOwnerOperation } from '../modules/account/prismaOwnerOperationCoordinator.js';
import { readRequestedDeliveryOutcome } from './platformDeliveryOutcome.js';
import { PlatformCaptionValidationError } from '../modules/posts/platformCaptionValidation.js';
import { reportMonitoringError } from '../monitoring/sentryMonitoring.js';
import { paidPlanRequiredPublishError, type ReadOwnerPlan } from './scheduledPublishPlan.js';
import { returnUnsentPostUnits } from './unsentPostUnits.js';

// Stored as a platform result's errorMessage when the post's account ranks
// beyond the owner's current plan limit (multi-account). Nothing was sent.
export const socialAccountLockedPublishError = 'SOCIAL_ACCOUNT_LOCKED';

// Stored as a platform result's errorMessage when the post's account must be
// connected again first (a PostPeer account while SOCIAL_PUBLISHER=postproxy,
// or a PostProxy account that lost its profile group). Nothing was sent.
export const socialAccountReconnectRequiredPublishError = 'SOCIAL_ACCOUNT_RECONNECT_REQUIRED';

export type PlatformPublishInput = {
  userId?: string;
  postId: string;
  caption?: string;
  videoS3Key?: string;
  coverImageS3Key?: string;
  coverFrameTimeMs?: number;
  platform: Platform;
  platformSettings?: PlatformSettings | null;
  platformTargets?: PlatformTargets | null;
  // In-process scheduler only (deferUnconfirmedResults): called once when the
  // provider has accepted the post and is still working on it, before the
  // publisher waits for the result. True when the platform is now saved as
  // waiting with the provider's post id (`nextCheckAt`: when the background
  // result check may first read it). Only then may the publisher end its
  // wait with PublishResultPendingError instead of an unknown outcome.
  onProviderAccepted?: (accepted: { providerPostId: string; nextCheckAt: string }) => Promise<boolean>;
};

export type PlatformPublishSuccess = {
  platform: Platform;
  status: 'PUBLISHED';
  externalPostId?: string;
  providerPostId?: string;
  deliveryOutcome: DeliveryOutcome;
  publishedAt: string;
};

export type PlatformPublishFailure = {
  platform: Platform;
  status: 'FAILED';
  errorMessage: string;
};

export type PlatformPublishResult = PlatformPublishSuccess | PlatformPublishFailure;

// A read of a post the provider accepted earlier: still working on it, the
// platform's final success, or a failure it reported for sure (`error` is
// mapped to the public message like a failure thrown by `publish`).
export type PlatformPublishResultCheck =
  | { status: 'PUBLISHING' }
  | PlatformPublishSuccess
  | { status: 'FAILED'; error: unknown };

export type PlatformPublishResultCheckInput = {
  userId: string;
  postId: string;
  platform: Platform;
  providerPostId: string;
  platformSettings?: PlatformSettings | null;
};

export type PlatformPublisher = {
  publish: (input: PlatformPublishInput) => Promise<PlatformPublishSuccess>;
  // Read-only and safe to repeat. Publishers that can hand a post over
  // before it is final (PostPeer) offer it; the in-process scheduler then
  // finishes such platforms in the background (inProcessPublishResults.ts).
  // A thrown error means "could not read now".
  checkResult?: (input: PlatformPublishResultCheckInput) => Promise<PlatformPublishResultCheck>;
};

/**
 * A publisher may use this error only when it knows the provider did not
 * accept/create a post. Generic network and timeout errors are intentionally
 * not retryable because their provider outcome can be ambiguous.
 */
export class RetryablePublishError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'RetryablePublishError';
  }
}

/**
 * Why the provider refused a publish without creating anything: PostDee's
 * provider credits are used up, PostDee's API key was refused, too many
 * requests, or publishing is unavailable for now. None of these is the
 * member's fault.
 */
export type ProviderRefusalReason = 'NO_CREDITS' | 'UNAUTHORIZED' | 'RATE_LIMITED' | 'UNAVAILABLE';

// Refusals only PostDee's owner can fix (buy provider credits, replace the
// API key): they do not pass within seconds, so they are never retried in
// place.
export const accountLevelProviderRefusals: ReadonlySet<ProviderRefusalReason> =
  new Set<ProviderRefusalReason>(['NO_CREDITS', 'UNAUTHORIZED']);

/**
 * The provider answered that it did not create the post (documented for
 * PostPeer: 402 "Not enough credits", 503 "Publishing or scheduling
 * unavailable"; 401 (key refused) and 429 are standard refusals). Trying
 * again later cannot duplicate the post. Short refusals are retried in place;
 * a post whose every platform was refused can go back to the queue (see
 * deferProviderRefusals).
 */
export class ProviderRefusedPublishError extends RetryablePublishError {
  readonly reason: ProviderRefusalReason;
  readonly retryAfterMs?: number;

  constructor(reason: ProviderRefusalReason, message: string, retryAfterMs?: number) {
    super(message);
    this.name = 'ProviderRefusedPublishError';
    this.reason = reason;
    if (retryAfterMs !== undefined) this.retryAfterMs = retryAfterMs;
  }
}

export type ProviderRefusal = { reason: ProviderRefusalReason; retryAfterMs?: number };

// The most severe refusal decides how long publishing pauses.
const providerRefusalSeverity: Record<ProviderRefusalReason, number> = {
  RATE_LIMITED: 1, UNAVAILABLE: 2, NO_CREDITS: 3, UNAUTHORIZED: 4
};

const summarizeProviderRefusals = (refusals: ProviderRefusal[]): ProviderRefusal | undefined =>
  refusals.reduce<ProviderRefusal | undefined>((worst, refusal) => {
    if (!worst || providerRefusalSeverity[refusal.reason] > providerRefusalSeverity[worst.reason]) {
      return refusal;
    }
    if (refusal.reason === worst.reason && (refusal.retryAfterMs ?? 0) > (worst.retryAfterMs ?? 0)) {
      return refusal;
    }
    return worst;
  }, undefined);

// An in-place retry after a refusal never waits longer than this, so one
// refused post does not hold a publish slot for long.
const maxRefusalRetryWaitMs = 15_000;

/**
 * The provider may already have accepted the publish request, but its final
 * outcome could not be read. Retrying this error could create a duplicate.
 */
export class PublishOutcomeUnknownError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'PublishOutcomeUnknownError';
  }
}

/**
 * The provider accepted the post and is still working on it, and the
 * platform is saved as waiting with the provider's post id (see
 * PlatformPublishInput.onProviderAccepted). Not a failure: the background
 * result check finishes the platform, so nothing is recorded as FAILED and
 * no push is sent now.
 */
export class PublishResultPendingError extends Error {
  readonly providerPostId: string;

  constructor(providerPostId: string, message = 'The provider is still processing the post') {
    super(message);
    this.name = 'PublishResultPendingError';
    this.providerPostId = providerPostId;
  }
}

/** A known terminal rejection; no provider text is carried into public output. */
export class PlatformPublishRejectionError extends Error {
  readonly code = 'TIKTOK_FRAME_RATE_CHECK_FAILED' as const;

  constructor() {
    super('TikTok frame rate validation failed.');
    this.name = 'PlatformPublishRejectionError';
  }
}

export type VideoStorageCleaner = {
  deleteVideo: (videoS3Key: string) => Promise<void>;
};

export type PublishWorkerResult = {
  postId: string;
  // DEFERRED: every platform was refused by the provider before anything was
  // created, and the caller allowed deferral; nothing was recorded.
  // PUBLISHING (deferUnconfirmedResults only): at least one platform is
  // still being processed by the provider and is saved as waiting
  // (`pendingPlatforms`); the post stays PUBLISHING and the background
  // result check finishes it, with the one push.
  status: 'PUBLISHED' | 'PARTIAL_FAILED' | 'FAILED' | 'SKIPPED' | 'DEFERRED' | 'PUBLISHING';
  // Final results only; a pending platform is not listed here.
  platformResults: PlatformPublishResult[];
  pendingPlatforms?: Platform[];
  // FAILED platforms whose outcome is unknown (they may have been
  // published); the push says the result could not be confirmed.
  unconfirmedPlatforms?: Platform[];
  // Internal deletion barrier evidence; public post/platform statuses stay unchanged.
  requiresReconciliation?: true;
  // Set when the provider refused at least one platform without creating it;
  // the scheduler pauses publishing for a while.
  providerRefusal?: ProviderRefusal;
  // FAILED platforms that cannot have been published (every failure but an
  // unknown outcome); processPublishJobForPost returns their post units.
  unsentPlatforms?: Platform[];
  cleanup: {
    status: 'DELETED' | 'SKIPPED' | 'FAILED';
    videoS3Key?: string;
    platformVideoS3Keys?: PlatformVideoS3Keys;
    coverImageS3Key?: string;
    errorMessage?: string;
  };
};

const publicPlatformPublishErrorMessage =
  'Publishing to this platform failed. Please try again later.';
const publicTikTokFrameRateErrorMessage =
  'TikTok rejected this video because its frame rate validation failed. Export the video again before retrying.';
// The app maps this exact text to its own wording ("could not be confirmed",
// never "failed"), so it must not change.
export const publicPublishOutcomeUnknownErrorMessage =
  'Publishing result could not be confirmed. Check the platform before trying again.';
const publicCleanupErrorMessage = 'Video cleanup failed. Please try again later.';

export const readPublicPublishFailureMessage = (error: unknown, platform: Platform) => {
  if (error instanceof SocialAccountLockedError) {
    return socialAccountLockedPublishError;
  }
  if (error instanceof SocialAccountReconnectRequiredError) {
    return socialAccountReconnectRequiredPublishError;
  }
  if (error instanceof PlatformCaptionValidationError && error.issue.platform === platform) {
    return error.issue.message;
  }
  if (error instanceof PublishOutcomeUnknownError) {
    return publicPublishOutcomeUnknownErrorMessage;
  }
  // Threads outside PostProxy publishing: nothing was sent.
  if (error instanceof PlatformNotAvailableError && error.platform === platform) {
    return error.message;
  }
  if (platform === 'TIKTOK' && error instanceof TikTokPublishingError) {
    // Creator lookups have no publishing side effect. Expose fixed recovery
    // guidance, never raw provider messages or credentials.
    if (error.code === 'TIKTOK_DIRECT_POST_DISABLED') {
      return 'TikTok Direct Post is not available right now. No video was sent to TikTok. Send it to TikTok as a draft instead.';
    }
    if (error.code === 'TIKTOK_DIRECT_SETTINGS_INVALID') {
      return 'TikTok publishing options changed. Review the account and publishing settings before trying again.';
    }
    if (error.code === 'TIKTOK_CREATOR_INFO_UNAVAILABLE' ||
        error.code === 'TIKTOK_CREATOR_INFO_INVALID' ||
        error.code === 'TIKTOK_PUBLISHING_UNAVAILABLE') {
      return 'TikTok publishing options could not be checked. No video was sent to TikTok. Review the settings before trying again.';
    }
  }
  if (
    platform === 'TIKTOK' &&
    error instanceof PlatformPublishRejectionError &&
    error.code === 'TIKTOK_FRAME_RATE_CHECK_FAILED'
  ) {
    return publicTikTokFrameRateErrorMessage;
  }
  return publicPlatformPublishErrorMessage;
};

const readSafeWorkerErrorName = (error: unknown) => {
  if (error instanceof RetryablePublishError) {
    return 'RetryablePublishError';
  }

  if (error instanceof PublishOutcomeUnknownError) {
    return 'PublishOutcomeUnknownError';
  }

  return error instanceof Error ? 'Error' : 'UnknownError';
};

const logWorkerError = (
  input:
    | {
        category: 'PLATFORM_PUBLISH';
        code: 'PLATFORM_PUBLISH_FAILED' | 'PLATFORM_PUBLISH_REFUSED';
        platform: Platform;
        error: unknown;
      }
    | {
        category: 'MEDIA_CLEANUP';
        code: 'MEDIA_CLEANUP_FAILED';
        error: unknown;
      }
) => {
  const { error, ...safeFields } = input;
  reportMonitoringError(error, {
    operation: input.category === 'PLATFORM_PUBLISH' ? 'publishing.platform' : 'publishing.cleanup',
    ...('platform' in input ? { platform: input.platform } : {})
  });
  console.error('Publish worker operation failed', {
    ...safeFields,
    errorName: readSafeWorkerErrorName(error)
  });
};

const wait = async (delayMs: number) =>
  new Promise<void>((resolve) => {
    setTimeout(resolve, delayMs);
  });

const getWorkerStatus = (platformResults: PlatformPublishResult[]): PublishWorkerResult['status'] => {
  const publishedCount = platformResults.filter((result) => result.status === 'PUBLISHED').length;

  if (publishedCount === platformResults.length) {
    return 'PUBLISHED';
  }

  return publishedCount > 0 ? 'PARTIAL_FAILED' : 'FAILED';
};

export const createMockPlatformPublisher = ({
  now = () => new Date().toISOString()
}: {
  now?: () => string;
} = {}): PlatformPublisher => ({
  publish: async ({ postId, platform, platformSettings }) => ({
    platform,
    status: 'PUBLISHED',
    externalPostId: `mock-${platform.toLowerCase()}-${postId}`,
    deliveryOutcome: readRequestedDeliveryOutcome({ platform, platformSettings }),
    publishedAt: now()
  })
});

export const createDisabledPlatformPublisher = (): PlatformPublisher => ({
  publish: async () => {
    throw new Error('Social publishing is disabled for this environment');
  }
});

export const createMockVideoStorageCleaner = (): VideoStorageCleaner => ({
  deleteVideo: async () => undefined
});

// The media files a publish job uses, as reported in its cleanup result.
function readCleanupMedia(jobData: BullMqPublishJobData) {
  return {
    ...(jobData.videoS3Key ? { videoS3Key: jobData.videoS3Key } : {}),
    ...(jobData.platformVideoS3Keys ? { platformVideoS3Keys: jobData.platformVideoS3Keys } : {}),
    ...(jobData.coverImageS3Key
      ? { coverImageS3Key: jobData.coverImageS3Key }
      : {})
  };
}

export const processPublishJob = async ({
  jobData,
  publisher = createMockPlatformPublisher(),
  storage = createMockVideoStorageCleaner(),
  platformPublishStore = createInMemoryPlatformPublishStore(),
  // Off by default: a unified publisher like PostPeer is given a signed URL and
  // may download the media asynchronously AFTER it accepts the job. Deleting the
  // source immediately can make that fetch 404 and silently fail the post.
  // Prefer an R2/S3 lifecycle rule to expire temporary uploads instead.
  deleteVideoAfterPublish = false,
  maxPublishAttempts = 3,
  publishRetryBackoffMs = 1_000,
  sleep = wait,
  deferProviderRefusals = false,
  deferUnconfirmedResults = false,
  now = () => new Date().toISOString()
}: {
  jobData: BullMqPublishJobData;
  publisher?: PlatformPublisher;
  storage?: VideoStorageCleaner;
  platformPublishStore?: PlatformPublishStore;
  deleteVideoAfterPublish?: boolean;
  maxPublishAttempts?: number;
  publishRetryBackoffMs?: number;
  sleep?: (delayMs: number) => Promise<void>;
  // When every platform is refused by the provider before anything is
  // created, return DEFERRED (nothing recorded) instead of FAILED results.
  deferProviderRefusals?: boolean;
  // In-process scheduler with a background result check: a platform the
  // provider accepted but had not finished is saved as waiting (status
  // PUBLISHING with the provider's post id) before the publisher waits, and
  // a wait that runs out leaves it waiting instead of failing it. Final
  // results are saved as soon as each platform has one, so a restart keeps
  // them. Off (the BullMQ worker): exactly as before.
  deferUnconfirmedResults?: boolean;
  now?: () => string;
}): Promise<PublishWorkerResult> => {
  const attemptLimit = Math.max(1, Math.floor(maxPublishAttempts));
  const retryBackoffMs = Math.max(0, publishRetryBackoffMs);
  const uniquePlatforms = [...new Set(jobData.platforms)];
  let requiresReconciliation = false;
  const refusals: ProviderRefusal[] = [];
  const unsentPlatforms = new Set<Platform>();
  const unconfirmedPlatforms = new Set<Platform>();
  const pendingPlatforms = new Set<Platform>();
  const ownerId = jobData.userId;
  const waitingStore = deferUnconfirmedResults && ownerId ? platformPublishStore.inProcess : undefined;
  const markWaiting = (platform: Platform) => waitingStore
    ? async ({ providerPostId, nextCheckAt }: { providerPostId: string; nextCheckAt: string }) => {
        try {
          return await waitingStore.markAccepted({
            postId: jobData.postId, userId: ownerId!, platform, providerPostId, acceptedAt: now(), nextCheckAt
          });
        } catch (error) {
          // Not saved: the publisher waits as before and an unfinished
          // result stays an unknown outcome.
          reportMonitoringError(error, { operation: 'publishing.markAccepted', platform });
          return false;
        }
      }
    : undefined;
  // Saves a final result at once (best effort; every result is saved again
  // below). A refusal waits for the end, so a post whose every platform was
  // refused can still go back to the queue with nothing recorded.
  const recordEarly = async (result: PlatformPublishResult) => {
    if (!waitingStore) return;
    try {
      await platformPublishStore.recordResults({ postId: jobData.postId, results: [result] });
    } catch {
      // The final write below records it again.
    }
  };
  const settledResults = await Promise.all(
    uniquePlatforms.map(async (platform): Promise<PlatformPublishResult | undefined> => {
      const onProviderAccepted = markWaiting(platform);
      for (let attempt = 1; attempt <= attemptLimit; attempt += 1) {
        try {
          const published = await publisher.publish({
            ...(jobData.userId ? { userId: jobData.userId } : {}),
            postId: jobData.postId,
            caption: readEffectivePlatformCaption(jobData.caption, platform, jobData.platformSettings),
            videoS3Key: readPlatformVideoS3Key(jobData, platform),
            ...(jobData.coverImageS3Key
              ? { coverImageS3Key: jobData.coverImageS3Key }
              : {}),
            ...(jobData.coverFrameTimeMs !== undefined
              ? { coverFrameTimeMs: jobData.coverFrameTimeMs }
              : {}),
            platform,
            ...(jobData.platformSettings
              ? { platformSettings: jobData.platformSettings }
              : {}),
            ...(jobData.platformTargets
              ? { platformTargets: jobData.platformTargets }
              : {}),
            ...(onProviderAccepted ? { onProviderAccepted } : {})
          });
          await recordEarly(published);
          return published;
        } catch (error) {
          if (error instanceof PublishResultPendingError && onProviderAccepted) {
            // Saved as waiting; the background result check finishes it.
            pendingPlatforms.add(platform);
            return undefined;
          }
          const refused = error instanceof ProviderRefusedPublishError ? error : undefined;
          // Used-up provider credits or a refused key do not come back within seconds.
          if (error instanceof RetryablePublishError && attempt < attemptLimit &&
              !(refused && accountLevelProviderRefusals.has(refused.reason))) {
            const backoffMs = retryBackoffMs * 2 ** (attempt - 1);
            await sleep(refused?.retryAfterMs !== undefined
              ? Math.min(Math.max(backoffMs, refused.retryAfterMs), maxRefusalRetryWaitMs)
              : backoffMs);
            continue;
          }

          if (error instanceof PublishOutcomeUnknownError) {
            requiresReconciliation = true;
            unconfirmedPlatforms.add(platform);
          } else {
            unsentPlatforms.add(platform);
          }
          if (refused) {
            refusals.push({
              reason: refused.reason,
              ...(refused.retryAfterMs !== undefined ? { retryAfterMs: refused.retryAfterMs } : {})
            });
          }

          logWorkerError({
            category: 'PLATFORM_PUBLISH',
            code: refused ? 'PLATFORM_PUBLISH_REFUSED' : 'PLATFORM_PUBLISH_FAILED',
            platform,
            error
          });
          const failure: PlatformPublishFailure = {
            platform,
            status: 'FAILED',
            errorMessage: readPublicPublishFailureMessage(error, platform)
          };
          if (!refused) await recordEarly(failure);
          return failure;
        }
      }

      throw new Error('Publish retry loop exited unexpectedly');
    })
  );
  const platformResults = settledResults.filter(
    (result): result is PlatformPublishResult => result !== undefined
  );
  const unconfirmed = unconfirmedPlatforms.size > 0 ? { unconfirmedPlatforms: [...unconfirmedPlatforms] } : {};
  const providerRefusal = summarizeProviderRefusals(refusals);
  if (pendingPlatforms.size > 0) {
    // The post stays PUBLISHING: final results are saved now, the waiting
    // platforms already are, and the background check finishes the post.
    if (platformResults.length > 0) {
      await platformPublishStore.recordResults({ postId: jobData.postId, results: platformResults });
    }
    return {
      postId: jobData.postId,
      status: 'PUBLISHING',
      platformResults,
      pendingPlatforms: [...pendingPlatforms],
      ...(requiresReconciliation ? { requiresReconciliation: true as const } : {}),
      ...(providerRefusal ? { providerRefusal } : {}),
      ...(unsentPlatforms.size > 0 ? { unsentPlatforms: [...unsentPlatforms] } : {}),
      ...unconfirmed,
      cleanup: { status: 'SKIPPED', ...readCleanupMedia(jobData) }
    };
  }
  if (deferProviderRefusals && providerRefusal && refusals.length === uniquePlatforms.length &&
      !requiresReconciliation) {
    // The provider created nothing for any platform: record nothing, so the
    // caller can hand the post back to the queue unchanged.
    return {
      postId: jobData.postId,
      status: 'DEFERRED',
      platformResults: [],
      providerRefusal,
      cleanup: { status: 'SKIPPED', ...readCleanupMedia(jobData) }
    };
  }
  const status = getWorkerStatus(platformResults);

  await platformPublishStore.recordResults({
    postId: jobData.postId,
    results: platformResults
  });

  const cleanupKeys = [...new Set(
    [jobData.videoS3Key, ...platformVideoStorageKeys(jobData.platformVideoS3Keys), jobData.coverImageS3Key].filter(
      (key): key is string => typeof key === 'string' && key.length > 0
    )
  )];
  const cleanupMedia = readCleanupMedia(jobData);
  const unsent = unsentPlatforms.size > 0 ? { unsentPlatforms: [...unsentPlatforms] } : {};

  if (status === 'PUBLISHED' && cleanupKeys.length > 0 && deleteVideoAfterPublish) {
    const cleanupResults = await Promise.all(
      cleanupKeys.map(async (key) => {
        try {
          await storage.deleteVideo(key);
          return true;
        } catch (error) {
          logWorkerError({
            category: 'MEDIA_CLEANUP',
            code: 'MEDIA_CLEANUP_FAILED',
            error
          });
          return false;
        }
      })
    );
    const cleanupFailed = cleanupResults.some((succeeded) => !succeeded);

    return {
      postId: jobData.postId,
      status,
      platformResults,
      ...(requiresReconciliation ? { requiresReconciliation: true as const } : {}),
      ...(providerRefusal ? { providerRefusal } : {}),
      cleanup: {
        status: cleanupFailed ? 'FAILED' : 'DELETED',
        ...cleanupMedia,
        ...(cleanupFailed ? { errorMessage: publicCleanupErrorMessage } : {})
      }
    };
  }

  return {
    postId: jobData.postId,
    status,
    platformResults,
    ...(requiresReconciliation ? { requiresReconciliation: true as const } : {}),
    ...(providerRefusal ? { providerRefusal } : {}),
    ...unsent,
    ...unconfirmed,
    cleanup: {
      status: 'SKIPPED',
      ...cleanupMedia
    }
  };
};

/** Maps a worker result to the post-level status stored on the Post row. */
export const mapWorkerStatusToPostStatus = (
  status: PublishWorkerResult['status']
): PostStatus => {
  if (status === 'PUBLISHED') {
    return 'PUBLISHED';
  }

  if (status === 'PARTIAL_FAILED') {
    return 'PARTIAL_PUBLISHED';
  }

  if (status === 'SKIPPED' || status === 'DEFERRED' || status === 'PUBLISHING') {
    throw new Error('Skipped, deferred or still publishing jobs do not map to a final post status');
  }

  return 'FAILED';
};

const createSkippedPublishResult = (jobData: BullMqPublishJobData): PublishWorkerResult => ({
  postId: jobData.postId,
  status: 'SKIPPED',
  platformResults: [],
  cleanup: { status: 'SKIPPED', ...readCleanupMedia(jobData) }
});

/**
 * Publishes a job AND advances the post status (QUEUED -> PUBLISHING ->
 * PUBLISHED/PARTIAL_PUBLISHED/FAILED). Shared by the in-process scheduler and
 * the BullMQ worker so both keep the post status in sync; previously only the
 * scheduler did, leaving BullMQ-published posts stuck at QUEUED forever.
 */
export const processPublishJobForPost = async ({
  jobData,
  postStore,
  publisher = createMockPlatformPublisher(),
  storage = createMockVideoStorageCleaner(),
  platformPublishStore = createInMemoryPlatformPublishStore(),
  notifier = createNoopPublishNotifier(),
  assertOwnerActive,
  runWithActiveOwner,
  readOwnerPlan,
  deleteVideoAfterPublish = false,
  now = () => new Date().toISOString(),
  deferProviderRefusals = false,
  deferUnconfirmedResults = false,
  sendThrownFailurePush = () => true
}: {
  jobData: BullMqPublishJobData;
  postStore: PostStore;
  publisher?: PlatformPublisher;
  storage?: VideoStorageCleaner;
  platformPublishStore?: PlatformPublishStore;
  notifier?: PublishNotifier;
  assertOwnerActive?: (ownerId: string) => Promise<void>;
  runWithActiveOwner?: RunWithActiveOwner;
  // Re-checks the owner's plan for scheduled posts; omitted where the plan
  // cannot be re-read (local mock development).
  readOwnerPlan?: ReadOwnerPlan;
  deleteVideoAfterPublish?: boolean;
  now?: () => string;
  // When the provider refuses every platform before creating anything, put
  // the post back to QUEUED with its schedule unchanged (no result, no
  // notification) instead of failing it. Only the in-process scheduler, which
  // polls due posts again, opts in.
  deferProviderRefusals?: boolean;
  // See processPublishJob. A platform still processed by the provider keeps
  // the post PUBLISHING (status 'PUBLISHING', no push); the in-process
  // scheduler's background result check finishes it. Only that scheduler,
  // which runs the check, opts in.
  deferUnconfirmedResults?: boolean;
  // Asked once a failure thrown after the claim has stored FAILED: whether
  // the FAILED push goes out here. Yes by default, since a BullMQ retry finds
  // the post FAILED and stops. The in-process scheduler answers no while it
  // takes the failure over (it may try the post again), so a member never
  // hears "failed" before a retry that may still publish.
  sendThrownFailurePush?: () => boolean;
}): Promise<PublishWorkerResult> => {
  // Scheduling is a paid feature. Read the plan before the owner lifetime and
  // the claim: a read failure then leaves the post QUEUED for the caller's
  // pre-publish retry and never retains the owner's operation ticket.
  const ownerPlanEnded =
    jobData.status === 'SCHEDULED' && readOwnerPlan && jobData.userId
      ? (await readOwnerPlan(jobData.userId)) === 'BASIC'
      : false;

  const processForOwner = async (): Promise<PublishWorkerResult> => {
    if (!jobData.userId) {
      throw new Error('Publish job owner is required to read current post content');
    }

    if (assertOwnerActive && jobData.userId) {
      await assertOwnerActive(jobData.userId);
    }

    // With an ended plan, one atomic claim also reports whether the row was
    // still scheduled (fail it) or switched to Publish now (publish it as
    // post-now, which is not plan-checked). A single step leaves no gap in
    // which a schedule rollback could strand the row without a job.
    const claimInput = { postId: jobData.postId, expectedRunAt: jobData.runAt };
    let claimed: boolean;
    let claimedAsScheduled = false;
    if (ownerPlanEnded) {
      const claimedSchedule = await postStore.claimForPublishWithSchedule(claimInput);
      claimed = claimedSchedule !== undefined;
      claimedAsScheduled = claimedSchedule === 'scheduled';
    } else {
      claimed = await postStore.claimForPublish(claimInput);
    }

    if (!claimed) {
      return createSkippedPublishResult(jobData);
    }

    // Best-effort push: never let a notification failure affect publishing.
    // `failedPlatforms` lets the push name them; a whole-post failure (plan
    // ended, thrown error) keeps the generic text.
    const notify = async (
      outcome: PostStatus, failedPlatforms: Platform[] = [], unconfirmedPlatforms: Platform[] = [],
      draftPlatforms: Platform[] = []
    ) => {
      try {
        await notifier.notifyPublishResult({
          userId: jobData.userId,
          postId: jobData.postId,
          outcome: outcome as 'PUBLISHED' | 'PARTIAL_PUBLISHED' | 'FAILED',
          ...(failedPlatforms.length > 0 ? { failedPlatforms } : {}),
          ...(unconfirmedPlatforms.length > 0 ? { unconfirmedPlatforms } : {}),
          ...(draftPlatforms.length > 0 ? { draftPlatforms } : {})
        });
      } catch {
        // Swallow: the post status is already persisted; push is non-critical.
      }
    };
    // A thrown failure returns the post's units only when no provider call
    // was made (nothing can have gone out).
    let providerCalled = false;
    const trackedPublisher: PlatformPublisher = {
      publish: async (input) => {
        providerCalled = true;
        return publisher.publish(input);
      }
    };

    try {
      if (assertOwnerActive && jobData.userId) {
        await assertOwnerActive(jobData.userId);
      }

      if (claimedAsScheduled) {
        // Never contact a provider. Nothing went out, so every unit goes back.
        const platformResults: PlatformPublishResult[] = jobData.platforms.map((platform) => ({
          platform,
          status: 'FAILED',
          errorMessage: paidPlanRequiredPublishError
        }));
        await platformPublishStore.recordResults({ postId: jobData.postId, results: platformResults });
        await postStore.updateStatus({ postId: jobData.postId, status: 'FAILED' });
        await returnUnsentPostUnits({
          postStore, postId: jobData.postId, userId: jobData.userId, platforms: jobData.platforms
        });
        await notify('FAILED');
        return { ...createSkippedPublishResult(jobData), status: 'FAILED', platformResults };
      }

      // Queue data (and the memory scheduler's poll) can predate a caption
      // edit or a platform removed after its social account moved to another
      // member or left. Once claimed, those edits cannot pass their QUEUED CAS,
      // so one owner-scoped read gives a stable caption, settings, platform
      // list and account targets for every retry and destination: a removed
      // platform is neither sent nor counted as FAILED. Fail closed rather
      // than sending the enqueue snapshot.
      const claimedPost = await postStore.findOwned({
        postId: jobData.postId, userId: jobData.userId
      });
      if (!claimedPost || claimedPost.status !== 'PUBLISHING' ||
        !Array.isArray(claimedPost.platforms) || claimedPost.platforms.length === 0) {
        throw new Error('Claimed publish post is unavailable');
      }
      const { platformVideoS3Keys: _queuedPlatformVideos, ...queuedJobData } = jobData;
      const currentJobData: BullMqPublishJobData = {
        ...queuedJobData,
        caption: claimedPost.caption,
        // The stored post decides which file each platform gets, so a job
        // enqueued before this field existed still sends the right copy.
        ...(claimedPost.platformVideoS3Keys
          ? { platformVideoS3Keys: structuredClone(claimedPost.platformVideoS3Keys) }
          : {}),
        platforms: [...claimedPost.platforms],
        platformSettings: claimedPost.platformSettings
          ? structuredClone(claimedPost.platformSettings)
          : undefined,
        platformTargets: claimedPost.platformTargets
          ? structuredClone(claimedPost.platformTargets)
          : undefined
      };
      const result = await processPublishJob({
        jobData: currentJobData,
        publisher: trackedPublisher,
        storage,
        platformPublishStore,
        deleteVideoAfterPublish,
        deferProviderRefusals,
        deferUnconfirmedResults,
        now
      });
      if (result.status === 'DEFERRED') {
        // Nothing was created anywhere. The claim changed only the status, so
        // QUEUED restores the post as it was (same schedule); it is due again.
        await postStore.updateStatus({ postId: jobData.postId, status: 'QUEUED' });
        return result;
      }
      if (result.requiresReconciliation && jobData.userId) {
        // A resolved FAILED result can still represent provider-side work whose
        // outcome is unknown. Keep its durable ticket until operator reconciliation.
        retainCurrentOwnerOperation(jobData.userId);
      }
      if (result.status === 'PUBLISHING') {
        // Still being processed by the provider: the post stays PUBLISHING
        // and the background result check sets its status and sends the one
        // push. Platforms that surely failed get their units back now.
        await returnUnsentPostUnits({
          postStore, postId: jobData.postId, userId: jobData.userId, platforms: result.unsentPlatforms
        });
        return result;
      }
      const postStatus = mapWorkerStatusToPostStatus(result.status);

      await postStore.updateStatus({
        postId: jobData.postId,
        status: postStatus,
        // Only stamp a publish time when something actually went live.
        publishedAt: postStatus === 'FAILED' ? undefined : now()
      });
      // Before the push, so the app the member opens shows the unit back.
      await returnUnsentPostUnits({
        postStore, postId: jobData.postId, userId: jobData.userId, platforms: result.unsentPlatforms
      });

      await notify(postStatus, result.platformResults
        .filter((platformResult) => platformResult.status === 'FAILED')
        .map((platformResult) => platformResult.platform), result.unconfirmedPlatforms,
        readDraftPlatforms(result.platformResults));

      return result;
    } catch (error) {
      await postStore.updateStatus({ postId: jobData.postId, status: 'FAILED' });
      // No answers this while it may still retry the post itself.
      if (sendThrownFailurePush()) {
        if (!providerCalled) {
          await returnUnsentPostUnits({
            postStore, postId: jobData.postId, userId: jobData.userId, platforms: jobData.platforms
          });
        }
        await notify('FAILED');
      }
      throw error;
    }
  };

  if (runWithActiveOwner) {
    if (!jobData.userId) {
      throw new Error('Publish job owner is required for account work coordination');
    }
    return runWithActiveOwner(jobData.userId, processForOwner);
  }
  return processForOwner();
};
