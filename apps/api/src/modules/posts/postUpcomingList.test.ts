import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createInMemoryPlatformPublishStore, type PlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import { createInMemoryPublishQueue } from '../queue/publishQueue.js';
import { createSubscriptionStore } from '../subscriptions/subscriptionStore.js';
import type { AccountSetNumberLookup } from '../socialConnections/socialAccountTargets.js';
import { createUserStore } from '../users/userStore.js';
import { createPostStore, type PostStore } from './postStore.js';
import { legacyPostListMaxPosts, registerPostRoutes } from './postRoutes.js';

const owner = 'upcoming-owner';
const fixedNow = new Date('2026-11-28T10:00:00.000Z');
const at = (minutes: number) => new Date(fixedNow.getTime() + minutes * 60 * 1000).toISOString();

const buildApp = (
  store: PostStore,
  {
    platformPublishStore = createInMemoryPlatformPublishStore(),
    readAccountSetNumbers
  }: {
    platformPublishStore?: PlatformPublishStore;
    readAccountSetNumbers?: (userId: string) => Promise<AccountSetNumberLookup>;
  } = {}
) => {
  const app = express();
  app.use(express.json());
  const router = express.Router();
  registerPostRoutes(router, store, createInMemoryPublishQueue(), (_request, response, next) => {
    response.locals.authUser = { id: owner, provider: 'mock' };
    next();
  }, createUserStore(), { ...createSubscriptionStore(), getPlan: async () => 'PRO' as const },
  platformPublishStore, { now: () => fixedNow, ...(readAccountSetNumbers ? { readAccountSetNumbers } : {}) });
  app.use(router);
  return app;
};

const createScheduled = (store: PostStore, id: string, scheduledAt: string | undefined, userId = owner) =>
  store.create({
    userId,
    caption: id,
    videoS3Key: `uploads/${userId}/${id}/video.mp4`,
    platforms: ['TIKTOK'],
    ...(scheduledAt ? { scheduledAt } : {})
  });

// An account with a long history: finished and past scheduled posts, a
// post-now post, a cancelled post, another owner's post, and twelve waiting
// future posts created out of time order.
const seedHistory = async () => {
  const store = createPostStore();
  for (const hour of [7, 3, 12, 1, 9, 5, 11, 2, 8, 4, 10, 6]) {
    await createScheduled(store, `future-${hour}h`, at(hour * 60));
  }
  // Within the two-minute clock tolerance: still listed.
  await createScheduled(store, 'just-due', at(-1));
  await createScheduled(store, 'past-queued', at(-10));
  // One minute apart: with one shared time their order would follow creation
  // times, which differ only when a busy machine crosses a millisecond.
  for (const [minute, [id, status]] of ([['published', 'PUBLISHED'], ['failed', 'FAILED'],
    ['partial', 'PARTIAL_PUBLISHED'], ['publishing', 'PUBLISHING']] as const).entries()) {
    const post = await createScheduled(store, id, at(30 + minute));
    await store.updateStatus({ postId: post.id, status });
  }
  const cancelled = await createScheduled(store, 'cancelled', at(45));
  expect(await store.remove({ postId: cancelled.id, userId: owner })).toBe(true);
  await createScheduled(store, 'post-now', undefined);
  await createScheduled(store, 'other-owner', at(20), 'someone-else');
  return store;
};

const captions = (body: { posts: Array<{ caption: string }> }) => body.posts.map((post) => post.caption);

describe('GET /posts?scheduled=true&upcoming=true', () => {
  it('returns only the owner\'s waiting posts from two minutes ago on, earliest first, at most ten', async () => {
    const store = await seedHistory();
    const list = vi.spyOn(store, 'list');

    const response = await request(buildApp(store)).get('/posts?scheduled=true&upcoming=true').expect(200);

    expect(response.headers['cache-control']).toBe('private, no-store');
    expect(captions(response.body)).toEqual([
      'just-due', 'future-1h', 'future-2h', 'future-3h', 'future-4h',
      'future-5h', 'future-6h', 'future-7h', 'future-8h', 'future-9h'
    ]);
    expect(response.body.nextCursor).toBeUndefined();
    // The bounded read never loads the owner's whole history.
    expect(list).not.toHaveBeenCalled();
  });

  it('answers each post in the same shape as the full scheduled list', async () => {
    const store = await seedHistory();
    const app = buildApp(store);

    const upcoming = await request(app).get('/posts?scheduled=true&upcoming=true&limit=1').expect(200);
    const legacy = await request(app).get('/posts?scheduled=true').expect(200);

    expect(upcoming.body.status).toBe('ok');
    expect(upcoming.body.posts).toHaveLength(1);
    const [first] = upcoming.body.posts;
    expect(legacy.body.posts.find((post: { id: string }) => post.id === first.id)).toEqual(first);
  });

  it('lets an explicit limit of 1 to 50 change the cap', async () => {
    const store = await seedHistory();
    const app = buildApp(store);

    expect(captions((await request(app).get('/posts?scheduled=true&upcoming=true&limit=3').expect(200)).body))
      .toEqual(['just-due', 'future-1h', 'future-2h']);
    expect((await request(app).get('/posts?scheduled=true&upcoming=true&limit=50').expect(200)).body.posts)
      .toHaveLength(13);
    // Larger values are held at 50, as on the other limited lists.
    expect((await request(app).get('/posts?scheduled=true&upcoming=true&limit=51').expect(200)).body.posts)
      .toHaveLength(13);
    for (const limit of ['0', '-1', 'two']) {
      const refused = await request(app).get(`/posts?scheduled=true&upcoming=true&limit=${limit}`).expect(400);
      expect(refused.body.code).toBe('INVALID_POST_LIMIT');
    }
  });

  it('refuses to combine with cursor pages', async () => {
    const store = await seedHistory();

    const response = await request(buildApp(store)).get('/posts?scheduled=true&upcoming=true&pageSize=10').expect(400);

    expect(response.body.code).toBe('INVALID_POST_PAGE');
  });

  it('keeps the same answer for a store without the bounded read', async () => {
    const bounded = await request(buildApp(await seedHistory())).get('/posts?scheduled=true&upcoming=true').expect(200);
    const store = await seedHistory();
    const { listUpcoming: _listUpcoming, ...withoutUpcoming } = store;

    const response = await request(buildApp(withoutUpcoming)).get('/posts?scheduled=true&upcoming=true').expect(200);

    expect(captions(response.body)).toEqual(captions(bounded.body));
  });

  it('never answers another owner\'s post even if the store returns one', async () => {
    const store = await seedHistory();
    const foreign = (await store.list({ userId: 'someone-else' }))[0];
    vi.spyOn(store, 'listUpcoming').mockResolvedValue([foreign]);

    const response = await request(buildApp(store)).get('/posts?scheduled=true&upcoming=true').expect(200);

    expect(response.body.posts).toEqual([]);
  });

  it('asks the store for the owner, the two-minute cutoff and the cap', async () => {
    const store = await seedHistory();
    const listUpcoming = vi.spyOn(store, 'listUpcoming');

    await request(buildApp(store)).get('/posts?scheduled=true&upcoming=true&limit=4').expect(200);

    expect(listUpcoming).toHaveBeenCalledWith({ userId: owner, scheduledFrom: at(-2), limit: 4 });
  });
});

describe('GET /posts without upcoming=true', () => {
  it('still returns every scheduled post (up to the legacy cap), finished and past ones included, by schedule time', async () => {
    const store = await seedHistory();
    const list = vi.spyOn(store, 'list');
    const listUpcoming = vi.spyOn(store, 'listUpcoming');

    const response = await request(buildApp(store)).get('/posts?scheduled=true').expect(200);

    expect(list).toHaveBeenCalledWith({ userId: owner, scheduledOnly: true, limit: legacyPostListMaxPosts });
    expect(listUpcoming).not.toHaveBeenCalled();
    expect(captions(response.body)).toEqual([
      'past-queued', 'just-due',
      'published', 'failed', 'partial', 'publishing',
      'future-1h', 'future-2h', 'future-3h', 'future-4h', 'future-5h', 'future-6h',
      'future-7h', 'future-8h', 'future-9h', 'future-10h', 'future-11h', 'future-12h'
    ]);
  });

  it('ignores upcoming=true without scheduled=true', async () => {
    const store = await seedHistory();
    const app = buildApp(store);

    const withFlag = await request(app).get('/posts?upcoming=true').expect(200);
    const without = await request(app).get('/posts').expect(200);

    expect(withFlag.body).toEqual(without.body);
    expect(without.body.posts).toHaveLength(19);
  });
});

describe('GET /posts result and account-set reads', () => {
  it('starts the account-set read without waiting for the platform results', async () => {
    const store = createPostStore();
    await store.create({
      userId: owner,
      caption: 'targeted',
      videoS3Key: `uploads/${owner}/targeted/video.mp4`,
      platforms: ['TIKTOK'],
      scheduledAt: at(60),
      platformTargets: { TIKTOK: { accountId: 'acct-1', connectedAt: '2026-11-01T00:00:00.000Z' } }
    });
    const platformPublishStore = createInMemoryPlatformPublishStore();
    let releaseResults!: () => void;
    const resultsGate = new Promise<void>((resolve) => { releaseResults = resolve; });
    const readListForPostIds = platformPublishStore.listForPostIds!.bind(platformPublishStore);
    let setReadStartedBeforeResults = false;
    let resultsDone = false;
    platformPublishStore.listForPostIds = async (postIds) => {
      await resultsGate;
      resultsDone = true;
      return readListForPostIds(postIds);
    };
    const readAccountSetNumbers = vi.fn(async () => {
      setReadStartedBeforeResults = !resultsDone;
      releaseResults();
      return () => 2;
    });

    const response = await request(buildApp(store, { platformPublishStore, readAccountSetNumbers }))
      .get('/posts?scheduled=true&upcoming=true').expect(200);

    expect(setReadStartedBeforeResults).toBe(true);
    expect(readAccountSetNumbers).toHaveBeenCalledWith(owner);
    expect(response.body.posts).toEqual([expect.objectContaining({ caption: 'targeted', accountSet: 2, platformResults: [] })]);
  });

  it('still fails the list when the platform results cannot be read', async () => {
    const store = await seedHistory();
    const platformPublishStore = createInMemoryPlatformPublishStore();
    platformPublishStore.listForPostIds = async () => { throw new Error('results unavailable'); };
    const app = buildApp(store, { platformPublishStore });
    app.use((_error: unknown, _request: express.Request, response: express.Response, _next: express.NextFunction) => {
      response.status(500).json({ status: 'error' });
    });

    await request(app).get('/posts?scheduled=true').expect(500);
    await request(app).get('/posts?scheduled=true&upcoming=true').expect(500);
  });
});
