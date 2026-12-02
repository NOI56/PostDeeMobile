import type { Platform } from '../posts/postStore.js';
import { isPostStatsReadDue, postStatsMaxAgeMs, type PostStatsDayRow } from './postStatsMath.js';
import type { PostStatsTotals } from './postStatsMetrics.js';

/**
 * Where post stats live (POST_STATS_SYNC): the latest totals on each
 * PlatformPublish row and one PlatformPublishStatsDay row per UTC day. Only
 * rows PostDee published through PostProxy are counted: PUBLISHED, with a
 * PostProxy post id, of a post with publishProvider POSTPROXY, never a direct
 * TikTok row (deliveryProvider 'TIKTOK'). Day rows go with their platform row
 * (a database cascade), so deleting a post or the account removes them.
 */

// A platform row the stats sync reads next.
export type PostStatsDueRow = {
  // PlatformPublish.id
  id: string;
  postId: string;
  userId: string;
  platform: Platform;
  providerPostId: string;
  publishedAt: string;
  // When PostProxy recorded the numbers stored last (undefined = none yet).
  statsUpdatedAt?: string;
};

export type PostStatsDayTotals = { day: string; totals: PostStatsTotals };

export type PostStatsRecordInput = {
  id: string;
  checkedAt: string;
  // The newest snapshot: written on the row with statsUpdatedAt.
  latest: { totals: PostStatsTotals; recordedAt: string };
  // Last snapshot of each UTC day (upserted per day).
  days: PostStatsDayTotals[];
};

// `accountSet`: the post's stored account set, left out when it has none.
// `thumbnailS3Key`: the post's server still (kept after media retention).
export type PostStatsPostInfo = {
  postId: string;
  caption: string;
  publishedAt?: string;
  accountSet?: number;
  thumbnailS3Key?: string;
};

export type PostPlatformStats = {
  platform: Platform;
  totals: PostStatsTotals;
  updatedAt: string;
};

export type PostStatsStore = {
  // Counted rows due by PostProxy's rhythm at `now` (postStatsMath.ts),
  // never checked first, then the longest unchecked; at most `limit`.
  listDueRows: (input: { now: string; limit: number }) => Promise<PostStatsDueRow[]>;
  // Asked without new numbers (none yet, a skipped batch, a free member):
  // the next read follows the rhythm from `checkedAt`.
  markChecked: (input: { ids: string[]; checkedAt: string }) => Promise<void>;
  // Writes the latest totals and upserts the day rows. False when the row
  // is gone (post or account deleted meanwhile).
  recordStats: (input: PostStatsRecordInput) => Promise<boolean>;
  // One owner's day rows from `fromDay` to `toDay` (inclusive).
  listDayRows: (input: { userId: string; fromDay: string; toDay: string }) => Promise<PostStatsDayRow[]>;
  // The newest statsUpdatedAt of the owner's rows.
  readLatestUpdate: (input: { userId: string }) => Promise<string | undefined>;
  // Caption and publish time of the owner's posts (others are left out).
  listPostInfo: (input: { userId: string; postIds: string[] }) => Promise<PostStatsPostInfo[]>;
  // The latest totals of one owned post's platform rows that have stats.
  readPostPlatformStats: (input: { userId: string; postId: string }) => Promise<PostPlatformStats[]>;
};

type MemoryRow = {
  id: string;
  postId: string;
  userId: string;
  platform: Platform;
  status: 'PENDING' | 'PUBLISHING' | 'PUBLISHED' | 'FAILED';
  providerPostId?: string;
  publishProvider?: string;
  deliveryProvider?: string;
  publishedAt?: string;
  // The post's stored account set (one value per post).
  accountSet?: number;
  // The post's server still (one value per post).
  thumbnailS3Key?: string;
  caption: string;
  totals: PostStatsTotals;
  statsUpdatedAt?: string;
  statsCheckedAt?: string;
  days: Map<string, PostStatsTotals>;
};

export type MemoryPostStatsRowSeed = Omit<MemoryRow, 'totals' | 'days' | 'caption' | 'status' | 'publishProvider'> & {
  status?: MemoryRow['status'];
  publishProvider?: string;
  caption?: string;
  totals?: PostStatsTotals;
  days?: PostStatsDayTotals[];
};

const zero = (): PostStatsTotals => ({ views: 0, likes: 0, comments: 0, shares: 0 });

/** Tests and local memory mode; rows are seeded with `seedRow`. */
export const createInMemoryPostStatsStore = (): PostStatsStore & {
  seedRow: (seed: MemoryPostStatsRowSeed) => void;
  removePost: (postId: string) => void;
  readRow: (id: string) => (Omit<MemoryRow, 'days'> & { days: PostStatsDayTotals[] }) | undefined;
} => {
  const rows = new Map<string, MemoryRow>();

  const isCounted = (row: MemoryRow) => row.status === 'PUBLISHED' && Boolean(row.providerPostId) &&
    row.publishProvider === 'POSTPROXY' && row.deliveryProvider === undefined && Boolean(row.publishedAt);

  return {
    seedRow: (seed) => {
      rows.set(seed.id, {
        ...seed,
        status: seed.status ?? 'PUBLISHED',
        publishProvider: seed.publishProvider ?? 'POSTPROXY',
        caption: seed.caption ?? '',
        totals: { ...(seed.totals ?? zero()) },
        days: new Map((seed.days ?? []).map(({ day, totals }) => [day, { ...totals }]))
      });
    },
    removePost: (postId) => {
      for (const [id, row] of rows) if (row.postId === postId) rows.delete(id);
    },
    readRow: (id) => {
      const row = rows.get(id);
      if (!row) return undefined;
      return {
        ...row,
        totals: { ...row.totals },
        days: [...row.days.entries()].sort(([left], [right]) => left.localeCompare(right))
          .map(([day, totals]) => ({ day, totals: { ...totals } }))
      };
    },
    listDueRows: async ({ now, limit }) => {
      const nowDate = new Date(now);
      return [...rows.values()]
        .filter((row) => isCounted(row) && nowDate.getTime() - Date.parse(row.publishedAt!) < postStatsMaxAgeMs &&
          isPostStatsReadDue({
            publishedAt: new Date(row.publishedAt!), now: nowDate,
            ...(row.statsCheckedAt ? { checkedAt: new Date(row.statsCheckedAt) } : {})
          }))
        .sort((left, right) => (left.statsCheckedAt ?? '').localeCompare(right.statsCheckedAt ?? '') ||
          right.publishedAt!.localeCompare(left.publishedAt!))
        .slice(0, Math.max(0, limit))
        .map((row) => ({
          id: row.id, postId: row.postId, userId: row.userId, platform: row.platform,
          providerPostId: row.providerPostId!, publishedAt: row.publishedAt!,
          ...(row.statsUpdatedAt ? { statsUpdatedAt: row.statsUpdatedAt } : {})
        }));
    },
    markChecked: async ({ ids, checkedAt }) => {
      for (const id of ids) {
        const row = rows.get(id);
        if (row) row.statsCheckedAt = checkedAt;
      }
    },
    recordStats: async ({ id, checkedAt, latest, days }) => {
      const row = rows.get(id);
      if (!row) return false;
      row.totals = { ...latest.totals };
      row.statsUpdatedAt = latest.recordedAt;
      row.statsCheckedAt = checkedAt;
      for (const { day, totals } of days) row.days.set(day, { ...totals });
      return true;
    },
    listDayRows: async ({ userId, fromDay, toDay }) => [...rows.values()]
      .filter((row) => row.userId === userId)
      .flatMap((row) => [...row.days.entries()]
        .filter(([day]) => day >= fromDay && day <= toDay)
        .map(([day, totals]) => ({
          platformPublishId: row.id, postId: row.postId, platform: row.platform,
          ...(row.accountSet !== undefined ? { accountSet: row.accountSet } : {}), day, totals: { ...totals }
        }))),
    readLatestUpdate: async ({ userId }) => [...rows.values()]
      .filter((row) => row.userId === userId && row.statsUpdatedAt)
      .map((row) => row.statsUpdatedAt!)
      .sort()
      .at(-1),
    listPostInfo: async ({ userId, postIds }) => {
      const wanted = new Set(postIds);
      const seen = new Map<string, PostStatsPostInfo>();
      for (const row of rows.values()) {
        if (row.userId !== userId || !wanted.has(row.postId)) continue;
        const current = seen.get(row.postId);
        const publishedAt = [current?.publishedAt, row.publishedAt].filter(Boolean).sort()[0];
        seen.set(row.postId, {
          postId: row.postId, caption: row.caption, ...(publishedAt ? { publishedAt } : {}),
          ...(row.accountSet !== undefined ? { accountSet: row.accountSet } : {}),
          ...(row.thumbnailS3Key ? { thumbnailS3Key: row.thumbnailS3Key } : {})
        });
      }
      return [...seen.values()];
    },
    readPostPlatformStats: async ({ userId, postId }) => [...rows.values()]
      .filter((row) => row.userId === userId && row.postId === postId && row.statsUpdatedAt)
      .map((row) => ({ platform: row.platform, totals: { ...row.totals }, updatedAt: row.statsUpdatedAt! }))
  };
};
