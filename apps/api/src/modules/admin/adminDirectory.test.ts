import { describe, expect, it } from 'vitest';
import {
  DIRECTORY_EXPORT_BATCH, DIRECTORY_EXPORT_LIMIT, DIRECTORY_PAGE_SIZE, DIRECTORY_TOTAL_CAP,
  decodeDirectoryCursor, directoryCsv, directoryCsvColumns, directoryCsvFilename, directoryTrialStatus,
  encodeDirectoryCursor, matchesDirectoryFilters, readDirectoryFilters, type DirectoryFilters, type DirectoryRow
} from './adminDirectory.js';
import { AdminError } from './trialAccess.js';

const asOf = new Date('2026-12-03T10:00:00.000Z');
const daysAgo = (days: number, ms = 0) => new Date(asOf.getTime() - days * 86400000 + ms).toISOString();
const row = (patch: Partial<DirectoryRow> = {}): DirectoryRow => ({
  id: 'u1', email: 'mali@example.com', displayName: 'Mali S.', createdAt: daysAgo(10), lastActiveAt: daysAgo(1),
  paidPlan: 'BASIC', paidExpiresAt: null, trial: null, trialStatus: 'NONE', postCount: 0, channelCount: 0, channels: [],
  billingProblem: false, noteCount: 0, ...patch
});
const invalid = (body: unknown, allowCursor = true) => {
  try { readDirectoryFilters(body, { allowCursor }); } catch (error) {
    return error instanceof AdminError && error.code === 'ADMIN_FILTER_INVALID' && error.status === 400;
  }
  return false;
};
const filters = (body: Record<string, unknown>) => readDirectoryFilters(body, { allowCursor: true }).filters;

describe('directory constants', () => {
  it('match the spec', () => {
    expect([DIRECTORY_PAGE_SIZE, DIRECTORY_TOTAL_CAP, DIRECTORY_EXPORT_LIMIT, DIRECTORY_EXPORT_BATCH]).toEqual([50, 10000, 50000, 1000]);
  });
});

describe('readDirectoryFilters', () => {
  it('accepts an empty or missing body as no filters', () => {
    expect(readDirectoryFilters({}, { allowCursor: true })).toEqual({ filters: {} });
    expect(readDirectoryFilters(undefined, { allowCursor: false })).toEqual({ filters: {} });
  });
  it('treats an empty string as not set and keeps only set keys', () => {
    const body = { query: '', plan: '', trial: '', signedUpFrom: '', signedUpThrough: '', activity: '', channel: '',
      billing: '', posts: '', notes: '', cursor: '' };
    expect(readDirectoryFilters(body, { allowCursor: true })).toEqual({ filters: {} });
    expect(filters({ query: '   ' })).toEqual({});
  });
  it('accepts every allowed value of every filter', () => {
    for (const plan of ['BASIC', 'STARTER', 'PRO', 'BUSINESS']) expect(filters({ plan })).toEqual({ plan });
    for (const trial of ['ACTIVE', 'NOT_STARTED', 'ENDED', 'NONE']) expect(filters({ trial })).toEqual({ trial });
    for (const activity of ['ACTIVE_7D', 'ACTIVE_30D', 'INACTIVE_30D', 'INACTIVE_90D']) expect(filters({ activity })).toEqual({ activity });
    for (const channel of ['ANY', 'NONE', 'TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS', 'THREADS']) {
      expect(filters({ channel })).toEqual({ channel });
    }
    expect(filters({ billing: 'PROBLEM' })).toEqual({ billing: 'PROBLEM' });
    for (const posts of ['SOME', 'NONE']) expect(filters({ posts })).toEqual({ posts });
    expect(filters({ notes: 'SOME' })).toEqual({ notes: 'SOME' });
    expect(filters({ signedUpFrom: '2026-11-01', signedUpThrough: '2026-11-01' }))
      .toEqual({ signedUpFrom: '2026-11-01', signedUpThrough: '2026-11-01' });
  });
  it('trims the query and keeps 120 characters', () => {
    expect(filters({ query: '  Mali ' })).toEqual({ query: 'Mali' });
    expect(filters({ query: 'x'.repeat(120) }).query).toHaveLength(120);
  });
  it('rejects bodies that are not plain objects and unknown keys', () => {
    for (const body of [null, [], ['plan'], 'plan', 5, true]) expect(invalid(body), JSON.stringify(body)).toBe(true);
    expect(invalid({ plan: 'PRO', extra: 1 })).toBe(true);
    expect(invalid({ view: 'members' })).toBe(true);
    expect(invalid(JSON.parse('{"__proto__":{"plan":"PRO"}}'))).toBe(true);
    expect(invalid({ constructor: 'x' })).toBe(true);
  });
  it('rejects a wrong type or value for each filter', () => {
    const bad: Record<string, unknown[]> = {
      query: [5, null, ['a'], { a: 1 }, 'x'.repeat(121)],
      plan: ['pro', 'FREE', 'SHOPEE', 1, null, ['PRO']],
      trial: ['REVOKED', 'EXPIRED', 'active', null],
      signedUpFrom: ['2026-13-01', '2026-02-30', '2026-1-01', '20261101', '2026-11-01T00:00:00Z', 1, null],
      signedUpThrough: ['2026-11-31', 'yesterday', null],
      activity: ['ACTIVE_14D', 'INACTIVE', null, 7],
      channel: ['SHOPEE_VIDEO', 'LAZADA_VIDEO', 'tiktok', 'SOME', null],
      billing: ['OK', 'NONE', true, null],
      posts: ['ANY', 'MANY', 0, null],
      notes: ['NONE', 'ANY', true, null],
      cursor: [5, null, 'x'.repeat(201)]
    };
    for (const [key, values] of Object.entries(bad)) {
      for (const value of values) expect(invalid({ [key]: value }), `${key}=${JSON.stringify(value)}`).toBe(true);
    }
  });
  it('rejects a sign-up window that starts after it ends', () => {
    expect(invalid({ signedUpFrom: '2026-11-02', signedUpThrough: '2026-11-01' })).toBe(true);
  });
  it('rejects any cursor key when cursors are not allowed', () => {
    expect(invalid({ cursor: '' }, false)).toBe(true);
    expect(invalid({ cursor: encodeDirectoryCursor({ createdAt: asOf.toISOString(), id: 'u1' }) }, false)).toBe(true);
    expect(readDirectoryFilters({ plan: 'PRO' }, { allowCursor: false })).toEqual({ filters: { plan: 'PRO' } });
  });
  it('returns the decoded cursor separately from the filters', () => {
    const cursor = encodeDirectoryCursor({ createdAt: '2026-11-01T00:00:00.000Z', id: 'u9' });
    expect(readDirectoryFilters({ plan: 'PRO', cursor }, { allowCursor: true }))
      .toEqual({ filters: { plan: 'PRO' }, cursor: { time: new Date('2026-11-01T00:00:00.000Z'), id: 'u9' } });
  });
});

describe('directory cursor', () => {
  it('round-trips the created time and id', () => {
    const encoded = encodeDirectoryCursor({ createdAt: '2026-11-01T01:02:03.456Z', id: 'fixture-mali' });
    expect(encoded).toMatch(/^[A-Za-z0-9_-]+$/);
    expect(JSON.parse(Buffer.from(encoded, 'base64url').toString('utf8'))).toEqual(['2026-11-01T01:02:03.456Z', 'fixture-mali']);
    expect(decodeDirectoryCursor(encoded)).toEqual({ time: new Date('2026-11-01T01:02:03.456Z'), id: 'fixture-mali' });
  });
  it('rejects tampered cursors', () => {
    const encode = (value: unknown) => Buffer.from(typeof value === 'string' ? value : JSON.stringify(value)).toString('base64url');
    for (const cursor of ['not json at all', encode('{'), encode({ time: 'x', id: 'y' }), encode(['2026-11-01T00:00:00.000Z']),
      encode(['2026-11-01T00:00:00Z', 'u1']), encode(['2026-11-01', 'u1']), encode(['2026-11-01T00:00:00.000Z', '']),
      encode(['2026-11-01T00:00:00.000Z', 5]), encode([123, 'u1']), encode(['2026-11-01T00:00:00.000Z', 'x'.repeat(129)]),
      encode(['2026-11-01T00:00:00.000Z', 'u1', 'extra']), encode('null')]) {
      expect(() => decodeDirectoryCursor(cursor), cursor).toThrow(AdminError);
      expect(invalid({ cursor }), cursor).toBe(true);
    }
  });
});

describe('directoryTrialStatus', () => {
  const trial = (startsAt: string, expiresAt: string, revokedAt: string | null = null) =>
    ({ userId: 'u1', plan: 'PRO' as const, startsAt, expiresAt, revokedAt, version: 1 });
  it('follows the spec rules at the boundaries', () => {
    expect(directoryTrialStatus(null, asOf)).toBe('NONE');
    expect(directoryTrialStatus(trial(asOf.toISOString(), daysAgo(-7)), asOf)).toBe('ACTIVE');
    expect(directoryTrialStatus(trial(daysAgo(0, 1), daysAgo(-7)), asOf)).toBe('NOT_STARTED');
    expect(directoryTrialStatus(trial(daysAgo(7), asOf.toISOString()), asOf)).toBe('ENDED');
    expect(directoryTrialStatus(trial(daysAgo(7), daysAgo(-7), daysAgo(1)), asOf)).toBe('ENDED');
    expect(directoryTrialStatus(trial(daysAgo(-1), daysAgo(-7), daysAgo(1)), asOf)).toBe('ENDED');
  });
});

describe('matchesDirectoryFilters', () => {
  const matches = (r: DirectoryRow, f: DirectoryFilters) => matchesDirectoryFilters(r, f, asOf);
  it('matches everything without filters', () => { expect(matches(row(), {})).toBe(true); });
  it('matches the query on email, display name (case-insensitive, literal) or the exact id', () => {
    expect(matches(row(), { query: 'MALI@' })).toBe(true);
    expect(matches(row(), { query: 'li s' })).toBe(true);
    expect(matches(row(), { query: 'u1' })).toBe(true);
    expect(matches(row(), { query: 'u' })).toBe(false);
    expect(matches(row(), { query: 'm%i' })).toBe(false);
    expect(matches(row({ email: '50%_off\\@example.com' }), { query: '%_off\\' })).toBe(true);
    expect(matches(row({ displayName: null }), { query: 'Mali S' })).toBe(false);
  });
  it('matches the purchased plan', () => {
    expect(matches(row(), { plan: 'BASIC' })).toBe(true);
    expect(matches(row(), { plan: 'PRO' })).toBe(false);
    expect(matches(row({ paidPlan: 'PRO' }), { plan: 'PRO' })).toBe(true);
  });
  it('matches the trial status as of the request time', () => {
    const trial = { userId: 'u1', plan: 'PRO' as const, startsAt: daysAgo(1), expiresAt: daysAgo(-6), revokedAt: null, version: 1 };
    expect(matches(row(), { trial: 'NONE' })).toBe(true);
    expect(matches(row({ trial }), { trial: 'ACTIVE' })).toBe(true);
    expect(matches(row({ trial }), { trial: 'NONE' })).toBe(false);
    expect(matches(row({ trial: { ...trial, startsAt: daysAgo(-1) } }), { trial: 'NOT_STARTED' })).toBe(true);
    expect(matches(row({ trial: { ...trial, expiresAt: asOf.toISOString() } }), { trial: 'ENDED' })).toBe(true);
    expect(matches(row({ trial: { ...trial, revokedAt: daysAgo(0) } }), { trial: 'ENDED' })).toBe(true);
    expect(matches(row({ trial }), { trial: 'ENDED' })).toBe(false);
  });
  it('matches the sign-up window with an inclusive through day', () => {
    const at = (createdAt: string) => row({ createdAt });
    const window = { signedUpFrom: '2026-11-01', signedUpThrough: '2026-11-30' };
    expect(matches(at('2026-11-01T00:00:00.000Z'), window)).toBe(true);
    expect(matches(at('2026-10-31T23:59:59.999Z'), window)).toBe(false);
    expect(matches(at('2026-11-30T23:59:59.999Z'), window)).toBe(true);
    expect(matches(at('2026-12-01T00:00:00.000Z'), window)).toBe(false);
    expect(matches(at('2026-12-01T00:00:00.000Z'), { signedUpFrom: '2026-12-01' })).toBe(true);
    expect(matches(at('2026-10-01T00:00:00.000Z'), { signedUpThrough: '2026-10-01' })).toBe(true);
  });
  it('matches activity windows, counting from sign-up when there is no recorded activity', () => {
    expect(matches(row({ lastActiveAt: daysAgo(7) }), { activity: 'ACTIVE_7D' })).toBe(true);
    expect(matches(row({ lastActiveAt: daysAgo(7, -1) }), { activity: 'ACTIVE_7D' })).toBe(false);
    expect(matches(row({ lastActiveAt: daysAgo(30) }), { activity: 'ACTIVE_30D' })).toBe(true);
    expect(matches(row({ lastActiveAt: null, createdAt: daysAgo(1) }), { activity: 'ACTIVE_30D' })).toBe(false);
    expect(matches(row({ lastActiveAt: daysAgo(30, -1) }), { activity: 'INACTIVE_30D' })).toBe(true);
    expect(matches(row({ lastActiveAt: daysAgo(30) }), { activity: 'INACTIVE_30D' })).toBe(false);
    expect(matches(row({ lastActiveAt: null, createdAt: daysAgo(31) }), { activity: 'INACTIVE_30D' })).toBe(true);
    expect(matches(row({ lastActiveAt: null, createdAt: daysAgo(29) }), { activity: 'INACTIVE_30D' })).toBe(false);
    expect(matches(row({ lastActiveAt: null, createdAt: daysAgo(91) }), { activity: 'INACTIVE_90D' })).toBe(true);
    expect(matches(row({ lastActiveAt: daysAgo(60), createdAt: daysAgo(200) }), { activity: 'INACTIVE_90D' })).toBe(false);
  });
  it('matches channels', () => {
    const connected = row({ channels: ['TIKTOK', 'THREADS'], channelCount: 2 });
    expect(matches(connected, { channel: 'ANY' })).toBe(true);
    expect(matches(row(), { channel: 'ANY' })).toBe(false);
    expect(matches(row(), { channel: 'NONE' })).toBe(true);
    expect(matches(connected, { channel: 'NONE' })).toBe(false);
    expect(matches(connected, { channel: 'THREADS' })).toBe(true);
    expect(matches(connected, { channel: 'YOUTUBE_SHORTS' })).toBe(false);
  });
  it('matches billing problems, posts and notes', () => {
    expect(matches(row({ billingProblem: true }), { billing: 'PROBLEM' })).toBe(true);
    expect(matches(row(), { billing: 'PROBLEM' })).toBe(false);
    expect(matches(row({ postCount: 3 }), { posts: 'SOME' })).toBe(true);
    expect(matches(row(), { posts: 'SOME' })).toBe(false);
    expect(matches(row(), { posts: 'NONE' })).toBe(true);
    expect(matches(row({ postCount: 1 }), { posts: 'NONE' })).toBe(false);
    expect(matches(row({ noteCount: 2 }), { notes: 'SOME' })).toBe(true);
    expect(matches(row(), { notes: 'SOME' })).toBe(false);
  });
  it('AND-s every set filter', () => {
    const r = row({ paidPlan: 'PRO', postCount: 2, channels: ['TIKTOK'], channelCount: 1 });
    expect(matches(r, { plan: 'PRO', posts: 'SOME', channel: 'TIKTOK' })).toBe(true);
    expect(matches(r, { plan: 'PRO', posts: 'SOME', channel: 'THREADS' })).toBe(false);
  });
});

describe('directoryCsv', () => {
  const header = ['รหัสบัญชี', 'อีเมล', 'ชื่อ', 'สมัครเมื่อ (UTC)', 'ใช้งานล่าสุด (UTC)', 'แพ็กเกจที่ซื้อ', 'สิ้นสุดแพ็กเกจ (UTC)',
    'สิทธิ์ทดลอง', 'แพ็กเกจทดลอง', 'ทดลองสิ้นสุด (UTC)', 'จำนวนโพสต์', 'จำนวนช่องทาง', 'ช่องทางที่เชื่อม', 'ปัญหาการชำระเงิน',
    'จำนวนบันทึกภายใน'];
  const lines = (csv: string) => csv.slice(1).split('\r\n');
  it('has the spec columns in order', () => {
    expect(directoryCsvColumns.map(c => c.header)).toEqual(header);
  });
  it('answers a header-only file for zero rows', () => {
    const csv = directoryCsv([]);
    expect(csv.startsWith('\ufeff')).toBe(true);
    expect(lines(csv)).toEqual([header.map(h => `"${h}"`).join(',')]);
  });
  it('writes labels, ISO times and empty cells for null', () => {
    const csv = directoryCsv([
      row({ id: 'u1', paidPlan: 'BASIC', displayName: null, lastActiveAt: null }),
      row({ id: 'u2', email: 'ploy@example.com', displayName: 'Ploy', createdAt: '2026-10-01T00:00:00.000Z', lastActiveAt: '2026-12-01T00:00:00.000Z',
        paidPlan: 'PRO', paidExpiresAt: '2027-01-01T00:00:00.000Z',
        trial: { userId: 'u2', plan: 'BUSINESS', startsAt: '2026-11-30T00:00:00.000Z', expiresAt: '2026-12-07T00:00:00.000Z', revokedAt: null, version: 2 },
        trialStatus: 'ACTIVE', postCount: 7, channelCount: 3, channels: ['TIKTOK', 'INSTAGRAM_REELS', 'THREADS'], billingProblem: true, noteCount: 2 })
    ]);
    const [, basic, pro] = lines(csv);
    expect(basic).toBe(['"u1"', '"mali@example.com"', '""', `"${daysAgo(10)}"`, '""', '"ฟรี"', '""', '"ไม่มี"', '""', '""',
      '"0"', '"0"', '""', '"ไม่มี"', '"0"'].join(','));
    expect(pro).toBe(['"u2"', '"ploy@example.com"', '"Ploy"', '"2026-10-01T00:00:00.000Z"', '"2026-12-01T00:00:00.000Z"', '"Pro"',
      '"2027-01-01T00:00:00.000Z"', '"ใช้งานอยู่"', '"Business"', '"2026-12-07T00:00:00.000Z"', '"7"', '"3"',
      '"TikTok / Instagram Reels / Threads"', '"มี"', '"2"'].join(','));
    expect(lines(directoryCsv([row({ paidPlan: 'STARTER', trialStatus: 'NOT_STARTED' })]))[1]).toContain('"Starter","",');
    expect(lines(directoryCsv([row({ trialStatus: 'ENDED' })]))[1]).toContain('"สิ้นสุดแล้ว"');
    expect(lines(directoryCsv([row({ trialStatus: 'NOT_STARTED' })]))[1]).toContain('"ยังไม่เริ่ม"');
    expect(lines(directoryCsv([row({ channels: ['YOUTUBE_SHORTS', 'FACEBOOK_REELS'] })]))[1]).toContain('"YouTube Shorts / Facebook Reels"');
    expect(lines(directoryCsv([row({ paidPlan: 'BUSINESS' })]))[1]).toContain('"Business"');
  });
  it('protects spreadsheet formulas and quotes', () => {
    const csv = directoryCsv([row({ email: '=HYPERLINK("x")@example.com', displayName: '+cmd' })]);
    expect(lines(csv)[1]).toContain(`"'=HYPERLINK(""x"")@example.com","'+cmd"`);
  });
  it('never writes fields outside the column list', () => {
    const csv = directoryCsv([{ ...row(), phone: '+66800000000', photoUrl: 'https://x' } as DirectoryRow]);
    expect(csv).not.toContain('+66800000000'); expect(csv).not.toContain('https://x');
  });
});

describe('directoryCsvFilename', () => {
  it('uses the UTC day of now', () => {
    expect(directoryCsvFilename(new Date('2026-12-03T23:59:59.999Z'))).toBe('postdee-members-20261203.csv');
    expect(directoryCsvFilename(new Date('2027-01-01T00:00:00.000Z'))).toBe('postdee-members-20270101.csv');
  });
});
