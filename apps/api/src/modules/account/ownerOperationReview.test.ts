import { describe, expect, it, vi } from 'vitest';

import {
  createStaleOwnerOperationReader,
  listStaleOwnerOperations,
  releaseStaleOwnerOperations,
  staleOwnerOperationMinutes,
  type OwnerOperationAdminDelegate
} from './ownerOperationReview.js';
import type { UploadOwnerStatus } from '../uploads/uploadSessionStore.js';

const now = new Date('2026-12-03T12:00:00.000Z');
const minutesAgo = (minutes: number) => new Date(now.getTime() - minutes * 60_000);

// Applies the same where/orderBy the Prisma delegate would.
const createOwnerOperationRows = (
  rows: { id: string; ownerId: string; startedAt: Date }[],
  statuses: Record<string, UploadOwnerStatus> = {}
) => {
  const matches = (row: { ownerId: string; startedAt: Date }, where: { ownerId?: string; startedAt: { lt: Date } }) =>
    (where.ownerId === undefined || row.ownerId === where.ownerId) && row.startedAt < where.startedAt.lt;
  const delegate = {
    findMany: vi.fn<OwnerOperationAdminDelegate['findMany']>(async ({ where }) => rows
      .filter((row) => matches(row, where))
      .sort((left, right) => left.startedAt.getTime() - right.startedAt.getTime())
      .map((row) => ({ ownerId: row.ownerId, startedAt: row.startedAt, owner: { status: statuses[row.ownerId] ?? 'ACTIVE' } }))),
    deleteMany: vi.fn<OwnerOperationAdminDelegate['deleteMany']>(async ({ where }) => {
      const removed = rows.filter((row) => matches(row, where));
      for (const row of removed) rows.splice(rows.indexOf(row), 1);
      return { count: removed.length };
    })
  };
  return { rows, delegate };
};

describe('stale owner operation review', () => {
  it('uses a two-hour threshold, longer than any bounded publish or upload lifetime', () => {
    expect(staleOwnerOperationMinutes).toBe(120);
  });

  it('reads only one owner\'s rows that started before the threshold', async () => {
    const { delegate } = createOwnerOperationRows([
      { id: 'fresh', ownerId: 'owner-a', startedAt: minutesAgo(119) },
      { id: 'old', ownerId: 'owner-a', startedAt: minutesAgo(121) },
      { id: 'older', ownerId: 'owner-a', startedAt: minutesAgo(3000) },
      { id: 'other', ownerId: 'owner-b', startedAt: minutesAgo(5000) }
    ], { 'owner-a': 'DELETING' });
    const read = createStaleOwnerOperationReader({ delegate, now: () => now });

    await expect(read('owner-a')).resolves.toEqual({ count: 2, oldestStartedAt: minutesAgo(3000), ownerStatus: 'DELETING' });
    expect(delegate.findMany).toHaveBeenCalledWith(expect.objectContaining({
      where: { ownerId: 'owner-a', startedAt: { lt: minutesAgo(120) } }, orderBy: { startedAt: 'asc' }
    }));
  });

  it('reports nothing while every row is younger than the threshold', async () => {
    const { delegate } = createOwnerOperationRows([{ id: 'running', ownerId: 'owner-a', startedAt: minutesAgo(90) }]);
    await expect(createStaleOwnerOperationReader({ delegate, now: () => now })('owner-a')).resolves.toBeUndefined();
  });

  it('lists every owner with old rows, oldest first, with the account state', async () => {
    const { delegate } = createOwnerOperationRows([
      { id: 'a1', ownerId: 'owner-a', startedAt: minutesAgo(200) },
      { id: 'b1', ownerId: 'owner-b', startedAt: minutesAgo(900) },
      { id: 'a2', ownerId: 'owner-a', startedAt: minutesAgo(400) },
      { id: 'c1', ownerId: 'owner-c', startedAt: minutesAgo(10) }
    ], { 'owner-b': 'DELETING' });

    await expect(listStaleOwnerOperations(delegate, { now, olderThanMinutes: 120 })).resolves.toEqual([
      { ownerId: 'owner-b', count: 1, oldestStartedAt: minutesAgo(900), ownerStatus: 'DELETING' },
      { ownerId: 'owner-a', count: 2, oldestStartedAt: minutesAgo(400), ownerStatus: 'ACTIVE' }
    ]);
    await expect(listStaleOwnerOperations(delegate, { now, olderThanMinutes: 300 })).resolves.toEqual([
      expect.objectContaining({ ownerId: 'owner-b', count: 1 }),
      expect.objectContaining({ ownerId: 'owner-a', count: 1 })
    ]);
  });

  it('releases only the named owner\'s rows older than the given minutes', async () => {
    const { rows, delegate } = createOwnerOperationRows([
      { id: 'a-old', ownerId: 'owner-a', startedAt: minutesAgo(500) },
      { id: 'a-mid', ownerId: 'owner-a', startedAt: minutesAgo(200) },
      { id: 'a-running', ownerId: 'owner-a', startedAt: minutesAgo(5) },
      { id: 'b-old', ownerId: 'owner-b', startedAt: minutesAgo(500) }
    ]);

    await expect(releaseStaleOwnerOperations(delegate, { ownerId: 'owner-a', now, olderThanMinutes: 300 })).resolves.toBe(1);
    expect(rows.map(({ id }) => id)).toEqual(['a-mid', 'a-running', 'b-old']);
    await expect(releaseStaleOwnerOperations(delegate, { ownerId: 'owner-a', now, olderThanMinutes: 120 })).resolves.toBe(1);
    expect(rows.map(({ id }) => id)).toEqual(['a-running', 'b-old']);
    expect(delegate.deleteMany).toHaveBeenLastCalledWith({ where: { ownerId: 'owner-a', startedAt: { lt: minutesAgo(120) } } });
  });

  it.each([
    { ownerId: '', olderThanMinutes: 120 },
    { ownerId: 'owner-a', olderThanMinutes: 119 },
    { ownerId: 'owner-a', olderThanMinutes: 150.5 }
  ])('never releases without an owner or below the threshold: $ownerId / $olderThanMinutes', async (input) => {
    const { rows, delegate } = createOwnerOperationRows([{ id: 'a', ownerId: 'owner-a', startedAt: minutesAgo(500) }]);
    await expect(releaseStaleOwnerOperations(delegate, { ...input, now })).rejects.toThrow();
    expect(delegate.deleteMany).not.toHaveBeenCalled();
    expect(rows).toHaveLength(1);
  });
});
