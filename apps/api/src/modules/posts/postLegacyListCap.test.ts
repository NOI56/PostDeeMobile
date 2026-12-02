import express from 'express';
import request from 'supertest';
import { afterEach, describe, expect, it, vi } from 'vitest';

import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import { createInMemoryPublishQueue } from '../queue/publishQueue.js';
import { createSubscriptionStore } from '../subscriptions/subscriptionStore.js';
import { createUserStore } from '../users/userStore.js';
import { createPostStore } from './postStore.js';
import { legacyPostListMaxPosts, registerPostRoutes } from './postRoutes.js';

const owner = 'legacy-owner';

const createFixture = () => {
  const store = createPostStore();
  const list = vi.spyOn(store, 'list');
  const app = express();
  const router = express.Router();
  registerPostRoutes(router, store, createInMemoryPublishQueue(), (req, res, next) => {
    res.locals.authUser = { id: owner, provider: 'mock' };
    next();
  }, createUserStore(), createSubscriptionStore(), createInMemoryPlatformPublishStore());
  app.use(router);
  return { app, store, list };
};

const seed = async (
  store: ReturnType<typeof createPostStore>,
  createdAt: string,
  scheduledAt?: string
) => {
  vi.setSystemTime(new Date(createdAt));
  return store.create({
    userId: owner, caption: `Post at ${createdAt}`, videoS3Key: `uploads/${owner}/v.mp4`, platforms: ['TIKTOK'],
    ...(scheduledAt ? { scheduledAt } : {})
  });
};

// Installed builds read GET /posts (Calendar) and GET /posts?scheduled=true
// without paging. The server now bounds both reads; the cap sits above the
// 20 pages of 100 posts the current Calendar reads at most.
describe('GET /posts legacy lists for installed apps', () => {
  afterEach(() => { vi.useRealTimers(); });

  it('caps the plain list at the newest-created posts and keeps its order', async () => {
    vi.useFakeTimers({ toFake: ['Date'] });
    const { app, store, list } = createFixture();
    for (const day of ['01', '02', '03']) await seed(store, `2026-10-${day}T00:00:00.000Z`);

    const response = await request(app).get('/posts').expect(200);

    expect(legacyPostListMaxPosts).toBe(2000);
    expect(list).toHaveBeenCalledWith({ userId: owner, scheduledOnly: false, limit: legacyPostListMaxPosts });
    expect(response.body.posts.map((post: { caption: string }) => post.caption)).toEqual([
      'Post at 2026-10-03T00:00:00.000Z', 'Post at 2026-10-02T00:00:00.000Z', 'Post at 2026-10-01T00:00:00.000Z'
    ]);
    expect(response.body).not.toHaveProperty('nextCursor');
  });

  it('caps the scheduled list and still answers earliest scheduled time first', async () => {
    vi.useFakeTimers({ toFake: ['Date'] });
    const { app, store, list } = createFixture();
    // Created in one order, scheduled in another.
    await seed(store, '2026-10-01T00:00:00.000Z', '2026-10-20T09:00:00.000Z');
    await seed(store, '2026-10-02T00:00:00.000Z', '2026-10-10T09:00:00.000Z');
    await seed(store, '2026-10-03T00:00:00.000Z');
    await seed(store, '2026-10-04T00:00:00.000Z', '2026-10-15T09:00:00.000Z');

    const response = await request(app).get('/posts?scheduled=true').expect(200);

    expect(list).toHaveBeenCalledWith({ userId: owner, scheduledOnly: true, limit: legacyPostListMaxPosts });
    expect(response.body.posts.map((post: { scheduledAt: string }) => post.scheduledAt)).toEqual([
      '2026-10-10T09:00:00.000Z', '2026-10-15T09:00:00.000Z', '2026-10-20T09:00:00.000Z'
    ]);
  });

  it('drops only the oldest-created posts beyond the cap', async () => {
    vi.useFakeTimers({ toFake: ['Date'] });
    const { app, store } = createFixture();
    const start = Date.parse('2026-01-01T00:00:00.000Z');
    for (let index = 0; index <= legacyPostListMaxPosts; index += 1) {
      await seed(store, new Date(start + index * 60_000).toISOString(),
        new Date(start + 90 * 86_400_000 + index * 60_000).toISOString());
    }

    const response = await request(app).get('/posts?scheduled=true').expect(200);

    const scheduledTimes = response.body.posts.map((post: { scheduledAt: string }) => post.scheduledAt);
    expect(scheduledTimes).toHaveLength(legacyPostListMaxPosts);
    // The first-created post (scheduled earliest) is the one left out.
    expect(scheduledTimes[0]).toBe(new Date(start + 90 * 86_400_000 + 60_000).toISOString());
    expect(scheduledTimes.at(-1)).toBe(new Date(start + 90 * 86_400_000 + legacyPostListMaxPosts * 60_000).toISOString());
  });
});
