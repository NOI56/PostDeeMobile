import { Prisma } from '@prisma/client';

import {
  buildPrismaTikTokCredentialRow,
  type PrismaTikTokCredentialDelegate,
  type SealedTikTokCredential
} from '../tikTok/tikTokCredentialStore.js';
import {
  PostPeerProfileOwnershipConflictError,
  SocialAccountAlreadyLinkedError,
  activeSelectionTimestamps,
  assertCredentialMatchesProvider,
  buildSocialConnectionStatus,
  decideReminderSave,
  defaultSocialAccountSet,
  findPrimarySetConnection,
  isMatchingSocialConnectAttempt,
  isExpectedSocialConnection,
  isExpectedSocialConnectionHolder,
  isSocialConnectReturnTarget,
  isPostProxyGroupCleanupReason,
  isSocialConnectionProvider,
  readConnectionSetNumber,
  reminderConnectionInput,
  type PostProxyConnectErrorCode,
  type PostProxyGroupCleanupPatch,
  type PostProxyGroupCleanupRecord,
  type PostProxyProfileGroupRecord,
  type SetProviderDisconnectedInput,
  type SocialAccountSet,
  type SocialConnectProviderResult,
  type SocialConnectionMovedNotice,
  type SocialConnectAttempt,
  type SocialConnection,
  type SocialConnectionPlatform,
  type SocialConnectionStore,
  type TransferSocialConnectionInput,
  type TransferSocialConnectionResult,
  type UpsertSocialConnectionInput,
  automaticSocialConnectionPlatforms,
  isSocialConnectionPlatform,
  supportedSocialConnectionPlatforms
} from './socialConnectionStore.js';
import { isReminderAccountKind, isReminderPlatform, reminderKindByPlatform } from '../reminders/reminderChannels.js';
import { lockActiveOwner, runActiveOwnerTransaction, type PrismaOwnerLifecycleTransaction } from '../account/ownerLifecycle.js';
import { retryOwnerSerializationConflict } from '../account/ownerSerializationRetry.js';

type PrismaSocialConnection = {
  id?: string;
  userId: string;
  platform: string;
  setNumber?: number;
  // Optional so rows from older test doubles read as POSTPEER.
  provider?: string;
  postPeerAccountId: string;
  displayName: string | null;
  externalAccountId: string | null;
  providerPlacementId?: string | null;
  // Optional so rows from older test doubles read as not disconnected.
  providerDisconnectedAt?: Date | null;
  // Optional so rows from older test doubles read as automatic accounts.
  accountKind?: string | null;
  connectedAt: Date;
  updatedAt: Date;
};

type SocialConnectionSelect = {
  id: true;
  userId: true;
  platform: true;
  setNumber: true;
  provider: true;
  postPeerAccountId: true;
  displayName: true;
  externalAccountId: true;
  providerPlacementId: true;
  providerDisconnectedAt: true;
  accountKind: true;
  connectedAt: true;
  updatedAt: true;
};

type SocialConnectionWriteData = {
  provider: string;
  postPeerAccountId: string;
  displayName: string | null;
  externalAccountId: string | null;
  providerPlacementId: string | null;
  // Written by every save: the reminder channel's kind, else null.
  accountKind: string | null;
  // Left out only by a refresh that renames the same profile, so a
  // provider-side disconnect still stands; every other save clears it.
  providerDisconnectedAt?: null;
};

type SocialConnectionSlot = {
  userId_platform_setNumber: {
    userId: string;
    platform: SocialConnectionPlatform;
    setNumber: number;
  };
};

type SocialConnectionDelegate = {
  findMany: (args: {
    where: {
      userId: string;
      platform?: SocialConnectionPlatform | { in: SocialConnectionPlatform[] };
    };
    select: SocialConnectionSelect;
  }) => Promise<PrismaSocialConnection[]>;
  findUnique: (args: {
    where: SocialConnectionSlot | {
      platform_externalAccountId: {
        platform: SocialConnectionPlatform;
        externalAccountId: string;
      };
    } | {
      postPeerAccountId: string;
    };
    select: SocialConnectionSelect;
  }) => Promise<PrismaSocialConnection | null>;
  upsert: (args: {
    where: SocialConnectionSlot;
    update: SocialConnectionWriteData;
    create: SocialConnectionWriteData & {
      userId: string;
      platform: SocialConnectionPlatform;
      setNumber: number;
    };
    select: SocialConnectionSelect;
  }) => Promise<PrismaSocialConnection>;
  deleteMany: (args: {
    where: {
      userId: string;
      platform?: SocialConnectionPlatform;
      id?: string;
      postPeerAccountId?: string;
      setNumber?: number;
      provider?: 'POSTPROXY';
    };
  }) => Promise<{ count: number }>;
  // Optional so older test doubles fit; PostProxy profile webhooks need it.
  updateMany?: (args: {
    where: {
      id: string;
      userId: string;
      postPeerAccountId: string;
      provider: 'POSTPROXY';
      providerDisconnectedAt: null | { not: null };
    };
    data: { providerDisconnectedAt: Date | null };
  }) => Promise<{ count: number }>;
};

type PrismaSocialAccountSet = {
  setNumber: number;
  name: string | null;
  activeSelectedAt: Date | null;
};

type SocialAccountSetDelegate = {
  findMany: (args: {
    where: { userId: string };
    select: { setNumber: true; name: true; activeSelectedAt: true };
  }) => Promise<PrismaSocialAccountSet[]>;
  upsert: (args: {
    where: { userId_setNumber: { userId: string; setNumber: number } };
    create: { userId: string; setNumber: number; name?: string | null; activeSelectedAt?: Date | null };
    update: { name?: string | null; activeSelectedAt?: Date | null };
  }) => Promise<unknown>;
  updateMany: (args: {
    where: { userId: string };
    data: { activeSelectedAt: null };
  }) => Promise<{ count: number }>;
  deleteMany: (args: { where: { userId: string } }) => Promise<{ count: number }>;
};

type PostPeerProfileDelegate = {
  findUnique: (args: {
    where: { userId: string };
    select: { profileId: true };
  }) => Promise<{ profileId: string } | null>;
  create: (args: {
    data: { userId: string; profileId: string };
    select: { profileId: true };
  }) => Promise<{ profileId: string }>;
  deleteMany: (args: {
    where: { userId: string };
  }) => Promise<{ count: number }>;
};

type PrismaSocialConnectAttempt = Omit<SocialConnectAttempt,
  'expiresAt' | 'platform' | 'setNumber' | 'provider' | 'returnTokenHash' | 'returnTarget' | 'providerResult'> & {
  platform: string;
  setNumber?: number;
  expiresAt: Date;
  // Optional so rows from older test doubles read as a PostPeer attempt.
  provider?: string;
  returnTokenHash?: string | null;
  returnTarget?: string | null;
  providerResult?: unknown;
};

type SocialConnectAttemptDelegate = {
  findUnique: (args: { where: { nonceHash: string } | { returnTokenHash: string } | { userId_platform: { userId: string; platform: SocialConnectionPlatform } } }) => Promise<PrismaSocialConnectAttempt | null>;
  upsert: (args: {
    where: { userId_platform: { userId: string; platform: SocialConnectionPlatform } };
    create: PrismaSocialConnectAttempt;
    update: Omit<PrismaSocialConnectAttempt, 'userId' | 'platform'>;
  }) => Promise<PrismaSocialConnectAttempt>;
  deleteMany: (args: { where: { userId: string; platform?: SocialConnectionPlatform; profileId?: string; nonceHash?: string; expiresAt?: { gt: Date } } }) => Promise<{ count: number }>;
  // Optional so older test doubles fit; the PostProxy return route needs it.
  updateMany?: (args: {
    where: { returnTokenHash: string; expiresAt: { gt: Date } };
    data: { providerResult: Prisma.InputJsonValue };
  }) => Promise<{ count: number }>;
  // Optional so older test doubles fit; a refresh without a nonce needs it.
  findMany?: (args: { where: { userId: string; expiresAt: { gt: Date } } }) => Promise<PrismaSocialConnectAttempt[]>;
};

type PrismaPostProxyProfileGroup = { userId?: string; setNumber: number; groupId: string; createdAt: Date };

type PrismaPostProxyGroupCleanupRow = PrismaPostProxyProfileGroup & {
  userId: string;
  lockedSince: Date | null;
  unhealthySince: Date | null;
  emptySeenAt: Date | null;
  cleanupWarnedAt: Date | null;
  cleanupWarnReason: string | null;
  cleanupDeleteAfter: Date | null;
};

type PostProxyGroupCleanupData = {
  lockedSince?: Date | null;
  unhealthySince?: Date | null;
  emptySeenAt?: Date | null;
  cleanupWarnedAt?: Date | null;
  cleanupWarnReason?: string | null;
  cleanupDeleteAfter?: Date | null;
};

type PostProxyProfileGroupDelegate = {
  // An intersection, not an overload list, so Prisma's generic method is
  // checked against each projection separately.
  findMany: ((args: {
    where: { userId: string };
    select: { setNumber: true; groupId: true; createdAt: true };
  }) => Promise<PrismaPostProxyProfileGroup[]>) & ((args: {
    where: { userId?: string | { gt: string } };
    orderBy: Array<{ userId: 'asc' } | { setNumber: 'asc' }>;
    take: number;
    select: typeof postProxyGroupCleanupSelect;
  }) => Promise<PrismaPostProxyGroupCleanupRow[]>);
  // Optional so older test doubles fit; automatic group cleanup needs it.
  updateMany?: (args: {
    where: { userId: string; setNumber: number; groupId: string; cleanupWarnedAt?: null };
    data: PostProxyGroupCleanupData;
  }) => Promise<{ count: number }>;
  findUnique: (args: {
    where: { userId_setNumber: { userId: string; setNumber: number } };
    select: { setNumber: true; groupId: true; createdAt: true };
  }) => Promise<PrismaPostProxyProfileGroup | null>;
  create: (args: {
    data: { userId: string; setNumber: number; groupId: string };
    select: { setNumber: true; groupId: true; createdAt: true };
  }) => Promise<PrismaPostProxyProfileGroup>;
  deleteMany: (args: { where: { userId: string; setNumber?: number; groupId?: string } }) => Promise<{ count: number }>;
};

type SocialConnectionTransferDelegate = {
  create: (args: { data: {
    platform: SocialConnectionPlatform; fromUserId: string; toUserId: string; displayName: string | null; kind: 'USER_TRANSFER';
  } }) => Promise<unknown>;
  findMany: (args: {
    where: { fromUserId: string; createdAt: { gte: Date } };
    orderBy: { createdAt: 'desc' };
    take: number;
    select: { platform: true; displayName: true; createdAt: true };
  }) => Promise<Array<{ platform: string; displayName: string | null; createdAt: Date }>>;
  deleteMany: (args: { where: { fromUserId: string } }) => Promise<{ count: number }>;
  updateMany: (args: { where: { toUserId: string }; data: { toUserId: null } }) => Promise<{ count: number }>;
};

export type PrismaSocialConnectionTransaction = PrismaOwnerLifecycleTransaction & {
  socialConnection: SocialConnectionDelegate;
  postPeerProfile: PostPeerProfileDelegate;
  socialConnectAttempt: SocialConnectAttemptDelegate;
  // Optional so older test doubles fit; transfers are offered only with it.
  socialConnectionTransfer?: SocialConnectionTransferDelegate;
  // Optional so older test doubles fit; account-set names and the active
  // choice need it.
  socialAccountSet?: SocialAccountSetDelegate;
  // Optional so older test doubles fit; PostProxy connections need it.
  postProxyProfileGroup?: PostProxyProfileGroupDelegate;
  // Optional so older test doubles fit; direct TikTok connections need it.
  tikTokCredential?: PrismaTikTokCredentialDelegate;
};

export type PrismaSocialConnectionClient = PrismaSocialConnectionTransaction & {
  $transaction: <Result>(operation: (transaction: PrismaSocialConnectionTransaction) => Promise<Result>, options: {
    isolationLevel: 'Serializable'; maxWait: number; timeout: number;
  }) => Promise<Result>;
};

const socialConnectionSelect = {
  id: true,
  userId: true,
  platform: true,
  setNumber: true,
  provider: true,
  postPeerAccountId: true,
  displayName: true,
  externalAccountId: true,
  providerPlacementId: true,
  providerDisconnectedAt: true,
  accountKind: true,
  connectedAt: true,
  updatedAt: true
} satisfies SocialConnectionSelect;

const postProxyGroupSelect = { setNumber: true, groupId: true, createdAt: true } as const;

const postProxyGroupCleanupSelect = {
  userId: true,
  setNumber: true,
  groupId: true,
  createdAt: true,
  lockedSince: true,
  unhealthySince: true,
  emptySeenAt: true,
  cleanupWarnedAt: true,
  cleanupWarnReason: true,
  cleanupDeleteAfter: true
} as const;

const normalizeOptionalMetadata = (value?: string | null): string | undefined =>
  value === undefined || value === null || value.trim() === '' ? undefined : value;

const mapConnection = (
  record: PrismaSocialConnection
): SocialConnection | undefined => {
  if (!isSocialConnectionPlatform(record.platform)) {
    return undefined;
  }

  const displayName = normalizeOptionalMetadata(record.displayName);
  const externalAccountId = normalizeOptionalMetadata(record.externalAccountId);
  const providerPlacementId = normalizeOptionalMetadata(record.providerPlacementId);

  return {
    ...(record.id ? { id: record.id } : {}),
    userId: record.userId,
    platform: record.platform,
    setNumber: record.setNumber ?? defaultSocialAccountSet,
    // POSTPEER (the default) is left out, like setNumber's older rows.
    ...(record.provider === 'POSTPROXY' || record.provider === 'TIKTOK' || record.provider === 'REMINDER'
      ? { provider: record.provider } : {}),
    postPeerAccountId: record.postPeerAccountId,
    ...(displayName ? { displayName } : {}),
    ...(externalAccountId ? { externalAccountId } : {}),
    ...(providerPlacementId ? { providerPlacementId } : {}),
    // A reminder row's kind is its platform's; the stored column (written
    // for older API builds) is read only for a row on another platform.
    ...(record.provider === 'REMINDER'
      ? isReminderPlatform(record.platform) ? { accountKind: reminderKindByPlatform[record.platform] }
        : isReminderAccountKind(record.accountKind) ? { accountKind: record.accountKind } : {}
      : {}),
    ...(record.providerDisconnectedAt ? { providerDisconnectedAt: record.providerDisconnectedAt.toISOString() } : {}),
    connectedAt: record.connectedAt.toISOString(),
    updatedAt: record.updatedAt.toISOString()
  };
};

const mapConnections = (records: PrismaSocialConnection[]): SocialConnection[] =>
  records.flatMap((record) => {
    const connection = mapConnection(record);
    return connection ? [connection] : [];
  });

const mapAccountSet = (record: PrismaSocialAccountSet): SocialAccountSet => ({
  setNumber: record.setNumber,
  ...(record.name ? { name: record.name } : {}),
  ...(record.activeSelectedAt ? { activeSelectedAt: record.activeSelectedAt.toISOString() } : {})
});

// Every write names the provider and placement, so replacing a slot never
// keeps the previous provider's values. It also clears a provider-side
// disconnect (a reconnect keeps the same PostProxy profile id), unless
// `keepProviderDisconnected` (a refresh renaming the same profile).
const writeData = ({
  provider,
  postPeerAccountId,
  displayName,
  externalAccountId,
  providerPlacementId,
  accountKind
}: UpsertSocialConnectionInput, {
  keepProviderDisconnected = false
}: { keepProviderDisconnected?: boolean } = {}): SocialConnectionWriteData => ({
  provider: provider ?? 'POSTPEER',
  postPeerAccountId,
  displayName: normalizeOptionalMetadata(displayName) ?? null,
  externalAccountId: normalizeOptionalMetadata(externalAccountId) ?? null,
  providerPlacementId: normalizeOptionalMetadata(providerPlacementId) ?? null,
  accountKind: provider === 'REMINDER' ? accountKind ?? null : null,
  ...(keepProviderDisconnected ? {} : { providerDisconnectedAt: null })
});

const isUniqueConstraintError = (error: unknown): boolean => {
  if (typeof error !== 'object' || error === null) {
    return false;
  }

  return (error as { code?: unknown }).code === 'P2002';
};

const postProxyConnectErrorCodes = new Set<PostProxyConnectErrorCode>([
  'user_abandoned', 'account_is_already_connected', 'update_failed', 'unknown'
]);

const readOptionalString = (value: unknown): string | undefined =>
  typeof value === 'string' && value.trim() ? value : undefined;

// Reads a stored return result defensively; anything malformed is dropped.
const mapProviderResult = (value: unknown): SocialConnectProviderResult | undefined => {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) return undefined;
  const record = value as Record<string, unknown>;
  const platformId = readOptionalString(record.platformId);
  const chosenPageId = readOptionalString(record.chosenPageId);
  const extra = { ...(platformId ? { platformId } : {}), ...(chosenPageId ? { chosenPageId } : {}) };
  if (record.status === 'connected') {
    const profileId = readOptionalString(record.profileId);
    return { status: 'connected', ...(profileId ? { profileId } : {}), ...extra };
  }
  if (record.status === 'failed') {
    const errorCode = postProxyConnectErrorCodes.has(record.errorCode as PostProxyConnectErrorCode)
      ? record.errorCode as PostProxyConnectErrorCode : 'unknown';
    return { status: 'failed', errorCode, ...extra };
  }
  if (record.status === 'authorized') {
    const codeSealed = readOptionalString(record.codeSealed);
    return codeSealed ? { status: 'authorized', codeSealed } : undefined;
  }
  return undefined;
};

const mapAttempt = (record: PrismaSocialConnectAttempt | null): SocialConnectAttempt | undefined => {
  if (!record || !isSocialConnectionPlatform(record.platform)) return undefined;
  const {
    provider, returnTokenHash, returnTarget, providerResult: rawProviderResult, ...rest
  } = record;
  const providerResult = mapProviderResult(rawProviderResult);
  return {
    ...rest,
    platform: record.platform,
    setNumber: record.setNumber ?? defaultSocialAccountSet,
    expiresAt: record.expiresAt.toISOString(),
    baselineIntegrationIds: [...record.baselineIntegrationIds],
    // Default PostPeer values are left out, so PostPeer attempts read as before.
    ...(isSocialConnectionProvider(provider) && provider !== 'POSTPEER' ? { provider } : {}),
    ...(returnTokenHash ? { returnTokenHash } : {}),
    ...(isSocialConnectReturnTarget(returnTarget) ? { returnTarget } : {}),
    ...(providerResult ? { providerResult } : {})
  };
};

const mapPostProxyGroup = (record: PrismaPostProxyProfileGroup): PostProxyProfileGroupRecord => ({
  setNumber: record.setNumber,
  groupId: record.groupId,
  createdAt: record.createdAt.toISOString()
});

const mapPostProxyGroupCleanup = (record: PrismaPostProxyGroupCleanupRow): PostProxyGroupCleanupRecord => ({
  ...mapPostProxyGroup(record),
  userId: record.userId,
  ...(record.lockedSince ? { lockedSince: record.lockedSince.toISOString() } : {}),
  ...(record.unhealthySince ? { unhealthySince: record.unhealthySince.toISOString() } : {}),
  ...(record.emptySeenAt ? { emptySeenAt: record.emptySeenAt.toISOString() } : {}),
  ...(record.cleanupWarnedAt ? { cleanupWarnedAt: record.cleanupWarnedAt.toISOString() } : {}),
  // An unknown stored reason reads as "not warned": the sweeper clears the
  // stored warning, so a warning is sent again.
  ...(record.cleanupWarnedAt && isPostProxyGroupCleanupReason(record.cleanupWarnReason)
    ? { cleanupWarnReason: record.cleanupWarnReason } : {}),
  ...(record.cleanupWarnedAt && record.cleanupDeleteAfter
    ? { cleanupDeleteAfter: record.cleanupDeleteAfter.toISOString() } : {})
});

const readCleanupDate = (value: string | null | undefined) =>
  value === undefined ? undefined : value === null ? null : new Date(value);

const cleanupData = (patch: PostProxyGroupCleanupPatch): PostProxyGroupCleanupData => {
  const data: PostProxyGroupCleanupData = {};
  if ('lockedSince' in patch) data.lockedSince = readCleanupDate(patch.lockedSince) ?? null;
  if ('unhealthySince' in patch) data.unhealthySince = readCleanupDate(patch.unhealthySince) ?? null;
  if ('emptySeenAt' in patch) data.emptySeenAt = readCleanupDate(patch.emptySeenAt) ?? null;
  if ('cleanupWarnedAt' in patch) data.cleanupWarnedAt = readCleanupDate(patch.cleanupWarnedAt) ?? null;
  if ('cleanupWarnReason' in patch) data.cleanupWarnReason = patch.cleanupWarnReason ?? null;
  if ('cleanupDeleteAfter' in patch) data.cleanupDeleteAfter = readCleanupDate(patch.cleanupDeleteAfter) ?? null;
  return data;
};

type SocialConnectionReader = Pick<PrismaSocialConnectionTransaction, 'socialConnection' | 'socialAccountSet'>;

const listMemberConnections = async (
  reader: SocialConnectionReader,
  userId: string,
  platform?: SocialConnectionPlatform
): Promise<SocialConnection[]> => mapConnections(await reader.socialConnection.findMany({
  where: { userId, platform: platform ?? { in: supportedSocialConnectionPlatforms } },
  select: socialConnectionSelect
})).sort((left, right) => readConnectionSetNumber(left) - readConnectionSetNumber(right));

const listMemberAccountSets = async (reader: SocialConnectionReader, userId: string): Promise<SocialAccountSet[]> =>
  reader.socialAccountSet
    ? (await reader.socialAccountSet.findMany({
        where: { userId },
        select: { setNumber: true, name: true, activeSelectedAt: true }
      })).map(mapAccountSet).sort((left, right) => left.setNumber - right.setNumber)
    : [];

const readPrimaryConnection = async (
  reader: SocialConnectionReader,
  userId: string,
  platform: SocialConnectionPlatform
) => findPrimarySetConnection(
  await listMemberConnections(reader, userId),
  await listMemberAccountSets(reader, userId),
  platform
);

// Saves into one set and replaces that set's previous account of the
// platform. Other sets are untouched. A slot updated in place keeps its row
// id, so its direct TikTok credential is handled here (no cascade): it goes
// unless the slot still holds the same TikTok account, and a completed
// direct TikTok connect writes the new one in the same transaction.
const upsertConnection = async (
  transaction: PrismaSocialConnectionTransaction,
  input: UpsertSocialConnectionInput,
  tikTokCredential?: SealedTikTokCredential,
  options?: { keepProviderDisconnected?: boolean }
) => {
  const data = writeData(input, options);
  const setNumber = input.setNumber ?? defaultSocialAccountSet;
  const record = await transaction.socialConnection.upsert({
    where: { userId_platform_setNumber: { userId: input.userId, platform: input.platform, setNumber } },
    update: data,
    create: { userId: input.userId, platform: input.platform, setNumber, ...data },
    select: socialConnectionSelect
  });
  const connection = mapConnection(record);
  if (!connection) throw new Error('Unsupported social connection platform returned from Prisma');
  if (tikTokCredential) {
    if (!transaction.tikTokCredential || !connection.id) throw new Error('Direct TikTok credentials need the TikTokCredential table');
    const row = buildPrismaTikTokCredentialRow({ connectionId: connection.id, userId: input.userId, credential: tikTokCredential });
    const { connectionId: _connectionId, ...update } = row;
    await transaction.tikTokCredential.upsert({ where: { connectionId: connection.id }, create: row, update });
  } else if (transaction.tikTokCredential && connection.id && input.platform === 'TIKTOK') {
    await transaction.tikTokCredential.deleteMany({ where: data.provider === 'TIKTOK' && data.externalAccountId
      ? { connectionId: connection.id, openId: { not: data.externalAccountId } }
      : { connectionId: connection.id } });
  }
  return connection;
};

const mapAccountConflict = (error: unknown): never => {
  if (isUniqueConstraintError(error)) throw new SocialAccountAlreadyLinkedError();
  throw error;
};

// Raised inside a transfer transaction to roll back without writing.
class TransferHolderChanged extends Error {}

const movedAwayLimit = 20;

export const createPrismaSocialConnectionRepository = ({
  prisma
}: {
  prisma: PrismaSocialConnectionClient;
}): SocialConnectionStore => ({
  listForUser: async (userId) => {
    const connections = await listMemberConnections(prisma, userId);
    const sets = await listMemberAccountSets(prisma, userId);
    return automaticSocialConnectionPlatforms.map((platform) =>
      buildSocialConnectionStatus(platform, findPrimarySetConnection(connections, sets, platform)));
  },
  listConnections: async ({ userId, platform }) => listMemberConnections(prisma, userId, platform),
  listAccountSets: async (userId) => listMemberAccountSets(prisma, userId),
  getAccountId: async ({ userId, platform }) =>
    (await readPrimaryConnection(prisma, userId, platform))?.postPeerAccountId,
  getConnection: async ({ userId, platform }) => readPrimaryConnection(prisma, userId, platform),
  upsert: async (input) => {
    try {
      return await runActiveOwnerTransaction(prisma, input.userId, (transaction) => upsertConnection(transaction, input));
    } catch (error) { return mapAccountConflict(error); }
  },
  saveReminderConnection: async (input) => runActiveOwnerTransaction(prisma, input.userId, async (transaction) => {
    // Under the owner lock every connection write of the member waits, so the
    // slot cannot change between this read and the write.
    const record = await transaction.socialConnection.findUnique({
      where: { userId_platform_setNumber: { userId: input.userId, platform: input.platform, setNumber: input.setNumber } },
      select: socialConnectionSelect
    });
    // A row on the slot that does not map still holds the slot.
    const slot = record ? mapConnection(record) ?? { provider: undefined, postPeerAccountId: record.postPeerAccountId } : undefined;
    const decision = decideReminderSave(slot, input.mode);
    if (decision !== 'save') return { status: decision };
    const connection = await upsertConnection(transaction, reminderConnectionInput(input, slot));
    return { status: 'saved' as const, connection, created: !slot };
  }),
  reconcileExistingConnection: async (input) => {
    try {
      return await runActiveOwnerTransaction(prisma, input.userId, async (transaction) => {
        const record = await transaction.socialConnection.findUnique({
          where: { postPeerAccountId: input.expectedPostPeerAccountId },
          select: socialConnectionSelect
        });
        const found = record ? mapConnection(record) : undefined;
        const current = found && found.userId === input.userId && found.platform === input.platform ? found : undefined;
        if (!isExpectedSocialConnection(current, input)) return undefined;
        if (!input.integration) {
          await transaction.socialConnection.deleteMany({ where: {
            userId: input.userId, platform: input.platform, postPeerAccountId: input.expectedPostPeerAccountId
          } });
          return undefined;
        }
        // The same profile (isExpectedSocialConnection), so a provider-side
        // disconnect still stands.
        return upsertConnection(transaction, {
          userId: input.userId, platform: input.platform, setNumber: readConnectionSetNumber(current!), ...input.integration
        }, undefined, { keepProviderDisconnected: true });
      });
    } catch (error) { return mapAccountConflict(error); }
  },
  disconnect: async ({ userId, platform, connectionId }) => runActiveOwnerTransaction(prisma, userId, async (transaction) => {
    if (connectionId !== undefined) {
      const result = await transaction.socialConnection.deleteMany({ where: { userId, platform, id: connectionId } });
      return result.count > 0;
    }
    await transaction.socialConnectAttempt.deleteMany({ where: { userId, platform } });
    const result = await transaction.socialConnection.deleteMany({
      where: { userId, platform }
    });
    return result.count > 0;
  }),
  getDisconnectSnapshot: async ({ userId, platform, connectionId }) => runActiveOwnerTransaction(prisma, userId, async (transaction) => {
    const connection = connectionId === undefined
      ? await readPrimaryConnection(transaction, userId, platform)
      : (await listMemberConnections(transaction, userId, platform)).find((account) => account.id === connectionId);
    const attempt = await transaction.socialConnectAttempt.findUnique({ where: { userId_platform: { userId, platform } } });
    return {
      ...(connection ? { connection } : {}),
      ...(attempt ? { nonceHash: attempt.nonceHash } : {})
    };
  }),
  getProfileId: async (userId) => {
    const record = await prisma.postPeerProfile.findUnique({
      where: { userId },
      select: { profileId: true }
    });

    return record?.profileId;
  },
  setProfileId: async ({ userId, profileId }) => {
    try {
      const claimedProfile = await prisma.postPeerProfile.create({
        data: { userId, profileId },
        select: { profileId: true }
      });

      return claimedProfile.profileId;
    } catch (error) {
      if (!isUniqueConstraintError(error)) {
        throw error;
      }

      // The unique userId constraint can also win a same-user race. Re-read by
      // user and keep that first mapping authoritative; if no user row exists,
      // the requested profile id is already owned by somebody else.
      const existing = await prisma.postPeerProfile.findUnique({
        where: { userId },
        select: { profileId: true }
      });

      if (existing) {
        return existing.profileId;
      }

      throw new PostPeerProfileOwnershipConflictError();
    }
  },
  beginConnectAttempt: async (input) => runActiveOwnerTransaction(prisma, input.userId, async (transaction) => {
    const { userId, platform, setNumber, provider, returnTokenHash, returnTarget, providerResult, ...metadata } = input;
    // A new attempt replaces the user-platform row, so every provider field is
    // written: a PostPeer attempt never keeps an older PostProxy return token.
    const data = {
      ...metadata,
      setNumber: setNumber ?? defaultSocialAccountSet,
      expiresAt: new Date(input.expiresAt),
      baselineIntegrationIds: [...input.baselineIntegrationIds],
      provider: provider ?? 'POSTPEER',
      returnTokenHash: returnTokenHash ?? null,
      returnTarget: returnTarget ?? null,
      providerResult: providerResult ? providerResult as Prisma.InputJsonValue : Prisma.DbNull
    };
    await transaction.socialConnectAttempt.upsert({
      where: { userId_platform: { userId, platform } },
      create: { userId, platform, ...data }, update: data
    });
  }),
  getConnectAttempt: async ({ userId, nonceHash }) => {
    const attempt = mapAttempt(await prisma.socialConnectAttempt.findUnique({ where: { nonceHash } }));
    return attempt?.userId === userId ? attempt : undefined;
  },
  ...(prisma.socialConnectAttempt?.findMany ? {
    // One row per member and platform (primary key), so at most one each.
    listLiveConnectAttempts: async ({ userId, now }: { userId: string; now: string }) => {
      const rows = await prisma.socialConnectAttempt.findMany!({ where: { userId, expiresAt: { gt: new Date(now) } } });
      return rows
        .map(mapAttempt)
        .filter((attempt): attempt is SocialConnectAttempt => attempt?.userId === userId)
        .sort((left, right) => supportedSocialConnectionPlatforms.indexOf(left.platform) -
          supportedSocialConnectionPlatforms.indexOf(right.platform));
    }
  } : {}),
  completeConnectAttempt: async (input) => {
    assertCredentialMatchesProvider(input);
    try {
      return await runActiveOwnerTransaction(prisma, input.userId, async (transaction) => {
        const attempt = mapAttempt(await transaction.socialConnectAttempt.findUnique({ where: { nonceHash: input.nonceHash } }));
        if (!isMatchingSocialConnectAttempt(attempt, input)) return undefined;
        const consumed = await transaction.socialConnectAttempt.deleteMany({ where: {
          userId: input.userId, platform: input.platform, profileId: input.profileId,
          nonceHash: input.nonceHash, expiresAt: { gt: new Date(input.now) }
        } });
        if (consumed.count !== 1) return undefined;
        // A uniqueness conflict rolls back the conditional nonce consumption
        // (and the credential write).
        return upsertConnection(transaction, {
          userId: input.userId, platform: input.platform,
          setNumber: attempt?.setNumber ?? defaultSocialAccountSet, ...input.integration
        }, input.tikTokCredential);
      });
    } catch (error) { return mapAccountConflict(error); }
  },
  cancelConnectAttempt: async (input) => runActiveOwnerTransaction(prisma, input.userId, async (transaction) => {
    await transaction.socialConnectAttempt.deleteMany({ where: input });
  }),
  ...(prisma.socialConnectionTransfer ? {
    findExternalAccountHolder: async ({ platform, externalAccountId }: { platform: SocialConnectionPlatform; externalAccountId: string }) => {
      const record = await prisma.socialConnection.findUnique({
        where: { platform_externalAccountId: { platform, externalAccountId } },
        select: socialConnectionSelect
      });
      return record ? mapConnection(record) : undefined;
    },
    transferConnection: async (input: TransferSocialConnectionInput): Promise<TransferSocialConnectionResult> => {
      const holderId = input.expectedHolder.userId;
      try {
        return await retryOwnerSerializationConflict(() => prisma.$transaction(async (transaction) => {
          // Lock both owner markers in a stable order so two opposite
          // transfers cannot deadlock. A holder being deleted is "changed".
          for (const ownerId of [input.userId, holderId].sort()) {
            try {
              await lockActiveOwner(transaction, ownerId);
            } catch (error) {
              if (ownerId === holderId) throw new TransferHolderChanged();
              throw error;
            }
          }
          const attempt = mapAttempt(await transaction.socialConnectAttempt.findUnique({ where: { nonceHash: input.nonceHash } }));
          if (!isMatchingSocialConnectAttempt(attempt, input)) return { status: 'attempt_expired' as const };
          const holderRecord = await transaction.socialConnection.findUnique({
            where: { platform_externalAccountId: { platform: input.platform, externalAccountId: input.integration.externalAccountId } },
            select: socialConnectionSelect
          });
          const previous = holderRecord ? mapConnection(holderRecord) : undefined;
          if (!isExpectedSocialConnectionHolder(previous, input.expectedHolder) || previous.userId === input.userId) {
            return { status: 'holder_changed' as const };
          }
          const consumed = await transaction.socialConnectAttempt.deleteMany({ where: {
            userId: input.userId, platform: input.platform, profileId: input.profileId,
            nonceHash: input.nonceHash, expiresAt: { gt: new Date(input.now) }
          } });
          if (consumed.count !== 1) return { status: 'attempt_expired' as const };
          // Only the moved account leaves the holder; their other sets stay.
          await transaction.socialConnection.deleteMany({ where: {
            userId: previous.userId, platform: input.platform, postPeerAccountId: previous.postPeerAccountId
          } });
          await transaction.socialConnectAttempt.deleteMany({ where: { userId: previous.userId, platform: input.platform } });
          // A uniqueness conflict here (another member claims the provider
          // integration id) rolls the whole transfer back.
          const connection = await upsertConnection(transaction, {
            userId: input.userId, platform: input.platform,
            setNumber: attempt?.setNumber ?? defaultSocialAccountSet, ...input.integration
          });
          await transaction.socialConnectionTransfer!.create({ data: {
            platform: input.platform, fromUserId: previous.userId, toUserId: input.userId,
            displayName: previous.displayName ?? null, kind: 'USER_TRANSFER'
          } });
          return { status: 'transferred' as const, connection, previous };
        }, { isolationLevel: 'Serializable', maxWait: 5000, timeout: 10000 }));
      } catch (error) {
        if (error instanceof TransferHolderChanged) return { status: 'holder_changed' };
        return mapAccountConflict(error);
      }
    },
    listMovedAway: async ({ userId, since }: { userId: string; since: string }): Promise<SocialConnectionMovedNotice[]> => {
      const records = await prisma.socialConnectionTransfer!.findMany({
        where: { fromUserId: userId, createdAt: { gte: new Date(since) } },
        orderBy: { createdAt: 'desc' },
        take: movedAwayLimit,
        select: { platform: true, displayName: true, createdAt: true }
      });
      return records.flatMap((record) => {
        if (!isSocialConnectionPlatform(record.platform)) return [];
        const displayName = normalizeOptionalMetadata(record.displayName);
        return [{ platform: record.platform, ...(displayName ? { displayName } : {}), movedAt: record.createdAt.toISOString() }];
      });
    }
  } : {}),
  ...(prisma.socialAccountSet ? {
    setActiveAccountSets: async ({ userId, setNumbers, now }: { userId: string; setNumbers: number[]; now: string }) =>
      runActiveOwnerTransaction(prisma, userId, async (transaction) => {
        const timestamps = activeSelectionTimestamps(setNumbers, now);
        await transaction.socialAccountSet!.updateMany({ where: { userId }, data: { activeSelectedAt: null } });
        for (const [setNumber, selectedAt] of timestamps) {
          const activeSelectedAt = new Date(selectedAt);
          await transaction.socialAccountSet!.upsert({
            where: { userId_setNumber: { userId, setNumber } },
            create: { userId, setNumber, activeSelectedAt },
            update: { activeSelectedAt }
          });
        }
      }),
    renameAccountSet: async ({ userId, setNumber, name }: { userId: string; setNumber: number; name?: string }) =>
      runActiveOwnerTransaction(prisma, userId, async (transaction) => {
        const normalized = name?.trim() ? name.trim() : null;
        await transaction.socialAccountSet!.upsert({
          where: { userId_setNumber: { userId, setNumber } },
          create: { userId, setNumber, name: normalized },
          update: { name: normalized }
        });
      })
  } : {}),
  ...(prisma.postProxyProfileGroup ? {
    listPostProxyGroups: async (userId: string) =>
      (await prisma.postProxyProfileGroup!.findMany({ where: { userId }, select: postProxyGroupSelect }))
        .map(mapPostProxyGroup).sort((left, right) => left.setNumber - right.setNumber),
    savePostProxyGroup: async ({ userId, setNumber, groupId }: { userId: string; setNumber: number; groupId: string }) => {
      try {
        // Owner-fenced like every connection write: a member being deleted
        // cannot gain a group record after the deletion snapshot.
        return mapPostProxyGroup(await runActiveOwnerTransaction(prisma, userId, (transaction) =>
          transaction.postProxyProfileGroup!.create({ data: { userId, setNumber, groupId }, select: postProxyGroupSelect })));
      } catch (error) {
        if (!isUniqueConstraintError(error)) throw error;
        // A same-set race: the first stored group stays authoritative.
        const existing = await prisma.postProxyProfileGroup!.findUnique({
          where: { userId_setNumber: { userId, setNumber } }, select: postProxyGroupSelect
        });
        if (existing) return mapPostProxyGroup(existing);
        throw new PostPeerProfileOwnershipConflictError();
      }
    },
    deletePostProxyGroup: async ({ userId, setNumber, groupId }: { userId: string; setNumber: number; groupId: string }) =>
      (await prisma.postProxyProfileGroup!.deleteMany({ where: { userId, setNumber, groupId } })).count > 0,
    listPostProxyGroupsForCleanup: async ({ userId, afterUserId, limit }: {
      userId?: string; afterUserId?: string; limit: number;
    }) => (await prisma.postProxyProfileGroup!.findMany({
      where: userId !== undefined
        ? { userId }
        : afterUserId !== undefined ? { userId: { gt: afterUserId } } : {},
      orderBy: [{ userId: 'asc' }, { setNumber: 'asc' }],
      take: Math.max(0, Math.floor(limit)),
      select: postProxyGroupCleanupSelect
    })).map(mapPostProxyGroupCleanup),
    // A plain conditional update: a no-op for a removed (or replaced) group,
    // and with `onlyIfNotWarned` for a group that already holds a warning.
    updatePostProxyGroupCleanup: async ({ userId, setNumber, groupId, patch, onlyIfNotWarned }: {
      userId: string; setNumber: number; groupId: string; patch: PostProxyGroupCleanupPatch; onlyIfNotWarned?: boolean;
    }) => {
      if (!prisma.postProxyProfileGroup!.updateMany) throw new Error('PostProxy group cleanup requires updateMany');
      return (await prisma.postProxyProfileGroup!.updateMany({
        where: { userId, setNumber, groupId, ...(onlyIfNotWarned ? { cleanupWarnedAt: null } : {}) },
        data: cleanupData(patch)
      })).count > 0;
    },
    // One attempt per member and platform, so at most four reads.
    hasLivePostProxyConnectAttempt: async ({ userId, groupId, now }: { userId: string; groupId: string; now: string }) => {
      const nowMs = Date.parse(now);
      for (const platform of automaticSocialConnectionPlatforms) {
        const attempt = await prisma.socialConnectAttempt.findUnique({ where: { userId_platform: { userId, platform } } });
        if (attempt?.profileId === groupId && attempt.expiresAt.getTime() > nowMs) return true;
      }
      return false;
    },
    // Owner-fenced like every connection write, so it never races account
    // deletion, and one transaction so a set never keeps rows for a group
    // that is gone.
    removePostProxyGroupSet: async ({ userId, setNumber, groupId }: { userId: string; setNumber: number; groupId: string }) =>
      runActiveOwnerTransaction(prisma, userId, async (transaction) => {
        const removed = await transaction.postProxyProfileGroup!.deleteMany({ where: { userId, setNumber, groupId } });
        if (removed.count === 0) return false;
        await transaction.socialConnection.deleteMany({ where: { userId, setNumber, provider: 'POSTPROXY' } });
        await transaction.socialConnectAttempt.deleteMany({ where: { userId, profileId: groupId } });
        return true;
      })
  } : {}),
  // Older test doubles may lack the connection delegate entirely.
  ...(prisma.socialConnection?.updateMany ? {
    // The unique profile id finds at most one row; PostPeer rows are not
    // PostProxy profiles.
    findPostProxyConnectionByProfileId: async (profileId: string) => {
      const record = await prisma.socialConnection.findUnique({
        where: { postPeerAccountId: profileId }, select: socialConnectionSelect
      });
      const connection = record ? mapConnection(record) : undefined;
      return connection?.provider === 'POSTPROXY' ? connection : undefined;
    },
    // A conditional update (compare-and-set on the stored date), fenced by
    // the owner marker like every connection write.
    setProviderDisconnected: async ({ userId, connectionId, postPeerAccountId, disconnectedAt }: SetProviderDisconnectedInput) =>
      runActiveOwnerTransaction(prisma, userId, async (transaction) => {
        if (!transaction.socialConnection.updateMany) throw new Error('Provider disconnects require updateMany');
        const updated = await transaction.socialConnection.updateMany({
          where: {
            id: connectionId, userId, postPeerAccountId, provider: 'POSTPROXY',
            providerDisconnectedAt: disconnectedAt === null ? { not: null } : null
          },
          data: { providerDisconnectedAt: disconnectedAt === null ? null : new Date(disconnectedAt) }
        });
        return updated.count > 0;
      })
  } : {}),
  // Older test doubles may lack the attempt delegate entirely.
  ...(prisma.socialConnectAttempt?.updateMany ? {
    recordConnectAttemptReturn: async ({ returnTokenHash, result, now }: {
      returnTokenHash: string; result?: SocialConnectProviderResult; now: string;
    }) => {
      // Not owner-fenced: the return route is public and only annotates a
      // live attempt; the authenticated refresh decides everything.
      if (result) {
        const updated = await prisma.socialConnectAttempt.updateMany!({
          where: { returnTokenHash, expiresAt: { gt: new Date(now) } },
          data: { providerResult: result as Prisma.InputJsonValue }
        });
        if (updated.count !== 1) return undefined;
      }
      const attempt = mapAttempt(await prisma.socialConnectAttempt.findUnique({ where: { returnTokenHash } }));
      return attempt && Date.parse(attempt.expiresAt) > Date.parse(now) ? attempt : undefined;
    }
  } : {}),
  deleteAllForUser: async (userId) => {
    await prisma.socialConnectionTransfer?.deleteMany({ where: { fromUserId: userId } });
    await prisma.socialConnectionTransfer?.updateMany({ where: { toUserId: userId }, data: { toUserId: null } });
    await prisma.socialConnectAttempt.deleteMany({ where: { userId } });
    await prisma.socialConnection.deleteMany({
      where: {
        userId
      }
    });
    await prisma.socialAccountSet?.deleteMany({ where: { userId } });
    await prisma.postProxyProfileGroup?.deleteMany({ where: { userId } });
    await prisma.postPeerProfile.deleteMany({
      where: {
        userId
      }
    });
  }
});
