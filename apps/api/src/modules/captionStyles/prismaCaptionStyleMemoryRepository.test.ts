import { describe, expect, it, vi } from 'vitest';

import type { CaptionStyleSlotInput } from './captionStyleMemoryStore.js';
import {
  CaptionStyleMemoryConflictError,
  captionStyleMemoryWriteAttempts,
  createPrismaCaptionStyleMemoryRepository,
  type PrismaCaptionStyleMemoryClient
} from './prismaCaptionStyleMemoryRepository.js';

const slot = (overrides: Partial<CaptionStyleSlotInput> = {}): CaptionStyleSlotInput => ({
  accountSet: 1,
  captionLanguage: 'th',
  tone: 'friendly',
  length: 'short',
  emoji: 'none',
  examples: ['ตัวอย่าง'],
  pinnedExamples: ['ตัวอย่าง'],
  ...overrides
});

type Row = { userId: string; rememberEdits: boolean; slots: unknown; createdAt: Date; updatedAt: Date };

const tick = () => new Promise<void>((resolve) => setImmediate(resolve));

/**
 * A small fake of the Prisma delegate with the semantics the repository
 * relies on: userId is unique (P2002 on a second create) and updateMany only
 * matches the exact updatedAt. Each call yields first, so concurrent callers
 * interleave like separate database round trips.
 */
const createFakePrisma = () => {
  const rows = new Map<string, Row>();
  const delegate = {
    findUnique: vi.fn(async ({ where }: { where: { userId: string } }) => {
      await tick();
      const row = rows.get(where.userId);
      return row ? { ...row } : null;
    }),
    create: vi.fn(async ({ data }: { data: { userId: string; rememberEdits: boolean; slots: unknown; updatedAt: Date } }) => {
      await tick();
      if (rows.has(data.userId)) {
        throw Object.assign(new Error('Unique constraint failed'), { code: 'P2002' });
      }
      const row = { ...data, slots: JSON.parse(JSON.stringify(data.slots)), createdAt: data.updatedAt };
      rows.set(data.userId, row);
      return { ...row };
    }),
    updateMany: vi.fn(async ({ where, data }: {
      where: { userId: string; updatedAt: Date };
      data: { rememberEdits?: boolean; slots?: unknown; updatedAt: Date };
    }) => {
      await tick();
      const row = rows.get(where.userId);
      if (!row || row.updatedAt.getTime() !== where.updatedAt.getTime()) {
        return { count: 0 };
      }
      rows.set(where.userId, {
        ...row,
        ...data,
        slots: data.slots === undefined ? row.slots : JSON.parse(JSON.stringify(data.slots))
      } as Row);
      return { count: 1 };
    })
  };

  return { rows, delegate, prisma: { captionStyleMemory: delegate } as unknown as PrismaCaptionStyleMemoryClient };
};

const fixedNow = (iso = '2026-11-22T01:00:00.000Z') => () => new Date(iso);

describe('createPrismaCaptionStyleMemoryRepository', () => {
  it('reads nothing when the account has no row', async () => {
    const { prisma, delegate } = createFakePrisma();
    const repository = createPrismaCaptionStyleMemoryRepository({ prisma });

    expect(await repository.read('user-1')).toBeUndefined();
    expect(delegate.findUnique).toHaveBeenCalledWith({ where: { userId: 'user-1' } });
  });

  it('creates the row on the first slot write with rememberEdits true', async () => {
    const { prisma, delegate } = createFakePrisma();
    const repository = createPrismaCaptionStyleMemoryRepository({ prisma, now: fixedNow() });

    const result = await repository.upsertSlot({ userId: 'user-1', slot: slot() });

    const expectedSlot = { ...slot(), updatedAt: '2026-11-22T01:00:00.000Z' };
    expect(delegate.create).toHaveBeenCalledWith({
      data: {
        userId: 'user-1',
        rememberEdits: true,
        slots: [expectedSlot],
        updatedAt: new Date('2026-11-22T01:00:00.000Z')
      }
    });
    expect(result).toEqual({
      ok: true,
      memory: { rememberEdits: true, slots: [expectedSlot], updatedAt: '2026-11-22T01:00:00.000Z' }
    });
    expect(await repository.read('user-1')).toEqual(result.ok && result.memory);
  });

  it('updates with an optimistic check on the updatedAt it read, always moving it forward', async () => {
    const { prisma, delegate } = createFakePrisma();
    // A frozen clock: the second write must still get a later updatedAt.
    const repository = createPrismaCaptionStyleMemoryRepository({ prisma, now: fixedNow() });
    await repository.upsertSlot({ userId: 'user-1', slot: slot() });

    const result = await repository.upsertSlot({ userId: 'user-1', slot: slot({ captionLanguage: 'en' }) });

    expect(delegate.updateMany).toHaveBeenCalledWith({
      where: { userId: 'user-1', updatedAt: new Date('2026-11-22T01:00:00.000Z') },
      data: {
        rememberEdits: true,
        slots: [
          { ...slot(), updatedAt: '2026-11-22T01:00:00.000Z' },
          { ...slot({ captionLanguage: 'en' }), updatedAt: '2026-11-22T01:00:00.001Z' }
        ],
        updatedAt: new Date('2026-11-22T01:00:00.001Z')
      }
    });
    expect(result.ok && result.memory.updatedAt).toBe('2026-11-22T01:00:00.001Z');
  });

  it('keeps both of two concurrent writes to different slots', async () => {
    const { prisma } = createFakePrisma();
    const repository = createPrismaCaptionStyleMemoryRepository({ prisma, now: fixedNow() });
    await repository.setRememberEdits({ userId: 'user-1', rememberEdits: false });

    await Promise.all([
      repository.upsertSlot({ userId: 'user-1', slot: slot({ captionLanguage: 'th' }) }),
      repository.upsertSlot({ userId: 'user-1', slot: slot({ captionLanguage: 'en' }) }),
      repository.upsertSlot({ userId: 'user-1', slot: slot({ accountSet: 2 }) })
    ]);

    const memory = await repository.read('user-1');
    expect(memory?.rememberEdits).toBe(false);
    expect(memory?.slots.map(({ accountSet, captionLanguage }) => `${accountSet}:${captionLanguage}`).sort())
      .toEqual(['1:en', '1:th', '2:th']);
  });

  it('keeps both writes when two first writes race to create the row', async () => {
    const { prisma, delegate } = createFakePrisma();
    const repository = createPrismaCaptionStyleMemoryRepository({ prisma, now: fixedNow() });

    await Promise.all([
      repository.upsertSlot({ userId: 'user-1', slot: slot({ captionLanguage: 'th' }) }),
      repository.upsertSlot({ userId: 'user-1', slot: slot({ captionLanguage: 'en' }) })
    ]);

    expect(delegate.create).toHaveBeenCalledTimes(2);
    expect((await repository.read('user-1'))?.slots).toHaveLength(2);
  });

  it('lets exactly one of two concurrent imports win', async () => {
    const { prisma } = createFakePrisma();
    const repository = createPrismaCaptionStyleMemoryRepository({ prisma, now: fixedNow() });

    const results = await Promise.all([
      repository.importOnce({ userId: 'user-1', rememberEdits: false, slot: slot({ examples: ['A'], pinnedExamples: [] }) }),
      repository.importOnce({ userId: 'user-1', rememberEdits: true, slot: slot({ examples: ['B'], pinnedExamples: [] }) })
    ]);

    expect(results.map((result) => result.imported)).toEqual([true, false]);
    const stored = await repository.read('user-1');
    expect(stored).toMatchObject({ rememberEdits: false, slots: [{ examples: ['A'] }] });
    expect(results[1].memory).toEqual(stored);
  });

  it('does not write when importing over an existing row', async () => {
    const { prisma, delegate } = createFakePrisma();
    const repository = createPrismaCaptionStyleMemoryRepository({ prisma, now: fixedNow() });
    await repository.setRememberEdits({ userId: 'user-1', rememberEdits: true });
    delegate.create.mockClear();

    const result = await repository.importOnce({ userId: 'user-1', rememberEdits: false, slot: slot() });

    expect(result).toEqual({
      imported: false,
      memory: { rememberEdits: true, slots: [], updatedAt: '2026-11-22T01:00:00.000Z' }
    });
    expect(delegate.create).not.toHaveBeenCalled();
    expect(delegate.updateMany).not.toHaveBeenCalled();
  });

  it('refuses a 31st slot without writing', async () => {
    const { prisma, rows, delegate } = createFakePrisma();
    const at = new Date('2026-11-22T00:00:00.000Z');
    rows.set('user-1', {
      userId: 'user-1',
      rememberEdits: true,
      slots: Array.from({ length: 30 }, (_, index) => ({
        ...slot({ accountSet: (index % 10) + 1, captionLanguage: ['th', 'en', 'vi'][Math.floor(index / 10)] }),
        updatedAt: at.toISOString()
      })),
      createdAt: at,
      updatedAt: at
    });
    const repository = createPrismaCaptionStyleMemoryRepository({ prisma, now: fixedNow() });

    expect(await repository.upsertSlot({ userId: 'user-1', slot: slot({ captionLanguage: 'auto' }) }))
      .toEqual({ ok: false, reason: 'slot_limit' });
    expect(delegate.updateMany).not.toHaveBeenCalled();
    expect((await repository.upsertSlot({ userId: 'user-1', slot: slot({ tone: 'soft_sell' }) })).ok).toBe(true);
  });

  it('drops malformed stored slots on read', async () => {
    const { prisma, rows } = createFakePrisma();
    const at = new Date('2026-11-22T00:00:00.000Z');
    rows.set('user-1', {
      userId: 'user-1',
      rememberEdits: false,
      slots: [
        { ...slot(), updatedAt: at.toISOString() },
        { ...slot({ captionLanguage: 'en' }), tone: 'shouty', updatedAt: at.toISOString() },
        { ...slot({ captionLanguage: 'vi' }) },
        42
      ],
      createdAt: at,
      updatedAt: at
    });
    const repository = createPrismaCaptionStyleMemoryRepository({ prisma });

    expect(await repository.read('user-1')).toEqual({
      rememberEdits: false,
      slots: [{ ...slot(), updatedAt: at.toISOString() }],
      updatedAt: at.toISOString()
    });
  });

  it('gives up with a conflict error after repeated lost updates', async () => {
    const { prisma, delegate } = createFakePrisma();
    const pauses: number[] = [];
    const repository = createPrismaCaptionStyleMemoryRepository({
      prisma,
      now: fixedNow(),
      retryPause: async (attempt) => {
        pauses.push(attempt);
      }
    });
    await repository.setRememberEdits({ userId: 'user-1', rememberEdits: true });
    delegate.updateMany.mockResolvedValue({ count: 0 });

    await expect(repository.upsertSlot({ userId: 'user-1', slot: slot() }))
      .rejects.toBeInstanceOf(CaptionStyleMemoryConflictError);
    expect(delegate.updateMany).toHaveBeenCalledTimes(captionStyleMemoryWriteAttempts);
    // Every retry pauses first, longer each time, so writers stop colliding.
    expect(pauses).toEqual(Array.from({ length: captionStyleMemoryWriteAttempts - 1 }, (_, index) => index + 1));
  });

  it('rethrows database errors other than a unique violation', async () => {
    const { prisma, delegate } = createFakePrisma();
    delegate.create.mockRejectedValue(Object.assign(new Error('boom'), { code: 'P2003' }));
    const repository = createPrismaCaptionStyleMemoryRepository({ prisma });

    await expect(repository.setRememberEdits({ userId: 'user-1', rememberEdits: true })).rejects.toThrow('boom');
    expect(delegate.create).toHaveBeenCalledTimes(1);
  });

  it('has no deleteAllForUser because the User cascade removes the row', () => {
    const { prisma } = createFakePrisma();
    expect(createPrismaCaptionStyleMemoryRepository({ prisma }).deleteAllForUser).toBeUndefined();
  });
});
