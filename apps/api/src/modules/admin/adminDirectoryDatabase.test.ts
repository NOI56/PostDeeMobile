import { randomUUID } from 'node:crypto';
import { PrismaClient, type Prisma } from '@prisma/client';
import { afterAll, beforeAll, describe, expect, it } from 'vitest';
import { createPrismaDirectorySource, type DirectorySourceOptions } from './adminDirectoryStore.js';
import { compareDirectoryRows, decodeDirectoryCursor, matchesDirectoryFilters, type DirectoryCursor, type DirectoryFilters,
  type DirectoryRow } from './adminDirectory.js';

// This suite owns synthetic fixtures only. Never accept an app/staging database.
const databaseUrl = process.env.ADMIN_TEST_DATABASE_URL;
if (databaseUrl) {
  const url = new URL(databaseUrl);
  if (url.protocol !== 'postgresql:' || url.hostname !== '127.0.0.1' ||
      url.port !== '55439' || url.pathname !== '/postdee_admin_fixture') {
    throw new Error('Admin directory tests require the dedicated loopback fixture database on port 55439');
  }
}

// The fixture database is shared with other admin suites that may run at the
// same time, so every read passes query: <prefix> (the e-mail of every
// fixture member contains it) and only this suite's rows are ever seen.
const t = (iso: string) => new Date(iso);
const asOf = t('2026-06-15T10:00:00.000Z');
const day = 86400000;
const ago = (ms: number) => new Date(asOf.getTime() - ms);

describe.skipIf(!databaseUrl).sequential('admin directory read on isolated PostgreSQL', () => {
  const prisma = new PrismaClient({ datasources: { db: { url: databaseUrl ?? 'postgresql://unused@127.0.0.1:55439/postdee_admin_fixture' } } });
  const prefix = `admindir-${randomUUID()}`;
  const pagePrefix = `admindirpage-${randomUUID()}`;
  let order = 0;
  const id = (label: string) => `${prefix}-${label}`;
  const user = async (label: string, data: Partial<Prisma.UserCreateManyInput> = {}) => {
    const userId = id(label);
    // Distinct default sign-up times about 100 days ago; active yesterday unless overridden.
    const createdAt = new Date(t('2026-03-07T10:00:00.000Z').getTime() + order++ * 60000);
    await prisma.user.create({ data: { id: userId, firebaseUid: userId, email: `${userId}@example.test`, displayName: label,
      createdAt, updatedAt: createdAt, lastActiveAt: ago(day), ...data } });
    return userId;
  };
  const subscription = (userId: string, plan: 'BASIC' | 'STARTER' | 'PRO' | 'BUSINESS', status: 'ACTIVE' | 'PAST_DUE' | 'CANCELED',
    currentPeriodEnd: Date | null) => prisma.subscription.create({ data: { userId, plan, status, currentPeriodEnd } });
  const extraSets = (userId: string, status: 'ACTIVE' | 'BILLING_ISSUE' | 'EXPIRED', periodEnd: Date | null) =>
    prisma.extraAccountSetSubscription.create({ data: { userId, productId: 'fixture_extra_sets', boughtSets: 1, status, periodEnd,
      store: 'PLAY_STORE', environment: 'SANDBOX' } });
  const trial = (userId: string, plan: 'STARTER' | 'PRO' | 'BUSINESS', startsAt: Date, expiresAt: Date, revokedAt: Date | null = null) =>
    prisma.adminTrialAccess.create({ data: { userId, plan, startsAt, expiresAt, revokedAt, version: 1 } });
  const connection = (userId: string, platform: 'TIKTOK' | 'YOUTUBE_SHORTS' | 'THREADS', setNumber: number) =>
    prisma.socialConnection.create({ data: { userId, platform, setNumber, postPeerAccountId: `${userId}-${platform}-${setNumber}` } });
  const post = (userId: string) => prisma.post.create({ data: { userId, caption: 'Synthetic directory fixture',
    videoS3Key: 'fixture/not-uploaded.mp4', selectedPlatforms: ['TIKTOK'], status: 'QUEUED' } });
  const note = (userId: string, n: number) => prisma.adminMemberNote.create({ data: { id: randomUUID(), userId, authorId: 'fixture-owner',
    body: `Synthetic note ${n}`, createdAt: ago(n * 60000) } });

  const source = (options?: DirectorySourceOptions, client: PrismaClient = prisma) => createPrismaDirectorySource(client, options);
  // Counts the snapshot transactions a source opens and checks each is read-only.
  const probe = () => {
    const modes: string[] = [];
    const client = new Proxy(prisma, { get(target, property) {
      if (property === '$transaction') {
        return (operation: (tx: Prisma.TransactionClient) => Promise<unknown>, options?: Parameters<PrismaClient['$transaction']>[1]) =>
          target.$transaction(async tx => {
            const result = await operation(tx);
            modes.push((await tx.$queryRaw<{ mode: string }[]>`SELECT current_setting('transaction_read_only') AS mode`)[0].mode);
            return result;
          }, options);
      }
      const value = Reflect.get(target, property, target);
      return typeof value === 'function' ? value.bind(target) : value;
    } }) as PrismaClient;
    return { client, modes };
  };
  const search = async (filters: DirectoryFilters, options?: DirectorySourceOptions) =>
    source(options).search({ filters: { query: prefix, ...filters }, asOf });
  const labels = async (filters: DirectoryFilters) => {
    const page = await search(filters);
    expect(page.nextCursor).toBeUndefined();
    expect(page.total).toBe(page.rows.length);
    return page.rows.map(r => r.id.slice(prefix.length + 1)).sort();
  };
  let all: DirectoryRow[] = [];

  beforeAll(async () => {
    const pro = await user('pro', { displayName: 'Pro Member', createdAt: t('2026-03-01T00:00:00.000Z'), lastActiveAt: t('2026-06-14T08:00:00.000Z') });
    await subscription(pro, 'PRO', 'ACTIVE', null);
    await trial(pro, 'BUSINESS', ago(day), new Date(asOf.getTime() + 6 * day));
    await connection(pro, 'THREADS', 1); await connection(pro, 'TIKTOK', 1); await connection(pro, 'TIKTOK', 2);
    await post(pro); await post(pro);
    await note(pro, 1); await note(pro, 2);
    // Plans: one ending exactly at asOf no longer counts, 1 ms later still does.
    await subscription(await user('plan-ends-now'), 'STARTER', 'ACTIVE', asOf);
    await subscription(await user('plan-ends-later'), 'BUSINESS', 'ACTIVE', new Date(asOf.getTime() + 1));
    await subscription(await user('past-due'), 'PRO', 'PAST_DUE', null);
    await subscription(await user('canceled'), 'STARTER', 'CANCELED', null);
    await subscription(await user('basic-sub'), 'BASIC', 'ACTIVE', null);
    // Extra account sets: a billing problem counts while its period lasts.
    const extraIssue = await user('extra-issue');
    await subscription(extraIssue, 'PRO', 'ACTIVE', new Date(asOf.getTime() + 30 * day));
    await extraSets(extraIssue, 'BILLING_ISSUE', new Date(asOf.getTime() + day));
    await extraSets(await user('extra-issue-ended'), 'BILLING_ISSUE', asOf);
    await extraSets(await user('extra-issue-open'), 'BILLING_ISSUE', null);
    await extraSets(await user('extra-active'), 'ACTIVE', new Date(asOf.getTime() + day));
    // Trials at their boundaries.
    await trial(await user('trial-starts-now'), 'PRO', asOf, new Date(asOf.getTime() + 7 * day));
    await trial(await user('trial-future'), 'STARTER', new Date(asOf.getTime() + 1), new Date(asOf.getTime() + 7 * day));
    await trial(await user('trial-revoked'), 'PRO', ago(day), new Date(asOf.getTime() + 6 * day), ago(3600000));
    await trial(await user('trial-expired'), 'PRO', ago(7 * day), asOf);
    // Sign-up window 2026-05-01 through 2026-05-31.
    await user('signup-before', { createdAt: t('2026-04-30T23:59:59.999Z') });
    await user('signup-first', { createdAt: t('2026-05-01T00:00:00.000Z') });
    await user('signup-last', { createdAt: t('2026-05-31T23:59:59.999Z') });
    await user('signup-after', { createdAt: t('2026-06-01T00:00:00.000Z') });
    // Activity windows; without lastActiveAt the sign-up time counts.
    await user('active-7d-edge', { lastActiveAt: ago(7 * day) });
    await user('active-7d-out', { lastActiveAt: ago(7 * day + 1) });
    await user('active-30d-edge', { lastActiveAt: ago(30 * day) });
    await user('inactive-30d', { lastActiveAt: ago(30 * day + 1) });
    await user('never-old', { lastActiveAt: null, createdAt: ago(30 * day + 1) });
    await user('never-new', { lastActiveAt: null, createdAt: ago(30 * day) });
    await user('never-ancient', { lastActiveAt: null, createdAt: ago(90 * day + 1) });
    await user('stale-old-signup', { lastActiveAt: ago(89 * day), createdAt: ago(200 * day) });
    await connection(await user('youtube'), 'YOUTUBE_SHORTS', 1);
    await user('percent', { displayName: `${prefix} 50%_off\\x` });
    // Found only by its exact id: neither e-mail nor name contains the prefix.
    await prisma.user.create({ data: { id: id('idonly'), firebaseUid: id('idonly'), email: `x${randomUUID()}@example.test` } });
    // Paging fixtures: 61 members, four sharing each sign-up second.
    await prisma.user.createMany({ data: Array.from({ length: 61 }, (_, i) => {
      const userId = `${pagePrefix}-${String(i).padStart(2, '0')}`;
      const createdAt = new Date(t('2026-02-01T00:00:00.000Z').getTime() + Math.floor(i / 4) * 1000);
      return { id: userId, firebaseUid: userId, email: `${userId}@example.test`, createdAt, updatedAt: createdAt };
    }) });
    const read = await source().exportRows({ filters: { query: prefix }, asOf, limit: 1000 });
    if (read.tooMany) throw new Error('fixture read failed');
    all = read.rows;
  });
  afterAll(async () => {
    await prisma.user.deleteMany({ where: { OR: [{ id: { startsWith: prefix } }, { id: { startsWith: pagePrefix } }] } });
    await prisma.$disconnect();
  });

  it('sees only this suite\'s members, newest sign-up first', () => {
    expect(all).toHaveLength(28);
    expect(all.every(r => r.id.startsWith(prefix) && r.id !== id('idonly'))).toBe(true);
    expect(all.map(r => r.id)).toEqual([...all].sort(compareDirectoryRows).map(r => r.id));
    expect(all[0].id).toBe(id('signup-after'));
  });
  it('builds every row field from the member\'s records', () => {
    expect(all.find(r => r.id === id('pro'))).toEqual({ id: id('pro'), email: `${id('pro')}@example.test`, displayName: 'Pro Member',
      createdAt: '2026-03-01T00:00:00.000Z', lastActiveAt: '2026-06-14T08:00:00.000Z', paidPlan: 'PRO', paidExpiresAt: null,
      trial: { userId: id('pro'), plan: 'BUSINESS', startsAt: ago(day).toISOString(), expiresAt: '2026-06-21T10:00:00.000Z', revokedAt: null, version: 1 },
      trialStatus: 'ACTIVE', postCount: 2, channelCount: 3, channels: ['TIKTOK', 'THREADS'], billingProblem: false, noteCount: 2 });
    expect(all.find(r => r.id === id('plan-ends-now'))).toMatchObject({ paidPlan: 'BASIC', paidExpiresAt: asOf.toISOString() });
    expect(all.find(r => r.id === id('plan-ends-later'))).toMatchObject({ paidPlan: 'BUSINESS', paidExpiresAt: '2026-06-15T10:00:00.001Z' });
    expect(all.find(r => r.id === id('past-due'))).toMatchObject({ paidPlan: 'BASIC', billingProblem: true });
    expect(all.find(r => r.id === id('never-old'))).toMatchObject({ lastActiveAt: null, trial: null, trialStatus: 'NONE', channels: [],
      channelCount: 0, postCount: 0, noteCount: 0, billingProblem: false });
    expect(all.find(r => r.id === id('trial-revoked'))).toMatchObject({ trialStatus: 'ENDED', trial: { revokedAt: ago(3600000).toISOString() } });
    expect(all.find(r => r.id === id('trial-future'))?.trialStatus).toBe('NOT_STARTED');
  });
  it('filters by purchased plan', async () => {
    expect(await labels({ plan: 'PRO' })).toEqual(['extra-issue', 'pro']);
    expect(await labels({ plan: 'STARTER' })).toEqual([]);
    expect(await labels({ plan: 'BUSINESS' })).toEqual(['plan-ends-later']);
    const basic = await labels({ plan: 'BASIC' });
    expect(basic).toHaveLength(25);
    expect(basic).toEqual(expect.arrayContaining(['plan-ends-now', 'past-due', 'canceled', 'basic-sub', 'never-old']));
  });
  it('filters by trial status', async () => {
    expect(await labels({ trial: 'ACTIVE' })).toEqual(['pro', 'trial-starts-now']);
    expect(await labels({ trial: 'NOT_STARTED' })).toEqual(['trial-future']);
    expect(await labels({ trial: 'ENDED' })).toEqual(['trial-expired', 'trial-revoked']);
    expect(await labels({ trial: 'NONE' })).toHaveLength(23);
  });
  it('filters by sign-up window with an inclusive through day', async () => {
    // never-old and never-new signed up 30 days before asOf, on 2026-05-16.
    expect(await labels({ signedUpFrom: '2026-05-01', signedUpThrough: '2026-05-31' })).toEqual(['never-new', 'never-old', 'signup-first', 'signup-last']);
    expect(await labels({ signedUpFrom: '2026-06-01' })).toEqual(['signup-after']);
    expect(await labels({ signedUpFrom: '2026-04-30', signedUpThrough: '2026-04-30' })).toEqual(['signup-before']);
  });
  it('filters by activity, counting from sign-up without recorded activity', async () => {
    const active7 = await labels({ activity: 'ACTIVE_7D' });
    expect(active7).toContain('active-7d-edge');
    expect(active7).not.toEqual(expect.arrayContaining(['active-7d-out']));
    expect(active7.some(l => l.startsWith('never-'))).toBe(false);
    const active30 = await labels({ activity: 'ACTIVE_30D' });
    expect(active30).toEqual(expect.arrayContaining(['active-7d-out', 'active-30d-edge']));
    expect(active30.filter(l => ['inactive-30d', 'never-old', 'never-new', 'never-ancient', 'stale-old-signup'].includes(l))).toEqual([]);
    expect(await labels({ activity: 'INACTIVE_30D' })).toEqual(['inactive-30d', 'never-ancient', 'never-old', 'stale-old-signup']);
    expect(await labels({ activity: 'INACTIVE_90D' })).toEqual(['never-ancient']);
  });
  it('filters by channels, billing problems, posts and notes', async () => {
    expect(await labels({ channel: 'ANY' })).toEqual(['pro', 'youtube']);
    expect(await labels({ channel: 'NONE' })).toHaveLength(26);
    expect(await labels({ channel: 'TIKTOK' })).toEqual(['pro']);
    expect(await labels({ channel: 'THREADS' })).toEqual(['pro']);
    expect(await labels({ channel: 'YOUTUBE_SHORTS' })).toEqual(['youtube']);
    expect(await labels({ channel: 'INSTAGRAM_REELS' })).toEqual([]);
    expect(await labels({ billing: 'PROBLEM' })).toEqual(['extra-issue', 'extra-issue-open', 'past-due']);
    expect(await labels({ posts: 'SOME' })).toEqual(['pro']);
    expect(await labels({ posts: 'NONE' })).toHaveLength(27);
    expect(await labels({ notes: 'SOME' })).toEqual(['pro']);
  });
  it('AND-s combined filters', async () => {
    expect(await labels({ plan: 'PRO', billing: 'PROBLEM' })).toEqual(['extra-issue']);
    expect(await labels({ channel: 'ANY', posts: 'NONE' })).toEqual(['youtube']);
    expect(await labels({ plan: 'BASIC', trial: 'ENDED', activity: 'ACTIVE_7D' })).toEqual(['trial-expired', 'trial-revoked']);
    expect(await labels({ plan: 'PRO', notes: 'SOME', trial: 'ACTIVE', channel: 'THREADS', activity: 'ACTIVE_7D', signedUpThrough: '2026-03-01' })).toEqual(['pro']);
  });
  it('agrees with the in-memory matcher for every single filter value', async () => {
    const values: DirectoryFilters[] = [
      ...['BASIC', 'STARTER', 'PRO', 'BUSINESS'].map(plan => ({ plan }) as DirectoryFilters),
      ...['ACTIVE', 'NOT_STARTED', 'ENDED', 'NONE'].map(trial => ({ trial }) as DirectoryFilters),
      ...['ACTIVE_7D', 'ACTIVE_30D', 'INACTIVE_30D', 'INACTIVE_90D'].map(activity => ({ activity }) as DirectoryFilters),
      ...['ANY', 'NONE', 'TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS', 'THREADS'].map(channel => ({ channel }) as DirectoryFilters),
      { billing: 'PROBLEM' }, { posts: 'SOME' }, { posts: 'NONE' }, { notes: 'SOME' },
      { signedUpFrom: '2026-05-01' }, { signedUpThrough: '2026-04-30' }, { signedUpFrom: '2026-05-16', signedUpThrough: '2026-05-16' }];
    for (const filters of values) {
      const got = (await search(filters)).rows.map(r => r.id);
      const want = all.filter(r => matchesDirectoryFilters(r, { query: prefix, ...filters }, asOf)).map(r => r.id);
      expect(got, JSON.stringify(filters)).toEqual(want);
    }
  });
  it('searches e-mail and name literally and the id exactly', async () => {
    const run = async (query: string) => (await source().search({ filters: { query }, asOf })).rows.map(r => r.id);
    expect(await run(`${prefix} 50%_off\\x`)).toEqual([id('percent')]);
    expect(await run(`${prefix.toUpperCase()} 50%_OFF`)).toEqual([id('percent')]);
    expect(await run(`${prefix} 5_%`)).toEqual([]);
    expect(await run(`${prefix} 50%%off`)).toEqual([]);
    expect(await run(id('idonly'))).toEqual([id('idonly')]);
    expect(await run(id('idonl'))).toEqual([]);
    expect(await run(`${id('pro')}@example`)).toEqual([id('pro')]);
  });
  it('pages by keyset over ties without duplicates or gaps, in one read-only snapshot per page', async () => {
    const { client, modes } = probe();
    const seen: string[] = [];
    let cursor: DirectoryCursor | undefined; let pages = 0;
    do {
      const page = await source({}, client).search({ filters: { query: pagePrefix }, cursor, asOf });
      expect(page.total).toBe(61); expect(page.totalCapped).toBe(false);
      seen.push(...page.rows.map(r => r.id));
      cursor = page.nextCursor ? decodeDirectoryCursor(page.nextCursor) : undefined;
      if (cursor) expect(cursor).toEqual({ time: new Date(page.rows.at(-1)!.createdAt), id: page.rows.at(-1)!.id });
      pages += 1;
    } while (cursor);
    expect(pages).toBe(2);
    expect(modes).toEqual(['on', 'on']);
    expect(seen).toHaveLength(61); expect(new Set(seen).size).toBe(61);
    const expected = Array.from({ length: 61 }, (_, i) => `${pagePrefix}-${String(i).padStart(2, '0')}`).reverse();
    expect(seen).toEqual(expected);
    // The page boundary falls inside a group of four members sharing one sign-up second.
    expect(seen[49].slice(-2)).toBe('11'); expect(seen[50].slice(-2)).toBe('10');
  });
  it('caps the total', async () => {
    const read = (totalCap: number) => source({ totalCap }).search({ filters: { query: pagePrefix }, asOf });
    expect(await read(25)).toMatchObject({ total: 25, totalCapped: true });
    expect(await read(60)).toMatchObject({ total: 60, totalCapped: true });
    expect(await read(61)).toMatchObject({ total: 61, totalCapped: false });
    expect((await read(25)).rows).toHaveLength(50);
  });
  it('counts first, then exports in keyset batches, one snapshot per read, and refuses past the limit', async () => {
    const run = async (limit: number) => {
      const { client, modes } = probe();
      const result = await source({ exportBatch: 7 }, client).exportRows({ filters: { query: pagePrefix }, asOf, limit });
      return { result, modes };
    };
    const whole = await run(61);
    if (whole.result.tooMany) throw new Error('expected rows');
    expect(whole.result.rows.map(r => r.id)).toEqual(Array.from({ length: 61 }, (_, i) => `${pagePrefix}-${String(i).padStart(2, '0')}`).reverse());
    // One capped count, then batches of 7: eight full batches and one that asks for 6 (limit + 1 - 56) and gets 5.
    expect(whole.modes).toEqual(Array(10).fill('on'));
    expect(whole.result.asOf).toBe(asOf.toISOString());
    const tooMany = await run(60);
    expect(tooMany.result).toEqual({ tooMany: true, asOf: asOf.toISOString() });
    // The capped count already sees 61 > 60: no batch is read.
    expect(tooMany.modes).toHaveLength(1);
    const early = await run(20);
    expect(early.result.tooMany).toBe(true);
    expect(early.modes).toHaveLength(1);
    const filtered = await source({ exportBatch: 7 }).exportRows({ filters: { query: prefix, billing: 'PROBLEM' }, asOf, limit: 3 });
    expect(filtered.tooMany).toBe(false);
    if (!filtered.tooMany) expect(filtered.rows.map(r => r.id).sort()).toEqual([id('extra-issue'), id('extra-issue-open'), id('past-due')]);
  });
});
