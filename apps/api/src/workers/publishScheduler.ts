import type { PlatformPublishStore } from '../modules/platformPublishes/platformPublishStore.js';
import type { RunWithActiveOwner } from '../modules/account/ownerOperationQueue.js';
import {
  type PublishNotifier,
  createNoopPublishNotifier
} from '../modules/notifications/publishNotifier.js';
import { maxDuePostsPerPoll, type DuePostCursor, type PostStore } from '../modules/posts/postStore.js';
import { reconcileInterruptedPublishes } from './interruptedPublishRecovery.js';
import type { ReadOwnerPlan } from './scheduledPublishPlan.js';
import { reportMonitoringError } from '../monitoring/sentryMonitoring.js';
import {
  type PlatformPublisher,
  type VideoStorageCleaner,
  createMockPlatformPublisher,
  createMockVideoStorageCleaner,
  processPublishJobForPost
} from './publishWorker.js';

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
  onPostSettled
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
  sweepExpiredUploads?: () => Promise<{ retired: number; failed: number }>;
  uploadSweepIntervalMs?: number;
  // Posts published at once within a poll (PUBLISH_MAX_CONCURRENT, default 4).
  // Each claim is atomic, so this only bounds load on the provider and the
  // single API instance; a waiting publish holds no database connection.
  maxConcurrentPublishes?: number;
  // Called once a post reaches a final status (published or failed), so the
  // in-memory publish queue can drop its job instead of growing forever.
  onPostSettled?: (postId: string) => Promise<void>;
}): PublishScheduler => {
  let timer: ReturnType<typeof setInterval> | undefined;
  let sweepTimer: ReturnType<typeof setInterval> | undefined;
  let activeRun: Promise<void> | undefined;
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

    for (let attempt = 1; attempt <= attemptLimit; attempt += 1) {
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
          now
        });
        if (result.requiresReconciliation) {
          requiresReconciliation = true;
        } else if (result.status !== 'SKIPPED') {
          // A skipped post lost its claim (e.g. it was rescheduled) and is still queued.
          await reportSettled(post.id);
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

        if (attempt === attemptLimit) {
          reportMonitoringError(error, { operation: 'scheduler.process' });
          await postStore.updateStatus({ postId: post.id, status: 'FAILED' });
          await reportSettled(post.id);

          try {
            await notifier.notifyPublishResult({
              userId: post.userId,
              postId: post.id,
              outcome: 'FAILED'
            });
          } catch {
            // Best-effort notification; the terminal status is already stored.
          }

          return;
        }

        await postStore.updateStatus({ postId: post.id, status: 'QUEUED' });
        await sleep(retryBackoffMs * 2 ** (attempt - 1));
      }
    }
  };

  const publishDuePost = (post: Awaited<ReturnType<PostStore['listDue']>>[number]) =>
    runWithActiveOwner
      ? runWithActiveOwner(post.userId, () => publishDuePostWork(post))
      : publishDuePostWork(post);

  const runOnce = (): Promise<void> => {
    if (stopped) return Promise.resolve();
    if (activeRun) return activeRun;
    activeRun = Promise.resolve().then(async () => {
      try {
        const pollNow = now();
        let persistenceFailed = false;
        for (let batch = 0; batch < maxDueBatchesPerPoll && !stopped; batch += 1) {
          const duePosts = await postStore.listDue({
            now: pollNow,
            ...(dueCursor ? { after: dueCursor } : {})
          });
          // A bounded pool, so one slow provider publish (polling can take
          // minutes) does not hold back the other posts due in this batch.
          // Posts start in order, so the cursor still marks the last one tried.
          let nextIndex = 0;
          const publishNext = async (): Promise<void> => {
            while (!stopped && nextIndex < duePosts.length) {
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

  const sweepUploadsOnce = (): Promise<void> => {
    if (stopped || !sweepExpiredUploads) return Promise.resolve();
    if (activeSweep) return activeSweep;
    activeSweep = (async () => {
      try {
        const { retired, failed } = await sweepExpiredUploads();
        if (retired > 0) {
          console.log('Expired upload sessions retired', { count: retired });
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
        if (activeRun) throw new Error('Publish scheduler is still draining');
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
          const recovery = await reconcileInterruptedPublishes({ postStore, platformPublishStore });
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
      await activeRun;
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
