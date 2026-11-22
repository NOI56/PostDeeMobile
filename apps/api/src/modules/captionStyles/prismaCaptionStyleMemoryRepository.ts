import {
  applyCaptionStyleSlot,
  type CaptionStyleMemoryStore,
  type CaptionStyleSlot,
  type CaptionStyleSlotWriteResult,
  type StoredCaptionStyleMemory
} from './captionStyleMemoryStore.js';
import { readStoredCaptionStyleSlots } from './captionStyleMemoryValidation.js';

type PrismaCaptionStyleMemory = {
  userId: string;
  rememberEdits: boolean;
  // Json column; re-validated on every read.
  slots: unknown;
  createdAt: Date;
  updatedAt: Date;
};

type CaptionStyleMemoryDelegate = {
  findUnique: (args: { where: { userId: string } }) => Promise<PrismaCaptionStyleMemory | null>;
  create: (args: {
    data: { userId: string; rememberEdits: boolean; slots: CaptionStyleSlot[]; updatedAt: Date };
  }) => Promise<PrismaCaptionStyleMemory>;
  // Optimistic write: only succeeds while the row still has the updatedAt that
  // was read, so a concurrent write is never overwritten.
  updateMany: (args: {
    where: { userId: string; updatedAt: Date };
    data: { rememberEdits?: boolean; slots?: CaptionStyleSlot[]; updatedAt: Date };
  }) => Promise<{ count: number }>;
};

export type PrismaCaptionStyleMemoryClient = {
  captionStyleMemory: CaptionStyleMemoryDelegate;
};

export const captionStyleMemoryWriteAttempts = 10;

// A short random pause before another attempt, so writers that lost the same
// round do not collide again in lockstep (a real PostgreSQL check with eight
// concurrent writes to one account exhausted five attempts without it).
const defaultRetryPause = (attempt: number) =>
  new Promise<void>((resolve) => setTimeout(resolve, 5 + Math.floor(Math.random() * 20 * (attempt + 1))));

export class CaptionStyleMemoryConflictError extends Error {
  constructor() {
    super('Caption style memory changed during the update. Please try again.');
    this.name = 'CaptionStyleMemoryConflictError';
  }
}

const isUniqueViolation = (error: unknown) =>
  typeof error === 'object' && error !== null && (error as { code?: unknown }).code === 'P2002';

const mapMemory = (row: PrismaCaptionStyleMemory): StoredCaptionStyleMemory => ({
  rememberEdits: row.rememberEdits,
  slots: readStoredCaptionStyleSlots(row.slots),
  updatedAt: row.updatedAt.toISOString()
});

// No deleteAllForUser: deleting the User row cascades to the memory row.
export const createPrismaCaptionStyleMemoryRepository = ({
  prisma,
  now = () => new Date(),
  retryPause = defaultRetryPause
}: {
  prisma: PrismaCaptionStyleMemoryClient;
  now?: () => Date;
  retryPause?: (attempt: number) => Promise<void>;
}): CaptionStyleMemoryStore => {
  const delegate = prisma.captionStyleMemory;

  // Strictly later than the value read, so the optimistic check still detects
  // two writes inside one millisecond or across instances with clock skew.
  const nextUpdatedAt = (previous?: Date) => {
    const current = now();
    return previous && current.getTime() <= previous.getTime()
      ? new Date(previous.getTime() + 1)
      : current;
  };

  /**
   * Read-modify-write of the account row. `change` returns the new row
   * values, or undefined to stop without writing. A missing row is created;
   * a create race (unique violation) or a lost optimistic update re-reads and
   * tries again.
   */
  const write = async <Result>(
    userId: string,
    change: (current: StoredCaptionStyleMemory | undefined, timestamp: Date) =>
      | { kind: 'write'; rememberEdits: boolean; slots: CaptionStyleSlot[]; result: (memory: StoredCaptionStyleMemory) => Result }
      | { kind: 'stop'; result: Result }
  ): Promise<Result> => {
    for (let attempt = 0; attempt < captionStyleMemoryWriteAttempts; attempt += 1) {
      if (attempt > 0) {
        await retryPause(attempt);
      }

      const row = await delegate.findUnique({ where: { userId } });
      const current = row ? mapMemory(row) : undefined;
      const timestamp = nextUpdatedAt(row?.updatedAt);
      const next = change(current, timestamp);

      if (next.kind === 'stop') {
        return next.result;
      }

      const memory: StoredCaptionStyleMemory = {
        rememberEdits: next.rememberEdits,
        slots: next.slots,
        updatedAt: timestamp.toISOString()
      };

      if (!row) {
        try {
          await delegate.create({
            data: { userId, rememberEdits: next.rememberEdits, slots: next.slots, updatedAt: timestamp }
          });
          return next.result(memory);
        } catch (error) {
          if (!isUniqueViolation(error)) {
            throw error;
          }

          continue;
        }
      }

      const updated = await delegate.updateMany({
        where: { userId, updatedAt: row.updatedAt },
        data: { rememberEdits: next.rememberEdits, slots: next.slots, updatedAt: timestamp }
      });

      if (updated.count > 0) {
        return next.result(memory);
      }
    }

    throw new CaptionStyleMemoryConflictError();
  };

  return {
    read: async (userId) => {
      const row = await delegate.findUnique({ where: { userId } });
      return row ? mapMemory(row) : undefined;
    },
    upsertSlot: ({ userId, slot }) =>
      write<CaptionStyleSlotWriteResult>(userId, (current, timestamp) => {
        const slots = applyCaptionStyleSlot(current?.slots ?? [], slot, timestamp.toISOString());

        if (!slots) {
          return { kind: 'stop', result: { ok: false, reason: 'slot_limit' } };
        }

        return {
          kind: 'write',
          rememberEdits: current?.rememberEdits ?? true,
          slots,
          result: (memory) => ({ ok: true, memory })
        };
      }),
    setRememberEdits: ({ userId, rememberEdits }) =>
      write<StoredCaptionStyleMemory>(userId, (current) => ({
        kind: 'write',
        rememberEdits,
        slots: current?.slots ?? [],
        result: (memory) => memory
      })),
    importOnce: ({ userId, rememberEdits, slot }) =>
      write<{ imported: boolean; memory: StoredCaptionStyleMemory }>(userId, (current, timestamp) => {
        if (current) {
          return { kind: 'stop', result: { imported: false, memory: current } };
        }

        return {
          kind: 'write',
          rememberEdits,
          slots: [{ ...slot, updatedAt: timestamp.toISOString() }],
          result: (memory) => ({ imported: true, memory })
        };
      })
  };
};
