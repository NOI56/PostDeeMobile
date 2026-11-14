// Account-deletion evidence is the DELETED owner marker (ManagedUploadOwner)
// and each completed operator deletion record (AdminAccountDeletion). The
// Privacy Policy (section 8) promises it is kept no longer than three years
// after the deletion. The shortest three calendar years are 1,095 days (three
// years without a 29 February); 1,092 days leaves three days for a late sweep,
// so with a sweep at least every 24 hours nothing survives three calendar
// years, leap year or not. Fixed in code on purpose: changing it changes a
// published promise, not an operational setting.
export const deletionEvidenceRetentionDays = 1_092;
export const deletionEvidencePruneBatchSize = 500;
export const deletionEvidenceFirstSweepDelayMs = 60_000;
export const deletionEvidenceSweepIntervalMs = 12 * 60 * 60 * 1000;

const dayMs = 24 * 60 * 60 * 1000;

// Evidence strictly older than the cutoff is pruned; a record exactly at the
// cutoff is kept until the next sweep.
export const deletionEvidenceCutoff = (now: Date) =>
  new Date(now.getTime() - deletionEvidenceRetentionDays * dayMs);

export type DeletionEvidenceSweeper = {
  start: () => void;
  stop: () => void;
  drain: () => Promise<void>;
  runOnce: () => Promise<void>;
};

/**
 * Periodically prunes deletion evidence past its retention. It is independent
 * of the publish scheduler, is never part of readiness, and a failed run is
 * logged by code and retried on the next interval; it never throws.
 */
export const createDeletionEvidenceSweeper = ({
  pruneDeletedOwners,
  pruneCompletedAdminDeletions,
  now = () => new Date(),
  batchSize = deletionEvidencePruneBatchSize,
  firstRunDelayMs = deletionEvidenceFirstSweepDelayMs,
  intervalMs = deletionEvidenceSweepIntervalMs
}: {
  // Each call deletes at most `limit` rows in one statement and returns the
  // count, so a large backlog never holds one long transaction.
  pruneDeletedOwners: (input: { deletedBefore: string; limit: number }) => Promise<number>;
  pruneCompletedAdminDeletions?: (input: { completedBefore: string; limit: number }) => Promise<number>;
  now?: () => Date;
  batchSize?: number;
  firstRunDelayMs?: number;
  intervalMs?: number;
}): DeletionEvidenceSweeper => {
  let firstRun: ReturnType<typeof setTimeout> | undefined;
  let interval: ReturnType<typeof setInterval> | undefined;
  let activeRun: Promise<void> | undefined;
  let stopped = false;
  const limit = Math.max(1, Math.floor(batchSize));

  const pruneAll = async (pruneBatch: (batchLimit: number) => Promise<number>, record: (count: number) => void) => {
    for (;;) {
      const count = await pruneBatch(limit);
      record(count);
      // A short batch means nothing older is left. After stop, the rest waits
      // for the next start so shutdown is not held by a backlog.
      if (count < limit || stopped) return;
    }
  };

  const runOnce = (): Promise<void> => {
    if (activeRun) return activeRun;
    activeRun = (async () => {
      const removed = { owners: 0, adminRecords: 0 };
      let failed = false;
      try {
        const before = deletionEvidenceCutoff(now()).toISOString();
        const tasks: Array<[keyof typeof removed, ((batchLimit: number) => Promise<number>) | undefined]> = [
          ['owners', (batchLimit) => pruneDeletedOwners({ deletedBefore: before, limit: batchLimit })],
          ['adminRecords', pruneCompletedAdminDeletions &&
            ((batchLimit) => pruneCompletedAdminDeletions({ completedBefore: before, limit: batchLimit }))]
        ];
        for (const [kind, pruneBatch] of tasks) {
          if (!pruneBatch || stopped) continue;
          try {
            await pruneAll(pruneBatch, (count) => { removed[kind] += count; });
          } catch {
            failed = true;
          }
        }
      } catch {
        failed = true;
      }
      // Counts only: never log account ids or database details.
      if (removed.owners > 0 || removed.adminRecords > 0) {
        console.log('Deletion evidence pruned', removed);
      }
      if (failed) {
        console.error('Deletion evidence prune failed', { code: 'DELETION_EVIDENCE_PRUNE_FAILED' });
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
