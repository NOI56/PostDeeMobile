// Advanced member search and the whole-set CSV export (admin console page
// "directory"): filter validation, the keyset cursor, the in-memory matcher
// used by the preview and tests, and the CSV. The database side is
// adminDirectoryStore.ts; the routes are adminDirectoryRoutes.ts.
import { toCsv } from './adminReports.js';
import { AdminError, type TrialAccess } from './trialAccess.js';

export const DIRECTORY_PAGE_SIZE = 50;
export const DIRECTORY_TOTAL_CAP = 10000;
export const DIRECTORY_EXPORT_LIMIT = 50000;
export const DIRECTORY_EXPORT_BATCH = 1000;

export const directoryPlans = ['BASIC', 'STARTER', 'PRO', 'BUSINESS'] as const;
export const directoryTrialStatuses = ['ACTIVE', 'NOT_STARTED', 'ENDED', 'NONE'] as const;
export const directoryActivities = ['ACTIVE_7D', 'ACTIVE_30D', 'INACTIVE_30D', 'INACTIVE_90D'] as const;
/** Connected platforms in the fixed order rows list them; the reminder platforms last. */
export const directoryPlatforms = ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS', 'THREADS',
  'INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP'] as const;
export const directoryChannelFilters = ['ANY', 'NONE', ...directoryPlatforms] as const;
export type DirectoryPlan = typeof directoryPlans[number];
export type DirectoryTrialStatus = typeof directoryTrialStatuses[number];
export type DirectoryActivity = typeof directoryActivities[number];
export type DirectoryPlatform = typeof directoryPlatforms[number];
export type DirectoryChannelFilter = typeof directoryChannelFilters[number];

/** The validated filters; only keys that are set are present. */
export type DirectoryFilters = {
  query?: string; plan?: DirectoryPlan; trial?: DirectoryTrialStatus; signedUpFrom?: string; signedUpThrough?: string;
  activity?: DirectoryActivity; channel?: DirectoryChannelFilter; billing?: 'PROBLEM'; posts?: 'SOME' | 'NONE'; notes?: 'SOME';
};
export type DirectoryCursor = { time: Date; id: string };
export type DirectoryRow = {
  id: string; email: string; displayName: string | null; createdAt: string; lastActiveAt: string | null;
  paidPlan: DirectoryPlan; paidExpiresAt: string | null; trial: TrialAccess | null; trialStatus: DirectoryTrialStatus;
  postCount: number; channelCount: number; channels: DirectoryPlatform[]; billingProblem: boolean; noteCount: number;
};

const invalid = () => new AdminError('ADMIN_FILTER_INVALID', 400);
const isPlainBody = (value: unknown): value is Record<string, unknown> =>
  !!value && typeof value === 'object' && !Array.isArray(value);
const choices: Record<string, readonly string[]> = {
  plan: directoryPlans, trial: directoryTrialStatuses, activity: directoryActivities, channel: directoryChannelFilters,
  billing: ['PROBLEM'], posts: ['SOME', 'NONE'], notes: ['SOME']
};
const filterKeys = ['query', 'plan', 'trial', 'signedUpFrom', 'signedUpThrough', 'activity', 'channel', 'billing', 'posts', 'notes'];

// Same rule as the date() helper of /view in adminRoutes.ts: a real UTC day.
const readDay = (value: string) => {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value) || !Number.isFinite(Date.parse(value))) throw invalid();
  const parsed = new Date(`${value}T00:00:00.000Z`);
  if (parsed.toISOString().slice(0, 10) !== value) throw invalid();
  return parsed;
};

export const encodeDirectoryCursor = (row: { createdAt: string; id: string }) =>
  Buffer.from(JSON.stringify([row.createdAt, row.id])).toString('base64url');
// Validated like readTimeCursor in adminDataSource.ts, plus exactly two items.
export const decodeDirectoryCursor = (cursor: string): DirectoryCursor => {
  try {
    const parsed: unknown = JSON.parse(Buffer.from(cursor, 'base64url').toString('utf8'));
    if (!Array.isArray(parsed) || parsed.length !== 2) throw new Error();
    const [time, id] = parsed as unknown[];
    if (typeof time !== 'string' || typeof id !== 'string' || !id || id.length > 128 || new Date(time).toISOString() !== time) throw new Error();
    return { time: new Date(time), id };
  } catch { throw invalid(); }
};

/** Strict body validation; any unknown key, wrong type or value is 400 ADMIN_FILTER_INVALID. */
export const readDirectoryFilters = (body: unknown, { allowCursor }: { allowCursor: boolean }):
  { filters: DirectoryFilters; cursor?: DirectoryCursor } => {
  const input = body === undefined ? {} : body;
  if (!isPlainBody(input)) throw invalid();
  const allowed = allowCursor ? [...filterKeys, 'cursor'] : filterKeys;
  if (Object.keys(input).some(key => !allowed.includes(key))) throw invalid();
  const filters: Record<string, string> = {};
  for (const key of filterKeys) {
    const value = input[key];
    if (value === undefined) continue;
    if (typeof value !== 'string') throw invalid();
    if (key === 'query') {
      if (value.length > 120) throw invalid();
      const query = value.trim();
      if (query) filters.query = query;
      continue;
    }
    if (value === '') continue;
    if (key === 'signedUpFrom' || key === 'signedUpThrough') readDay(value);
    else if (!choices[key].includes(value)) throw invalid();
    filters[key] = value;
  }
  if (filters.signedUpFrom && filters.signedUpThrough && filters.signedUpFrom > filters.signedUpThrough) throw invalid();
  let cursor: DirectoryCursor | undefined;
  if (input.cursor !== undefined) {
    if (typeof input.cursor !== 'string' || input.cursor.length > 200) throw invalid();
    if (input.cursor) cursor = decodeDirectoryCursor(input.cursor);
  }
  return { filters: filters as DirectoryFilters, ...(cursor ? { cursor } : {}) };
};

const dayMs = 86400000;
const activityDays: Record<DirectoryActivity, number> = { ACTIVE_7D: 7, ACTIVE_30D: 30, INACTIVE_30D: 30, INACTIVE_90D: 90 };
/** Time bounds of the filters as of asOf, shared by the database and memory sources so they cannot drift. */
export const directoryBounds = (filters: DirectoryFilters, asOf: Date) => ({
  signedUpFrom: filters.signedUpFrom ? readDay(filters.signedUpFrom) : undefined,
  // Inclusive through day: before the next day's 00:00 UTC.
  signedUpUntil: filters.signedUpThrough ? new Date(readDay(filters.signedUpThrough).getTime() + dayMs) : undefined,
  // ACTIVE_nD: lastActiveAt >= activeSince.
  activeSince: filters.activity?.startsWith('ACTIVE_') ? new Date(asOf.getTime() - activityDays[filters.activity] * dayMs) : undefined,
  // INACTIVE_nD: COALESCE(lastActiveAt, createdAt) < inactiveBefore.
  inactiveBefore: filters.activity?.startsWith('INACTIVE_') ? new Date(asOf.getTime() - activityDays[filters.activity] * dayMs) : undefined
});

// Trial status as of asOf; ENDED wins over NOT_STARTED, so the four values
// never overlap (same as the trial filter in adminDirectoryStore.ts).
export const directoryTrialStatus = (trial: TrialAccess | null, asOf: Date): DirectoryTrialStatus => {
  if (!trial) return 'NONE';
  if (trial.revokedAt || Date.parse(trial.expiresAt) <= asOf.getTime()) return 'ENDED';
  return Date.parse(trial.startsAt) > asOf.getTime() ? 'NOT_STARTED' : 'ACTIVE';
};

/** The memory source's matcher: the same meaning as the Prisma where clause. */
export const matchesDirectoryFilters = (row: DirectoryRow, filters: DirectoryFilters, asOf: Date): boolean => {
  const bounds = directoryBounds(filters, asOf);
  const created = Date.parse(row.createdAt);
  const lastActive = row.lastActiveAt === null ? null : Date.parse(row.lastActiveAt);
  if (filters.query) {
    const query = filters.query.toLowerCase();
    if (row.id !== filters.query && !row.email.toLowerCase().includes(query) && !(row.displayName ?? '').toLowerCase().includes(query)) return false;
  }
  if (filters.plan && row.paidPlan !== filters.plan) return false;
  if (filters.trial && directoryTrialStatus(row.trial, asOf) !== filters.trial) return false;
  if (bounds.signedUpFrom && created < bounds.signedUpFrom.getTime()) return false;
  if (bounds.signedUpUntil && created >= bounds.signedUpUntil.getTime()) return false;
  if (bounds.activeSince && (lastActive === null || lastActive < bounds.activeSince.getTime())) return false;
  if (bounds.inactiveBefore && (lastActive ?? created) >= bounds.inactiveBefore.getTime()) return false;
  if (filters.channel === 'ANY' && row.channels.length === 0) return false;
  if (filters.channel === 'NONE' && row.channels.length > 0) return false;
  if (filters.channel && filters.channel !== 'ANY' && filters.channel !== 'NONE' && !row.channels.includes(filters.channel)) return false;
  if (filters.billing === 'PROBLEM' && !row.billingProblem) return false;
  if (filters.posts === 'SOME' && row.postCount === 0) return false;
  if (filters.posts === 'NONE' && row.postCount > 0) return false;
  if (filters.notes === 'SOME' && row.noteCount === 0) return false;
  return true;
};

/** Newest sign-up first, then id descending (the database order for plain ids). */
export const compareDirectoryRows = (a: { createdAt: string; id: string }, b: { createdAt: string; id: string }) =>
  Date.parse(b.createdAt) - Date.parse(a.createdAt) || (a.id < b.id ? 1 : a.id > b.id ? -1 : 0);

const planLabels: Record<string, string> = { BASIC: 'ฟรี', STARTER: 'Starter', PRO: 'Pro', BUSINESS: 'Business' };
const trialLabels: Record<DirectoryTrialStatus, string> = { NONE: 'ไม่มี', ACTIVE: 'ใช้งานอยู่', NOT_STARTED: 'ยังไม่เริ่ม', ENDED: 'สิ้นสุดแล้ว' };
const platformLabels: Record<DirectoryPlatform, string> = { TIKTOK: 'TikTok', YOUTUBE_SHORTS: 'YouTube Shorts',
  INSTAGRAM_REELS: 'Instagram Reels', FACEBOOK_REELS: 'Facebook Reels', THREADS: 'Threads',
  INSTAGRAM_PERSONAL: 'IG ส่วนตัว (แจ้งเตือน)', FACEBOOK_PROFILE: 'FB โปรไฟล์ส่วนตัว (แจ้งเตือน)',
  FACEBOOK_GROUP: 'FB กลุ่ม (แจ้งเตือน)' };
/** The export columns in order. Never note text, phone numbers, photos, social account names, captions or payment details. */
export const directoryCsvColumns: readonly { header: string; value: (row: DirectoryRow) => string | number | null }[] = [
  { header: 'รหัสบัญชี', value: r => r.id },
  { header: 'อีเมล', value: r => r.email },
  { header: 'ชื่อ', value: r => r.displayName },
  { header: 'สมัครเมื่อ (UTC)', value: r => r.createdAt },
  { header: 'ใช้งานล่าสุด (UTC)', value: r => r.lastActiveAt },
  { header: 'แพ็กเกจที่ซื้อ', value: r => planLabels[r.paidPlan] ?? r.paidPlan },
  { header: 'สิ้นสุดแพ็กเกจ (UTC)', value: r => r.paidExpiresAt },
  { header: 'สิทธิ์ทดลอง', value: r => trialLabels[r.trialStatus] },
  { header: 'แพ็กเกจทดลอง', value: r => r.trial ? planLabels[r.trial.plan] ?? r.trial.plan : null },
  { header: 'ทดลองสิ้นสุด (UTC)', value: r => r.trial?.expiresAt ?? null },
  { header: 'จำนวนโพสต์', value: r => r.postCount },
  { header: 'จำนวนช่องทาง', value: r => r.channelCount },
  { header: 'ช่องทางที่เชื่อม', value: r => r.channels.map(p => platformLabels[p]).join(' / ') },
  { header: 'ปัญหาการชำระเงิน', value: r => r.billingProblem ? 'มี' : 'ไม่มี' },
  { header: 'จำนวนบันทึกภายใน', value: r => r.noteCount }
];
/** Built with toCsv (BOM, CRLF, formula protection); zero rows give the header line only. */
export const directoryCsv = (rows: DirectoryRow[]) => {
  if (rows.length) return toCsv(rows.map(row => Object.fromEntries(directoryCsvColumns.map(c => [c.header, c.value(row)]))));
  // toCsv([]) has no keys: take only the header line of a one-row file (headers hold no line breaks).
  return toCsv([Object.fromEntries(directoryCsvColumns.map(c => [c.header, null]))]).split('\r\n')[0];
};
export const directoryCsvFilename = (now: Date) => `postdee-members-${now.toISOString().slice(0, 10).replaceAll('-', '')}.csv`;
