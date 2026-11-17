import express from 'express';
import request from 'supertest';
import { afterEach, describe, expect, it, vi } from 'vitest';

import { createApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import { createInMemoryPublishQueue } from '../queue/publishQueue.js';
import { createSubscriptionStore } from '../subscriptions/subscriptionStore.js';
import { createUserStore } from '../users/userStore.js';
import {
  createPostMediaRetentionSweeper,
  postMediaRetentionDays,
  type PostMediaRetentionStore
} from './postMediaRetention.js';
import { registerPostRoutes } from './postRoutes.js';
import { createPostStore, type PostStatus } from './postStore.js';

const dayMs = 24 * 60 * 60 * 1000;
const daysFromNow = (days: number) => () => new Date(Date.now() + days * dayMs);
const key = (userId: string, upload: string, file = 'clip.mp4') => `uploads/${userId}/${upload}/${file}`;

type Store = ReturnType<typeof createPostStore>;

const createPost = async (
  store: Store,
  { userId = 'seller', video = 'clip-1', cover, status = 'PUBLISHED' }:
    { userId?: string; video?: string; cover?: string; status?: PostStatus | 'QUEUED' } = {}
) => {
  const post = await store.create({
    userId, caption: 'Clip', videoS3Key: key(userId, video),
    ...(cover ? { coverImageS3Key: key(userId, cover, 'cover.jpg') } : {}),
    platforms: ['TIKTOK']
  });
  if (status !== 'QUEUED') await store.updateStatus({ postId: post.id, status });
  return post;
};

const sweeperFor = (store: Store, now: () => Date, deleteObject = vi.fn(async (_key: string) => undefined)) => ({
  deleteObject,
  sweeper: createPostMediaRetentionSweeper({ store: store as PostMediaRetentionStore, deleteObject, now })
});

const mediaDeletedAt = async (store: Store, postId: string, userId = 'seller') =>
  (await store.findOwned({ postId, userId }))?.mediaDeletedAt;

afterEach(() => {
  vi.restoreAllMocks();
});

describe('post media retention', () => {
  it('keeps the owner decision of seven days', () => {
    expect(postMediaRetentionDays).toBe(7);
  });

  it('deletes the video and cover of a post finished more than seven days ago and marks the post', async () => {
    const store = createPostStore();
    const post = await createPost(store, { cover: 'cover-1' });
    const { sweeper, deleteObject } = sweeperFor(store, daysFromNow(8));

    await sweeper.runOnce();

    expect(deleteObject.mock.calls.map(([deleted]) => deleted).sort())
      .toEqual([key('seller', 'clip-1'), key('seller', 'cover-1', 'cover.jpg')].sort());
    expect(await mediaDeletedAt(store, post.id)).toEqual(expect.any(String));
  });

  it('treats failed and partly published posts as finished too', async () => {
    const store = createPostStore();
    const failed = await createPost(store, { video: 'failed', status: 'FAILED' });
    const partial = await createPost(store, { video: 'partial', status: 'PARTIAL_PUBLISHED' });
    const { sweeper, deleteObject } = sweeperFor(store, daysFromNow(8));

    await sweeper.runOnce();

    expect(deleteObject).toHaveBeenCalledTimes(2);
    expect(await mediaDeletedAt(store, failed.id)).toBeDefined();
    expect(await mediaDeletedAt(store, partial.id)).toBeDefined();
  });

  it('keeps media of posts finished less than seven days ago and of posts still waiting or sending', async () => {
    const store = createPostStore();
    const recent = await createPost(store, { video: 'recent' });
    const { sweeper: early, deleteObject: earlyDelete } = sweeperFor(store, daysFromNow(6));

    await early.runOnce();

    expect(earlyDelete).not.toHaveBeenCalled();
    expect(await mediaDeletedAt(store, recent.id)).toBeUndefined();

    const waiting = await createPost(store, { video: 'waiting', status: 'QUEUED' });
    const sending = await createPost(store, { video: 'sending', status: 'PUBLISHING' });
    const { sweeper: late, deleteObject: lateDelete } = sweeperFor(store, daysFromNow(40));

    await late.runOnce();

    expect(lateDelete.mock.calls.map(([deleted]) => deleted)).toEqual([key('seller', 'recent')]);
    expect(await mediaDeletedAt(store, waiting.id)).toBeUndefined();
    expect(await mediaDeletedAt(store, sending.id)).toBeUndefined();
  });

  it('keeps a file another post still needs, then deletes it once after every post using it has finished', async () => {
    const store = createPostStore();
    // One upload, one post per channel: TikTok already sent, YouTube still scheduled.
    const sent = await createPost(store, { video: 'shared' });
    const scheduled = await createPost(store, { video: 'shared', status: 'QUEUED' });
    const { sweeper, deleteObject } = sweeperFor(store, daysFromNow(8));

    await sweeper.runOnce();

    expect(deleteObject).not.toHaveBeenCalled();
    expect(await mediaDeletedAt(store, sent.id)).toBeUndefined();

    // A sharer finished only recently also keeps the file: covered on real
    // PostgreSQL (postMediaRetention.database.test.ts), where finish times can
    // be set; this store stamps them with the real clock.
    await store.updateStatus({ postId: scheduled.id, status: 'PUBLISHED' });
    const { sweeper: later } = sweeperFor(store, daysFromNow(8), deleteObject);
    await later.runOnce();

    expect(deleteObject).toHaveBeenCalledExactlyOnceWith(key('seller', 'shared'));
    expect(await mediaDeletedAt(store, sent.id)).toBeDefined();
    expect(await mediaDeletedAt(store, scheduled.id)).toBeDefined();
  });

  it('never looks at another owner when deciding whether a file is still needed', async () => {
    const store = createPostStore();
    const mine = await createPost(store, { userId: 'seller-a', video: 'same-name' });
    await createPost(store, { userId: 'seller-b', video: 'same-name', status: 'QUEUED' });
    const { sweeper, deleteObject } = sweeperFor(store, daysFromNow(8));

    await sweeper.runOnce();

    expect(deleteObject).toHaveBeenCalledExactlyOnceWith(key('seller-a', 'same-name'));
    expect(await mediaDeletedAt(store, mine.id, 'seller-a')).toBeDefined();
  });

  it('keeps a post marked when only part of its files was deleted, and finishes the deletion on a later run', async () => {
    const store = createPostStore();
    const post = await createPost(store, { cover: 'cover-1' });
    let clock = Date.now() + 8 * dayMs;
    // The video goes, the cover fails.
    const deleteObject = vi.fn(async (_key: string) => undefined)
      .mockResolvedValueOnce(undefined)
      .mockRejectedValueOnce(new Error('storage unavailable'));
    const errors = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const logs = vi.spyOn(console, 'log').mockImplementation(() => undefined);
    const sweeper = createPostMediaRetentionSweeper({
      store: store as PostMediaRetentionStore, deleteObject, now: () => new Date(clock)
    });

    await sweeper.runOnce();

    // Never unmarked: the clip is gone, so no new post or preview may use it.
    expect(await mediaDeletedAt(store, post.id)).toEqual(expect.any(String));
    await expect(store.hasDeletedMedia!({ userId: 'seller', storageKeys: [key('seller', 'clip-1')] })).resolves.toBe(true);
    await expect(store.listUnpurgedMedia!({ claimedBefore: new Date(clock + 1).toISOString(), limit: 10 }))
      .resolves.toEqual([expect.objectContaining({ postId: post.id })]);
    expect(errors).toHaveBeenCalledWith('Post media expiry incomplete', { code: 'POST_MEDIA_EXPIRY_INCOMPLETE', count: 1 });
    expect(logs).not.toHaveBeenCalled();

    clock += 30 * 60_000;
    await sweeper.runOnce();

    expect(deleteObject.mock.calls.map(([deleted]) => deleted)).toEqual([
      key('seller', 'clip-1'), key('seller', 'cover-1', 'cover.jpg'),
      key('seller', 'clip-1'), key('seller', 'cover-1', 'cover.jpg')
    ]);
    expect(logs).toHaveBeenCalledExactlyOnceWith('Post media expired', { posts: 0, retried: 1 });
    await expect(store.listUnpurgedMedia!({ claimedBefore: new Date(clock + 1).toISOString(), limit: 10 })).resolves.toEqual([]);
    expect(await mediaDeletedAt(store, post.id)).toEqual(expect.any(String));

    // Nothing is owed any more.
    clock += 30 * 60_000;
    await sweeper.runOnce();
    expect(deleteObject).toHaveBeenCalledTimes(4);
  });

  it('marks no more posts in a run after a deletion fails, and owes the failed one to the next run', async () => {
    const store = createPostStore();
    const first = await createPost(store, { video: 'first' });
    const second = await createPost(store, { video: 'second' });
    const deleteObject = vi.fn(async (_key: string) => { throw new Error('storage unavailable'); });
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const { sweeper } = sweeperFor(store, daysFromNow(8), deleteObject);

    await sweeper.runOnce();

    expect(deleteObject).toHaveBeenCalledOnce();
    const marked = [await mediaDeletedAt(store, first.id), await mediaDeletedAt(store, second.id)]
      .filter((value) => value !== undefined);
    expect(marked).toHaveLength(1);
  });

  it('retries owed deletions page by page and keeps going past one that fails', async () => {
    const owed = (index: number) => ({
      postId: `owed-${index}`, userId: 'seller', storageKeys: [key('seller', `o${index}`)],
      deletedAt: new Date(Date.UTC(2026, 10, 1, 0, 0, index)).toISOString()
    });
    const pages = [[owed(0), owed(1)], [owed(2)]];
    const listUnpurgedMedia = vi.fn(async (_input: Parameters<PostMediaRetentionStore['listUnpurgedMedia']>[0]) =>
      pages.shift() ?? []);
    const markMediaPurged = vi.fn(async (_input: { postId: string }) => undefined);
    const store: PostMediaRetentionStore = {
      listExpiredMedia: vi.fn(async () => []),
      claimExpiredMedia: vi.fn(async () => false),
      listUnpurgedMedia,
      markMediaPurged
    };
    const deleteObject = vi.fn(async (storageKey: string) => {
      if (storageKey === key('seller', 'o1')) throw new Error('storage unavailable');
    });
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    vi.spyOn(console, 'log').mockImplementation(() => undefined);

    await createPostMediaRetentionSweeper({ store, deleteObject, now: daysFromNow(8), batchSize: 2 }).runOnce();

    expect(listUnpurgedMedia).toHaveBeenCalledTimes(2);
    expect(listUnpurgedMedia.mock.calls[1]![0]).toMatchObject({
      limit: 2, after: { postId: 'owed-1', deletedAt: owed(1).deletedAt }
    });
    expect(markMediaPurged.mock.calls.map(([input]) => input)).toEqual([{ postId: 'owed-0' }, { postId: 'owed-2' }]);
  });

  it('refuses a new post when the file is given up between the route check and the insert', async () => {
    const store = createPostStore();
    const old = await createPost(store, { video: 'shared' });
    await createPostMediaRetentionSweeper({
      store: store as PostMediaRetentionStore, deleteObject: vi.fn(async () => undefined), now: daysFromNow(8)
    }).runOnce();
    expect(await mediaDeletedAt(store, old.id)).toBeDefined();

    // The store decides under the owner lock, whatever an earlier read said.
    await expect(store.createWithinMonthlyLimit({
      userId: 'seller', caption: 'Clip', videoS3Key: key('seller', 'shared'), platforms: ['YOUTUBE_SHORTS'],
      monthlyPostUnitLimit: 100, now: new Date().toISOString()
    })).resolves.toEqual({ ok: false, reason: 'UPLOAD_MEDIA_EXPIRED' });
  });

  it('logs counts only, never owners, posts or file names', async () => {
    const store = createPostStore();
    await createPost(store);
    const logs = vi.spyOn(console, 'log').mockImplementation(() => undefined);
    const { sweeper } = sweeperFor(store, daysFromNow(8));

    await sweeper.runOnce();

    expect(logs).toHaveBeenCalledExactlyOnceWith('Post media expired', { posts: 1, retried: 0 });
  });

  it('reads in bounded batches and stops a run when a batch frees nothing', async () => {
    const candidate = (index: number) => ({ postId: `p${index}`, userId: 'seller', storageKeys: [key('seller', `c${index}`)] });
    const listExpiredMedia = vi.fn(async ({ limit }: { limit: number }) =>
      Array.from({ length: limit }, (_value, index) => candidate(index)));
    const store: PostMediaRetentionStore = {
      listExpiredMedia,
      claimExpiredMedia: vi.fn(async () => false),
      listUnpurgedMedia: vi.fn(async () => []),
      markMediaPurged: vi.fn(async () => undefined)
    };
    const deleteObject = vi.fn(async () => undefined);

    await createPostMediaRetentionSweeper({ store, deleteObject, now: daysFromNow(8), batchSize: 3 }).runOnce();

    expect(listExpiredMedia).toHaveBeenCalledOnce();
    expect(deleteObject).not.toHaveBeenCalled();

    store.claimExpiredMedia = vi.fn(async () => true);
    await createPostMediaRetentionSweeper({ store, deleteObject, now: daysFromNow(8), batchSize: 3, maxBatchesPerRun: 4 }).runOnce();

    expect(listExpiredMedia).toHaveBeenCalledTimes(1 + 4);
  });

  it('starts after a delay, repeats on its interval and stops cleanly', async () => {
    vi.useFakeTimers();
    try {
      const store: PostMediaRetentionStore = {
        listExpiredMedia: vi.fn(async () => []),
        claimExpiredMedia: vi.fn(async () => false),
        listUnpurgedMedia: vi.fn(async () => []),
        markMediaPurged: vi.fn(async () => undefined)
      };
      const sweeper = createPostMediaRetentionSweeper({
        store, deleteObject: vi.fn(async () => undefined), firstRunDelayMs: 1_000, intervalMs: 10_000
      });

      sweeper.start();
      await vi.advanceTimersByTimeAsync(999);
      expect(store.listExpiredMedia).not.toHaveBeenCalled();
      await vi.advanceTimersByTimeAsync(1);
      expect(store.listExpiredMedia).toHaveBeenCalledTimes(1);
      await vi.advanceTimersByTimeAsync(10_000);
      expect(store.listExpiredMedia).toHaveBeenCalledTimes(2);
      await sweeper.drain();
      await vi.advanceTimersByTimeAsync(60_000);
      expect(store.listExpiredMedia).toHaveBeenCalledTimes(2);
    } finally {
      vi.useRealTimers();
    }
  });

  it('is wired into the app and only created, never started, by createApp', () => {
    const app = createApp({ config: readServerConfig({}) });

    expect(app.locals.postMediaSweeper).toEqual(expect.objectContaining({
      start: expect.any(Function), stop: expect.any(Function), drain: expect.any(Function), runOnce: expect.any(Function)
    }));
  });
});

describe('posts whose media was deleted', () => {
  const userId = 'seller-media-expired';
  const tiktok = { TIKTOK: { publishMode: 'INBOX_DRAFT' } };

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
      { createMediaDownloadUrl: async (storageKey) => `https://media.example.test/${storageKey}` }
    );
    app.use(router);
    return app;
  };

  const expireMedia = async (store: Store) => {
    await createPostMediaRetentionSweeper({
      store: store as PostMediaRetentionStore, deleteObject: vi.fn(async () => undefined), now: daysFromNow(8)
    }).runOnce();
  };

  it('stops offering preview links for the deleted files and says when they were deleted', async () => {
    const store = createPostStore();
    const app = appWith(store);
    const first = await request(app).post('/posts').send({
      clientRequestId: 'expired-preview', caption: 'Clip', videoS3Key: key(userId, 'clip'),
      coverImageS3Key: key(userId, 'cover', 'cover.jpg'), platforms: ['TIKTOK'], platformSettings: tiktok
    }).expect(201);
    const postId = first.body.post.id as string;
    await store.updateStatus({ postId, status: 'PUBLISHED' });

    const before = await request(app).get('/posts?includeMedia=true&limit=5').expect(200);
    expect(before.body.posts[0]).toMatchObject({ coverImageUrl: expect.any(String) });
    expect(before.body.posts[0].mediaDeletedAt).toBeUndefined();

    await expireMedia(store);

    const list = await request(app).get('/posts?includeMedia=true&limit=5').expect(200);
    expect(list.body.posts[0]).toMatchObject({ id: postId, mediaDeletedAt: expect.any(String) });
    expect(list.body.posts[0].coverImageUrl).toBeUndefined();
    expect(list.body.posts[0].videoUrl).toBeUndefined();
    const single = await request(app).get(`/posts/${postId}?includeMedia=true`).expect(200);
    expect(single.body.post.mediaDeletedAt).toEqual(expect.any(String));
    expect(single.body.post.coverImageUrl).toBeUndefined();
    expect(single.body.post.videoUrl).toBeUndefined();
  });

  it('refuses a new post that points at a deleted file but still answers a replay of the original request', async () => {
    const store = createPostStore();
    const app = appWith(store);
    const original = {
      clientRequestId: 'shared-upload:TIKTOK', caption: 'Clip', videoS3Key: key(userId, 'clip'),
      platforms: ['TIKTOK'], platformSettings: tiktok
    };
    const first = await request(app).post('/posts').send(original).expect(201);
    await store.updateStatus({ postId: first.body.post.id, status: 'PUBLISHED' });
    await expireMedia(store);

    const refused = await request(app).post('/posts').send({ ...original, clientRequestId: 'shared-upload:YOUTUBE_SHORTS' }).expect(409);
    expect(refused.body).toMatchObject({ status: 'error', code: 'UPLOAD_MEDIA_EXPIRED' });
    const replay = await request(app).post('/posts').send(original).expect(200);
    expect(replay.body).toMatchObject({ idempotentReplay: true, post: { id: first.body.post.id } });

    const fresh = await request(app).post('/posts').send({ ...original, clientRequestId: 'new-upload', videoS3Key: key(userId, 'new-clip') }).expect(201);
    expect(fresh.body.post.mediaDeletedAt).toBeUndefined();
  });

  it('answers 409 from the locked insert when the file was given up after the early check', async () => {
    const store = createPostStore();
    const original = {
      clientRequestId: 'late-mark:TIKTOK', caption: 'Clip', videoS3Key: key(userId, 'clip'),
      platforms: ['TIKTOK'], platformSettings: tiktok
    };
    const first = await request(appWith(store)).post('/posts').send(original).expect(201);
    await store.updateStatus({ postId: first.body.post.id, status: 'PUBLISHED' });
    await expireMedia(store);
    // The early read ran before the retention mark.
    const app = appWith({ ...store, hasDeletedMedia: async () => false });

    const refused = await request(app).post('/posts')
      .send({ ...original, clientRequestId: 'late-mark:YOUTUBE_SHORTS' }).expect(409);

    expect(refused.body).toMatchObject({ status: 'error', code: 'UPLOAD_MEDIA_EXPIRED' });
    expect((await store.listPage({ userId, limit: 10 })).posts).toHaveLength(1);
  });
});
