import {
  PostPeerProfileOwnershipConflictError,
  SocialAccountAlreadyLinkedError,
  isMatchingSocialConnectAttempt,
  isExpectedSocialConnection,
  isExpectedSocialConnectionHolder,
  type SocialConnectionMovedNotice,
  type SocialConnectAttempt,
  type SocialConnection,
  type SocialConnectionPlatform,
  type SocialConnectionStatus,
  type SocialConnectionStore,
  type TransferSocialConnectionInput,
  type TransferSocialConnectionResult,
  type UpsertSocialConnectionInput,
  isSocialConnectionPlatform,
  supportedSocialConnectionPlatforms
} from './socialConnectionStore.js';
import { buildPlatformTarget } from '../posts/platformTargets.js';
import { buildTikTokConnectionRevision } from '../posts/tikTokDirectSettings.js';
import { lockActiveOwner, runActiveOwnerTransaction, type PrismaOwnerLifecycleTransaction } from '../account/ownerLifecycle.js';
import { retryOwnerSerializationConflict } from '../account/ownerSerializationRetry.js';

type PrismaSocialConnection = {
  id?: string;
  userId: string;
  platform: string;
  postPeerAccountId: string;
  displayName: string | null;
  externalAccountId: string | null;
  connectedAt: Date;
  updatedAt: Date;
};

type SocialConnectionSelect = {
  id: true;
  userId: true;
  platform: true;
  postPeerAccountId: true;
  displayName: true;
  externalAccountId: true;
  connectedAt: true;
  updatedAt: true;
};

type SocialConnectionWriteData = {
  postPeerAccountId: string;
  displayName: string | null;
  externalAccountId: string | null;
};

type SocialConnectionDelegate = {
  findMany: (args: {
    where: {
      userId: string;
      platform?: {
        in: SocialConnectionPlatform[];
      };
    };
    select: SocialConnectionSelect;
  }) => Promise<PrismaSocialConnection[]>;
  findUnique: (args: {
    where: {
      userId_platform: {
        userId: string;
        platform: SocialConnectionPlatform;
      };
    } | {
      platform_externalAccountId: {
        platform: SocialConnectionPlatform;
        externalAccountId: string;
      };
    };
    select: { postPeerAccountId: true } | SocialConnectionSelect;
  }) => Promise<PrismaSocialConnection | { postPeerAccountId: string } | null>;
  upsert: (args: {
    where: {
      userId_platform: {
        userId: string;
        platform: SocialConnectionPlatform;
      };
    };
    update: SocialConnectionWriteData;
    create: SocialConnectionWriteData & {
      userId: string;
      platform: SocialConnectionPlatform;
    };
    select: SocialConnectionSelect;
  }) => Promise<PrismaSocialConnection>;
  deleteMany: (args: {
    where: {
      userId: string;
      platform?: SocialConnectionPlatform;
    };
  }) => Promise<{ count: number }>;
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

type PrismaSocialConnectAttempt = Omit<SocialConnectAttempt, 'expiresAt' | 'platform'> & {
  platform: string;
  expiresAt: Date;
};

type SocialConnectAttemptDelegate = {
  findUnique: (args: { where: { nonceHash: string } | { userId_platform: { userId: string; platform: SocialConnectionPlatform } } }) => Promise<PrismaSocialConnectAttempt | null>;
  upsert: (args: {
    where: { userId_platform: { userId: string; platform: SocialConnectionPlatform } };
    create: PrismaSocialConnectAttempt;
    update: Omit<PrismaSocialConnectAttempt, 'userId' | 'platform'>;
  }) => Promise<PrismaSocialConnectAttempt>;
  deleteMany: (args: { where: { userId: string; platform?: SocialConnectionPlatform; profileId?: string; nonceHash?: string; expiresAt?: { gt: Date } } }) => Promise<{ count: number }>;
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
  postPeerAccountId: true,
  displayName: true,
  externalAccountId: true,
  connectedAt: true,
  updatedAt: true
} satisfies SocialConnectionSelect;

const disconnectedStatus = (platform: SocialConnectionPlatform): SocialConnectionStatus => ({
  platform,
  connected: false
});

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

  return {
    ...(record.id ? { id: record.id } : {}),
    userId: record.userId,
    platform: record.platform,
    postPeerAccountId: record.postPeerAccountId,
    ...(displayName ? { displayName } : {}),
    ...(externalAccountId ? { externalAccountId } : {}),
    connectedAt: record.connectedAt.toISOString(),
    updatedAt: record.updatedAt.toISOString()
  };
};

const mapStatus = (
  platform: SocialConnectionPlatform,
  connection?: SocialConnection
): SocialConnectionStatus => {
  if (!connection) {
    return disconnectedStatus(platform);
  }

  return {
    platform,
    connected: true,
    ...(connection.id ? { connectionId: connection.id } : {}),
    connectionRevision: buildTikTokConnectionRevision({ userId: connection.userId, target: buildPlatformTarget(connection) }),
    displayName: connection.displayName,
    externalAccountId: connection.externalAccountId,
    connectedAt: connection.connectedAt
  };
};

const writeData = ({
  postPeerAccountId,
  displayName,
  externalAccountId
}: UpsertSocialConnectionInput): SocialConnectionWriteData => ({
  postPeerAccountId,
  displayName: normalizeOptionalMetadata(displayName) ?? null,
  externalAccountId: normalizeOptionalMetadata(externalAccountId) ?? null
});

const isUniqueConstraintError = (error: unknown): boolean => {
  if (typeof error !== 'object' || error === null) {
    return false;
  }

  return (error as { code?: unknown }).code === 'P2002';
};

const mapAttempt = (record: PrismaSocialConnectAttempt | null): SocialConnectAttempt | undefined =>
  record && isSocialConnectionPlatform(record.platform)
    ? { ...record, platform: record.platform, expiresAt: record.expiresAt.toISOString(), baselineIntegrationIds: [...record.baselineIntegrationIds] }
    : undefined;

const upsertConnection = async (transaction: PrismaSocialConnectionTransaction, input: UpsertSocialConnectionInput) => {
  const data = writeData(input);
  const record = await transaction.socialConnection.upsert({
    where: { userId_platform: { userId: input.userId, platform: input.platform } },
    update: data,
    create: { userId: input.userId, platform: input.platform, ...data },
    select: socialConnectionSelect
  });
  const connection = mapConnection(record);
  if (!connection) throw new Error('Unsupported social connection platform returned from Prisma');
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
    const records = await prisma.socialConnection.findMany({
      where: {
        userId,
        platform: {
          in: supportedSocialConnectionPlatforms
        }
      },
      select: socialConnectionSelect
    });
    const connectedByPlatform = new Map<SocialConnectionPlatform, SocialConnection>();

    for (const record of records) {
      const connection = mapConnection(record);

      if (connection) {
        connectedByPlatform.set(connection.platform, connection);
      }
    }

    return supportedSocialConnectionPlatforms.map((platform) =>
      mapStatus(platform, connectedByPlatform.get(platform))
    );
  },
  getAccountId: async ({ userId, platform }) => {
    const record = await prisma.socialConnection.findUnique({
      where: {
        userId_platform: {
          userId,
          platform
        }
      },
      select: {
        postPeerAccountId: true
      }
    });

    return record?.postPeerAccountId;
  },
  getConnection: async ({ userId, platform }) => {
    const record = await prisma.socialConnection.findUnique({
      where: {
        userId_platform: {
          userId,
          platform
        }
      },
      select: socialConnectionSelect
    });
    return record && 'platform' in record ? mapConnection(record) : undefined;
  },
  upsert: async (input) => {
    try {
      return await runActiveOwnerTransaction(prisma, input.userId, (transaction) => upsertConnection(transaction, input));
    } catch (error) { return mapAccountConflict(error); }
  },
  reconcileExistingConnection: async (input) => {
    try {
      return await runActiveOwnerTransaction(prisma, input.userId, async (transaction) => {
        const record = await transaction.socialConnection.findUnique({
          where: { userId_platform: { userId: input.userId, platform: input.platform } },
          select: socialConnectionSelect
        });
        const current = record && 'platform' in record ? mapConnection(record) : undefined;
        if (!isExpectedSocialConnection(current, input)) return undefined;
        if (!input.integration) {
          await transaction.socialConnection.deleteMany({ where: { userId: input.userId, platform: input.platform } });
          return undefined;
        }
        return upsertConnection(transaction, { userId: input.userId, platform: input.platform, ...input.integration });
      });
    } catch (error) { return mapAccountConflict(error); }
  },
  disconnect: async ({ userId, platform }) => runActiveOwnerTransaction(prisma, userId, async (transaction) => {
    await transaction.socialConnectAttempt.deleteMany({ where: { userId, platform } });
    const result = await transaction.socialConnection.deleteMany({
      where: { userId, platform }
    });
    return result.count > 0;
  }),
  getDisconnectSnapshot: async ({ userId, platform }) => runActiveOwnerTransaction(prisma, userId, async (transaction) => {
    const where = { userId_platform: { userId, platform } };
    const record = await transaction.socialConnection.findUnique({ where, select: socialConnectionSelect });
    const attempt = await transaction.socialConnectAttempt.findUnique({ where });
    const connection = record && 'platform' in record ? mapConnection(record) : undefined;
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
    const { userId, platform, ...metadata } = input;
    const data = { ...metadata, expiresAt: new Date(input.expiresAt), baselineIntegrationIds: [...input.baselineIntegrationIds] };
    await transaction.socialConnectAttempt.upsert({
      where: { userId_platform: { userId, platform } },
      create: { userId, platform, ...data }, update: data
    });
  }),
  getConnectAttempt: async ({ userId, nonceHash }) => {
    const attempt = mapAttempt(await prisma.socialConnectAttempt.findUnique({ where: { nonceHash } }));
    return attempt?.userId === userId ? attempt : undefined;
  },
  completeConnectAttempt: async (input) => {
    try {
      return await runActiveOwnerTransaction(prisma, input.userId, async (transaction) => {
        const attempt = mapAttempt(await transaction.socialConnectAttempt.findUnique({ where: { nonceHash: input.nonceHash } }));
        if (!isMatchingSocialConnectAttempt(attempt, input)) return undefined;
        const consumed = await transaction.socialConnectAttempt.deleteMany({ where: {
          userId: input.userId, platform: input.platform, profileId: input.profileId,
          nonceHash: input.nonceHash, expiresAt: { gt: new Date(input.now) }
        } });
        if (consumed.count !== 1) return undefined;
        // A uniqueness conflict rolls back the conditional nonce consumption.
        return upsertConnection(transaction, { userId: input.userId, platform: input.platform, ...input.integration });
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
      return record && 'platform' in record ? mapConnection(record) : undefined;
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
          const previous = holderRecord && 'platform' in holderRecord ? mapConnection(holderRecord) : undefined;
          if (!isExpectedSocialConnectionHolder(previous, input.expectedHolder) || previous.userId === input.userId) {
            return { status: 'holder_changed' as const };
          }
          const consumed = await transaction.socialConnectAttempt.deleteMany({ where: {
            userId: input.userId, platform: input.platform, profileId: input.profileId,
            nonceHash: input.nonceHash, expiresAt: { gt: new Date(input.now) }
          } });
          if (consumed.count !== 1) return { status: 'attempt_expired' as const };
          await transaction.socialConnection.deleteMany({ where: { userId: previous.userId, platform: input.platform } });
          await transaction.socialConnectAttempt.deleteMany({ where: { userId: previous.userId, platform: input.platform } });
          // A uniqueness conflict here (another member claims the provider
          // integration id) rolls the whole transfer back.
          const connection = await upsertConnection(transaction, { userId: input.userId, platform: input.platform, ...input.integration });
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
  deleteAllForUser: async (userId) => {
    await prisma.socialConnectionTransfer?.deleteMany({ where: { fromUserId: userId } });
    await prisma.socialConnectionTransfer?.updateMany({ where: { toUserId: userId }, data: { toUserId: null } });
    await prisma.socialConnectAttempt.deleteMany({ where: { userId } });
    await prisma.socialConnection.deleteMany({
      where: {
        userId
      }
    });
    await prisma.postPeerProfile.deleteMany({
      where: {
        userId
      }
    });
  }
});
