import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createInMemoryPublishQueue } from '../queue/publishQueue.js';
import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import { createSubscriptionStore } from '../subscriptions/subscriptionStore.js';
import { createUserStore } from '../users/userStore.js';
import { createPostStore } from './postStore.js';
import { registerPostRoutes } from './postRoutes.js';

// The mobile "separate schedule per channel" mode sends one POST /posts per
// channel. All of them reuse one finished upload (video, cover, fingerprint)
// and differ only by a `<base>:<PLATFORM>` clientRequestId, the channel and
// the time. These tests pin that the server keeps treating each request as an
// independent post so the mobile feature cannot break silently.
describe('posts sharing one upload across channels', () => {
  const userId = 'seller-shared-upload';
  const now = () => new Date('2026-06-01T00:00:00.000Z');
  const scheduledAt = '2026-06-03T10:00:00.000Z';
  const baseRequestId = `submit_${'0123456789abcdef'.repeat(4)}`;
  const ownedUploadKey = (fileName: string, uploadId: string) =>
    `uploads/${encodeURIComponent(userId)}/${uploadId}/${fileName}`;
  const sharedMedia = {
    caption: 'One clip, separate times',
    videoS3Key: ownedUploadKey('clip.mp4', 'shared-video'),
    coverImageS3Key: ownedUploadKey('cover.jpg', 'shared-cover'),
    mediaContentFingerprint: 'a'.repeat(64)
  };
  const tikTokBody = {
    ...sharedMedia,
    clientRequestId: `${baseRequestId}:TIKTOK`,
    platforms: ['TIKTOK'],
    platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } }
  };
  const facebookBody = {
    ...sharedMedia,
    clientRequestId: `${baseRequestId}:FACEBOOK_REELS`,
    platforms: ['FACEBOOK_REELS'],
    platformSettings: { FACEBOOK_REELS: { publishMode: 'PUBLISH' } },
    scheduledAt
  };

  const createSharedUploadApp = (
    options: Parameters<typeof registerPostRoutes>[7] = {}
  ) => {
    const app = express();
    const router = express.Router();
    const store = createPostStore();
    const queue = createInMemoryPublishQueue();
    const subscriptionStore = createSubscriptionStore();
    // PRO can schedule, so the scheduled half of the pair is accepted.
    vi.spyOn(subscriptionStore, 'getPlan').mockResolvedValue('PRO');
    app.use(express.json());
    registerPostRoutes(
      router, store, queue,
      (_request, response, next) => {
        response.locals.authUser = { id: userId, provider: 'mock', phoneVerified: true };
        next();
      },
      createUserStore(), subscriptionStore, createInMemoryPlatformPublishStore(),
      { ...options, now, allowSubscriptionPlanOverride: false }
    );
    app.use(router);
    app.use((_error: Error, _request: express.Request, response: express.Response, _next: express.NextFunction) => {
      response.status(500).json({ status: 'error', message: 'Request failed' });
    });
    return { app, store, queue };
  };

  const postBoth = async (app: express.Express) => {
    const tikTok = await request(app).post('/posts').send(tikTokBody).expect(201);
    const facebook = await request(app).post('/posts').send(facebookBody).expect(201);
    return { tikTok: tikTok.body.post, facebook: facebook.body.post };
  };

  it('accepts one immediate and one scheduled post that share the same upload', async () => {
    const { app, store } = createSharedUploadApp();
    const { tikTok, facebook } = await postBoth(app);

    expect(tikTok.id).not.toBe(facebook.id);
    expect(tikTok).toMatchObject({
      platforms: ['TIKTOK'], videoS3Key: sharedMedia.videoS3Key,
      coverImageS3Key: sharedMedia.coverImageS3Key
    });
    expect(tikTok.scheduledAt).toBeUndefined();
    expect(facebook).toMatchObject({
      platforms: ['FACEBOOK_REELS'], scheduledAt, videoS3Key: sharedMedia.videoS3Key,
      coverImageS3Key: sharedMedia.coverImageS3Key
    });
    expect(await store.list({ userId })).toHaveLength(2);
  });

  it('replays an identical per-channel request without creating a third post', async () => {
    const { app, store } = createSharedUploadApp();
    const { tikTok, facebook } = await postBoth(app);

    const tikTokReplay = await request(app).post('/posts').send(tikTokBody).expect(200);
    expect(tikTokReplay.body).toMatchObject({ idempotentReplay: true, post: { id: tikTok.id } });
    const facebookReplay = await request(app).post('/posts').send(facebookBody).expect(200);
    expect(facebookReplay.body).toMatchObject({ idempotentReplay: true, post: { id: facebook.id, scheduledAt } });
    expect(await store.list({ userId })).toHaveLength(2);
  });

  it('refuses a per-channel request ID reused with a different time', async () => {
    const { app, store } = createSharedUploadApp();
    await postBoth(app);

    for (const changed of [
      { ...facebookBody, scheduledAt: '2026-06-04T10:00:00.000Z' },
      { ...tikTokBody, scheduledAt }
    ]) {
      const conflict = await request(app).post('/posts').send(changed).expect(409);
      expect(conflict.body).toMatchObject({ status: 'error', code: 'IDEMPOTENCY_KEY_REUSED' });
    }
    expect(await store.list({ userId })).toHaveLength(2);
  });

  it('charges two post units, the same as one post to both channels', async () => {
    const separate = createSharedUploadApp();
    await postBoth(separate.app);

    const combined = createSharedUploadApp();
    await request(combined.app).post('/posts').send({
      ...sharedMedia, clientRequestId: baseRequestId, platforms: ['TIKTOK', 'FACEBOOK_REELS'],
      platformSettings: { ...tikTokBody.platformSettings, ...facebookBody.platformSettings }
    }).expect(201);

    const usageNow = now().toISOString();
    const separateUnits = await separate.store.countMonthlyPostUnits({ userId, now: usageNow });
    expect(separateUnits).toBe(2);
    expect(await combined.store.countMonthlyPostUnits({ userId, now: usageNow })).toBe(separateUnits);
  });

  it('passes the managed-upload readiness check for every post of the shared upload', async () => {
    const assertUploadReady = vi.fn(async () => undefined);
    const assertCoverUploadReady = vi.fn(async () => undefined);
    const { app, store } = createSharedUploadApp({ assertUploadReady, assertCoverUploadReady });
    await postBoth(app);

    // The first post must not consume or lock the upload for the second one.
    expect(assertUploadReady).toHaveBeenCalledTimes(2);
    expect(assertUploadReady).toHaveBeenNthCalledWith(1, userId, sharedMedia.videoS3Key);
    expect(assertUploadReady).toHaveBeenNthCalledWith(2, userId, sharedMedia.videoS3Key);
    expect(assertCoverUploadReady).toHaveBeenCalledTimes(2);
    expect(assertCoverUploadReady).toHaveBeenCalledWith(userId, sharedMedia.coverImageS3Key);
    expect(await store.list({ userId })).toHaveLength(2);
  });

  it('keeps the other post unchanged when one of the pair is deleted', async () => {
    const { app, queue } = createSharedUploadApp();
    const { tikTok, facebook } = await postBoth(app);
    const before = (await request(app).get(`/posts/${tikTok.id}`).expect(200)).body.post;

    await request(app).delete(`/posts/${facebook.id}`).expect(200).expect({ status: 'ok' });

    await request(app).get(`/posts/${facebook.id}`).expect(404);
    const after = (await request(app).get(`/posts/${tikTok.id}`).expect(200)).body.post;
    expect(after).toEqual(before);
    expect(after.videoS3Key).toBe(sharedMedia.videoS3Key);
    expect((await queue.list()).map((job) => job.postId)).toEqual([tikTok.id]);
  });
});
