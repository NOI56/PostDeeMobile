import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import { createFakePostProxyClient } from '../postProxy/fakePostProxyClient.js';
import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import { createInMemoryPublishQueue } from '../queue/publishQueue.js';
import { createOptionalPreviewUrlReader, type CreateOptionalPreviewUrl } from '../posts/optionalPreviewUrl.js';
import { createPostStore } from '../posts/postStore.js';
import { registerPostRoutes } from '../posts/postRoutes.js';
import { createInMemorySocialConnectionStore } from '../socialConnections/socialConnectionStore.js';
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

const routeApp = (
  access: PostStatsAccess,
  store = seededStore(),
  extra: { createPreviewUrl?: CreateOptionalPreviewUrl } = {}
) => {
  const app = express();
  const router = express.Router();
  registerPostStatsRoutes(router, (req, res, next) => {
    const userId = req.get('x-test-owner');
    if (userId) res.locals.authUser = { id: userId, provider: 'mock' };
    next();
  }, { readAccess: async () => access, store, now: () => now, ...extra });
  app.use(router);
  return app;
};

describe('post stats routes', () => {
  it('answers the 7-day summary of the owner only', async () => {
    const response = await request(routeApp({ enabled: true, included: true }))
      .get('/post-stats/summary').set('x-test-owner', owner).expect(200);
    expect(response.headers['cache-control']).toBe('private, no-store');
    expect(response.body).toEqual({
      status: 'ok', available: true, range: '7d', ranges: ['7d', '30d', '90d'], updatedAt: '2026-12-01T09:30:00.000Z',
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

  it('answers 30 and 90 days on request and refuses other ranges', async () => {
    const store = seededStore();
    // Its first month (still read) lies 42 to 57 days before `now`: inside
    // 90 days, and in the 30 days before the 30-day range.
    store.seedRow({
      id: 'pp-old', postId: 'post-old', userId: owner, platform: 'FACEBOOK_REELS', providerPostId: 'pp_old',
      publishedAt: '2026-10-05T09:00:00.000Z', caption: 'October',
      totals: totals(700, 30), statsUpdatedAt: '2026-10-20T09:00:00.000Z',
      days: [{ day: '2026-10-05', totals: totals(300, 10) }, { day: '2026-10-20', totals: totals(700, 30) }]
    });
    const app = routeApp({ enabled: true, included: true }, store);
    const month = await request(app).get('/post-stats/summary?range=30d').set('x-test-owner', owner).expect(200);
    expect(month.body).toMatchObject({
      range: '30d', ranges: ['7d', '30d', '90d'], totals: totals(3000, 45, 7, 3), previousTotals: totals(700, 30)
    });
    expect(month.body.days).toHaveLength(30);
    const quarter = await request(app).get('/post-stats/summary?range=90d').set('x-test-owner', owner).expect(200);
    expect(quarter.body).toMatchObject({
      range: '90d', ranges: ['7d', '30d', '90d'], updatedAt: '2026-12-01T09:30:00.000Z',
      totals: totals(3700, 75, 7, 3), previousTotals: totals(0)
    });
    expect(quarter.body.days).toHaveLength(90);
    expect(quarter.body.days[0].day).toBe('2026-09-03');
    expect(quarter.body.platforms.map((entry: { platform: string }) => entry.platform))
      .toEqual(['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS']);
    const quarterPosts = await request(app).get('/post-stats/posts?range=90d').set('x-test-owner', owner).expect(200);
    expect(quarterPosts.body.range).toBe('90d');
    expect(quarterPosts.body.posts.map((post: { postId: string }) => post.postId)).toEqual(['post-2', 'post-1', 'post-old']);
    const monthPosts = await request(app).get('/post-stats/posts?range=30d').set('x-test-owner', owner).expect(200);
    expect(monthPosts.body.posts.map((post: { postId: string }) => post.postId)).toEqual(['post-2', 'post-1']);
    for (const range of ['1y', '14d', 'today']) {
      const invalid = await request(app).get(`/post-stats/posts?range=${range}`).set('x-test-owner', owner).expect(400);
      expect(invalid.body).toEqual({
        status: 'error', code: 'INVALID_POST_STATS_RANGE', message: 'range must be one of 7d, 30d, 90d'
      });
    }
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

  it('links each listed post\'s own server still, best-effort', async () => {
    const store = createInMemoryPostStatsStore();
    const stills = [
      `uploads/${owner}/post-thumbnail/a.jpg`,
      'uploads/someone-else/post-thumbnail/b.jpg',
      undefined,
      `uploads/${owner}/post-thumbnail/broken.jpg`
    ];
    for (const [index, still] of stills.entries()) {
      store.seedRow({
        id: `pp-${index}`, postId: `post-${index}`, userId: owner, platform: 'TIKTOK', providerPostId: `pp_${index}`,
        publishedAt: '2026-11-30T12:00:00.000Z', caption: `Post ${index}`,
        ...(still ? { thumbnailS3Key: still } : {}),
        totals: totals(100 - index), statsUpdatedAt: '2026-12-01T07:00:00.000Z',
        days: [{ day: '2026-12-01', totals: totals(100 - index) }]
      });
    }
    const sign = vi.fn(async (key: string) => {
      if (key.endsWith('broken.jpg')) throw new Error('storage down: internal detail');
      return `https://media.example.test/${key}?signature=1`;
    });
    const response = await request(routeApp({ enabled: true, included: true }, store, {
      createPreviewUrl: createOptionalPreviewUrlReader(sign)
    })).get('/post-stats/posts').set('x-test-owner', owner).expect(200);

    expect(response.body.posts.map((post: { postId: string; thumbnailUrl?: string }) =>
      [post.postId, post.thumbnailUrl])).toEqual([
      ['post-0', `https://media.example.test/uploads/${owner}/post-thumbnail/a.jpg?signature=1`],
      // Another member's key is never signed; no still and a failed signer
      // leave the post listed without one.
      ['post-1', undefined],
      ['post-2', undefined],
      ['post-3', undefined]
    ]);
    expect(sign.mock.calls.map(([key]) => key)).toEqual([stills[0], stills[3]]);
    expect(JSON.stringify(response.body)).not.toContain('internal detail');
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

describe('post stats of one account set', () => {
  // post-a is in set 1, post-b in set 2, post-c was stored without a set.
  const setStore = () => {
    const store = createInMemoryPostStatsStore();
    store.seedRow({
      id: 'a-tt', postId: 'post-a', userId: owner, platform: 'TIKTOK', providerPostId: 'pp_a', accountSet: 1,
      publishedAt: '2026-11-30T09:00:00.000Z', caption: 'Set one', totals: totals(100, 10),
      statsUpdatedAt: '2026-12-01T08:00:00.000Z', days: [{ day: '2026-12-01', totals: totals(100, 10) }]
    });
    store.seedRow({
      id: 'b-yt', postId: 'post-b', userId: owner, platform: 'YOUTUBE_SHORTS', providerPostId: 'pp_b', accountSet: 2,
      publishedAt: '2026-11-30T10:00:00.000Z', caption: 'Set two', totals: totals(700, 70),
      statsUpdatedAt: '2026-12-01T09:00:00.000Z', days: [{ day: '2026-12-01', totals: totals(700, 70) }]
    });
    store.seedRow({
      id: 'c-ig', postId: 'post-c', userId: owner, platform: 'INSTAGRAM_REELS', providerPostId: 'pp_c',
      publishedAt: '2026-11-30T11:00:00.000Z', caption: 'Older post', totals: totals(30, 3),
      statsUpdatedAt: '2026-12-01T07:00:00.000Z', days: [{ day: '2026-12-01', totals: totals(30, 3) }]
    });
    return store;
  };

  const setApp = (readPrimaryAccountSet?: (userId: string) => Promise<number>, store = setStore()) => {
    const app = express();
    const router = express.Router();
    registerPostStatsRoutes(router, (req, res, next) => {
      res.locals.authUser = { id: owner, provider: 'mock' };
      next();
    }, {
      readAccess: async () => ({ enabled: true, included: true }),
      store,
      now: () => now,
      ...(readPrimaryAccountSet ? { readPrimaryAccountSet } : {})
    });
    app.use(router);
    return app;
  };

  it('counts only the chosen set and names it in both answers', async () => {
    const app = setApp(async () => 1);
    const summary = await request(app).get('/post-stats/summary?accountSet=2').expect(200);
    expect(summary.body).toMatchObject({
      available: true, accountSet: 2, totals: totals(700, 70),
      platforms: [{ platform: 'YOUTUBE_SHORTS', ...totals(700, 70, 0, 0), unavailable: ['shares'] }]
    });
    expect(summary.body.platforms).toHaveLength(1);
    const posts = await request(app).get('/post-stats/posts?range=30d&accountSet=2').expect(200);
    expect(posts.body).toMatchObject({ available: true, range: '30d', accountSet: 2 });
    expect(posts.body.posts.map((post: { postId: string }) => post.postId)).toEqual(['post-b']);
    expect(posts.body.posts[0].accountSet).toBe(2);
  });

  it('puts a post stored without a set in the primary set', async () => {
    const readPrimary = vi.fn(async () => 2);
    const app = setApp(readPrimary);
    const second = await request(app).get('/post-stats/summary?accountSet=2').expect(200);
    expect(second.body.totals).toEqual(totals(730, 73));
    const first = await request(app).get('/post-stats/posts?accountSet=1').expect(200);
    expect(first.body.posts.map((post: { postId: string }) => post.postId)).toEqual(['post-a']);
    expect(readPrimary).toHaveBeenCalledWith(owner);
  });

  it('uses set 1 as the primary set when no reader is wired', async () => {
    const first = await request(setApp()).get('/post-stats/summary?accountSet=1').expect(200);
    expect(first.body.totals).toEqual(totals(130, 13));
  });

  it('keeps every set together without accountSet and reads no primary set', async () => {
    const readPrimary = vi.fn(async () => 2);
    const app = setApp(readPrimary);
    const summary = await request(app).get('/post-stats/summary').expect(200);
    expect(summary.body.totals).toEqual(totals(830, 83));
    expect(summary.body).not.toHaveProperty('accountSet');
    const posts = await request(app).get('/post-stats/posts').expect(200);
    expect(posts.body).not.toHaveProperty('accountSet');
    // A post names its set only when it was stored with one.
    expect(posts.body.posts.map((post: { postId: string; accountSet?: number }) => [post.postId, post.accountSet]))
      .toEqual([['post-b', 2], ['post-a', 1], ['post-c', undefined]]);
    expect(readPrimary).not.toHaveBeenCalled();
  });

  it('reads no primary set when every counted post has a stored set', async () => {
    const store = setStore();
    store.removePost('post-c');
    const readPrimary = vi.fn(async () => 1);
    const response = await request(setApp(readPrimary, store)).get('/post-stats/summary?accountSet=1').expect(200);
    expect(response.body.totals).toEqual(totals(100, 10));
    expect(readPrimary).not.toHaveBeenCalled();
  });

  it.each(['0', '11', '1.5', 'two', '-1', ''])('refuses accountSet=%s', async (value) => {
    const response = await request(setApp()).get(`/post-stats/summary?accountSet=${value}`).expect(400);
    expect(response.body).toEqual({
      status: 'error', code: 'INVALID_POST_STATS_ACCOUNT_SET',
      message: 'accountSet must be a whole number from 1 to 10 when provided'
    });
  });

  it('refuses a repeated accountSet', async () => {
    const response = await request(setApp()).get('/post-stats/posts?accountSet=1&accountSet=2').expect(400);
    expect(response.body.code).toBe('INVALID_POST_STATS_ACCOUNT_SET');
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

  it('puts posts stored without a set in the member\'s primary set (the set chosen as active)', async () => {
    const socialConnectionStore = createInMemorySocialConnectionStore();
    await socialConnectionStore.setActiveAccountSets?.({ userId: owner, setNumbers: [2], now: now.toISOString() });
    const app = createApp({
      config: readServerConfig({ ...postProxyEnv, POST_STATS_SYNC: 'on' }),
      postProxyClient: createFakePostProxyClient(),
      postStatsStore: seededStore(),
      socialConnectionStore,
      now: () => now
    });
    const second = await request(app).get('/post-stats/summary?accountSet=2')
      .set('x-postdee-user-id', owner).set('x-postdee-subscription-plan', 'PRO').expect(200);
    expect(second.body).toMatchObject({ accountSet: 2, totals: totals(3000, 45, 7, 3) });
    const first = await request(app).get('/post-stats/summary?accountSet=1')
      .set('x-postdee-user-id', owner).set('x-postdee-subscription-plan', 'PRO').expect(200);
    expect(first.body).toMatchObject({ accountSet: 1, totals: totals(0), platforms: [] });
  });
});
