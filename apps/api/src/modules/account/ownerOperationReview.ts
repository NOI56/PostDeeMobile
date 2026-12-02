import type { UploadOwnerStatus } from '../uploads/uploadSessionStore.js';

/**
 * Owner operation rows (ManagedOwnerOperation) that started longer ago than
 * this are no longer treated as running work: account deletion stops for an
 * operator's review instead of sealing the account behind them, and the
 * operator script may release them. Nothing releases a row automatically.
 *
 * The longest bounded legitimate lifetime found is a PostPeer publish job:
 * up to three create attempts of 60 s each, then up to 60 status checks two
 * seconds apart, each allowed 60 s (workers/postPeerPublisher.ts), about 66
 * minutes when every request runs to its timeout. A direct TikTok upload ends
 * when TikTok's upload URL expires after one hour; PostProxy requests stop
 * after 30 s, AI captions after 85 s, and an upload completion drains within
 * 120 s. Two hours stays clear of all of them, while a retained row is never
 * released by its own work.
 */
export const staleOwnerOperationMinutes = 120;
const minuteMs = 60_000;

export type StaleOwnerOperations = {
  count: number;
  oldestStartedAt: Date;
  ownerStatus: UploadOwnerStatus;
};

export type StaleOwnerOperationSummary = StaleOwnerOperations & { ownerId: string };

export type StaleOwnerOperationReader = (ownerId: string) => Promise<StaleOwnerOperations | undefined>;

type StaleOwnerOperationRow = { ownerId: string; startedAt: Date; owner: { status: UploadOwnerStatus } };

const staleRowSelect = { ownerId: true, startedAt: true, owner: { select: { status: true } } } as const;

/** The read side of the Prisma ManagedOwnerOperation delegate. */
export type OwnerOperationReviewDelegate = {
  findMany: (input: {
    where: { ownerId?: string; startedAt: { lt: Date } };
    select: typeof staleRowSelect;
    orderBy: { startedAt: 'asc' };
  }) => Promise<StaleOwnerOperationRow[]>;
};

/** Read and release, for the operator script only. */
export type OwnerOperationAdminDelegate = OwnerOperationReviewDelegate & {
  deleteMany: (input: { where: { ownerId: string; startedAt: { lt: Date } } }) => Promise<{ count: number }>;
};

const startedBefore = (now: Date, olderThanMinutes: number) =>
  new Date(now.getTime() - olderThanMinutes * minuteMs);

const readStaleRows = (
  delegate: OwnerOperationReviewDelegate,
  { ownerId, now, olderThanMinutes }: { ownerId?: string; now: Date; olderThanMinutes: number }
) => delegate.findMany({
  where: { ...(ownerId === undefined ? {} : { ownerId }), startedAt: { lt: startedBefore(now, olderThanMinutes) } },
  select: staleRowSelect,
  orderBy: { startedAt: 'asc' }
});

// Rows arrive oldest first, so each owner's first row is its oldest.
const summarize = (rows: StaleOwnerOperationRow[]): StaleOwnerOperationSummary[] => {
  const byOwner = new Map<string, StaleOwnerOperationSummary>();
  for (const row of rows) {
    const existing = byOwner.get(row.ownerId);
    if (existing) existing.count += 1;
    else byOwner.set(row.ownerId, {
      ownerId: row.ownerId, count: 1, oldestStartedAt: row.startedAt, ownerStatus: row.owner.status
    });
  }
  return [...byOwner.values()];
};

/** One owner's operation rows older than the stale threshold, if any. */
export const createStaleOwnerOperationReader = ({
  delegate, now = () => new Date()
}: {
  delegate: OwnerOperationReviewDelegate;
  now?: () => Date;
}): StaleOwnerOperationReader => async (ownerId) => {
  const [summary] = summarize(await readStaleRows(delegate, {
    ownerId, now: now(), olderThanMinutes: staleOwnerOperationMinutes
  }));
  return summary ? { count: summary.count, oldestStartedAt: summary.oldestStartedAt, ownerStatus: summary.ownerStatus } : undefined;
};

/** Every owner holding rows older than `olderThanMinutes`, oldest first. */
export const listStaleOwnerOperations = async (
  delegate: OwnerOperationReviewDelegate,
  { now, olderThanMinutes }: { now: Date; olderThanMinutes: number }
) => summarize(await readStaleRows(delegate, { now, olderThanMinutes }));

/**
 * Deletes only `ownerId`'s rows older than `olderThanMinutes`, never fewer
 * minutes than the stale threshold. Returns how many rows it removed.
 */
export const releaseStaleOwnerOperations = async (
  delegate: OwnerOperationAdminDelegate,
  { ownerId, now, olderThanMinutes }: { ownerId: string; now: Date; olderThanMinutes: number }
) => {
  if (!ownerId || !Number.isInteger(olderThanMinutes) || olderThanMinutes < staleOwnerOperationMinutes) {
    throw new Error(`Release needs an owner and at least ${staleOwnerOperationMinutes} minutes.`);
  }
  const { count } = await delegate.deleteMany({
    where: { ownerId, startedAt: { lt: startedBefore(now, olderThanMinutes) } }
  });
  return count;
};
