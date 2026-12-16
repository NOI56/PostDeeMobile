// Storage for the admin cost and profit page: the owner-typed settings (one
// row, optimistic version) and the per-member usage read for a UTC month.
import { Prisma, type PrismaClient } from '@prisma/client';
import { cloneCostSettings, defaultCostSettings, readCostSettings, type CostPlan, type CostSettings, type CostUsageRow } from './adminCosts.js';
import { readSnapshot } from './adminDataSource.js';
import { AdminError } from './trialAccess.js';

export type CostSettingsState = { settings: CostSettings; saved: boolean; version: number; updatedAt: string | null };
export type AdminCostSettingsStore = {
  read: () => Promise<CostSettingsState>;
  /** expectedVersion must equal the stored version (0 when nothing is stored), else ADMIN_COSTS_CHANGED. */
  save: (input: { expectedVersion: number; settings: CostSettings; actorId: string }) => Promise<CostSettingsState>;
};
export type CostUsageWindow = { from: Date; until: Date };
export type AdminCostUsageSource = {
  read: (window: CostUsageWindow, asOf: Date) => Promise<{ rows: CostUsageRow[]; asOf: string }>;
};
type StoredRow = { settings: unknown; version: number; updatedAt: Date };

const settingsId = 'global';
const changed = () => new AdminError('ADMIN_COSTS_CHANGED', 409);
// A stored row that no longer validates counts as "not saved" (starting
// values), but keeps its version so the next save can replace it.
export const readStoredCostSettings = (row: StoredRow | null): CostSettingsState => {
  if (!row) return { settings: cloneCostSettings(defaultCostSettings), saved: false, version: 0, updatedAt: null };
  try {
    return { settings: readCostSettings(row.settings), saved: true, version: row.version, updatedAt: row.updatedAt.toISOString() };
  } catch {
    return { settings: cloneCostSettings(defaultCostSettings), saved: false, version: row.version, updatedAt: null };
  }
};

export const createMemoryCostSettingsStore = ({ now = () => new Date(), initial = null }:
  { now?: () => Date; initial?: (StoredRow & { updatedBy: string }) | null } = {}): AdminCostSettingsStore => {
  let row: (StoredRow & { updatedBy: string }) | null = initial ? structuredClone(initial) : null;
  return {
    read: async () => readStoredCostSettings(row ? structuredClone(row) : null),
    save: async ({ expectedVersion, settings, actorId }) => {
      if ((row?.version ?? 0) !== expectedVersion) throw changed();
      row = { settings: structuredClone(settings), version: expectedVersion + 1, updatedBy: actorId, updatedAt: now() };
      return readStoredCostSettings(structuredClone(row));
    }
  };
};

// Each save is one atomic statement, so two concurrent saves with the same
// expectedVersion cannot both win: the first write is an INSERT that the
// primary key lets only one caller complete (the other gets P2002), and
// later writes are UPDATE ... WHERE version = expectedVersion, which
// PostgreSQL re-checks after waiting for the other writer's row lock, so the
// loser updates 0 rows. Both losers answer ADMIN_COSTS_CHANGED.
export const createPrismaCostSettingsStore = (prisma: Pick<PrismaClient, 'adminCostSetting'>,
  now: () => Date = () => new Date()): AdminCostSettingsStore => ({
  read: async () => readStoredCostSettings(await prisma.adminCostSetting.findUnique({ where: { id: settingsId } })),
  save: async ({ expectedVersion, settings, actorId }) => {
    const data = { settings: settings as unknown as Prisma.InputJsonValue, version: expectedVersion + 1, updatedBy: actorId, updatedAt: now() };
    if (expectedVersion === 0) {
      try {
        await prisma.adminCostSetting.create({ data: { id: settingsId, ...data } });
      } catch (error) {
        if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === 'P2002') throw changed();
        throw error;
      }
    } else {
      const { count } = await prisma.adminCostSetting.updateMany({ where: { id: settingsId, version: expectedVersion }, data });
      if (count !== 1) throw changed();
    }
    return readStoredCostSettings({ settings, version: data.version, updatedAt: data.updatedAt });
  }
});

export const createMemoryCostUsageSource = (rows: CostUsageRow[] | ((window: CostUsageWindow, asOf: Date) => CostUsageRow[])): AdminCostUsageSource => ({
  read: async (window, asOf) => ({ rows: structuredClone(typeof rows === 'function' ? rows(window, asOf) : rows), asOf: asOf.toISOString() })
});

type RawUsageRow = Omit<CostUsageRow, 'plan'> & { plan: string };
const plans: readonly string[] = ['BASIC', 'STARTER', 'PRO', 'BUSINESS'];
const count = (value: unknown) => {
  const parsed = Number(value ?? 0);
  if (!Number.isFinite(parsed) || parsed < 0) throw new Error('Cost usage read returned an invalid number');
  return parsed;
};

// One read-only snapshot with one grouped query. Members are every User row
// created before the window's end. Prisma DateTime columns are UTC timestamps
// without a zone, so every bound is converted explicitly and the result never
// depends on the database session or API host time zone.
// ManagedUploadSession.ownerId is the authenticated user's id (uploadRoutes
// passes authUser.id), which is User.id, so uploads join on User.id.
export const createPrismaCostUsageSource = (prisma: PrismaClient): AdminCostUsageSource => ({
  read: (window, asOf) => readSnapshot(prisma, () => asOf, async tx => {
    const from = Prisma.sql`timezone('UTC', ${window.from}::timestamptz)`;
    const until = Prisma.sql`timezone('UTC', ${window.until}::timestamptz)`;
    const at = Prisma.sql`timezone('UTC', ${asOf}::timestamptz)`;
    const rows = await tx.$queryRaw<RawUsageRow[]>(Prisma.sql`
      WITH members AS MATERIALIZED (
        SELECT u.id AS "userId", u.email, u."displayName", u."lastActiveAt",
          CASE WHEN s.status = 'ACTIVE' AND (s."currentPeriodEnd" IS NULL OR s."currentPeriodEnd" > ${at})
            THEN s.plan::text ELSE 'BASIC' END AS plan
        FROM "User" u
        LEFT JOIN "Subscription" s ON s."userId" = u.id
        WHERE u."createdAt" < ${until}
      ), groups AS (
        SELECT g."userId", count(*) AS n FROM "PostProxyProfileGroup" g GROUP BY g."userId"
      ), extra_sets AS (
        SELECT e."userId", e."boughtSets" AS n FROM "ExtraAccountSetSubscription" e
        WHERE e.status = 'ACTIVE' AND (e."periodEnd" IS NULL OR e."periodEnd" > ${at})
      ), captions AS (
        SELECT a."userId", count(*) AS n FROM "RealClipCaptionUsage" a
        WHERE a."createdAt" >= ${from} AND a."createdAt" < ${until} GROUP BY a."userId"
      ), posts AS (
        SELECT DISTINCT p."userId" FROM "Post" p WHERE p."createdAt" >= ${from} AND p."createdAt" < ${until}
      ), deliveries AS (
        SELECT p."userId",
          -- Reminder posts (posted by the member) cost no provider delivery.
          count(*) FILTER (WHERE p."publishProvider" IS DISTINCT FROM 'POSTPROXY'
            AND p."publishProvider" IS DISTINCT FROM 'REMINDER') AS free,
          count(*) FILTER (WHERE p."publishProvider" = 'POSTPROXY') AS paid
        FROM "PlatformPublish" d JOIN "Post" p ON p.id = d."postId"
        WHERE d.status = 'PUBLISHED' AND d."createdAt" >= ${from} AND d."createdAt" < ${until}
        GROUP BY p."userId"
      ), uploads AS (
        SELECT s."ownerId" AS "userId", count(*) AS n, sum(s."sizeBytes") AS bytes FROM "ManagedUploadSession" s
        WHERE s.status = 'COMPLETED' AND s."createdAt" >= ${from} AND s."createdAt" < ${until} GROUP BY s."ownerId"
      ), bot AS (
        SELECT m."userId", count(*) AS n FROM "SupportMessage" m
        WHERE m.sender = 'BOT' AND m."createdAt" >= ${from} AND m."createdAt" < ${until} GROUP BY m."userId"
      )
      SELECT m."userId", m.email, m."displayName", m.plan,
        ((m."lastActiveAt" >= ${from} AND m."lastActiveAt" < ${until}) IS TRUE OR p."userId" IS NOT NULL
          OR c."userId" IS NOT NULL OR up."userId" IS NOT NULL) AS active,
        COALESCE(g.n, 0)::int AS groups, COALESCE(x.n, 0)::int AS "extraSets", COALESCE(c.n, 0)::int AS "captionCredits",
        COALESCE(d.free, 0)::int AS "freeDeliveries", COALESCE(d.paid, 0)::int AS "paidDeliveries",
        COALESCE(up.bytes, 0)::float8 AS "uploadBytes", COALESCE(b.n, 0)::int AS "botReplies"
      FROM members m
      LEFT JOIN groups g ON g."userId" = m."userId"
      LEFT JOIN extra_sets x ON x."userId" = m."userId"
      LEFT JOIN captions c ON c."userId" = m."userId"
      LEFT JOIN posts p ON p."userId" = m."userId"
      LEFT JOIN deliveries d ON d."userId" = m."userId"
      LEFT JOIN uploads up ON up."userId" = m."userId"
      LEFT JOIN bot b ON b."userId" = m."userId"
      ORDER BY m."userId" ASC
    `);
    return { asOf: asOf.toISOString(), rows: rows.map(r => {
      if (!plans.includes(r.plan)) throw new Error('Cost usage read returned an unknown plan');
      return { userId: r.userId, email: r.email, displayName: r.displayName ?? null, plan: r.plan as CostPlan, active: r.active === true,
        groups: count(r.groups), extraSets: count(r.extraSets), captionCredits: count(r.captionCredits),
        freeDeliveries: count(r.freeDeliveries), paidDeliveries: count(r.paidDeliveries), uploadBytes: count(r.uploadBytes),
        botReplies: count(r.botReplies) };
    }) };
  })
});
