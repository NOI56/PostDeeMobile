import type { RunWithActiveOwner } from '../account/ownerOperationQueue.js';
import type { NotifyFirstComment } from '../notifications/firstCommentNotifier.js';
import { type PublishNotifier, readDraftPlatforms } from '../notifications/publishNotifier.js';
import type {
  PlatformPublishStore,
  ProviderPublishOutcome,
  ProviderPublishRow,
  ProviderPublishStore
} from '../platformPublishes/platformPublishStore.js';
import { readEffectivePlatformCaption } from '../posts/platformSettings.js';
import { PlatformCaptionValidationError, readPlatformCaptionIssue } from '../posts/platformCaptionValidation.js';
import { buildPlatformTarget, isSamePlatformTarget } from '../posts/platformTargets.js';
import {
  maxDuePostsPerPoll,
  type DuePost,
  type DuePostCursor,
  type Platform,
  type PostStore,
  type QueuedPost
} from '../posts/postStore.js';
import { PlatformNotAvailableError } from '../posts/threadsPlatform.js';
import { readBrandPlatform, type AutomaticPlatform } from '../reminders/reminderChannels.js';
import { findSocialAccountForTarget } from '../socialConnections/socialAccountTargets.js';
import {
  SocialAccountLockedError,
  SocialAccountReconnectRequiredError,
  readConnectionProvider,
  readConnectionSetNumber,
  type SocialConnectionStore
} from '../socialConnections/socialConnectionStore.js';
import { canSchedulePosts, readSocialAccountSetLimit } from '../subscriptions/subscriptionEntitlements.js';
import type { ReadOwnerSocialAccountSetLimit } from '../subscriptions/socialAccountSetLimit.js';
import type { SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { ManagedUploadServiceError } from '../uploads/managedUploadService.js';
import { UploadSessionConflictError } from '../uploads/uploadSessionStore.js';
import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';
import { aggregateFinalPlatformResults } from '../../workers/interruptedPublishRecovery.js';
import { readPlatformSettingsForPublish, readRequestedDeliveryOutcome } from '../../workers/platformDeliveryOutcome.js';
import { providerRefusalPauseMs } from '../../workers/publishScheduler.js';
import {
  PlatformPublishRejectionError,
  PublishOutcomeUnknownError,
  processPublishJobForPost,
  readPublicPublishFailureMessage,
  type PlatformPublisher
} from '../../workers/publishWorker.js';
import { paidPlanRequiredPublishError, type ReadOwnerPlan } from '../../workers/scheduledPublishPlan.js';
import {
  PostProxyApiError,
  PostProxyRequestError,
  isPostProxyForbidden,
  isPostProxyKeyRefused,
  type PostProxyClient,
  type PostProxyCreatePostInput,
  type PostProxyPostPlatform
} from './postProxyClient.js';
import {
  createPostProxyFirstCommentChecks,
  postProxyFirstCommentCheckIntervalMs,
  readAutomaticFirstComment,
  readFirstCommentFirstCheckAt
} from './postProxyFirstCommentChecks.js';
import {
  owePostProxyDelete,
  postProxyPendingDeleteRetryDelaysMs,
  readPostProxyPendingDeleteRetryMs,
  type PostProxyPendingDeleteStore
} from './postProxyPendingDeleteStore.js';
import {
  buildPostProxyIdempotencyKey,
  buildPostProxyPlatformParameters,
  postProxyPlatformByPlatform,
  resolvePlatformVideoKey
} from './postProxyPostMapping.js';
import type { PostProxyWebhookEvent, PostProxyWebhookHandlers } from './postProxyWebhookRoutes.js';
import type { ProviderWebhookEventStore } from './providerWebhookEventStore.js';

/**
 * PostProxy publishing. PostProxy holds the schedule: every platform row of
 * a new post is handed to PostProxy right away (with scheduled_at for a
 * scheduled post), and results come back by signed webhook. Nothing here
 * publishes through the in-process publisher. With SOCIAL_PUBLISHER=postproxy
 * it runs for every new post; after a rollback to postpeer (PostProxy key
 * kept) it keeps running for the posts already made for PostProxy.
 *
 * - Outbox: PENDING rows not yet accepted are created at PostProxy, one
 *   PostProxy post per platform row, with a stable idempotency key. The plan
 *   (scheduled posts) and the account set are checked again right before.
 * - A row not handed over 24 hours after it was due fails, even while
 *   PostProxy refuses calls.
 * - A 401 (our key refused) pauses every PostProxy call. A 403 never pauses
 *   anyone: it stays with its own post, which waits with the usual backoff.
 *   A create PostProxy keeps refusing fails as reconnect required only once
 *   another group's create went through; see handleForbiddenCreate.
 * - Webhooks: platform_post.* and media.failed move a row from PENDING to
 *   PUBLISHED or FAILED (compare-and-set, so duplicates are harmless).
 * - Reconciler: accepted rows still PENDING 15 minutes after their time are
 *   read back from PostProxy in case a webhook was lost; a post PostProxy no
 *   longer has (or has without this platform) fails at once. A row handed
 *   over more than 30 minutes before its time is also read once 10 minutes
 *   after acceptance: a result webhook that came before the row was saved as
 *   accepted names a post id we did not know yet and is acknowledged
 *   unapplied (it may be the other environment's post), so an early failure
 *   would otherwise stay hidden until after the post's time. A row still
 *   waiting then (or a read that failed) is next checked 15 minutes after
 *   its time, as before.
 * - When every platform of a post is final, the post status is set once and
 *   the one push is sent. A platform that never reached the social platform
 *   gets its post unit back first, once.
 * - PostProxy deletes that fail while the local change goes on are owed and
 *   retried until PostProxy confirms (postProxyPendingDeleteStore).
 * - A row published with an automatic first comment starts its first
 *   comment check in the same write; the checks run at most once a minute
 *   (postProxyFirstCommentChecks.ts).
 * - Legacy QUEUED posts (made for PostPeer) fail with
 *   SOCIAL_ACCOUNT_RECONNECT_REQUIRED when due (postproxy mode only); they
 *   are never sent, and their units are returned.
 */

// Fixed member-facing messages (English; the app and admin console translate
// known ones). Provider text stays in providerLastError only.
export const postProxyPlatformRejectedMessages: Record<AutomaticPlatform, string> = {
  TIKTOK: 'TikTok did not accept this post. Check the TikTok account and the video before trying again.',
  YOUTUBE_SHORTS: 'YouTube did not accept this post. Check the YouTube channel and the video before trying again.',
  INSTAGRAM_REELS: 'Instagram did not accept this post. Check the Instagram account and the video before trying again.',
  FACEBOOK_REELS: 'Facebook did not accept this post. Check the Facebook Page and the video before trying again.',
  THREADS: 'Threads did not accept this post. Check the Threads account, the topic and the video before trying again.'
};
export const postProxyPostRejectedMessage =
  'This post could not be prepared for publishing. Check the video and the post settings before trying again.';
export const postProxyMediaFailedMessage =
  'The video could not be processed for publishing. Export the video again before trying again.';
// PostProxy no longer has the post, or has it without this platform: it was
// never sent.
export const postProxyPostLostMessage = 'This post was not sent. Post it again.';
// YouTube refused the upload because an upload limit was reached (the daily
// upload quota of the app that uploads, or the channel's own limit), not
// because of the video. PostProxy does not retry these (its support,
// 2026-11-28), so the member is told to try later and the unit goes back
// (owner decision, 2026-11-28).
export const postProxyYouTubeUploadLimitMessage =
  'The YouTube upload limit was reached, so this video was not posted. This is not a problem with your video. Try again later.';

// Create retries: 30 s, 1, 2, 5, then every 10 minutes.
export const postProxyRetryDelaysMs = [30_000, 60_000, 120_000, 300_000, 600_000] as const;
// A row that cannot be handed over fails this long after it was due.
export const postProxyCreateGiveUpMs = 24 * 60 * 60_000;
// After acceptance, the first result check is this long after the post's time.
export const postProxyResultCheckDelayMs = 15 * 60_000;
// A row accepted more than this long before its time gets one early result
// check this long after acceptance (see the reconciler above).
export const postProxyEarlyResultCheckLeadMs = 30 * 60_000;
export const postProxyEarlyResultCheckDelayMs = 10 * 60_000;
// Result checks that find the post still processing repeat this often.
export const postProxyResultRecheckMs = 15 * 60_000;
// Result checks that could not reach PostProxy repeat sooner.
export const postProxyResultRetryMs = 5 * 60_000;
// An accepted row with no result this long after its time fails as unconfirmed.
export const postProxyResultGiveUpMs = 72 * 60 * 60_000;
// The API key was refused: every PostProxy call waits this long.
export const postProxyUnauthorizedPauseMs = 10 * 60_000;
// A create PostProxy refuses with 403 (naming no plan or limit) fails on its
// 403 number this many, counting only those 403s, and only if a create for
// another group went through after its first 403 (handleForbiddenCreate).
// With the create retries above, at the earliest about 8.5 minutes after the
// first 403.
export const postProxyForbiddenMaxAttempts = 5;
// A create answered 404 for a profile PostProxy still has (or for every
// lookup, as a wrong base URL does): creates wait this long.
export const postProxyNotFoundPauseMs = 10 * 60_000;
export const postProxyReconcileIntervalMs = 5 * 60_000;
// The settle sweep also reads posts with a platform finished this recently.
export const postProxySettleLookbackMs = 6 * 60 * 60_000;
export const postProxyWebhookPurgeIntervalMs = 24 * 60 * 60_000;
export const postProxyWebhookRetentionMs = 30 * 24 * 60 * 60_000;
// A scheduled time closer than this is sent as "publish now".
const minScheduleLeadMs = 30_000;
// A scheduled post's video and Instagram cover URLs stay valid this long past
// its time (PostProxy may retry a publish), within the 7-day limit of a
// signed URL.
export const postProxyScheduledMediaUrlMarginMs = 24 * 60 * 60_000;
// An owner being deleted is not tried again sooner than this.
const ownerUnavailableRetryMs = 60_000;

export type PostProxyPauseReason = 'UNAUTHORIZED' | 'NO_CREDITS' | 'RATE_LIMITED' | 'UNAVAILABLE' | 'NOT_FOUND';

const pauseLogCodes: Record<PostProxyPauseReason, string> = {
  UNAUTHORIZED: 'PUBLISH_PROVIDER_UNAUTHORIZED',
  NO_CREDITS: 'PUBLISH_PROVIDER_NO_CREDITS',
  RATE_LIMITED: 'PUBLISH_PROVIDER_RATE_LIMITED',
  UNAVAILABLE: 'PUBLISH_PROVIDER_UNAVAILABLE',
  NOT_FOUND: 'PUBLISH_PROVIDER_NOT_FOUND'
};

// Pauses that stop only new posts. Result checks, deletes and the schedule
// guard keep running through them (they create nothing).
const createOnlyPauses: ReadonlySet<PostProxyPauseReason> = new Set(['NO_CREDITS', 'NOT_FOUND']);

// Only the owner can fix these; they also go to monitoring.
const monitoredPauses: Partial<Record<PostProxyPauseReason, { message: string; operation: string }>> = {
  UNAUTHORIZED: { message: 'PostProxy refused the API key', operation: 'postproxy.unauthorized' },
  NO_CREDITS: { message: 'PostProxy refused posts for payment', operation: 'postproxy.noCredits' },
  NOT_FOUND: { message: 'PostProxy answered 404 for a profile it still has', operation: 'postproxy.notFound' }
};

const maxRateLimitPauseMs = 10 * 60_000;

type Pause = { reason: PostProxyPauseReason; retryAfterMs?: number };

// Thrown by preparation steps whose failure is local and passing (a store
// or storage read); the row is tried again later.
class RetryLaterError extends Error {
  constructor(readonly detail: string) {
    super(detail);
    this.name = 'RetryLaterError';
  }
}

// A scheduled post whose paid plan ended before it was handed over.
class PaidPlanEndedError extends Error {
  constructor() {
    super('The paid plan ended before the post was handed over');
    this.name = 'PaidPlanEndedError';
  }
}

type SocialAccountReader = Pick<SocialConnectionStore, 'listConnections' | 'listAccountSets'> &
  Required<Pick<SocialConnectionStore, 'listPostProxyGroups'>>;

export type PostProxyPublishing = {
  // One scheduler poll: outbox, legacy posts (postproxy mode), owed deletes,
  // and (when due) the 24-hour give-up, the reconciler, the settle sweep and
  // webhook housekeeping. Each step runs whatever the others did.
  runOnce: () => Promise<void>;
  sendOutboxOnce: () => Promise<void>;
  failOverdueOutboxOnce: () => Promise<void>;
  failLegacyPostsOnce: () => Promise<void>;
  reconcileOnce: () => Promise<void>;
  settleStuckPostsOnce: () => Promise<void>;
  retryPendingDeletesOnce: () => Promise<void>;
  purgeWebhookEventsOnce: () => Promise<void>;
  // Due first comment checks (nothing without a first comment store).
  checkFirstCommentsOnce: () => Promise<void>;
  webhookHandlers: PostProxyWebhookHandlers;
  // Every PostProxy call is paused (401, 429, 5xx, network). A 402 or an
  // unconfirmed 404 pauses only creates (see isCreatePaused). A 403 never
  // pauses: it stays with its own post.
  isPaused: () => boolean;
  isCreatePaused: () => boolean;
  settlePost: SettlePostProxyPost;
};

const readRecord = (value: unknown): Record<string, unknown> | undefined =>
  typeof value === 'object' && value !== null && !Array.isArray(value)
    ? (value as Record<string, unknown>)
    : undefined;

const readString = (value: unknown): string | undefined =>
  typeof value === 'string' && value.trim() ? value.trim() : undefined;

const readIsoTime = (value: unknown): string | undefined => {
  const text = readString(value);
  if (!text) return undefined;
  const time = Date.parse(text);
  return Number.isFinite(time) ? new Date(time).toISOString() : undefined;
};

// Internal detail for providerLastError: PostProxy's summary and the
// platform's code and message. Bounded and sanitized by the store.
const describePlatformError = (value: {
  error?: unknown;
  errorDetails?: unknown;
}): string | undefined => {
  const details = readRecord(value.errorDetails);
  const parts = [
    readString(value.error),
    readString(details?.platform_error_code ?? details?.platformErrorCode),
    readString(details?.platform_error_message ?? details?.platformErrorMessage),
    readString(details?.postproxy_note ?? details?.postproxyNote)
  ].filter((part): part is string => Boolean(part));
  return parts.length > 0 ? parts.join(' | ') : undefined;
};

export const describePostProxyError = (error: unknown): string => {
  if (error instanceof PostProxyApiError) {
    return [`${error.kind}${error.status === undefined ? '' : ` ${error.status}`}`, ...error.messages].join(' | ');
  }
  if (error instanceof PostProxyRequestError) return error.kind;
  if (error instanceof RetryLaterError) return `local: ${error.detail}`;
  // Local errors carry fixed messages from our own code, never provider text.
  return error instanceof Error ? `local: ${error.name}: ${error.message}` : 'local: unknown';
};

// A create retry's reason for the log: a short code built only from our own
// fixed words and PostProxy's error kind and status, never its messages.
export const readCreateRetryReason = (error: unknown): string => {
  if (error instanceof PostProxyApiError) {
    return `api_${error.kind}${error.status === undefined ? '' : `_${error.status}`}`;
  }
  if (error instanceof PostProxyRequestError) return `request_${error.kind}`;
  if (error instanceof RetryLaterError) return `local_${error.detail.replace(/[^a-z0-9]+/gi, '_').toLowerCase()}`;
  return 'local_unknown';
};

const isOwnerUnavailableError = (error: unknown) =>
  error instanceof UploadSessionConflictError ||
  (error instanceof ManagedUploadServiceError && error.code === 'ACCOUNT_DELETION_IN_PROGRESS');

// YouTube's limit reasons (quotaExceeded and the like), its quota message, or
// a note naming the upload limit, anywhere in the failure detail.
export const youTubeUploadLimitPattern =
  /\b(?:quotaExceeded|dailyLimitExceeded|rateLimitExceeded|userRateLimitExceeded|uploadLimitExceeded)\b|\bquota\b|\bupload limit\b|exceeded the number of videos/i;
const isYouTubeUploadLimit = (platform: Platform, detail: string | undefined) =>
  platform === 'YOUTUBE_SHORTS' && detail !== undefined && youTubeUploadLimitPattern.test(detail);

// A TikTok frame rate rejection and a YouTube upload limit keep their own
// messages.
const readPlatformFailureMessage = (platform: Platform, detail: string | undefined) =>
  isYouTubeUploadLimit(platform, detail)
    ? postProxyYouTubeUploadLimitMessage
    : platform === 'TIKTOK' && detail && /\bframe_rate_check_failed\b/i.test(detail)
      ? readPublicPublishFailureMessage(new PlatformPublishRejectionError(), platform)
      : postProxyPlatformRejectedMessages[readBrandPlatform(platform)];

// The member-facing message for a preparation failure (nothing was sent).
const readPreparationFailureMessage = (error: unknown, platform: Platform) =>
  error instanceof PaidPlanEndedError ? paidPlanRequiredPublishError : readPublicPublishFailureMessage(error, platform);

// When a row is due: its stored due time, or the post's time if that is
// later (the post is the source of truth for its schedule).
export const readPostProxyRowDueMs = (
  row: Pick<ProviderPublishRow, 'providerDueAt'>,
  post: Pick<QueuedPost, 'scheduledAt' | 'createdAt'>
) => Math.max(Date.parse(row.providerDueAt ?? post.createdAt), post.scheduledAt ? Date.parse(post.scheduledAt) : 0);

// Sets a PostProxy post's final status once every current platform is final,
// and sends the one push. Before that, every platform that failed without
// reaching the social platform (`refundable`) gets its post unit back, once
// (refundProviderPlatform is idempotent). Safe to call any number of times:
// the status write is a compare-and-set, so only the first caller pushes.
// Shared by the outbox, webhooks, reconciler, post changes and the schedule
// guard, which call it after every row they finish.
export type SettlePostProxyPost = (postId: string, userId: string) => Promise<void>;

export const createPostProxyPostSettler = ({
  postStore,
  platformPublishStore,
  notifier,
  onPostSettled
}: {
  postStore: Pick<PostStore, 'findOwned' | 'finalizeProviderPublish' | 'refundProviderPlatform'>;
  platformPublishStore: Pick<PlatformPublishStore, 'listForPostIds' | 'provider'>;
  notifier: PublishNotifier;
  onPostSettled?: (postId: string) => Promise<void>;
}): SettlePostProxyPost => {
  const { listForPostIds, provider } = platformPublishStore;
  const { finalizeProviderPublish, refundProviderPlatform } = postStore;
  if (!listForPostIds || !finalizeProviderPublish) {
    throw new Error('Settling PostProxy posts requires readable results and post finalization');
  }
  const bestEffort = async (operation: () => Promise<void>) => {
    try {
      await operation();
    } catch {
      // A push or queue bookkeeping must not change a stored result.
    }
  };
  // False when a refund could not be stored: the status then waits, so the
  // next settle (a later row result or the settle sweep) tries again.
  const refundUnsentPlatforms = async (post: QueuedPost) => {
    if (!provider || !refundProviderPlatform) return true;
    try {
      for (const row of await provider.listForPost(post.id)) {
        if (row.status !== 'FAILED' || !row.refundable || !post.platforms.includes(row.platform) ||
            post.refundedPlatforms?.includes(row.platform)) continue;
        await refundProviderPlatform({ postId: post.id, userId: post.userId, platform: row.platform });
      }
      return true;
    } catch (error) {
      reportMonitoringError(error, { operation: 'postproxy.refund' });
      return false;
    }
  };
  return async (postId, userId) => {
    const post = await postStore.findOwned({ postId, userId });
    if (!post || post.publishProvider !== 'POSTPROXY' ||
        (post.status !== 'QUEUED' && post.status !== 'PUBLISHING')) return;
    if (!await refundUnsentPlatforms(post)) return;
    const records = (await listForPostIds([postId])).filter((record) => record.postId === postId);
    const results = [...new Set(post.platforms)].map((platform) =>
      records.find((record) => record.platform === platform));
    if (results.length === 0 ||
        results.some((record) => !record || (record.status !== 'PUBLISHED' && record.status !== 'FAILED'))) {
      return;
    }
    const finalResults = results as NonNullable<typeof results[number]>[];
    const { status, publishedAt } = aggregateFinalPlatformResults(finalResults);
    if (!await finalizeProviderPublish({ postId, status, ...(publishedAt ? { publishedAt } : {}) })) return;
    // The push names the failed destinations, except when an ended plan
    // failed them all: nothing there is the channel's to fix.
    const failed = finalResults.filter((record) => record.status === 'FAILED');
    const failedPlatforms = failed.every((record) => record.errorMessage === paidPlanRequiredPublishError)
      ? [] : failed.map((record) => record.platform);
    // A TikTok inbox draft: the push says to finish it in TikTok.
    const draftPlatforms = readDraftPlatforms(finalResults);
    await bestEffort(() => notifier.notifyPublishResult({
      userId, postId, outcome: status, ...(failedPlatforms.length > 0 ? { failedPlatforms } : {}),
      ...(draftPlatforms.length > 0 ? { draftPlatforms } : {})
    }));
    await bestEffort(async () => { await onPostSettled?.(postId); });
  };
};

export const createPostProxyPublishing = ({
  client,
  postStore,
  platformPublishStore,
  socialConnectionStore,
  resolveMediaUrl,
  notifier,
  assertOwnerActive,
  runWithOwnerLifetime,
  readOwnerPlan,
  multiAccountEnabled = false,
  tikTokDirectPostEnabled = false,
  tikTokPrivateOnly = false,
  readAccountSetLimit,
  failLegacyPosts = true,
  webhookEventStore,
  pendingDeletes,
  onPostSettled,
  onPauseStarted,
  notifyFirstComment,
  now = () => new Date(),
  maxConcurrentOwners = 4,
  batchSize = 50
}: {
  client: PostProxyClient;
  postStore: PostStore;
  platformPublishStore: PlatformPublishStore;
  socialConnectionStore: Pick<SocialConnectionStore, 'listConnections' | 'listAccountSets' | 'listPostProxyGroups'>;
  // A signed download URL valid for at least an hour, or at least
  // `minExpiresInSeconds` when asked (capped at 7 days by the storage).
  // PostProxy's support said (2026-11-20) it copies the video into its own
  // storage when it accepts the post, which a long-scheduled real post has
  // not proven yet, and when it reads an Instagram `cover_url` is not known.
  // So a scheduled post's video and cover URLs both last until its time plus
  // a margin, as a safety net.
  resolveMediaUrl: (storageKey: string, options?: { minExpiresInSeconds?: number }) => Promise<string>;
  notifier: PublishNotifier;
  assertOwnerActive: (ownerId: string) => Promise<void>;
  runWithOwnerLifetime: RunWithActiveOwner;
  // Re-reads the plan for the paid-plan check of scheduled posts and the
  // account-set limit; missing (local mock plans) means no plan check, like
  // publish-time checks before PostProxy.
  readOwnerPlan?: ReadOwnerPlan;
  multiAccountEnabled?: boolean;
  // TIKTOK_DIRECT_POST_ENABLED, checked again right before each TikTok
  // Direct Post is handed over; missing means off (fail closed).
  tikTokDirectPostEnabled?: boolean;
  // POSTPROXY_TIKTOK_PRIVATE_ONLY: TikTok Direct Posts go as Only me.
  tikTokPrivateOnly?: boolean;
  // Included plus bought extra sets (socialAccountSetLimit.ts); missing means
  // the plan's limit, as before.
  readAccountSetLimit?: ReadOwnerSocialAccountSetLimit;
  // SOCIAL_PUBLISHER=postproxy only: legacy posts queued for PostPeer fail
  // when due. After a rollback the PostPeer scheduler sends them instead.
  failLegacyPosts?: boolean;
  webhookEventStore?: Pick<ProviderWebhookEventStore, 'purgeProcessed'>;
  // PostProxy deletes owed after a failure; retried every poll.
  pendingDeletes?: PostProxyPendingDeleteStore;
  onPostSettled?: (postId: string) => Promise<void>;
  // An administrator alert when a pause starts (never a member notice).
  // Best effort and not awaited.
  onPauseStarted?: (input: { reason: PostProxyPauseReason; resumeInSeconds: number }) => void | Promise<void>;
  // The member push when a first comment did not go up or could not be found.
  notifyFirstComment?: NotifyFirstComment;
  now?: () => Date;
  maxConcurrentOwners?: number;
  batchSize?: number;
}): PostProxyPublishing => {
  const provider: ProviderPublishStore | undefined = platformPublishStore.provider;
  if (!provider || !platformPublishStore.listForPostIds) {
    throw new Error('PostProxy publishing requires a platform publish store with provider state');
  }
  if (!postStore.finalizeProviderPublish) {
    throw new Error('PostProxy publishing requires a post store that can finalize PostProxy posts');
  }
  if (!socialConnectionStore.listPostProxyGroups) {
    throw new Error('PostProxy publishing requires PostProxy profile groups');
  }
  const accounts = socialConnectionStore as SocialAccountReader;
  const ownerLimit = Math.max(1, Math.floor(maxConcurrentOwners));
  const limit = Math.max(1, Math.floor(batchSize));

  let callsPausedUntilMs = 0;
  let createsPausedUntilMs = 0;
  let nextReconcileAtMs = 0;
  let nextPurgeAtMs = 0;
  let nextFirstCommentCheckAtMs = 0;
  let legacyCursor: DuePostCursor | undefined;
  const nowMs = () => now().getTime();
  const nowIso = () => now().toISOString();
  const isPaused = () => nowMs() < callsPausedUntilMs;
  const isCreatePaused = () => isPaused() || nowMs() < createsPausedUntilMs;

  // 403 bookkeeping for handleForbiddenCreate, kept in memory: the scheduler
  // runs in one instance, and a restart only delays a failure (counts and
  // evidence start again). Per waiting row: its 403s and how many creates
  // had gone through before the first one.
  type ForbiddenRow = { generation: number; refusals: number; createsBefore: number; lastRefusedAtMs: number };
  const forbiddenRows = new Map<string, ForbiddenRow>();
  // Accepted creates are numbered; the latest one, and the latest one for
  // any other group, tell whether a group other than a given one had a
  // create go through after a given number.
  let createsAccepted = 0;
  let latestCreate: { groupId: string; number: number } | undefined;
  let latestCreateOfAnotherGroup: { groupId: string; number: number } | undefined;
  const forbiddenKeyOf = (row: Pick<ProviderPublishRow, 'postId' | 'platform'>) => `${row.postId}:${row.platform}`;
  const noteCreateAccepted = (row: ProviderPublishRow, groupId: string) => {
    forbiddenRows.delete(forbiddenKeyOf(row));
    createsAccepted += 1;
    if (latestCreate && latestCreate.groupId !== groupId) latestCreateOfAnotherGroup = latestCreate;
    latestCreate = { groupId, number: createsAccepted };
  };
  const lastCreateOutsideGroup = (groupId: string) =>
    (latestCreate?.groupId !== groupId ? latestCreate : latestCreateOfAnotherGroup)?.number ?? 0;
  // A waiting row is tried at least every 10 minutes unless publishing is
  // paused, so a row not refused for a day has normally ended. Dropping one
  // still waiting only starts its count again, which delays a failure.
  const forgetEndedForbiddenRows = () => {
    const before = nowMs() - postProxyCreateGiveUpMs;
    for (const [key, state] of forbiddenRows) {
      if (state.lastRefusedAtMs < before) forbiddenRows.delete(key);
    }
  };

  // Codes and seconds only: never owners, posts or provider text.
  const pause = ({ reason, retryAfterMs }: Pause) => {
    const pauseMs = reason === 'UNAUTHORIZED' ? postProxyUnauthorizedPauseMs
      : reason === 'NOT_FOUND' ? postProxyNotFoundPauseMs
        : reason === 'RATE_LIMITED'
          ? Math.min(Math.max(retryAfterMs ?? 0, providerRefusalPauseMs.RATE_LIMITED), maxRateLimitPauseMs)
          : providerRefusalPauseMs[reason];
    const current = nowMs();
    const createOnly = createOnlyPauses.has(reason);
    const pausedUntil = createOnly ? createsPausedUntilMs : callsPausedUntilMs;
    const alreadyPaused = current < pausedUntil;
    const resumeAtMs = Math.max(pausedUntil, current + pauseMs);
    if (createOnly) createsPausedUntilMs = resumeAtMs; else callsPausedUntilMs = resumeAtMs;
    if (alreadyPaused) return;
    const resumeInSeconds = Math.round((resumeAtMs - current) / 1000);
    console.error('Social publishing paused', { code: pauseLogCodes[reason], resumeInSeconds });
    const monitored = monitoredPauses[reason];
    if (monitored) reportMonitoringError(new Error(monitored.message), { operation: monitored.operation });
    try {
      void Promise.resolve(onPauseStarted?.({ reason, resumeInSeconds })).catch(() => undefined);
    } catch {
      // An alert must never change publishing.
    }
  };

  const bestEffort = async (operation: () => Promise<void>) => {
    try {
      await operation();
    } catch {
      // A push or queue bookkeeping must not change a stored result.
    }
  };

  const settlePost = createPostProxyPostSettler({ postStore, platformPublishStore, notifier, onPostSettled });

  // Automatic first comment checks; built (and started by a publish) only
  // with a store that keeps them.
  const firstCommentChecks = platformPublishStore.firstComment
    ? createPostProxyFirstCommentChecks({
        client,
        store: platformPublishStore.firstComment,
        postStore,
        ...(notifyFirstComment ? { notify: notifyFirstComment } : {}),
        withOwner: (userId, work) => withOwner(userId, work),
        isPaused,
        onKeyRefused: () => pause({ reason: 'UNAUTHORIZED' }),
        now
      })
    : undefined;

  type RowOptions = { expectedProviderPostId?: string | null; lastError?: string; refundable?: boolean };

  const completeRow = async (
    row: Pick<ProviderPublishRow, 'postId' | 'userId' | 'platform'>,
    outcome: ProviderPublishOutcome,
    { expectedProviderPostId, lastError, refundable }: RowOptions = {}
  ) => {
    const changed = await provider.complete({
      postId: row.postId, platform: row.platform, outcome,
      ...(expectedProviderPostId !== undefined ? { expectedProviderPostId } : {}),
      ...(lastError ? { lastError } : {}),
      ...(refundable ? { refundable: true } : {})
    });
    if (changed) await settlePost(row.postId, row.userId);
    return changed;
  };

  // `refundable`: the platform never reached the social platform, so its
  // post unit goes back (see createPostProxyPostSettler).
  const failRow = (
    row: Pick<ProviderPublishRow, 'postId' | 'userId' | 'platform'>,
    errorMessage: string,
    options: RowOptions = {}
  ) => completeRow(row, { status: 'FAILED', errorMessage }, options);

  // Deletes a PostProxy post nothing locally points to any more. A failure
  // is owed and retried (retryPendingDeletesOnce) until PostProxy confirms.
  const deleteAtProvider = async (providerPostId: string, operation: string) => {
    try {
      await client.deletePost(providerPostId);
    } catch (error) {
      reportMonitoringError(error, { operation });
      await owePostProxyDelete(pendingDeletes, { providerPostId, now: nowIso(), lastError: describePostProxyError(error) });
    }
  };

  // Runs `work` inside the owner's operation lifetime, so account deletion
  // waits for it and an owner being deleted is skipped. `work` must not
  // throw: a thrown error would retain the owner's operation ticket. Any
  // error is returned instead.
  const withOwner = async (userId: string, work: () => Promise<void>): Promise<
    { status: 'done' } | { status: 'owner_unavailable' } | { status: 'error'; error: unknown }
  > => {
    try {
      return await runWithOwnerLifetime(userId, async () => {
        try {
          await assertOwnerActive(userId);
        } catch (error) {
          if (isOwnerUnavailableError(error)) return { status: 'owner_unavailable' as const };
          return { status: 'error' as const, error };
        }
        try {
          await work();
          return { status: 'done' as const };
        } catch (error) {
          return { status: 'error' as const, error };
        }
      });
    } catch (error) {
      // Admission refused: the owner is being deleted or busy.
      return isOwnerUnavailableError(error)
        ? { status: 'owner_unavailable' }
        : { status: 'error', error };
    }
  };

  const readPlan = async (userId: string): Promise<SubscriptionPlan | undefined> => {
    if (!readOwnerPlan) return undefined;
    try {
      return await readOwnerPlan(userId);
    } catch {
      throw new RetryLaterError('plan unavailable');
    }
  };

  // The member's PostProxy profile, group and (Facebook) Page for one row,
  // resolved like publish-time checks before PostProxy: the account bound to
  // the post, the plan's account-set limit, and an unchanged connection.
  const readLimit = async (userId: string, plan: SubscriptionPlan) => {
    if (!readAccountSetLimit) return multiAccountEnabled ? readSocialAccountSetLimit(plan, true) : 1;
    try {
      return await readAccountSetLimit(userId, plan);
    } catch {
      throw new RetryLaterError('account set limit unavailable');
    }
  };

  const resolveTarget = async (post: QueuedPost, platform: Platform, plan: SubscriptionPlan | undefined) => {
    const accountLimit = plan !== undefined ? await readLimit(post.userId, plan) : undefined;
    const snapshot = post.platformTargets?.[platform];
    let connection;
    try {
      connection = await findSocialAccountForTarget(accounts, {
        userId: post.userId,
        platform,
        ...(snapshot ? { accountId: snapshot.accountId } : {}),
        ...(accountLimit !== undefined ? { accountLimit } : {})
      });
    } catch (error) {
      if (error instanceof SocialAccountLockedError) throw error;
      throw new RetryLaterError('accounts unavailable');
    }
    if (!connection) throw new Error('The connected account is no longer available');
    if (snapshot && !isSamePlatformTarget(snapshot, buildPlatformTarget(connection))) {
      throw new Error('The connected account changed before publishing');
    }
    if (readConnectionProvider(connection) !== 'POSTPROXY') throw new SocialAccountReconnectRequiredError();
    let groups;
    try {
      groups = await accounts.listPostProxyGroups(post.userId);
    } catch {
      throw new RetryLaterError('profile groups unavailable');
    }
    const group = groups.find(({ setNumber }) => setNumber === readConnectionSetNumber(connection));
    if (!group) throw new SocialAccountReconnectRequiredError();
    return { connection, groupId: group.groupId };
  };

  const signMedia = async (storageKey: string, options?: { minExpiresInSeconds?: number }) => {
    try {
      return await (options ? resolveMediaUrl(storageKey, options) : resolveMediaUrl(storageKey));
    } catch {
      throw new RetryLaterError('media URL unavailable');
    }
  };

  // Everything PostProxy needs for one row. Throws RetryLaterError for a
  // passing local problem; any other error fails the row (nothing sent).
  const prepareCreate = async (post: QueuedPost, row: ProviderPublishRow): Promise<PostProxyCreatePostInput> => {
    const { platform } = row;
    // A reminder platform is never sent (reminder posts never come here).
    const postProxyPlatform = postProxyPlatformByPlatform[platform];
    if (!postProxyPlatform) throw new PlatformNotAvailableError(platform);
    const plan = await readPlan(post.userId);
    // Scheduling is a paid feature: a scheduled post whose plan ended before
    // it was handed over fails as it did at publish time before PostProxy
    // (posts set to publish now are not plan-checked).
    if (plan !== undefined && post.scheduledAt !== undefined && !canSchedulePosts(plan)) throw new PaidPlanEndedError();
    const settings = readPlatformSettingsForPublish({ platform, platformSettings: post.platformSettings });
    const caption = readEffectivePlatformCaption(post.caption, platform, settings) ?? '';
    const captionIssue = readPlatformCaptionIssue(caption, [platform]);
    if (captionIssue) throw new PlatformCaptionValidationError(captionIssue);
    const { connection, groupId } = await resolveTarget(post, platform, plan);
    const scheduledAt = post.scheduledAt && Date.parse(post.scheduledAt) - nowMs() > minScheduleLeadMs
      ? post.scheduledAt
      : undefined;
    // A scheduled post's video and cover URLs last until its time plus a
    // margin (the storage caps them at 7 days); a post sent now keeps the hour.
    const urlLifetime = scheduledAt ? {
      minExpiresInSeconds: Math.ceil((Date.parse(scheduledAt) - nowMs() + postProxyScheduledMediaUrlMarginMs) / 1000)
    } : undefined;
    const videoUrl = await signMedia(resolvePlatformVideoKey(post, platform), urlLifetime);
    const coverUrl = platform === 'INSTAGRAM_REELS' && post.coverImageS3Key
      ? await signMedia(post.coverImageS3Key, urlLifetime)
      : undefined;
    const parameters = buildPostProxyPlatformParameters({
      platform, caption, settings, tikTokDirectPostEnabled, tikTokPrivateOnly,
      ...(coverUrl ? { coverUrl } : {}),
      ...(post.coverFrameTimeMs !== undefined ? { coverFrameTimeMs: post.coverFrameTimeMs } : {}),
      ...(connection.providerPlacementId ? { facebookPageId: connection.providerPlacementId } : {})
    });
    return {
      groupId,
      body: caption,
      ...(scheduledAt ? { scheduledAt } : {}),
      profileIds: [connection.postPeerAccountId],
      mediaUrls: [videoUrl],
      platforms: { [postProxyPlatform]: parameters },
      idempotencyKey: buildPostProxyIdempotencyKey({
        postId: post.id, platform, generation: row.providerGeneration
      })
    };
  };

  const scheduleRetry = async (
    row: ProviderPublishRow,
    error: unknown,
    retryAfterMs?: number,
    lastError = describePostProxyError(error)
  ) => {
    const attempts = row.providerAttempts + 1;
    const delayMs = postProxyRetryDelaysMs[Math.min(attempts, postProxyRetryDelaysMs.length) - 1];
    const waitMs = Math.max(delayMs, retryAfterMs ?? 0);
    await provider.scheduleRetry({
      postId: row.postId, platform: row.platform, generation: row.providerGeneration, attempts,
      nextAttemptAt: new Date(nowMs() + waitMs).toISOString(),
      lastError
    });
    // A silent retry once held a post back two minutes with no trace of why
    // (Staging, 2026-12-15). Codes and seconds only: never owners, posts or
    // provider text.
    console.warn('PostProxy create retry', {
      platform: row.platform, attempt: attempts, reason: readCreateRetryReason(error),
      retryInSeconds: Math.round(waitMs / 1000)
    });
  };

  const isPastCreateCap = (row: ProviderPublishRow, post: QueuedPost) =>
    nowMs() > readPostProxyRowDueMs(row, post) + postProxyCreateGiveUpMs;

  const giveUpRow = (row: ProviderPublishRow) =>
    failRow(row, readPublicPublishFailureMessage(new Error('gave up'), row.platform), {
      expectedProviderPostId: null, lastError: 'gave up: not accepted within 24 hours of the post time', refundable: true
    });

  // PostProxy answered 404 to a create. The profile is confirmed gone only
  // when the group still answers and the profile does not (or sits in
  // another group); a wrong base URL answers 404 to every lookup.
  const isProfileConfirmedMissing = async (input: PostProxyCreatePostInput) => {
    try {
      await client.getProfileGroup(input.groupId);
    } catch {
      return false;
    }
    try {
      const profile = await client.getProfile(input.profileIds[0]!);
      return profile.profileGroupId !== undefined && profile.profileGroupId !== input.groupId;
    } catch (error) {
      return error instanceof PostProxyApiError && error.kind === 'not_found';
    }
  };

  // PostProxy answered 403 to one create. A 403 never pauses anyone (a 401
  // does): pausing on one member's refusal held every paid post back again
  // and again. The post waits with the usual backoff, so it no longer comes
  // first in the outbox. It fails only after postProxyForbiddenMaxAttempts
  // 403s (other failures are not counted) and only if a create for another
  // group went through after its first 403: PostProxy then takes posts and
  // refuses this member's. Without that, the refusal may be account-wide
  // (writes refused while reads work, which a read cannot reveal), so nobody
  // fails for it and the 24-hour give-up ends each post as before.
  const handleForbiddenCreate = async (
    row: ProviderPublishRow,
    input: PostProxyCreatePostInput,
    error: PostProxyApiError
  ) => {
    // It names a plan or a limit (ours or the member's): a limit passes, so
    // the row waits with the usual backoff and is never failed for it; the
    // 24-hour give-up still ends it.
    if (error.limitReached) {
      if (row.providerAttempts === 0) {
        reportMonitoringError(new Error('PostProxy refused a post for a plan limit'), { operation: 'postproxy.forbidden' });
      }
      await scheduleRetry(row, error);
      return;
    }
    const key = forbiddenKeyOf(row);
    const previous = forbiddenRows.get(key);
    const state: ForbiddenRow = previous?.generation === row.providerGeneration
      ? { ...previous, refusals: previous.refusals + 1, lastRefusedAtMs: nowMs() }
      : { generation: row.providerGeneration, refusals: 1, createsBefore: createsAccepted, lastRefusedAtMs: nowMs() };
    const refusedEnough = state.refusals >= postProxyForbiddenMaxAttempts;
    if (refusedEnough && lastCreateOutsideGroup(input.groupId) > state.createsBefore) {
      forbiddenRows.delete(key);
      // Nothing was created. Connecting the account again is the fix a
      // member can make; the unit goes back.
      reportMonitoringError(new Error('PostProxy kept refusing one member\'s post'), { operation: 'postproxy.forbidden' });
      await failRow(row, readPublicPublishFailureMessage(new SocialAccountReconnectRequiredError(), row.platform), {
        expectedProviderPostId: null,
        lastError: `forbidden: refused for this member ${state.refusals} times | ${describePostProxyError(error)}`,
        refundable: true
      });
      return;
    }
    forbiddenRows.set(key, state);
    if (state.refusals === postProxyForbiddenMaxAttempts) {
      // PostProxy may be refusing every create; someone should look.
      reportMonitoringError(new Error('PostProxy keeps refusing a post with 403 and no other group\'s post went through'), {
        operation: 'postproxy.forbidden'
      });
    }
    await scheduleRetry(row, error, undefined, `forbidden: refused ${state.refusals} times | ${describePostProxyError(error)}`);
  };

  // Creates one row's post at PostProxy. Returns a pause when PostProxy
  // refused calls for a while (the rest of the batch then waits).
  const sendRow = async (row: ProviderPublishRow): Promise<Pause | undefined> => {
    const post = await postStore.findOwned({ postId: row.postId, userId: row.userId });
    if (!post || !post.platforms.includes(row.platform)) {
      // A platform removed from the post, or a deleted post (the database
      // cascades; the memory store does not): nothing was sent, and the
      // removal already returned the unit, so the waiting row just goes.
      await provider.deletePending({ postId: row.postId, platform: row.platform, expectedProviderPostId: null });
      return undefined;
    }
    if (post.publishProvider !== 'POSTPROXY' || post.status !== 'QUEUED') return undefined;

    if (isPastCreateCap(row, post)) {
      await giveUpRow(row);
      return undefined;
    }

    let input: PostProxyCreatePostInput;
    try {
      input = await prepareCreate(post, row);
    } catch (error) {
      if (error instanceof RetryLaterError) {
        await scheduleRetry(row, error);
      } else {
        await failRow(row, readPreparationFailureMessage(error, row.platform), {
          expectedProviderPostId: null, lastError: describePostProxyError(error), refundable: true
        });
      }
      return undefined;
    }

    let created;
    try {
      created = await client.createPost(input);
    } catch (error) {
      if (error instanceof PostProxyApiError) {
        if (isPostProxyForbidden(error)) {
          await handleForbiddenCreate(row, input, error);
          return undefined;
        }
        if (error.kind === 'unauthorized') return { reason: 'UNAUTHORIZED' };
        // 402: PostProxy refuses posts until our subscription is paid.
        if (error.status === 402) {
          await scheduleRetry(row, error);
          return { reason: 'NO_CREDITS' };
        }
        if (error.kind === 'validation') {
          await failRow(row, postProxyPostRejectedMessage, {
            expectedProviderPostId: null, lastError: describePostProxyError(error), refundable: true
          });
          return undefined;
        }
        if (error.kind === 'not_found') {
          if (await isProfileConfirmedMissing(input)) {
            // The profile is gone at PostProxy: connect the account again.
            await failRow(row, readPublicPublishFailureMessage(new SocialAccountReconnectRequiredError(), row.platform), {
              expectedProviderPostId: null, lastError: describePostProxyError(error), refundable: true
            });
            return undefined;
          }
          await scheduleRetry(row, error);
          return { reason: 'NOT_FOUND' };
        }
        // rate_limited, unavailable, conflict, bad_response: the same key
        // replays PostProxy's answer if it did create the post.
        await scheduleRetry(row, error, error.retryAfterMs);
        if (error.kind === 'rate_limited') return { reason: 'RATE_LIMITED', ...(error.retryAfterMs ? { retryAfterMs: error.retryAfterMs } : {}) };
        if (error.kind === 'unavailable') return { reason: 'UNAVAILABLE' };
        return undefined;
      }
      if (error instanceof PostProxyRequestError) {
        await scheduleRetry(row, error);
        return error.kind === 'network' ? { reason: 'UNAVAILABLE' } : undefined;
      }
      // A rejected request built here (programming error): nothing was sent.
      await failRow(row, readPublicPublishFailureMessage(error, row.platform), {
        expectedProviderPostId: null, lastError: describePostProxyError(error), refundable: true
      });
      return undefined;
    }

    noteCreateAccepted(row, input.groupId);
    const acceptedAtMs = nowMs();
    const dueAtMs = Math.max(acceptedAtMs, Date.parse(input.scheduledAt ?? new Date(acceptedAtMs).toISOString()));
    // Well before its time: one early look, for a failure whose webhook came
    // before this row was saved as accepted.
    const firstCheckAtMs = dueAtMs - acceptedAtMs > postProxyEarlyResultCheckLeadMs
      ? acceptedAtMs + postProxyEarlyResultCheckDelayMs
      : dueAtMs + postProxyResultCheckDelayMs;
    const accepted = await provider.markAccepted({
      postId: row.postId, platform: row.platform, generation: row.providerGeneration,
      providerPostId: created.id,
      acceptedAt: new Date(acceptedAtMs).toISOString(),
      nextCheckAt: new Date(firstCheckAtMs).toISOString(),
      dueAt: new Date(dueAtMs).toISOString()
    });
    if (!accepted) {
      // The row changed while PostProxy created the post (it was cancelled,
      // failed or recreated). Unless this is the post the row already names,
      // remove it at PostProxy so it is never published; a failed delete is
      // owed and retried.
      const current = (await provider.listForPost(row.postId)).find((candidate) => candidate.platform === row.platform);
      if (current?.providerPostId !== created.id) {
        await deleteAtProvider(created.id, 'postproxy.outbox.orphanDelete');
      }
    }
    return undefined;
  };

  // A bounded pool over owners; each owner's rows run one after another
  // inside one owner lifetime. `blocked` stops the pool (a pause).
  const runForOwners = async (
    rows: ProviderPublishRow[],
    work: (row: ProviderPublishRow) => Promise<Pause | undefined>,
    onOwnerUnavailable: (row: ProviderPublishRow) => Promise<void>,
    blocked: () => boolean
  ) => {
    const byOwner = new Map<string, ProviderPublishRow[]>();
    for (const row of rows) byOwner.set(row.userId, [...(byOwner.get(row.userId) ?? []), row]);
    const owners = [...byOwner.entries()];
    let next = 0;
    let failure: unknown;
    const worker = async () => {
      while (next < owners.length && !blocked()) {
        const [userId, ownerRows] = owners[next];
        next += 1;
        const result = await withOwner(userId, async () => {
          for (const row of ownerRows) {
            if (blocked()) return;
            const refusal = await work(row);
            if (refusal) {
              pause(refusal);
              if (blocked()) return;
            }
          }
        });
        if (result.status === 'owner_unavailable') {
          for (const row of ownerRows) await onOwnerUnavailable(row).catch(() => undefined);
        } else if (result.status === 'error') {
          failure ??= result.error;
          reportMonitoringError(result.error, { operation: 'postproxy.owner' });
        }
      }
    };
    await Promise.all(Array.from({ length: Math.min(ownerLimit, owners.length) }, worker));
    // eslint-disable-next-line @typescript-eslint/only-throw-error -- rethrows the first caught owner failure unchanged
    if (failure !== undefined) throw failure;
  };

  const sendOutboxOnce = async () => {
    forgetEndedForbiddenRows();
    if (isCreatePaused()) return;
    const rows = await provider.listOutbox({ now: nowIso(), limit });
    await runForOwners(rows, sendRow, async (row) => {
      // Not an attempt: the account is being deleted (or busy). Look again later.
      await provider.scheduleRetry({
        postId: row.postId, platform: row.platform, generation: row.providerGeneration,
        attempts: row.providerAttempts, nextAttemptAt: new Date(nowMs() + ownerUnavailableRetryMs).toISOString()
      });
    }, isCreatePaused);
  };

  // The 24-hour cap holds even while PostProxy refuses creates: rows that
  // were never handed over fail (and their units go back) without any
  // PostProxy call.
  const failOverdueOutboxOnce = async () => {
    const rows = await provider.listOverdueOutbox({
      dueBefore: new Date(nowMs() - postProxyCreateGiveUpMs).toISOString(), limit
    });
    await runForOwners(rows, async (row) => {
      const post = await postStore.findOwned({ postId: row.postId, userId: row.userId });
      if (!post || !post.platforms.includes(row.platform)) {
        await provider.deletePending({ postId: row.postId, platform: row.platform, expectedProviderPostId: null });
        return undefined;
      }
      if (post.publishProvider === 'POSTPROXY' && post.status === 'QUEUED' && isPastCreateCap(row, post)) {
        await giveUpRow(row);
      }
      return undefined;
    }, async () => undefined, () => false);
  };

  // When an accepted row was due, for the 72-hour result limit.
  const readResultDueMs = (row: ProviderPublishRow, post: QueuedPost) =>
    Date.parse(row.providerDueAt ?? post.scheduledAt ?? row.providerAcceptedAt ?? post.createdAt);

  // Reads one accepted row's result from PostProxy and applies it.
  const checkRow = async (row: ProviderPublishRow): Promise<Pause | undefined> => {
    const providerPostId = row.providerPostId!;
    const post = await postStore.findOwned({ postId: row.postId, userId: row.userId });
    if (!post) {
      // Deleted locally (memory store; the database cascades the row): make
      // sure PostProxy does not publish it, then drop the row.
      await deleteAtProvider(providerPostId, 'postproxy.reconcile.orphanDelete');
      await provider.deletePending({ postId: row.postId, platform: row.platform, expectedProviderPostId: providerPostId });
      return undefined;
    }
    if (post.publishProvider !== 'POSTPROXY') return undefined;
    const dueMs = readResultDueMs(row, post);
    // Before the post's time this is the one early check: short of a final
    // result (still waiting, or the read failed) the next check is the usual
    // one, 15 minutes after the post's time, never a poll until then.
    const nextCheckAt = (soonMs: number) =>
      new Date(nowMs() < dueMs ? dueMs + postProxyResultCheckDelayMs : nowMs() + soonMs).toISOString();
    let entry: PostProxyPostPlatform | undefined;
    try {
      const remote = await client.getPost(providerPostId);
      entry = remote.platforms.find((candidate) => candidate.platform === postProxyPlatformByPlatform[row.platform]);
    } catch (error) {
      if (isPostProxyKeyRefused(error)) return { reason: 'UNAUTHORIZED' };
      if (error instanceof PostProxyApiError && error.kind === 'not_found') {
        // PostProxy dropped the post before publishing it.
        await failRow(row, postProxyPostLostMessage, {
          expectedProviderPostId: providerPostId, lastError: 'not_found: PostProxy no longer has this post', refundable: true
        });
        return undefined;
      }
      // A 403 for this one post: only it is checked again later, and the
      // 72-hour limit still ends it (it may have been published: no refund).
      if (isPostProxyForbidden(error) && nowMs() > dueMs + postProxyResultGiveUpMs) {
        await failRow(row, readPublicPublishFailureMessage(new PublishOutcomeUnknownError('unconfirmed'), row.platform), {
          expectedProviderPostId: providerPostId, lastError: `unconfirmed: ${describePostProxyError(error)} for 72 hours`
        });
        return undefined;
      }
      await provider.scheduleResultCheck({
        postId: row.postId, platform: row.platform, providerPostId,
        nextCheckAt: nextCheckAt(postProxyResultRetryMs), lastError: describePostProxyError(error)
      });
      return undefined;
    }
    if (!entry) {
      // The post no longer names this platform: it will never be sent.
      await failRow(row, postProxyPostLostMessage, {
        expectedProviderPostId: providerPostId, lastError: 'missing: PostProxy has no entry for this platform', refundable: true
      });
      return undefined;
    }
    const applied = await applyPlatformResult(row, post, entry);
    if (applied) return undefined;
    if (nowMs() > dueMs + postProxyResultGiveUpMs) {
      // It may have been published: never refunded.
      await failRow(row, readPublicPublishFailureMessage(new PublishOutcomeUnknownError('unconfirmed'), row.platform), {
        expectedProviderPostId: providerPostId, lastError: 'unconfirmed: no final result within 72 hours'
      });
      return undefined;
    }
    await provider.scheduleResultCheck({
      postId: row.postId, platform: row.platform, providerPostId,
      nextCheckAt: nextCheckAt(postProxyResultRecheckMs)
    });
    return undefined;
  };

  // A final PostProxy platform status becomes the row's result. False when
  // PostProxy is still working on it. A `failed` platform returns its unit
  // (owner rule 2026-12-06: a credit is spent only on a post that went out);
  // `deleted` and `pending_deletion` keep it, since the post may have been
  // live before it was removed.
  const applyPlatformResult = async (
    row: ProviderPublishRow,
    post: QueuedPost,
    entry: PostProxyPostPlatform
  ) => {
    const status = entry.status?.toLowerCase();
    if (status === 'published') {
      await completeRow(row, publishedOutcome(row.platform, post, {
        permalink: entry.permalink ?? undefined, attemptedAt: entry.attemptedAt ?? undefined
      }), { expectedProviderPostId: row.providerPostId! });
      return true;
    }
    if (status === 'failed' || status === 'deleted' || status === 'pending_deletion') {
      const detail = describePlatformError({ error: entry.error, errorDetails: entry.errorDetails }) ?? status;
      await failRow(row, readPlatformFailureMessage(row.platform, detail), {
        expectedProviderPostId: row.providerPostId!, lastError: detail,
        ...(status === 'failed' ? { refundable: true } : {})
      });
      return true;
    }
    return false;
  };

  const publishedOutcome = (
    platform: Platform,
    post: Pick<QueuedPost, 'platformSettings'>,
    { permalink, platformId, attemptedAt }: { permalink?: string; platformId?: string; attemptedAt?: string }
  ): ProviderPublishOutcome => {
    const deliveryOutcome = readRequestedDeliveryOutcome({ platform, platformSettings: post.platformSettings });
    // A TikTok inbox draft has no public post yet; its platform id is a
    // delivery receipt, not a reference the member can open.
    const externalPostId = deliveryOutcome === 'DRAFT' ? permalink : permalink ?? platformId;
    const publishedAt = readIsoTime(attemptedAt) ?? nowIso();
    // The first comment PostProxy was sent is checked from 5 minutes after
    // publishing (TikTok 15).
    const checkFirstComment = firstCommentChecks !== undefined && deliveryOutcome !== 'DRAFT' &&
      readAutomaticFirstComment(post, platform) !== undefined;
    return {
      status: 'PUBLISHED',
      ...(externalPostId ? { externalPostId } : {}),
      deliveryOutcome,
      publishedAt,
      ...(checkFirstComment ? { firstComment: { checkAt: readFirstCommentFirstCheckAt(platform, publishedAt), now: nowIso() } } : {})
    };
  };

  // Result checks only read: a 402 (creates paused) does not stop them.
  const reconcileOnce = async () => {
    if (isPaused()) return;
    const rows = await provider.listResultChecks({ now: nowIso(), limit });
    await runForOwners(rows, checkRow, async (row) => {
      // The account is being deleted (or busy): look again later.
      await provider.scheduleResultCheck({
        postId: row.postId, platform: row.platform, providerPostId: row.providerPostId!,
        nextCheckAt: new Date(nowMs() + postProxyResultRetryMs).toISOString()
      });
    }, isPaused);
  };

  // No PostProxy call: runs through every pause.
  const settleStuckPostsOnce = async () => {
    const posts = await provider.listSettleablePosts({
      now: nowIso(), finishedSince: new Date(nowMs() - postProxySettleLookbackMs).toISOString(), limit
    });
    for (const { postId, userId } of posts) {
      const result = await withOwner(userId, () => settlePost(postId, userId));
      if (result.status === 'error') reportMonitoringError(result.error, { operation: 'postproxy.settle' });
    }
  };

  // Owed deletes, until PostProxy confirms each post is gone ('deleted' and
  // 'not_found' both do). Deletes create nothing, so a 402 does not stop them.
  const retryPendingDeletesOnce = async () => {
    if (!pendingDeletes || isPaused()) return;
    for (const record of await pendingDeletes.listDue({ now: nowIso(), limit })) {
      if (isPaused()) return;
      try {
        await client.deletePost(record.providerPostId);
        await pendingDeletes.remove(record.providerPostId);
      } catch (error) {
        const attempts = record.attempts + 1;
        await pendingDeletes.scheduleRetry({
          providerPostId: record.providerPostId, attempts,
          nextAttemptAt: new Date(nowMs() + readPostProxyPendingDeleteRetryMs(attempts)).toISOString(),
          lastError: describePostProxyError(error)
        });
        if (attempts === postProxyPendingDeleteRetryDelaysMs.length) {
          // Retries go on hourly; someone should look.
          reportMonitoringError(new Error('A PostProxy post delete is still owed'), { operation: 'postproxy.pendingDelete' });
        }
        // Only a refused key pauses publishing; a 403 for this one post just
        // waits for its next retry, like any other failure.
        if (isPostProxyKeyRefused(error)) {
          pause({ reason: 'UNAUTHORIZED' });
          return;
        }
      }
    }
  };

  // Legacy posts made for PostPeer: claimed and failed through the shared
  // worker (same statuses, push and paid-plan check) with a publisher that
  // never sends anything. Nothing reached a platform, so every failed
  // platform's unit goes back.
  const reconnectRequiredPublisher: PlatformPublisher = {
    publish: async () => {
      throw new SocialAccountReconnectRequiredError();
    }
  };
  const failLegacyPost = async (post: DuePost) => {
    const result = await processPublishJobForPost({
      jobData: {
        userId: post.userId,
        postId: post.id,
        caption: post.caption,
        videoS3Key: post.videoS3Key,
        platforms: post.platforms,
        ...(post.platformSettings ? { platformSettings: post.platformSettings } : {}),
        ...(post.platformTargets ? { platformTargets: post.platformTargets } : {}),
        runAt: post.scheduledAt ?? nowIso(),
        status: post.scheduledAt ? 'SCHEDULED' : 'READY'
      },
      postStore,
      publisher: reconnectRequiredPublisher,
      platformPublishStore,
      notifier,
      assertOwnerActive,
      runWithActiveOwner: runWithOwnerLifetime,
      readOwnerPlan,
      now: nowIso
    });
    // A skipped post lost its claim and is still queued.
    if (result.status === 'SKIPPED' || result.status === 'DEFERRED') return;
    for (const platformResult of result.platformResults) {
      if (platformResult.status !== 'FAILED') continue;
      try {
        await postStore.refundProviderPlatform?.({ postId: post.id, userId: post.userId, platform: platformResult.platform });
      } catch (error) {
        reportMonitoringError(error, { operation: 'postproxy.legacyRefund' });
      }
    }
    await bestEffort(async () => { await onPostSettled?.(post.id); });
  };

  const failLegacyPostsOnce = async () => {
    const posts = await postStore.listDue({ now: nowIso(), ...(legacyCursor ? { after: legacyCursor } : {}) });
    const last = posts.at(-1);
    // Resume after the last post tried; a short batch ends the cycle.
    legacyCursor = last && posts.length >= maxDuePostsPerPoll
      ? { id: last.id, ...(last.scheduledAt ? { scheduledAt: last.scheduledAt } : {}) }
      : undefined;
    for (const post of posts) {
      try {
        await failLegacyPost(post);
      } catch (error) {
        // An owner being deleted is skipped; the next pass tries again.
        if (!isOwnerUnavailableError(error)) reportMonitoringError(error, { operation: 'postproxy.legacy' });
      }
    }
  };

  const checkFirstCommentsOnce = async () => {
    await firstCommentChecks?.runOnce();
  };

  const purgeWebhookEventsOnce = async () => {
    if (!webhookEventStore) return;
    const deleted = await webhookEventStore.purgeProcessed({
      receivedBefore: new Date(nowMs() - postProxyWebhookRetentionMs)
    });
    if (deleted > 0) console.log('PostProxy webhook deliveries purged', { count: deleted });
  };

  // The waiting row a webhook names; unknown posts and rows already final
  // are acknowledged without changes.
  const findEventRow = async (event: PostProxyWebhookEvent) => {
    const object = readRecord(event.data.object);
    const providerPostId = readString(object?.post_id);
    if (!object || !providerPostId) return undefined;
    const row = await provider.findByProviderPostId(providerPostId);
    if (!row || row.status !== 'PENDING' || row.providerPostId !== providerPostId) return undefined;
    const platform = readString(object.platform);
    if (platform && platform !== postProxyPlatformByPlatform[row.platform]) return undefined;
    return { row, object, providerPostId };
  };

  // Applies a webhook outcome inside the owner's lifetime. An owner being
  // deleted is acknowledged (its posts go with the account); any other
  // failure throws, so PostProxy delivers the event again.
  const applyForOwner = async (
    row: ProviderPublishRow,
    apply: (post: QueuedPost) => Promise<void>
  ) => {
    const result = await withOwner(row.userId, async () => {
      const post = await postStore.findOwned({ postId: row.postId, userId: row.userId });
      if (!post || post.publishProvider !== 'POSTPROXY') return;
      await apply(post);
    });
    if (result.status === 'error') throw result.error;
  };

  const webhookHandlers: PostProxyWebhookHandlers = {
    'platform_post.published': async (event) => {
      const found = await findEventRow(event);
      if (!found) return;
      const { row, object, providerPostId } = found;
      // The webhook has no permalink, so read it first (read-only, outside
      // the owner lifetime). A passing failure throws: PostProxy retries.
      let entry: PostProxyPostPlatform | undefined;
      try {
        const remote = await client.getPost(providerPostId);
        entry = remote.platforms.find((candidate) => candidate.platform === postProxyPlatformByPlatform[row.platform]);
      } catch (error) {
        if (!(error instanceof PostProxyApiError && error.kind === 'not_found')) throw error;
      }
      const platformId = readString(object.platform_id);
      await applyForOwner(row, async (post) => {
        await completeRow(row, publishedOutcome(row.platform, post, {
          ...(entry?.permalink ? { permalink: entry.permalink } : {}),
          ...(platformId ? { platformId } : {}),
          ...(entry?.attemptedAt ? { attemptedAt: entry.attemptedAt } : {})
        }), { expectedProviderPostId: providerPostId });
      });
    },
    // The platform refused the post after PostProxy handed it over: nothing
    // was posted, so its unit goes back (owner rule 2026-12-06).
    'platform_post.failed': async (event) => {
      const found = await findEventRow(event);
      if (!found) return;
      const { row, object, providerPostId } = found;
      const detail = describePlatformError({ error: object.error, errorDetails: object.error_details });
      await applyForOwner(row, async () => {
        await failRow(row, readPlatformFailureMessage(row.platform, detail), {
          expectedProviderPostId: providerPostId, ...(detail ? { lastError: detail } : {}), refundable: true
        });
      });
    },
    'platform_post.failed_waiting_for_retry': async (event) => {
      const found = await findEventRow(event);
      if (!found) return;
      const { row, object, providerPostId } = found;
      const detail = describePlatformError({ error: object.error, errorDetails: object.error_details });
      // PostProxy tries again on its own; the row keeps waiting.
      await applyForOwner(row, async () => {
        await provider.scheduleResultCheck({
          postId: row.postId, platform: row.platform, providerPostId,
          lastError: detail ?? 'failed_waiting_for_retry'
        });
      });
    },
    // PostProxy could not process our media, so the platform never got it:
    // refunded.
    'media.failed': async (event) => {
      const found = await findEventRow(event);
      if (!found) return;
      const { row, object, providerPostId } = found;
      const detail = readString(object.error_message);
      await applyForOwner(row, async () => {
        await failRow(row, postProxyMediaFailedMessage, {
          expectedProviderPostId: providerPostId, lastError: `media: ${detail ?? 'failed'}`, refundable: true
        });
      });
    }
  };

  const runOnce = async () => {
    let failure: unknown;
    const step = async (operation: () => Promise<void>, name: string, affectsHealth: boolean) => {
      try {
        await operation();
      } catch (error) {
        reportMonitoringError(error, { operation: `postproxy.${name}` });
        if (affectsHealth) failure ??= error;
      }
    };
    // Each step checks its own pause, so a refused create never holds back
    // result checks, the settle sweep, owed deletes or the 24-hour cap.
    await step(sendOutboxOnce, 'outbox', true);
    if (failLegacyPosts) await step(failLegacyPostsOnce, 'legacy', true);
    await step(retryPendingDeletesOnce, 'pendingDeletes', false);
    if (nowMs() >= nextReconcileAtMs) {
      nextReconcileAtMs = nowMs() + postProxyReconcileIntervalMs;
      await step(failOverdueOutboxOnce, 'giveUp', false);
      await step(reconcileOnce, 'reconcile', false);
      await step(settleStuckPostsOnce, 'settle', false);
    }
    // Reads and pins only: a 402 (creates paused) does not stop them.
    if (firstCommentChecks && nowMs() >= nextFirstCommentCheckAtMs) {
      nextFirstCommentCheckAtMs = nowMs() + postProxyFirstCommentCheckIntervalMs;
      await step(checkFirstCommentsOnce, 'firstCommentChecks', false);
    }
    if (nowMs() >= nextPurgeAtMs) {
      nextPurgeAtMs = nowMs() + postProxyWebhookPurgeIntervalMs;
      await step(purgeWebhookEventsOnce, 'webhookPurge', false);
    }
    // eslint-disable-next-line @typescript-eslint/only-throw-error -- rethrows the first caught step failure unchanged
    if (failure !== undefined) throw failure;
  };

  return {
    runOnce,
    sendOutboxOnce,
    failOverdueOutboxOnce,
    failLegacyPostsOnce,
    reconcileOnce,
    settleStuckPostsOnce,
    retryPendingDeletesOnce,
    purgeWebhookEventsOnce,
    checkFirstCommentsOnce,
    webhookHandlers,
    isPaused,
    isCreatePaused,
    settlePost
  };
};
