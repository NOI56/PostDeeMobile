// Raw facts for the admin system health page, read from PostDee's own
// database in one read-only snapshot. Every query is bounded above by asOf
// (rows that did not exist yet are left out) and runs on an index range, except
// where a comment says otherwise. Conditions follow the writers:
// - scheduled: the in-process scheduler sends QUEUED posts without a provider
//   (PostStore.listDue; due at scheduledAt, or createdAt for post now, as the
//   scheduler's own 24-hour wait counts); PostProxy posts wait as PENDING
//   PlatformPublish rows until the outbox hands them over (providerPostId set),
//   due at providerDueAt.
// - publishing: only the in-process result checks store a PUBLISHING
//   PlatformPublish row, and its post stays PUBLISHING meanwhile, so the post
//   query covers it. A post is stuck while
//   Post.status is PUBLISHING (the in-process worker's claim; updatedAt is the
//   claim time), or while an accepted provider row has no result yet
//   (providerDueAt is the provider's publish time; updatedAt moves with every
//   result check, so it cannot be used).
// - failures: PUBLISHED rows by publishedAt (the stats sync rewrites a
//   published row, so its updatedAt is not its finish time), FAILED by updatedAt.
// - webhooks: an unprocessed delivery stays forever (only processed ones are
//   purged), so only deliveries of the last 24 hours count.
import { Prisma, type PrismaClient } from '@prisma/client';
import { readSnapshot } from './adminDataSource.js';
import { healthPlatforms, healthThresholds as t, type HealthDeletionSource, type HealthMediaSource, type HealthPlatform,
  type HealthRawList, type HealthRawRow, type HealthSnapshot, type HealthUploadStage } from './adminHealth.js';

export type AdminHealthSource = { read: (asOf: Date) => Promise<HealthSnapshot> };

export const createMemoryHealthSource = (snapshot: HealthSnapshot | ((asOf: Date) => HealthSnapshot)): AdminHealthSource => ({
  read: async asOf => ({ ...structuredClone(typeof snapshot === 'function' ? snapshot(asOf) : snapshot), asOf: asOf.toISOString() })
});

const invalid = (what: string) => new Error(`Health read returned an invalid ${what}`);
const count = (value: unknown) => {
  const parsed = Number(value ?? 0);
  if (!Number.isFinite(parsed) || parsed < 0) throw invalid('number');
  return parsed;
};
const time = (value: unknown) => {
  if (!(value instanceof Date) || !Number.isFinite(value.getTime())) throw invalid('time');
  return value.toISOString();
};
const optionalTime = (value: unknown) => value === null || value === undefined ? null : time(value);
const platform = (value: unknown): HealthPlatform => {
  if (!healthPlatforms.includes(value as HealthPlatform)) throw invalid('platform');
  return value as HealthPlatform;
};
const platforms = (value: unknown) => {
  if (!Array.isArray(value)) throw invalid('platform list');
  return value.map(platform);
};
const oneOf = <T extends string>(value: unknown, allowed: readonly T[]) => {
  if (!allowed.includes(value as T)) throw invalid('value');
  return value as T;
};

type RawRow = { at: Date; userId: string | null; email: string | null; total: unknown };
const list = <R extends RawRow, T>(rows: R[], extra: (row: R) => T): HealthRawList<T> => ({
  count: rows.length ? count(rows[0].total) : 0,
  items: rows.map(r => ({ at: time(r.at), userId: r.userId ?? null, email: r.email ?? null, ...extra(r) }) as HealthRawRow & T)
});

export const createPrismaHealthSource = (prisma: PrismaClient): AdminHealthSource => ({
  read: asOf => readSnapshot(prisma, () => asOf, async tx => {
    const utc = (date: Date) => Prisma.sql`timezone('UTC', ${date}::timestamptz)`;
    const ago = (ms: number) => utc(new Date(asOf.getTime() - ms));
    const at = utc(asOf);
    const limit = t.items;

    // Posts past their time by more than 10 minutes, one row per post.
    // Indexes: Post (status, scheduledAt, id); PlatformPublish (status, providerDueAt).
    const lateBefore = ago(t.scheduledLateMs);
    const scheduled = tx.$queryRaw<(RawRow & { platforms: unknown })[]>(Prisma.sql`
      WITH late AS (
        SELECT p.id, p."userId", COALESCE(p."scheduledAt", p."createdAt") AS at, p."selectedPlatforms"::text[] AS platforms
        FROM "Post" p
        WHERE p.status = 'QUEUED' AND p."publishProvider" IS NULL AND p."createdAt" <= ${at}
          AND ((p."scheduledAt" IS NOT NULL AND p."scheduledAt" < ${lateBefore})
            OR (p."scheduledAt" IS NULL AND p."createdAt" < ${lateBefore}))
        UNION ALL
        SELECT p.id, p."userId", min(d."providerDueAt"), array_agg(d.platform::text ORDER BY d.platform)
        FROM "PlatformPublish" d JOIN "Post" p ON p.id = d."postId"
        WHERE d.status = 'PENDING' AND d."providerPostId" IS NULL AND d."providerDueAt" < ${lateBefore}
          AND d."createdAt" <= ${at} AND p.status = 'QUEUED' AND p."publishProvider" = 'POSTPROXY'
        GROUP BY p.id, p."userId"
      )
      SELECT l."userId", u.email, l.at, l.platforms, count(*) OVER () AS total
      FROM late l LEFT JOIN "User" u ON u.id = l."userId"
      ORDER BY l.at, l.id LIMIT ${limit}`);

    // Sent but without a result for more than 30 minutes, one row per post.
    // Indexes: Post (status, scheduledAt, id) on its status prefix; PlatformPublish (status, providerDueAt).
    const stuckBefore = ago(t.publishingStuckMs);
    const publishing = tx.$queryRaw<(RawRow & { platforms: unknown })[]>(Prisma.sql`
      WITH stuck AS (
        SELECT p.id, p."userId", p."updatedAt" AS at, p."selectedPlatforms"::text[] AS platforms
        FROM "Post" p
        -- Reminder posts wait for the member for up to 7 days by design.
        WHERE p.status = 'PUBLISHING' AND p."publishProvider" IS DISTINCT FROM 'POSTPROXY'
          AND p."publishProvider" IS DISTINCT FROM 'REMINDER'
          AND p."updatedAt" < ${stuckBefore} AND p."createdAt" <= ${at}
        UNION ALL
        SELECT p.id, p."userId", min(d."providerDueAt"), array_agg(d.platform::text ORDER BY d.platform)
        FROM "PlatformPublish" d JOIN "Post" p ON p.id = d."postId"
        WHERE d.status = 'PENDING' AND d."providerPostId" IS NOT NULL AND d."providerDueAt" < ${stuckBefore}
          AND d."createdAt" <= ${at} AND p."publishProvider" = 'POSTPROXY'
        GROUP BY p.id, p."userId"
      )
      SELECT s."userId", u.email, s.at, s.platforms, count(*) OVER () AS total
      FROM stuck s LEFT JOIN "User" u ON u.id = s."userId"
      ORDER BY s.at, s.id LIMIT ${limit}`);

    // Outbox rows still not accepted after 3 or more create attempts, one row
    // per platform. Index: PlatformPublish (status, providerNextAttemptAt) on
    // its status prefix, so it reads every waiting row (future scheduled
    // posts included), never the finished ones.
    const retrying = tx.$queryRaw<(RawRow & { platform: unknown; attempts: unknown })[]>(Prisma.sql`
      SELECT p."userId", u.email, d."createdAt" AS at, d.platform::text AS platform, d."providerAttempts" AS attempts,
        count(*) OVER () AS total
      FROM "PlatformPublish" d JOIN "Post" p ON p.id = d."postId" LEFT JOIN "User" u ON u.id = p."userId"
      WHERE d.status = 'PENDING' AND d."providerPostId" IS NULL AND d."providerAttempts" >= ${t.retryingAttempts}
        AND d."createdAt" <= ${at} AND p.status = 'QUEUED' AND p."publishProvider" = 'POSTPROXY'
      ORDER BY d."createdAt", d.id LIMIT ${limit}`);

    // Owed provider deletes. No index on createdAt: the table holds only the
    // deletes still owed (rows go once the provider confirms), so it stays small.
    const providerDeletes = tx.$queryRaw<{ n: unknown; oldest: Date | null }[]>(Prisma.sql`
      SELECT count(*) AS n, min(x."createdAt") AS oldest FROM "PostProxyPendingDelete" x WHERE x."createdAt" <= ${at}`);

    // Expired UPLOADING sessions the sweep did not retire within an hour, and
    // COMPLETING sessions whose completion started over 15 minutes ago (the
    // sweep settles them after 2 minutes, every 10 minutes). The COMPLETING
    // branch has no index leading with status: like the sweep's own
    // listStaleCompleting, it scans ManagedUploadSession.
    const uploads = tx.$queryRaw<(RawRow & { stage: unknown })[]>(Prisma.sql`
      SELECT s."ownerId" AS "userId", u.email, s.status::text AS stage,
        CASE WHEN s.status = 'UPLOADING' THEN s."expiresAt" ELSE COALESCE(s."operationStartedAt", s."updatedAt") END AS at,
        count(*) OVER () AS total
      FROM "ManagedUploadSession" s LEFT JOIN "User" u ON u.id = s."ownerId"
      WHERE s."createdAt" <= ${at}
        AND ((s.status = 'UPLOADING' AND s."expiresAt" < ${ago(t.uploadsExpiredMs)})
          OR (s.status = 'COMPLETING' AND COALESCE(s."operationStartedAt", s."updatedAt") < ${ago(t.uploadsCompletingMs)}))
      ORDER BY at, s.id LIMIT ${limit}`);

    // Index: ProviderWebhookEvent (receivedAt).
    const webhooks = tx.$queryRaw<{ n: unknown; oldest: Date | null }[]>(Prisma.sql`
      SELECT count(*) AS n, min(w."receivedAt") AS oldest FROM "ProviderWebhookEvent" w
      WHERE w."receivedAt" > ${ago(t.webhooksLookbackMs)} AND w."receivedAt" < ${ago(t.webhooksDelayMs)}
        AND (w."processedAt" IS NULL OR w."processedAt" > ${at})`);

    // Threads waiting for the team (status WAITING_TEAM, the inbox's own
    // count). The wait starts at the member's first message after the last
    // reply from the team or Dot; without one (Dot handed over, or the member
    // asked for a person), at the thread's last change. Indexes: SupportThread
    // (status, lastMessageAt); SupportMessage (userId, sender, createdAt).
    const support = tx.$queryRaw<RawRow[]>(Prisma.sql`
      WITH waiting AS (
        SELECT t."userId", COALESCE((
          SELECT min(m."createdAt") FROM "SupportMessage" m
          WHERE m."userId" = t."userId" AND m.sender = 'MEMBER' AND m."createdAt" <= ${at}
            AND m."createdAt" > COALESCE((
              SELECT max(r."createdAt") FROM "SupportMessage" r
              WHERE r."userId" = t."userId" AND r.sender IN ('TEAM', 'BOT') AND r."createdAt" <= ${at}), '-infinity'::timestamp)
        ), t."updatedAt") AS at
        FROM "SupportThread" t
        WHERE t.status = 'WAITING_TEAM' AND t."createdAt" <= ${at}
      )
      SELECT w."userId", u.email, w.at, count(*) OVER () AS total
      FROM waiting w LEFT JOIN "User" u ON u.id = w."userId"
      ORDER BY w.at, w."userId" LIMIT ${limit}`);

    // Files due for deletion over 24 hours ago and still not confirmed gone:
    // marked posts and claimed files of cancelled posts (ReleasedPostMedia),
    // both retried by the 30-minute retention sweep. Indexes: Post
    // (mediaPurgedAt, mediaDeletedAt, id); ReleasedPostMedia (purgedAt, claimedAt, id).
    const overdueBefore = ago(t.mediaOverdueMs);
    const media = tx.$queryRaw<(RawRow & { source: unknown; platforms: unknown })[]>(Prisma.sql`
      WITH owed AS (
        SELECT p.id, p."userId", p."mediaDeletedAt" AS at, 'POST' AS source, p."selectedPlatforms"::text[] AS platforms
        FROM "Post" p
        WHERE p."mediaDeletedAt" < ${overdueBefore} AND (p."mediaPurgedAt" IS NULL OR p."mediaPurgedAt" > ${at})
          AND p."createdAt" <= ${at}
        UNION ALL
        SELECT r.id, r."userId", r."claimedAt", 'CANCELLED_POST', ARRAY[]::text[]
        FROM "ReleasedPostMedia" r
        WHERE r."claimedAt" < ${overdueBefore} AND (r."purgedAt" IS NULL OR r."purgedAt" > ${at})
          AND r."releasedAt" <= ${at}
      )
      SELECT o."userId", u.email, o.at, o.source, o.platforms, count(*) OVER () AS total
      FROM owed o LEFT JOIN "User" u ON u.id = o."userId"
      ORDER BY o.at, o.id LIMIT ${limit}`);

    // Account deletions started over an hour ago and not finished, one row per
    // member: operator deletions still PENDING (AdminAccountDeletion, kept
    // until a retry completes them) and DELETING upload owners (a member or
    // operator deletion that stopped part way). AdminAccountDeletion is small
    // (completed records are pruned); ManagedUploadOwner has no status index,
    // so this scans it (one row per member who ever uploaded).
    const deletionBefore = ago(t.accountDeletionMs);
    const accountDeletions = tx.$queryRaw<(RawRow & { admin: unknown })[]>(Prisma.sql`
      WITH started AS (
        SELECT a."userId", a."createdAt" AS since, true AS admin FROM "AdminAccountDeletion" a
        WHERE a."createdAt" < ${deletionBefore} AND (a.status = 'PENDING' OR a."completedAt" > ${at})
        UNION ALL
        SELECT o."ownerId", COALESCE(o."deletionAuthorizedAt", o."updatedAt"), false FROM "ManagedUploadOwner" o
        WHERE o.status = 'DELETING' AND COALESCE(o."deletionAuthorizedAt", o."updatedAt") < ${deletionBefore}
          AND o."createdAt" <= ${at}
      ), grouped AS (
        SELECT s."userId", min(s.since) AS at, bool_or(s.admin) AS admin FROM started s GROUP BY s."userId"
      )
      SELECT u.id AS "userId", u.email, g.at, g.admin, count(*) OVER () AS total
      FROM grouped g LEFT JOIN "User" u ON u.id = g."userId"
      ORDER BY g.at, g."userId" LIMIT ${limit}`);

    // Final results of the last 7 days by platform. Indexes: PlatformPublish
    // (status, publishedAt) and (status, updatedAt). Reminder rows (the
    // member posts by hand; on their own platforms since 2026-12-18) are no
    // platform delivery and are left out.
    const from24 = ago(t.deliveriesShortMs);
    const from7 = ago(t.deliveriesLongMs);
    const deliveries = tx.$queryRaw<{ platform: unknown; published24h: unknown; failed24h: unknown; published7d: unknown; failed7d: unknown }[]>(Prisma.sql`
      SELECT d.platform::text AS platform,
        count(*) FILTER (WHERE d.status = 'PUBLISHED' AND COALESCE(d."publishedAt", d."updatedAt") > ${from24}) AS "published24h",
        count(*) FILTER (WHERE d.status = 'FAILED' AND d."updatedAt" > ${from24}) AS "failed24h",
        count(*) FILTER (WHERE d.status = 'PUBLISHED') AS "published7d",
        count(*) FILTER (WHERE d.status = 'FAILED') AS "failed7d"
      FROM "PlatformPublish" d
      WHERE ((d.status = 'PUBLISHED' AND d."publishedAt" > ${from7} AND d."publishedAt" <= ${at})
        OR (d.status = 'PUBLISHED' AND d."publishedAt" IS NULL AND d."updatedAt" > ${from7} AND d."updatedAt" <= ${at})
        OR (d.status = 'FAILED' AND d."updatedAt" > ${from7} AND d."updatedAt" <= ${at}))
        AND d."deliveryProvider" IS DISTINCT FROM 'REMINDER'
      GROUP BY d.platform`);

    // The newest failures of the last 24 hours. Index: (status, updatedAt), read backwards.
    // Reminder rows are left out as above: a member's "not posted" or an
    // expired reminder is not a delivery failure.
    const failedMessages = tx.$queryRaw<{ errorMessage: string | null }[]>(Prisma.sql`
      SELECT d."errorMessage" FROM "PlatformPublish" d
      WHERE d.status = 'FAILED' AND d."updatedAt" > ${from24} AND d."updatedAt" <= ${at}
        AND d."deliveryProvider" IS DISTINCT FROM 'REMINDER'
      ORDER BY d."updatedAt" DESC, d.id DESC LIMIT ${t.failureSample}`);

    // No index leads with createdAt: scans SocialGroupCleanupEvent (one row per warning or removal).
    const cleanup = tx.$queryRaw<{ warned: unknown; removed: unknown }[]>(Prisma.sql`
      SELECT count(*) FILTER (WHERE e.action = 'WARNED') AS warned, count(*) FILTER (WHERE e.action = 'REMOVED') AS removed
      FROM "SocialGroupCleanupEvent" e WHERE e."createdAt" > ${ago(t.cleanupLookbackMs)} AND e."createdAt" <= ${at}`);

    // A stats check reads only rows published at most 30 days before it, so a
    // check within the last 30 days is on a row published within 60 days.
    // Index: PlatformPublish (status, publishedAt); reads 60 days of published rows.
    const stats = tx.$queryRaw<{ checkedAt: Date | null }[]>(Prisma.sql`
      SELECT max(d."statsCheckedAt") AS "checkedAt" FROM "PlatformPublish" d
      WHERE d.status = 'PUBLISHED' AND d."publishedAt" > ${ago(t.statsPublishedLookbackMs)} AND d."publishedAt" <= ${at}
        AND d."statsCheckedAt" > ${ago(t.statsLookbackMs)} AND d."statsCheckedAt" <= ${at}`);

    // Sessions started in the last 24 hours. expiresAt is after createdAt (a
    // positive session lifetime), so the expiresAt bound only lets the
    // (expiresAt, status) index skip the old sessions.
    const uploads24h = tx.$queryRaw<{ completed: unknown; total: unknown }[]>(Prisma.sql`
      SELECT count(*) FILTER (WHERE s.status = 'COMPLETED' AND s."completedAt" <= ${at}) AS completed, count(*) AS total
      FROM "ManagedUploadSession" s
      WHERE s."expiresAt" > ${from24} AND s."createdAt" > ${from24} AND s."createdAt" <= ${at}`);

    const [scheduledRows, publishingRows, retryingRows, deleteRows, uploadRows, webhookRows, supportRows, mediaRows, deletionRows,
      deliveryRows, messageRows, cleanupRows, statsRows, uploads24hRows] = await Promise.all([scheduled, publishing, retrying,
      providerDeletes, uploads, webhooks, support, media, accountDeletions, deliveries, failedMessages, cleanup, stats, uploads24h]);

    return {
      asOf: asOf.toISOString(),
      scheduled: list(scheduledRows, r => ({ platforms: platforms(r.platforms) })),
      publishing: list(publishingRows, r => ({ platforms: platforms(r.platforms) })),
      retrying: list(retryingRows, r => ({ platforms: [platform(r.platform)], attempts: count(r.attempts) })),
      providerDeletes: { count: count(deleteRows[0]?.n), oldest: optionalTime(deleteRows[0]?.oldest) },
      uploads: list(uploadRows, r => ({ stage: oneOf<HealthUploadStage>(r.stage, ['UPLOADING', 'COMPLETING']) })),
      webhooks: { count: count(webhookRows[0]?.n), oldest: optionalTime(webhookRows[0]?.oldest) },
      support: list(supportRows, () => ({})),
      media: list(mediaRows, r => ({ source: oneOf<HealthMediaSource>(r.source, ['POST', 'CANCELLED_POST']), platforms: platforms(r.platforms) })),
      accountDeletions: list(deletionRows, r => ({ source: (r.admin === true ? 'ADMIN' : 'MEMBER') as HealthDeletionSource })),
      deliveries: deliveryRows.map(r => ({ platform: platform(r.platform), published24h: count(r.published24h), failed24h: count(r.failed24h),
        published7d: count(r.published7d), failed7d: count(r.failed7d) })),
      failedMessages24h: messageRows.map(r => typeof r.errorMessage === 'string' ? r.errorMessage : null),
      groupCleanup7d: { warned: count(cleanupRows[0]?.warned), removed: count(cleanupRows[0]?.removed) },
      statsCheckedAt: optionalTime(statsRows[0]?.checkedAt),
      uploads24h: { completed: count(uploads24hRows[0]?.completed), total: count(uploads24hRows[0]?.total) }
    };
  })
});
