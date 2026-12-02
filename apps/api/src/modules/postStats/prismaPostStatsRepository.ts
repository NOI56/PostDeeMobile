import type { Platform } from '../posts/postStore.js';
import {
  postStatsDueSlackMs,
  postStatsFirstReadDelayMs,
  postStatsMaxAgeMs,
  toUtcDay
} from './postStatsMath.js';
import type { PostStatsStore } from './postStatsStore.js';

const hourMs = 60 * 60 * 1000;
const dayMs = 24 * hourMs;

type Totals = { views: number; likes: number; comments: number; shares: number };

type DueRowRecord = {
  id: string;
  postId: string;
  platform: Platform;
  providerPostId: string | null;
  publishedAt: Date | null;
  statsUpdatedAt: Date | null;
  post: { userId: string };
};

type DayRecord = Totals & {
  platformPublishId: string;
  day: Date;
  platformPublish: { postId: string; platform: Platform; post: { accountSet: number | null } };
};

type StatsTransaction = {
  platformPublish: {
    updateMany: (args: { where: { id: string }; data: Totals & { statsUpdatedAt: Date; statsCheckedAt: Date } }) =>
      Promise<{ count: number }>;
  };
  platformPublishStatsDay: {
    upsert: (args: {
      where: { platformPublishId_day: { platformPublishId: string; day: Date } };
      create: Totals & { platformPublishId: string; day: Date };
      update: Totals;
    }) => Promise<unknown>;
  };
};

export type PrismaPostStatsClient = {
  platformPublish: {
    findMany: (args: unknown) => Promise<unknown[]>;
    updateMany: (args: { where: { id: { in: string[] } }; data: { statsCheckedAt: Date } }) => Promise<{ count: number }>;
    findFirst: (args: unknown) => Promise<unknown>;
  };
  platformPublishStatsDay: {
    findMany: (args: unknown) => Promise<unknown[]>;
  };
  post: {
    findMany: (args: unknown) => Promise<unknown[]>;
  };
  $transaction: <T>(run: (tx: StatsTransaction) => Promise<T>) => Promise<T>;
};

const toDate = (day: string) => new Date(`${day}T00:00:00.000Z`);

// Only rows PostDee published through PostProxy are counted (postStatsStore.ts).
const countedRow = {
  status: 'PUBLISHED',
  providerPostId: { not: null },
  deliveryProvider: null,
  post: { publishProvider: 'POSTPROXY' }
} as const;

export const createPrismaPostStatsRepository = ({ prisma }: { prisma: PrismaPostStatsClient }): PostStatsStore => ({
  listDueRows: async ({ now, limit }) => {
    const nowMs = Date.parse(now);
    const before = (ms: number) => new Date(nowMs - ms);
    // The rhythm of postStatsMath.readPostStatsIntervalMs as one query.
    const checkedBefore = (intervalMs: number) => ({ lte: before(intervalMs - postStatsDueSlackMs) });
    const rows = await prisma.platformPublish.findMany({
      where: {
        ...countedRow,
        publishedAt: { gt: before(postStatsMaxAgeMs), lte: before(postStatsFirstReadDelayMs) },
        OR: [
          { statsCheckedAt: null },
          { publishedAt: { gt: before(48 * hourMs) }, statsCheckedAt: checkedBefore(2 * hourMs) },
          { publishedAt: { lte: before(48 * hourMs), gt: before(7 * dayMs) }, statsCheckedAt: checkedBefore(6 * hourMs) },
          { publishedAt: { lte: before(7 * dayMs) }, statsCheckedAt: checkedBefore(dayMs) }
        ]
      },
      orderBy: [{ statsCheckedAt: { sort: 'asc', nulls: 'first' } }, { publishedAt: 'desc' }, { id: 'asc' }],
      take: Math.max(0, Math.floor(limit)),
      select: {
        id: true, postId: true, platform: true, providerPostId: true, publishedAt: true, statsUpdatedAt: true,
        post: { select: { userId: true } }
      }
    }) as DueRowRecord[];
    return rows.flatMap((row) => row.providerPostId && row.publishedAt ? [{
      id: row.id,
      postId: row.postId,
      userId: row.post.userId,
      platform: row.platform,
      providerPostId: row.providerPostId,
      publishedAt: row.publishedAt.toISOString(),
      ...(row.statsUpdatedAt ? { statsUpdatedAt: row.statsUpdatedAt.toISOString() } : {})
    }] : []);
  },
  markChecked: async ({ ids, checkedAt }) => {
    if (ids.length === 0) return;
    await prisma.platformPublish.updateMany({ where: { id: { in: ids } }, data: { statsCheckedAt: new Date(checkedAt) } });
  },
  recordStats: async ({ id, checkedAt, latest, days }) => prisma.$transaction(async (tx) => {
    const updated = await tx.platformPublish.updateMany({
      where: { id },
      data: { ...latest.totals, statsUpdatedAt: new Date(latest.recordedAt), statsCheckedAt: new Date(checkedAt) }
    });
    if (updated.count === 0) return false;
    for (const { day, totals } of days) {
      await tx.platformPublishStatsDay.upsert({
        where: { platformPublishId_day: { platformPublishId: id, day: toDate(day) } },
        create: { platformPublishId: id, day: toDate(day), ...totals },
        update: { ...totals }
      });
    }
    return true;
  }),
  listDayRows: async ({ userId, fromDay, toDay }) => {
    const rows = await prisma.platformPublishStatsDay.findMany({
      where: { day: { gte: toDate(fromDay), lte: toDate(toDay) }, platformPublish: { post: { userId } } },
      select: {
        platformPublishId: true, day: true, views: true, likes: true, comments: true, shares: true,
        platformPublish: { select: { postId: true, platform: true, post: { select: { accountSet: true } } } }
      }
    }) as DayRecord[];
    return rows.map((row) => ({
      platformPublishId: row.platformPublishId,
      postId: row.platformPublish.postId,
      platform: row.platformPublish.platform,
      ...(typeof row.platformPublish.post.accountSet === 'number' ? { accountSet: row.platformPublish.post.accountSet } : {}),
      day: toUtcDay(row.day),
      totals: { views: row.views, likes: row.likes, comments: row.comments, shares: row.shares }
    }));
  },
  readLatestUpdate: async ({ userId }) => {
    const row = await prisma.platformPublish.findFirst({
      where: { statsUpdatedAt: { not: null }, post: { userId } },
      orderBy: { statsUpdatedAt: 'desc' },
      select: { statsUpdatedAt: true }
    }) as { statsUpdatedAt: Date | null } | null;
    return row?.statsUpdatedAt?.toISOString();
  },
  listPostInfo: async ({ userId, postIds }) => {
    if (postIds.length === 0) return [];
    const posts = await prisma.post.findMany({
      where: { id: { in: postIds }, userId },
      select: {
        id: true, caption: true, publishedAt: true, accountSet: true, thumbnailS3Key: true,
        platformPublishes: { select: { publishedAt: true } }
      }
    }) as Array<{
      id: string; caption: string; publishedAt: Date | null; accountSet: number | null; thumbnailS3Key: string | null;
      platformPublishes: Array<{ publishedAt: Date | null }>;
    }>;
    return posts.map((post) => {
      const earliest = post.platformPublishes
        .map((row) => row.publishedAt)
        .filter((value): value is Date => value !== null)
        .sort((left, right) => left.getTime() - right.getTime())[0];
      const publishedAt = post.publishedAt ?? earliest;
      return {
        postId: post.id, caption: post.caption, ...(publishedAt ? { publishedAt: publishedAt.toISOString() } : {}),
        ...(typeof post.accountSet === 'number' ? { accountSet: post.accountSet } : {}),
        ...(post.thumbnailS3Key ? { thumbnailS3Key: post.thumbnailS3Key } : {})
      };
    });
  },
  readPostPlatformStats: async ({ userId, postId }) => {
    const rows = await prisma.platformPublish.findMany({
      where: { postId, statsUpdatedAt: { not: null }, post: { userId } },
      orderBy: { platform: 'asc' },
      select: { platform: true, views: true, likes: true, comments: true, shares: true, statsUpdatedAt: true }
    }) as Array<Totals & { platform: Platform; statsUpdatedAt: Date }>;
    return rows.map((row) => ({
      platform: row.platform,
      totals: { views: row.views, likes: row.likes, comments: row.comments, shares: row.shares },
      updatedAt: row.statsUpdatedAt.toISOString()
    }));
  }
});
