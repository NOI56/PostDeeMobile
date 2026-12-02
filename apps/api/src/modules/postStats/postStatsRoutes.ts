import type { RequestHandler, Response, Router } from 'express';

import { reportMonitoringError } from '../../monitoring/sentryMonitoring.js';
import { readAuthUser, type AuthUser } from '../auth/authTypes.js';
import { maxSocialAccountSetsWithExtras } from '../billing/extraAccountSetCatalog.js';
import type { CreateOptionalPreviewUrl } from '../posts/optionalPreviewUrl.js';
import type { Platform } from '../posts/postStore.js';
import { defaultSocialAccountSet, isSocialAccountSetNumber } from '../socialConnections/socialConnectionStore.js';
import { canViewPostStats } from '../subscriptions/subscriptionEntitlements.js';
import type { SubscriptionStore } from '../subscriptions/subscriptionStore.js';
import {
  buildPostStatsSummary,
  postStatsRanges,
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
 *
 * Optional `accountSet` (2026-12-02): the numbers of one account set
 * ("บัญชี 2") instead of every set together. A post counts in its stored set;
 * one stored without a set (before 2026-11-27) counts in the member's current
 * primary set, as the calendar shows it.
 */

export type PostStatsAccess = { enabled: boolean; included: boolean };

// The member's primary account set (the set chosen as active, else set 1).
export type ReadPrimaryAccountSet = (userId: string) => Promise<number>;

// The `accountSet` query: absent (every set) or one whole set number 1..10.
const readPostStatsAccountSet = (value: unknown): { ok: true; value?: number } | { ok: false } => {
  if (value === undefined) return { ok: true };
  const number = typeof value === 'string' && /^\d{1,2}$/.test(value) ? Number(value) : Number.NaN;
  return isSocialAccountSetNumber(number, maxSocialAccountSetsWithExtras) ? { ok: true, value: number } : { ok: false };
};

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
  { readAccess, store, readPrimaryAccountSet, createPreviewUrl, now = () => new Date() }: {
    readAccess: ReadPostStatsAccess;
    store: PostStatsStore;
    // Without it, posts stored without a set count in set 1.
    readPrimaryAccountSet?: ReadPrimaryAccountSet;
    // Signs each listed post's server still (`thumbnailUrl`); without it, or
    // when signing fails, the post is listed without one.
    createPreviewUrl?: CreateOptionalPreviewUrl;
    now?: () => Date;
  }
) => {
  // Answers for the owner, or undefined after it already answered.
  const prepare = async (rangeValue: unknown, accountSetValue: unknown, response: Response) => {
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
        status: 'error', code: 'INVALID_POST_STATS_RANGE', message: `range must be one of ${postStatsRanges.join(', ')}`
      });
      return undefined;
    }
    const accountSet = readPostStatsAccountSet(accountSetValue);
    if (!accountSet.ok) {
      response.status(400).json({
        status: 'error',
        code: 'INVALID_POST_STATS_ACCOUNT_SET',
        message: `accountSet must be a whole number from 1 to ${maxSocialAccountSetsWithExtras} when provided`
      });
      return undefined;
    }
    const at = now();
    const window = readPostStatsWindow(at, range);
    let rows = await store.listDayRows({ userId: authUser.id, fromDay: window.fetchFrom, toDay: window.end });
    const shownSet = accountSet.value;
    if (shownSet !== undefined) {
      // The primary set is read only when a post has no stored set.
      const primary = rows.some((row) => row.accountSet === undefined)
        ? await readPrimaryAccountSet?.(authUser.id) ?? defaultSocialAccountSet
        : defaultSocialAccountSet;
      rows = rows.filter((row) => (row.accountSet ?? primary) === shownSet);
    }
    return { authUser, range, at, rows, ...(shownSet !== undefined ? { accountSet: shownSet } : {}) };
  };

  router.get('/post-stats/summary', authMiddleware, async (request, response) => {
    const prepared = await prepare(request.query.range, request.query.accountSet, response);
    if (!prepared) return;
    const updatedAt = await store.readLatestUpdate({ userId: prepared.authUser.id });
    response.json({
      ...buildPostStatsSummary({
        rows: prepared.rows, now: prepared.at, range: prepared.range, ...(updatedAt ? { updatedAt } : {})
      }),
      ...(prepared.accountSet !== undefined ? { accountSet: prepared.accountSet } : {})
    });
  });

  router.get('/post-stats/posts', authMiddleware, async (request, response) => {
    const prepared = await prepare(request.query.range, request.query.accountSet, response);
    if (!prepared) return;
    const ranked = rankPostStatsPosts({ rows: prepared.rows, now: prepared.at, range: prepared.range });
    const userId = prepared.authUser.id;
    const info = new Map((await store.listPostInfo({
      userId, postIds: ranked.map((post) => post.postId)
    })).map((post) => [post.postId, post]));
    // The server still only (kept after media retention), never the cover
    // or the video. Signing is best-effort and runs for the listed posts.
    const posts = await Promise.all(ranked.map(async (post) => {
      const details = info.get(post.postId);
      if (!details) return undefined;
      const thumbnailUrl = await createPreviewUrl?.(details.thumbnailS3Key, userId);
      return {
        postId: post.postId,
        captionPreview: readCaptionPreview(details.caption),
        publishedAt: details.publishedAt ?? null,
        // Only a stored set; the app puts a post without one in the primary set.
        ...(details.accountSet !== undefined ? { accountSet: details.accountSet } : {}),
        ...(thumbnailUrl ? { thumbnailUrl } : {}),
        totals: post.totals,
        platforms: post.platforms
      };
    }));
    response.json({
      status: 'ok',
      available: true,
      range: prepared.range,
      ...(prepared.accountSet !== undefined ? { accountSet: prepared.accountSet } : {}),
      posts: posts.filter((post) => post !== undefined)
    });
  });
};
