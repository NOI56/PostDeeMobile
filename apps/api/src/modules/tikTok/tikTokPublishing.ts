import type { RunWithActiveOwner } from '../account/ownerOperationQueue.js';
import type {
  PlatformPublishStore,
  ProviderPublishOutcome,
  ProviderPublishRow,
  ProviderPublishStore
} from '../platformPublishes/platformPublishStore.js';
import {
  postProxyCreateGiveUpMs,
  postProxyPlatformRejectedMessages,
  postProxyRetryDelaysMs,
  readPostProxyRowDueMs,
  type SettlePostProxyPost
} from '../postProxy/postProxyPublishing.js';
import { resolvePlatformVideoKey } from '../postProxy/postProxyPostMapping.js';
import { readEffectivePlatformCaption, type TikTokDirectPostSettings } from '../posts/platformSettings.js';
import { PlatformCaptionValidationError, readPlatformCaptionIssue } from '../posts/platformCaptionValidation.js';
import { buildPlatformTarget, isSamePlatformTarget } from '../posts/platformTargets.js';
import type { PostStore, QueuedPost } from '../posts/postStore.js';
import {
  createTikTokDirectPostDisabledError,
  isExplicitTikTokDirectSettings,
  validateTikTokDirectCaption,
  validateTikTokDirectSettings
} from '../posts/tikTokDirectSettings.js';
import { TikTokPublishingError } from '../socialConnections/postPeerTikTokClient.js';
import type { SocialProviderRules } from '../socialConnections/socialConnectionProviders.js';
import { findSocialAccountForTarget } from '../socialConnections/socialAccountTargets.js';
import {
  SocialAccountLockedError,
  SocialAccountReconnectRequiredError,
  readConnectionProvider,
  type SocialConnection,
  type SocialConnectionStore
} from '../socialConnections/socialConnectionStore.js';
import { canSchedulePosts, readSocialAccountSetLimit } from '../subscriptions/subscriptionEntitlements.js';
import type { ReadOwnerSocialAccountSetLimit } from '../subscriptions/socialAccountSetLimit.js';
import type { SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { ManagedUploadServiceError } from '../uploads/managedUploadService.js';
import { UploadSessionConflictError } from '../uploads/uploadSessionStore.js';
import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';
import { readPlatformSettingsForPublish, readRequestedDeliveryOutcome } from '../../workers/platformDeliveryOutcome.js';
import { PublishOutcomeUnknownError, readPublicPublishFailureMessage } from '../../workers/publishWorker.js';
import { paidPlanRequiredPublishError, type ReadOwnerPlan } from '../../workers/scheduledPublishPlan.js';
import {
  TikTokApiError,
  TikTokRequestError,
  planTikTokFileUpload,
  type TikTokClient,
  type TikTokDirectPostInfo,
  type TikTokPublishInit
} from './tikTokClient.js';
import { limitTikTokCreatorInfoToAudit } from './tikTokCreatorInfo.js';
import { TikTokMediaReadError, type TikTokMediaFile, type TikTokMediaReader } from './tikTokMediaReader.js';
import { TikTokReconnectRequiredError, type TikTokTokenService } from './tikTokTokenService.js';

/**
 * Direct TikTok publishing (TIKTOK_PUBLISHER=direct): PostDee's own TikTok
 * app sends the post's TIKTOK platform row (`deliveryProvider` 'TIKTOK'). We
 * hold the schedule, so a row waits in the outbox until its due time.
 *
 * - Send, one owner at a time: the PostProxy checks (plan for scheduled
 *   posts, account set lock, the bound account) plus an active direct
 *   connection, a fresh access token, TikTok's creator info again (Direct
 *   Post: the chosen privacy still offered, SELF_ONLY only while the app is
 *   not audited, the clip not longer than allowed, the caption length), then
 *   `init` (Direct Post or inbox draft, FILE_UPLOAD) -> `markAccepted`
 *   compare-and-set with TikTok's publish_id -> upload in 10 MB ranges read
 *   from storage. Losing the compare-and-set never uploads, so a dangling
 *   init never publishes. A failed upload is requeued with a new
 *   generation: TikTok publishes only a complete upload.
 * - Refundable failures (TikTok never got the post): local preparation,
 *   reconnect needed, plan or lock, init refusals (daily limit, unaudited
 *   app, settings TikTok refused), the 24-hour give-up. Passing errors
 *   (rate limits, TikTok unavailable, network, storage) retry with the
 *   PostProxy delays until that give-up.
 * - Results by polling status/fetch: 1 minute after the upload, every 2
 *   minutes for 20 minutes, then every 10 minutes, giving up (not refunded)
 *   72 hours after acceptance. A row still PROCESSING_UPLOAD 2 hours after
 *   acceptance (the upload URL lived 1 hour) is requeued.
 * - Every finished row settles its post with the shared settler (refund
 *   once, one push).
 * - Logs carry codes only: never tokens, upload or media URLs, or captions.
 */

// TikTok refused because the account reached its daily posting limit
// (spam_risk_too_many_posts): nothing was posted and the unit goes back.
export const tikTokDailyPostLimitMessage =
  "TikTok's daily posting limit for this account was reached, so this video was not posted. This is not a problem with your video. Try again tomorrow.";

export const tikTokResultFirstCheckMs = 60_000;
export const tikTokResultFastCheckMs = 2 * 60_000;
export const tikTokResultFastWindowMs = 20 * 60_000;
export const tikTokResultSlowCheckMs = 10 * 60_000;
export const tikTokResultGiveUpMs = 72 * 60 * 60_000;
// A row TikTok still waits on for upload this long after acceptance is sent again.
export const tikTokUploadStaleMs = 2 * 60 * 60_000;
// The first result check before the upload finished (a crash mid-upload).
export const tikTokUploadCheckDelayMs = 10 * 60_000;
// A chunk PUT is tried this many times for a passing error.
export const tikTokChunkAttempts = 3;
const chunkRetryDelayMs = 2_000;
const ownerUnavailableRetryMs = 60_000;
const resultRetryMs = 5 * 60_000;

export type TikTokPublishing = {
  // One scheduler poll: due sends, then due result checks.
  runOnce: () => Promise<void>;
  sendOnce: () => Promise<void>;
  checkResultsOnce: () => Promise<void>;
};

// A passing local or TikTok problem: the row is tried again later.
class RetryLaterError extends Error {
  constructor(readonly detail: string, readonly retryAfterMs?: number) {
    super(detail);
    this.name = 'RetryLaterError';
  }
}

// The row fails now, with a fixed member message; TikTok never got it.
class RefusedError extends Error {
  constructor(readonly publicMessage: string, readonly detail: string) {
    super(detail);
    this.name = 'RefusedError';
  }
}

const isOwnerUnavailableError = (error: unknown) =>
  error instanceof UploadSessionConflictError ||
  (error instanceof ManagedUploadServiceError && error.code === 'ACCOUNT_DELETION_IN_PROGRESS');

// Internal detail for providerLastError: kinds and TikTok's short codes only.
export const describeTikTokError = (error: unknown): string => {
  if (error instanceof TikTokApiError) {
    return `tiktok ${error.kind}${error.code ? ` ${error.code}` : ''}${error.status === undefined ? '' : ` ${error.status}`}`;
  }
  if (error instanceof TikTokRequestError) return `tiktok ${error.kind}`;
  if (error instanceof RetryLaterError || error instanceof RefusedError) return `local: ${error.detail}`;
  if (error instanceof TikTokMediaReadError) return `local: ${error.detail}`;
  // Our own errors carry fixed messages, never provider text or secrets.
  return error instanceof Error ? `local: ${error.name}: ${error.message}` : 'local: unknown';
};

const trace = (operation: string, outcome: string, error?: unknown) => {
  console.warn('TikTok publishing trace', JSON.stringify({
    operation,
    outcome,
    ...(error instanceof TikTokApiError ? { kind: error.kind, ...(error.code ? { code: error.code } : {}) } : {}),
    ...(error instanceof TikTokRequestError ? { kind: error.kind } : {}),
    ...(error instanceof Error && !(error instanceof TikTokApiError) && !(error instanceof TikTokRequestError)
      ? { error: error.name } : {})
  }));
};

const reconnectMessage = readPublicPublishFailureMessage(new SocialAccountReconnectRequiredError(), 'TIKTOK');
const settingsChangedMessage = readPublicPublishFailureMessage(
  new TikTokPublishingError('TIKTOK_DIRECT_SETTINGS_INVALID', 409, 'settings'), 'TIKTOK'
);
const directPostClosedMessage = readPublicPublishFailureMessage(createTikTokDirectPostDisabledError(), 'TIKTOK');
const unconfirmedMessage = readPublicPublishFailureMessage(new PublishOutcomeUnknownError('unconfirmed'), 'TIKTOK');
const rejectedMessage = postProxyPlatformRejectedMessages.TIKTOK;

// What TikTok's answer to a token, creator info or init call means for the row.
const mapTikTokCallError = (error: unknown): never => {
  if (error instanceof TikTokReconnectRequiredError) throw new RefusedError(reconnectMessage, 'reconnect required');
  if (error instanceof TikTokApiError) {
    if (error.kind === 'auth' || error.kind === 'scope') throw new RefusedError(reconnectMessage, describeTikTokError(error));
    if (error.kind === 'refused') {
      throw new RefusedError(
        error.code?.startsWith('spam_risk_too_many_posts') ? tikTokDailyPostLimitMessage : rejectedMessage,
        describeTikTokError(error)
      );
    }
    if (error.kind === 'validation') throw new RefusedError(settingsChangedMessage, describeTikTokError(error));
    // rate_limited, unavailable, client (our app's keys; monitored), bad_response.
    if (error.kind === 'client') reportMonitoringError(new Error('TikTok refused the app credentials'), { operation: 'tiktok.client' });
    throw new RetryLaterError(describeTikTokError(error), error.retryAfterMs);
  }
  if (error instanceof TikTokRequestError) throw new RetryLaterError(describeTikTokError(error));
  throw error;
};

type AccountReader = Pick<SocialConnectionStore, 'listConnections' | 'listAccountSets'>;

export const createTikTokPublishing = ({
  client,
  tokens,
  rules,
  media,
  postStore,
  platformPublishStore,
  socialConnectionStore,
  settlePost,
  assertOwnerActive,
  runWithOwnerLifetime,
  readOwnerPlan,
  multiAccountEnabled = false,
  readAccountSetLimit,
  tikTokDirectPostEnabled = false,
  appAudited = false,
  now = () => new Date(),
  sleep = (ms: number) => new Promise<void>((resolve) => setTimeout(resolve, ms)),
  maxConcurrentOwners = 2,
  batchSize = 20
}: {
  client: Pick<TikTokClient, 'queryCreatorInfo' | 'initDirectPost' | 'initInboxUpload' | 'fetchPublishStatus' | 'uploadChunk'>;
  tokens: Pick<TikTokTokenService, 'getAccessToken'>;
  rules: SocialProviderRules;
  media: TikTokMediaReader;
  postStore: Pick<PostStore, 'findOwned'>;
  platformPublishStore: PlatformPublishStore;
  socialConnectionStore: AccountReader;
  settlePost: SettlePostProxyPost;
  assertOwnerActive: (ownerId: string) => Promise<void>;
  runWithOwnerLifetime: RunWithActiveOwner;
  // Missing (local mock plans) means no plan check, like the PostProxy outbox.
  readOwnerPlan?: ReadOwnerPlan;
  multiAccountEnabled?: boolean;
  readAccountSetLimit?: ReadOwnerSocialAccountSetLimit;
  // TIKTOK_DIRECT_POST_ENABLED, checked again right before each Direct Post.
  tikTokDirectPostEnabled?: boolean;
  // TIKTOK_APP_AUDITED: false offers only SELF_ONLY.
  appAudited?: boolean;
  now?: () => Date;
  sleep?: (ms: number) => Promise<void>;
  // Each owner's upload holds one chunk (at most ~20 MB) in memory.
  maxConcurrentOwners?: number;
  batchSize?: number;
}): TikTokPublishing => {
  const provider: ProviderPublishStore | undefined = platformPublishStore.provider;
  if (!provider) throw new Error('Direct TikTok publishing requires a platform publish store with provider state');
  const ownerLimit = Math.max(1, Math.floor(maxConcurrentOwners));
  const limit = Math.max(1, Math.floor(batchSize));
  const nowMs = () => now().getTime();
  const nowIso = () => now().toISOString();
  const at = (ms: number) => new Date(ms).toISOString();

  // `work` never throws (it would keep the owner's operation ticket).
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
      return isOwnerUnavailableError(error) ? { status: 'owner_unavailable' } : { status: 'error', error };
    }
  };

  // A bounded pool over owners; each owner's rows run one after another.
  const runForOwners = async (
    rows: ProviderPublishRow[],
    work: (row: ProviderPublishRow) => Promise<void>,
    onOwnerUnavailable: (row: ProviderPublishRow) => Promise<void>,
    operation: string
  ) => {
    const byOwner = new Map<string, ProviderPublishRow[]>();
    for (const row of rows) byOwner.set(row.userId, [...(byOwner.get(row.userId) ?? []), row]);
    const owners = [...byOwner.entries()];
    let next = 0;
    let failure: unknown;
    const worker = async () => {
      while (next < owners.length) {
        const [userId, ownerRows] = owners[next]!;
        next += 1;
        const result = await withOwner(userId, async () => {
          for (const row of ownerRows) await work(row);
        });
        if (result.status === 'owner_unavailable') {
          for (const row of ownerRows) await onOwnerUnavailable(row).catch(() => undefined);
        } else if (result.status === 'error') {
          failure ??= result.error;
          reportMonitoringError(result.error, { operation });
        }
      }
    };
    await Promise.all(Array.from({ length: Math.min(ownerLimit, owners.length) }, worker));
    // eslint-disable-next-line @typescript-eslint/only-throw-error -- rethrows the first caught failure unchanged
    if (failure !== undefined) throw failure;
  };

  const complete = async (
    row: ProviderPublishRow,
    outcome: ProviderPublishOutcome,
    { expectedProviderPostId, lastError, refundable }: {
      expectedProviderPostId: string | null; lastError?: string; refundable?: boolean;
    }
  ) => {
    const changed = await provider.complete({
      postId: row.postId, platform: row.platform, outcome, expectedProviderPostId,
      ...(lastError ? { lastError } : {}),
      ...(refundable ? { refundable: true } : {})
    });
    if (changed) await settlePost(row.postId, row.userId);
    return changed;
  };

  // Nothing reached TikTok: the unit goes back.
  const failUnsent = (row: ProviderPublishRow, errorMessage: string, lastError: string) =>
    complete(row, { status: 'FAILED', errorMessage }, { expectedProviderPostId: null, lastError, refundable: true });

  const retryDelayMs = (attempts: number) =>
    postProxyRetryDelaysMs[Math.min(attempts, postProxyRetryDelaysMs.length) - 1]!;

  const scheduleRetry = async (row: ProviderPublishRow, error: unknown, generation = row.providerGeneration) => {
    const attempts = row.providerAttempts + 1;
    const retryAfterMs = error instanceof RetryLaterError ? error.retryAfterMs ?? 0 : 0;
    await provider.scheduleRetry({
      postId: row.postId, platform: row.platform, generation, attempts,
      nextAttemptAt: at(nowMs() + Math.max(retryDelayMs(attempts), retryAfterMs)),
      lastError: describeTikTokError(error)
    });
  };

  const readPlan = async (userId: string): Promise<SubscriptionPlan | undefined> => {
    if (!readOwnerPlan) return undefined;
    try {
      return await readOwnerPlan(userId);
    } catch {
      throw new RetryLaterError('plan unavailable');
    }
  };

  const readLimit = async (userId: string, plan: SubscriptionPlan) => {
    if (!readAccountSetLimit) return multiAccountEnabled ? readSocialAccountSetLimit(plan, true) : 1;
    try {
      return await readAccountSetLimit(userId, plan);
    } catch {
      throw new RetryLaterError('account set limit unavailable');
    }
  };

  // The member's direct TikTok account the post is bound to.
  const resolveConnection = async (post: QueuedPost, plan: SubscriptionPlan | undefined): Promise<SocialConnection> => {
    const accountLimit = plan !== undefined ? await readLimit(post.userId, plan) : undefined;
    const snapshot = post.platformTargets?.TIKTOK;
    let connection: SocialConnection | undefined;
    try {
      connection = await findSocialAccountForTarget(socialConnectionStore, {
        userId: post.userId, platform: 'TIKTOK',
        ...(snapshot ? { accountId: snapshot.accountId } : {}),
        ...(accountLimit !== undefined ? { accountLimit } : {})
      });
    } catch (error) {
      if (error instanceof SocialAccountLockedError) {
        throw new RefusedError(readPublicPublishFailureMessage(error, 'TIKTOK'), 'account set locked');
      }
      throw new RetryLaterError('accounts unavailable');
    }
    if (!connection) {
      throw new RefusedError(readPublicPublishFailureMessage(new Error('gone'), 'TIKTOK'), 'connected account gone');
    }
    if (snapshot && !isSamePlatformTarget(snapshot, buildPlatformTarget(connection))) {
      throw new RefusedError(readPublicPublishFailureMessage(new Error('changed'), 'TIKTOK'), 'connected account changed');
    }
    let active: boolean;
    try {
      active = readConnectionProvider(connection) === 'TIKTOK' && await rules.isActive(connection);
    } catch {
      throw new RetryLaterError('credentials unavailable');
    }
    if (!active) throw new RefusedError(reconnectMessage, 'not an active direct TikTok connection');
    return connection;
  };

  const readAccessToken = async (connection: SocialConnection) => {
    try {
      return await tokens.getAccessToken(connection);
    } catch (error) {
      return mapTikTokCallError(error);
    }
  };

  type Prepared = {
    accessToken: string;
    file: TikTokMediaFile;
    upload: ReturnType<typeof planTikTokFileUpload>;
    postInfo?: TikTokDirectPostInfo;
  };

  // Everything one send needs. RetryLaterError: try again later;
  // RefusedError (or any other error): the row fails, refunded.
  const prepare = async (post: QueuedPost): Promise<Prepared> => {
    const plan = await readPlan(post.userId);
    if (plan !== undefined && post.scheduledAt !== undefined && !canSchedulePosts(plan)) {
      throw new RefusedError(paidPlanRequiredPublishError, 'the paid plan ended before the post time');
    }
    const settings = readPlatformSettingsForPublish({ platform: 'TIKTOK', platformSettings: post.platformSettings });
    const tikTok = settings.TIKTOK;
    let direct: TikTokDirectPostSettings | undefined;
    if (tikTok?.publishMode !== 'INBOX_DRAFT') {
      // Only the member-chosen Direct Post shape, only while the switch is on.
      if (!isExplicitTikTokDirectSettings(tikTok) || !tikTokDirectPostEnabled) {
        throw new RefusedError(directPostClosedMessage, 'TikTok Direct Post is off or the settings are legacy');
      }
      direct = tikTok;
    }
    const caption = readEffectivePlatformCaption(post.caption, 'TIKTOK', settings) ?? '';
    const captionIssue = readPlatformCaptionIssue(caption, ['TIKTOK']);
    if (captionIssue) {
      throw new RefusedError(
        readPublicPublishFailureMessage(new PlatformCaptionValidationError(captionIssue), 'TIKTOK'), 'caption invalid'
      );
    }
    const connection = await resolveConnection(post, plan);
    const accessToken = await readAccessToken(connection);
    let postInfo: TikTokDirectPostInfo | undefined;
    if (direct) {
      let info;
      try {
        info = await client.queryCreatorInfo(accessToken);
      } catch (error) {
        return mapTikTokCallError(error);
      }
      const usable = limitTikTokCreatorInfoToAudit(info, appAudited);
      try {
        if (!usable) throw new TikTokPublishingError('TIKTOK_DIRECT_SETTINGS_INVALID', 409, 'SELF_ONLY not offered');
        validateTikTokDirectCaption(caption);
        validateTikTokDirectSettings(usable, direct);
      } catch {
        throw new RefusedError(settingsChangedMessage, 'creator info no longer allows these settings');
      }
      postInfo = {
        title: caption,
        privacyLevel: direct.privacyLevel,
        disableComment: direct.disableComment,
        disableDuet: direct.disableDuet,
        disableStitch: direct.disableStitch,
        brandContentToggle: direct.brandContentToggle,
        brandOrganicToggle: direct.brandOrganicToggle,
        isAigc: direct.isAigc
      };
    }
    let file: TikTokMediaFile;
    try {
      file = await media.open(resolvePlatformVideoKey(post, 'TIKTOK'));
    } catch (error) {
      if (error instanceof TikTokMediaReadError) throw new RetryLaterError(error.detail);
      throw error;
    }
    let upload;
    try {
      upload = planTikTokFileUpload(file.size);
    } catch {
      throw new RefusedError(readPublicPublishFailureMessage(new Error('size'), 'TIKTOK'), 'video size outside TikTok limits');
    }
    return { accessToken, file, upload, ...(postInfo ? { postInfo } : {}) };
  };

  // PUTs every chunk in order, one in memory at a time. Throws on failure.
  const uploadFile = async (uploadUrl: string, { file, upload }: Prepared) => {
    for (let index = 0; index < upload.totalChunkCount; index += 1) {
      const firstByte = index * upload.chunkSize;
      const lastByte = index === upload.totalChunkCount - 1 ? upload.videoSize - 1 : firstByte + upload.chunkSize - 1;
      const chunk = await file.readRange(firstByte, lastByte);
      for (let attempt = 1; ; attempt += 1) {
        try {
          await client.uploadChunk({ uploadUrl, chunk, firstByte, totalBytes: upload.videoSize });
          break;
        } catch (error) {
          const passing = error instanceof TikTokRequestError ||
            (error instanceof TikTokApiError && (error.kind === 'unavailable' || error.kind === 'rate_limited'));
          if (!passing || attempt >= tikTokChunkAttempts) throw error;
          await sleep(chunkRetryDelayMs * attempt);
        }
      }
    }
  };

  // Sends one due row.
  const sendRow = async (row: ProviderPublishRow) => {
    const post = await postStore.findOwned({ postId: row.postId, userId: row.userId });
    if (!post || !post.platforms.includes(row.platform)) {
      // A removed platform or post: nothing was sent and the removal already
      // returned the unit.
      await provider.deletePending({ postId: row.postId, platform: row.platform, expectedProviderPostId: null });
      return;
    }
    if (post.publishProvider !== 'POSTPROXY' || post.status !== 'QUEUED' || row.platform !== 'TIKTOK') return;
    const dueMs = readPostProxyRowDueMs(row, post);
    if (dueMs > nowMs()) {
      // Not due yet (the post moved later): wait without counting an attempt.
      await provider.scheduleRetry({
        postId: row.postId, platform: row.platform, generation: row.providerGeneration,
        attempts: row.providerAttempts, nextAttemptAt: at(dueMs)
      });
      return;
    }
    if (nowMs() > dueMs + postProxyCreateGiveUpMs) {
      await failUnsent(row, readPublicPublishFailureMessage(new Error('gave up'), row.platform),
        'gave up: not accepted within 24 hours of the post time');
      return;
    }

    let prepared: Prepared;
    let init: TikTokPublishInit;
    try {
      prepared = await prepare(post);
      try {
        init = prepared.postInfo
          ? await client.initDirectPost({
              accessToken: prepared.accessToken, postInfo: prepared.postInfo, source: { kind: 'FILE_UPLOAD', ...prepared.upload }
            })
          : await client.initInboxUpload({ accessToken: prepared.accessToken, source: { kind: 'FILE_UPLOAD', ...prepared.upload } });
      } catch (error) {
        mapTikTokCallError(error);
        throw error;
      }
    } catch (error) {
      if (error instanceof RetryLaterError) {
        trace('send', 'retry', error);
        await scheduleRetry(row, error);
        return;
      }
      trace('send', 'refused', error);
      const message = error instanceof RefusedError ? error.publicMessage : readPublicPublishFailureMessage(error, row.platform);
      await failUnsent(row, message, describeTikTokError(error));
      return;
    }

    const acceptedAtMs = nowMs();
    const accepted = await provider.markAccepted({
      postId: row.postId, platform: row.platform, generation: row.providerGeneration,
      providerPostId: init.publishId, acceptedAt: at(acceptedAtMs),
      nextCheckAt: at(acceptedAtMs + tikTokUploadCheckDelayMs),
      dueAt: row.providerDueAt ?? at(dueMs)
    });
    // The row changed meanwhile (cancelled, edited, failed): never upload, so
    // this init can never publish.
    if (!accepted) {
      trace('send', 'superseded');
      return;
    }

    try {
      await uploadFile(init.uploadUrl!, prepared);
    } catch (error) {
      trace('upload', 'failed', error);
      // A new generation and a new init later; refunded if it gives up.
      const requeued = await provider.requeue({
        postId: row.postId, platform: row.platform, expectedProviderPostId: init.publishId, nextAttemptAt: nowIso()
      });
      if (requeued) await scheduleRetry(row, error, row.providerGeneration + 1);
      return;
    }
    await provider.scheduleResultCheck({
      postId: row.postId, platform: row.platform, providerPostId: init.publishId,
      nextCheckAt: at(nowMs() + tikTokResultFirstCheckMs)
    });
  };

  const nextCheckAt = (acceptedAtMs: number) =>
    at(nowMs() + (nowMs() - acceptedAtMs < tikTokResultFastWindowMs ? tikTokResultFastCheckMs : tikTokResultSlowCheckMs));

  // Reads one accepted row's status at TikTok and applies it.
  const checkRow = async (row: ProviderPublishRow) => {
    const publishId = row.providerPostId!;
    const post = await postStore.findOwned({ postId: row.postId, userId: row.userId });
    if (!post) {
      // Deleted locally (the memory store; the database cascades). TikTok
      // has no cancel, so only the row goes.
      await provider.deletePending({ postId: row.postId, platform: row.platform, expectedProviderPostId: publishId });
      return;
    }
    if (post.publishProvider !== 'POSTPROXY') return;
    const acceptedAtMs = Date.parse(row.providerAcceptedAt ?? row.providerDueAt ?? post.createdAt);
    const giveUp = () => complete(row, { status: 'FAILED', errorMessage: unconfirmedMessage }, {
      expectedProviderPostId: publishId, lastError: 'unconfirmed: no final TikTok status within 72 hours'
    });
    const retryLater = (error: unknown) => provider.scheduleResultCheck({
      postId: row.postId, platform: row.platform, providerPostId: publishId,
      nextCheckAt: at(nowMs() + resultRetryMs), lastError: describeTikTokError(error)
    });

    let status;
    try {
      const snapshot = post.platformTargets?.TIKTOK;
      const connection = (await socialConnectionStore.listConnections({ userId: post.userId, platform: 'TIKTOK' }))
        .find((candidate) => candidate.platform === 'TIKTOK' &&
          (snapshot ? candidate.postPeerAccountId === snapshot.accountId : true));
      if (!connection || readConnectionProvider(connection) !== 'TIKTOK') throw new TikTokReconnectRequiredError();
      status = await client.fetchPublishStatus({ accessToken: await tokens.getAccessToken(connection), publishId });
    } catch (error) {
      const tokenGone = error instanceof TikTokReconnectRequiredError ||
        (error instanceof TikTokApiError && (error.kind === 'auth' || error.kind === 'scope'));
      if (tokenGone) {
        // TikTok has the upload, but it can no longer be read: unconfirmed,
        // never refunded.
        trace('status', 'token_gone', error);
        await complete(row, { status: 'FAILED', errorMessage: unconfirmedMessage }, {
          expectedProviderPostId: publishId, lastError: `unconfirmed: ${describeTikTokError(error)}`
        });
        return;
      }
      if (nowMs() > acceptedAtMs + tikTokResultGiveUpMs) {
        await giveUp();
        return;
      }
      trace('status', 'retry', error);
      await retryLater(error);
      return;
    }

    if (status.status === 'PUBLISH_COMPLETE' || status.status === 'SEND_TO_USER_INBOX') {
      const deliveryOutcome = status.status === 'SEND_TO_USER_INBOX'
        ? 'DRAFT' as const
        : readRequestedDeliveryOutcome({ platform: 'TIKTOK', platformSettings: post.platformSettings });
      const externalPostId = status.status === 'PUBLISH_COMPLETE' ? status.publicPostIds[0] : undefined;
      await complete(row, {
        status: 'PUBLISHED', ...(externalPostId ? { externalPostId } : {}), deliveryOutcome, publishedAt: nowIso()
      }, { expectedProviderPostId: publishId });
      return;
    }
    if (status.status === 'FAILED') {
      // TikTok processed and refused the upload: nothing was posted, so the
      // unit goes back (owner rule 2026-12-06).
      await complete(row, { status: 'FAILED', errorMessage: rejectedMessage }, {
        expectedProviderPostId: publishId, lastError: `failed: ${status.failReason ?? 'unknown'}`, refundable: true
      });
      return;
    }
    if (status.status === 'PROCESSING_UPLOAD' && nowMs() > acceptedAtMs + tikTokUploadStaleMs) {
      // The upload never completed (its URL expired): send it again.
      await provider.requeue({
        postId: row.postId, platform: row.platform, expectedProviderPostId: publishId, nextAttemptAt: nowIso()
      });
      return;
    }
    if (nowMs() > acceptedAtMs + tikTokResultGiveUpMs) {
      await giveUp();
      return;
    }
    await provider.scheduleResultCheck({
      postId: row.postId, platform: row.platform, providerPostId: publishId, nextCheckAt: nextCheckAt(acceptedAtMs)
    });
  };

  const sendOnce = async () => {
    const rows = await provider.listTikTokOutbox({ now: nowIso(), limit });
    await runForOwners(rows, sendRow, async (row) => {
      // Not an attempt: the account is being deleted (or busy).
      await provider.scheduleRetry({
        postId: row.postId, platform: row.platform, generation: row.providerGeneration,
        attempts: row.providerAttempts, nextAttemptAt: at(nowMs() + ownerUnavailableRetryMs)
      });
    }, 'tiktok.outbox');
  };

  const checkResultsOnce = async () => {
    const rows = await provider.listTikTokResultChecks({ now: nowIso(), limit });
    await runForOwners(rows, checkRow, async (row) => {
      await provider.scheduleResultCheck({
        postId: row.postId, platform: row.platform, providerPostId: row.providerPostId!,
        nextCheckAt: at(nowMs() + resultRetryMs)
      });
    }, 'tiktok.results');
  };

  // One run at a time in this process; a caller during a run shares it.
  let active: Promise<void> | undefined;
  const runOnce = () => {
    active ??= (async () => {
      let failure: unknown;
      for (const [operation, name] of [[sendOnce, 'outbox'], [checkResultsOnce, 'results']] as const) {
        try {
          await operation();
        } catch (error) {
          reportMonitoringError(error, { operation: `tiktok.${name}` });
          failure ??= error;
        }
      }
      // eslint-disable-next-line @typescript-eslint/only-throw-error -- rethrows the first caught failure unchanged
      if (failure !== undefined) throw failure;
    })().finally(() => { active = undefined; });
    return active;
  };

  return { runOnce, sendOnce, checkResultsOnce };
};
