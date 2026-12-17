import type { PostProxyStatsRecord } from '../postProxy/postProxyPostStats.js';
import type { Platform } from '../posts/postStore.js';

/**
 * The four numbers PostDee shows per platform post, read from PostProxy's
 * stats snapshots (https://postproxy.dev/reference/posts/, "stats", and the
 * platform pages under /reference/platforms/). PostProxy normalizes `stats`
 * across platforms: `impressions` is the platform's view count (Instagram's
 * raw `views`, for example), and `likes`, `comments`, `shares` keep their
 * names. A number PostProxy does not report stays 0, and the platforms that
 * never report it list it as unavailable so the app shows "—".
 *
 * | Platform  | views         | likes | comments | shares                 |
 * | TikTok    | impressions   | likes | comments | shares                 |
 * | YouTube   | impressions   | likes | comments | (none)                 |
 * | Instagram | impressions   | likes | comments | raw_stats.shares       |
 * | Facebook  | impressions   | likes | comments | shares                 |
 *
 * Fallbacks read the platform's own raw names (`view_count`, `like_count`,
 * `comment_count`, `share_count`, `views`, `post_media_view`, `replies`), for
 * snapshots whose normalized set lacks a number.
 */

export const postStatsMetrics = ['views', 'likes', 'comments', 'shares'] as const;

export type PostStatsMetric = (typeof postStatsMetrics)[number];

export type PostStatsTotals = Record<PostStatsMetric, number>;

export const emptyPostStatsTotals = (): PostStatsTotals => ({ views: 0, likes: 0, comments: 0, shares: 0 });

// Numbers a platform never reports (shown as "—"). Reminder platforms have
// no stats (only PostProxy rows are read).
export const unavailablePostStatsMetrics: Readonly<Partial<Record<Platform, readonly PostStatsMetric[]>>> = {
  TIKTOK: [],
  YOUTUBE_SHORTS: ['shares'],
  INSTAGRAM_REELS: [],
  FACEBOOK_REELS: [],
  // Threads: impressions, likes, replies and shares (PostProxy normalizes them).
  THREADS: []
};

export const readUnavailablePostStatsMetrics = (platform: Platform): PostStatsMetric[] =>
  [...(unavailablePostStatsMetrics[platform] ?? [])];

const metricSources: Record<PostStatsMetric, { stats: string[]; raw: string[] }> = {
  views: { stats: ['impressions', 'views'], raw: ['views', 'view_count', 'post_media_view', 'impressions'] },
  likes: { stats: ['likes'], raw: ['likes', 'like_count'] },
  comments: { stats: ['comments'], raw: ['comments', 'comment_count', 'replies'] },
  shares: { stats: ['shares'], raw: ['shares', 'share_count'] }
};

const firstNumber = (values: Record<string, number> | null, names: string[]): number | undefined => {
  if (!values) return undefined;
  for (const name of names) {
    const value = values[name];
    if (typeof value === 'number') return value;
  }
  return undefined;
};

/** One snapshot's four totals; unavailable and missing numbers are 0. */
export const readPostStatsTotals = (platform: Platform, record: PostProxyStatsRecord): PostStatsTotals => {
  const unavailable = unavailablePostStatsMetrics[platform] ?? [];
  const totals = emptyPostStatsTotals();
  for (const metric of postStatsMetrics) {
    if (unavailable.includes(metric)) continue;
    const source = metricSources[metric];
    totals[metric] = firstNumber(record.stats, source.stats) ?? firstNumber(record.rawStats, source.raw) ?? 0;
  }
  return totals;
};
