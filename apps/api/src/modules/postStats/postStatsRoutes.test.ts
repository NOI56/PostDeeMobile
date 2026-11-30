import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import { createFakePostProxyClient } from '../postProxy/fakePostProxyClient.js';
import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import { createInMemoryPublishQueue } from '../queue/publishQueue.js';
import { createPostStore } from '../posts/postStore.js';
import { registerPostRoutes } from '../posts/postRoutes.js';
import { createSubscriptionStore } from '../subscriptions/subscriptionStore.js';
import { createUserStore } from '../users/userStore.js';
import {
  createPostPlatformStatsReader,
  registerPostStatsRoutes,
  type PostStatsAccess
} from './postStatsRoutes.js';
import { createInMemoryPostStatsStore } from './postStatsStore.js';
import type { PostStatsSyncSweeper } from './postStatsSync.js';

const now = new Date('2026-12-01T10:00:00.000Z');
const owner = 'stats-owner';
const totals = (views: number, likes = 0, comments = 0, shares = 0) => ({ views, likes, comments, shares });

const seededStore = () => {
  const store = createInMemoryPostStatsStore();
  store.seedRow({
    id: 'pp-1', postId: 'post-1', userId: owner, platform: 'TIKTOK', providerPostId: 'pp_1',
    publishedAt: '2026-11-28T09:00:00.000Z', caption: `  ${'Launch day '.repeat(10)}`,
    totals: totals(900, 40, 6, 3), statsUpdatedAt: '2026-12-01T08:00:00.000Z',
    days: [{ day: '2026-11-28', totals: totals(500, 20, 2, 1) }, { day: '2026-12-01', totals: totals(900, 40, 6, 3) }]
  });
  store.seedRow({
    id: 'pp-2', postId: 'post-1', userId: owner, platform: 'YOUTUBE_SHORTS', providerPostId: 'pp_2',
    publishedAt: '2026-11-28T09:05:00.000Z', caption: `  ${'Launch day '.repeat(10)}`,
    totals: totals(100, 5, 1), statsUpdatedAt: '2026-12-01T09:30:00.000Z',
    days: [{ day: '2026-11-30', totals: totals(100, 5, 1) }]
  });
  store.seedRow({
    id: 'pp-3', postId: 'post-2', userId: owner, platform: 'INSTAGRAM_REELS', providerPostId: 'pp_3',
    publishedAt: '2026-11-30T12:00:00.000Z', caption: 'Second',
    totals: totals(2000), statsUpdatedAt: '2026-12-01T07:00:00.000Z',
    days: [{ day: '2026-12-01', totals: totals(2000) }]
  });
  // Another member's numbers never show up.
  store.seedRow({
    id: 'pp-x', postId: 'post-x', userId: 'someone-else', platform: 'TIKTOK', providerPostId: 'pp_x',
    publishedAt: '2026-11-30T12:00:00.000Z', caption: 'Foreign secret',
    totals: totals(99999), statsUpdatedAt: '2026-12-01T09:59:00.000Z',
    days: [{ day: '2026-12-01', totals: totals(99999) }]
  });
  return store;
};

const routeApp = (access: PostStatsAccess, store = seededStore()) => {
  const app = express();
  const router = express.Router();
  registerPostStatsRoutes(router, (req, res, next) => {
    const userId = req.get('x-test-owner');
    if (userId) res.locals.authUser = { id: userId, provider: 'mock' };
    next();
  }, { readAccess: async () => access, store, now: () => now });
  app.use(router);
  return app;
};

describe('post stats routes', () => {
  it('answers the 7-day summary of the owner only', async () => {
    const response = await request(routeApp({ enabled: true, included: true }))
      .get('/post-stats/summary').set('x-test-owner', owner).expect(200);
    expect(response.headers['cache-control']).toBe('private, no-store');
    expect(response.body).toEqual({
      status: 'ok', available: true, range: '7d', updatedAt: '2026-12-01T09:30:00.000Z',
      totals: totals(3000, 45, 7, 3),
      previousTotals: totals(0),
      change: { views: null, likes: null, comments: null, shares: null },
      days: [
        { day: '2026-11-25', ...totals(0) },
        { day: '2026-11-26', ...totals(0) },
        { day: '2026-11-27', ...totals(0) },
        { day: '2026-11-28', ...totals(500, 20, 2, 1) },
        { day: '2026-11-29', ...totals(0) },
        { day: '2026-11-30', ...totals(100, 5, 1, 0) },
        { day: '2026-12-01', ...totals(2400, 20, 4, 2) }
      ],
      platforms: [
        { platform: 'TIKTOK', ...totals(900, 40, 6, 3), unavailable: [] },
        { platform: 'YOUTUBE_SHORTS', ...totals(100, 5, 1, 0), unavailable: ['shares'] },
        { platform: 'INSTAGRAM_REELS', ...totals(2000), unavailable: [] }
      ]
    });
  });

  it('answers 30 days on request and refuses other ranges', async () => {
    const app = routeApp({ enabled: true, included: true });
    const month = await request(app).get('/post-stats/summary?range=30d').set('x-test-owner', owner).expect(200);
    expect(month.body.days).toHaveLength(30);
    expect(month.body.range).toBe('30d');
    const invalid = await request(app).get('/post-stats/posts?range=90d').set('x-test-owner', owner).expect(400);
    expect(invalid.body).toEqual({ status: 'error', code: 'INVALID_POST_STATS_RANGE', message: 'range must be 7d or 30d' });
  });

  it('ranks the owner\'s posts by views in range with an 80-character caption preview', async () => {
    const response = await request(routeApp({ enabled: true, included: true }))
      .get('/post-stats/posts').set('x-test-owner', owner).expect(200);
    expect(response.body).toEqual({
      status: 'ok', available: true, range: '7d',
      posts: [
        {
          postId: 'post-2', captionPreview: 'Second', publishedAt: '2026-11-30T12:00:00.000Z',
          totals: totals(2000), platforms: [{ platform: 'INSTAGRAM_REELS', ...totals(2000), unavailable: [] }]
        },
        {
          postId: 'post-1', captionPreview: 'Launch day '.repeat(10).slice(0, 80),
          publishedAt: '2026-11-28T09:00:00.000Z', totals: totals(1000, 45, 7, 3),
          platforms: [
            { platform: 'TIKTOK', ...totals(900, 40, 6, 3), unavailable: [] },
            { platform: 'YOUTUBE_SHORTS', ...totals(100, 5, 1, 0), unavailable: ['shares'] }
          ]
        }
      ]
    });
    expect(JSON.stringify(response.body)).not.toContain('Foreign secret');
  });

  it.each([
    ['/post-stats/summary', { enabled: false, included: true }, 'NOT_ENABLED'],
    ['/post-stats/posts', { enabled: false, included: false }, 'NOT_ENABLED'],
    ['/post-stats/summary', { enabled: true, included: false }, 'PAID_PLAN_REQUIRED'],
    ['/post-stats/posts?range=30d', { enabled: true, included: false }, 'PAID_PLAN_REQUIRED']
  ])('%s answers available:false when %o', async (path, access, reason) => {
    const store = seededStore();
    const listDayRows = vi.spyOn(store, 'listDayRows');
    const response = await request(routeApp(access, store)).get(path).set('x-test-owner', owner).expect(200);
    expect(response.body).toEqual({ status: 'ok', available: false, reason });
    expect(listDayRows).not.toHaveBeenCalled();
  });

  it('requires a signed-in member', async () => {
    await request(routeApp({ enabled: true, included: true })).get('/post-stats/summary').expect(401);
  });
});

describe('post detail stats', () => {
  const fixture = async (access: PostStatsAccess) => {
    const posts = createPostStore();
    const publishStore = createInMemoryPlatformPublishStore();
    const post = await posts.create({
      userId: owner, caption: 'With stats', videoS3Key: `uploads/${owner}/clip/video.mp4`,
      platforms: ['TIKTOK', 'YOUTUBE_SHORTS']
    });
    await publishStore.recordResults({ postId: post.id, results: [
      { platform: 'TIKTOK', status: 'PUBLISHED', externalPostId: 'tt-1', deliveryOutcome: 'LIVE', publishedAt: '2026-11-30T00:00:00.000Z' },
      { platform: 'YOUTUBE_SHORTS', status: 'PUBLISHED', externalPostId: 'yt-1', deliveryOutcome: 'LIVE', publishedAt: '2026-11-30T00:00:00.000Z' }
    ] });
    const stats = createInMemoryPostStatsStore();
    stats.seedRow({
      id: 'row-tt', postId: post.id, userId: owner, platform: 'TIKTOK', providerPostId: 'pp_1',
      publishedAt: '2026-11-30T00:00:00.000Z', totals: totals(321, 12, 3, 2), statsUpdatedAt: '2026-12-01T08:00:00.000Z'
    });
    const app = express();
    const router = express.Router();
    registerPostRoutes(router, posts, createInMemoryPublishQueue(), (req, res, next) => {
      const userId = req.get('x-test-owner');
      if (userId) res.locals.authUser = { id: userId, provider: 'mock' };
      next();
    }, createUserStore(), createSubscriptionStore(), publishStore, {
      readPostPlatformStats: createPostPlatformStatsReader({ readAccess: async () => access, store: stats })
    });
    app.use(router);
    return { app, post };
  };

  it('adds stats to the platform entries that have them when enabled and included', async () => {
    const { app, post } = await fixture({ enabled: true, included: true });
    const response = await request(app).get(`/posts/${post.id}`).set('x-test-owner', owner).expect(200);
    const results = response.body.post.platformResults as Array<Record<string, unknown>>;
    expect(results.find((result) => result.platform === 'TIKTOK')).toMatchObject({
      stats: { views: 321, likes: 12, comments: 3, shares: 2, unavailable: [], updatedAt: '2026-12-01T08:00:00.000Z' }
    });
    expect(results.find((result) => result.platform === 'YOUTUBE_SHORTS')).not.toHaveProperty('stats');
  });

  it.each([{ enabled: false, included: true }, { enabled: true, included: false }])(
    'has no stats with %o', async (access) => {
      const { app, post } = await fixture(access);
      const response = await request(app).get(`/posts/${post.id}`).set('x-test-owner', owner).expect(200);
      for (const result of response.body.post.platformResults as Array<Record<string, unknown>>) {
        expect(result).not.toHaveProperty('stats');
      }
    });

  it('still answers the post when reading stats fails', async () => {
    const stats = createInMemoryPostStatsStore();
    vi.spyOn(stats, 'readPostPlatformStats').mockRejectedValue(new Error('db down'));
    const reader = createPostPlatformStatsReader({ readAccess: async () => ({ enabled: true, included: true }), store: stats });
    await expect(reader({ authUser: { id: owner, provider: 'mock' }, postId: 'p' })).resolves.toBeUndefined();
  });
});

describe('post stats in the app', () => {
  const postProxyEnv = {
    SOCIAL_PUBLISHER: 'postproxy',
    POSTPROXY_API_KEY: 'postproxy-test-key',
    PUBLIC_API_BASE_URL: 'https://api.postdee.test'
  };
  const buildApp = (env: Record<string, string>) => createApp({
    config: readServerConfig(env),
    postProxyClient: createFakePostProxyClient(),
    postStatsStore: seededStore(),
    now: () => now
  });

  it('is off by default: NOT_ENABLED, billing enabled:false, no sync, /analytics/summary still retired', async () => {
    const app = buildApp(postProxyEnv);
    expect(app.locals.postStatsSyncSweeper).toBeUndefined();
    const summary = await request(app).get('/post-stats/summary')
      .set('x-postdee-user-id', owner).set('x-postdee-subscription-plan', 'PRO').expect(200);
    expect(summary.body).toEqual({ status: 'ok', available: false, reason: 'NOT_ENABLED' });
    const billing = await request(app).get('/billing/subscription')
      .set('x-postdee-user-id', owner).set('x-postdee-subscription-plan', 'PRO').expect(200);
    expect(billing.body.subscription).toMatchObject({ canUseAnalytics: false, postStats: { enabled: false, included: true } });
    const analytics = await request(app).get('/analytics/summary')
      .set('x-postdee-user-id', owner).set('x-postdee-subscription-plan', 'PRO').expect(410);
    expect(analytics.body.code).toBe('ANALYTICS_RETIRED');
  });

  it('with POST_STATS_SYNC=on: paid plans read stats, BASIC gets PAID_PLAN_REQUIRED, the sync exists', async () => {
    const app = buildApp({ ...postProxyEnv, POST_STATS_SYNC: 'on' });
    expect((app.locals.postStatsSyncSweeper as PostStatsSyncSweeper | undefined)?.runOnce).toBeTypeOf('function');
    const paid = await request(app).get('/post-stats/summary')
      .set('x-postdee-user-id', owner).set('x-postdee-subscription-plan', 'STARTER').expect(200);
    expect(paid.body).toMatchObject({ available: true, totals: totals(3000, 45, 7, 3) });
    const free = await request(app).get('/post-stats/posts')
      .set('x-postdee-user-id', owner).set('x-postdee-subscription-plan', 'BASIC').expect(200);
    expect(free.body).toEqual({ status: 'ok', available: false, reason: 'PAID_PLAN_REQUIRED' });
    const billing = await request(app).get('/billing/subscription')
      .set('x-postdee-user-id', owner).set('x-postdee-subscription-plan', 'BASIC').expect(200);
    expect(billing.body.subscription).toMatchObject({ canUseAnalytics: false, postStats: { enabled: true, included: false } });
    const business = await request(app).get('/billing/subscription')
      .set('x-postdee-user-id', owner).set('x-postdee-subscription-plan', 'BUSINESS').expect(200);
    expect(business.body.subscription.postStats).toEqual({ enabled: true, included: true });
  });
});
