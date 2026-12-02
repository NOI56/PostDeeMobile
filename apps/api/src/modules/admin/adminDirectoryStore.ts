// Read side of the advanced member search and the whole-set export. One typed
// Prisma where clause built from the filters (relation filters only, no raw
// SQL), keyset paging on (createdAt desc, id desc) and a capped count.
import type { Prisma, PrismaClient } from '@prisma/client';
import {
  DIRECTORY_EXPORT_BATCH, DIRECTORY_PAGE_SIZE, DIRECTORY_TOTAL_CAP, compareDirectoryRows, directoryBounds, directoryPlatforms,
  encodeDirectoryCursor, matchesDirectoryFilters, type DirectoryCursor, type DirectoryFilters, type DirectoryPlan, type DirectoryRow,
  directoryTrialStatus
} from './adminDirectory.js';
import { readSnapshot } from './adminDataSource.js';
import type { TrialAccess } from './trialAccess.js';

export type DirectorySearchInput = { filters: DirectoryFilters; cursor?: DirectoryCursor; asOf: Date };
export type DirectorySearchResult = { rows: DirectoryRow[]; total: number; totalCapped: boolean; nextCursor?: string; asOf: string };
export type DirectoryExportInput = { filters: DirectoryFilters; asOf: Date; limit: number };
/** tooMany: more than `limit` members match; no rows are returned then. */
export type DirectoryExportResult = { tooMany: true; asOf: string } | { tooMany: false; rows: DirectoryRow[]; asOf: string };
export type DirectorySource = {
  search: (input: DirectorySearchInput) => Promise<DirectorySearchResult>;
  exportRows: (input: DirectoryExportInput) => Promise<DirectoryExportResult>;
};
/** Sizes are injectable for tests only; production uses the spec constants. */
export type DirectorySourceOptions = { pageSize?: number; totalCap?: number; exportBatch?: number };

const sizes = (options: DirectorySourceOptions) => ({ pageSize: options.pageSize ?? DIRECTORY_PAGE_SIZE,
  totalCap: options.totalCap ?? DIRECTORY_TOTAL_CAP, exportBatch: options.exportBatch ?? DIRECTORY_EXPORT_BATCH });
const checkLimit = (limit: number) => {
  if (!Number.isSafeInteger(limit) || limit < 1) throw new Error('Directory export limit must be a positive integer');
};

// The member page row. A member has at most one connection per platform and
// account set, so the platform list per member is small and bounded.
const directorySelect = {
  id: true, email: true, displayName: true, createdAt: true, lastActiveAt: true,
  subscription: { select: { plan: true, status: true, currentPeriodEnd: true } },
  extraAccountSetSubscription: { select: { status: true, periodEnd: true } },
  adminTrialAccess: { select: { userId: true, plan: true, startsAt: true, expiresAt: true, revokedAt: true, version: true } },
  socialConnections: { select: { platform: true } },
  _count: { select: { posts: true, socialConnections: true, adminMemberNotes: true } }
} satisfies Prisma.UserSelect;
type SelectedUser = Prisma.UserGetPayload<{ select: typeof directorySelect }>;

const directoryRowJson = (r: SelectedUser, asOf: Date): DirectoryRow => {
  // paidPlan, paidExpiresAt and trial follow memberJson / trialJson in
  // adminDataSource.ts (not exported there): a purchased plan counts while
  // ACTIVE and its period has not ended; an admin trial never changes it.
  const s = r.subscription;
  const trial: TrialAccess | null = r.adminTrialAccess ? { ...r.adminTrialAccess, plan: r.adminTrialAccess.plan as TrialAccess['plan'],
    startsAt: r.adminTrialAccess.startsAt.toISOString(), expiresAt: r.adminTrialAccess.expiresAt.toISOString(),
    revokedAt: r.adminTrialAccess.revokedAt?.toISOString() ?? null } : null;
  const extra = r.extraAccountSetSubscription;
  const connected = new Set<string>(r.socialConnections.map(c => c.platform));
  return {
    id: r.id, email: r.email, displayName: r.displayName, createdAt: r.createdAt.toISOString(),
    lastActiveAt: r.lastActiveAt?.toISOString() ?? null,
    paidPlan: (s?.status === 'ACTIVE' && (!s.currentPeriodEnd || s.currentPeriodEnd > asOf) ? s.plan : 'BASIC') as DirectoryPlan,
    paidExpiresAt: s?.currentPeriodEnd?.toISOString() ?? null,
    trial, trialStatus: directoryTrialStatus(trial, asOf),
    postCount: r._count.posts, channelCount: r._count.socialConnections,
    // Distinct platforms in the fixed order; future platforms (Shopee, Lazada) are not listed.
    channels: directoryPlatforms.filter(p => connected.has(p)),
    billingProblem: s?.status === 'PAST_DUE' || (extra?.status === 'BILLING_ISSUE' && (!extra.periodEnd || extra.periodEnd > asOf)),
    noteCount: r._count.adminMemberNotes
  };
};

/** The filters as one typed where clause; every set filter is one AND item. */
export const directoryWhere = (filters: DirectoryFilters, asOf: Date): Prisma.UserWhereInput => {
  const and: Prisma.UserWhereInput[] = [];
  const bounds = directoryBounds(filters, asOf);
  if (filters.query) {
    // User input in LIKE patterns: \, % and _ are literal (as literalQuery in adminDataSource.ts).
    const literal = filters.query.replace(/[\\%_]/g, '\\$&');
    and.push({ OR: [{ email: { contains: literal, mode: 'insensitive' } }, { displayName: { contains: literal, mode: 'insensitive' } },
      { id: filters.query }] });
  }
  if (filters.plan) {
    const inForce: Prisma.SubscriptionWhereInput = { status: 'ACTIVE', OR: [{ currentPeriodEnd: null }, { currentPeriodEnd: { gt: asOf } }] };
    and.push(filters.plan === 'BASIC'
      ? { NOT: { subscription: { is: { ...inForce, plan: { not: 'BASIC' } } } } }
      : { subscription: { is: { ...inForce, plan: filters.plan } } });
  }
  if (filters.trial === 'NONE') and.push({ adminTrialAccess: { is: null } });
  if (filters.trial === 'ACTIVE') and.push({ adminTrialAccess: { is: { revokedAt: null, startsAt: { lte: asOf }, expiresAt: { gt: asOf } } } });
  if (filters.trial === 'NOT_STARTED') and.push({ adminTrialAccess: { is: { revokedAt: null, startsAt: { gt: asOf }, expiresAt: { gt: asOf } } } });
  if (filters.trial === 'ENDED') and.push({ adminTrialAccess: { is: { OR: [{ revokedAt: { not: null } }, { expiresAt: { lte: asOf } }] } } });
  if (bounds.signedUpFrom || bounds.signedUpUntil) {
    and.push({ createdAt: { ...(bounds.signedUpFrom ? { gte: bounds.signedUpFrom } : {}), ...(bounds.signedUpUntil ? { lt: bounds.signedUpUntil } : {}) } });
  }
  if (bounds.activeSince) and.push({ lastActiveAt: { gte: bounds.activeSince } });
  // COALESCE(lastActiveAt, createdAt) < cutoff, written as two index-friendly branches.
  if (bounds.inactiveBefore) {
    and.push({ OR: [{ lastActiveAt: { lt: bounds.inactiveBefore } }, { lastActiveAt: null, createdAt: { lt: bounds.inactiveBefore } }] });
  }
  if (filters.channel === 'ANY') and.push({ socialConnections: { some: {} } });
  else if (filters.channel === 'NONE') and.push({ socialConnections: { none: {} } });
  else if (filters.channel) and.push({ socialConnections: { some: { platform: filters.channel } } });
  if (filters.billing === 'PROBLEM') {
    and.push({ OR: [{ subscription: { is: { status: 'PAST_DUE' } } },
      { extraAccountSetSubscription: { is: { status: 'BILLING_ISSUE', OR: [{ periodEnd: null }, { periodEnd: { gt: asOf } }] } } }] });
  }
  if (filters.posts === 'SOME') and.push({ posts: { some: {} } });
  if (filters.posts === 'NONE') and.push({ posts: { none: {} } });
  if (filters.notes === 'SOME') and.push({ adminMemberNotes: { some: {} } });
  return and.length ? { AND: and } : {};
};
const afterCursor = (where: Prisma.UserWhereInput, cursor?: DirectoryCursor): Prisma.UserWhereInput => cursor
  ? { AND: [where, { OR: [{ createdAt: { lt: cursor.time } }, { createdAt: cursor.time, id: { lt: cursor.id } }] }] } : where;
// Served by @@index([createdAt, id]) on User, read backwards: no OFFSET and
// no sort of the whole table, whatever the filters (they become EXISTS checks
// on the userId-keyed relation tables).
const newestFirst: Prisma.UserOrderByWithRelationInput[] = [{ createdAt: 'desc' }, { id: 'desc' }];

export const createPrismaDirectorySource = (prisma: PrismaClient, options: DirectorySourceOptions = {}): DirectorySource => {
  const { pageSize, totalCap, exportBatch } = sizes(options);
  return {
    search: ({ filters, cursor, asOf }) => readSnapshot(prisma, () => asOf, async tx => {
      const where = directoryWhere(filters, asOf);
      const [found, counted] = await Promise.all([
        tx.user.findMany({ where: afterCursor(where, cursor), orderBy: newestFirst, take: pageSize + 1, select: directorySelect }),
        // The total stops at the cap: never counts more than totalCap + 1 rows.
        tx.user.count({ where, take: totalCap + 1 })
      ]);
      const rows = found.slice(0, pageSize).map(r => directoryRowJson(r, asOf));
      return { rows, total: Math.min(counted, totalCap), totalCapped: counted > totalCap,
        ...(found.length > pageSize ? { nextCursor: encodeDirectoryCursor(rows[pageSize - 1]) } : {}), asOf: asOf.toISOString() };
    }),
    // Keyset batches, each its own read-only snapshot with the same asOf, so
    // no transaction stays open for the whole export. Stops as soon as more
    // than `limit` rows are seen.
    exportRows: async ({ filters, asOf, limit }) => {
      checkLimit(limit);
      const where = directoryWhere(filters, asOf);
      // A set that is already too large is refused after one capped count, not
      // after reading `limit` rows in batches (about 35 s on 200,000 members).
      const counted = await readSnapshot(prisma, () => asOf, tx => tx.user.count({ where, take: limit + 1 }));
      if (counted > limit) return { tooMany: true, asOf: asOf.toISOString() };
      const rows: DirectoryRow[] = [];
      let cursor: DirectoryCursor | undefined;
      for (;;) {
        const take = Math.min(exportBatch, limit + 1 - rows.length);
        const batch = await readSnapshot(prisma, () => asOf, tx =>
          tx.user.findMany({ where: afterCursor(where, cursor), orderBy: newestFirst, take, select: directorySelect }));
        rows.push(...batch.map(r => directoryRowJson(r, asOf)));
        if (rows.length > limit) return { tooMany: true, asOf: asOf.toISOString() };
        if (batch.length < take) return { tooMany: false, rows, asOf: asOf.toISOString() };
        const last = batch[batch.length - 1];
        cursor = { time: last.createdAt, id: last.id };
      }
    }
  };
};

/** Preview and tests: rows as of asOf, filtered with matchesDirectoryFilters. */
export const createMemoryDirectorySource = (source: DirectoryRow[] | ((asOf: Date) => DirectoryRow[]),
  options: DirectorySourceOptions = {}): DirectorySource => {
  const { pageSize, totalCap } = sizes(options);
  const matching = (filters: DirectoryFilters, asOf: Date) => structuredClone(typeof source === 'function' ? source(asOf) : source)
    .filter(row => matchesDirectoryFilters(row, filters, asOf)).sort(compareDirectoryRows);
  return {
    search: async ({ filters, cursor, asOf }) => {
      const all = matching(filters, asOf);
      const after = cursor ? all.filter(r => {
        const created = Date.parse(r.createdAt);
        return created < cursor.time.getTime() || (created === cursor.time.getTime() && r.id < cursor.id);
      }) : all;
      const rows = after.slice(0, pageSize);
      return { rows, total: Math.min(all.length, totalCap), totalCapped: all.length > totalCap,
        ...(after.length > pageSize ? { nextCursor: encodeDirectoryCursor(rows[pageSize - 1]) } : {}), asOf: asOf.toISOString() };
    },
    exportRows: async ({ filters, asOf, limit }) => {
      checkLimit(limit);
      const rows = matching(filters, asOf);
      return rows.length > limit ? { tooMany: true, asOf: asOf.toISOString() } : { tooMany: false, rows, asOf: asOf.toISOString() };
    }
  };
};
