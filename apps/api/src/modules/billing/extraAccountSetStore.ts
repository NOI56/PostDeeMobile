import type { RunWithActiveOwner } from '../account/ownerOperationQueue.js';

/**
 * Paid extra account sets: one row per member, kept after the add-on ends.
 * Written only from a fresh RevenueCat subscriber read (webhook, transfer,
 * resync, refresh), under the member's own event marker, never the plan's
 * User.lastRevenueCatEvent* marker.
 */
export type ExtraAccountSetStatus = 'ACTIVE' | 'BILLING_ISSUE' | 'EXPIRED';

export const isExtraAccountSetStatus = (value: unknown): value is ExtraAccountSetStatus =>
  value === 'ACTIVE' || value === 'BILLING_ISSUE' || value === 'EXPIRED';

// What RevenueCat reports for the member's extra-sets subscription: the
// active product, or (EXPIRED) the most recently ended one.
export type ExtraAccountSetState = {
  productId: string;
  boughtSets: number;
  status: ExtraAccountSetStatus;
  // Access end including any grace period; null = no end reported (still
  // counted, and logged when read).
  periodEnd: string | null;
  willRenew: boolean;
  // A billing problem the member did not cancel (store billing retry, grace,
  // account hold). On an EXPIRED row: the add-on ended because of it.
  billingIssue: boolean;
  // Bought sets of another active extra-sets product that continue after
  // this one ends (two side by side, seen on the Test Store); usually 0.
  continuingSets: number;
  store: string;
  environment: string;
};

export type ExtraAccountSetSubscription = ExtraAccountSetState & {
  userId: string;
  // The last drop in bought sets, for cleanup rule 4: the quantity before it
  // and when access to the dropped sets ended. Cleared once the quantity is
  // back (or a new subscription starts after an end).
  lapsedFromSets: number | null;
  lapsedAt: string | null;
  updatedAt: string;
};

export type ApplyExtraAccountSetSnapshotInput = {
  userId: string;
  eventId: string;
  // When RevenueCat was read; later reads win.
  eventTimestampMs: number;
  // null: RevenueCat lists no extra-sets subscription for the member at all.
  state: ExtraAccountSetState | null;
};

export type ApplyExtraAccountSetSnapshotResult = {
  applied: boolean;
  subscription: ExtraAccountSetSubscription | null;
};

export type ExtraAccountSetStore = {
  read: (userId: string) => Promise<ExtraAccountSetSubscription | undefined>;
  applySnapshot: (input: ApplyExtraAccountSetSnapshotInput) => Promise<ApplyExtraAccountSetSnapshotResult>;
  // Memory store only; the Prisma row cascades from User.
  deleteAllForUser?: (userId: string) => Promise<void>;
};

// Bought sets the store still counts: not expired and before the access end.
// `renewalGraceMs` (scheduled publishing only, see
// scheduledPublishRenewalGraceMs): an ACTIVE add-on that will renew still
// counts for that long past its access end, until RevenueCat's late renewal
// read arrives. No grace once renewal is off, billing failed or it expired.
export const readPaidExtraAccountSets = (
  subscription: Pick<ExtraAccountSetState, 'boughtSets' | 'status' | 'periodEnd'> &
    Partial<Pick<ExtraAccountSetState, 'willRenew'>> | null | undefined,
  nowMs: number,
  renewalGraceMs = 0
) => {
  if (!subscription || subscription.status === 'EXPIRED') return 0;
  if (subscription.periodEnd !== null) {
    const endMs = Date.parse(subscription.periodEnd);
    const graceMs = subscription.status === 'ACTIVE' && subscription.willRenew === true ? Math.max(0, renewalGraceMs) : 0;
    if (!Number.isFinite(endMs) || endMs + graceMs <= nowMs) return 0;
  }
  return Math.max(0, Math.floor(subscription.boughtSets));
};

type StoredMarker = { lastEventId: string | null; lastEventTimestampMs: number | null };

export type ExtraAccountSetWrite = ExtraAccountSetState & {
  lapsedFromSets: number | null;
  lapsedAt: string | null;
  lastEventId: string;
  lastEventTimestampMs: number;
};

/**
 * The row a fresh read writes, shared by both stores. Undefined when nothing
 * changes: a stale or repeated read (the marker), or no subscription at all
 * and no row yet.
 */
export const planExtraAccountSetWrite = (
  existing: (ExtraAccountSetSubscription & StoredMarker) | undefined,
  input: ApplyExtraAccountSetSnapshotInput
): ExtraAccountSetWrite | undefined => {
  if (existing && (existing.lastEventId === input.eventId ||
    (existing.lastEventTimestampMs !== null && input.eventTimestampMs <= existing.lastEventTimestampMs))) {
    return undefined;
  }
  const state: ExtraAccountSetState | undefined = input.state ?? (existing ? {
    productId: existing.productId, boughtSets: existing.boughtSets, status: 'EXPIRED', periodEnd: existing.periodEnd,
    willRenew: false, billingIssue: false, continuingSets: 0, store: existing.store, environment: existing.environment
  } : undefined);
  if (!state) return undefined;
  // Quantities counted by the stored row and by this read. A row whose access
  // end passed without an event still counted until now: the drop is recorded
  // here, at that access end.
  const counted = (row: Pick<ExtraAccountSetState, 'status' | 'boughtSets'>) =>
    row.status === 'EXPIRED' ? 0 : Math.max(0, row.boughtSets);
  const before = existing ? counted(existing) : 0;
  const after = counted(state);
  const observedAt = new Date(input.eventTimestampMs).toISOString();
  let lapsedFromSets = existing?.lapsedFromSets ?? null;
  let lapsedAt = existing?.lapsedAt ?? null;
  if (after < before) {
    // The last drop: the quantity before it, and when access to the dropped
    // sets ended (the stored access end when it already passed, as at a
    // renewal with a lower quantity or a late expiry; else now, as at a
    // refund). Sets of an earlier drop stay locked and follow rule 2.
    const previousEndMs = existing?.periodEnd ? Date.parse(existing.periodEnd) : Number.NaN;
    lapsedFromSets = before;
    lapsedAt = Number.isFinite(previousEndMs) && previousEndMs < input.eventTimestampMs
      ? new Date(previousEndMs).toISOString() : observedAt;
  } else if ((existing?.status === 'EXPIRED' && state.status !== 'EXPIRED') ||
    (lapsedFromSets !== null && after >= lapsedFromSets)) {
    // A new subscription after an end, or the quantity is back.
    lapsedFromSets = null;
    lapsedAt = null;
  }
  return {
    ...state,
    lapsedFromSets,
    lapsedAt,
    lastEventId: input.eventId,
    lastEventTimestampMs: input.eventTimestampMs
  };
};

export const createInMemoryExtraAccountSetStore = ({
  runWithActiveOwner = async (_ownerId, operation) => operation(),
  now = () => new Date().toISOString()
}: {
  runWithActiveOwner?: RunWithActiveOwner;
  now?: () => string;
} = {}): ExtraAccountSetStore => {
  const rows = new Map<string, ExtraAccountSetSubscription & StoredMarker>();
  const publicRow = ({ lastEventId: _id, lastEventTimestampMs: _ms, ...row }: ExtraAccountSetSubscription & StoredMarker) =>
    ({ ...row });
  return {
    read: async (userId) => {
      const row = rows.get(userId);
      return row ? publicRow(row) : undefined;
    },
    applySnapshot: (input) => runWithActiveOwner(input.userId, async () => {
      const existing = rows.get(input.userId);
      const write = planExtraAccountSetWrite(existing, input);
      if (!write) return { applied: false, subscription: existing ? publicRow(existing) : null };
      const row = { ...write, userId: input.userId, updatedAt: now() };
      rows.set(input.userId, row);
      return { applied: true, subscription: publicRow(row) };
    }),
    deleteAllForUser: async (userId) => {
      rows.delete(userId);
    }
  };
};
