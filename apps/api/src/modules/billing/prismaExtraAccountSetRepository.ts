import { runActiveOwnerTransaction, type PrismaOwnerLifecycleTransaction } from '../account/ownerLifecycle.js';
import {
  isExtraAccountSetStatus,
  planExtraAccountSetWrite,
  type ExtraAccountSetStore,
  type ExtraAccountSetSubscription
} from './extraAccountSetStore.js';

type ExtraAccountSetRow = {
  userId: string;
  productId: string;
  boughtSets: number;
  status: string;
  periodEnd: Date | null;
  willRenew: boolean;
  billingIssue: boolean;
  continuingSets: number;
  store: string;
  environment: string;
  lapsedFromSets: number | null;
  lapsedAt: Date | null;
  lastEventId: string | null;
  lastEventTimestampMs: bigint | null;
  updatedAt: Date;
};

type ExtraAccountSetRowData = Omit<ExtraAccountSetRow, 'userId' | 'updatedAt'>;

type ExtraAccountSetDelegate = {
  findUnique: (args: { where: { userId: string } }) => Promise<ExtraAccountSetRow | null>;
  upsert: (args: {
    where: { userId: string };
    create: ExtraAccountSetRowData & { userId: string };
    update: ExtraAccountSetRowData;
  }) => Promise<ExtraAccountSetRow>;
};

type PrismaExtraAccountSetTransaction = PrismaOwnerLifecycleTransaction & {
  extraAccountSetSubscription: ExtraAccountSetDelegate;
  user: { findUnique: (args: { where: { id: string }; select: { id: true } }) => Promise<{ id: string } | null> };
};

export type PrismaExtraAccountSetClient = Pick<PrismaExtraAccountSetTransaction, 'extraAccountSetSubscription'> & {
  $transaction: <T>(
    action: (transaction: PrismaExtraAccountSetTransaction) => Promise<T>,
    options: { isolationLevel: 'Serializable'; maxWait: number; timeout: number }
  ) => Promise<T>;
};

const mapRow = (row: ExtraAccountSetRow): ExtraAccountSetSubscription & {
  lastEventId: string | null; lastEventTimestampMs: number | null;
} => ({
  userId: row.userId,
  productId: row.productId,
  boughtSets: row.boughtSets,
  // An unknown stored status never counts.
  status: isExtraAccountSetStatus(row.status) ? row.status : 'EXPIRED',
  periodEnd: row.periodEnd ? row.periodEnd.toISOString() : null,
  willRenew: row.willRenew,
  billingIssue: row.billingIssue,
  continuingSets: row.continuingSets,
  store: row.store,
  environment: row.environment,
  lapsedFromSets: row.lapsedFromSets,
  lapsedAt: row.lapsedAt ? row.lapsedAt.toISOString() : null,
  updatedAt: row.updatedAt.toISOString(),
  lastEventId: row.lastEventId,
  lastEventTimestampMs: row.lastEventTimestampMs === null ? null : Number(row.lastEventTimestampMs)
});

const publicRow = ({ lastEventId: _id, lastEventTimestampMs: _ms, ...row }: ReturnType<typeof mapRow>) => row;

export const createPrismaExtraAccountSetRepository = ({
  prisma
}: {
  prisma: PrismaExtraAccountSetClient;
}): ExtraAccountSetStore => ({
  read: async (userId) => {
    const row = await prisma.extraAccountSetSubscription.findUnique({ where: { userId } });
    return row ? publicRow(mapRow(row)) : undefined;
  },
  // Inside the owner transaction: the active-owner fence, then the marker.
  applySnapshot: (input) => runActiveOwnerTransaction(prisma, input.userId, async (transaction) => {
    if (!(await transaction.user.findUnique({ where: { id: input.userId }, select: { id: true } }))) {
      return { applied: false, subscription: null };
    }
    const stored = await transaction.extraAccountSetSubscription.findUnique({ where: { userId: input.userId } });
    const existing = stored ? mapRow(stored) : undefined;
    const write = planExtraAccountSetWrite(existing, input);
    if (!write) return { applied: false, subscription: existing ? publicRow(existing) : null };
    const data: ExtraAccountSetRowData = {
      productId: write.productId,
      boughtSets: write.boughtSets,
      status: write.status,
      periodEnd: write.periodEnd ? new Date(write.periodEnd) : null,
      willRenew: write.willRenew,
      billingIssue: write.billingIssue,
      continuingSets: write.continuingSets,
      store: write.store,
      environment: write.environment,
      lapsedFromSets: write.lapsedFromSets,
      lapsedAt: write.lapsedAt ? new Date(write.lapsedAt) : null,
      lastEventId: write.lastEventId,
      lastEventTimestampMs: BigInt(write.lastEventTimestampMs)
    };
    const row = await transaction.extraAccountSetSubscription.upsert({
      where: { userId: input.userId },
      create: { userId: input.userId, ...data },
      update: data
    });
    return { applied: true, subscription: publicRow(mapRow(row)) };
  })
});
