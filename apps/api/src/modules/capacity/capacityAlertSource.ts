// Capacity alerts: the measured numbers (platform deliveries per channel and
// publishing provider) and the store of the last team push per check. Prisma
// and memory versions. The checks themselves are built in capacityAlerts.ts.
import { Prisma, type PrismaClient } from '@prisma/client';
import { readSnapshot } from '../admin/adminDataSource.js';
import {
  capacityPlatforms, emptyCapacityMeasures,
  type CapacityAlertLevel, type CapacityAlertRecord, type CapacityMeasures, type CapacityPlatform
} from './capacityAlerts.js';
import { isPlatformLimitFailure } from './platformLimitFailure.js';

export type CapacityAlertSource = { read: (asOf: Date) => Promise<CapacityMeasures> };

export const startOfUtcMonth = (at: Date) => new Date(Date.UTC(at.getUTCFullYear(), at.getUTCMonth(), 1));
const windowMs = 24 * 60 * 60_000;

/** Zeros unless numbers are given: the answer without a database. */
export const createMemoryCapacityAlertSource = (measures?: CapacityMeasures | ((asOf: Date) => CapacityMeasures)): CapacityAlertSource => ({
  read: async asOf => structuredClone(typeof measures === 'function' ? measures(asOf) : measures ?? emptyCapacityMeasures())
});

const invalid = (what: string) => new Error(`Capacity read returned an invalid ${what}`);
const count = (value: unknown) => {
  const parsed = Number(value ?? 0);
  if (!Number.isSafeInteger(parsed) || parsed < 0) throw invalid('number');
  return parsed;
};
const isCapacityPlatform = (value: unknown): value is CapacityPlatform => capacityPlatforms.includes(value as CapacityPlatform);

// Cheap first pass in SQL; isPlatformLimitFailure decides. Every word the
// matcher looks for contains one of these.
const limitWordPatterns = ['%quota%', '%limit%', '%too%many%', '%429%', '%exceeded the number of videos%'];
const limitGroupsRead = 1000;

// Counting follows the health page's delivery query (adminHealthStore.ts):
// a PUBLISHED row by COALESCE(publishedAt, updatedAt), a FAILED row by
// updatedAt, both inside (from, asOf]. Accepted rows still in flight are not
// counted until they end. Provider is the post's publishProvider: POSTPROXY
// is the paid plans' publisher; the free plan's publisher writes no value
// (NULL), and POSTPEER is read the same way in case it is ever written.
// Any other value counts only in the all-provider numbers. Shopee and Lazada
// rows (future targets) are left out. Indexes: PlatformPublish (status,
// publishedAt) and (status, updatedAt); the month part reads up to a month of
// finished rows, joined to Post by its primary key.
export const createPrismaCapacityAlertSource = (prisma: PrismaClient): CapacityAlertSource => ({
  read: asOf => readSnapshot(prisma, () => asOf, async tx => {
    const utc = (date: Date) => Prisma.sql`timezone('UTC', ${date}::timestamptz)`;
    const at = utc(asOf);
    const from24Date = new Date(asOf.getTime() - windowMs);
    const monthStartDate = startOfUtcMonth(asOf);
    const from24 = utc(from24Date);
    const monthStart = utc(monthStartDate);
    const from = utc(new Date(Math.min(from24Date.getTime(), monthStartDate.getTime())));
    const endedAt = Prisma.sql`CASE WHEN d.status = 'PUBLISHED' THEN COALESCE(d."publishedAt", d."updatedAt") ELSE d."updatedAt" END`;
    const free = Prisma.sql`(p."publishProvider" IS NULL OR p."publishProvider" = 'POSTPEER')`;
    const deliveries = tx.$queryRaw<{ platform: unknown; published: unknown; failed: unknown; paid: unknown; free: unknown; freeMonth: unknown }[]>(Prisma.sql`
      SELECT d.platform::text AS platform,
        count(*) FILTER (WHERE d.status = 'PUBLISHED' AND ${endedAt} > ${from24}) AS published,
        count(*) FILTER (WHERE d.status = 'FAILED' AND ${endedAt} > ${from24}) AS failed,
        count(*) FILTER (WHERE ${endedAt} > ${from24} AND p."publishProvider" = 'POSTPROXY') AS paid,
        count(*) FILTER (WHERE ${endedAt} > ${from24} AND ${free}) AS free,
        count(*) FILTER (WHERE ${endedAt} >= ${monthStart} AND ${free}) AS "freeMonth"
      FROM "PlatformPublish" d JOIN "Post" p ON p.id = d."postId"
      WHERE (d.status = 'PUBLISHED' AND d."publishedAt" >= ${from} AND d."publishedAt" <= ${at})
        OR (d.status = 'PUBLISHED' AND d."publishedAt" IS NULL AND d."updatedAt" >= ${from} AND d."updatedAt" <= ${at})
        OR (d.status = 'FAILED' AND d."updatedAt" >= ${from} AND d."updatedAt" <= ${at})
      GROUP BY d.platform`);
    // Failures of the last 24 hours whose stored detail may name a limit,
    // grouped by text. More than limitGroupsRead different texts can only
    // under-count, and any one is enough for the alert.
    const limitCandidates = tx.$queryRaw<{ platform: unknown; errorMessage: string | null; providerLastError: string | null; n: unknown }[]>(Prisma.sql`
      SELECT d.platform::text AS platform, d."errorMessage", d."providerLastError", count(*) AS n
      FROM "PlatformPublish" d
      WHERE d.status = 'FAILED' AND d."updatedAt" > ${from24} AND d."updatedAt" <= ${at}
        AND (d."errorMessage" ILIKE ANY (${limitWordPatterns}::text[]) OR d."providerLastError" ILIKE ANY (${limitWordPatterns}::text[]))
      GROUP BY d.platform, d."errorMessage", d."providerLastError"
      LIMIT ${limitGroupsRead}`);
    const [deliveryRows, limitRows] = await Promise.all([deliveries, limitCandidates]);
    const measures = emptyCapacityMeasures();
    for (const row of deliveryRows) {
      if (!isCapacityPlatform(row.platform)) continue;
      const m = measures.platforms[row.platform];
      m.published = count(row.published);
      m.failed = count(row.failed);
      m.paid = count(row.paid);
      m.free = count(row.free);
      measures.freeDeliveriesThisMonth += count(row.freeMonth);
    }
    for (const row of limitRows) {
      if (!isCapacityPlatform(row.platform)) continue;
      if (isPlatformLimitFailure({ platform: row.platform, errorMessage: row.errorMessage, providerLastError: row.providerLastError })) {
        measures.platforms[row.platform].limitFailures += count(row.n);
      }
    }
    return measures;
  })
});

// ---- The last push per check (AdminCapacityAlert)
export type CapacityAlertClaim = {
  checkId: string;
  level: CapacityAlertLevel;
  value: number;
  sentAt: Date;
  /** The record the decision was made from; null when the check was never pushed. */
  previous: { level: CapacityAlertLevel; lastSentAt: string } | null;
};
export type CapacityAlertStore = {
  list: () => Promise<CapacityAlertRecord[]>;
  /**
   * Records a push before it is sent. False when the record changed since
   * `previous` was read (another API instance, such as the old one during a
   * deploy, already claimed it): the caller then does not push.
   */
  claim: (input: CapacityAlertClaim) => Promise<boolean>;
};

const maxStoredValue = 2_147_483_647;
const storedValue = (value: number) => Math.min(maxStoredValue, Math.max(0, Math.trunc(value)));
const alertLevel = (value: unknown): CapacityAlertLevel => {
  if (value !== 'WATCH' && value !== 'PROBLEM') throw invalid('alert level');
  return value;
};

export const createMemoryCapacityAlertStore = ({ now = () => new Date() }: { now?: () => Date } = {}): CapacityAlertStore => {
  const rows = new Map<string, CapacityAlertRecord>();
  return {
    list: async () => [...rows.values()].map(row => structuredClone(row)),
    claim: async ({ checkId, level, value, sentAt, previous }) => {
      const row = rows.get(checkId);
      const matches = previous === null ? row === undefined
        : row !== undefined && row.level === previous.level && row.lastSentAt === previous.lastSentAt;
      if (!matches) return false;
      rows.set(checkId, { checkId, level, value: storedValue(value), lastSentAt: sentAt.toISOString(), updatedAt: now().toISOString() });
      return true;
    }
  };
};

// A claim is one atomic statement: the first push of a check is an INSERT
// that only one caller completes (the other gets P2002); a later push is an
// UPDATE ... WHERE level and lastSentAt still equal what was read, which
// PostgreSQL re-checks after waiting for another writer's row lock.
export const createPrismaCapacityAlertStore = (prisma: Pick<PrismaClient, 'adminCapacityAlert'>,
  now: () => Date = () => new Date()): CapacityAlertStore => ({
  list: async () => (await prisma.adminCapacityAlert.findMany({ orderBy: { checkId: 'asc' } })).map(row => ({
    checkId: row.checkId, level: alertLevel(row.level), value: row.value,
    lastSentAt: row.lastSentAt.toISOString(), updatedAt: row.updatedAt.toISOString()
  })),
  claim: async ({ checkId, level, value, sentAt, previous }) => {
    const data = { level, value: storedValue(value), lastSentAt: sentAt, updatedAt: now() };
    if (previous === null) {
      try {
        await prisma.adminCapacityAlert.create({ data: { checkId, ...data } });
        return true;
      } catch (error) {
        if (error instanceof Prisma.PrismaClientKnownRequestError && error.code === 'P2002') return false;
        throw error;
      }
    }
    const { count: updated } = await prisma.adminCapacityAlert.updateMany({
      where: { checkId, level: previous.level, lastSentAt: new Date(previous.lastSentAt) }, data
    });
    return updated === 1;
  }
});
