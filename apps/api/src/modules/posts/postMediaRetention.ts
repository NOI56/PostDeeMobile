import type { PostStore } from './postStore.js';

// Video and cover files of a finished post (published, partly published or
// failed) are deleted from storage this many days after it finished (owner
// decision 2026-11-17). A file is deleted only once every post that uses it
// has finished that long ago, so a post still waiting to be sent (scheduled
// up to 30 days ahead) never loses its file. Store-link images are never
// touched: no post refers to them. Changing this changes what customers are
// told about how long their uploads are kept.
export const postMediaRetentionDays = 7;
export const postMediaSweepBatchSize = 50;
export const postMediaMaxBatchesPerRun = 10;
export const postMediaFirstSweepDelayMs = 2 * 60_000;
export const postMediaSweepIntervalMs = 30 * 60_000;

const dayMs = 24 * 60 * 60 * 1000;

// Posts that finished strictly before the cutoff are expired.
export const postMediaCutoff = (now: Date) => new Date(now.getTime() - postMediaRetentionDays * dayMs);

export type PostMediaRetentionStore = Required<
  Pick<PostStore, 'listExpiredMedia' | 'claimExpiredMedia' | 'releaseExpiredMediaClaim'>
>;

export type PostMediaRetentionSweeper = {
  start: () => void;
  stop: () => void;
  drain: () => Promise<void>;
  runOnce: () => Promise<void>;
};

/**
 * Periodically deletes the files of posts past their media retention. Each
 * post is claimed (marked) first, so a new post can no longer use its files,
 * then its files are deleted; a failed deletion releases the claim for the
 * next run. Independent of the publish scheduler and never part of readiness;
 * a failed run is logged by code and never throws.
 */
export const createPostMediaRetentionSweeper = ({
  store,
  deleteObject,
  now = () => new Date(),
  batchSize = postMediaSweepBatchSize,
  maxBatchesPerRun = postMediaMaxBatchesPerRun,
  firstRunDelayMs = postMediaFirstSweepDelayMs,
  intervalMs = postMediaSweepIntervalMs
}: {
  store: PostMediaRetentionStore;
  deleteObject: (storageKey: string) => Promise<void>;
  now?: () => Date;
  batchSize?: number;
  maxBatchesPerRun?: number;
  firstRunDelayMs?: number;
  intervalMs?: number;
}): PostMediaRetentionSweeper => {
  let firstRun: ReturnType<typeof setTimeout> | undefined;
  let interval: ReturnType<typeof setInterval> | undefined;
  let activeRun: Promise<void> | undefined;
  let stopped = false;
  const limit = Math.max(1, Math.floor(batchSize));
  const batches = Math.max(1, Math.floor(maxBatchesPerRun));

  const runOnce = (): Promise<void> => {
    if (activeRun) return activeRun;
    activeRun = (async () => {
      let freedPosts = 0;
      let failures = 0;
      try {
        const finishedBefore = postMediaCutoff(now()).toISOString();
        // Posts made from one upload share files; delete each file once per run.
        const deletedKeys = new Set<string>();
        for (let batch = 0; batch < batches && !stopped; batch += 1) {
          const candidates = await store.listExpiredMedia({ finishedBefore, limit });
          let claimedInBatch = 0;
          for (const candidate of candidates) {
            if (stopped) break;
            const deletedAt = now().toISOString();
            let claimed = false;
            try {
              claimed = await store.claimExpiredMedia({
                postId: candidate.postId, userId: candidate.userId, finishedBefore, deletedAt
              });
            } catch {
              failures += 1;
              continue;
            }
            if (!claimed) continue;
            claimedInBatch += 1;
            try {
              for (const storageKey of candidate.storageKeys) {
                if (deletedKeys.has(storageKey)) continue;
                await deleteObject(storageKey);
                deletedKeys.add(storageKey);
              }
              freedPosts += 1;
            } catch {
              failures += 1;
              try {
                await store.releaseExpiredMediaClaim({ postId: candidate.postId, deletedAt });
              } catch {
                // The post stays marked and its remaining file is left behind;
                // the failure count below reports it.
              }
            }
          }
          // A short batch means nothing older is left; a batch that claimed
          // nothing (lost races) would only be read again.
          if (candidates.length < limit || claimedInBatch === 0) break;
        }
      } catch {
        failures += 1;
      }
      // Counts only: never log owners, posts or file names.
      if (freedPosts > 0) {
        console.log('Post media expired', { posts: freedPosts });
      }
      if (failures > 0) {
        console.error('Post media expiry incomplete', { code: 'POST_MEDIA_EXPIRY_INCOMPLETE', count: failures });
      }
    })().finally(() => { activeRun = undefined; });
    return activeRun;
  };

  const stop = () => {
    stopped = true;
    if (firstRun) {
      clearTimeout(firstRun);
      firstRun = undefined;
    }
    if (interval) {
      clearInterval(interval);
      interval = undefined;
    }
  };

  return {
    start: () => {
      if (interval) return;
      stopped = false;
      // Unreferenced, so these timers never keep the process alive on their own.
      firstRun = setTimeout(() => {
        firstRun = undefined;
        void runOnce();
      }, firstRunDelayMs);
      firstRun.unref();
      interval = setInterval(() => { void runOnce(); }, intervalMs);
      interval.unref();
    },
    stop,
    drain: async () => {
      stop();
      await activeRun;
    },
    runOnce
  };
};
