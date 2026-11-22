import type { AuthUser } from '../auth/authTypes.js';
import { runActiveOwnerTransaction, type PrismaOwnerLifecycleTransaction } from '../account/ownerLifecycle.js';
import {
  type AppUser,
  type UserStore,
  buildFallbackEmail,
  normalizeAuthUserForStorage,
  startOfUtcDay
} from './userStore.js';

type PrismaUser = {
  id: string;
  firebaseUid: string;
  email: string;
  displayName?: string | null;
  createdAt: Date;
  updatedAt: Date;
};

type UserDelegate = {
  // An intersection, not an overload list, so Prisma's generic method is
  // checked against each projection separately.
  findUnique: ((args: {
    where: { id: string };
    select: { id: true };
  }) => Promise<{ id: string } | null>) & ((args: {
    where: { id: string };
    select: { ageConfirmedAt: true };
  }) => Promise<{ ageConfirmedAt: Date | null } | null>);
  // Method syntax keeps the parameter bivariant, so a delegate (or test fake)
  // typed for one of these conditional updates still fits.
  updateMany(args: {
    where: { id: string; ageConfirmedAt: null };
    data: { ageConfirmedAt: Date };
  } | {
    where: { id: string; OR: [{ lastActiveAt: null }, { lastActiveAt: { lt: Date } }] };
    data: { lastActiveAt: Date };
  }): Promise<{ count: number }>;
  upsert: (args: {
    where: { id: string };
    update: {
      email: string;
      displayName?: string;
    };
    create: {
      id: string;
      firebaseUid: string;
      email: string;
      displayName?: string;
    };
  }) => Promise<PrismaUser>;
};

type PrismaUserTransaction = PrismaOwnerLifecycleTransaction & {
  user: UserDelegate;
};
export type PrismaUserClient = PrismaUserTransaction & {
  $transaction: <T>(operation: (transaction: PrismaUserTransaction) => Promise<T>, options: {
    isolationLevel: 'Serializable'; maxWait: number; timeout: number;
  }) => Promise<T>;
};

const mapUser = (user: PrismaUser): AppUser => ({
  id: user.id,
  firebaseUid: user.firebaseUid,
  email: user.email,
  displayName: user.displayName ?? undefined,
  createdAt: user.createdAt.toISOString(),
  updatedAt: user.updatedAt.toISOString()
});

// Prisma reports the violated fields in meta.target; when it is absent, treat
// the conflict as a possible email collision so the fallback retry can decide.
const isEmailUniqueConflict = (error: unknown) => {
  if (typeof error !== 'object' || error === null || (error as { code?: unknown }).code !== 'P2002') {
    return false;
  }

  const target = (error as { meta?: { target?: unknown } }).meta?.target;
  if (Array.isArray(target)) return target.includes('email');
  if (typeof target === 'string') return target.includes('email');
  return true;
};

export const createPrismaUserRepository = ({
  prisma
}: {
  prisma: PrismaUserClient;
}): UserStore => {
  const upsertUser = (authUser: AuthUser) => runActiveOwnerTransaction(prisma, authUser.id, async (transaction) => {
    const user = normalizeAuthUserForStorage(authUser);
    const persistedUser = await transaction.user.upsert({
      where: { id: user.id },
      update: {
        email: user.email,
        displayName: user.displayName
      },
      create: user
    });

    return mapUser(persistedUser);
  });

  return {
    exists: async (userId) =>
      Boolean(
        await prisma.user.findUnique({
          where: { id: userId },
          select: { id: true }
        })
      ),
    readAgeConfirmation: async (userId) => {
      const user = await prisma.user.findUnique({
        where: { id: userId },
        select: { ageConfirmedAt: true }
      });
      return user?.ageConfirmedAt?.toISOString();
    },
    confirmAge: (userId, confirmedAt) => runActiveOwnerTransaction(prisma, userId, async (transaction) => {
      // Conditional on the column being empty, so concurrent confirmations
      // cannot overwrite the first stored time.
      await transaction.user.updateMany({
        where: { id: userId, ageConfirmedAt: null },
        data: { ageConfirmedAt: confirmedAt }
      });
      const user = await transaction.user.findUnique({
        where: { id: userId },
        select: { ageConfirmedAt: true }
      });
      if (!user?.ageConfirmedAt) {
        throw new Error('User must exist before confirming age');
      }
      return user.ageConfirmedAt.toISOString();
    }),
    // A plain conditional update outside the owner transaction: it is a no-op
    // for a missing (deleted) row and never creates one, so it cannot revive an
    // account that is being deleted.
    recordActivity: async (userId, at) => {
      const result = await prisma.user.updateMany({
        where: { id: userId, OR: [{ lastActiveAt: null }, { lastActiveAt: { lt: startOfUtcDay(at) } }] },
        data: { lastActiveAt: at }
      });
      return result.count > 0;
    },
    readActivity: async (userId) => {
      // Typed here rather than on UserDelegate, so the older test doubles of
      // findUnique still fit.
      const users = prisma.user as unknown as {
        findUnique: (args: {
          where: { id: string };
          select: { lastActiveAt: true; updatedAt: true };
        }) => Promise<{ lastActiveAt: Date | null; updatedAt: Date } | null>;
      };
      const user = await users.findUnique({
        where: { id: userId },
        select: { lastActiveAt: true, updatedAt: true }
      });
      if (!user) return undefined;
      return {
        ...(user.lastActiveAt ? { lastActiveAt: user.lastActiveAt.toISOString() } : {}),
        updatedAt: user.updatedAt.toISOString()
      };
    },
    ensure: async (authUser: AuthUser) => {
      try {
        return await upsertUser(authUser);
      } catch (error) {
        // Another UID (for example a deleted Firebase identity whose PostDee row
        // remains) can still hold this address. Keep that row untouched and give
        // this UID its unique fallback address instead of failing every request.
        if (!authUser.email || authUser.email === buildFallbackEmail(authUser) || !isEmailUniqueConflict(error)) {
          throw error;
        }

        return upsertUser({ ...authUser, email: undefined });
      }
    }
  };
};
