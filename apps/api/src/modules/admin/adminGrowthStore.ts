// Read side of the admin growth report: one read-only snapshot with five
// grouped queries (member totals, the weekly table, the daily series,
// channels, devices and languages). Never one query per day or per member.
import { Prisma, type PrismaClient } from '@prisma/client';
import { growthPlans, growthWindow, type GrowthDays, type GrowthPlan, type GrowthSnapshot } from './adminGrowth.js';
import { readSnapshot } from './adminDataSource.js';

export type GrowthReadInput = { asOf: Date; days: GrowthDays };
export type AdminGrowthSource = { read: (input: GrowthReadInput) => Promise<GrowthSnapshot> };

export const createMemoryGrowthSource = (snapshot: GrowthSnapshot | ((input: GrowthReadInput) => GrowthSnapshot)): AdminGrowthSource => ({
  read: async input => structuredClone(typeof snapshot === 'function' ? snapshot(input) : snapshot)
});

const platforms: readonly string[] = ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS', 'SHOPEE_VIDEO', 'LAZADA_VIDEO', 'THREADS',
  'INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP'];
const count = (value: unknown) => {
  const parsed = typeof value === 'bigint' ? Number(value) : value;
  if (typeof parsed !== 'number' || !Number.isSafeInteger(parsed) || parsed < 0) throw new Error('Growth read returned an invalid count');
  return parsed;
};
const text = (value: unknown): string | null => {
  if (value === null || typeof value === 'string') return value;
  throw new Error('Growth read returned an invalid label');
};
const sameList = (got: string[], want: string[], what: string) => {
  if (got.length !== want.length || got.some((value, i) => value !== want[i])) throw new Error(`Growth read returned unexpected ${what}`);
};
// Most members first, then the label; null (not reported) last among equals.
const byMembers = <T extends { members: number }>(label: (row: T) => string | null) => (a: T, b: T) => {
  const left = label(a); const right = label(b);
  return b.members - a.members || (left === right ? 0 : left === null ? 1 : right === null ? -1 : left < right ? -1 : 1);
};

type SummaryRow = Record<string, unknown>;
type DayRow = { day: string; signups: unknown; posts: unknown; deliveries: unknown; captions: unknown };
type WeekRow = { weekStart: string; signedUp: unknown; activeLast7Days: unknown; posted: unknown; paying: unknown };
type ChannelRow = { platform: string; connections: unknown; members: unknown };
type DeviceRow = { platform: unknown; language: unknown; grouping: unknown; members: unknown };

// Prisma DateTime columns are UTC timestamps without a zone, so every bound
// is converted explicitly and the result never depends on the database
// session or API host time zone. date_trunc and to_char work on those
// zoneless values, so days and ISO weeks (Monday starts) are UTC days and weeks.
//
// "As of": a member counts only when User.createdAt < asOf and every other
// row only when its own time column is before asOf, so a later row never
// changes a report about an earlier time. Windows are half-open [from, asOf).
//   - ageConfirmed: ageConfirmedAt before asOf.
//   - connected: a SocialConnection created before asOf.
//   - posted: a Post that is not DRAFT (the API never writes DRAFT; app drafts stay on the phone) created before asOf.
//   - delivered: a PUBLISHED PlatformPublish whose COALESCE(publishedAt, updatedAt) is before asOf.
//   - paying: Subscription ACTIVE and (currentPeriodEnd null or after asOf); an admin trial never counts.
//   - onTrial: AdminTrialAccess not revoked, startsAt <= asOf < expiresAt.
//   - active: User.lastActiveAt (the first signed-in API request of the member's latest active UTC day).
export const createPrismaGrowthSource = (prisma: PrismaClient): AdminGrowthSource => ({
  read: ({ asOf, days }) => readSnapshot(prisma, () => asOf, async tx => {
    const window = growthWindow(asOf, days);
    const ts = (date: Date) => Prisma.sql`timezone('UTC', ${date}::timestamptz)`;
    const at = ts(window.asOf);
    const seriesFrom = ts(window.seriesFrom);
    const { hours24, days7, days14, days30, days60 } = window.ago;
    const members = (from?: Date) => Prisma.sql`
      SELECT u.id, u."createdAt", u."ageConfirmedAt", u."lastActiveAt",
        CASE WHEN s.status = 'ACTIVE' AND (s."currentPeriodEnd" IS NULL OR s."currentPeriodEnd" > ${at})
          THEN s.plan::text ELSE 'BASIC' END AS plan,
        EXISTS (SELECT 1 FROM "SocialConnection" c WHERE c."userId" = u.id AND c."createdAt" < ${at}) AS connected,
        EXISTS (SELECT 1 FROM "Post" p WHERE p."userId" = u.id AND p.status <> 'DRAFT' AND p."createdAt" < ${at}) AS posted,
        EXISTS (SELECT 1 FROM "Post" p JOIN "PlatformPublish" d ON d."postId" = p.id
          WHERE p."userId" = u.id AND d.status = 'PUBLISHED' AND COALESCE(d."publishedAt", d."updatedAt") < ${at}) AS delivered,
        EXISTS (SELECT 1 FROM "AdminTrialAccess" t WHERE t."userId" = u.id AND t."revokedAt" IS NULL
          AND t."startsAt" <= ${at} AND t."expiresAt" > ${at}) AS "onTrial"
      FROM "User" u LEFT JOIN "Subscription" s ON s."userId" = u.id
      WHERE u."createdAt" < ${at}${from ? Prisma.sql` AND u."createdAt" >= ${ts(from)}` : Prisma.empty}`;
    const steps = (filter: Prisma.Sql, prefix: string) => Prisma.join([
      Prisma.sql`count(*) FILTER (WHERE ${filter})::int AS ${Prisma.raw(`"${prefix}signedUp"`)}`,
      Prisma.sql`count(*) FILTER (WHERE ${filter} AND "ageConfirmedAt" < ${at})::int AS ${Prisma.raw(`"${prefix}ageConfirmed"`)}`,
      Prisma.sql`count(*) FILTER (WHERE ${filter} AND connected)::int AS ${Prisma.raw(`"${prefix}connected"`)}`,
      Prisma.sql`count(*) FILTER (WHERE ${filter} AND posted)::int AS ${Prisma.raw(`"${prefix}posted"`)}`,
      Prisma.sql`count(*) FILTER (WHERE ${filter} AND delivered)::int AS ${Prisma.raw(`"${prefix}delivered"`)}`,
      Prisma.sql`count(*) FILTER (WHERE ${filter} AND plan <> 'BASIC')::int AS ${Prisma.raw(`"${prefix}paying"`)}`]);
    const activeSince = (from: Date) => Prisma.sql`"lastActiveAt" >= ${ts(from)} AND "lastActiveAt" < ${at}`;
    const createdSince = (from: Date, until?: Date) =>
      Prisma.sql`"createdAt" >= ${ts(from)}${until ? Prisma.sql` AND "createdAt" < ${ts(until)}` : Prisma.empty}`;

    // 1. Member totals, the cohort, sign-up and activity windows and plans: one row.
    const [summary] = await tx.$queryRaw<SummaryRow[]>(Prisma.sql`
      WITH m AS MATERIALIZED (${members()})
      SELECT ${steps(Prisma.sql`TRUE`, 'all_')}, count(*) FILTER (WHERE "onTrial")::int AS "onTrial",
        ${steps(Prisma.sql`"createdAt" >= ${seriesFrom}`, 'cohort_')},
        count(*) FILTER (WHERE ${createdSince(days7)})::int AS last7,
        count(*) FILTER (WHERE ${createdSince(days14, days7)})::int AS previous7,
        count(*) FILTER (WHERE ${createdSince(days30)})::int AS last30,
        count(*) FILTER (WHERE ${createdSince(days60, days30)})::int AS previous30,
        count(*) FILTER (WHERE ${activeSince(hours24)})::int AS "last24Hours",
        count(*) FILTER (WHERE ${activeSince(days7)})::int AS "last7Days",
        count(*) FILTER (WHERE ${activeSince(days30)})::int AS "last30Days",
        count(*) FILTER (WHERE "lastActiveAt" < ${at})::int AS tracked,
        ${Prisma.join(growthPlans.map(plan => Prisma.sql`count(*) FILTER (WHERE plan = ${plan})::int AS ${Prisma.raw(`"plan_${plan}"`)}`))},
        count(*) FILTER (WHERE plan NOT IN (${Prisma.join([...growthPlans])}))::int AS "unknownPlans"
      FROM m`);
    if (!summary || count(summary.unknownPlans) !== 0) throw new Error('Growth read returned an unknown plan');
    const stepsOf = (prefix: string) => ({ signedUp: count(summary[`${prefix}signedUp`]), ageConfirmed: count(summary[`${prefix}ageConfirmed`]),
      connected: count(summary[`${prefix}connected`]), posted: count(summary[`${prefix}posted`]),
      delivered: count(summary[`${prefix}delivered`]), paying: count(summary[`${prefix}paying`]) });

    // 2. The 8 UTC weeks, members by the week they signed up, zeros kept.
    const weekRows = await tx.$queryRaw<WeekRow[]>(Prisma.sql`
      WITH m AS (${members(window.weeksFrom)}),
      weeks AS (SELECT generate_series(${ts(window.weeksFrom)}, ${ts(window.lastWeek)}, interval '7 days') AS start)
      SELECT to_char(w.start, 'YYYY-MM-DD') AS "weekStart", count(m.id)::int AS "signedUp",
        count(m.id) FILTER (WHERE m."lastActiveAt" >= ${ts(days7)} AND m."lastActiveAt" < ${at})::int AS "activeLast7Days",
        count(m.id) FILTER (WHERE m.posted)::int AS posted,
        count(m.id) FILTER (WHERE m.plan <> 'BASIC')::int AS paying
      FROM weeks w LEFT JOIN m ON m."createdAt" >= w.start AND m."createdAt" < w.start + interval '7 days'
      GROUP BY w.start ORDER BY w.start`);
    sameList(weekRows.map(r => r.weekStart), window.weekStarts, 'weeks');

    // 3. The daily series: one grouped count per table over the period, zero-filled by generate_series.
    const delivered = Prisma.sql`COALESCE(d."publishedAt", d."updatedAt")`;
    const dayRows = await tx.$queryRaw<DayRow[]>(Prisma.sql`
      WITH days AS (SELECT generate_series(${seriesFrom}, ${ts(window.lastDay)}, interval '1 day') AS day),
      signups AS (SELECT date_trunc('day', u."createdAt") AS day, count(*) AS n FROM "User" u
        WHERE u."createdAt" >= ${seriesFrom} AND u."createdAt" < ${at} GROUP BY 1),
      posts AS (SELECT date_trunc('day', p."createdAt") AS day, count(*) AS n FROM "Post" p
        WHERE p.status <> 'DRAFT' AND p."createdAt" >= ${seriesFrom} AND p."createdAt" < ${at} GROUP BY 1),
      deliveries AS (SELECT date_trunc('day', ${delivered}) AS day, count(*) AS n FROM "PlatformPublish" d
        WHERE d.status = 'PUBLISHED' AND (d."publishedAt" >= ${seriesFrom} OR d."updatedAt" >= ${seriesFrom})
          AND ${delivered} >= ${seriesFrom} AND ${delivered} < ${at} GROUP BY 1),
      captions AS (SELECT date_trunc('day', a."createdAt") AS day, count(*) AS n FROM "RealClipCaptionUsage" a
        WHERE a."createdAt" >= ${seriesFrom} AND a."createdAt" < ${at} GROUP BY 1)
      SELECT to_char(x.day, 'YYYY-MM-DD') AS day, COALESCE(s.n, 0)::int AS signups, COALESCE(p.n, 0)::int AS posts,
        COALESCE(d.n, 0)::int AS deliveries, COALESCE(c.n, 0)::int AS captions
      FROM days x
      LEFT JOIN signups s ON s.day = x.day LEFT JOIN posts p ON p.day = x.day
      LEFT JOIN deliveries d ON d.day = x.day LEFT JOIN captions c ON c.day = x.day
      ORDER BY x.day`);
    sameList(dayRows.map(r => r.day), window.seriesDays, 'days');

    // 4. Connected channels of members that exist at asOf.
    const channelRows = await tx.$queryRaw<ChannelRow[]>(Prisma.sql`
      SELECT c.platform::text AS platform, count(*)::int AS connections, count(DISTINCT c."userId")::int AS members
      FROM "SocialConnection" c JOIN "User" u ON u.id = c."userId"
      WHERE c."createdAt" < ${at} AND u."createdAt" < ${at}
      GROUP BY c.platform`);

    // 5. Devices and languages (push tokens), distinct members per value and overall.
    // Writers store IOS / ANDROID / WEB or null, and a lower-case app language
    // or null; only case, spaces and the fil alias are normalised here.
    const deviceRows = await tx.$queryRaw<DeviceRow[]>(Prisma.sql`
      WITH tokens AS (
        SELECT d."userId", NULLIF(upper(btrim(d.platform)), '') AS platform,
          CASE WHEN lower(btrim(d.language)) = 'fil' THEN 'tl' ELSE NULLIF(lower(btrim(d.language)), '') END AS language
        FROM "DeviceToken" d JOIN "User" u ON u.id = d."userId"
        WHERE d."createdAt" < ${at} AND u."createdAt" < ${at})
      SELECT platform, language, GROUPING(platform, language)::int AS grouping, count(DISTINCT "userId")::int AS members
      FROM tokens GROUP BY GROUPING SETS ((platform), (language), ())`);
    const groups = deviceRows.map(r => ({ grouping: count(r.grouping), platform: text(r.platform), language: text(r.language), members: count(r.members) }));
    if (groups.some(r => r.grouping > 3)) throw new Error('Growth read returned an unexpected device group');

    return {
      asOf: window.asOf.toISOString(), days,
      totals: { ...stepsOf('all_'), onTrial: count(summary.onTrial) },
      signups: { last7: count(summary.last7), previous7: count(summary.previous7), last30: count(summary.last30), previous30: count(summary.previous30) },
      active: { last24Hours: count(summary.last24Hours), last7Days: count(summary.last7Days), last30Days: count(summary.last30Days),
        tracked: count(summary.tracked) },
      series: dayRows.map(r => ({ day: r.day, signups: count(r.signups), posts: count(r.posts), deliveries: count(r.deliveries), captions: count(r.captions) })),
      cohort: stepsOf('cohort_'),
      weeks: weekRows.map(r => ({ weekStart: r.weekStart, signedUp: count(r.signedUp), activeLast7Days: count(r.activeLast7Days),
        posted: count(r.posted), paying: count(r.paying) })),
      plans: Object.fromEntries(growthPlans.map(plan => [plan, count(summary[`plan_${plan}`])])) as Record<GrowthPlan, number>,
      channels: channelRows.map(r => {
        if (!platforms.includes(r.platform)) throw new Error('Growth read returned an unknown platform');
        return { platform: r.platform, connections: count(r.connections), members: count(r.members) };
      }).sort((a, b) => b.connections - a.connections || b.members - a.members || (a.platform < b.platform ? -1 : 1)),
      devices: groups.filter(r => r.grouping === 1).map(r => ({ platform: r.platform, members: r.members })).sort(byMembers(r => r.platform)),
      languages: groups.filter(r => r.grouping === 2).map(r => ({ language: r.language, members: r.members })).sort(byMembers(r => r.language)),
      membersWithDevice: groups.find(r => r.grouping === 3)?.members ?? 0
    };
  })
});
