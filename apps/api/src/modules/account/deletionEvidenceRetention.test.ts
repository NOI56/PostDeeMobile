import { afterEach, describe, expect, it, vi } from 'vitest';

import {
  createDeletionEvidenceSweeper,
  deletionEvidenceCutoff,
  deletionEvidenceRetentionDays
} from './deletionEvidenceRetention.js';

const dayMs = 24 * 60 * 60 * 1000;
const hourMs = 60 * 60 * 1000;
const now = new Date('2029-11-14T03:00:00.000Z');
const cutoff = new Date(now.getTime() - 1_092 * dayMs).toISOString();

const createFixture = (overrides: Partial<Parameters<typeof createDeletionEvidenceSweeper>[0]> = {}) => {
  const pruneDeletedOwners = vi.fn(async (_input: { deletedBefore: string; limit: number }) => 0);
  const pruneCompletedAdminDeletions = vi.fn(async (_input: { completedBefore: string; limit: number }) => 0);
  const sweeper = createDeletionEvidenceSweeper({
    pruneDeletedOwners, pruneCompletedAdminDeletions, now: () => now, ...overrides
  });
  return { sweeper, pruneDeletedOwners, pruneCompletedAdminDeletions };
};

const silenceLogs = () => ({
  log: vi.spyOn(console, 'log').mockImplementation(() => undefined),
  error: vi.spyOn(console, 'error').mockImplementation(() => undefined)
});

afterEach(() => {
  vi.useRealTimers();
  vi.restoreAllMocks();
});

describe('deletion evidence retention', () => {
  it('keeps evidence 1,092 days and prunes only what is strictly older', () => {
    expect(deletionEvidenceRetentionDays).toBe(1_092);
    expect(deletionEvidenceCutoff(now).toISOString()).toBe(cutoff);
  });

  it('removes evidence within three calendar years even when a sweep runs a day late', () => {
    for (const deletedAt of ['2026-03-01T00:00:00.000Z', '2027-02-28T12:00:00.000Z', '2028-02-29T00:00:00.000Z']) {
      const deleted = new Date(deletedAt);
      const threeYearsLater = new Date(deleted);
      threeYearsLater.setUTCFullYear(deleted.getUTCFullYear() + 3);
      const lateSweep = new Date(deleted.getTime() + (deletionEvidenceRetentionDays + 1) * dayMs);

      expect(deletionEvidenceCutoff(lateSweep).getTime()).toBeGreaterThan(deleted.getTime());
      expect(lateSweep.getTime()).toBeLessThan(threeYearsLater.getTime());
    }
  });
});

describe('deletion evidence sweeper', () => {
  it('passes one cutoff to both stores and logs counts only when something was removed', async () => {
    const logs = silenceLogs();
    const { sweeper, pruneDeletedOwners, pruneCompletedAdminDeletions } = createFixture();

    await sweeper.runOnce();
    expect(logs.log).not.toHaveBeenCalled();

    pruneDeletedOwners.mockResolvedValueOnce(3);
    pruneCompletedAdminDeletions.mockResolvedValueOnce(1);
    await sweeper.runOnce();

    expect(pruneDeletedOwners).toHaveBeenLastCalledWith({ deletedBefore: cutoff, limit: 500 });
    expect(pruneCompletedAdminDeletions).toHaveBeenLastCalledWith({ completedBefore: cutoff, limit: 500 });
    expect(logs.log).toHaveBeenCalledExactlyOnceWith('Deletion evidence pruned', { owners: 3, adminRecords: 1 });
    expect(logs.error).not.toHaveBeenCalled();
  });

  it('keeps deleting in batches until a batch comes back short', async () => {
    const logs = silenceLogs();
    const { sweeper, pruneDeletedOwners, pruneCompletedAdminDeletions } = createFixture({ batchSize: 2 });
    pruneDeletedOwners.mockResolvedValueOnce(2).mockResolvedValueOnce(2).mockResolvedValueOnce(1);
    pruneCompletedAdminDeletions.mockResolvedValueOnce(2).mockResolvedValueOnce(0);

    await sweeper.runOnce();

    expect(pruneDeletedOwners).toHaveBeenCalledTimes(3);
    expect(pruneDeletedOwners.mock.calls.every(([input]) => input.limit === 2)).toBe(true);
    expect(pruneCompletedAdminDeletions).toHaveBeenCalledTimes(2);
    expect(logs.log).toHaveBeenCalledExactlyOnceWith('Deletion evidence pruned', { owners: 5, adminRecords: 2 });
  });

  it('logs a failure by code only, never throws, and still prunes the other store', async () => {
    const logs = silenceLogs();
    const { sweeper, pruneDeletedOwners, pruneCompletedAdminDeletions } = createFixture({ batchSize: 2 });
    pruneDeletedOwners.mockResolvedValueOnce(2).mockRejectedValueOnce(new Error('private database connection details'));
    pruneCompletedAdminDeletions.mockResolvedValueOnce(1);

    await expect(sweeper.runOnce()).resolves.toBeUndefined();

    expect(pruneCompletedAdminDeletions).toHaveBeenCalledOnce();
    expect(logs.log).toHaveBeenCalledExactlyOnceWith('Deletion evidence pruned', { owners: 2, adminRecords: 1 });
    expect(logs.error).toHaveBeenCalledExactlyOnceWith('Deletion evidence prune failed', {
      code: 'DELETION_EVIDENCE_PRUNE_FAILED'
    });
    expect(JSON.stringify([...logs.log.mock.calls, ...logs.error.mock.calls])).not.toContain('private');
  });

  it('reports a broken clock as a failed run instead of throwing', async () => {
    const logs = silenceLogs();
    const { sweeper, pruneDeletedOwners } = createFixture({ now: () => new Date(Number.NaN) });

    await expect(sweeper.runOnce()).resolves.toBeUndefined();

    expect(pruneDeletedOwners).not.toHaveBeenCalled();
    expect(logs.error).toHaveBeenCalledExactlyOnceWith('Deletion evidence prune failed', {
      code: 'DELETION_EVIDENCE_PRUNE_FAILED'
    });
  });

  it('does not stack overlapping runs', async () => {
    silenceLogs();
    let finish!: (count: number) => void;
    const { sweeper, pruneDeletedOwners } = createFixture();
    pruneDeletedOwners.mockImplementationOnce(() => new Promise<number>((resolve) => { finish = resolve; }));

    const first = sweeper.runOnce();
    const second = sweeper.runOnce();
    expect(second).toBe(first);
    await vi.waitFor(() => { expect(pruneDeletedOwners).toHaveBeenCalledOnce(); });
    finish(0);
    await first;

    await sweeper.runOnce();
    expect(pruneDeletedOwners).toHaveBeenCalledTimes(2);
  });

  it('does not start on construction, then runs shortly after start and every 12 hours until stopped', async () => {
    silenceLogs();
    vi.useFakeTimers();
    const { sweeper, pruneDeletedOwners } = createFixture();

    await vi.advanceTimersByTimeAsync(48 * hourMs);
    expect(pruneDeletedOwners).not.toHaveBeenCalled();
    expect(vi.getTimerCount()).toBe(0);

    sweeper.start();
    sweeper.start();
    expect(vi.getTimerCount()).toBe(2);
    await vi.advanceTimersByTimeAsync(59_999);
    expect(pruneDeletedOwners).not.toHaveBeenCalled();
    await vi.advanceTimersByTimeAsync(1);
    expect(pruneDeletedOwners).toHaveBeenCalledOnce();
    await vi.advanceTimersByTimeAsync(12 * hourMs - 60_000);
    expect(pruneDeletedOwners).toHaveBeenCalledTimes(2);
    await vi.advanceTimersByTimeAsync(12 * hourMs);
    expect(pruneDeletedOwners).toHaveBeenCalledTimes(3);

    sweeper.stop();
    expect(vi.getTimerCount()).toBe(0);
    await vi.advanceTimersByTimeAsync(48 * hourMs);
    expect(pruneDeletedOwners).toHaveBeenCalledTimes(3);
  });

  it('drains the active run without starting another batch or store', async () => {
    silenceLogs();
    let finish!: (count: number) => void;
    const { sweeper, pruneDeletedOwners, pruneCompletedAdminDeletions } = createFixture({ batchSize: 1 });
    pruneDeletedOwners.mockImplementationOnce(() => new Promise<number>((resolve) => { finish = resolve; }));

    const run = sweeper.runOnce();
    await vi.waitFor(() => { expect(pruneDeletedOwners).toHaveBeenCalledOnce(); });
    let drained = false;
    const drain = sweeper.drain().then(() => { drained = true; });
    await Promise.resolve();
    expect(drained).toBe(false);
    finish(1);
    await drain;
    await run;

    expect(pruneDeletedOwners).toHaveBeenCalledOnce();
    expect(pruneCompletedAdminDeletions).not.toHaveBeenCalled();
  });
});
