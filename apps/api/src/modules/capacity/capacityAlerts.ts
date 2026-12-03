// Capacity alerts, pure: the checks built from the measured numbers, the
// owner's alert levels and the paying-member counts, and the repeat rule for
// the team push. The numbers come from capacityAlertSource.ts; the report
// reader (capacityReportReader.ts) and the monitor (capacityAlertMonitor.ts)
// put them together.
import { salesPlans, type CapacitySettings } from './capacitySettings.js';
import type { CapacityCheck, CapacityCheckKind, CapacityLevel } from './capacityReport.js';
import type { SalesPlanCounts } from './planSales.js';

/** The channels PostDee posts to today (Shopee Video and Lazada Video are future targets). */
export const capacityPlatforms = ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS', 'THREADS'] as const;
export type CapacityPlatform = typeof capacityPlatforms[number];
/** The channels with a growth notice for every provider (YouTube has its own provider checks). */
const otherChannels = ['TIKTOK', 'INSTAGRAM_REELS', 'FACEBOOK_REELS', 'THREADS'] as const satisfies readonly CapacityPlatform[];

/**
 * Platform deliveries of one channel that ended in the last 24 hours, counted
 * like the health page (published by publishedAt, failed by updatedAt).
 * paid and free split published + failed by the post's publishing provider;
 * deliveries of any other provider count only in published and failed.
 * limitFailures: failed deliveries whose stored detail names a limit.
 */
export type CapacityPlatformMeasure = { published: number; failed: number; paid: number; free: number; limitFailures: number };
export type CapacityMeasures = {
  platforms: Record<CapacityPlatform, CapacityPlatformMeasure>;
  /** Free-plan platform deliveries (every channel) that ended since the start of the UTC month. */
  freeDeliveriesThisMonth: number;
};
export const emptyCapacityMeasures = (): CapacityMeasures => ({
  platforms: Object.fromEntries(capacityPlatforms.map(platform =>
    [platform, { published: 0, failed: 0, paid: 0, free: 0, limitFailures: 0 }])) as Record<CapacityPlatform, CapacityPlatformMeasure>,
  freeDeliveriesThisMonth: 0
});

export type CapacityAlertLevel = Exclude<CapacityLevel, 'OK'>;
/** The last push of one check (table AdminCapacityAlert). */
export type CapacityAlertRecord = { checkId: string; level: CapacityAlertLevel; value: number; lastSentAt: string; updatedAt: string };

const rank: Record<CapacityLevel, number> = { OK: 0, WATCH: 1, PROBLEM: 2 };
const levelFrom = (value: number, watchAt: number | null, problemAt: number | null): CapacityLevel =>
  problemAt !== null && value >= problemAt ? 'PROBLEM' : watchAt !== null && value >= watchAt ? 'WATCH' : 'OK';
const percentOf = (total: number, percent: number) => Math.ceil(total * percent / 100);

type CheckInput = Omit<CapacityCheck, 'lastSentLevel' | 'lastSentAt' | 'level' | 'platform' | 'provider' | 'plan' | 'attempts'> &
  Partial<Pick<CapacityCheck, 'platform' | 'provider' | 'plan' | 'attempts' | 'level'>> & { kind: CapacityCheckKind };

export const buildCapacityChecks = ({ measures, settings, paying, records }: {
  measures: CapacityMeasures;
  settings: Pick<CapacitySettings, 'sales' | 'alerts'>;
  /** Paying members per plan; read only for capped plans. */
  paying: SalesPlanCounts;
  records: readonly CapacityAlertRecord[];
}): CapacityCheck[] => {
  const { alerts } = settings;
  const sent = new Map(records.map(record => [record.checkId, record]));
  const check = (input: CheckInput): CapacityCheck => {
    const record = sent.get(input.id);
    return {
      id: input.id, kind: input.kind, platform: input.platform ?? null, provider: input.provider ?? null, plan: input.plan ?? null,
      value: input.value, attempts: input.attempts ?? null, watchAt: input.watchAt, problemAt: input.problemAt,
      level: input.level ?? levelFrom(input.value, input.watchAt, input.problemAt),
      lastSentLevel: record?.level ?? null, lastSentAt: record?.lastSentAt ?? null
    };
  };
  const youtube = measures.platforms.YOUTUBE_SHORTS;
  const checks: CapacityCheck[] = [
    check({ id: 'posts:YOUTUBE_SHORTS:PAID', kind: 'POSTS', platform: 'YOUTUBE_SHORTS', provider: 'PAID',
      value: youtube.paid, watchAt: alerts.youtubePaid.watch, problemAt: alerts.youtubePaid.problem }),
    check({ id: 'posts:YOUTUBE_SHORTS:FREE', kind: 'POSTS', platform: 'YOUTUBE_SHORTS', provider: 'FREE', value: youtube.free,
      watchAt: percentOf(alerts.youtubeFree.dailyCap, alerts.youtubeFree.watchPercent), problemAt: alerts.youtubeFree.dailyCap }),
    ...otherChannels.map(platform => {
      const m = measures.platforms[platform];
      return check({ id: `posts:${platform}`, kind: 'POSTS', platform, value: m.published + m.failed,
        watchAt: alerts.otherChannels.watch, problemAt: alerts.otherChannels.problem });
    }),
    check({ id: 'credits:FREE', kind: 'FREE_CREDITS', provider: 'FREE', value: measures.freeDeliveriesThisMonth,
      watchAt: percentOf(alerts.freeCredits.monthlyCredits, alerts.freeCredits.watchPercent),
      problemAt: alerts.freeCredits.monthlyCredits }),
    // Both the count and the share of attempts must reach a level.
    ...capacityPlatforms.map(platform => {
      const { failed, published } = measures.platforms[platform];
      const attempts = failed + published;
      const { watchCount, watchPercent, problemCount, problemPercent } = alerts.failures;
      const reaches = (count: number, percent: number) => failed >= count && failed * 100 >= percent * attempts;
      return check({ id: `failures:${platform}`, kind: 'FAILURES', platform, value: failed, attempts,
        watchAt: watchCount, problemAt: problemCount,
        level: reaches(problemCount, problemPercent) ? 'PROBLEM' : reaches(watchCount, watchPercent) ? 'WATCH' : 'OK' });
    }),
    // The first limit failure is worth a look; there is no problem level.
    ...capacityPlatforms.map(platform => check({ id: `limitFailure:${platform}`, kind: 'LIMIT_FAILURE', platform,
      value: measures.platforms[platform].limitFailures, watchAt: 1, problemAt: null })),
    ...salesPlans.flatMap(plan => {
      const { mode, cap } = settings.sales[plan];
      if (mode !== 'CAPPED' || cap === null) return [];
      return [check({ id: `planCap:${plan}`, kind: 'PLAN_CAP', plan, value: paying[plan],
        watchAt: percentOf(cap, alerts.planCapWatchPercent), problemAt: cap })];
    })
  ];
  return checks;
};

/** At most one push per check and level this often; a rise pushes at once. */
export const capacityAlertRepeatMs = 12 * 60 * 60_000;

/**
 * Push when the check is WATCH or PROBLEM and it was never pushed, or its
 * level is above the last pushed level, or 12 hours passed since the last
 * push. OK never pushes (the last push stays recorded).
 */
export const shouldPushCapacityAlert = (check: Pick<CapacityCheck, 'level' | 'lastSentLevel' | 'lastSentAt'>, now: Date): boolean => {
  if (check.level === 'OK') return false;
  if (check.lastSentLevel === null || check.lastSentAt === null) return true;
  if (rank[check.level] > rank[check.lastSentLevel]) return true;
  return now.getTime() - Date.parse(check.lastSentAt) >= capacityAlertRepeatMs;
};
