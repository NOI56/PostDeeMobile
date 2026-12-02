import type { Platform } from '../posts/postStore.js';
import {
  emptyPostStatsTotals,
  postStatsMetrics,
  readUnavailablePostStatsMetrics,
  type PostStatsMetric,
  type PostStatsTotals
} from './postStatsMetrics.js';

/**
 * Post stats arithmetic. Days are UTC calendar days ('YYYY-MM-DD'). A day
 * row holds a platform post's totals at PostProxy's last snapshot of that
 * day. A day's gain is its total minus the latest earlier day row's total
 * (the previous day, or the last day with a row when days are missing); a
 * post's first row counts in full on its day; a counter that went down gains
 * 0 that day, never less.
 */

// 90d added 2026-12-02 (owner). Each post is still read only for its first
// 30 days (PostProxy stops refreshing then), so a 90-day range sums the
// first-month gains of the posts inside it.
export const postStatsRanges = ['7d', '30d', '90d'] as const;

export type PostStatsRange = typeof postStatsRanges[number];

export const postStatsRangeDays: Record<PostStatsRange, number> = { '7d': 7, '30d': 30, '90d': 90 };

const dayMs = 24 * 60 * 60 * 1000;
const hourMs = 60 * 60 * 1000;

// Reads stop 30 days after publishing, so every day row of a post lies
// within 31 days of its first one: this much history before a window always
// holds the baseline row of any post with a row inside the window.
export const postStatsBaselineLookbackDays = 32;

/** undefined (missing) means the default 7d; null means an invalid value. */
export const readPostStatsRange = (value: unknown): PostStatsRange | null => {
  if (value === undefined) return '7d';
  return postStatsRanges.find((range) => range === value) ?? null;
};

export const toUtcDay = (value: Date | string): string => new Date(value).toISOString().slice(0, 10);

export const addUtcDays = (day: string, days: number): string =>
  toUtcDay(new Date(Date.parse(`${day}T00:00:00.000Z`) + days * dayMs));

/** The range's days ending today (oldest first) and the range before it. */
export const readPostStatsWindow = (now: Date, range: PostStatsRange) => {
  const length = postStatsRangeDays[range];
  const end = toUtcDay(now);
  const start = addUtcDays(end, -(length - 1));
  const previousEnd = addUtcDays(start, -1);
  const previousStart = addUtcDays(start, -length);
  const days = Array.from({ length }, (_, index) => addUtcDays(start, index));
  return { start, end, previousStart, previousEnd, days, fetchFrom: addUtcDays(previousStart, -postStatsBaselineLookbackDays) };
};

/**
 * PostProxy's own refresh rhythm (2026-12-01): first numbers about an hour
 * after publishing, then every 2 hours for 48 hours, every 6 hours until day
 * 7, once a day until day 30, then never. Returns undefined when a post is
 * not read (younger than an hour, or older than 30 days).
 */
export const postStatsFirstReadDelayMs = hourMs;
export const postStatsMaxAgeMs = 30 * dayMs;
export const readPostStatsIntervalMs = (ageMs: number): number | undefined => {
  if (ageMs < postStatsFirstReadDelayMs || ageMs >= postStatsMaxAgeMs) return undefined;
  if (ageMs < 48 * hourMs) return 2 * hourMs;
  if (ageMs < 7 * dayMs) return 6 * hourMs;
  return dayMs;
};

// The hourly run starts a few seconds later each time; without slack a
// 2-hour post would wait 3 hours.
export const postStatsDueSlackMs = 10 * 60 * 1000;

export const isPostStatsReadDue = ({ publishedAt, checkedAt, now }: {
  publishedAt: Date; checkedAt?: Date; now: Date;
}): boolean => {
  const interval = readPostStatsIntervalMs(now.getTime() - publishedAt.getTime());
  if (interval === undefined) return false;
  return !checkedAt || now.getTime() - checkedAt.getTime() >= interval - postStatsDueSlackMs;
};

export type PostStatsDayRow = {
  platformPublishId: string;
  postId: string;
  platform: Platform;
  // The post's stored account set (Post.accountSet); undefined when it was
  // stored without one (postStatsRoutes.ts counts it in the primary set).
  accountSet?: number;
  day: string;
  totals: PostStatsTotals;
};

export type PostStatsGain = PostStatsDayRow;

/** Every row's gain on its day (see the top of this file). */
export const computePostStatsGains = (rows: PostStatsDayRow[]): PostStatsGain[] => {
  const byPlatformPost = new Map<string, PostStatsDayRow[]>();
  for (const row of rows) {
    byPlatformPost.set(row.platformPublishId, [...(byPlatformPost.get(row.platformPublishId) ?? []), row]);
  }
  const gains: PostStatsGain[] = [];
  for (const group of byPlatformPost.values()) {
    group.sort((left, right) => left.day.localeCompare(right.day));
    let previous: PostStatsTotals | undefined;
    for (const row of group) {
      const gain = emptyPostStatsTotals();
      for (const metric of postStatsMetrics) {
        gain[metric] = Math.max(0, row.totals[metric] - (previous?.[metric] ?? 0));
      }
      gains.push({ ...row, totals: gain });
      previous = row.totals;
    }
  }
  return gains;
};

export const addPostStatsTotals = (target: PostStatsTotals, value: PostStatsTotals) => {
  for (const metric of postStatsMetrics) target[metric] += value[metric];
  return target;
};

export const sumPostStatsGains = (gains: PostStatsGain[]): PostStatsTotals =>
  gains.reduce((sum, gain) => addPostStatsTotals(sum, gain.totals), emptyPostStatsTotals());

/** Percent change with one decimal; null when the previous value is 0. */
export const readPercentChange = (current: number, previous: number): number | null => {
  if (previous === 0) return null;
  return Math.round(((current - previous) / previous) * 1000) / 10;
};

// Threads last (it was missing, so it sorted first).
export const postStatsPlatformOrder: Platform[] = ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS', 'THREADS'];

const sortPlatforms = (platforms: Iterable<Platform>) =>
  [...new Set(platforms)].sort((left, right) => postStatsPlatformOrder.indexOf(left) - postStatsPlatformOrder.indexOf(right));

export type PostStatsPlatformTotals = PostStatsTotals & { platform: Platform; unavailable: PostStatsMetric[] };

const buildPlatformTotals = (gains: PostStatsGain[], platforms: Platform[]): PostStatsPlatformTotals[] =>
  platforms.map((platform) => ({
    platform,
    ...sumPostStatsGains(gains.filter((gain) => gain.platform === platform)),
    unavailable: readUnavailablePostStatsMetrics(platform)
  }));

const inDays = (gain: PostStatsGain, from: string, to: string) => gain.day >= from && gain.day <= to;

/** GET /post-stats/summary from the member's day rows (see postStatsRoutes.ts). */
export const buildPostStatsSummary = ({ rows, now, range, updatedAt }: {
  rows: PostStatsDayRow[]; now: Date; range: PostStatsRange; updatedAt?: string;
}) => {
  const window = readPostStatsWindow(now, range);
  const gains = computePostStatsGains(rows);
  const current = gains.filter((gain) => inDays(gain, window.start, window.end));
  const previous = gains.filter((gain) => inDays(gain, window.previousStart, window.previousEnd));
  const totals = sumPostStatsGains(current);
  const previousTotals = sumPostStatsGains(previous);
  const change = Object.fromEntries(postStatsMetrics.map((metric) =>
    [metric, readPercentChange(totals[metric], previousTotals[metric])])) as Record<PostStatsMetric, number | null>;
  return {
    status: 'ok' as const,
    available: true as const,
    range,
    // Every range this server answers, so an app shows only those (an older
    // server sends no list and answers 7d and 30d).
    ranges: [...postStatsRanges],
    updatedAt: updatedAt ?? null,
    totals,
    previousTotals,
    change,
    days: window.days.map((day) => ({ day, ...sumPostStatsGains(current.filter((gain) => gain.day === day)) })),
    platforms: buildPlatformTotals(current, sortPlatforms(rows.map((row) => row.platform)))
  };
};

export const maxRankedPosts = 50;
export const captionPreviewLength = 80;

export const readCaptionPreview = (caption: string): string => [...caption.trim()].slice(0, captionPreviewLength).join('');

/**
 * GET /post-stats/posts: posts with a day row inside the range, by views
 * gained in the range (then newest first), at most 50. Totals and platform
 * numbers are gains in the range.
 */
export const rankPostStatsPosts = ({ rows, now, range }: {
  rows: PostStatsDayRow[]; now: Date; range: PostStatsRange;
}) => {
  const window = readPostStatsWindow(now, range);
  const current = computePostStatsGains(rows).filter((gain) => inDays(gain, window.start, window.end));
  const byPost = new Map<string, PostStatsGain[]>();
  for (const gain of current) byPost.set(gain.postId, [...(byPost.get(gain.postId) ?? []), gain]);
  return [...byPost.entries()]
    .map(([postId, gains]) => ({
      postId,
      totals: sumPostStatsGains(gains),
      platforms: buildPlatformTotals(gains, sortPlatforms(gains.map((gain) => gain.platform))),
      latestDay: gains.reduce((latest, gain) => (gain.day > latest ? gain.day : latest), '')
    }))
    .sort((left, right) => right.totals.views - left.totals.views || right.latestDay.localeCompare(left.latestDay) ||
      left.postId.localeCompare(right.postId))
    .slice(0, maxRankedPosts)
    .map(({ latestDay: _latestDay, ...post }) => post);
};
