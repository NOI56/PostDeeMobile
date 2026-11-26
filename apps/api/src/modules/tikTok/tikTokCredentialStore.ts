/**
 * Stored OAuth tokens of direct TikTok connections (TIKTOK_PUBLISHER=direct),
 * one per connection. Tokens are always sealed (tikTokTokenBox.ts); this
 * store never sees a plain token. A credential is written together with its
 * connection (SocialConnectionStore.completeConnectAttempt) and removed with
 * it (the Prisma cascade, or the memory store's removeConnection).
 */
export type TikTokCredential = {
  connectionId: string;
  userId: string;
  // TikTok's per-app user id (open_id).
  openId: string;
  accessTokenSealed: string;
  accessExpiresAt: string;
  refreshTokenSealed: string;
  refreshExpiresAt: string;
  scopes: string[];
  keyVersion: number;
};

// What a completed connect saves; the store adds the connection and owner.
export type SealedTikTokCredential = Omit<TikTokCredential, 'connectionId' | 'userId'>;

export type TikTokCredentialTokens = Pick<TikTokCredential,
  'accessTokenSealed' | 'accessExpiresAt' | 'refreshTokenSealed' | 'refreshExpiresAt' | 'scopes'>;

// Keyset cursor for listRefreshDue: the last credential of the previous page.
export type TikTokCredentialCursor = { refreshExpiresAt: string; connectionId: string };

export type TikTokCredentialStore = {
  getByConnection: (connectionId: string) => Promise<TikTokCredential | undefined>;
  listForUser: (userId: string) => Promise<TikTokCredential[]>;
  // Compare-and-swap: writes only while the stored refresh token is still the
  // sealed one the caller read, so two refreshes never both win.
  updateTokens: (input: {
    connectionId: string;
    expectedRefreshTokenSealed: string;
    tokens: TikTokCredentialTokens;
  }) => Promise<boolean>;
  // With `expectedRefreshTokenSealed`, removes only that version.
  delete: (input: { connectionId: string; expectedRefreshTokenSealed?: string }) => Promise<boolean>;
  // Credentials whose refresh token expires before `before`, oldest expiry
  // first (then connection id), at most `limit`, after `after`.
  listRefreshDue: (input: { before: string; limit: number; after?: TikTokCredentialCursor }) => Promise<TikTokCredential[]>;
};

const copy = (credential: TikTokCredential): TikTokCredential => ({ ...credential, scopes: [...credential.scopes] });

const isAfter = (credential: TikTokCredential, cursor: TikTokCredentialCursor) => {
  const left = Date.parse(credential.refreshExpiresAt);
  const right = Date.parse(cursor.refreshExpiresAt);
  return left > right || (left === right && credential.connectionId > cursor.connectionId);
};

// The memory social connection store owns its credential map, so a removed
// connection loses its credential like the Prisma cascade. This registry
// lets the credential view find that map without widening the store type.
const memoryCredentials = new WeakMap<object, Map<string, TikTokCredential>>();

export const registerInMemoryTikTokCredentials = (store: object, records: Map<string, TikTokCredential>) => {
  memoryCredentials.set(store, records);
};

export const hasInMemoryTikTokCredentials = (store: object) => memoryCredentials.has(store);

/** The credentials kept by a memory social connection store (a scaffold, not a database). */
export const createInMemoryTikTokCredentialStore = ({ socialConnectionStore }: {
  socialConnectionStore: object;
}): TikTokCredentialStore => {
  const records = memoryCredentials.get(socialConnectionStore);
  if (!records) throw new Error('Direct TikTok needs the memory social connection store or a database');
  return {
    getByConnection: async (connectionId) => {
      const record = records.get(connectionId);
      return record ? copy(record) : undefined;
    },
    listForUser: async (userId) => [...records.values()]
      .filter((record) => record.userId === userId)
      .sort((left, right) => (left.connectionId < right.connectionId ? -1 : left.connectionId > right.connectionId ? 1 : 0))
      .map(copy),
    updateTokens: async ({ connectionId, expectedRefreshTokenSealed, tokens }) => {
      const current = records.get(connectionId);
      if (!current || current.refreshTokenSealed !== expectedRefreshTokenSealed) return false;
      records.set(connectionId, { ...current, ...tokens, scopes: [...tokens.scopes] });
      return true;
    },
    delete: async ({ connectionId, expectedRefreshTokenSealed }) => {
      const current = records.get(connectionId);
      if (!current) return false;
      if (expectedRefreshTokenSealed !== undefined && current.refreshTokenSealed !== expectedRefreshTokenSealed) return false;
      return records.delete(connectionId);
    },
    listRefreshDue: async ({ before, limit, after }) => [...records.values()]
      .filter((record) => Date.parse(record.refreshExpiresAt) < Date.parse(before) && (!after || isAfter(record, after)))
      .sort((left, right) => Date.parse(left.refreshExpiresAt) - Date.parse(right.refreshExpiresAt) ||
        (left.connectionId < right.connectionId ? -1 : left.connectionId > right.connectionId ? 1 : 0))
      .slice(0, Math.max(0, Math.floor(limit)))
      .map(copy)
  };
};

type PrismaTikTokCredentialRow = {
  connectionId: string;
  userId: string;
  openId: string;
  accessTokenSealed: string;
  accessExpiresAt: Date;
  refreshTokenSealed: string;
  refreshExpiresAt: Date;
  scopes: string[];
  keyVersion: number;
};

type PrismaTikTokCredentialTokenData = {
  accessTokenSealed: string;
  accessExpiresAt: Date;
  refreshTokenSealed: string;
  refreshExpiresAt: Date;
  scopes: string[];
};

type PrismaTikTokCredentialWhere = {
  connectionId?: string | { gt: string };
  userId?: string;
  refreshTokenSealed?: string;
  openId?: { not: string };
  refreshExpiresAt?: { lt: Date } | Date | { gt: Date };
  OR?: PrismaTikTokCredentialWhere[];
  AND?: PrismaTikTokCredentialWhere[];
};

export type PrismaTikTokCredentialDelegate = {
  findUnique: (args: { where: { connectionId: string } }) => Promise<PrismaTikTokCredentialRow | null>;
  findMany: (args: {
    where: PrismaTikTokCredentialWhere;
    orderBy: Array<{ refreshExpiresAt: 'asc' } | { connectionId: 'asc' }>;
    take?: number;
  }) => Promise<PrismaTikTokCredentialRow[]>;
  upsert: (args: {
    where: { connectionId: string };
    create: PrismaTikTokCredentialRow;
    update: Omit<PrismaTikTokCredentialRow, 'connectionId'>;
  }) => Promise<unknown>;
  updateMany: (args: {
    where: { connectionId: string; refreshTokenSealed: string };
    data: PrismaTikTokCredentialTokenData;
  }) => Promise<{ count: number }>;
  deleteMany: (args: { where: PrismaTikTokCredentialWhere }) => Promise<{ count: number }>;
};

const mapRow = (row: PrismaTikTokCredentialRow): TikTokCredential => ({
  connectionId: row.connectionId,
  userId: row.userId,
  openId: row.openId,
  accessTokenSealed: row.accessTokenSealed,
  accessExpiresAt: row.accessExpiresAt.toISOString(),
  refreshTokenSealed: row.refreshTokenSealed,
  refreshExpiresAt: row.refreshExpiresAt.toISOString(),
  scopes: [...row.scopes],
  keyVersion: row.keyVersion
});

const tokenData = (tokens: TikTokCredentialTokens): PrismaTikTokCredentialTokenData => ({
  accessTokenSealed: tokens.accessTokenSealed,
  accessExpiresAt: new Date(tokens.accessExpiresAt),
  refreshTokenSealed: tokens.refreshTokenSealed,
  refreshExpiresAt: new Date(tokens.refreshExpiresAt),
  scopes: [...tokens.scopes]
});

// The row a completed connect writes inside its own transaction.
export const buildPrismaTikTokCredentialRow = ({ connectionId, userId, credential }: {
  connectionId: string;
  userId: string;
  credential: SealedTikTokCredential;
}): PrismaTikTokCredentialRow => ({
  connectionId,
  userId,
  openId: credential.openId,
  keyVersion: credential.keyVersion,
  ...tokenData(credential)
});

export const createPrismaTikTokCredentialStore = ({ prisma }: {
  prisma: { tikTokCredential: PrismaTikTokCredentialDelegate };
}): TikTokCredentialStore => ({
  getByConnection: async (connectionId) => {
    const row = await prisma.tikTokCredential.findUnique({ where: { connectionId } });
    return row ? mapRow(row) : undefined;
  },
  listForUser: async (userId) => (await prisma.tikTokCredential.findMany({
    where: { userId }, orderBy: [{ connectionId: 'asc' }]
  })).map(mapRow),
  // Not owner-fenced: rotating a stored token never creates owner data, and
  // a deleted owner's row is gone with the connection.
  updateTokens: async ({ connectionId, expectedRefreshTokenSealed, tokens }) =>
    (await prisma.tikTokCredential.updateMany({
      where: { connectionId, refreshTokenSealed: expectedRefreshTokenSealed },
      data: tokenData(tokens)
    })).count === 1,
  delete: async ({ connectionId, expectedRefreshTokenSealed }) => (await prisma.tikTokCredential.deleteMany({
    where: { connectionId, ...(expectedRefreshTokenSealed !== undefined ? { refreshTokenSealed: expectedRefreshTokenSealed } : {}) }
  })).count > 0,
  listRefreshDue: async ({ before, limit, after }) => {
    const take = Math.max(0, Math.floor(limit));
    if (take === 0) return [];
    const due: PrismaTikTokCredentialWhere = { refreshExpiresAt: { lt: new Date(before) } };
    const where: PrismaTikTokCredentialWhere = after ? {
      AND: [due, { OR: [
        { refreshExpiresAt: { gt: new Date(after.refreshExpiresAt) } },
        { refreshExpiresAt: new Date(after.refreshExpiresAt), connectionId: { gt: after.connectionId } }
      ] }]
    } : due;
    return (await prisma.tikTokCredential.findMany({
      where, orderBy: [{ refreshExpiresAt: 'asc' }, { connectionId: 'asc' }], take
    })).map(mapRow);
  }
});
