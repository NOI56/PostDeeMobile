import type {
  FreeWelcomeClaimInput,
  FreeWelcomeClaimResult,
  FreeWelcomeGrant,
  FreeWelcomeGrantStore
} from './freeWelcomeGrant.js';

type FreeWelcomeGrantRow = {
  phoneHash: string;
  userId: string | null;
  startedAt: Date;
  expiresAt: Date;
  postUnitsGranted: number;
  aiCaptionsGranted: number;
};

type FreeWelcomeGrantDelegate = {
  findUnique: (args: { where: { userId: string } | { phoneHash: string } }) => Promise<FreeWelcomeGrantRow | null>;
  create: (args: {
    data: {
      phoneHash: string;
      userId: string;
      startedAt: Date;
      expiresAt: Date;
      postUnitsGranted: number;
      aiCaptionsGranted: number;
    };
  }) => Promise<FreeWelcomeGrantRow>;
};

export type PrismaFreeWelcomeGrantClient = { freeWelcomeGrant: FreeWelcomeGrantDelegate };

const isUniqueConstraintViolation = (error: unknown) =>
  typeof error === 'object' && error !== null && 'code' in error && error.code === 'P2002';

const mapGrant = (row: FreeWelcomeGrantRow): FreeWelcomeGrant => ({
  phoneHash: row.phoneHash,
  ...(row.userId ? { userId: row.userId } : {}),
  startedAt: row.startedAt.toISOString(),
  expiresAt: row.expiresAt.toISOString(),
  postUnitsGranted: row.postUnitsGranted,
  aiCaptionsGranted: row.aiCaptionsGranted
});

// The row stays after account deletion: the User relation sets userId to
// null (onDelete: SetNull), so this store needs no deletion step.
export const createPrismaFreeWelcomeGrantRepository = ({ prisma }: {
  prisma: PrismaFreeWelcomeGrantClient;
}): FreeWelcomeGrantStore => {
  const grants = prisma.freeWelcomeGrant;
  const readExisting = async (input: FreeWelcomeClaimInput): Promise<FreeWelcomeClaimResult | undefined> => {
    const own = await grants.findUnique({ where: { userId: input.userId } });
    if (own) return { ok: true, grant: mapGrant(own), created: false };
    // The account has no grant, so a row for this number belongs to another
    // or a deleted account.
    if (await grants.findUnique({ where: { phoneHash: input.phoneHash } })) {
      return { ok: false, reason: 'PHONE_ALREADY_USED' };
    }
    return undefined;
  };
  return {
    claim: async (input) => {
      const existing = await readExisting(input);
      if (existing) return existing;
      try {
        const created = await grants.create({
          data: {
            phoneHash: input.phoneHash,
            userId: input.userId,
            startedAt: new Date(input.startedAt),
            expiresAt: new Date(input.expiresAt),
            postUnitsGranted: input.postUnitsGranted,
            aiCaptionsGranted: input.aiCaptionsGranted
          }
        });
        return { ok: true, grant: mapGrant(created), created: true };
      } catch (error) {
        if (!isUniqueConstraintViolation(error)) throw error;
      }
      // A concurrent claim won (the account's own on userId, or another
      // account's on the number): the committed row decides.
      const settled = await readExisting(input);
      if (settled) return settled;
      throw new Error('Free welcome grant claim conflict could not be resolved');
    }
  };
};
