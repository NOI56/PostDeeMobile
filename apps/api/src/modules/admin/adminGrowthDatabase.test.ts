import { randomUUID } from 'node:crypto';
import { PrismaClient, type Prisma } from '@prisma/client';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { createPrismaGrowthSource } from './adminGrowthStore.js';
import type { GrowthSnapshot } from './adminGrowth.js';

// This suite owns synthetic fixtures only. Never accept an app/staging database.
const databaseUrl = process.env.ADMIN_TEST_DATABASE_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.protocol !== 'postgresql:' || url.hostname !== '127.0.0.1' ||
      url.port !== '55439' || url.pathname !== '/postdee_admin_fixture') {
    throw new Error('Admin growth tests require the dedicated loopback fixture database on port 55439');
  }
}

// The fixture database is shared with other admin suites that may run at the
// same time. This suite keeps every row in 2020: the revenue suite uses 2019,
// the health suite 2021 and the older suites 2026. Windowed figures (series,
// cohort, weeks, sign-up and activity windows) only see 2020 rows, so they are
// asserted exactly. Whole-service figures (totals, plans, channels, devices)
// also count earlier rows, so every read goes through inZone(), which scopes
// "User" to this suite's members inside the read transaction; they are still
// asserted as the exact difference between asOf and a baseline taken before
// the first fixture row.
const t = (iso: string) => new Date(iso);
const asOf = t('2020-09-16T10:00:00.000Z'); // a Wednesday
const baseline = t('2020-05-01T00:00:00.000Z');
type Platform = 'TIKTOK' | 'YOUTUBE_SHORTS' | 'INSTAGRAM_REELS';

describe.skipIf(!databaseUrl).sequential('admin growth read on isolated PostgreSQL', () => {
  const prisma = new PrismaClient({ datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55439/postdee_admin_fixture' } } });
  const prefix = `admin-growth-${randomUUID()}`;
  const ownedUsers: string[] = [];
  const user = async (label: string, createdAt: string, data: Partial<Prisma.UserCreateManyInput> = {}) => {
    const id = `${prefix}-${label}`; ownedUsers.push(id);
    await prisma.user.create({ data: { id, firebaseUid: id, email: `${id}@example.test`, displayName: label,
      createdAt: t(createdAt), updatedAt: t(createdAt), ...data } });
    return id;
  };
  const subscription = (userId: string, plan: 'STARTER' | 'PRO' | 'BUSINESS', status: 'ACTIVE' | 'CANCELED', currentPeriodEnd: string | null) =>
    prisma.subscription.create({ data: { userId, plan, status, currentPeriodEnd: currentPeriodEnd ? t(currentPeriodEnd) : null,
      createdAt: t('2020-05-01T00:00:00.000Z'), updatedAt: t('2020-05-01T00:00:00.000Z') } });
  const trial = (userId: string, startsAt: string, expiresAt: string, revokedAt: string | null = null) =>
    prisma.adminTrialAccess.create({ data: { userId, plan: 'PRO', startsAt: t(startsAt), expiresAt: t(expiresAt),
      revokedAt: revokedAt ? t(revokedAt) : null, version: 1 } });
  const connection = (userId: string, platform: Platform, setNumber: number, createdAt: string) =>
    prisma.socialConnection.create({ data: { userId, platform, setNumber, postPeerAccountId: `${userId}-${platform}-${setNumber}`,
      connectedAt: t(createdAt), createdAt: t(createdAt), updatedAt: t(createdAt) } });
  const post = async (userId: string, status: 'DRAFT' | 'QUEUED' | 'PUBLISHED', createdAt: string,
    publishes: { platform: Platform; status: 'PUBLISHED' | 'FAILED'; publishedAt: string | null; updatedAt: string }[] = []) => {
    const created = await prisma.post.create({ data: { userId, caption: 'Synthetic growth fixture', videoS3Key: 'fixture/not-uploaded.mp4',
      selectedPlatforms: publishes.map(p => p.platform), status, createdAt: t(createdAt), updatedAt: t(createdAt) } });
    for (const p of publishes) {
      await prisma.platformPublish.create({ data: { postId: created.id, platform: p.platform, status: p.status,
        publishedAt: p.publishedAt ? t(p.publishedAt) : null, createdAt: t(createdAt), updatedAt: t(p.updatedAt) } });
    }
  };
  const captions = (userId: string, times: string[]) => prisma.realClipCaptionUsage.createMany({
    data: times.map(at => ({ userId, monthKey: at.slice(0, 7), createdAt: t(at) })) });
  const device = (userId: string, label: string, platform: string | null, language: string | null, createdAt: string) =>
    prisma.deviceToken.create({ data: { userId, token: `${userId}-${label}`, platform, language, createdAt: t(createdAt), updatedAt: t(createdAt) } });
  // Runs every snapshot transaction of the source in one session time zone,
  // seeing only this suite's members: a transaction-local temporary view
  // hides the members another suite inserts or deletes between two reads (it
  // goes with the rollback). Every whole-service figure is read through a
  // member, so scoping "User" is enough.
  const inZone = (zone = 'UTC', seen: string[] = []) => new Proxy(prisma, { get(target, property) {
    if (property === '$transaction') {
      return async (operation: (tx: Prisma.TransactionClient) => Promise<unknown>, options?: Parameters<PrismaClient['$transaction']>[1]) => {
        const rollback = new Error('rollback'); let result: unknown;
        try {
          await target.$transaction(async tx => {
            await tx.$executeRawUnsafe(`SET LOCAL TIME ZONE '${zone}'`);
            seen.push((await tx.$queryRaw<{ zone: string }[]>`SELECT current_setting('TimeZone') AS zone`)[0].zone);
            await tx.$executeRawUnsafe(`CREATE TEMP VIEW "User" AS SELECT * FROM public."User" WHERE id LIKE '${prefix}%'`);
            result = await operation(tx);
            throw rollback;
          }, options);
        } catch (error) { if (error !== rollback) throw error; }
        return result;
      };
    }
    const value = Reflect.get(target, property, target);
    return typeof value === 'function' ? value.bind(target) : value;
  } }) as PrismaClient;

  beforeAll(async () => {
    // Joined at 00:00:00.000 UTC on the day of asOf: the last series day and the week of asOf.
    const alpha = await user('alpha', '2020-09-16T00:00:00.000Z', { ageConfirmedAt: t('2020-09-16T00:05:00.000Z'),
      lastActiveAt: t('2020-09-16T09:00:00.000Z') });
    await subscription(alpha, 'PRO', 'ACTIVE', null);
    await trial(alpha, '2020-09-01T00:00:00.000Z', '2020-10-01T00:00:00.000Z');
    await connection(alpha, 'TIKTOK', 1, '2020-09-16T01:00:00.000Z');
    await connection(alpha, 'YOUTUBE_SHORTS', 1, '2020-09-16T01:00:00.000Z');
    await post(alpha, 'QUEUED', '2020-09-16T02:00:00.000Z', [
      { platform: 'TIKTOK', status: 'PUBLISHED', publishedAt: '2020-09-16T03:00:00.000Z', updatedAt: '2020-09-16T03:00:00.000Z' },
      { platform: 'YOUTUBE_SHORTS', status: 'FAILED', publishedAt: null, updatedAt: '2020-09-16T03:00:00.000Z' }]);
    await device(alpha, 'phone', 'android', 'TH ', '2020-09-16T01:00:00.000Z');
    await device(alpha, 'tablet', null, 'fil', '2020-09-16T01:00:00.000Z');
    // Joined at 00:00 on the first day of the 30-day series; active exactly 7 days before asOf;
    // a DRAFT post only; a plan that ends exactly at asOf; a revoked trial.
    const beta = await user('beta', '2020-08-18T00:00:00.000Z', { lastActiveAt: t('2020-09-09T10:00:00.000Z') });
    await subscription(beta, 'STARTER', 'ACTIVE', '2020-09-16T10:00:00.000Z');
    await trial(beta, '2020-09-01T00:00:00.000Z', '2020-10-01T00:00:00.000Z', '2020-09-10T00:00:00.000Z');
    await post(beta, 'DRAFT', '2020-08-20T00:00:00.000Z');
    await captions(beta, ['2020-08-18T00:00:00.000Z', '2020-08-18T23:59:59.999Z']);
    // Joined 1 ms before the 30-day series; age confirmed and channel connected exactly at asOf (not yet);
    // a delivery dated by updatedAt and one published before the 90-day series; a plan ending 1 ms after asOf.
    const gamma = await user('gamma', '2020-08-17T23:59:59.999Z', { ageConfirmedAt: asOf, lastActiveAt: t('2020-09-09T09:59:59.999Z') });
    await subscription(gamma, 'BUSINESS', 'ACTIVE', '2020-09-16T10:00:00.001Z');
    await connection(gamma, 'INSTAGRAM_REELS', 1, '2020-09-16T10:00:00.000Z');
    await post(gamma, 'PUBLISHED', '2020-09-10T00:00:00.000Z', [
      { platform: 'TIKTOK', status: 'PUBLISHED', publishedAt: null, updatedAt: '2020-09-10T05:00:00.000Z' },
      { platform: 'YOUTUBE_SHORTS', status: 'PUBLISHED', publishedAt: '2020-06-01T00:00:00.000Z', updatedAt: '2020-09-12T00:00:00.000Z' }]);
    await device(gamma, 'phone', 'IOS', 'en', '2020-09-01T00:00:00.000Z');
    // A post created exactly at asOf and a delivery published exactly at asOf do not count;
    // a caption 1 ms before asOf does; a trial starting exactly at asOf is in force.
    const delta = await user('delta', '2020-07-01T00:00:00.000Z');
    await trial(delta, '2020-09-16T10:00:00.000Z', '2020-10-01T00:00:00.000Z');
    await post(delta, 'QUEUED', '2020-09-16T10:00:00.000Z');
    await post(delta, 'QUEUED', '2020-09-15T00:00:00.000Z', [
      { platform: 'TIKTOK', status: 'PUBLISHED', publishedAt: '2020-09-16T10:00:00.000Z', updatedAt: '2020-09-16T10:00:00.000Z' }]);
    await captions(delta, ['2020-09-16T09:59:59.999Z', '2020-09-16T10:00:00.000Z']);
    await device(delta, 'phone', 'ANDROID', 'th', '2020-09-16T10:00:00.000Z');
    // Joined 1 ms before the last 7 days; last active exactly at asOf (not tracked yet).
    await user('epsilon', '2020-09-09T09:59:59.999Z', { lastActiveAt: asOf });
    // Joined exactly 60 days before asOf; active exactly 30 days before asOf.
    await user('zeta', '2020-07-18T10:00:00.000Z', { lastActiveAt: t('2020-08-17T10:00:00.000Z') });
    // The Monday boundary: 00:00 Monday belongs to the new week, 1 ms before to the week before.
    await user('eta', '2020-09-14T00:00:00.000Z');
    await user('theta', '2020-09-13T23:59:59.999Z');
    // Older member: tracked but not recently active, a canceled plan, two TikTok accounts,
    // captions on the first 90-day series day and 1 ms before it.
    const old = await user('old', '2020-05-02T00:00:00.000Z', { ageConfirmedAt: t('2020-05-02T00:00:00.000Z'),
      lastActiveAt: t('2020-08-01T00:00:00.000Z') });
    await subscription(old, 'PRO', 'CANCELED', null);
    await connection(old, 'TIKTOK', 1, '2020-05-03T00:00:00.000Z');
    await connection(old, 'TIKTOK', 2, '2020-05-04T00:00:00.000Z');
    await device(old, 'phone', 'ANDROID', null, '2020-05-03T00:00:00.000Z');
    await captions(old, ['2020-06-19T00:00:00.000Z', '2020-06-18T23:59:59.999Z']);
    // Joined exactly at asOf: not a member, so none of its rows count.
    const late = await user('late', '2020-09-16T10:00:00.000Z');
    await connection(late, 'TIKTOK', 1, '2020-09-10T00:00:00.000Z');
    await device(late, 'phone', 'IOS', 'vi', '2020-09-10T00:00:00.000Z');
  });
  afterAll(async () => {
    try {
      if (ownedUsers.length) await prisma.user.deleteMany({ where: { id: { in: ownedUsers } } });
    } finally { await prisma.$disconnect(); }
  });

  const keyed = <T extends Record<string, unknown>>(rows: T[], key: keyof T, value: keyof T) =>
    new Map(rows.map(row => [row[key] as string | null, row[value] as number]));
  // What this suite's rows add to a whole-service figure: asOf minus the baseline.
  const added = <T extends Record<string, unknown>>(now: T[], before: T[], key: keyof T, value: keyof T) => {
    const was = keyed(before, key, value);
    return Object.fromEntries([...keyed(now, key, value)].map(([k, v]) => [String(k), v - (was.get(k) ?? 0)]).filter(([, v]) => v !== 0));
  };
  const minus = <T extends Record<string, number>>(now: T, before: T) =>
    Object.fromEntries(Object.entries(now).map(([k, v]) => [k, v - before[k]])) as T;
  const zeroDays = (snapshot: GrowthSnapshot, filled: Record<string, Partial<GrowthSnapshot['series'][number]>>) =>
    snapshot.series.map(d => ({ day: d.day, signups: 0, posts: 0, deliveries: 0, captions: 0, ...filled[d.day] }));

  it('reads the 30-day report with the as-of, window and UTC boundary rules applied', async () => {
    const source = createPrismaGrowthSource(inZone());
    const [report, before] = [await source.read({ asOf, days: 30 }), await source.read({ asOf: baseline, days: 30 })];
    expect(report.asOf).toBe(asOf.toISOString());
    expect(report.days).toBe(30);
    expect(minus(report.totals, before.totals)).toEqual({ signedUp: 9, ageConfirmed: 2, connected: 2, posted: 3, delivered: 2, paying: 2, onTrial: 2 });
    expect(minus(report.plans, before.plans)).toEqual({ BASIC: 7, STARTER: 0, PRO: 1, BUSINESS: 1 });
    expect(report.active.tracked - before.active.tracked).toBe(5);
    expect(report.membersWithDevice - before.membersWithDevice).toBe(3);
    expect(added(report.channels, before.channels, 'platform', 'connections')).toEqual({ TIKTOK: 3, YOUTUBE_SHORTS: 1 });
    expect(added(report.channels, before.channels, 'platform', 'members')).toEqual({ TIKTOK: 2, YOUTUBE_SHORTS: 1 });
    expect(added(report.devices, before.devices, 'platform', 'members')).toEqual({ ANDROID: 2, IOS: 1, null: 1 });
    expect(added(report.languages, before.languages, 'language', 'members')).toEqual({ th: 1, tl: 1, en: 1, null: 1 });
    expect(report.signups).toEqual({ last7: 3, previous7: 1, last30: 6, previous30: 1 });
    expect({ ...report.active, tracked: 0 }).toEqual({ last24Hours: 1, last7Days: 2, last30Days: 4, tracked: 0 });
    expect(report.series).toHaveLength(30);
    expect(report.series[0].day).toBe('2020-08-18');
    expect(report.series.at(-1)!.day).toBe('2020-09-16');
    expect(report.series).toEqual(zeroDays(report, {
      '2020-08-18': { signups: 1, captions: 2 }, '2020-09-09': { signups: 1 }, '2020-09-10': { posts: 1, deliveries: 1 },
      '2020-09-13': { signups: 1 }, '2020-09-14': { signups: 1 }, '2020-09-15': { posts: 1 },
      '2020-09-16': { signups: 1, posts: 1, deliveries: 1, captions: 1 } }));
    expect(report.cohort).toEqual({ signedUp: 5, ageConfirmed: 1, connected: 1, posted: 1, delivered: 1, paying: 1 });
    expect(report.weeks).toEqual([
      { weekStart: '2020-07-27', signedUp: 0, activeLast7Days: 0, posted: 0, paying: 0 },
      { weekStart: '2020-08-03', signedUp: 0, activeLast7Days: 0, posted: 0, paying: 0 },
      { weekStart: '2020-08-10', signedUp: 0, activeLast7Days: 0, posted: 0, paying: 0 },
      { weekStart: '2020-08-17', signedUp: 2, activeLast7Days: 1, posted: 1, paying: 1 },
      { weekStart: '2020-08-24', signedUp: 0, activeLast7Days: 0, posted: 0, paying: 0 },
      { weekStart: '2020-08-31', signedUp: 0, activeLast7Days: 0, posted: 0, paying: 0 },
      { weekStart: '2020-09-07', signedUp: 2, activeLast7Days: 0, posted: 0, paying: 0 },
      { weekStart: '2020-09-14', signedUp: 2, activeLast7Days: 1, posted: 1, paying: 1 }]);
    // Sorted most first; the counts are plain numbers.
    for (const list of [report.devices, report.languages]) {
      expect(list.map(r => r.members)).toEqual([...list.map(r => r.members)].sort((a, b) => b - a));
    }
    expect(JSON.stringify(report)).not.toMatch(/NaN|Infinity/);
    expect(Object.values(report.totals).every(v => typeof v === 'number')).toBe(true);
    // The baseline itself sees none of this suite's windowed rows.
    expect(before.series.every(d => d.signups === 0 && d.posts === 0 && d.deliveries === 0 && d.captions === 0)).toBe(true);
  });

  it('reads 90 days with the first day included and the day before left out', async () => {
    const report = await createPrismaGrowthSource(inZone()).read({ asOf, days: 90 });
    expect(report.days).toBe(90);
    expect(report.series).toHaveLength(90);
    expect(report.series[0].day).toBe('2020-06-19');
    expect(report.series).toEqual(zeroDays(report, {
      '2020-06-19': { captions: 1 }, '2020-07-01': { signups: 1 }, '2020-07-18': { signups: 1 }, '2020-08-17': { signups: 1 },
      '2020-08-18': { signups: 1, captions: 2 }, '2020-09-09': { signups: 1 }, '2020-09-10': { posts: 1, deliveries: 1 },
      '2020-09-13': { signups: 1 }, '2020-09-14': { signups: 1 }, '2020-09-15': { posts: 1 },
      '2020-09-16': { signups: 1, posts: 1, deliveries: 1, captions: 1 } }));
    expect(report.cohort).toEqual({ signedUp: 8, ageConfirmed: 1, connected: 1, posted: 3, delivered: 2, paying: 2 });
    // The period changes only the series and the cohort.
    const thirty = await createPrismaGrowthSource(inZone()).read({ asOf, days: 30 });
    expect({ ...report, days: 30, series: [], cohort: null }).toEqual({ ...thirty, series: [], cohort: null });
  });

  it('gives identical results under the UTC, Asia/Bangkok and America/Los_Angeles session time zones', async () => {
    const zones: string[] = [];
    const utc = await createPrismaGrowthSource(inZone('UTC', zones)).read({ asOf, days: 30 });
    const bangkok = await createPrismaGrowthSource(inZone('Asia/Bangkok', zones)).read({ asOf, days: 30 });
    const losAngeles = await createPrismaGrowthSource(inZone('America/Los_Angeles', zones)).read({ asOf, days: 30 });
    expect(zones).toEqual(['UTC', 'Asia/Bangkok', 'America/Los_Angeles']);
    expect(bangkok).toEqual(utc);
    expect(losAngeles).toEqual(utc);
  });

  it('reads inside a read-only transaction', async () => {
    const seen: string[] = [];
    const probe = new Proxy(prisma, { get(target, property) {
      if (property === '$transaction') {
        return (operation: (tx: Prisma.TransactionClient) => Promise<unknown>, options?: Parameters<PrismaClient['$transaction']>[1]) =>
          target.$transaction(async tx => {
            const result = await operation(tx);
            seen.push((await tx.$queryRaw<{ mode: string }[]>`SELECT current_setting('transaction_read_only') AS mode`)[0].mode);
            return result;
          }, options);
      }
      const value = Reflect.get(target, property, target);
      return typeof value === 'function' ? value.bind(target) : value;
    } }) as PrismaClient;
    await createPrismaGrowthSource(probe).read({ asOf, days: 30 });
    expect(seen).toEqual(['on']);
  });
});
