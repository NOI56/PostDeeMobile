import type { RequestHandler, Response, Router } from 'express';

import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';
import { readAuthUser, type AuthUser } from '../auth/authTypes.js';
import type { Platform } from '../posts/postStore.js';
import { canViewPostStats } from '../subscriptions/subscriptionEntitlements.js';
import type { SubscriptionStore } from '../subscriptions/subscriptionStore.js';
import {
  buildPostStatsSummary,
  rankPostStatsPosts,
  readCaptionPreview,
  readPostStatsRange,
  readPostStatsWindow
} from './postStatsMath.js';
import { readUnavailablePostStatsMetrics, type PostStatsMetric, type PostStatsTotals } from './postStatsMetrics.js';
import type { PostStatsStore } from './postStatsStore.js';

/**
 * Post stats on Home (2026-12-01): social post analytics restored as "post
 * stats" for paid plans. `/analytics/summary` stays 410 ANALYTICS_RETIRED and
 * the billing field `canUseAnalytics` stays false, because builds older than
 * 2026-11-01 expect their old shapes.
 *
 * - POST_STATS_SYNC off: `{ available: false, reason: 'NOT_ENABLED' }`.
 * - A plan without stats (BASIC): `{ available: false, reason: 'PAID_PLAN_REQUIRED' }`.
 * Both are 200 answers so the app can show its card or teaser.
 */

export type PostStatsAccess = { enabled: boolean; included: boolean };

export type ReadPostStatsAccess = (authUser: AuthUser) => Promise<PostStatsAccess>;

// The plan is the effective one (a purchase or an admin trial), read like
// the billing status reads it.
export const createPostStatsAccessReader = ({ enabled, subscriptionStore }: {
  enabled: boolean;
  subscriptionStore: Pick<SubscriptionStore, 'getPlan'>;
}): ReadPostStatsAccess => async (authUser) => ({
  enabled,
  included: canViewPostStats(await subscriptionStore.getPlan(authUser))
});

export type PublicPostPlatformStats = PostStatsTotals & { unavailable: PostStatsMetric[]; updatedAt: string };

export type ReadPostPlatformStats = (input: {
  authUser: AuthUser;
  postId: string;
}) => Promise<Map<Platform, PublicPostPlatformStats> | undefined>;

/**
 * GET /posts/:id: the latest totals per platform row that has stats, only
 * while the switch is on and the plan includes stats; undefined otherwise
 * (the answer then has no `stats` at all).
 */
export const createPostPlatformStatsReader = ({ readAccess, store }: {
  readAccess: ReadPostStatsAccess;
  store: Pick<PostStatsStore, 'readPostPlatformStats'>;
}): ReadPostPlatformStats => async ({ authUser, postId }) => {
  try {
    const access = await readAccess(authUser);
    if (!access.enabled || !access.included) return undefined;
    const rows = await store.readPostPlatformStats({ userId: authUser.id, postId });
    return new Map(rows.map((row) => [row.platform, {
      ...row.totals, unavailable: readUnavailablePostStatsMetrics(row.platform), updatedAt: row.updatedAt
    }]));
  } catch (error) {
    // Best-effort: the post detail answers without stats.
    reportMonitoringError(error, { operation: 'postStats.postDetail' });
    return undefined;
  }
};

const unavailableAnswer = (access: PostStatsAccess) => ({
  status: 'ok' as const,
  available: false as const,
  reason: access.enabled ? 'PAID_PLAN_REQUIRED' as const : 'NOT_ENABLED' as const
});

export const registerPostStatsRoutes = (
  router: Router,
  authMiddleware: RequestHandler,
  { readAccess, store, now = () => new Date() }: {
    readAccess: ReadPostStatsAccess;
    store: PostStatsStore;
    now?: () => Date;
  }
) => {
  // Answers for the owner, or undefined after it already answered.
  const prepare = async (rangeValue: unknown, response: Response) => {
    response.setHeader('Cache-Control', 'private, no-store');
    const authUser = readAuthUser(response.locals);
    if (!authUser) {
      response.status(401).json({ status: 'error', message: 'Authenticated user is required' });
      return undefined;
    }
    const access = await readAccess(authUser);
    if (!access.enabled || !access.included) {
      response.json(unavailableAnswer(access));
      return undefined;
    }
    const range = readPostStatsRange(rangeValue);
    if (!range) {
      response.status(400).json({
        status: 'error', code: 'INVALID_POST_STATS_RANGE', message: 'range must be 7d or 30d'
      });
      return undefined;
    }
    const at = now();
    const window = readPostStatsWindow(at, range);
    const rows = await store.listDayRows({ userId: authUser.id, fromDay: window.fetchFrom, toDay: window.end });
    return { authUser, range, at, rows };
  };

  router.get('/post-stats/summary', authMiddleware, async (request, response) => {
    const prepared = await prepare(request.query.range, response);
    if (!prepared) return;
    const updatedAt = await store.readLatestUpdate({ userId: prepared.authUser.id });
    response.json(buildPostStatsSummary({
      rows: prepared.rows, now: prepared.at, range: prepared.range, ...(updatedAt ? { updatedAt } : {})
    }));
  });

  router.get('/post-stats/posts', authMiddleware, async (request, response) => {
    const prepared = await prepare(request.query.range, response);
    if (!prepared) return;
    const ranked = rankPostStatsPosts({ rows: prepared.rows, now: prepared.at, range: prepared.range });
    const info = new Map((await store.listPostInfo({
      userId: prepared.authUser.id, postIds: ranked.map((post) => post.postId)
    })).map((post) => [post.postId, post]));
    response.json({
      status: 'ok',
      available: true,
      range: prepared.range,
      posts: ranked.flatMap((post) => {
        const details = info.get(post.postId);
        if (!details) return [];
        return [{
          postId: post.postId,
          captionPreview: readCaptionPreview(details.caption),
          publishedAt: details.publishedAt ?? null,
          totals: post.totals,
          platforms: post.platforms
        }];
      })
    });
  });
};
