import { describe, expect, it, vi } from 'vitest';

import { createPaidAccessEndReader } from './paidAccessEnd.js';
import {
  createPrismaPostProxyGroupCleanupState,
  postProxyGroupCleanupCursorName
} from './postProxyGroupCleanupState.js';

describe('PostProxy group cleanup state (Prisma)', () => {
  it('stores the cursor under one job row and records warnings and removals', async () => {
    const prisma = {
      backgroundJobCursor: {
        findUnique: vi.fn().mockResolvedValueOnce(null).mockResolvedValueOnce({ cursor: 'owner-b' }),
        upsert: vi.fn().mockResolvedValue({})
      },
      socialGroupCleanupEvent: { create: vi.fn().mockResolvedValue({}) }
    };
    const state = createPrismaPostProxyGroupCleanupState(prisma);
    await expect(state.readCursor()).resolves.toBeUndefined();
    await expect(state.readCursor()).resolves.toBe('owner-b');
    expect(prisma.backgroundJobCursor.findUnique).toHaveBeenCalledWith({
      where: { name: postProxyGroupCleanupCursorName }, select: { cursor: true }
    });
    await state.writeCursor('owner-c');
    await state.writeCursor(undefined);
    expect(prisma.backgroundJobCursor.upsert).toHaveBeenLastCalledWith({
      where: { name: 'postproxy-group-cleanup' },
      create: { name: 'postproxy-group-cleanup', cursor: null },
      update: { cursor: null }
    });

    await state.recordEvent({
      userId: 'owner-a', setNumber: 2, action: 'WARNED', reason: 'SET_LOCKED',
      deleteAfter: '2026-11-27T10:00:00.000Z', createdAt: '2026-11-24T10:00:00.000Z'
    });
    expect(prisma.socialGroupCleanupEvent.create).toHaveBeenCalledWith({ data: {
      userId: 'owner-a', setNumber: 2, action: 'WARNED', reason: 'SET_LOCKED',
      deleteAfter: new Date('2026-11-27T10:00:00.000Z'), createdAt: new Date('2026-11-24T10:00:00.000Z')
    } });
  });
});

describe('paid access end reader', () => {
  const at = (value: string) => new Date(value);

  it('takes the latest of a paid subscription\'s period end and last change, and of a trial', async () => {
    const findUnique = vi.fn();
    const trials = { find: vi.fn().mockResolvedValue(null) };
    const read = createPaidAccessEndReader({ subscriptions: { findUnique }, trials });

    // A card hold: PAST_DUE changed on the 20th, the period runs to the 25th.
    findUnique.mockResolvedValueOnce({ plan: 'PRO', currentPeriodEnd: at('2026-11-25T00:00:00Z'), updatedAt: at('2026-11-20T00:00:00Z') });
    await expect(read('member')).resolves.toBe('2026-11-25T00:00:00.000Z');
    // A late renewal webhook: still ACTIVE, the period already over.
    findUnique.mockResolvedValueOnce({ plan: 'STARTER', currentPeriodEnd: at('2026-11-10T00:00:00Z'), updatedAt: at('2026-10-10T00:00:00Z') });
    await expect(read('member')).resolves.toBe('2026-11-10T00:00:00.000Z');
    // Never paid.
    findUnique.mockResolvedValueOnce({ plan: 'BASIC', currentPeriodEnd: null, updatedAt: at('2026-11-01T00:00:00Z') });
    await expect(read('member')).resolves.toBeUndefined();
    findUnique.mockResolvedValueOnce(null);
    await expect(read('member')).resolves.toBeUndefined();

    // A trial that was revoked after it ended counts its revocation.
    findUnique.mockResolvedValueOnce(null);
    trials.find.mockResolvedValueOnce({
      userId: 'member', plan: 'PRO', startsAt: '2026-11-01T00:00:00.000Z', expiresAt: '2026-11-08T00:00:00.000Z',
      revokedAt: '2026-11-09T00:00:00.000Z', version: 2
    });
    await expect(read('member')).resolves.toBe('2026-11-09T00:00:00.000Z');
    expect(findUnique).toHaveBeenCalledWith({ where: { userId: 'member' }, select: { plan: true, currentPeriodEnd: true, updatedAt: true } });
  });

  it('reads nothing without sources', async () => {
    await expect(createPaidAccessEndReader({})('member')).resolves.toBeUndefined();
  });
});
