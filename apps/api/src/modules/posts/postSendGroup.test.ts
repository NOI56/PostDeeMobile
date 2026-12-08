import express from 'express';
import request from 'supertest';
import { describe, expect, it } from 'vitest';

import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import { createInMemoryPublishQueue } from '../queue/publishQueue.js';
import { createSubscriptionStore } from '../subscriptions/subscriptionStore.js';
import { createUserStore } from '../users/userStore.js';
import { registerPostRoutes } from './postRoutes.js';
import { createPostStore } from './postStore.js';

// The app sends one post per channel for a clip trimmed for some channels or
// for channels with their own times. `sendGroupId` ties those posts together
// so post lists can show them as one row; it never changes what is posted.

const userId = 'seller-send-group';
const video = `uploads/${userId}/clip/clip.mp4`;
const tiktok = { TIKTOK: { publishMode: 'INBOX_DRAFT' } };
const youtube = {
  YOUTUBE_SHORTS: { title: 'Clip', visibility: 'public', madeForKids: false, containsSyntheticMedia: false }
};

type Store = ReturnType<typeof createPostStore>;

const appWith = (store: Store) => {
  const app = express();
  const router = express.Router();
  app.use(express.json());
  registerPostRoutes(
    router, store, createInMemoryPublishQueue(),
    (_request, response, next) => {
      response.locals.authUser = { id: userId, provider: 'mock', phoneVerified: true };
      next();
    },
    createUserStore(), createSubscriptionStore(), createInMemoryPlatformPublishStore(),
    {}
  );
  app.use(router);
  return app;
};

const tiktokPost = (overrides: Record<string, unknown> = {}) => ({
  clientRequestId: 'send-1:TIKTOK', sendGroupId: 'send-1', caption: 'Clip', videoS3Key: video,
  platforms: ['TIKTOK'], platformSettings: tiktok, ...overrides
});

const youtubePost = (overrides: Record<string, unknown> = {}) => ({
  clientRequestId: 'send-1:YOUTUBE_SHORTS', sendGroupId: 'send-1', caption: 'Clip', videoS3Key: video,
  platforms: ['YOUTUBE_SHORTS'], platformSettings: youtube, ...overrides
});

describe('post send groups', () => {
  it('keeps the send group on every per-channel post and returns it on every read', async () => {
    const store = createPostStore();
    const app = appWith(store);

    const first = await request(app).post('/posts').send(tiktokPost()).expect(201);
    const second = await request(app).post('/posts').send(youtubePost()).expect(201);

    expect(first.body.post).toMatchObject({ sendGroupId: 'send-1', platforms: ['TIKTOK'] });
    expect(second.body.post).toMatchObject({ sendGroupId: 'send-1', platforms: ['YOUTUBE_SHORTS'] });
    expect(first.body.publishJob).not.toHaveProperty('sendGroupId');

    const list = await request(app).get('/posts?includeMedia=true&limit=5').expect(200);
    expect(list.body.posts).toHaveLength(2);
    for (const post of list.body.posts) {
      expect(post).toMatchObject({ sendGroupId: 'send-1' });
    }
    const single = await request(app).get(`/posts/${first.body.post.id as string}`).expect(200);
    expect(single.body.post).toMatchObject({ sendGroupId: 'send-1' });
  });

  it('leaves the field out for posts sent without a group, as older apps send them', async () => {
    const store = createPostStore();
    const app = appWith(store);

    const created = await request(app).post('/posts')
      .send(tiktokPost({ clientRequestId: 'combined-send', sendGroupId: undefined })).expect(201);
    expect(created.body.post).not.toHaveProperty('sendGroupId');

    const nullGroup = await request(app).post('/posts')
      .send(youtubePost({ clientRequestId: 'combined-send-2', sendGroupId: null })).expect(201);
    expect(nullGroup.body.post).not.toHaveProperty('sendGroupId');

    const list = await request(app).get('/posts?limit=5').expect(200);
    for (const post of list.body.posts) {
      expect(post).not.toHaveProperty('sendGroupId');
    }
  });

  it.each([
    ['an empty id', ''],
    ['a number', 42],
    ['spaces', 'send 1'],
    ['an id longer than 128 characters', 'a'.repeat(129)]
  ])('refuses %s with INVALID_SEND_GROUP_ID and creates nothing', async (_name, sendGroupId) => {
    const store = createPostStore();
    const app = appWith(store);

    const refused = await request(app).post('/posts').send(tiktokPost({ sendGroupId })).expect(400);

    expect(refused.body).toMatchObject({ status: 'error', code: 'INVALID_SEND_GROUP_ID' });
    expect((await store.listPage({ userId, limit: 10 })).posts).toEqual([]);
  });

  it('treats the group as display-only: a retry with another or no group replays the accepted post', async () => {
    const store = createPostStore();
    const app = appWith(store);
    const first = await request(app).post('/posts').send(tiktokPost()).expect(201);

    for (const retry of [tiktokPost({ sendGroupId: undefined }), tiktokPost({ sendGroupId: 'send-2' })]) {
      const replay = await request(app).post('/posts').send(retry).expect(200);
      expect(replay.body).toMatchObject({
        idempotentReplay: true, post: { id: first.body.post.id, sendGroupId: 'send-1' }
      });
    }
    expect((await store.listPage({ userId, limit: 10 })).posts).toHaveLength(1);
  });
});
