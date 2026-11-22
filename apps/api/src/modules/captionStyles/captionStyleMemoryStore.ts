import type {
  captionWritingStyleEmojis,
  captionWritingStyleLengths,
  captionWritingStyleTones
} from '../captions/captionService.js';

// Saved AI-caption writing style ("caption style memory"). One copy per
// account, split into slots by account set (บัญชี 1/2/3, up to 10) and caption
// output language. Examples are the member's own captions; they are sent to an
// external AI provider with caption requests, so contacts are removed before
// they are stored (see cleanCaptionStyleExample).
export const captionStyleMaxSlots = 30;
export const captionStyleMaxExamples = 3;
export const captionStyleMaxExampleLength = 500;
export const captionStyleMaxAccountSet = 10;

export const captionStyleLimits = {
  maxSlots: captionStyleMaxSlots,
  maxExamples: captionStyleMaxExamples,
  maxExampleLength: captionStyleMaxExampleLength,
  maxAccountSet: captionStyleMaxAccountSet
} as const;

export type CaptionStyleTone = (typeof captionWritingStyleTones)[number];
export type CaptionStyleLength = (typeof captionWritingStyleLengths)[number];
export type CaptionStyleEmoji = (typeof captionWritingStyleEmojis)[number];

export type CaptionStyleSlotInput = {
  accountSet: number;
  captionLanguage: string;
  tone: CaptionStyleTone;
  length: CaptionStyleLength;
  emoji: CaptionStyleEmoji;
  // Cleaned, newest first, at most captionStyleMaxExamples.
  examples: string[];
  // Always a subset of examples.
  pinnedExamples: string[];
};

export type CaptionStyleSlot = CaptionStyleSlotInput & { updatedAt: string };

export type StoredCaptionStyleMemory = {
  rememberEdits: boolean;
  slots: CaptionStyleSlot[];
  updatedAt: string;
};

export type CaptionStyleSlotWriteResult =
  | { ok: true; memory: StoredCaptionStyleMemory }
  | { ok: false; reason: 'slot_limit' };

export type CaptionStyleMemoryStore = {
  // undefined when the account has never saved anything.
  read: (userId: string) => Promise<StoredCaptionStyleMemory | undefined>;
  // Replaces one slot (keyed by accountSet + captionLanguage) and leaves the
  // others untouched. Creates the account row (rememberEdits true) when
  // missing. A new slot beyond captionStyleMaxSlots is refused.
  upsertSlot: (input: { userId: string; slot: CaptionStyleSlotInput }) => Promise<CaptionStyleSlotWriteResult>;
  setRememberEdits: (input: { userId: string; rememberEdits: boolean }) => Promise<StoredCaptionStyleMemory>;
  // One-time upload of a phone's older local copy. Only the first call for an
  // account that has no row stores anything; every later or concurrent call
  // returns imported false and the stored memory unchanged.
  importOnce: (input: {
    userId: string;
    rememberEdits: boolean;
    slot: CaptionStyleSlotInput;
  }) => Promise<{ imported: boolean; memory: StoredCaptionStyleMemory }>;
  // Used by account deletion. Optional because the Prisma store relies on the
  // User cascade instead.
  deleteAllForUser?: (userId: string) => Promise<void>;
};

const sameSlot = (a: { accountSet: number; captionLanguage: string }, b: { accountSet: number; captionLanguage: string }) =>
  a.accountSet === b.accountSet && a.captionLanguage === b.captionLanguage;

const copySlot = (slot: CaptionStyleSlot): CaptionStyleSlot => ({
  ...slot,
  examples: [...slot.examples],
  pinnedExamples: [...slot.pinnedExamples]
});

export const copyCaptionStyleMemory = (memory: StoredCaptionStyleMemory): StoredCaptionStyleMemory => ({
  rememberEdits: memory.rememberEdits,
  slots: memory.slots.map(copySlot),
  updatedAt: memory.updatedAt
});

/**
 * Applies one slot write to a slot list. Returns undefined when the slot is
 * new and the list is already full. Shared by the memory and Prisma stores so
 * both apply the same rule.
 */
export const applyCaptionStyleSlot = (
  slots: readonly CaptionStyleSlot[],
  input: CaptionStyleSlotInput,
  updatedAt: string
): CaptionStyleSlot[] | undefined => {
  const slot: CaptionStyleSlot = copySlot({ ...input, updatedAt });
  const index = slots.findIndex((candidate) => sameSlot(candidate, input));

  if (index === -1) {
    if (slots.length >= captionStyleMaxSlots) {
      return undefined;
    }

    return [...slots.map(copySlot), slot];
  }

  return slots.map((candidate, candidateIndex) => (candidateIndex === index ? slot : copySlot(candidate)));
};

const compareSlots = (a: CaptionStyleSlot, b: CaptionStyleSlot) => {
  if (a.accountSet !== b.accountSet) {
    return a.accountSet - b.accountSet;
  }

  // Plain code-unit order so the result never depends on the server locale.
  if (a.captionLanguage === b.captionLanguage) {
    return 0;
  }

  return a.captionLanguage < b.captionLanguage ? -1 : 1;
};

export type CaptionStyleMemoryResponse = {
  stored: boolean;
  rememberEdits: boolean;
  slots: CaptionStyleSlot[];
  updatedAt: string | null;
};

export const toCaptionStyleMemoryResponse = (
  memory: StoredCaptionStyleMemory | undefined
): CaptionStyleMemoryResponse => {
  if (!memory) {
    return { stored: false, rememberEdits: true, slots: [], updatedAt: null };
  }

  return {
    stored: true,
    rememberEdits: memory.rememberEdits,
    slots: memory.slots.map(copySlot).sort(compareSlots),
    updatedAt: memory.updatedAt
  };
};

export const createCaptionStyleMemoryStore = (
  { now = () => new Date() }: { now?: () => Date } = {}
): CaptionStyleMemoryStore => {
  const memories = new Map<string, StoredCaptionStyleMemory>();

  // Every operation runs without an await between its read and its write, so
  // concurrent requests cannot interleave inside one.
  return {
    read: async (userId) => {
      const memory = memories.get(userId);
      return memory ? copyCaptionStyleMemory(memory) : undefined;
    },
    upsertSlot: async ({ userId, slot }) => {
      const timestamp = now().toISOString();
      const current = memories.get(userId);
      const slots = applyCaptionStyleSlot(current?.slots ?? [], slot, timestamp);

      if (!slots) {
        return { ok: false, reason: 'slot_limit' };
      }

      const memory: StoredCaptionStyleMemory = {
        rememberEdits: current?.rememberEdits ?? true,
        slots,
        updatedAt: timestamp
      };
      memories.set(userId, memory);
      return { ok: true, memory: copyCaptionStyleMemory(memory) };
    },
    setRememberEdits: async ({ userId, rememberEdits }) => {
      const current = memories.get(userId);
      const memory: StoredCaptionStyleMemory = {
        rememberEdits,
        slots: current?.slots.map(copySlot) ?? [],
        updatedAt: now().toISOString()
      };
      memories.set(userId, memory);
      return copyCaptionStyleMemory(memory);
    },
    importOnce: async ({ userId, rememberEdits, slot }) => {
      const current = memories.get(userId);

      if (current) {
        return { imported: false, memory: copyCaptionStyleMemory(current) };
      }

      const timestamp = now().toISOString();
      const memory: StoredCaptionStyleMemory = {
        rememberEdits,
        slots: [copySlot({ ...slot, updatedAt: timestamp })],
        updatedAt: timestamp
      };
      memories.set(userId, memory);
      return { imported: true, memory: copyCaptionStyleMemory(memory) };
    },
    deleteAllForUser: async (userId) => {
      memories.delete(userId);
    }
  };
};
