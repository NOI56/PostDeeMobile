// Growth report for the admin console (owner and viewer): are people coming,
// staying, posting and paying. Counts only, no money. Pure: the period rule,
// the UTC day and week calendar, the report arithmetic and the Thai notes.
// The database read lives in adminGrowthStore.ts, the route in
// adminGrowthRoutes.ts. The caller passes asOf; nothing here reads a clock.
import { AdminError } from './trialAccess.js';

export const growthPeriods = [30, 90] as const;
export type GrowthDays = typeof growthPeriods[number];
export type GrowthDay = {
  /** 'YYYY-MM-DD', a UTC day. */
  day: string;
  /** User.createdAt. */
  signups: number;
  /** Post.createdAt, status is not DRAFT. */
  posts: number;
  /** PlatformPublish with status PUBLISHED, by COALESCE(publishedAt, updatedAt). */
  deliveries: number;
  /** RealClipCaptionUsage.createdAt. */
  captions: number;
};
export const growthSteps = ['signedUp', 'ageConfirmed', 'connected', 'posted', 'delivered', 'paying'] as const;
export type GrowthStep = typeof growthSteps[number];
export type GrowthSteps = { signedUp: number; ageConfirmed: number; connected: number; posted: number; delivered: number; paying: number };
export const growthPlans = ['BASIC', 'STARTER', 'PRO', 'BUSINESS'] as const;
export type GrowthPlan = typeof growthPlans[number];
export type GrowthWeek = { weekStart: string; signedUp: number; activeLast7Days: number; posted: number; paying: number };
export type GrowthSnapshot = {
  asOf: string; days: GrowthDays;
  /** Every member that exists at asOf; signedUp = member count. */
  totals: GrowthSteps & { onTrial: number };
  /** Rolling windows ending at asOf. */
  signups: { last7: number; previous7: number; last30: number; previous30: number };
  /** By User.lastActiveAt, rolling windows ending at asOf; tracked = lastActiveAt recorded before asOf. */
  active: { last24Hours: number; last7Days: number; last30Days: number; tracked: number };
  /** Exactly `days` entries, oldest first; the last is the UTC day of asOf (not complete yet). */
  series: GrowthDay[];
  /** Members created from the start of series[0].day up to asOf, by their state at asOf. */
  cohort: GrowthSteps;
  /** The 8 UTC weeks (Monday starts) ending with the week of asOf, oldest first. */
  weeks: GrowthWeek[];
  /** Purchased plan in force at asOf. */
  plans: Record<GrowthPlan, number>;
  /** SocialConnection by platform, most connections first. */
  channels: { platform: string; connections: number; members: number }[];
  /** Distinct members per DeviceToken.platform, most first. */
  devices: { platform: string | null; members: number }[];
  /** Distinct members per DeviceToken.language, most first. */
  languages: { language: string | null; members: number }[];
  membersWithDevice: number;
};
type Percent = number | null;
export type GrowthFigures = {
  days: GrowthDays;
  totals: GrowthSnapshot['totals'];
  signups: GrowthSnapshot['signups'] & { change7: number; change7Percent: Percent; change30: number; change30Percent: Percent };
  active: GrowthSnapshot['active'] & { last7DaysPercent: Percent; last30DaysPercent: Percent };
  series: GrowthDay[];
  seriesTotals: { signups: number; posts: number; deliveries: number; captions: number };
  seriesPeaks: { signups: number; posts: number; deliveries: number; captions: number };
  funnel: { step: GrowthStep; cohort: number; cohortPercent: Percent; all: number; allPercent: Percent }[];
  weeks: (GrowthWeek & { activePercent: Percent; postedPercent: Percent; payingPercent: Percent })[];
  plans: GrowthSnapshot['plans'];
  channels: GrowthSnapshot['channels'];
  devices: GrowthSnapshot['devices'];
  languages: GrowthSnapshot['languages'];
  membersWithDevice: number;
  notes: string[];
};

export const growthReportNotes: readonly string[] = Object.freeze([
  'วันและสัปดาห์นับตามเวลา UTC (เวลาไทยเร็วกว่า 7 ชั่วโมง) วันและสัปดาห์ล่าสุดยังไม่ครบ',
  'ผู้ใช้งานนับจากวันล่าสุดที่สมาชิกเข้าสู่ระบบแล้วใช้แอปหรือเว็บ ระบบจดไว้วันละครั้งเป็นเวลาที่ใช้ครั้งแรกของวันนั้น ตัวเลข 24 ชั่วโมงจึงอาจนับขาดไปบ้าง ยังดูย้อนหลังเป็นรายวันไม่ได้ และสมาชิกที่ไม่ได้ใช้เลยตั้งแต่เริ่มจดจะไม่ถูกนับ',
  'ขั้นตอนการเริ่มใช้งานนับจากสถานะปัจจุบันของสมาชิก ไม่ได้เรียงตามลำดับเวลา',
  'โพสต์ที่ส่งถึงช่องทางรวมการส่งเป็นร่างด้วย',
  'อุปกรณ์และภาษานับเฉพาะสมาชิกที่เปิดรับการแจ้งเตือนในแอป แอปรุ่นปัจจุบันยังไม่ได้บอกชนิดอุปกรณ์ อุปกรณ์ส่วนใหญ่จึงแสดงเป็นไม่ระบุ'
]);

/** The report period from the request body: missing = 30; anything but 30 or 90 is ADMIN_FILTER_INVALID. */
export const readGrowthDays = (value: unknown): GrowthDays => {
  if (value === undefined) return 30;
  if (value !== 30 && value !== 90) throw new AdminError('ADMIN_FILTER_INVALID', 400);
  return value;
};

// ---- UTC calendar. Windows are half-open [from, asOf): a row exactly at asOf is not counted yet.
const dayMs = 86_400_000;
const isoDay = (time: number) => new Date(time).toISOString().slice(0, 10);
const utcMidnight = (asOf: Date) => Date.UTC(asOf.getUTCFullYear(), asOf.getUTCMonth(), asOf.getUTCDate());
export type GrowthWindow = {
  asOf: Date;
  /** 00:00 UTC of series[0].day, also the start of the cohort. */
  seriesFrom: Date;
  /** 00:00 UTC of the day of asOf (the last series day). */
  lastDay: Date;
  /** The Monday 00:00 UTC that starts the oldest of the 8 weeks. */
  weeksFrom: Date;
  /** The Monday 00:00 UTC of the week of asOf. */
  lastWeek: Date;
  /** asOf minus 24 hours, 7, 14, 30 and 60 days. */
  ago: { hours24: Date; days7: Date; days14: Date; days30: Date; days60: Date };
  seriesDays: string[];
  weekStarts: string[];
};
export const growthWindow = (asOf: Date, days: GrowthDays): GrowthWindow => {
  const at = asOf.getTime();
  if (!Number.isFinite(at)) throw new Error('Growth report needs a valid asOf');
  const lastDay = utcMidnight(asOf);
  const lastWeek = lastDay - ((asOf.getUTCDay() + 6) % 7) * dayMs;
  const seriesFrom = lastDay - (days - 1) * dayMs;
  const weeksFrom = lastWeek - 7 * 7 * dayMs;
  const back = (ms: number) => new Date(at - ms);
  return { asOf: new Date(at), seriesFrom: new Date(seriesFrom), lastDay: new Date(lastDay), weeksFrom: new Date(weeksFrom), lastWeek: new Date(lastWeek),
    ago: { hours24: back(dayMs), days7: back(7 * dayMs), days14: back(14 * dayMs), days30: back(30 * dayMs), days60: back(60 * dayMs) },
    seriesDays: Array.from({ length: days }, (_, i) => isoDay(seriesFrom + i * dayMs)),
    weekStarts: Array.from({ length: 8 }, (_, i) => isoDay(weeksFrom + i * 7 * dayMs)) };
};

const zeroSteps = (): GrowthSteps => ({ signedUp: 0, ageConfirmed: 0, connected: 0, posted: 0, delivered: 0, paying: 0 });
/** A service without members: zero counts with the full calendar (used when no database is configured). */
export const emptyGrowthSnapshot = ({ asOf, days }: { asOf: Date; days: GrowthDays }): GrowthSnapshot => {
  const window = growthWindow(asOf, days);
  return { asOf: window.asOf.toISOString(), days,
    totals: { ...zeroSteps(), onTrial: 0 }, signups: { last7: 0, previous7: 0, last30: 0, previous30: 0 },
    active: { last24Hours: 0, last7Days: 0, last30Days: 0, tracked: 0 },
    series: window.seriesDays.map(day => ({ day, signups: 0, posts: 0, deliveries: 0, captions: 0 })),
    cohort: zeroSteps(), weeks: window.weekStarts.map(weekStart => ({ weekStart, signedUp: 0, activeLast7Days: 0, posted: 0, paying: 0 })),
    plans: { BASIC: 0, STARTER: 0, PRO: 0, BUSINESS: 0 }, channels: [], devices: [], languages: [], membersWithDevice: 0 };
};

// ---- Report arithmetic.
const round = (value: number, digits: number) => {
  const factor = 10 ** digits;
  const rounded = Math.round(value * factor) / factor;
  return rounded === 0 ? 0 : rounded;
};
/** Share of a whole in percent with one decimal; null when the whole is 0. */
const percent = (part: number, whole: number): Percent => whole > 0 ? round(part / whole * 100, 1) : null;
const change = (now: number, before: number): Percent => before > 0 ? round((now - before) / before * 100, 1) : null;
const assertCounts = (value: unknown, path = 'snapshot'): void => {
  if (typeof value === 'number' && (!Number.isSafeInteger(value) || value < 0)) throw new Error(`Growth report got an invalid count at ${path}`);
  if (value && typeof value === 'object') for (const [key, inner] of Object.entries(value)) assertCounts(inner, `${path}.${key}`);
};
const seriesKeys = ['signups', 'posts', 'deliveries', 'captions'] as const;

export const computeGrowthReport = (snapshot: GrowthSnapshot): GrowthFigures => {
  assertCounts(snapshot);
  if (!growthPeriods.includes(snapshot.days) || snapshot.series.length !== snapshot.days || snapshot.weeks.length !== 8) {
    throw new Error('Growth snapshot does not match its period');
  }
  const { totals, signups, active, cohort } = snapshot;
  const pick = (choose: (values: number[]) => number) => Object.fromEntries(seriesKeys.map(key =>
    [key, choose(snapshot.series.map(day => day[key]))])) as GrowthFigures['seriesTotals'];
  return {
    days: snapshot.days,
    totals: { ...totals },
    signups: { ...signups, change7: signups.last7 - signups.previous7, change7Percent: change(signups.last7, signups.previous7),
      change30: signups.last30 - signups.previous30, change30Percent: change(signups.last30, signups.previous30) },
    active: { ...active, last7DaysPercent: percent(active.last7Days, totals.signedUp), last30DaysPercent: percent(active.last30Days, totals.signedUp) },
    series: snapshot.series.map(day => ({ ...day })),
    seriesTotals: pick(values => values.reduce((sum, value) => sum + value, 0)),
    seriesPeaks: pick(values => values.reduce((peak, value) => Math.max(peak, value), 0)),
    funnel: growthSteps.map(step => ({ step, cohort: cohort[step], cohortPercent: percent(cohort[step], cohort.signedUp),
      all: totals[step], allPercent: percent(totals[step], totals.signedUp) })),
    weeks: snapshot.weeks.map(week => ({ ...week, activePercent: percent(week.activeLast7Days, week.signedUp),
      postedPercent: percent(week.posted, week.signedUp), payingPercent: percent(week.paying, week.signedUp) })),
    plans: { ...snapshot.plans },
    channels: snapshot.channels.map(row => ({ ...row })),
    devices: snapshot.devices.map(row => ({ ...row })),
    languages: snapshot.languages.map(row => ({ ...row })),
    membersWithDevice: snapshot.membersWithDevice,
    notes: [...growthReportNotes]
  };
};
