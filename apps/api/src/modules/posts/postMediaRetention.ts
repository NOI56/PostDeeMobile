import {
  releasedPostMediaGraceHours,
  type PostStore,
  type ReleasedPostMediaClaim,
  type UnpurgedPostMediaCursor,
  type UnpurgedReleasedPostMediaCursor
} from './postStore.js';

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

// Files of deleted posts released strictly before the cutoff may be deleted.
export const releasedPostMediaCutoff = (now: Date) =>
  new Date(now.getTime() - releasedPostMediaGraceHours * 60 * 60 * 1000);

type ReleasedPostMediaMethods =
  'listReleasedMedia' | 'claimReleasedMedia' | 'listUnpurgedReleasedMedia' | 'markReleasedMediaPurged';

// The released-file methods are optional: without all four the sweep only
// handles finished posts.
export type PostMediaRetentionStore = Required<
  Pick<PostStore, 'listExpiredMedia' | 'claimExpiredMedia' | 'listUnpurgedMedia' | 'markMediaPurged'>
> & Pick<PostStore, ReleasedPostMediaMethods>;

const releasedMediaStore = (store: PostMediaRetentionStore) => {
  const { listReleasedMedia, claimReleasedMedia, listUnpurgedReleasedMedia, markReleasedMediaPurged } = store;
  return listReleasedMedia && claimReleasedMedia && listUnpurgedReleasedMedia && markReleasedMediaPurged
    ? { listReleasedMedia, claimReleasedMedia, listUnpurgedReleasedMedia, markReleasedMediaPurged }
    : undefined;
};

export type PostMediaRetentionSweeper = {
  start: () => void;
  stop: () => void;
  drain: () => Promise<void>;
  runOnce: () => Promise<void>;
};

/**
 * Periodically deletes the files of posts past their media retention, and the
 * files of deleted posts (released by PostStore.remove) a day after release
 * once no other post of the owner names them. Each post or released file is
 * claimed (marked) first, so a new post can no longer use its files, then its
 * files are deleted and the deletion is recorded. The mark is never undone: a
 * deletion that failed part way (or reported a failure after the storage
 * already deleted the file) leaves it marked, and later runs retry the
 * deletion until it is recorded. Independent of the publish scheduler and
 * never part of readiness; a failed run is logged by code and never throws.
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
      let retriedPosts = 0;
      let freedFiles = 0;
      let retriedFiles = 0;
      let failures = 0;
      // After a failed deletion this run claims nothing new, posts or
      // released files: storage is likely unavailable, and the failed item is
      // already owed to the next run.
      let deletionFailed = false;
      // Posts made from one upload share files; delete each file once per run.
      const deletedKeys = new Set<string>();
      // Deletes every file of a marked post or claimed released file, then
      // records it. On failure it stays claimed and unrecorded, so a later
      // run retries it.
      const purge = async (storageKeys: string[], markPurged: () => Promise<void>) => {
        try {
          for (const storageKey of storageKeys) {
            if (deletedKeys.has(storageKey)) continue;
            await deleteObject(storageKey);
            deletedKeys.add(storageKey);
          }
          await markPurged();
          return true;
        } catch {
          failures += 1;
          return false;
        }
      };
      try {
        const runStartedAt = now().toISOString();
        const finishedBefore = postMediaCutoff(now()).toISOString();

        // 1. Deletions owed by earlier runs. Posts marked during this run are
        // left for the next one.
        let after: UnpurgedPostMediaCursor | undefined;
        for (let batch = 0; batch < batches && !stopped; batch += 1) {
          const owed = await store.listUnpurgedMedia({ claimedBefore: runStartedAt, limit, after });
          for (const post of owed) {
            if (stopped) break;
            if (await purge(post.storageKeys, () => store.markMediaPurged({ postId: post.postId }))) retriedPosts += 1;
            after = { deletedAt: post.deletedAt, postId: post.postId };
          }
          if (owed.length < limit) break;
        }

        // 2. Newly expired posts.
        for (let batch = 0; batch < batches && !stopped && !deletionFailed; batch += 1) {
          const candidates = await store.listExpiredMedia({ finishedBefore, limit });
          let claimedInBatch = 0;
          for (const candidate of candidates) {
            if (stopped || deletionFailed) break;
            let claimed = false;
            try {
              claimed = await store.claimExpiredMedia({
                postId: candidate.postId, userId: candidate.userId, finishedBefore, deletedAt: now().toISOString()
              });
            } catch {
              failures += 1;
              continue;
            }
            if (!claimed) continue;
            claimedInBatch += 1;
            if (await purge(candidate.storageKeys, () => store.markMediaPurged({ postId: candidate.postId }))) {
              freedPosts += 1;
            } else {
              deletionFailed = true;
            }
          }
          // A short batch means nothing older is left; a batch that claimed
          // nothing (lost races) would only be read again.
          if (candidates.length < limit || claimedInBatch === 0) break;
        }

        // 3. and 4. The same for files of deleted posts (PostStore.remove).
        const released = releasedMediaStore(store);
        if (released) {
          const releasedBefore = releasedPostMediaCutoff(now()).toISOString();
          let afterFile: UnpurgedReleasedPostMediaCursor | undefined;
          for (let batch = 0; batch < batches && !stopped; batch += 1) {
            const owed = await released.listUnpurgedReleasedMedia({ claimedBefore: runStartedAt, limit, after: afterFile });
            for (const file of owed) {
              if (stopped) break;
              if (await purge([file.storageKey], () => released.markReleasedMediaPurged({ id: file.id }))) retriedFiles += 1;
              afterFile = { claimedAt: file.claimedAt, id: file.id };
            }
            if (owed.length < limit) break;
          }

          for (let batch = 0; batch < batches && !stopped && !deletionFailed; batch += 1) {
            const candidates = await released.listReleasedMedia({ releasedBefore, limit });
            let settledInBatch = 0;
            for (const file of candidates) {
              if (stopped || deletionFailed) break;
              let claim: ReleasedPostMediaClaim;
              try {
                claim = await released.claimReleasedMedia({
                  id: file.id, userId: file.userId, releasedBefore, claimedAt: now().toISOString()
                });
              } catch {
                failures += 1;
                continue;
              }
              if (claim === 'SKIPPED') continue;
              // Claimed or kept: either way the file is no longer listed.
              settledInBatch += 1;
              if (claim === 'KEPT') continue;
              if (await purge([file.storageKey], () => released.markReleasedMediaPurged({ id: file.id }))) {
                freedFiles += 1;
              } else {
                deletionFailed = true;
              }
            }
            if (candidates.length < limit || settledInBatch === 0) break;
          }
        }
      } catch {
        failures += 1;
      }
      // Counts only: never log owners, posts or file names.
      if (freedPosts > 0 || retriedPosts > 0) {
        console.log('Post media expired', { posts: freedPosts, retried: retriedPosts });
      }
      if (freedFiles > 0 || retriedFiles > 0) {
        console.log('Released post media deleted', { files: freedFiles, retried: retriedFiles });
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
