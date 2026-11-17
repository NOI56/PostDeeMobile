import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import { createInMemoryPublishQueue } from '../queue/publishQueue.js';
import { createR2VideoStorage, type S3VideoStorageClient } from '../storage/videoStorage.js';
import { createSubscriptionStore } from '../subscriptions/subscriptionStore.js';
import { ManagedUploadServiceError } from '../uploads/managedUploadService.js';
import { readUploadMetadata } from '../uploads/uploadService.js';
import { createUserStore } from '../users/userStore.js';
import {
  createPostMediaRetentionSweeper,
  type PostMediaRetentionStore
} from './postMediaRetention.js';
import { postThumbnailUploadPolicy, registerPostRoutes } from './postRoutes.js';
import { createPostStore } from './postStore.js';

const dayMs = 24 * 60 * 60 * 1000;
const daysFromNow = (days: number) => () => new Date(Date.now() + days * dayMs);
const userId = 'seller-thumbnail';
const key = (owner: string, upload: string, file = 'clip.mp4') => `uploads/${owner}/${upload}/${file}`;
const video = key(userId, 'clip');
const cover = key(userId, 'cover', 'cover.jpg');
const thumbnail = key(userId, 'thumb', 'postdee-thumbnail.jpg');
const tiktok = { TIKTOK: { publishMode: 'INBOX_DRAFT' } };
const youtube = {
  YOUTUBE_SHORTS: { title: 'Clip', visibility: 'public', madeForKids: false, containsSyntheticMedia: false }
};

type Store = ReturnType<typeof createPostStore>;

const appWith = (
  store: Store,
  options: NonNullable<Parameters<typeof registerPostRoutes>[7]> = {}
) => {
  const app = express();
  const router = express.Router();
  const sign = vi.fn(async (storageKey: string): Promise<string | undefined> =>
    `https://media.example.test/${storageKey}?signature=private`);
  app.use(express.json());
  registerPostRoutes(
    router, store, createInMemoryPublishQueue(),
    (_request, response, next) => {
      response.locals.authUser = { id: userId, provider: 'mock', phoneVerified: true };
      next();
    },
    createUserStore(), createSubscriptionStore(), createInMemoryPlatformPublishStore(),
    { createMediaDownloadUrl: sign, ...options }
  );
  app.use(router);
  return { app, sign };
};

const newPost = (overrides: Record<string, unknown> = {}) => ({
  clientRequestId: 'thumbnail-post', caption: 'Clip', videoS3Key: video,
  coverImageS3Key: cover, thumbnailS3Key: thumbnail,
  platforms: ['TIKTOK'], platformSettings: tiktok, ...overrides
});

const expireMedia = async (store: Store, deleteObject = vi.fn(async (_key: string) => undefined)) => {
  await createPostMediaRetentionSweeper({
    store: store as PostMediaRetentionStore, deleteObject, now: daysFromNow(8)
  }).runOnce();
  return deleteObject;
};

describe('post thumbnails', () => {
  it('stores the thumbnail with the post and signs it only when media is requested', async () => {
    const store = createPostStore();
    const assertThumbnailUploadReady = vi.fn(async () => undefined);
    const { app, sign } = appWith(store, { assertThumbnailUploadReady });

    const created = await request(app).post('/posts').send(newPost()).expect(201);

    expect(created.body.post).toMatchObject({ thumbnailS3Key: thumbnail, coverImageS3Key: cover });
    expect(created.body.publishJob).not.toHaveProperty('thumbnailS3Key');
    expect(assertThumbnailUploadReady).toHaveBeenCalledWith(userId, thumbnail);
    const postId = created.body.post.id as string;

    const plain = await request(app).get('/posts').expect(200);
    expect(plain.body.posts[0]).not.toHaveProperty('thumbnailUrl');
    const plainSingle = await request(app).get(`/posts/${postId}`).expect(200);
    expect(plainSingle.body.post).not.toHaveProperty('thumbnailUrl');
    expect(sign).not.toHaveBeenCalled();

    const list = await request(app).get('/posts?includeMedia=true&limit=5').expect(200);
    expect(list.body.posts[0].thumbnailUrl).toBe(`https://media.example.test/${thumbnail}?signature=private`);
    expect(list.body.posts[0].coverImageUrl).toEqual(expect.any(String));
    const single = await request(app).get(`/posts/${postId}?includeMedia=true`).expect(200);
    expect(single.body.post.thumbnailUrl).toBe(`https://media.example.test/${thumbnail}?signature=private`);
  });

  it('keeps the thumbnail and its link after media retention deletes the video and cover', async () => {
    const store = createPostStore();
    const { app } = appWith(store);
    const created = await request(app).post('/posts').send(newPost()).expect(201);
    const postId = created.body.post.id as string;
    await store.updateStatus({ postId, status: 'PUBLISHED' });

    const deleteObject = await expireMedia(store);

    expect(deleteObject.mock.calls.map(([deleted]) => deleted).sort()).toEqual([video, cover].sort());
    expect(deleteObject).not.toHaveBeenCalledWith(thumbnail);
    const list = await request(app).get('/posts?includeMedia=true&limit=5').expect(200);
    expect(list.body.posts[0]).toMatchObject({
      id: postId, mediaDeletedAt: expect.any(String), thumbnailS3Key: thumbnail,
      thumbnailUrl: `https://media.example.test/${thumbnail}?signature=private`
    });
    expect(list.body.posts[0].coverImageUrl).toBeUndefined();
    expect(list.body.posts[0].videoUrl).toBeUndefined();
    const single = await request(app).get(`/posts/${postId}?includeMedia=true`).expect(200);
    expect(single.body.post).toMatchObject({
      mediaDeletedAt: expect.any(String),
      thumbnailUrl: `https://media.example.test/${thumbnail}?signature=private`
    });
    expect(single.body.post.coverImageUrl).toBeUndefined();
    expect(single.body.post.videoUrl).toBeUndefined();
  });

  it('shares one thumbnail between the per-channel posts of one upload and never deletes it', async () => {
    const store = createPostStore();
    const { app } = appWith(store);
    const tiktokPost = await request(app).post('/posts')
      .send(newPost({ clientRequestId: 'shared-upload:TIKTOK' })).expect(201);
    const youtubePost = await request(app).post('/posts').send(newPost({
      clientRequestId: 'shared-upload:YOUTUBE_SHORTS', platforms: ['YOUTUBE_SHORTS'], platformSettings: youtube
    })).expect(201);
    for (const post of [tiktokPost, youtubePost]) {
      await store.updateStatus({ postId: post.body.post.id, status: 'PUBLISHED' });
    }

    const deleteObject = await expireMedia(store);

    expect(deleteObject).not.toHaveBeenCalledWith(thumbnail);
    const list = await request(app).get('/posts?includeMedia=true&limit=5').expect(200);
    expect(list.body.posts).toHaveLength(2);
    for (const post of list.body.posts) {
      expect(post).toMatchObject({ mediaDeletedAt: expect.any(String), thumbnailUrl: expect.stringContaining(thumbnail) });
    }
  });

  it('keeps working for older clients that send no thumbnail', async () => {
    const store = createPostStore();
    const { app, sign } = appWith(store);
    const created = await request(app).post('/posts')
      .send(newPost({ thumbnailS3Key: undefined })).expect(201);

    expect(created.body.post).not.toHaveProperty('thumbnailS3Key');
    const list = await request(app).get('/posts?includeMedia=true&limit=5').expect(200);
    expect(list.body.posts[0]).not.toHaveProperty('thumbnailUrl');
    expect(sign.mock.calls.map(([signed]) => signed)).toEqual([cover]);
  });

  it.each([
    ['an empty key', { thumbnailS3Key: '' }, 400],
    ['a non-string key', { thumbnailS3Key: 42 }, 400],
    ['another owner\'s key', { thumbnailS3Key: key('someone-else', 'thumb', 'postdee-thumbnail.jpg') }, 403],
    ['the video key', { thumbnailS3Key: video }, 400],
    ['the cover key', { thumbnailS3Key: cover }, 400]
  ])('refuses %s with POST_THUMBNAIL_INVALID and creates nothing', async (_name, fields, status) => {
    const store = createPostStore();
    const { app } = appWith(store);

    const refused = await request(app).post('/posts').send(newPost(fields)).expect(status);

    expect(refused.body).toMatchObject({ status: 'error', code: 'POST_THUMBNAIL_INVALID' });
    expect((await store.listPage({ userId, limit: 10 })).posts).toEqual([]);
  });

  it('refuses a thumbnail upload that is not a finished small JPEG with POST_THUMBNAIL_INVALID', async () => {
    const store = createPostStore();
    const assertThumbnailUploadReady = vi.fn(async () => {
      throw new ManagedUploadServiceError(409, 'UPLOAD_CONTENT_TYPE_MISMATCH', 'Wrong file type.');
    });
    const { app } = appWith(store, { assertThumbnailUploadReady });

    const refused = await request(app).post('/posts').send(newPost()).expect(409);

    expect(refused.body).toMatchObject({ status: 'error', code: 'POST_THUMBNAIL_INVALID' });
    expect((await store.listPage({ userId, limit: 10 })).posts).toEqual([]);
    // The same post without the thumbnail goes through.
    await request(app).post('/posts').send(newPost({ thumbnailS3Key: undefined })).expect(201);
  });

  it('treats the thumbnail as display-only: a retry with another or no thumbnail replays the accepted post', async () => {
    const store = createPostStore();
    const { app } = appWith(store);
    const first = await request(app).post('/posts').send(newPost()).expect(201);

    for (const retry of [
      newPost({ thumbnailS3Key: undefined }),
      newPost({ thumbnailS3Key: key(userId, 'thumb-2', 'postdee-thumbnail.jpg') }),
      newPost({ thumbnailS3Key: '' })
    ]) {
      const replay = await request(app).post('/posts').send(retry).expect(200);
      expect(replay.body).toMatchObject({
        idempotentReplay: true, post: { id: first.body.post.id, thumbnailS3Key: thumbnail }
      });
    }
    expect((await store.listPage({ userId, limit: 10 })).posts).toHaveLength(1);
  });

  it('caps thumbnail uploads at 256 KiB of JPEG', () => {
    expect(postThumbnailUploadPolicy).toEqual({ acceptedContentTypes: ['image/jpeg'], maxSizeBytes: 256 * 1024 });
  });
});

describe('post thumbnail uploads', () => {
  const thumbnailUpload = (overrides: Record<string, unknown> = {}) => ({
    purpose: 'post-thumbnail', fileName: 'postdee-thumbnail.jpg', contentType: 'image/jpeg', sizeBytes: 30_000,
    ...overrides
  });

  it('accepts a small JPEG with or without whole-number dimensions', () => {
    expect(readUploadMetadata(thumbnailUpload(), { maxSizeBytes: 500 * 1024 * 1024 })).toMatchObject({
      ok: true, metadata: { fileName: 'postdee-thumbnail.jpg', contentType: 'image/jpeg', sizeBytes: 30_000 }
    });
    expect(readUploadMetadata(thumbnailUpload({ fileName: 'still.JPEG', width: 288, height: 512 }), {
      maxSizeBytes: 500 * 1024 * 1024
    })).toMatchObject({ ok: true, metadata: { width: 288, height: 512 } });
    expect(readUploadMetadata(thumbnailUpload({ sizeBytes: 256 * 1024 }), { maxSizeBytes: 500 * 1024 * 1024 }))
      .toMatchObject({ ok: true });
  });

  it.each([
    ['a PNG', { contentType: 'image/png', fileName: 'still.png' }],
    ['a video', { contentType: 'video/mp4', fileName: 'still.mp4' }],
    ['a JPEG named otherwise', { fileName: 'still.png' }],
    ['a file over 256 KiB', { sizeBytes: 256 * 1024 + 1 }],
    ['a fractional size', { sizeBytes: 1.5 }],
    ['a missing size', { sizeBytes: undefined }],
    ['one dimension only', { width: 288 }],
    ['fractional dimensions', { width: 288.5, height: 512 }]
  ])('refuses %s with UPLOAD_POST_THUMBNAIL_INVALID', (_name, overrides) => {
    expect(readUploadMetadata(thumbnailUpload(overrides), { maxSizeBytes: 500 * 1024 * 1024 }))
      .toMatchObject({ ok: false, code: 'UPLOAD_POST_THUMBNAIL_INVALID' });
  });

  it('also keeps the server-wide upload limit', () => {
    expect(readUploadMetadata(thumbnailUpload({ sizeBytes: 20_000 }), { maxSizeBytes: 10_000 }))
      .toMatchObject({ ok: false, code: 'UPLOAD_POST_THUMBNAIL_INVALID' });
  });
});

describe('post thumbnails in storage', () => {
  // A bucket in memory behind the real R2 storage adapter.
  const bucketWith = () => {
    const objects = new Set<string>();
    const client: S3VideoStorageClient = {
      createPresignedUploadUrl: async ({ key: objectKey }) => {
        objects.add(objectKey);
        return `https://bucket.example.test/${objectKey}?upload`;
      },
      createPresignedDownloadUrl: async ({ key: objectKey }) => `https://bucket.example.test/${objectKey}`,
      listObjectKeysByPrefix: async ({ prefix }) => [...objects].filter((objectKey) => objectKey.startsWith(prefix)),
      deleteObject: async ({ key: objectKey }) => {
        objects.delete(objectKey);
      }
    };
    return { objects, storage: createR2VideoStorage({ bucket: 'postdee-test', client, uploadExpiresSeconds: 900 }) };
  };

  it('outlives media retention and is removed by account deletion with the rest of the owner\'s files', async () => {
    const { objects, storage } = bucketWith();
    const upload = async (fileName: string, contentType: string) =>
      (await storage.createUpload({ fileName, contentType, sizeBytes: 1_000 }, userId)).videoS3Key;
    const videoKey = await upload('clip.mp4', 'video/mp4');
    const coverKey = await upload('postdee-cover.jpg', 'image/jpeg');
    const thumbnailKey = await upload('postdee-thumbnail.jpg', 'image/jpeg');
    const store = createPostStore();
    const post = await store.create({
      userId, caption: 'Clip', videoS3Key: videoKey, coverImageS3Key: coverKey, thumbnailS3Key: thumbnailKey,
      platforms: ['TIKTOK']
    });
    await store.updateStatus({ postId: post.id, status: 'PUBLISHED' });

    await createPostMediaRetentionSweeper({
      store: store as PostMediaRetentionStore, deleteObject: storage.deleteVideo, now: daysFromNow(8)
    }).runOnce();

    expect([...objects]).toEqual([thumbnailKey]);
    expect((await store.findOwned({ postId: post.id, userId }))?.thumbnailS3Key).toBe(thumbnailKey);

    await storage.deleteAllVideosForOwner(userId);

    expect([...objects]).toEqual([]);
  });
});
