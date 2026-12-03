import type { SupportChatStore } from './supportChat.js';
import type { SupportImageFiles } from './supportImageFiles.js';

// Owner decision 2026-12-03: a member's support picture is kept 30 days, then
// its file is deleted. The message stays and shows that the picture expired.
// Account deletion removes pictures at once (owner prefix and User cascade).
export const supportImageRetentionDays = 30;
const dayMs = 24 * 60 * 60 * 1000;
const sweepBatchSize = 100;
const maxBatchesPerRun = 5;
const firstSweepDelayMs = 11 * 60 * 1000;
const sweepIntervalMs = 60 * 60 * 1000;

export type SupportImageRetentionSweeper = {
  start: () => void;
  stop: () => void;
  drain: () => Promise<void>;
  runOnce: () => Promise<void>;
};

/**
 * Hourly, deletes the files of support pictures sent more than
 * supportImageRetentionDays ago and marks each one expired. Deleting a file is
 * idempotent, so a crash between the delete and the mark only repeats the
 * delete next run; two API instances at once do the same. The first failed
 * delete ends the run (storage is likely down) and the picture stays owed.
 * Never part of readiness; a failed run is logged and never throws.
 */
export const createSupportImageRetentionSweeper = ({
  store, files, now = () => new Date(), batchSize = sweepBatchSize, firstRunDelayMs = firstSweepDelayMs, intervalMs = sweepIntervalMs
}: {
  store: Pick<SupportChatStore, 'listImagesToPurge' | 'markImagePurged'>;
  files: Pick<SupportImageFiles, 'remove'>;
  now?: () => Date; batchSize?: number; firstRunDelayMs?: number; intervalMs?: number;
}): SupportImageRetentionSweeper => {
  let firstRun: ReturnType<typeof setTimeout> | undefined;
  let interval: ReturnType<typeof setInterval> | undefined;
  let activeRun: Promise<void> | undefined;
  const limit = Math.max(1, Math.floor(batchSize));

  const runOnce = (): Promise<void> => {
    if (activeRun) return activeRun;
    activeRun = (async () => {
      let deleted = 0;
      try {
        const before = new Date(now().getTime() - supportImageRetentionDays * dayMs);
        for (let batch = 0; batch < maxBatchesPerRun; batch += 1) {
          const due = await store.listImagesToPurge({ before, limit });
          for (const image of due) {
            await files.remove(image.storageKey);
            await store.markImagePurged({ id: image.id });
            deleted += 1;
          }
          if (due.length < limit) break;
        }
      } catch (error) {
        console.warn('Support image retention run stopped', error instanceof Error ? error.name : 'unknown');
      }
      if (deleted > 0) console.info('Support image retention deleted expired pictures', { deleted });
    })().finally(() => { activeRun = undefined; });
    return activeRun;
  };
  const stop = () => {
    if (firstRun) { clearTimeout(firstRun); firstRun = undefined; }
    if (interval) { clearInterval(interval); interval = undefined; }
  };
  return {
    start: () => {
      if (interval) return;
      // Unreferenced, so these timers never keep the process alive on their own.
      firstRun = setTimeout(() => { firstRun = undefined; void runOnce(); }, firstRunDelayMs);
      firstRun.unref();
      interval = setInterval(() => { void runOnce(); }, intervalMs);
      interval.unref();
    },
    stop,
    drain: async () => { stop(); await activeRun; },
    runOnce
  };
};
