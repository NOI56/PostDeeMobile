import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import { createInMemoryPublishQueue } from '../queue/publishQueue.js';
import { createSubscriptionStore } from '../subscriptions/subscriptionStore.js';
import { createUserStore } from '../users/userStore.js';
import { createPublishScheduler } from '../../workers/publishScheduler.js';
import type { PlatformPublishInput } from '../../workers/publishWorker.js';
import { createPostMediaRetentionSweeper, type PostMediaRetentionStore } from './postMediaRetention.js';
import { registerPostRoutes } from './postRoutes.js';
import { createPostStore, postStorageKeys, readPlatformVideoS3Key } from './postStore.js';

// A landscape clip can need its own copy for some platforms: a 9:16 padded
// copy for Facebook Page Reels and YouTube Shorts, or a smaller copy for
// Instagram. POST /posts takes those copies as `platformVideoS3Keys`; every
// other platform keeps getting `videoS3Key`.
describe('platform-specific video files', () => {
  const userId = 'seller-platform-videos';
  const now = () => new Date('2026-06-01T00:00:00.000Z');
  const dayMs = 24 * 60 * 60 * 1000;
  const key = (upload: string, file = 'clip.mp4', owner = userId) =>
    `uploads/${encodeURIComponent(owner)}/${upload}/${file}`;
  const videoS3Key = key('original');
  const portrait = key('portrait', 'portrait.mp4');
  const compact = key('compact', 'compact.mp4');
  const allPlatforms = ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'];
  const platformSettings = {
    TIKTOK: { publishMode: 'INBOX_DRAFT' },
    YOUTUBE_SHORTS: { title: 'Landscape', visibility: 'private', madeForKids: false, containsSyntheticMedia: false },
    INSTAGRAM_REELS: { shareToFeed: true },
    FACEBOOK_REELS: { publishMode: 'PUBLISH' }
  };
  const platformVideoS3Keys = {
    YOUTUBE_SHORTS: portrait, INSTAGRAM_REELS: compact, FACEBOOK_REELS: portrait
  };
  const body = {
    clientRequestId: 'landscape-post', caption: 'Landscape clip', videoS3Key,
    platforms: allPlatforms, platformSettings, platformVideoS3Keys
  };

  const createPlatformVideoApp = (options: Parameters<typeof registerPostRoutes>[7] = {}, clock = now) => {
    const app = express();
    const router = express.Router();
    const store = createPostStore();
    const queue = createInMemoryPublishQueue();
    const platformPublishStore = createInMemoryPlatformPublishStore();
    const subscriptionStore = createSubscriptionStore();
    vi.spyOn(subscriptionStore, 'getPlan').mockResolvedValue('PRO');
    app.use(express.json());
    registerPostRoutes(
      router, store, queue,
      (_request, response, next) => {
        response.locals.authUser = { id: userId, provider: 'mock', phoneVerified: true };
        next();
      },
      createUserStore(), subscriptionStore, platformPublishStore,
      { ...options, now: clock, allowSubscriptionPlanOverride: false }
    );
    app.use(router);
    app.use((_error: Error, _request: express.Request, response: express.Response, _next: express.NextFunction) => {
      response.status(500).json({ status: 'error', message: 'Request failed' });
    });
    return { app, store, queue, platformPublishStore };
  };

  it('stores and echoes the map and checks each distinct extra upload once', async () => {
    const assertUploadReady = vi.fn(async () => undefined);
    const { app, store } = createPlatformVideoApp({ assertUploadReady });

    const accepted = await request(app).post('/posts').send(body).expect(201);

    expect(accepted.body.post).toMatchObject({ videoS3Key, platformVideoS3Keys });
    expect(assertUploadReady.mock.calls).toEqual([
      [userId, videoS3Key], [userId, portrait], [userId, compact]
    ]);
    const [stored] = await store.list({ userId });
    expect(stored.platformVideoS3Keys).toEqual(platformVideoS3Keys);
    expect(postStorageKeys(stored).sort()).toEqual([videoS3Key, portrait, compact].sort());
  });

  it.each([
    ['an empty object', {}],
    ['null', null]
  ])('treats %s like a request without the map', async (_name, value) => {
    const { app, store } = createPlatformVideoApp();

    const accepted = await request(app).post('/posts').send({ ...body, platformVideoS3Keys: value }).expect(201);

    expect(accepted.body.post).not.toHaveProperty('platformVideoS3Keys');
    expect((await store.list({ userId }))[0]).not.toHaveProperty('platformVideoS3Keys');
    // The same request without the field replays the accepted post.
    const { platformVideoS3Keys: _omitted, ...withoutMap } = body;
    await request(app).post('/posts').send(withoutMap).expect(200);
  });

  it.each([
    ['a string', 'uploads/x.mp4'],
    ['an array', [portrait]],
    ['an unknown platform', { SHOPEE_VIDEO: portrait }],
    ['a platform that is not selected', { FACEBOOK_REELS: portrait }],
    ['an empty key', { FACEBOOK_REELS: '  ' }],
    ['a non-string key', { FACEBOOK_REELS: 42 }],
    ['the main video', { FACEBOOK_REELS: videoS3Key }],
    ['the cover', { FACEBOOK_REELS: key('cover', 'cover.jpg') }]
  ])('rejects %s with INVALID_PLATFORM_VIDEO_KEYS before any upload check', async (name, value) => {
    const assertUploadReady = vi.fn(async () => undefined);
    const { app, store } = createPlatformVideoApp({ assertUploadReady });
    const platforms = name === 'a platform that is not selected' ? ['TIKTOK'] : ['TIKTOK', 'FACEBOOK_REELS'];

    const response = await request(app).post('/posts').send({
      caption: 'Landscape clip', videoS3Key, coverImageS3Key: key('cover', 'cover.jpg'), platforms,
      platformSettings: Object.fromEntries(platforms.map((platform) => [platform, platformSettings[platform as keyof typeof platformSettings]])),
      platformVideoS3Keys: value
    }).expect(400);

    expect(response.body).toEqual({
      status: 'error',
      code: 'INVALID_PLATFORM_VIDEO_KEYS',
      message: 'platformVideoS3Keys must map selected platforms to upload keys other than the video and cover'
    });
    expect(assertUploadReady).not.toHaveBeenCalled();
    expect(await store.list({ userId })).toEqual([]);
  });

  it('refuses another member\'s upload as a platform video', async () => {
    const assertUploadReady = vi.fn(async () => undefined);
    const { app, store } = createPlatformVideoApp({ assertUploadReady });

    const response = await request(app).post('/posts').send({
      ...body, platformVideoS3Keys: { FACEBOOK_REELS: key('portrait', 'portrait.mp4', 'another-seller') }
    }).expect(403);

    expect(response.body).toEqual({
      status: 'error', message: 'Selected media does not belong to the authenticated user'
    });
    expect(assertUploadReady).not.toHaveBeenCalled();
    expect(await store.list({ userId })).toEqual([]);
  });

  it('reports an unfinished platform upload like an unfinished video', async () => {
    const { ManagedUploadServiceError } = await import('../uploads/managedUploadService.js');
    const assertUploadReady = vi.fn(async (_owner: string, storageKey: string) => {
      if (storageKey === portrait) {
        throw new ManagedUploadServiceError(409, 'UPLOAD_NOT_READY', 'Upload is not ready.');
      }
    });
    const { app, store } = createPlatformVideoApp({ assertUploadReady });

    const response = await request(app).post('/posts').send(body).expect(409);

    expect(response.body).toMatchObject({ status: 'error', code: 'UPLOAD_NOT_READY' });
    expect(await store.list({ userId })).toEqual([]);
  });

  it('refuses a thumbnail that is also a platform video', async () => {
    const { app } = createPlatformVideoApp();

    const response = await request(app).post('/posts').send({ ...body, thumbnailS3Key: portrait }).expect(400);

    expect(response.body).toMatchObject({ code: 'POST_THUMBNAIL_INVALID' });
  });

  it('keeps the map in the idempotent intent for replay and recovery', async () => {
    const { app, store } = createPlatformVideoApp();
    await request(app).post('/posts').send(body).expect(201);

    await request(app).post('/posts').send(body).expect(200);
    await request(app).post('/posts/submissions/recover').send(body).expect(200);
    const { platformVideoS3Keys: _omitted, ...withoutMap } = body;
    for (const changed of [
      withoutMap,
      { ...body, platformVideoS3Keys: { ...platformVideoS3Keys, INSTAGRAM_REELS: portrait } },
      { ...body, platformVideoS3Keys: { YOUTUBE_SHORTS: portrait, FACEBOOK_REELS: portrait } }
    ]) {
      const replay = await request(app).post('/posts').send(changed).expect(409);
      expect(replay.body).toMatchObject({ code: 'IDEMPOTENCY_KEY_REUSED' });
      await request(app).post('/posts/submissions/recover').send(changed).expect(409);
    }
    expect(await store.list({ userId })).toHaveLength(1);
  });

  it('rejects a malformed map in submission recovery', async () => {
    const { app } = createPlatformVideoApp();
    await request(app).post('/posts').send(body).expect(201);

    const response = await request(app).post('/posts/submissions/recover')
      .send({ ...body, platformVideoS3Keys: { SHOPEE_VIDEO: portrait } }).expect(400);

    expect(response.body).toMatchObject({ code: 'INVALID_POST_SUBMISSION_RECOVERY' });
  });

  it('with content fingerprints, replays re-uploaded copies for the same platforms only', async () => {
    const { app } = createPlatformVideoApp();
    const fingerprinted = { ...body, mediaContentFingerprint: 'b'.repeat(64) };
    await request(app).post('/posts').send(fingerprinted).expect(201);

    // A retry after the app restarted uploads the same files under new keys.
    await request(app).post('/posts').send({
      ...fingerprinted, videoS3Key: key('original-2'),
      platformVideoS3Keys: {
        YOUTUBE_SHORTS: key('portrait-2', 'portrait.mp4'),
        INSTAGRAM_REELS: key('compact-2', 'compact.mp4'),
        FACEBOOK_REELS: key('portrait-2', 'portrait.mp4')
      }
    }).expect(200);
    await request(app).post('/posts').send({
      ...fingerprinted, platformVideoS3Keys: { FACEBOOK_REELS: portrait }
    }).expect(409);
  });

  it.each([undefined, '2026-06-02T10:00:00.000Z'])(
    'sends each platform its own file, falling back to the main video (schedule %s)',
    async (scheduledAt) => {
      let currentTime = now();
      const { app, store, platformPublishStore } = createPlatformVideoApp({}, () => currentTime);
      await request(app).post('/posts').send({ ...body, scheduledAt }).expect(201);
      const publish = vi.fn(async ({ platform }: PlatformPublishInput) => ({
        platform, status: 'PUBLISHED' as const, deliveryOutcome: 'LIVE' as const,
        publishedAt: currentTime.toISOString()
      }));
      const scheduler = createPublishScheduler({
        postStore: store, platformPublishStore, publisher: { publish },
        now: () => currentTime.toISOString()
      });

      if (scheduledAt) {
        await scheduler.runOnce();
        expect(publish).not.toHaveBeenCalled();
        currentTime = new Date(scheduledAt);
      }
      await scheduler.runOnce();

      expect(Object.fromEntries(publish.mock.calls.map(([input]) => [input.platform, input.videoS3Key])))
        .toEqual({
          TIKTOK: videoS3Key, YOUTUBE_SHORTS: portrait, INSTAGRAM_REELS: compact, FACEBOOK_REELS: portrait
        });
    }
  );

  it('sends the main video everywhere for a request without the map', async () => {
    const { app, store, platformPublishStore } = createPlatformVideoApp();
    const { platformVideoS3Keys: _omitted, ...withoutMap } = body;
    await request(app).post('/posts').send(withoutMap).expect(201);
    const publish = vi.fn(async ({ platform }: PlatformPublishInput) => ({
      platform, status: 'PUBLISHED' as const, deliveryOutcome: 'LIVE' as const,
      publishedAt: now().toISOString()
    }));

    await createPublishScheduler({
      postStore: store, platformPublishStore, publisher: { publish }, now: () => now().toISOString()
    }).runOnce();

    expect(publish.mock.calls.map(([input]) => input.videoS3Key)).toEqual(allPlatforms.map(() => videoS3Key));
  });

  it('refuses a new post that reuses a platform copy deleted by media retention', async () => {
    const { app, store } = createPlatformVideoApp({}, () => new Date());
    const finished = await store.create({
      userId, caption: 'Old', videoS3Key: key('old'), platformVideoS3Keys: { FACEBOOK_REELS: portrait },
      platforms: ['TIKTOK', 'FACEBOOK_REELS']
    });
    await store.updateStatus({ postId: finished.id, status: 'PUBLISHED' });
    const deleteObject = vi.fn(async (_key: string) => undefined);
    await createPostMediaRetentionSweeper({
      store: store as PostMediaRetentionStore, deleteObject, now: () => new Date(Date.now() + 8 * dayMs)
    }).runOnce();
    expect(deleteObject.mock.calls.map(([deleted]) => deleted).sort()).toEqual([key('old'), portrait].sort());

    const response = await request(app).post('/posts').send({
      caption: 'New', videoS3Key: key('new'), platforms: ['FACEBOOK_REELS'],
      platformSettings: { FACEBOOK_REELS: { publishMode: 'PUBLISH' } },
      platformVideoS3Keys: { FACEBOOK_REELS: portrait }
    }).expect(409);
    expect(response.body).toMatchObject({ code: 'UPLOAD_MEDIA_EXPIRED' });
  });

  it('keeps a finished post\'s files while another post still uses one of them as a platform copy', async () => {
    const store = createPostStore();
    const finished = await store.create({
      userId, caption: 'Finished', videoS3Key: portrait, platforms: ['TIKTOK']
    });
    await store.updateStatus({ postId: finished.id, status: 'PUBLISHED' });
    const waiting = await store.create({
      userId, caption: 'Waiting', videoS3Key: key('other'), platformVideoS3Keys: { FACEBOOK_REELS: portrait },
      platforms: ['TIKTOK', 'FACEBOOK_REELS'], scheduledAt: new Date(Date.now() + 30 * dayMs).toISOString()
    });
    const later = new Date(Date.now() + 8 * dayMs).toISOString();

    expect(await store.listExpiredMedia!({ finishedBefore: later, limit: 10 })).toEqual([]);

    await store.remove({ postId: waiting.id, userId });
    expect(await store.listExpiredMedia!({ finishedBefore: later, limit: 10 }))
      .toEqual([{ postId: finished.id, userId, storageKeys: [portrait] }]);
  });

  it('keeps an entry of a removed platform so retention still deletes its file', async () => {
    const store = createPostStore();
    const post = await store.create({
      userId, caption: 'Two channels', videoS3Key, platformVideoS3Keys: { FACEBOOK_REELS: portrait },
      platforms: ['TIKTOK', 'FACEBOOK_REELS']
    });

    const updated = await store.removePlatform!({ postId: post.id, userId, platform: 'FACEBOOK_REELS' });

    expect(updated?.platforms).toEqual(['TIKTOK']);
    expect(updated?.platformVideoS3Keys).toEqual({ FACEBOOK_REELS: portrait });
    expect(readPlatformVideoS3Key(updated!, 'TIKTOK')).toBe(videoS3Key);
    expect(postStorageKeys(updated!)).toEqual([videoS3Key, portrait]);
  });
});
