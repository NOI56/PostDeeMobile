import { Prisma } from '@prisma/client';
import { beforeEach, describe, expect, it, vi } from 'vitest';

const monitoring = vi.hoisted(() => ({ reportMonitoringError: vi.fn() }));
vi.mock('../../monitoring/sentryMonitoring.js', () => monitoring);

import { createManagedUploadService, type ManagedMultipartStorage } from './managedUploadService.js';
import {
  createPrismaUnusedUploadRelease,
  unusedUploadReleaseCutoff,
  unusedUploadReleaseDays,
  unusedUploadReleaseJobName,
  type UnusedUploadReleaseClient
} from './unusedUploadRelease.js';
import { createInMemoryUploadSessionStore, type UploadSessionStore } from './uploadSessionStore.js';

const sweepAt = new Date('2026-12-03T10:00:00.000Z');

const storage: ManagedMultipartStorage = {
  createUpload: vi.fn(),
  createPartUpload: vi.fn(),
  completeUpload: vi.fn(async () => undefined),
  abortUpload: vi.fn(async () => undefined),
  getCompletedObjectSize: vi.fn(async () => undefined),
  listUploadsForOwner: vi.fn(async () => [])
};

const serviceWith = (store: UploadSessionStore) => createManagedUploadService({
  storage, store, partSizeBytes: 8, sessionExpiresSeconds: 3600, now: () => sweepAt
});

describe('releasing completed uploads no post uses', () => {
  beforeEach(() => { monitoring.reportMonitoringError.mockReset(); });

  it('waits a week after the upload completed', () => {
    expect(unusedUploadReleaseDays).toBe(7);
    expect(unusedUploadReleaseCutoff(sweepAt).toISOString()).toBe('2026-11-26T10:00:00.000Z');
  });

  it('runs with the expired-session sweep and reports the released count', async () => {
    const releaseUnusedCompleted = vi.fn(async () => ({ checked: 4, released: 3 }));
    const log = vi.spyOn(console, 'log').mockImplementation(() => undefined);
    const store = { ...createInMemoryUploadSessionStore(), releaseUnusedCompleted };

    await expect(serviceWith(store).sweepExpiredSessions()).resolves.toEqual({ retired: 0, failed: 0, released: 3 });

    expect(releaseUnusedCompleted).toHaveBeenCalledWith({ completedBefore: '2026-11-26T10:00:00.000Z' });
    // A count only: never a key or an owner.
    expect(log).toHaveBeenCalledWith('Unused uploads released for deletion', { count: 3 });
    log.mockRestore();
  });

  it('counts a failed release and reports it under the upload sweep operation', async () => {
    const failure = new Error('database unavailable');
    const store = { ...createInMemoryUploadSessionStore(), releaseUnusedCompleted: vi.fn(async () => { throw failure; }) };

    await expect(serviceWith(store).sweepExpiredSessions()).resolves.toEqual({ retired: 0, failed: 1, released: 0 });
    expect(monitoring.reportMonitoringError).toHaveBeenCalledWith(failure, { operation: 'scheduler.uploadSweep' });
  });

  it('leaves stores without the release unchanged', async () => {
    await expect(serviceWith(createInMemoryUploadSessionStore()).sweepExpiredSessions())
      .resolves.toEqual({ retired: 0, failed: 0 });
  });
});

// The statements themselves run against PostgreSQL in
// unusedUploadRelease.database.test.ts; this checks the batch and cursor flow.
describe('unused upload release batches', () => {
  type Session = { id: string; completedAt: Date };
  const session = (id: string, minute: number): Session =>
    ({ id, completedAt: new Date(Date.parse('2026-11-01T00:00:00.000Z') + minute * 60_000) });

  const createClient = (sessions: Session[], { failInsert = false, releasedPerBatch = 1 } = {}) => {
    let cursor: string | null = null;
    const statements: string[] = [];
    const $queryRaw = vi.fn(async <T>(query: Prisma.Sql): Promise<T> => {
      const text = query.sql;
      statements.push(text.trim().split(/\s+/).slice(0, 2).join(' '));
      if (text.includes('SELECT "cursor"')) {
        expect(query.values).toEqual([unusedUploadReleaseJobName]);
        return (cursor === null ? [] : [{ cursor }]) as T;
      }
      if (text.includes('FROM "ManagedUploadSession" s') && !text.includes('INSERT')) {
        const limit = query.values.at(-1) as number;
        const after = cursor ? sessions.findIndex((candidate) => `${candidate.completedAt.toISOString()}|${candidate.id}` === cursor) : -1;
        return sessions.slice(after + 1, after + 1 + limit) as T;
      }
      if (text.includes('INSERT INTO "ReleasedPostMedia"')) {
        if (failInsert) throw new Error('insert failed');
        return Array.from({ length: releasedPerBatch }, (_, index) => ({ id: `released-${index}` })) as T;
      }
      if (text.includes('INSERT INTO "BackgroundJobCursor"')) {
        const [, next, previous] = query.values as [string, string, string | null];
        if (cursor === previous) cursor = next;
        return [] as T;
      }
      throw new Error(`unexpected statement ${text}`);
    });
    const client = { $queryRaw } as unknown as UnusedUploadReleaseClient;
    return { client, queryRaw: $queryRaw, statements, readCursor: () => cursor };
  };

  it('walks completed sessions in order after a stored cursor and stops at a short batch', async () => {
    const sessions = ['a', 'b', 'c', 'd', 'e'].map((id, index) => session(id, index));
    const { client, queryRaw, readCursor } = createClient(sessions);
    const release = createPrismaUnusedUploadRelease(client);

    await expect(release({ completedBefore: sweepAt.toISOString(), limit: 2 }))
      .resolves.toEqual({ checked: 5, released: 3 });
    expect(readCursor()).toBe(`${sessions[4]!.completedAt.toISOString()}|e`);

    // Nothing new: one read of the cursor and one empty batch.
    queryRaw.mockClear();
    await expect(release({ completedBefore: sweepAt.toISOString(), limit: 2 }))
      .resolves.toEqual({ checked: 0, released: 0 });
    expect(queryRaw).toHaveBeenCalledTimes(2);
  });

  it('takes at most maxBatches batches per run and resumes after them next run', async () => {
    const sessions = ['a', 'b', 'c', 'd', 'e', 'f', 'g'].map((id, index) => session(id, index));
    const { client, readCursor } = createClient(sessions);
    const release = createPrismaUnusedUploadRelease(client);

    await expect(release({ completedBefore: sweepAt.toISOString(), limit: 2, maxBatches: 2 }))
      .resolves.toEqual({ checked: 4, released: 2 });
    expect(readCursor()).toBe(`${sessions[3]!.completedAt.toISOString()}|d`);
    await expect(release({ completedBefore: sweepAt.toISOString(), limit: 2, maxBatches: 2 }))
      .resolves.toEqual({ checked: 3, released: 2 });
    expect(readCursor()).toBe(`${sessions[6]!.completedAt.toISOString()}|g`);
  });

  it('never moves the cursor past a batch whose release failed', async () => {
    const { client, readCursor, statements } = createClient([session('a', 0)], { failInsert: true });

    await expect(createPrismaUnusedUploadRelease(client)({ completedBefore: sweepAt.toISOString() }))
      .rejects.toThrow('insert failed');
    expect(readCursor()).toBeNull();
    expect(statements.some((statement) => statement.includes('BackgroundJobCursor'))).toBe(false);
  });
});
