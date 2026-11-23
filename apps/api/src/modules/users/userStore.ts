import type { AuthUser } from '../auth/authTypes.js';
import type { RunWithActiveOwner } from '../account/ownerOperationQueue.js';

export type AppUser = {
  id: string;
  firebaseUid: string;
  email: string;
  displayName?: string;
  createdAt: string;
  updatedAt: string;
};

export type UserStore = {
  exists: (userId: string) => Promise<boolean>;
  ensure: (authUser: AuthUser) => Promise<AppUser>;
  // ISO time of the first age self-declaration, or undefined. Never creates a row.
  readAgeConfirmation: (userId: string) => Promise<string | undefined>;
  // Stores confirmedAt only while no declaration exists (the first one wins)
  // and returns the stored time. The user row must already exist.
  confirmAge: (userId: string, confirmedAt: Date) => Promise<string>;
  // Sets lastActiveAt to `at` when it is empty or before the start of that UTC
  // day, and reports whether it wrote. Never creates or revives a user row.
  recordActivity?: (userId: string, at: Date) => Promise<boolean>;
  // The stored last activity (lastActiveAt, unset before the first recorded
  // request) and the row's updatedAt; undefined for a missing user.
  readActivity?: (userId: string) => Promise<{ lastActiveAt?: string; updatedAt: string } | undefined>;
  // Hard-deletes the user record for userId. Used by account deletion. Optional
  // because the Prisma store deletes the user (and cascades) elsewhere.
  deleteAllForUser?: (userId: string) => Promise<void>;
};

export const startOfUtcDay = (date: Date) =>
  new Date(Date.UTC(date.getUTCFullYear(), date.getUTCMonth(), date.getUTCDate()));

export const buildFirebaseUid = (authUser: AuthUser) =>
  authUser.provider === 'firebase' ? authUser.id : `mock:${authUser.id}`;

const sanitizeEmailLocalPart = (value: string) =>
  value
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9._-]+/g, '-')
    .replace(/^-+|-+$/g, '');

export const buildFallbackEmail = (authUser: AuthUser) => {
  const localPart = sanitizeEmailLocalPart(`${authUser.provider}-${authUser.id}`) || 'local-user';
  return `${localPart}@postdee.local`;
};

export const normalizeAuthUserForStorage = (authUser: AuthUser) => ({
  id: authUser.id,
  firebaseUid: buildFirebaseUid(authUser),
  email: authUser.email ?? buildFallbackEmail(authUser),
  displayName: authUser.displayName
});

export const createUserStore = ({
  now = () => new Date().toISOString(),
  runWithActiveOwner = async (_ownerId, operation) => operation()
}: {
  now?: () => string;
  runWithActiveOwner?: RunWithActiveOwner;
} = {}): UserStore => {
  const users = new Map<string, AppUser>();
  const ageConfirmations = new Map<string, string>();
  const lastActiveAt = new Map<string, Date>();

  return {
    exists: async (userId) => users.has(userId),
    ensure: (authUser) => runWithActiveOwner(authUser.id, async () => {
      const normalizedUser = normalizeAuthUserForStorage(authUser);
      const existingUser = users.get(authUser.id);
      const timestamp = now();
      const user = {
        ...existingUser,
        ...normalizedUser,
        createdAt: existingUser?.createdAt ?? timestamp,
        updatedAt: timestamp
      };

      users.set(authUser.id, user);
      return user;
    }),
    readAgeConfirmation: async (userId) => ageConfirmations.get(userId),
    confirmAge: (userId, confirmedAt) => runWithActiveOwner(userId, async () => {
      if (!users.has(userId)) {
        throw new Error('User must exist before confirming age');
      }
      // Check and set run without an await between them, so the first wins.
      const stored = ageConfirmations.get(userId) ?? confirmedAt.toISOString();
      ageConfirmations.set(userId, stored);
      return stored;
    }),
    recordActivity: async (userId, at) => {
      if (!users.has(userId)) return false;
      const previous = lastActiveAt.get(userId);
      if (previous && previous >= startOfUtcDay(at)) return false;
      lastActiveAt.set(userId, at);
      return true;
    },
    readActivity: async (userId) => {
      const user = users.get(userId);
      if (!user) return undefined;
      const lastActive = lastActiveAt.get(userId);
      return { ...(lastActive ? { lastActiveAt: lastActive.toISOString() } : {}), updatedAt: user.updatedAt };
    },
    deleteAllForUser: async (userId) => {
      users.delete(userId);
      ageConfirmations.delete(userId);
      lastActiveAt.delete(userId);
    }
  };
};
