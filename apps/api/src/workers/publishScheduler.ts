import type { PlatformPublishStore } from '../modules/platformPublishes/platformPublishStore.js';
import type { RunWithActiveOwner } from '../modules/account/ownerOperationQueue.js';
import {
  type PublishNotifier,
  createNoopPublishNotifier
} from '../modules/notifications/publishNotifier.js';
import { maxDuePostsPerPoll, type DuePostCursor, type PostStore } from '../modules/posts/postStore.js';
import { createInProcessPublishResults } from './inProcessPublishResults.js';
import { reconcileInterruptedPublishes } from './interruptedPublishRecovery.js';
import type { ReadOwnerPlan } from './scheduledPublishPlan.js';
import { reportMonitoringError } from '../monitoring/sentryMonitoring.js';
import {
  type PlatformPublisher,
  type ProviderRefusal,
  type ProviderRefusalReason,
  type VideoStorageCleaner,
  createMockPlatformPublisher,
  createMockVideoStorageCleaner,
  processPublishJobForPost
} from './publishWorker.js';
import { returnUnsentPostUnits } from './unsentPostUnits.js';
import { createProviderRefusalAlerts, type ProviderRefusingAlert } from './providerRefusalAlerts.js';

// After the provider refuses a post without creating it, the scheduler stops
// starting publishes for a while; refused posts stay QUEUED and are tried
// again when it resumes. Used-up provider credits need the owner to buy more,
// and a refused API key needs the owner to replace it.
export const providerRefusalPauseMs: Record<ProviderRefusalReason, number> = {
  NO_CREDITS: 10 * 60_000,
  UNAUTHORIZED: 10 * 60_000,
  UNAVAILABLE: 60_000,
  RATE_LIMITED: 30_000
};
const maxRateLimitPauseMs = 10 * 60_000;

// A refused post waits in the queue at most this long after it was due (its
// schedule, or when it was created for post now); then it fails as before.
export const providerRefusalMaxWaitMs = 24 * 60 * 60_000;

const providerRefusalLogCodes: Record<ProviderRefusalReason, string> = {
  NO_CREDITS: 'PUBLISH_PROVIDER_NO_CREDITS',
  UNAUTHORIZED: 'PUBLISH_PROVIDER_UNAUTHORIZED',
  UNAVAILABLE: 'PUBLISH_PROVIDER_UNAVAILABLE',
  RATE_LIMITED: 'PUBLISH_PROVIDER_RATE_LIMITED'
};

// Only the owner can fix these (buy provider credits, replace the API key).
const monitoredProviderRefusals: Partial<Record<ProviderRefusalReason, string>> = {
  NO_CREDITS: 'Publishing provider credits are used up',
  UNAUTHORIZED: 'Publishing provider refused the API key'
};

export type PublishScheduler = {
  start: () => Promise<void>;
  stop: () => void;
  runOnce: () => Promise<void>;
  drain?: () => Promise<void>;
  checkReady?: () => Promise<void>;
  sweepUploadsOnce?: () => Promise<void>;
};

// One poll reads up to this many batches of maxDuePostsPerPoll due posts. A
// cursor kept across polls resumes after the last post tried, so posts the
// scheduler cannot start (for example an owner whose account deletion is in
// progress) are visited once per cycle and never hide later owners' posts.
export const maxDueBatchesPerPoll = 10;

const activationBacklogInspectionFailedMessage =
  'Social publishing activation blocked: backlog inspection failed';

const wait = async (delayMs: number) =>
  new Promise<void>((resolve) => {
    setTimeout(resolve, delayMs);
  });

/**
 * In-process publish scheduler for the in-memory queue (PUBLISH_QUEUE=memory).
 *
 * Polls the post store for posts whose time has come (post-now or scheduledAt
 * in the past), then runs them through {@link processPublishJob} and advances
 * the post status QUEUED -> PUBLISHING -> PUBLISHED/FAILED. The publisher is a
 * mock for now; real platform posting (PostPeer) plugs in via `publisher`.
 */
export const createPublishScheduler = ({
  postStore,
  platformPublishStore,
  publisher = createMockPlatformPublisher(),
  storage = createMockVideoStorageCleaner(),
  notifier = createNoopPublishNotifier(),
  assertOwnerActive,
  runWithActiveOwner,
  readOwnerPlan,
  requireEmptyBacklogOnStart = false,
  intervalMs = 5000,
  now = () => new Date().toISOString(),
  maxPrePublishAttempts = 3,
  prePublishRetryBackoffMs = 1_000,
  sleep = wait,
  sweepExpiredUploads,
  uploadSweepIntervalMs = 10 * 60_000,
  maxConcurrentPublishes = 4,
  onPostSettled,
  runDueWork,
  runSideWork,
  onProviderRefusing
}: {
  postStore: PostStore;
  platformPublishStore: PlatformPublishStore;
  publisher?: PlatformPublisher;
  storage?: VideoStorageCleaner;
  notifier?: PublishNotifier;
  assertOwnerActive?: (ownerId: string) => Promise<void>;
  runWithActiveOwner?: RunWithActiveOwner;
  readOwnerPlan?: ReadOwnerPlan;
  requireEmptyBacklogOnStart?: boolean;
  intervalMs?: number;
  now?: () => string;
  maxPrePublishAttempts?: number;
  prePublishRetryBackoffMs?: number;
  sleep?: (delayMs: number) => Promise<void>;
  // Best-effort cleanup of expired managed upload sessions. It runs on its own
  // interval and never affects publishing readiness.
  sweepExpiredUploads?: () => Promise<{ retired: number; failed: number; released?: number }>;
  uploadSweepIntervalMs?: number;
  // Posts published at once within a poll (PUBLISH_MAX_CONCURRENT, default 4).
  // Each claim is atomic, so this only bounds load on the provider and the
  // single API instance; a waiting publish holds no database connection.
  maxConcurrentPublishes?: number;
  // Called once a post reaches a final status (published or failed), so the
  // in-memory publish queue can drop its job instead of growing forever.
  onPostSettled?: (postId: string) => Promise<void>;
  // Replaces the due-post loop on every poll (SOCIAL_PUBLISHER=postproxy:
  // the PostProxy outbox, which never sends through `publisher`). Startup
  // recovery, readiness and the upload sweep stay as they are.
  runDueWork?: () => Promise<void>;
  // Runs on every poll next to the due-post loop, also while the loop is
  // paused after a provider refusal (the free plan on PostPeer, or a
  // rollback from PostProxy: its outbox keeps serving the posts made for
  // it). It has its own single flight, so a slow due-post loop (a PostPeer
  // publish may poll for minutes) never holds it back and it never overlaps
  // itself. Its failures are reported and never change readiness. Without
  // it every poll is as before.
  runSideWork?: () => Promise<void>;
  // A team alert while `publisher` refuses posts for a reason about
  // PostDee's account (the free plan on PostPeer): at once for used-up
  // credits or a refused key, after 30 minutes for an unavailable service
  // or rate limiting; at most once an hour per reason, never for one post's
  // own problem (providerRefusalAlerts.ts). Best effort, never awaited.
  onProviderRefusing?: (alert: ProviderRefusingAlert) => void | Promise<void>;
}): PublishScheduler => {
  let timer: ReturnType<typeof setInterval> | undefined;
  let sweepTimer: ReturnType<typeof setInterval> | undefined;
  let activeRun: Promise<void> | undefined;
  let activeSideRun: Promise<void> | undefined;
  let activeResultRun: Promise<void> | undefined;
  let activeSweep: Promise<void> | undefined;
  let dueCursor: DuePostCursor | undefined;
  let stopped = false;
  let pollHealthy = true;
  let requiresReconciliation = false;
  let starting: Promise<void> | undefined;
  let generation = 0;
  const attemptLimit = Math.max(1, Math.floor(maxPrePublishAttempts));
  const retryBackoffMs = Math.max(0, prePublishRetryBackoffMs);
  const concurrencyLimit = Math.max(1, Math.floor(maxConcurrentPublishes));
  // While the provider refuses posts, start no publishes until this time.
  let pausedUntilMs = 0;
  const isPaused = () => Date.parse(now()) < pausedUntilMs;
  const refusalAlerts = createProviderRefusalAlerts({
    ...(onProviderRefusing ? { onAlert: onProviderRefusing } : {}),
    nowMs: () => Date.parse(now())
  });
  // A publisher that can hand a post over before it is final (PostPeer):
  // such platforms are saved as waiting and finished in the background
  // (inProcessPublishResults.ts), as are publishes a restart interrupted.
  // Without it (mock, disabled, a store without waiting rows) every poll
  // is as before.
  const inProcessResults = publisher.checkResult && platformPublishStore.inProcess &&
      platformPublishStore.listForPostIds && postStore.listInterruptedPublishes
    ? createInProcessPublishResults({
        postStore, platformPublishStore, checkResult: publisher.checkResult, notifier,
        ...(onPostSettled ? { onPostSettled } : {}),
        ...(runWithActiveOwner ? { runWithActiveOwner } : {}),
        ...(assertOwnerActive ? { assertOwnerActive } : {}),
        now
      })
    : undefined;

  const pauseForProviderRefusal = (refusal: ProviderRefusal) => {
    const pauseMs = refusal.reason === 'RATE_LIMITED'
      ? Math.min(Math.max(refusal.retryAfterMs ?? 0, providerRefusalPauseMs.RATE_LIMITED), maxRateLimitPauseMs)
      : providerRefusalPauseMs[refusal.reason];
    const nowMs = Date.parse(now());
    const alreadyPaused = nowMs < pausedUntilMs;
    pausedUntilMs = Math.max(pausedUntilMs, nowMs + pauseMs);
    if (alreadyPaused) return;
    // Codes and seconds only: never owners, posts or provider text.
    console.error('Social publishing paused', {
      code: providerRefusalLogCodes[refusal.reason],
      resumeInSeconds: Math.round((pausedUntilMs - nowMs) / 1000)
    });
    const monitored = monitoredProviderRefusals[refusal.reason];
    if (monitored) {
      // Only the owner can fix this: raise an alert.
      reportMonitoringError(new Error(monitored), {
        operation: 'scheduler.providerRefusal'
      });
    }
  };

  const reportSettled = async (postId: string) => {
    try {
      await onPostSettled?.(postId);
    } catch {
      // Queue bookkeeping must not affect the stored publish outcome.
    }
  };

  const publishDuePostWork = async (post: Awaited<ReturnType<PostStore['listDue']>>[number]) => {
    let externalPublishStarted = false;
    const trackedPublisher: PlatformPublisher = {
      publish: async (input) => {
        externalPublishStarted = true;
        return publisher.publish(input);
      }
    };
    const notifyFailed = async () => {
      try {
        await notifier.notifyPublishResult({ userId: post.userId, postId: post.id, outcome: 'FAILED' });
      } catch {
        // Best-effort notification; the terminal status is already stored.
      }
    };

    for (let attempt = 1; attempt <= attemptLimit; attempt += 1) {
      // Set once the worker has stored FAILED for a failure it threw.
      let failedStatusStored = false;
      try {
        const result = await processPublishJobForPost({
          jobData: {
            userId: post.userId,
            postId: post.id,
            caption: post.caption,
            videoS3Key: post.videoS3Key,
            ...(post.coverImageS3Key
              ? { coverImageS3Key: post.coverImageS3Key }
              : {}),
            ...(post.coverFrameTimeMs !== undefined
              ? { coverFrameTimeMs: post.coverFrameTimeMs }
              : {}),
            platforms: post.platforms,
            ...(post.platformSettings
              ? { platformSettings: post.platformSettings }
              : {}),
            ...(post.platformTargets ? { platformTargets: post.platformTargets } : {}),
            runAt: post.scheduledAt ?? now(),
            status: post.scheduledAt ? 'SCHEDULED' : 'READY'
          },
          postStore,
          publisher: trackedPublisher,
          storage,
          platformPublishStore,
          notifier,
          assertOwnerActive,
          runWithActiveOwner,
          readOwnerPlan,
          now,
          // A refused post goes back to the queue until it has waited too long.
          deferProviderRefusals:
            Date.parse(post.scheduledAt ?? post.createdAt) + providerRefusalMaxWaitMs > Date.parse(now()),
          deferUnconfirmedResults: inProcessResults !== undefined,
          // After a provider call the worker's FAILED push is final (no retry
          // below). Before one, this loop retries the post and sends the push
          // itself only when no retry follows.
          sendThrownFailurePush: () => {
            failedStatusStored = true;
            return externalPublishStarted;
          }
        });
        if (result.providerRefusal) {
          pauseForProviderRefusal(result.providerRefusal);
          refusalAlerts.noteRefusal(result.providerRefusal);
        } else if (result.status === 'PUBLISHED' || result.status === 'PARTIAL_FAILED' ||
            result.status === 'PUBLISHING') {
          // The provider took a post: whatever refused before has passed.
          refusalAlerts.noteAccepted();
        }
        if (result.requiresReconciliation) {
          requiresReconciliation = true;
        } else if (result.status !== 'SKIPPED' && result.status !== 'DEFERRED' && result.status !== 'PUBLISHING') {
          // A skipped post lost its claim (e.g. it was rescheduled) and a
          // deferred one went back to the queue; both are still queued. A
          // post still publishing settles when its result check finishes it.
          await reportSettled(post.id);
        }
        if (result.status === 'PUBLISHING' && inProcessResults) {
          // The result check may already have finished a waiting platform
          // while another platform's publish call was still running, so it
          // could not settle the post then. Settle it now if every platform
          // is final (a compare-and-set: the status, push and settled
          // follow-up happen once); otherwise the check settles it later.
          try {
            await inProcessResults.settlePost(post.id, post.userId);
          } catch (error) {
            // The interrupted-publish pass settles it within 15 minutes.
            reportMonitoringError(error, { operation: 'scheduler.settle' });
          }
        }
        return;
      } catch (error) {
        // Once a provider call starts, its outcome can be ambiguous. The worker
        // already fails the post closed; never create another provider post.
        if (externalPublishStarted) {
          reportMonitoringError(error, { operation: 'scheduler.process' });
          // Persistence may have failed after provider acceptance. Keep readiness
          // unavailable until restart/reconciliation examines the saved receipts.
          requiresReconciliation = true;
          return;
        }

        // The last attempt ends the post; an earlier one puts it back in the queue.
        const lastAttempt = attempt === attemptLimit;
        if (lastAttempt) {
          reportMonitoringError(error, { operation: 'scheduler.process' });
        }
        // No provider call was made, so a post that ends here gets every unit back.
        const returnUnits = () => returnUnsentPostUnits({
          postStore, postId: post.id, userId: post.userId, platforms: post.platforms
        });
        try {
          await postStore.updateStatus({ postId: post.id, status: lastAttempt ? 'FAILED' : 'QUEUED' });
        } catch (statusError) {
          // A FAILED status the worker stored stays and nothing tries the
          // post again: the member hears it once.
          if (failedStatusStored) {
            await returnUnits();
            await notifyFailed();
          }
          throw statusError;
        }
        if (lastAttempt) {
          await returnUnits();
          await reportSettled(post.id);
          await notifyFailed();
          return;
        }
        await sleep(retryBackoffMs * 2 ** (attempt - 1));
      }
    }
  };

  const publishDuePost = (post: Awaited<ReturnType<PostStore['listDue']>>[number]) =>
    runWithActiveOwner
      ? runWithActiveOwner(post.userId, () => publishDuePostWork(post))
      : publishDuePostWork(post);

  const runSideWorkSafely = async (work: () => Promise<void>) => {
    try {
      await work();
    } catch (error) {
      reportMonitoringError(error, { operation: 'scheduler.sideWork' });
    }
  };

  // One side-work round at a time, started whatever the due-post loop does.
  const runSideOnce = (): Promise<void> => {
    if (!runSideWork || stopped) return Promise.resolve();
    if (activeSideRun) return activeSideRun;
    activeSideRun = runSideWorkSafely(runSideWork).finally(() => { activeSideRun = undefined; });
    return activeSideRun;
  };

  // The in-process result checks: their own single flight (a slow status
  // read never holds back publishing), also while publishing is paused (they
  // only read). They throttle themselves and never throw.
  const runResultsOnce = (): Promise<void> => {
    if (!inProcessResults || stopped) return Promise.resolve();
    if (activeResultRun) return activeResultRun;
    activeResultRun = runSideWorkSafely(inProcessResults.runOnce).finally(() => { activeResultRun = undefined; });
    return activeResultRun;
  };

  const runDueOnce = (): Promise<void> => {
    // While paused after a provider refusal, due posts simply wait.
    if (stopped || isPaused()) return Promise.resolve();
    if (activeRun) return activeRun;
    activeRun = Promise.resolve().then(async () => {
      try {
        if (runDueWork) {
          await runDueWork();
          pollHealthy = true;
          return;
        }
        const pollNow = now();
        let persistenceFailed = false;
        for (let batch = 0; batch < maxDueBatchesPerPoll && !stopped && !isPaused(); batch += 1) {
          const duePosts = await postStore.listDue({
            now: pollNow,
            ...(dueCursor ? { after: dueCursor } : {})
          });
          // A bounded pool, so one slow provider publish (polling can take
          // minutes) does not hold back the other posts due in this batch.
          // Posts start in order, so the cursor still marks the last one tried.
          let nextIndex = 0;
          const publishNext = async (): Promise<void> => {
            while (!stopped && !isPaused() && nextIndex < duePosts.length) {
              const post = duePosts[nextIndex];
              nextIndex += 1;
              dueCursor = { id: post.id, ...(post.scheduledAt ? { scheduledAt: post.scheduledAt } : {}) };
              try {
                await publishDuePost(post);
              } catch (error) {
                // Preserve an uncertain provider outcome. A later healthy poll can
                // retry only rows that remain safely QUEUED before provider intake.
                persistenceFailed = true;
                reportMonitoringError(error, { operation: 'scheduler.process' });
              }
            }
          };
          await Promise.all(
            Array.from({ length: Math.min(concurrencyLimit, duePosts.length) }, publishNext)
          );
          if (duePosts.length < maxDuePostsPerPoll) {
            // End of the due list: the next batch starts from the beginning.
            dueCursor = undefined;
            break;
          }
        }
        pollHealthy = !persistenceFailed;
      } catch (error) {
        pollHealthy = false;
        reportMonitoringError(error, { operation: 'scheduler.poll' });
        throw error;
      }
    }).finally(() => { activeRun = undefined; });
    return activeRun;
  };

  // One poll: the due-post loop and the side work start together, each
  // joining its own round if one is still running. It settles once both
  // have; only the due-post loop can reject.
  const runOnce = async (): Promise<void> => {
    const sideRun = runSideOnce();
    const resultRun = runResultsOnce();
    try {
      await runDueOnce();
    } finally {
      await sideRun;
      await resultRun;
    }
  };

  const sweepUploadsOnce = (): Promise<void> => {
    if (stopped || !sweepExpiredUploads) return Promise.resolve();
    if (activeSweep) return activeSweep;
    activeSweep = (async () => {
      try {
        const { retired, failed, released } = await sweepExpiredUploads();
        if (retired > 0) {
          console.log('Expired upload sessions retired', { count: retired });
        }
        // Completed uploads no post uses, handed to the released-file cleanup
        // (unusedUploadRelease.ts), which deletes them a day later.
        if (released) {
          console.log('Unused uploads released', { count: released });
        }
        if (failed > 0) {
          console.error('Expired upload session sweep incomplete', {
            code: 'UPLOAD_SWEEP_INCOMPLETE', count: failed
          });
        }
      } catch (error) {
        reportMonitoringError(error, { operation: 'scheduler.uploadSweep' });
      }
    })().finally(() => { activeSweep = undefined; });
    return activeSweep;
  };

  const stop = () => {
    generation += 1;
    stopped = true;
    if (timer) {
      clearInterval(timer);
      timer = undefined;
    }
    if (sweepTimer) {
      clearInterval(sweepTimer);
      sweepTimer = undefined;
    }
  };

  return {
    start: () => {
      if (starting) return starting;
      if (timer) return Promise.resolve();
      const startGeneration = generation;
      starting = (async () => {
        if (activeRun || activeSideRun || activeResultRun) throw new Error('Publish scheduler is still draining');
        if (requireEmptyBacklogOnStart) {
          let pendingPostCount: Awaited<ReturnType<PostStore['countPublishBacklog']>>;

          try {
            pendingPostCount = await postStore.countPublishBacklog();
          } catch {
            // Do not leak database connection details through deployment logs.
            throw new Error(activationBacklogInspectionFailedMessage);
          }

          if (pendingPostCount > 0) {
            throw new Error(
              `Social publishing activation blocked: ${pendingPostCount} queued or publishing posts exist`
            );
          }
        }

        try {
          // With the result checks, a post they finish by themselves does not
          // need an operator.
          const recovery = await reconcileInterruptedPublishes({
            postStore, platformPublishStore, resultsCheckedInBackground: inProcessResults !== undefined
          });
          requiresReconciliation = recovery.requiresReconciliation > 0;
          if (recovery.recovered > 0) {
            console.log('Interrupted publishing statuses recovered', { count: recovery.recovered });
          }
          if (requiresReconciliation) {
            console.error('Interrupted publishing requires operator reconciliation', {
              code: 'PUBLISH_RECONCILIATION_REQUIRED', count: recovery.requiresReconciliation
            });
          }
        } catch {
          throw new Error('Interrupted publish inspection failed');
        }
        if (startGeneration !== generation) return;
        timer = setInterval(() => {
          void runOnce().catch(() => {
            console.error('Publish scheduler poll failed', { code: 'PUBLISH_POLL_FAILED' });
          });
        }, intervalMs);
        if (sweepExpiredUploads) {
          sweepTimer = setInterval(() => { void sweepUploadsOnce(); }, uploadSweepIntervalMs);
        }
        stopped = false;
      })().finally(() => { starting = undefined; });
      return starting;
    },
    stop,
    drain: async () => {
      stop();
      await starting;
      // Every round in flight finishes. The side work and result checks
      // never reject; a failed due-post round still fails the drain, as before.
      const [dueRun, sideRun, resultRun] = [activeRun, activeSideRun, activeResultRun];
      await sideRun;
      await resultRun;
      await dueRun;
      await activeSweep;
    },
    checkReady: async () => {
      if (!timer || stopped || !pollHealthy || requiresReconciliation) {
        throw new Error('Publish scheduler unavailable');
      }
    },
    runOnce,
    sweepUploadsOnce
  };
};
