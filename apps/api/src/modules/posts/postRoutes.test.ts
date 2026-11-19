import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp as createPostDeeApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import { createInMemoryPublishQueue } from '../queue/publishQueue.js';
import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import { createSubscriptionStore, type SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { createPublishScheduler } from '../../workers/publishScheduler.js';
import type { PlatformPublishInput } from '../../workers/publishWorker.js';
import { createUserStore } from '../users/userStore.js';
import { ManagedUploadServiceError } from '../uploads/managedUploadService.js';
import { createPostStore, type Platform, type QueuedPost } from './postStore.js';
import { registerPostRoutes } from './postRoutes.js';
import { withOwnerLifecycleFixture } from '../../../test/ownerLifecycleFixture.js';
import { withAppPrismaFixture } from '../../../test/repositoryFixtures.js';
import { buildTikTokConnectionRevision } from './tikTokDirectSettings.js';

describe('post routes', () => {
  const allPlatforms = ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'];
  const futureNow = () => new Date('2026-06-01T00:00:00.000Z');
  const createApp = (options: Parameters<typeof createPostDeeApp>[0] = {}) =>
    createPostDeeApp({ now: futureNow, ...options });
  const socialPublishingUnavailableResponse = {
    status: 'error',
    code: 'SOCIAL_PUBLISHING_UNAVAILABLE',
    message: 'Social publishing is temporarily unavailable. Please try again later.'
  };
  const ownedUploadKey = (userId: string, fileName: string, uploadId = 'clip') =>
    `uploads/${encodeURIComponent(userId)}/${uploadId}/${fileName}`;

  const createPlanScheduleApp = (
    plan: SubscriptionPlan,
    now = futureNow,
    options: Parameters<typeof registerPostRoutes>[7] = {}
  ) => {
    const userId = 'seller-plan-window';
    const app = express();
    const router = express.Router();
    const store = createPostStore();
    const queue = createInMemoryPublishQueue();
    const reschedule = vi.spyOn(queue, 'reschedule');
    const subscriptionStore = createSubscriptionStore();
    const getPlan = vi.spyOn(subscriptionStore, 'getPlan').mockResolvedValue(plan);
    const userStore = createUserStore();
    const ensureUser = vi.spyOn(userStore, 'ensure');
    const platformPublishStore = createInMemoryPlatformPublishStore();
    app.use(express.json());
    registerPostRoutes(
      router, store, queue,
      (_request, response, next) => {
        response.locals.authUser = { id: userId, provider: 'mock', phoneVerified: true };
        next();
      },
      userStore, subscriptionStore, platformPublishStore,
      { ...options, now, allowSubscriptionPlanOverride: false }
    );
    app.use(router);
    app.use((_error: Error, _request: express.Request, response: express.Response, _next: express.NextFunction) => {
      response.status(500).json({ status: 'error', message: 'Request failed' });
    });
    return { app, userId, store, queue, reschedule, subscriptionStore, getPlan, ensureUser, platformPublishStore };
  };

  describe('per-platform captions', () => {
    const platformSettings = {
      TIKTOK: { publishMode: 'INBOX_DRAFT', caption: 'TikTok text' },
      YOUTUBE_SHORTS: { title: 'Title', visibility: 'private', madeForKids: false, containsSyntheticMedia: false, caption: 'YouTube text' },
      INSTAGRAM_REELS: { shareToFeed: true, caption: 'Instagram text' },
      FACEBOOK_REELS: { publishMode: 'PUBLISH', caption: 'Facebook text' }
    };

    it.each([undefined, '2026-06-02T10:00:00.000Z'])(
      'publishes the original and padded uploads to the right channels (schedule %s)',
      async (scheduledAt) => {
        let currentTime = futureNow();
        const assertUploadReady = vi.fn(async () => {});
        const { app, userId, store, platformPublishStore } =
          createPlanScheduleApp('PRO', () => currentTime, { assertUploadReady });
        const videoS3Key = ownedUploadKey(userId, 'landscape.mp4');
        const portraitVideoS3Key = ownedUploadKey(userId, 'portrait.mp4', 'portrait');
        const body = { clientRequestId: 'landscape', caption: 'Landscape',
          videoS3Key, portraitVideoS3Key, platforms: allPlatforms, platformSettings, scheduledAt };
        await request(app).post('/posts').send({
          ...body, portraitVideoS3Key: ownedUploadKey('another-user', 'portrait.mp4')
        }).expect(403);
        expect(assertUploadReady).not.toHaveBeenCalled();
        const accepted = await request(app).post('/posts').send(body).expect(201);
        expect(accepted.body.post).not.toHaveProperty('portraitVideoS3Key');
        expect(assertUploadReady.mock.calls).toEqual([
          [userId, videoS3Key], [userId, portraitVideoS3Key]
        ]);
        await request(app).post('/posts').send(body).expect(200);
        await request(app).post('/posts/submissions/recover').send(body).expect(200);
        await request(app).post('/posts/submissions/recover').send({
          ...body, portraitVideoS3Key: undefined
        }).expect(409);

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
        expect(Object.fromEntries(publish.mock.calls.map(([input]) =>
          [input.platform, input.videoS3Key]))).toEqual({
          TIKTOK: videoS3Key, INSTAGRAM_REELS: videoS3Key,
          YOUTUBE_SHORTS: portraitVideoS3Key, FACEBOOK_REELS: portraitVideoS3Key
        });
      }
    );

    it('persists, queues and publishes each caption once and protects replay/recovery identity', async () => {
      const { app, userId, store, queue, platformPublishStore } = createPlanScheduleApp('PRO');
      const body = { clientRequestId: 'four-captions', caption: 'Representative shared text',
        videoS3Key: ownedUploadKey(userId, 'four-captions.mp4'), platforms: allPlatforms, platformSettings };
      const first = await request(app).post('/posts').send(body).expect(201);
      expect(first.body.post.platformSettings).toEqual(platformSettings);
      expect((await store.list())[0].platformSettings).toEqual(platformSettings);
      expect((await queue.list())[0].platformSettings).toEqual(platformSettings);
      const replay = await request(app).post('/posts').send(body).expect(200);
      expect(replay.body).toMatchObject({ idempotentReplay: true, post: { id: first.body.post.id } });
      const recovered = await request(app).post('/posts/submissions/recover').send(body).expect(200);
      expect(recovered.body.post.platformSettings).toEqual(platformSettings);
      for (const platform of allPlatforms as (keyof typeof platformSettings)[]) {
        const changed = { ...body, platformSettings: { ...platformSettings,
          [platform]: { ...platformSettings[platform], caption: 'Changed text' } } };
        expect((await request(app).post('/posts').send(changed).expect(409)).body.code).toBe('IDEMPOTENCY_KEY_REUSED');
        expect((await request(app).post('/posts/submissions/recover').send(changed).expect(409)).body.code).toBe('IDEMPOTENCY_KEY_REUSED');
      }
      const publish = vi.fn(async ({ platform }: PlatformPublishInput) => ({ platform,
        status: 'PUBLISHED' as const, deliveryOutcome: 'LIVE' as const, publishedAt: futureNow().toISOString() }));
      await createPublishScheduler({ postStore: store, platformPublishStore, publisher: { publish },
        now: () => futureNow().toISOString() }).runOnce();
      for (const platform of allPlatforms as (keyof typeof platformSettings)[]) {
        expect(publish).toHaveBeenCalledWith(expect.objectContaining({ platform, caption: platformSettings[platform].caption }));
      }
      expect(publish).toHaveBeenCalledTimes(4);
    });

    it('checks effective captions instead of rejecting shared text unused by selected destinations', async () => {
      const { app, userId } = createPlanScheduleApp('PRO');
      await request(app).post('/posts').send({ caption: 'Shared text < allowed only elsewhere >',
        videoS3Key: ownedUploadKey(userId, 'valid-overrides.mp4'), platforms: allPlatforms, platformSettings }).expect(201);
    });

    it('keeps destination captions when rescheduling and then publishing a scheduled post now', async () => {
      const { app, userId, store, queue, platformPublishStore } = createPlanScheduleApp('PRO');
      const first = await request(app).post('/posts').send({ caption: 'Representative text',
        videoS3Key: ownedUploadKey(userId, 'rescheduled-captions.mp4'), platforms: allPlatforms,
        scheduledAt: '2026-06-02T10:00:00.000Z', platformSettings }).expect(201);
      const postId = first.body.post.id;
      const changed = await request(app).patch(`/posts/${postId}`).send({ scheduledAt: '2026-06-03T10:00:00.000Z' }).expect(200);
      expect(changed.body.post.platformSettings).toEqual(platformSettings);
      expect((await queue.list())[0]).toMatchObject({ runAt: '2026-06-03T10:00:00.000Z', platformSettings });
      await request(app).post(`/posts/${postId}/publish-now`).expect(200);
      expect((await queue.list())[0]).toMatchObject({ status: 'READY', platformSettings });
      expect((await store.list())[0].platformSettings).toEqual(platformSettings);
      const publish = vi.fn(async ({ platform }: PlatformPublishInput) => ({ platform,
        status: 'PUBLISHED' as const, deliveryOutcome: 'LIVE' as const, publishedAt: futureNow().toISOString() }));
      await createPublishScheduler({ postStore: store, platformPublishStore, publisher: { publish },
        now: () => futureNow().toISOString() }).runOnce();
      for (const platform of allPlatforms as (keyof typeof platformSettings)[]) {
        expect(publish).toHaveBeenCalledWith(expect.objectContaining({ platform, caption: platformSettings[platform].caption }));
      }
      expect(publish).toHaveBeenCalledTimes(4);
    });

    it.each([
      ['YOUTUBE_SHORTS', 'ก'.repeat(1667), 'YOUTUBE_DESCRIPTION_TOO_LONG'],
      ['YOUTUBE_SHORTS', 'ราคา < 100', 'YOUTUBE_DESCRIPTION_INVALID_CHARACTERS'],
      ['INSTAGRAM_REELS', 'a'.repeat(2201), 'INSTAGRAM_CAPTION_TOO_LONG'],
      ['FACEBOOK_REELS', 'a'.repeat(63207), 'FACEBOOK_CAPTION_TOO_LONG']
    ] as const)('rejects an invalid %s override before storing or queueing', async (platform, caption, reason) => {
      const { app, userId, store, queue } = createPlanScheduleApp('PRO');
      const response = await request(app).post('/posts').send({ caption: 'Valid shared text',
        videoS3Key: ownedUploadKey(userId, 'invalid-override.mp4'), platforms: allPlatforms,
        platformSettings: { ...platformSettings, [platform]: { ...platformSettings[platform], caption } } }).expect(400);
      expect(response.body).toMatchObject({ code: 'PLATFORM_CAPTION_INVALID', platform, reason });
      expect(await store.list()).toEqual([]);
      expect(await queue.list()).toEqual([]);
    });
  });

  describe('YouTube title-only submissions', () => {
    const youtubeSettings = {
      title: 'ชื่อคลิปที่เลือกเอง', visibility: 'unlisted' as const,
      madeForKids: false, containsSyntheticMedia: true
    };
    // Installed older apps still send the removed PostDee-only certification.
    const olderAppYoutubeSettings = { ...youtubeSettings, communityGuidelinesCertified: true as const };

    it('accepts an older app body with the removed certification and never stores, queues or publishes it', async () => {
      const { app, userId, store, queue, platformPublishStore } = createPlanScheduleApp('PRO');
      const body = { clientRequestId: 'older-app-youtube', caption: '',
        videoS3Key: ownedUploadKey(userId, 'older-app-youtube.mp4'), platforms: ['YOUTUBE_SHORTS'],
        platformSettings: { YOUTUBE_SHORTS: olderAppYoutubeSettings } };
      const first = await request(app).post('/posts').send(body).expect(201);
      expect(first.body.post.platformSettings).toEqual({ YOUTUBE_SHORTS: youtubeSettings });
      expect((await store.list())[0].platformSettings).toEqual({ YOUTUBE_SHORTS: youtubeSettings });
      expect((await queue.list())[0].platformSettings).toEqual({ YOUTUBE_SHORTS: youtubeSettings });
      // A retry from either app build with the same answers is the same intent.
      const newAppRetry = { ...body, platformSettings: { YOUTUBE_SHORTS: youtubeSettings } };
      for (const retry of [body, newAppRetry]) {
        expect((await request(app).post('/posts').send(retry).expect(200)).body)
          .toMatchObject({ idempotentReplay: true, post: { id: first.body.post.id } });
        expect((await request(app).post('/posts/submissions/recover').send(retry).expect(200)).body)
          .toMatchObject({ recovered: true, post: { id: first.body.post.id } });
      }
      const changed = { ...body, platformSettings: { YOUTUBE_SHORTS: { ...youtubeSettings, containsSyntheticMedia: false } } };
      for (const path of ['/posts', '/posts/submissions/recover']) {
        expect((await request(app).post(path).send(changed).expect(409)).body.code).toBe('IDEMPOTENCY_KEY_REUSED');
      }
      expect(await store.list()).toHaveLength(1);
      const publish = vi.fn(async ({ platform }: PlatformPublishInput) => ({ platform,
        status: 'PUBLISHED' as const, deliveryOutcome: 'UNLISTED' as const, publishedAt: futureNow().toISOString() }));
      await createPublishScheduler({ postStore: store, platformPublishStore, publisher: { publish },
        now: () => futureNow().toISOString() }).runOnce();
      expect(publish).toHaveBeenCalledExactlyOnceWith(expect.objectContaining({
        platform: 'YOUTUBE_SHORTS', platformSettings: { YOUTUBE_SHORTS: youtubeSettings }
      }));
    });

    it.each([false, true])('retains an explicit empty YouTube description in single and mixed submissions (%s)', async (includeTikTok) => {
      const { app, userId, store, queue, platformPublishStore } = createPlanScheduleApp('PRO');
      const platformSettings = {
        YOUTUBE_SHORTS: { ...youtubeSettings, caption: '' },
        ...(includeTikTok ? { TIKTOK: { publishMode: 'INBOX_DRAFT', caption: 'TikTok text' } } : {})
      };
      const body = { clientRequestId: 'explicit-empty-youtube', caption: includeTikTok ? 'TikTok representative text' : '',
        videoS3Key: ownedUploadKey(userId, 'empty-youtube-description.mp4'),
        platforms: includeTikTok ? ['YOUTUBE_SHORTS', 'TIKTOK'] : ['YOUTUBE_SHORTS'], platformSettings };
      const first = await request(app).post('/posts').send(body).expect(201);
      expect(first.body.post.platformSettings.YOUTUBE_SHORTS.caption).toBe('');
      expect((await store.list())[0].platformSettings?.YOUTUBE_SHORTS?.caption).toBe('');
      expect((await queue.list())[0].platformSettings?.YOUTUBE_SHORTS?.caption).toBe('');
      expect((await request(app).post('/posts').send(body).expect(200)).body.idempotentReplay).toBe(true);
      const recovery = await request(app).post('/posts/submissions/recover').send(body).expect(200);
      expect(recovery.body.post.platformSettings.YOUTUBE_SHORTS.caption).toBe('');
      const changed = { ...body, platformSettings: { ...platformSettings, YOUTUBE_SHORTS: { ...youtubeSettings, caption: 'Changed' } } };
      for (const path of ['/posts', '/posts/submissions/recover']) {
        expect((await request(app).post(path).send(changed).expect(409)).body.code).toBe('IDEMPOTENCY_KEY_REUSED');
      }
      const publish = vi.fn(async ({ platform }: PlatformPublishInput) => ({ platform,
        status: 'PUBLISHED' as const, deliveryOutcome: 'LIVE' as const, publishedAt: futureNow().toISOString() }));
      await createPublishScheduler({ postStore: store, platformPublishStore, publisher: { publish },
        now: () => futureNow().toISOString() }).runOnce();
      expect(publish).toHaveBeenCalledWith(expect.objectContaining({ platform: 'YOUTUBE_SHORTS', caption: '' }));
      if (includeTikTok) expect(publish).toHaveBeenCalledWith(expect.objectContaining({ platform: 'TIKTOK', caption: 'TikTok text' }));
      expect(publish).toHaveBeenCalledTimes(includeTikTok ? 2 : 1);
    });

    it.each([undefined, '2026-06-02T10:00:00.000Z'])(
      'keeps an empty description and completed YouTube settings through queueing and publishing (%s)', async (scheduledAt) => {
        const { app, userId, store, queue, platformPublishStore } = createPlanScheduleApp('PRO');
        const response = await request(app).post('/posts').send({
          caption: '  ', videoS3Key: ownedUploadKey(userId, 'youtube-title-only.mp4'),
          platforms: ['YOUTUBE_SHORTS'], platformSettings: { YOUTUBE_SHORTS: youtubeSettings },
          scheduledAt
        }).expect(201);

        expect(response.body.post).toMatchObject({ caption: '', platformSettings: { YOUTUBE_SHORTS: youtubeSettings } });
        expect((await queue.list())[0].platformSettings).toEqual({ YOUTUBE_SHORTS: youtubeSettings });
        const publish = vi.fn(async ({ platform }: PlatformPublishInput) => ({
          platform, status: 'PUBLISHED' as const, externalPostId: 'youtube-title-only',
          deliveryOutcome: 'UNLISTED' as const,
          publishedAt: '2026-06-02T10:00:00.000Z'
        }));
        await createPublishScheduler({
          postStore: store, platformPublishStore, publisher: { publish },
          now: () => '2026-06-02T10:00:00.000Z'
        }).runOnce();
        expect(publish).toHaveBeenCalledExactlyOnceWith(expect.objectContaining({
          caption: '', platform: 'YOUTUBE_SHORTS', platformSettings: { YOUTUBE_SHORTS: youtubeSettings }
        }));
      }
    );

    it('replays a title-only request once and rejects a changed title or description', async () => {
      const assertUploadReady = vi.fn(async () => undefined);
      const { app, userId, store, queue, getPlan } = createPlanScheduleApp('PRO', futureNow, { assertUploadReady });
      const enqueue = vi.spyOn(queue, 'enqueue');
      const body = {
        clientRequestId: 'youtube-title-only-replay', caption: '',
        videoS3Key: ownedUploadKey(userId, 'youtube-replay.mp4'), platforms: ['YOUTUBE_SHORTS'],
        platformSettings: { YOUTUBE_SHORTS: youtubeSettings }
      };
      const first = await request(app).post('/posts').send(body).expect(201);
      getPlan.mockRejectedValue(new Error('plan lookup should not run again'));
      assertUploadReady.mockRejectedValue(new Error('upload lookup should not run again'));
      const replay = await request(app).post('/posts').send(body).expect(200);

      expect(replay.body).toMatchObject({ idempotentReplay: true, post: { id: first.body.post.id, caption: '' } });
      expect(await store.list()).toHaveLength(1);
      expect(enqueue).toHaveBeenCalledOnce();
      expect(getPlan).toHaveBeenCalledOnce();
      expect(assertUploadReady).toHaveBeenCalledOnce();
      for (const change of [
        { caption: 'Added description' },
        { platformSettings: { YOUTUBE_SHORTS: { ...youtubeSettings, title: 'Changed title' } } }
      ]) {
        const conflict = await request(app).post('/posts').send({ ...body, ...change }).expect(409);
        expect(conflict.body.code).toBe('IDEMPOTENCY_KEY_REUSED');
      }
    });

    it.each([
      { caption: '', platforms: ['YOUTUBE_SHORTS'] },
      { caption: '', platforms: ['YOUTUBE_SHORTS'], platformSettings: { YOUTUBE_SHORTS: { ...youtubeSettings, title: '' } } },
      { caption: '', platforms: ['YOUTUBE_SHORTS'], platformSettings: { YOUTUBE_SHORTS: { ...youtubeSettings, communityGuidelinesCertified: false } } },
      { caption: '', platforms: ['YOUTUBE_SHORTS', 'TIKTOK'], platformSettings: { YOUTUBE_SHORTS: youtubeSettings, TIKTOK: { publishMode: 'INBOX_DRAFT' } } },
      { platforms: ['YOUTUBE_SHORTS'], platformSettings: { YOUTUBE_SHORTS: youtubeSettings } },
      { caption: null, platforms: ['YOUTUBE_SHORTS'], platformSettings: { YOUTUBE_SHORTS: youtubeSettings } },
      { caption: 123, platforms: ['YOUTUBE_SHORTS'], platformSettings: { YOUTUBE_SHORTS: youtubeSettings } }
    ])('rejects missing/invalid captions or incomplete/mixed title-only settings before mutations: %j', async (input) => {
      const { app, userId, store, queue, getPlan, ensureUser } = createPlanScheduleApp('PRO');
      const response = await request(app).post('/posts').send({
        ...input, videoS3Key: ownedUploadKey(userId, 'invalid-title-only.mp4')
      }).expect(400);
      expect(response.body.status).toBe('error');
      expect(await store.list()).toEqual([]);
      expect(await queue.list()).toEqual([]);
      expect(getPlan).not.toHaveBeenCalled();
      expect(ensureUser).not.toHaveBeenCalled();
    });

    it('still checks owner status and connected targets for a title-only post', async () => {
      const denied = createPlanScheduleApp('PRO', futureNow, {
        assertOwnerActive: async () => { throw new ManagedUploadServiceError(409, 'ACCOUNT_DELETION_IN_PROGRESS', 'Account deletion is in progress.'); }
      });
      const missingTarget = createPlanScheduleApp('PRO', futureNow, { resolvePlatformTarget: async () => undefined });
      for (const fixture of [denied, missingTarget]) {
        const response = await request(fixture.app).post('/posts').send({
          caption: '', videoS3Key: ownedUploadKey(fixture.userId, 'guarded-title-only.mp4'),
          platforms: ['YOUTUBE_SHORTS'], platformSettings: { YOUTUBE_SHORTS: youtubeSettings }
        }).expect(409);
        expect(response.body.code).toBe(fixture === denied ? 'ACCOUNT_DELETION_IN_PROGRESS' : 'PLATFORM_TARGET_UNAVAILABLE');
        expect(await fixture.store.list()).toEqual([]);
      }
    });
  });

  describe('platform caption preflight', () => {
    it('does not fill a missing Facebook setting for a new post', async () => {
      const { app } = createPlanScheduleApp('PRO');
      const response = await request(app).post('/posts').send({ caption: 'valid caption', videoS3Key: ownedUploadKey('seller-plan-window', 'video.mp4'), platforms: ['YOUTUBE_SHORTS', 'FACEBOOK_REELS'], platformSettings: { YOUTUBE_SHORTS: { title: 'New video', visibility: 'private', madeForKids: false, containsSyntheticMedia: false } } }).expect(400);
      expect(response.body.code).toBe('INVALID_PLATFORM_SETTINGS');
    });
    it.each([
      ['YOUTUBE_SHORTS', 'ก'.repeat(1667), 'YOUTUBE_DESCRIPTION_TOO_LONG'],
      ['YOUTUBE_SHORTS', 'ราคา < 100', 'YOUTUBE_DESCRIPTION_INVALID_CHARACTERS'],
      ['INSTAGRAM_REELS', 'a'.repeat(2201), 'INSTAGRAM_CAPTION_TOO_LONG'],
      ['FACEBOOK_REELS', 'a'.repeat(63207), 'FACEBOOK_CAPTION_TOO_LONG']
    ])('rejects invalid %s captions before any mutation/provider lookup', async (platform, caption, reason) => {
      const resolvePlatformTarget = vi.fn();
      const assertUploadReady = vi.fn();
      const { app, store, queue, ensureUser, getPlan } = createPlanScheduleApp('PRO', futureNow, { resolvePlatformTarget, assertUploadReady });
      const create = vi.spyOn(store, 'createWithinMonthlyLimit');
      const enqueue = vi.spyOn(queue, 'enqueue');
      const response = await request(app).post('/posts').send({ caption, videoS3Key: ownedUploadKey('seller-plan-window', 'video.mp4'), platforms: [platform] }).expect(400);
      expect(response.body).toMatchObject({ code: 'PLATFORM_CAPTION_INVALID', platform, reason });
      expect(resolvePlatformTarget).not.toHaveBeenCalled();
      expect(assertUploadReady).not.toHaveBeenCalled();
      expect(ensureUser).not.toHaveBeenCalled();
      expect(getPlan).not.toHaveBeenCalled();
      expect(create).not.toHaveBeenCalled();
      expect(enqueue).not.toHaveBeenCalled();
    });
    it('recovers an already accepted old caption unchanged', async () => {
      const { app, store, userId } = createPlanScheduleApp('PRO');
      const caption = 'ก'.repeat(1667);
      const videoS3Key = ownedUploadKey(userId, 'old-video.mp4');
      const accepted = await store.createWithinMonthlyLimit({ userId, clientRequestId: 'old-accepted-caption', caption, videoS3Key, platforms: ['YOUTUBE_SHORTS'], monthlyPostUnitLimit: 10, now: futureNow().toISOString() });
      expect(accepted.ok).toBe(true);
      const response = await request(app).post('/posts').send({ clientRequestId: 'old-accepted-caption', caption, videoS3Key, platforms: ['YOUTUBE_SHORTS'] }).expect(200);
      expect(response.body.idempotentReplay).toBe(true);
      expect(response.body.post.caption).toBe(caption);
    });
  });

  describe('Meta AI media declarations', () => {
    it.each([undefined, true, false])('persists and queues old or explicit declarations, replays once, and rejects changed intent (%s)', async (isAiGenerated) => {
      const { app, store, queue, userId } = createPlanScheduleApp('PRO');
      const enqueue = vi.spyOn(queue, 'enqueue');
      const aiSetting = isAiGenerated === undefined ? {} : { isAiGenerated };
      const body = {
        clientRequestId: 'meta-ai-intent', caption: 'AI media review',
        videoS3Key: ownedUploadKey(userId, 'meta.mp4'),
        platforms: ['INSTAGRAM_REELS', 'FACEBOOK_REELS'],
        platformSettings: {
          INSTAGRAM_REELS: { shareToFeed: false, ...aiSetting },
          FACEBOOK_REELS: { publishMode: 'PAGE_DRAFT', ...aiSetting }
        }
      };
      const first = await request(app).post('/posts').send(body).expect(201);
      const replay = await request(app).post('/posts').send(body).expect(200);
      expect(replay.body).toMatchObject({ idempotentReplay: true, post: { id: first.body.post.id, platformSettings: body.platformSettings } });
      expect((await store.list())[0].platformSettings).toEqual(body.platformSettings);
      expect((await queue.list())[0].platformSettings).toEqual(body.platformSettings);
      expect(enqueue).toHaveBeenCalledOnce();

      for (const platform of ['INSTAGRAM_REELS', 'FACEBOOK_REELS'] as const) {
        const changed = {
          ...body,
          platformSettings: { ...body.platformSettings, [platform]: { ...body.platformSettings[platform], isAiGenerated: !isAiGenerated } }
        };
        const response = await request(app).post('/posts').send(changed).expect(409);
        expect(response.body.code).toBe('IDEMPOTENCY_KEY_REUSED');
      }
      expect(enqueue).toHaveBeenCalledOnce();
    });

    it.each(['INSTAGRAM_REELS', 'FACEBOOK_REELS'] as const)('rejects invalid %s declarations before mutation', async (platform) => {
      const { app, store, queue, userId } = createPlanScheduleApp('PRO');
      const enqueue = vi.spyOn(queue, 'enqueue');
      const response = await request(app).post('/posts').send({
        caption: 'Invalid declaration', videoS3Key: ownedUploadKey(userId, 'meta.mp4'), platforms: [platform],
        platformSettings: { [platform]: { ...(platform === 'INSTAGRAM_REELS' ? { shareToFeed: true } : { publishMode: 'PUBLISH' }), isAiGenerated: 'false' } }
      }).expect(400);
      expect(response.body.code).toBe('INVALID_PLATFORM_SETTINGS');
      expect(await store.list()).toEqual([]);
      expect(enqueue).not.toHaveBeenCalled();
    });
  });

  describe('TikTok Direct Post preflight', () => {
    const target = { accountId: 'owner-tiktok-account', externalAccountId: 'creator-one', connectedAt: '2026-05-01T10:00:00.000Z' };
    const creatorInfo = {
      creatorAvatarUrl: 'https://cdn.tiktok.test/avatar.jpg', creatorUsername: 'seller', creatorNickname: 'Seller',
      privacyLevelOptions: ['PUBLIC_TO_EVERYONE' as const, 'SELF_ONLY' as const],
      commentDisabled: false, duetDisabled: true, stitchDisabled: false, maxVideoPostDurationSec: 3600
    };
    const directBody = () => ({
      clientRequestId: 'direct-owner-request', caption: 'Direct Post explicit review',
      videoS3Key: ownedUploadKey('seller-plan-window', 'direct.mp4'), platforms: ['TIKTOK'],
      platformSettings: { TIKTOK: {
        publishMode: 'DIRECT_POST', privacyLevel: 'PUBLIC_TO_EVERYONE',
        disableComment: false, disableDuet: true, disableStitch: false,
        brandContentToggle: false, brandOrganicToggle: false, isAigc: false,
        videoDurationSeconds: 10, musicUsageConfirmed: true, brandedContentPolicyConfirmed: false,
        creatorInfoRevision: buildTikTokConnectionRevision({ userId: 'seller-plan-window', target })
      } }
    });
    // Explicit Direct Post is accepted only while the server switch is on.
    const directApp = (options: Parameters<typeof registerPostRoutes>[7] = {}) =>
      createPlanScheduleApp('PRO', futureNow, { tikTokDirectPostEnabled: true, ...options });

    describe('while TIKTOK_DIRECT_POST_ENABLED is off', () => {
      const disabledApp = () => {
        const resolveTikTokCreatorInfo = vi.fn(async () => creatorInfo);
        const fixture = createPlanScheduleApp('PRO', futureNow, {
          resolvePlatformTarget: async () => target, resolveTikTokCreatorInfo
        });
        return { ...fixture, resolveTikTokCreatorInfo };
      };

      it('rejects explicit Direct Post before creator info, quota, store or queue work', async () => {
        const { app, store, queue, ensureUser, resolveTikTokCreatorInfo } = disabledApp();
        const create = vi.spyOn(store, 'createWithinMonthlyLimit');
        const enqueue = vi.spyOn(queue, 'enqueue');
        const response = await request(app).post('/posts').send(directBody()).expect(403);
        expect(response.body).toEqual({
          status: 'error', code: 'TIKTOK_DIRECT_POST_DISABLED',
          message: 'TikTok Direct Post is not available. Send the video to TikTok as a draft instead.'
        });
        expect(resolveTikTokCreatorInfo).not.toHaveBeenCalled();
        expect(create).not.toHaveBeenCalled();
        expect(enqueue).not.toHaveBeenCalled();
        expect(ensureUser).not.toHaveBeenCalled();
        expect(await store.list()).toEqual([]);
      });

      it('fails closed when the option is not passed at all', async () => {
        const { app, store } = createPlanScheduleApp('PRO', futureNow, {
          resolvePlatformTarget: async () => target, resolveTikTokCreatorInfo: async () => creatorInfo
        });
        const response = await request(app).post('/posts').send(directBody()).expect(403);
        expect(response.body.code).toBe('TIKTOK_DIRECT_POST_DISABLED');
        expect(await store.list()).toEqual([]);
      });

      it('still accepts an Inbox draft', async () => {
        const { app, store, resolveTikTokCreatorInfo } = disabledApp();
        const response = await request(app).post('/posts').send({
          ...directBody(), platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } }
        }).expect(201);
        expect(response.body.post.platformSettings.TIKTOK).toEqual({ publishMode: 'INBOX_DRAFT' });
        expect(resolveTikTokCreatorInfo).not.toHaveBeenCalled();
        expect(await store.list()).toHaveLength(1);
      });

      it('still accepts an old client that omits platformSettings (legacy default)', async () => {
        const { app, store, resolveTikTokCreatorInfo } = disabledApp();
        const { platformSettings: _omitted, ...legacyBody } = directBody();
        await request(app).post('/posts').send(legacyBody).expect(201);
        expect((await store.list())[0].platformSettings?.TIKTOK)
          .toEqual({ publishMode: 'DIRECT_POST', privacyLevel: 'SELF_ONLY' });
        expect(resolveTikTokCreatorInfo).not.toHaveBeenCalled();
      });

      it('keeps replaying a Direct Post accepted before the switch was turned off', async () => {
        const store = createPostStore();
        const queue = createInMemoryPublishQueue();
        const subscriptionStore = createSubscriptionStore();
        vi.spyOn(subscriptionStore, 'getPlan').mockResolvedValue('PRO');
        const userStore = createUserStore();
        const platformPublishStore = createInMemoryPlatformPublishStore();
        const resolveTikTokCreatorInfo = vi.fn(async () => creatorInfo);
        const buildApp = (tikTokDirectPostEnabled: boolean) => {
          const app = express();
          const router = express.Router();
          app.use(express.json());
          registerPostRoutes(router, store, queue, (_request, response, next) => {
            response.locals.authUser = { id: 'seller-plan-window', provider: 'mock', phoneVerified: true };
            next();
          }, userStore, subscriptionStore, platformPublishStore, {
            now: futureNow, allowSubscriptionPlanOverride: false, tikTokDirectPostEnabled,
            resolvePlatformTarget: async () => target, resolveTikTokCreatorInfo
          });
          app.use(router);
          return app;
        };
        const first = await request(buildApp(true)).post('/posts').send(directBody()).expect(201);
        const replay = await request(buildApp(false)).post('/posts').send(directBody()).expect(200);
        expect(replay.body).toMatchObject({ idempotentReplay: true, post: { id: first.body.post.id } });
        expect(resolveTikTokCreatorInfo).toHaveBeenCalledOnce();
        expect(await store.list()).toHaveLength(1);
      });
    });

    it('accepts explicit Direct Post while the switch is on', async () => {
      const { app, store } = directApp({
        resolvePlatformTarget: async () => target, resolveTikTokCreatorInfo: async () => creatorInfo
      });
      await request(app).post('/posts').send(directBody()).expect(201);
      expect(await store.list()).toHaveLength(1);
    });

    it('validates the effective TikTok override instead of the representative shared text', async () => {
      const { app, store } = directApp({
        resolvePlatformTarget: async () => target, resolveTikTokCreatorInfo: async () => creatorInfo
      });
      const body = directBody();
      const response = await request(app).post('/posts').send({ ...body, caption: 'a'.repeat(2201),
        platformSettings: { TIKTOK: { ...body.platformSettings.TIKTOK, caption: 'Short TikTok text' } } }).expect(201);
      expect(response.body.post.platformSettings.TIKTOK.caption).toBe('Short TikTok text');
      const invalid = await request(app).post('/posts').send({ ...body, clientRequestId: 'invalid-override',
        platformSettings: { TIKTOK: { ...body.platformSettings.TIKTOK, caption: 'a'.repeat(2201) } } }).expect(400);
      expect(invalid.body.code).toBe('TIKTOK_CAPTION_TOO_LONG');
      expect(await store.list()).toHaveLength(1);
    });

    it('rejects unavailable creator choices before any post, quota or queue write', async () => {
      const resolveTikTokCreatorInfo = vi.fn(async () => ({ ...creatorInfo, privacyLevelOptions: ['SELF_ONLY' as const] }));
      const { app, store, queue, ensureUser } = directApp({
        resolvePlatformTarget: async () => target, resolveTikTokCreatorInfo
      });
      const create = vi.spyOn(store, 'createWithinMonthlyLimit');
      const enqueue = vi.spyOn(queue, 'enqueue');

      const response = await request(app).post('/posts').send(directBody()).expect(409);

      expect(response.body.code).toBe('TIKTOK_DIRECT_SETTINGS_INVALID');
      expect(resolveTikTokCreatorInfo).toHaveBeenCalledExactlyOnceWith({ userId: 'seller-plan-window', target });
      expect(create).not.toHaveBeenCalled();
      expect(enqueue).not.toHaveBeenCalled();
      expect(ensureUser).not.toHaveBeenCalled();
    });

    it.each(['a'.repeat(2201), '😀'.repeat(1101)])('rejects an excessive Direct caption before creator, quota or queue work', async (caption) => {
      const resolveTikTokCreatorInfo = vi.fn(async () => creatorInfo);
      const { app, store, queue, ensureUser } = directApp({
        resolvePlatformTarget: async () => target, resolveTikTokCreatorInfo
      });
      const create = vi.spyOn(store, 'createWithinMonthlyLimit');
      const enqueue = vi.spyOn(queue, 'enqueue');
      const response = await request(app).post('/posts').send({ ...directBody(), caption }).expect(400);
      expect(response.body.code).toBe('TIKTOK_CAPTION_TOO_LONG');
      expect(resolveTikTokCreatorInfo).not.toHaveBeenCalled();
      expect(create).not.toHaveBeenCalled();
      expect(enqueue).not.toHaveBeenCalled();
      expect(ensureUser).not.toHaveBeenCalled();
    });

    it.each(['a'.repeat(2200), '😀'.repeat(1100)])('allows the exact Direct UTF-16 caption boundary', async (caption) => {
      const { app } = directApp({
        resolvePlatformTarget: async () => target, resolveTikTokCreatorInfo: async () => creatorInfo
      });
      await request(app).post('/posts').send({ ...directBody(), caption }).expect(201);
    });

    it('does not apply the Direct-only caption limit to Inbox or another platform', async () => {
      const { app } = directApp({ resolvePlatformTarget: async () => target });
      await request(app).post('/posts').send({
        ...directBody(), caption: 'a'.repeat(2201),
        platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } }
      }).expect(201);
      await request(app).post('/posts').send({
        caption: 'a'.repeat(2201), videoS3Key: ownedUploadKey('seller-plan-window', 'youtube.mp4'), platforms: ['YOUTUBE_SHORTS']
      }).expect(201);
    });

    it('persists validated choices once and replays accepted intent without another creator lookup', async () => {
      const resolveTikTokCreatorInfo = vi.fn(async () => creatorInfo);
      const { app, store, queue } = directApp({
        resolvePlatformTarget: async () => target, resolveTikTokCreatorInfo
      });
      const enqueue = vi.spyOn(queue, 'enqueue');
      const body = directBody();
      const first = await request(app).post('/posts').send(body).expect(201);
      resolveTikTokCreatorInfo.mockRejectedValueOnce(new Error('provider no longer reachable'));
      const replay = await request(app).post('/posts').send(body).expect(200);

      expect(replay.body.post.id).toBe(first.body.post.id);
      expect(replay.body.idempotentReplay).toBe(true);
      expect(resolveTikTokCreatorInfo).toHaveBeenCalledOnce();
      expect(enqueue).toHaveBeenCalledOnce();
      expect((await store.list())[0]).toMatchObject({ platformSettings: body.platformSettings, platformTargets: { TIKTOK: target } });
      await request(app).post('/posts').send({
        ...body, platformSettings: { TIKTOK: { ...body.platformSettings.TIKTOK, disableComment: true } }
      }).expect(409);
      expect(resolveTikTokCreatorInfo).toHaveBeenCalledOnce();
    });

    it('rejects a stale creator revision before calling the provider', async () => {
      const resolveTikTokCreatorInfo = vi.fn(async () => creatorInfo);
      const { app, store } = directApp({
        resolvePlatformTarget: async () => target, resolveTikTokCreatorInfo
      });
      const body = directBody();
      body.platformSettings.TIKTOK.creatorInfoRevision = 'a'.repeat(64);
      const response = await request(app).post('/posts').send(body).expect(409);
      expect(response.body.code).toBe('TIKTOK_CONNECTION_CHANGED');
      expect(resolveTikTokCreatorInfo).not.toHaveBeenCalled();
      expect(await store.list()).toEqual([]);
    });

    it('rejects an account change while creator info is pending', async () => {
      let currentTarget = target;
      const { app, store, queue } = directApp({
        resolvePlatformTarget: async () => currentTarget,
        resolveTikTokCreatorInfo: async () => {
          currentTarget = { ...target, accountId: 'reconnected-account' };
          return creatorInfo;
        }
      });
      const enqueue = vi.spyOn(queue, 'enqueue');
      const response = await request(app).post('/posts').send(directBody()).expect(409);
      expect(response.body.code).toBe('TIKTOK_CONNECTION_CHANGED');
      expect(await store.list()).toEqual([]);
      expect(enqueue).not.toHaveBeenCalled();
    });

    it('fails closed when creator-info service is not wired', async () => {
      const { app, store } = directApp({ resolvePlatformTarget: async () => target });
      const response = await request(app).post('/posts').send(directBody()).expect(503);
      expect(response.body.code).toBe('TIKTOK_PUBLISHING_UNAVAILABLE');
      expect(await store.list()).toEqual([]);
    });

    it('blocks owner deletion after creator info returns', async () => {
      let checks = 0;
      const { app, store } = directApp({
        resolvePlatformTarget: async () => target,
        resolveTikTokCreatorInfo: async () => creatorInfo,
        assertOwnerActive: async () => {
          if (++checks === 2) throw new ManagedUploadServiceError(409, 'ACCOUNT_DELETION_IN_PROGRESS', 'Account deletion is in progress.');
        }
      });
      const response = await request(app).post('/posts').send(directBody()).expect(409);
      expect(response.body.code).toBe('ACCOUNT_DELETION_IN_PROGRESS');
      expect(await store.list()).toEqual([]);
    });
  });

  const mediaPost = (id: string, createdAt: string, userId = 'seller-preview'): QueuedPost => ({
    id,
    userId,
    caption: id,
    videoS3Key: ownedUploadKey(userId, `${id}.mp4`),
    platforms: ['TIKTOK'],
    status: 'QUEUED',
    createdAt
  });

  const createMediaPreviewApp = (
    posts: QueuedPost[],
    createMediaDownloadUrl = vi.fn(async (key: string): Promise<string | undefined> =>
      `https://private-media.test/${key}?expires=60&signature=test`
    )
  ) => {
    const app = express();
    const router = express.Router();
    const store = { ...createPostStore(), list: vi.fn(async () => posts) };
    registerPostRoutes(
      router,
      store,
      createInMemoryPublishQueue(),
      (_request, response, next) => {
        response.locals.authUser = { id: 'seller-preview', provider: 'mock' };
        next();
      },
      createUserStore(),
      createSubscriptionStore(),
      createInMemoryPlatformPublishStore(),
      { createMediaDownloadUrl }
    );
    app.use(router);
    return { app, store, createMediaDownloadUrl };
  };

  it('keeps default post lists compatible and does not sign preview media', async () => {
    const post = mediaPost('legacy-list', '2026-06-01T00:00:00.000Z');
    const { app, createMediaDownloadUrl } = createMediaPreviewApp([post]);
    const response = await request(app).get('/posts').expect(200);
    expect(response.body.posts).toEqual([{ ...post, platformResults: [] }]);
    expect(createMediaDownloadUrl).not.toHaveBeenCalled();
  });

  it('signs only owned media for the newest requested posts and prefers covers', async () => {
    const oldest = mediaPost('oldest', '2026-06-01T00:00:00.000Z');
    const covered = {
      ...mediaPost('covered', '2026-06-03T00:00:00.000Z'),
      coverImageS3Key: ownedUploadKey('seller-preview', 'cover.jpg'),
      coverFrameTimeMs: 1250
    };
    const video = mediaPost('video', '2026-06-02T00:00:00.000Z');
    const otherOwner = mediaPost('other', '2026-06-04T00:00:00.000Z', 'another-seller');
    const { app, store, createMediaDownloadUrl } = createMediaPreviewApp([
      oldest, covered, video, otherOwner
    ]);
    const response = await request(app).get('/posts?includeMedia=true&limit=2').expect(200);
    expect(store.list).toHaveBeenCalledWith({ userId: 'seller-preview', scheduledOnly: false, limit: 2 });
    expect(response.headers['cache-control']).toBe('private, no-store');
    expect(response.body.posts.map((post: QueuedPost) => post.id)).toEqual(['covered', 'video']);
    expect(response.body.posts[0]).toMatchObject({
      coverImageUrl: expect.stringContaining('cover.jpg?expires=60'),
      coverFrameTimeMs: 1250
    });
    expect(response.body.posts[0]).not.toHaveProperty('videoUrl');
    expect(response.body.posts[1].videoUrl).toContain('video.mp4?expires=60');
    expect(createMediaDownloadUrl.mock.calls.map(([key]) => key).sort()).toEqual([
      covered.coverImageS3Key, video.videoS3Key
    ].sort());
  });

  it('bounds preview signing to fifty rows even without a supplied limit', async () => {
    const posts = Array.from({ length: 52 }, (_, index) =>
      mediaPost(`p-${index}`, new Date(Date.UTC(2026, 5, 1, 0, index)).toISOString())
    );
    for (const query of ['includeMedia=true', 'includeMedia=true&limit=999']) {
      const { app, createMediaDownloadUrl } = createMediaPreviewApp(posts);
      const response = await request(app).get(`/posts?${query}`).expect(200);
      expect(response.body.posts).toHaveLength(50);
      expect(response.body.posts[0].id).toBe('p-51');
      expect(createMediaDownloadUrl).toHaveBeenCalledTimes(50);
      expect(createMediaDownloadUrl).not.toHaveBeenCalledWith(posts[0].videoS3Key);
      expect(createMediaDownloadUrl).not.toHaveBeenCalledWith(posts[1].videoS3Key);
    }
  });

  it('keeps rows when signing fails and never signs foreign or malformed media keys', async () => {
    const foreignKey = {
      ...mediaPost('foreign-key', '2026-06-01T00:00:00.000Z'),
      videoS3Key: ownedUploadKey('another-seller', 'foreign.mp4'),
      coverImageS3Key: 'uploads/seller-preview/../foreign.jpg'
    };
    const deleted = {
      ...mediaPost('deleted', '2026-06-02T00:00:00.000Z'),
      coverImageS3Key: ownedUploadKey('seller-preview', 'deleted.jpg')
    };
    const createMediaDownloadUrl = vi.fn(async (key: string): Promise<string | undefined> => {
      if (key.endsWith('.jpg')) throw new Error('storage unavailable');
      return undefined;
    });
    const { app } = createMediaPreviewApp([foreignKey, deleted], createMediaDownloadUrl);
    const response = await request(app).get('/posts?includeMedia=true').expect(200);
    expect(response.body.posts.map((post: QueuedPost) => post.id)).toEqual(['deleted', 'foreign-key']);
    for (const post of response.body.posts) {
      expect(post).not.toHaveProperty('coverImageUrl');
      expect(post).not.toHaveProperty('videoUrl');
    }
    expect(createMediaDownloadUrl.mock.calls.map(([key]) => key)).toEqual([
      deleted.coverImageS3Key, deleted.videoS3Key
    ]);
  });

  it('ignores unsafe signer URLs while retaining the post and trying its video', async () => {
    const post = {
      ...mediaPost('unsafe', '2026-06-01T00:00:00.000Z'),
      coverImageS3Key: ownedUploadKey('seller-preview', 'cover.jpg')
    };
    const signer = vi.fn(async (key: string): Promise<string | undefined> =>
      key.endsWith('.jpg') ? 'javascript:alert(1)' : 'https://private-media.test/clip.mp4?expires=60'
    );
    const { app } = createMediaPreviewApp([post], signer);
    const response = await request(app).get('/posts?includeMedia=true').expect(200);
    expect(response.body.posts[0]).not.toHaveProperty('coverImageUrl');
    expect(response.body.posts[0].videoUrl).toContain('clip.mp4?expires=60');
  });

  it('returns the post without media when the signer never settles', async () => {
    const signer = vi.fn((_key: string) => new Promise<string | undefined>(() => {}));
    const { app } = createMediaPreviewApp([
      mediaPost('slow-signing', '2026-06-01T00:00:00.000Z')
    ], signer);
    const response = await request(app).get('/posts?includeMedia=true').expect(200);
    expect(response.body.posts[0].id).toBe('slow-signing');
    expect(response.body.posts[0]).not.toHaveProperty('videoUrl');
    expect(signer).toHaveBeenCalledOnce();
  });

  it.each(['0', '-1', '1.5', 'NaN', '2&limit=3'])('rejects invalid post limit %s before signing', async (limit) => {
    const { app, store, createMediaDownloadUrl } = createMediaPreviewApp([]);
    const response = await request(app).get(`/posts?includeMedia=true&limit=${limit}`).expect(400);
    expect(response.body.code).toBe('INVALID_POST_LIMIT');
    expect(store.list).not.toHaveBeenCalled();
    expect(createMediaDownloadUrl).not.toHaveBeenCalled();
  });

  it('lists posts from the in-memory store', async () => {
    const app = createApp();

    const response = await request(app).get('/posts').expect(200);

    expect(response.body).toEqual({
      status: 'ok',
      posts: []
    });
  });

  it('creates a queued post for selected platforms', async () => {
    const app = createApp();

    const createResponse = await request(app)
      .post('/posts')
      .send({
        caption: 'ของดีต้องลอง #ของดีบอกต่อ',
        videoS3Key: ownedUploadKey('local-dev-user', 'demo-video.mp4'),
        platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
        subscriptionPlan: 'PRO',
        scheduledAt: '2026-06-02T10:00:00.000Z'
      })
      .expect(201);

    expect(createResponse.body.post).toMatchObject({
      caption: 'ของดีต้องลอง #ของดีบอกต่อ',
      videoS3Key: ownedUploadKey('local-dev-user', 'demo-video.mp4'),
      platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
      scheduledAt: '2026-06-02T10:00:00.000Z',
      status: 'QUEUED'
    });
    expect(createResponse.body.post.id).toEqual(expect.any(String));
    expect(createResponse.body.post.userId).toBe('local-dev-user');
    expect(createResponse.body.publishJob).toMatchObject({
      queueName: 'publish-posts',
      postId: createResponse.body.post.id,
      platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
      runAt: '2026-06-02T10:00:00.000Z',
      status: 'SCHEDULED'
    });
    expect(createResponse.body.publishJob.id).toEqual(expect.any(String));

    const listResponse = await request(app).get('/posts').expect(200);

    expect(listResponse.body.posts).toEqual([
      { ...createResponse.body.post, platformResults: [] }
    ]);
  });

  it('reports whether the API accepts new social publishing requests', async () => {
    const app = createApp();
    const disabledApp = createApp({
      config: readServerConfig({ SOCIAL_PUBLISHER: 'disabled' })
    });

    const readyResponse = await request(app)
      .get('/publishing/readiness')
      .expect(200)
      .expect({
        status: 'ok',
        acceptingPosts: true,
        platformSettingsVersion: 1
      });
    const disabledResponse = await request(disabledApp)
      .get('/publishing/readiness')
      .expect(503)
      .expect(socialPublishingUnavailableResponse);

    expect(readyResponse.headers['cache-control']).toBe('private, no-store');
    expect(disabledResponse.headers['cache-control']).toBe('private, no-store');
  });

  it('fails before upload-readiness, persistence, quota, or queue side effects when social publishing is disabled', async () => {
    const app = express();
    const router = express.Router();
    const postStore = createPostStore();
    const inMemoryPublishQueue = createInMemoryPublishQueue();
    const publishQueue = {
      ...inMemoryPublishQueue,
      enqueue: vi.fn(inMemoryPublishQueue.enqueue),
      reschedule: vi.fn(inMemoryPublishQueue.reschedule)
    };
    const userStore = createUserStore();
    const subscriptionStore = createSubscriptionStore();
    const ensureUser = vi.spyOn(userStore, 'ensure');
    const readSubscriptionPlan = vi.spyOn(subscriptionStore, 'getPlan');
    const reschedulePost = vi.spyOn(postStore, 'reschedule');
    const assertUploadReady = vi.fn(async () => undefined);
    const authMiddleware = (
      _request: express.Request,
      response: express.Response,
      next: express.NextFunction
    ) => {
      response.locals.authUser = {
        id: 'seller-publishing-disabled',
        provider: 'mock',
        phoneVerified: true,
        subscriptionPlan: 'PRO'
      };
      next();
    };
    app.use(express.json());
    registerPostRoutes(
      router,
      postStore,
      publishQueue,
      authMiddleware,
      userStore,
      subscriptionStore,
      createInMemoryPlatformPublishStore(),
      {
        socialPublishingEnabled: false,
        assertUploadReady
      }
    );
    app.use(router);

    await request(app)
      .get('/publishing/readiness')
      .expect(503)
      .expect(socialPublishingUnavailableResponse);

    await request(app)
      .post('/posts')
      .send({
        caption: 'Must stop before side effects',
        videoS3Key: ownedUploadKey(
          'seller-publishing-disabled',
          'publishing-disabled.mp4'
        ),
        platforms: ['TIKTOK']
      })
      .expect(503)
      .expect(socialPublishingUnavailableResponse);

    await request(app)
      .patch('/posts/not-created')
      .send({ scheduledAt: '2026-06-03T10:00:00.000Z' })
      .expect(503)
      .expect(socialPublishingUnavailableResponse);

    expect(assertUploadReady).not.toHaveBeenCalled();
    expect(readSubscriptionPlan).not.toHaveBeenCalled();
    expect(ensureUser).not.toHaveBeenCalled();
    expect(publishQueue.enqueue).not.toHaveBeenCalled();
    expect(publishQueue.reschedule).not.toHaveBeenCalled();
    expect(reschedulePost).not.toHaveBeenCalled();
    expect(await postStore.list({ userId: 'seller-publishing-disabled' })).toEqual([]);
    expect(await publishQueue.list({ userId: 'seller-publishing-disabled' })).toEqual([]);
  });

  it('redacts internal target and provider ids while exposing delivery outcome', async () => {
    const app = express();
    const router = express.Router();
    const postStore = createPostStore();
    const platformPublishStore = createInMemoryPlatformPublishStore();
    const post = await postStore.create({
      userId: 'seller-redaction',
      caption: 'Internal target evidence',
      videoS3Key: ownedUploadKey('seller-redaction', 'redaction.mp4'),
      platforms: ['TIKTOK'],
      platformTargets: {
        TIKTOK: {
          accountId: 'postpeer-secret-target',
          connectedAt: '2026-05-01T00:00:00.000Z'
        }
      }
    });
    await platformPublishStore.recordResults({
      postId: post.id,
      results: [
        {
          platform: 'TIKTOK',
          status: 'PUBLISHED',
          externalPostId: 'https://tiktok.test/video/1',
          providerPostId: 'postpeer-provider-only',
          deliveryOutcome: 'PRIVATE',
          publishedAt: '2026-06-01T01:00:00.000Z'
        }
      ]
    });
    const authMiddleware = (
      _request: express.Request,
      response: express.Response,
      next: express.NextFunction
    ) => {
      response.locals.authUser = {
        id: 'seller-redaction',
        provider: 'mock',
        phoneVerified: true,
        subscriptionPlan: 'PRO'
      };
      next();
    };
    app.use(express.json());
    registerPostRoutes(
      router,
      postStore,
      createInMemoryPublishQueue(),
      authMiddleware,
      createUserStore(),
      createSubscriptionStore(),
      platformPublishStore,
      { now: futureNow }
    );
    app.use(router);

    const response = await request(app).get('/posts').expect(200);
    expect(response.body.posts[0]).not.toHaveProperty('platformTargets');
    expect(response.body.posts[0].platformResults[0]).not.toHaveProperty(
      'providerPostId'
    );
    expect(response.body.posts[0].platformResults[0]).toMatchObject({
      externalPostId: 'https://tiktok.test/video/1',
      deliveryOutcome: 'PRIVATE'
    });
  });

  it('replays the original target snapshot without rerouting to a reconnected account', async () => {
    const app = express();
    const router = express.Router();
    const postStore = createPostStore();
    const publishQueue = createInMemoryPublishQueue();
    const originalTarget = {
      accountId: 'postpeer-youtube-original',
      externalAccountId: 'channel-original',
      connectedAt: '2026-05-01T10:00:00.000Z'
    };
    let currentTarget = originalTarget;
    const resolvePlatformTarget = vi.fn(async () => currentTarget);
    const authMiddleware = (
      _request: express.Request,
      response: express.Response,
      next: express.NextFunction
    ) => {
      response.locals.authUser = {
        id: 'seller-target-replay',
        provider: 'mock',
        phoneVerified: true,
        subscriptionPlan: 'PRO'
      };
      next();
    };
    app.use(express.json());
    registerPostRoutes(
      router,
      postStore,
      publishQueue,
      authMiddleware,
      createUserStore(),
      createSubscriptionStore(),
      createInMemoryPlatformPublishStore(),
      { resolvePlatformTarget }
    );
    app.use(router);
    const body = {
      clientRequestId: 'stable-target-replay',
      caption: 'Keep the original account',
      videoS3Key: ownedUploadKey('seller-target-replay', 'stable.mp4'),
      platforms: ['YOUTUBE_SHORTS'],
      platformSettings: {
        YOUTUBE_SHORTS: {
          title: 'Keep the original account',
          visibility: 'private',
          madeForKids: false,
          containsSyntheticMedia: false,
          communityGuidelinesCertified: true
        }
      }
    };

    const first = await request(app).post('/posts').send(body).expect(201);
    const targetReadsAfterCreate = resolvePlatformTarget.mock.calls.length;
    currentTarget = {
      accountId: 'postpeer-youtube-reconnected',
      externalAccountId: 'channel-new',
      connectedAt: '2026-05-11T10:00:00.000Z'
    };
    const replay = await request(app).post('/posts').send(body).expect(200);

    expect(replay.body.post.id).toBe(first.body.post.id);
    expect(replay.body.idempotentReplay).toBe(true);
    expect(JSON.stringify(replay.body)).not.toContain(originalTarget.accountId);
    expect(JSON.stringify(replay.body)).not.toContain(currentTarget.accountId);
    expect(resolvePlatformTarget).toHaveBeenCalledTimes(targetReadsAfterCreate);
    expect(
      (await postStore.list({ userId: 'seller-target-replay' }))[0].platformTargets
    ).toEqual({ YOUTUBE_SHORTS: originalTarget });
  });

  it('fails before the durable write when the selected provider target changes during validation', async () => {
    const app = express();
    const router = express.Router();
    const postStore = createPostStore();
    const publishQueue = createInMemoryPublishQueue();
    const userId = 'seller-target-race';
    const resolvePlatformTarget = vi
      .fn()
      .mockResolvedValueOnce({
        accountId: 'postpeer-tiktok-original',
        connectedAt: '2026-05-01T00:00:00.000Z'
      })
      .mockResolvedValueOnce({
        accountId: 'postpeer-tiktok-reconnected',
        connectedAt: '2026-05-02T00:00:00.000Z'
      });
    const authMiddleware = (
      _request: express.Request,
      response: express.Response,
      next: express.NextFunction
    ) => {
      response.locals.authUser = {
        id: userId,
        provider: 'mock',
        phoneVerified: true,
        subscriptionPlan: 'PRO'
      };
      next();
    };
    app.use(express.json());
    registerPostRoutes(
      router,
      postStore,
      publishQueue,
      authMiddleware,
      createUserStore(),
      createSubscriptionStore(),
      createInMemoryPlatformPublishStore(),
      { now: futureNow, resolvePlatformTarget }
    );
    app.use(router);

    await request(app)
      .post('/posts')
      .send({
        clientRequestId: 'target-changed',
        caption: 'Do not reroute',
        videoS3Key: ownedUploadKey(userId, 'target-race.mp4'),
        platforms: ['TIKTOK']
      })
      .expect(409)
      .expect(({ body }) => {
        expect(body.code).toBe('PLATFORM_TARGET_UNAVAILABLE');
      });
    expect(resolvePlatformTarget).toHaveBeenCalledTimes(2);
    expect(await postStore.list({ userId })).toEqual([]);
    expect(await publishQueue.list({ userId })).toEqual([]);
  });

  it('does not upsert a Prisma user before the app-level disabled publishing gate', async () => {
    const userUpsert = vi.fn();
    const app = createApp({
      config: readServerConfig({ SOCIAL_PUBLISHER: 'disabled' }),
      prisma: withOwnerLifecycleFixture({
        user: {
          findUnique: vi.fn(),
          upsert: userUpsert
        }
      }) as never
    });

    await request(app)
      .post('/posts')
      .set('x-postdee-user-id', 'seller-disabled-no-user-write')
      .send({
        caption: 'Must fail before persistence',
        videoS3Key: ownedUploadKey(
          'seller-disabled-no-user-write',
          'disabled.mp4'
        ),
        platforms: ['TIKTOK']
      })
      .expect(503)
      .expect(socialPublishingUnavailableResponse);

    expect(userUpsert).not.toHaveBeenCalled();
  });

  it('still allows a queued post to be canceled when social publishing is disabled', async () => {
    const app = express();
    const router = express.Router();
    const postStore = createPostStore();
    const inMemoryPublishQueue = createInMemoryPublishQueue();
    const publishQueue = {
      ...inMemoryPublishQueue,
      remove: vi.fn(inMemoryPublishQueue.remove)
    };
    const post = await postStore.create({
      userId: 'seller-cancel-disabled',
      caption: 'Cancel while publishing is disabled',
      videoS3Key: ownedUploadKey('seller-cancel-disabled', 'cancel.mp4'),
      platforms: ['TIKTOK'],
      scheduledAt: '2026-06-03T10:00:00.000Z'
    });
    const authMiddleware = (
      _request: express.Request,
      response: express.Response,
      next: express.NextFunction
    ) => {
      response.locals.authUser = {
        id: 'seller-cancel-disabled',
        provider: 'mock',
        phoneVerified: true,
        subscriptionPlan: 'PRO'
      };
      next();
    };

    registerPostRoutes(
      router,
      postStore,
      publishQueue,
      authMiddleware,
      createUserStore(),
      createSubscriptionStore(),
      createInMemoryPlatformPublishStore(),
      { socialPublishingEnabled: false }
    );
    app.use(router);

    await request(app).delete(`/posts/${post.id}`).expect(200).expect({ status: 'ok' });

    expect(await postStore.list({ userId: 'seller-cancel-disabled' })).toEqual([]);
    expect(publishQueue.remove).toHaveBeenCalledWith(post.id);
  });

  it.each([['STARTER', 14], ['PRO', 30], ['BUSINESS', 30]] as const)(
    'enforces the %s rolling %i-day window for create and reschedule', async (plan, days) => {
    const now = new Date('2026-06-01T14:37:12.345Z');
    const { app, userId, store, queue, reschedule, ensureUser } = createPlanScheduleApp(plan, () => now);
    const boundary = new Date(now.getTime() + days * 24 * 60 * 60 * 1000).toISOString();
    const overBoundary = new Date(Date.parse(boundary) + 1).toISOString();
    const baseRequest = {
      caption: 'Post inside scheduling window',
      platforms: ['TIKTOK']
    };

    const accepted = await request(app)
      .post('/posts')
      .send({
        ...baseRequest,
        videoS3Key: ownedUploadKey(userId, 'boundary.mp4'),
        scheduledAt: boundary
      })
      .expect(201);

    await request(app)
      .post('/posts')
      .send({
        ...baseRequest,
        videoS3Key: ownedUploadKey(userId, 'over-boundary.mp4'),
        scheduledAt: overBoundary
      })
      .expect(400)
      .expect({
        status: 'error',
        code: 'SCHEDULE_LIMIT_EXCEEDED',
        message: `Posts can be scheduled up to ${days} days in advance`
      });

    await request(app)
      .patch(`/posts/${accepted.body.post.id}`)
      .send({ scheduledAt: boundary })
      .expect(200);
    reschedule.mockClear();
    const jobsBeforeRejection = await queue.list({ userId });
    await request(app)
      .patch(`/posts/${accepted.body.post.id}`)
      .send({ scheduledAt: overBoundary, subscriptionPlan: 'PRO' })
      .expect(400)
      .expect({
        status: 'error',
        code: 'SCHEDULE_LIMIT_EXCEEDED',
        message: `Posts can be scheduled up to ${days} days in advance`
      });
    expect((await store.list({ userId }))[0].scheduledAt).toBe(boundary);
    expect(await queue.list({ userId })).toEqual(jobsBeforeRejection);
    expect(reschedule).not.toHaveBeenCalled();
    expect(ensureUser).toHaveBeenCalledOnce();
    expect(await store.countMonthlyPostUnits({ userId, now: now.toISOString() })).toBe(1);
  });

  it('normalizes timezone offsets at the Starter fourteen-day boundary', async () => {
    const { app, userId } = createPlanScheduleApp('STARTER', () => new Date('2026-06-01T14:37:12.345Z'));
    const accepted = await request(app).post('/posts').send({
      caption: 'Offset boundary', platforms: ['TIKTOK'],
      videoS3Key: ownedUploadKey(userId, 'offset-boundary.mp4'),
      scheduledAt: '2026-06-15T21:37:12.345+07:00'
    }).expect(201);
    expect(accepted.body.post.scheduledAt).toBe('2026-06-15T14:37:12.345Z');
    await request(app).patch(`/posts/${accepted.body.post.id}`).send({
      scheduledAt: '2026-06-15T21:37:12.346+07:00'
    }).expect(400).expect(({ body }) => {
      expect(body.code).toBe('SCHEDULE_LIMIT_EXCEEDED');
    });
  });

  it.each(['STARTER', 'BASIC'] as const)(
    'rechecks a change from Pro to %s while the new post waits for a platform target', async (plan) => {
    let markLookupStarted!: () => void;
    let releaseLookup!: () => void;
    const lookupStarted = new Promise<void>((resolve) => { markLookupStarted = resolve; });
    const lookupReleased = new Promise<void>((resolve) => { releaseLookup = resolve; });
    const target = { accountId: 'postpeer-plan-window', connectedAt: '2026-05-01T00:00:00.000Z' };
    const resolvePlatformTarget = vi.fn(async () => {
      markLookupStarted();
      await lookupReleased;
      return target;
    });
    const { app, userId, store, queue, getPlan, ensureUser } = createPlanScheduleApp('PRO', futureNow, { resolvePlatformTarget });
    const pending = request(app).post('/posts').send({
      caption: 'Plan changes during account lookup', platforms: ['TIKTOK'],
      videoS3Key: ownedUploadKey(userId, 'plan-race.mp4'),
      scheduledAt: '2026-06-26T00:00:00.000Z'
    }).then((response) => response);
    await lookupStarted;
    getPlan.mockResolvedValue(plan);
    releaseLookup();
    const response = await pending;
    expect(response.status).toBe(plan === 'BASIC' ? 402 : 400);
    expect(response.body.code).toBe(plan === 'BASIC' ? 'PAID_PLAN_REQUIRED' : 'SCHEDULE_LIMIT_EXCEEDED');
    if (plan === 'STARTER') {
      expect(response.body.message).toBe('Posts can be scheduled up to 14 days in advance');
    }
    expect(ensureUser).not.toHaveBeenCalled();
    expect(await store.list({ userId })).toEqual([]);
    expect(await queue.list({ userId })).toEqual([]);
    expect(await store.countMonthlyPostUnits({ userId, now: futureNow().toISOString() })).toBe(0);
  });

  it('keeps a concurrent accepted intent replayable if the plan changes during its first target lookup', async () => {
    let markLookupStarted!: () => void;
    let releaseLookup!: () => void;
    const lookupStarted = new Promise<void>((resolve) => { markLookupStarted = resolve; });
    const lookupReleased = new Promise<void>((resolve) => { releaseLookup = resolve; });
    const target = { accountId: 'postpeer-replay-window', connectedAt: '2026-05-01T00:00:00.000Z' };
    const resolvePlatformTarget = vi.fn(async () => target).mockImplementationOnce(async () => {
      markLookupStarted();
      await lookupReleased;
      return target;
    });
    const { app, userId, store, queue, getPlan } = createPlanScheduleApp('PRO', futureNow, { resolvePlatformTarget });
    const body = { clientRequestId: 'concurrent-accepted-window', caption: 'Concurrent accepted intent',
      platforms: ['TIKTOK'], videoS3Key: ownedUploadKey(userId, 'concurrent-window.mp4'),
      scheduledAt: '2026-06-26T00:00:00.000Z' };
    const pending = request(app).post('/posts').send(body).then((response) => response);
    await lookupStarted;
    const accepted = await request(app).post('/posts').send(body).expect(201);
    getPlan.mockResolvedValue('STARTER');
    releaseLookup();
    const response = await pending;
    expect(response.status).toBe(200);
    expect(response.body.idempotentReplay).toBe(true);
    expect(response.body.post.id).toBe(accepted.body.post.id);
    expect(await store.list({ userId })).toHaveLength(1);
    expect(await queue.list({ userId })).toHaveLength(1);
    expect(await store.countMonthlyPostUnits({ userId, now: futureNow().toISOString() })).toBe(1);
  });

  it('fails closed and releases the creation lock if the plan recheck cannot be read', async () => {
    const { app, userId, store, queue, getPlan, ensureUser } = createPlanScheduleApp('PRO');
    getPlan.mockResolvedValueOnce('PRO').mockRejectedValueOnce(new Error('Subscription unavailable'));
    const body = { clientRequestId: 'plan-recheck-failure', caption: 'Plan check unavailable',
      platforms: ['TIKTOK'], videoS3Key: ownedUploadKey(userId, 'unavailable.mp4'),
      scheduledAt: '2026-06-02T00:00:00.000Z' };
    await request(app).post('/posts').send(body).expect(500);
    expect(ensureUser).not.toHaveBeenCalled();
    expect(await store.list({ userId })).toEqual([]);
    expect(await queue.list({ userId })).toEqual([]);
    await request(app).post('/posts').send(body).expect(201);
  });

  it.each(['STARTER', 'BASIC'] as const)(
    'replays an accepted twenty-day schedule after changing to %s without new quota', async (plan) => {
    let currentNow = futureNow();
    const { app, userId, store, queue, getPlan, ensureUser } = createPlanScheduleApp('PRO', () => currentNow);
    const body = {
      clientRequestId: 'accepted-before-plan-change', caption: 'Accepted schedule',
      videoS3Key: ownedUploadKey(userId, 'accepted.mp4'), platforms: ['TIKTOK'],
      scheduledAt: '2026-06-21T00:00:00.000Z'
    };
    const accepted = await request(app).post('/posts').send(body).expect(201);
    await queue.remove(accepted.body.post.id);
    getPlan.mockResolvedValue(plan).mockClear();
    ensureUser.mockClear();
    currentNow = new Date('2026-06-22T00:00:00.000Z');
    const replayed = await request(app).post('/posts').send(body).expect(200);
    expect(replayed.body.idempotentReplay).toBe(true);
    expect(replayed.body.post.id).toBe(accepted.body.post.id);
    expect(replayed.body.post.scheduledAt).toBe(body.scheduledAt);
    expect(getPlan).not.toHaveBeenCalled();
    expect(ensureUser).not.toHaveBeenCalled();
    expect(await store.list({ userId })).toHaveLength(1);
    expect(await store.countMonthlyPostUnits({ userId, now: currentNow.toISOString() })).toBe(1);
    expect(await queue.list({ userId })).toHaveLength(1);
  });

  it('keeps an accepted schedule after paid-plan expiry and still publishes it when due', async () => {
    let currentNow = futureNow();
    const fixture = createPlanScheduleApp('PRO', () => currentNow);
    const { app, userId, store, queue, getPlan, subscriptionStore, reschedule, platformPublishStore } = fixture;
    const accepted = await request(app).post('/posts').send({
      caption: 'Accepted before expiry', platforms: ['TIKTOK'],
      videoS3Key: ownedUploadKey(userId, 'before-expiry.mp4'),
      scheduledAt: '2026-06-21T00:00:00.000Z'
    }).expect(201);
    getPlan.mockRestore();
    await subscriptionStore.activatePlan({ id: userId, provider: 'mock' }, 'PRO', {
      currentPeriodEnd: '2000-01-01T00:00:00.000Z'
    });
    const jobsBeforeRejection = await queue.list({ userId });
    await request(app).patch(`/posts/${accepted.body.post.id}`).send({
      scheduledAt: '2026-06-02T00:00:00.000Z'
    }).expect(402).expect({
      status: 'error', code: 'PAID_PLAN_REQUIRED',
      message: 'Cloud Scheduling requires the Starter or Pro plan'
    });
    expect(reschedule).not.toHaveBeenCalled();
    expect(await queue.list({ userId })).toEqual(jobsBeforeRejection);
    const list = await request(app).get('/posts?scheduled=true').expect(200);
    expect(list.body.posts[0].scheduledAt).toBe('2026-06-21T00:00:00.000Z');
    const scheduler = createPublishScheduler({ postStore: store, platformPublishStore,
      now: () => currentNow.toISOString() });
    await scheduler.runOnce();
    expect((await store.list({ userId }))[0].status).toBe('QUEUED');
    currentNow = new Date('2026-06-21T00:00:00.000Z');
    await scheduler.runOnce();
    expect((await store.list({ userId }))[0].status).toBe('PUBLISHED');
  });

  it('fails closed without changing the post or queue when the current plan cannot be read', async () => {
    const { app, userId, store, queue, getPlan, reschedule } = createPlanScheduleApp('PRO');
    const post = await store.create({ userId, caption: 'Existing queue', platforms: ['TIKTOK'],
      videoS3Key: ownedUploadKey(userId, 'plan-read.mp4'), scheduledAt: '2026-06-21T00:00:00.000Z' });
    await queue.enqueue(post);
    const jobsBeforeRejection = await queue.list({ userId });
    getPlan.mockRejectedValueOnce(new Error('Subscription unavailable'));
    await request(app).patch(`/posts/${post.id}`).send({ scheduledAt: '2026-06-02T00:00:00.000Z' }).expect(500);
    expect(post.scheduledAt).toBe('2026-06-21T00:00:00.000Z');
    expect(await queue.list({ userId })).toEqual(jobsBeforeRejection);
    expect(reschedule).not.toHaveBeenCalled();
    await request(app).patch(`/posts/${post.id}`).send({ scheduledAt: '2026-06-02T00:00:00.000Z' }).expect(200);
  });

  it('does not read a plan or mutate a different owner post when rescheduling', async () => {
    const { app, store, getPlan, reschedule } = createPlanScheduleApp('BASIC');
    const post = await store.create({ userId: 'other-owner', caption: 'Other owner', platforms: ['TIKTOK'],
      videoS3Key: ownedUploadKey('other-owner', 'private.mp4'), scheduledAt: '2026-06-21T00:00:00.000Z' });
    await request(app).patch(`/posts/${post.id}`).send({ scheduledAt: '2026-06-02T00:00:00.000Z' }).expect(404);
    expect(getPlan).not.toHaveBeenCalled();
    expect(reschedule).not.toHaveBeenCalled();
    expect(post.scheduledAt).toBe('2026-06-21T00:00:00.000Z');
  });

  it('rolls back to a grandfathered twenty-day schedule if a new Starter reschedule cannot reach the queue', async () => {
    const { app, userId, store, queue, reschedule } = createPlanScheduleApp('STARTER');
    const post = await store.create({ userId, caption: 'Grandfathered queue', platforms: ['TIKTOK'],
      videoS3Key: ownedUploadKey(userId, 'rollback.mp4'), scheduledAt: '2026-06-21T00:00:00.000Z' });
    await queue.enqueue(post);
    const jobsBeforeRejection = await queue.list({ userId });
    const log = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    reschedule.mockRejectedValueOnce(new Error('Queue unavailable'));
    try {
      await request(app).patch(`/posts/${post.id}`).send({ scheduledAt: '2026-06-15T00:00:00.000Z' }).expect(503);
      expect(post.scheduledAt).toBe('2026-06-21T00:00:00.000Z');
      expect(await queue.list({ userId })).toEqual(jobsBeforeRejection);
    } finally {
      log.mockRestore();
    }
  });

  it('rejects invalid and past schedules instead of publishing immediately', async () => {
    const app = createApp({ now: () => new Date('2026-06-10T10:00:00.000Z') });
    const baseRequest = {
      caption: 'Schedule must be valid and future',
      platforms: ['TIKTOK'],
      subscriptionPlan: 'PRO'
    };

    await request(app)
      .post('/posts')
      .send({
        ...baseRequest,
        videoS3Key: ownedUploadKey('local-dev-user', 'invalid-schedule.mp4'),
        scheduledAt: 'not-a-date'
      })
      .expect(400)
      .expect({
        status: 'error',
        message: 'scheduledAt must be a valid ISO date'
      });

    await request(app)
      .post('/posts')
      .send({
        ...baseRequest,
        videoS3Key: ownedUploadKey('local-dev-user', 'past-schedule.mp4'),
        scheduledAt: '2026-06-10T10:00:00.000Z'
      })
      .expect(400)
      .expect({
        status: 'error',
        code: 'SCHEDULE_MUST_BE_FUTURE',
        message: 'scheduledAt must be in the future'
      });
  });

  it.each([
    ['an impossible calendar date', '2026-02-30T10:00:00.000Z'],
    ['a timestamp without a timezone', '2026-06-15T10:00:00'],
    ['a date-only value', '2026-06-15'],
    ['a space-separated timestamp', '2026-06-15 10:00:00Z']
  ])('rejects %s for create and reschedule', async (_label, scheduledAt) => {
    const app = createApp({ now: () => new Date('2026-06-01T00:00:00.000Z') });
    const postId = await createScheduledPost(app);

    await request(app)
      .post('/posts')
      .send({
        caption: 'Strict timestamp create',
        videoS3Key: ownedUploadKey('local-dev-user', 'strict-create.mp4'),
        platforms: ['TIKTOK'],
        subscriptionPlan: 'PRO',
        scheduledAt
      })
      .expect(400)
      .expect({
        status: 'error',
        message: 'scheduledAt must be a valid ISO date'
      });

    await request(app)
      .patch(`/posts/${postId}`)
      .send({ scheduledAt })
      .expect(400)
      .expect({
        status: 'error',
        message: 'scheduledAt must be a valid ISO date'
      });
  });

  it('accepts timezone offsets and valid leap dates, then normalizes them to UTC', async () => {
    const app = createApp({ now: () => new Date('2028-02-01T00:00:00.000Z') });

    const createResponse = await request(app)
      .post('/posts')
      .send({
        caption: 'Valid offset schedule',
        videoS3Key: ownedUploadKey('local-dev-user', 'offset.mp4'),
        platforms: ['TIKTOK'],
        subscriptionPlan: 'PRO',
        scheduledAt: '2028-02-29T10:30:45.125+07:00'
      })
      .expect(201);

    expect(createResponse.body.post.scheduledAt).toBe(
      '2028-02-29T03:30:45.125Z'
    );

    await request(app)
      .patch(`/posts/${createResponse.body.post.id}`)
      .set('x-postdee-subscription-plan', 'PRO')
      .send({ scheduledAt: '2028-02-29T11:30:45+07:00' })
      .expect(200)
      .expect(({ body }) => {
        expect(body.post.scheduledAt).toBe('2028-02-29T04:30:45.000Z');
      });
  });

  it('deduplicates platforms before quota accounting, storage, and queueing', async () => {
    const app = createApp();
    const userId = 'seller-platform-dedupe';

    const response = await request(app)
      .post('/posts')
      .set('x-postdee-user-id', userId)
      .set('x-postdee-phone-verified', 'true')
      .send({
        caption: 'Unique platforms only',
        videoS3Key: ownedUploadKey(userId, 'dedupe.mp4'),
        platforms: ['TIKTOK', 'TIKTOK', 'YOUTUBE_SHORTS']
      })
      .expect(201);

    expect(response.body.post.platforms).toEqual(['TIKTOK', 'YOUTUBE_SHORTS']);
    expect(response.body.publishJob.platforms).toEqual(['TIKTOK', 'YOUTUBE_SHORTS']);
  });

  it('rejects duplicate platforms for an idempotent request without persistence', async () => {
    const app = createApp();
    const userId = 'seller-idempotent-duplicates';

    await request(app)
      .post('/posts')
      .set('x-postdee-user-id', userId)
      .set('x-postdee-phone-verified', 'true')
      .send({
        clientRequestId: 'duplicate-platforms',
        caption: 'Must reject ambiguous intent',
        videoS3Key: ownedUploadKey(userId, 'duplicate.mp4'),
        platforms: ['TIKTOK', 'TIKTOK']
      })
      .expect(400)
      .expect(({ body }) => {
        expect(body.code).toBe('INVALID_PLATFORMS');
      });

    await request(app)
      .get('/posts')
      .set('x-postdee-user-id', userId)
      .expect(200)
      .expect({ status: 'ok', posts: [] });
  });

  it('atomically enforces monthly post-unit quota for concurrent requests', async () => {
    const app = createApp();
    const userId = 'seller-concurrent-quota';
    const createTwoUnitPost = (suffix: string) =>
      request(app)
        .post('/posts')
        .set('x-postdee-user-id', userId)
        .set('x-postdee-phone-verified', 'true')
        .send({
          caption: `Concurrent post ${suffix}`,
          videoS3Key: ownedUploadKey(userId, `concurrent-${suffix}.mp4`),
          platforms: ['TIKTOK', 'YOUTUBE_SHORTS']
        });

    const responses = await Promise.all([createTwoUnitPost('a'), createTwoUnitPost('b')]);

    expect(responses.map((response) => response.status).sort()).toEqual([201, 402]);
    const listResponse = await request(app)
      .get('/posts')
      .set('x-postdee-user-id', userId)
      .expect(200);
    expect(listResponse.body.posts).toHaveLength(1);
  });

  it('serializes concurrent requests with the same client request id', async () => {
    const app = express();
    const router = express.Router();
    const postStore = createPostStore();
    const inMemoryQueue = createInMemoryPublishQueue();
    const publishQueue = {
      ...inMemoryQueue,
      enqueue: vi.fn(inMemoryQueue.enqueue),
      ensureEnqueued: vi.fn(inMemoryQueue.ensureEnqueued)
    };
    const userId = 'seller-concurrent-idempotent';
    const authMiddleware = (
      _request: express.Request,
      response: express.Response,
      next: express.NextFunction
    ) => {
      response.locals.authUser = {
        id: userId,
        provider: 'mock',
        phoneVerified: true,
        subscriptionPlan: 'PRO'
      };
      next();
    };
    app.use(express.json());
    registerPostRoutes(
      router,
      postStore,
      publishQueue,
      authMiddleware,
      createUserStore(),
      createSubscriptionStore(),
      createInMemoryPlatformPublishStore(),
      { now: futureNow }
    );
    app.use(router);
    const body = {
      clientRequestId: 'same-concurrent-request',
      caption: 'Exactly one post',
      videoS3Key: ownedUploadKey(userId, 'same.mp4'),
      platforms: ['TIKTOK']
    };

    const responses = await Promise.all([
      request(app).post('/posts').send(body),
      request(app).post('/posts').send(body)
    ]);

    expect(responses.map(({ status }) => status).sort()).toEqual([200, 201]);
    expect(responses[0].body.post.id).toBe(responses[1].body.post.id);
    expect(await postStore.list({ userId })).toHaveLength(1);
    expect(await inMemoryQueue.list({ userId })).toHaveLength(1);
    expect(publishQueue.enqueue).toHaveBeenCalledOnce();
  });

  it('replays identical media after reupload but rejects replacement video or cover without another quota charge', async () => {
    const app = createApp();
    const userId = 'seller-stable-media';
    const body = {
      clientRequestId: 'stable-media', caption: 'Same settings',
      videoS3Key: ownedUploadKey(userId, 'clip.mp4', 'first'),
      coverImageS3Key: ownedUploadKey(userId, 'cover.jpg', 'first-cover'),
      mediaContentFingerprint: 'a'.repeat(64), platforms: ['TIKTOK']
    };
    const first = await request(app).post('/posts').set('x-postdee-user-id', userId)
      .set('x-postdee-phone-verified', 'true').send(body).expect(201);
    const replay = await request(app).post('/posts').set('x-postdee-user-id', userId)
      .send({ ...body, videoS3Key: ownedUploadKey(userId, 'clip.mp4', 'retry'),
        coverImageS3Key: ownedUploadKey(userId, 'cover.jpg', 'retry-cover') }).expect(200);
    expect(replay.body.idempotentReplay).toBe(true);
    expect(replay.body.post.id).toBe(first.body.post.id);
    for (const changed of [
      { mediaContentFingerprint: 'b'.repeat(64), videoS3Key: ownedUploadKey(userId, 'new.mp4') },
      { mediaContentFingerprint: 'c'.repeat(64), coverImageS3Key: ownedUploadKey(userId, 'new.jpg') }
    ]) {
      await request(app).post('/posts').set('x-postdee-user-id', userId)
        .send({ ...body, ...changed }).expect(409)
        .expect(({ body }) => expect(body.code).toBe('IDEMPOTENCY_KEY_REUSED'));
    }
    await request(app).get('/posts').set('x-postdee-user-id', userId).expect(200)
      .expect(({ body }) => expect(body.posts).toHaveLength(1));
  });

  it('rejects an invalid content fingerprint even when the request ID already exists', async () => {
    const app = createApp();
    const body = { clientRequestId: 'bad-fingerprint', caption: 'Original',
      videoS3Key: ownedUploadKey('local-dev-user', 'clip.mp4'), platforms: ['TIKTOK'], subscriptionPlan: 'PRO' };
    await request(app).post('/posts').send(body).expect(201);
    await request(app).post('/posts').send({ ...body, mediaContentFingerprint: 'not-a-sha256' }).expect(400)
      .expect(({ body }) => expect(body.code).toBe('INVALID_MEDIA_CONTENT_FINGERPRINT'));
  });

  it('stores and queues cover metadata only after both uploads are ready', async () => {
    const app = express();
    const router = express.Router();
    const postStore = createPostStore();
    const publishQueue = createInMemoryPublishQueue();
    const assertUploadReady = vi.fn(async () => undefined);
    const assertCoverUploadReady = vi.fn(async () => undefined);
    const videoS3Key = ownedUploadKey('seller-cover', 'clip.mp4', 'video');
    const coverImageS3Key = ownedUploadKey(
      'seller-cover',
      'cover.jpg',
      'cover'
    );
    const authMiddleware = (
      _request: express.Request,
      response: express.Response,
      next: express.NextFunction
    ) => {
      response.locals.authUser = {
        id: 'seller-cover',
        provider: 'mock',
        phoneVerified: true,
        subscriptionPlan: 'PRO'
      };
      next();
    };

    app.use(express.json());
    registerPostRoutes(
      router,
      postStore,
      publishQueue,
      authMiddleware,
      createUserStore(),
      createSubscriptionStore(),
      createInMemoryPlatformPublishStore(),
      { assertUploadReady, assertCoverUploadReady }
    );
    app.use(router);

    const response = await request(app)
      .post('/posts')
      .send({
        caption: 'Cover-ready post',
        videoS3Key,
        coverImageS3Key,
        coverFrameTimeMs: 0,
        platforms: ['TIKTOK', 'INSTAGRAM_REELS']
      })
      .expect(201);

    expect(response.body.post).toMatchObject({
      videoS3Key,
      coverImageS3Key,
      coverFrameTimeMs: 0
    });
    expect(response.body.publishJob).toMatchObject({
      coverImageS3Key,
      coverFrameTimeMs: 0
    });
    expect(assertUploadReady).toHaveBeenCalledWith('seller-cover', videoS3Key);
    expect(assertCoverUploadReady).toHaveBeenCalledWith(
      'seller-cover',
      coverImageS3Key
    );
  });

  it('rejects malformed or foreign cover metadata', async () => {
    const app = createApp();
    const baseRequest = {
      caption: 'Invalid cover',
      videoS3Key: ownedUploadKey('seller-a', 'clip.mp4'),
      platforms: ['INSTAGRAM_REELS'],
      subscriptionPlan: 'PRO'
    };

    for (const invalidFields of [
      { coverImageS3Key: '' },
      { coverImageS3Key: 123 },
      { coverFrameTimeMs: -1 },
      { coverFrameTimeMs: 1.5 },
      { coverFrameTimeMs: '1000' },
      { coverFrameTimeMs: 2_147_483_648 }
    ]) {
      await request(app)
        .post('/posts')
        .set('x-postdee-user-id', 'seller-a')
        .send({ ...baseRequest, ...invalidFields })
        .expect(400);
    }

    await request(app)
      .post('/posts')
      .set('x-postdee-user-id', 'seller-a')
      .send({
        ...baseRequest,
        coverImageS3Key: ownedUploadKey('seller-b', 'cover.jpg'),
        coverFrameTimeMs: 1_000
      })
      .expect(403)
      .expect({
        status: 'error',
        message: 'Selected cover does not belong to the authenticated user'
      });
  });

  it('rejects post creation with media owned by another user', async () => {
    const app = createApp();

    const response = await request(app)
      .post('/posts')
      .set('x-postdee-user-id', 'seller-a')
      .set('x-postdee-subscription-plan', 'PRO')
      .send({
        caption: 'Do not publish another seller media',
        videoS3Key: ownedUploadKey('seller-b', 'other-seller.mp4'),
        platforms: ['TIKTOK']
      })
      .expect(403);

    expect(response.body).toEqual({
      status: 'error',
      message: 'Selected media does not belong to the authenticated user'
    });
  });

  it('returns per-platform results only for posts owned by the authenticated user', async () => {
    const app = express();
    const router = express.Router();
    const postStore = createPostStore();
    const ownedPost = await postStore.create({
      userId: 'seller-a',
      caption: 'Owned clip',
      videoS3Key: ownedUploadKey('seller-a', 'owned.mp4'),
      platforms: ['TIKTOK', 'YOUTUBE_SHORTS']
    });
    const foreignPost = await postStore.create({
      userId: 'seller-b',
      caption: 'Foreign clip',
      videoS3Key: ownedUploadKey('seller-b', 'foreign.mp4'),
      platforms: ['FACEBOOK_REELS']
    });
    const listForPostIds = vi.fn(async () => [
      {
        postId: ownedPost.id,
        platform: 'TIKTOK' as const,
        status: 'PUBLISHED' as const,
        externalPostId: 'https://tiktok.test/owned',
        publishedAt: '2026-06-02T10:00:00.000Z',
        views: 0,
        likes: 0
      },
      {
        postId: foreignPost.id,
        platform: 'FACEBOOK_REELS' as const,
        status: 'FAILED' as const,
        errorMessage: 'Must not leak',
        views: 0,
        likes: 0
      }
    ]);
    const authMiddleware = (
      _request: express.Request,
      response: express.Response,
      next: express.NextFunction
    ) => {
      response.locals.authUser = {
        id: 'seller-a',
        provider: 'mock',
        phoneVerified: true,
        subscriptionPlan: 'PRO'
      };
      next();
    };

    registerPostRoutes(
      router,
      postStore,
      createInMemoryPublishQueue(),
      authMiddleware,
      createUserStore(),
      createSubscriptionStore(),
      { recordResults: vi.fn(async () => []), listForPostIds }
    );
    app.use(router);

    const response = await request(app).get('/posts').expect(200);

    expect(listForPostIds).toHaveBeenCalledWith([ownedPost.id]);
    expect(response.body.posts).toEqual([
      {
        ...ownedPost,
        platformResults: [
          {
            postId: ownedPost.id,
            platform: 'TIKTOK',
            status: 'PUBLISHED',
            externalPostId: 'https://tiktok.test/owned',
            publishedAt: '2026-06-02T10:00:00.000Z',
            views: 0,
            likes: 0
          }
        ]
      }
    ]);
  });

  it('does not queue a post until a managed upload is completed', async () => {
    const app = express();
    const router = express.Router();
    const postStore = createPostStore();
    const publishQueue = createInMemoryPublishQueue();
    const authMiddleware = (
      _request: express.Request,
      response: express.Response,
      next: express.NextFunction
    ) => {
      response.locals.authUser = {
        id: 'seller-uploading',
        provider: 'mock',
        phoneVerified: true,
        subscriptionPlan: 'PRO'
      };
      next();
    };

    app.use(express.json());
    registerPostRoutes(
      router,
      postStore,
      publishQueue,
      authMiddleware,
      createUserStore(),
      createSubscriptionStore(),
      createInMemoryPlatformPublishStore(),
      {
        assertUploadReady: vi.fn(async () => {
          throw new ManagedUploadServiceError(
            409,
            'UPLOAD_NOT_READY',
            'Wait for the upload to finish before creating a post.'
          );
        })
      }
    );
    app.use(router);

    await request(app)
      .post('/posts')
      .send({
        caption: 'Do not queue incomplete media',
        videoS3Key: ownedUploadKey('seller-uploading', 'uploading.mp4'),
        platforms: ['TIKTOK']
      })
      .expect(409)
      .expect(({ body }) => {
        expect(body.code).toBe('UPLOAD_NOT_READY');
      });

    expect(await postStore.list({ userId: 'seller-uploading' })).toEqual([]);
  });

  it('does not leave a queued post behind when publish queue enqueue fails', async () => {
    const app = express();
    const router = express.Router();
    const postStore = createPostStore();
    const publishQueue = {
      ...createInMemoryPublishQueue(),
      enqueue: vi.fn(async () => {
        throw new Error('redis down');
      })
    };
    const authMiddleware = (_request: express.Request, response: express.Response, next: express.NextFunction) => {
      response.locals.authUser = {
        id: 'seller-queue-down',
        provider: 'mock',
        phoneVerified: true,
        subscriptionPlan: 'PRO'
      };
      next();
    };

    app.use(express.json());
    registerPostRoutes(
      router,
      postStore,
      publishQueue,
      authMiddleware,
      createUserStore(),
      createSubscriptionStore(),
      createInMemoryPlatformPublishStore(),
      { now: futureNow }
    );
    app.use(router);

    const response = await request(app)
      .post('/posts')
      .send({
        caption: 'Queue should fail after post create',
        videoS3Key: ownedUploadKey('seller-queue-down', 'queue-down.mp4'),
        platforms: ['TIKTOK'],
        scheduledAt: '2026-06-02T10:00:00.000Z'
      })
      .expect(503);

    expect(response.body).toEqual({
      status: 'error',
      code: 'PUBLISH_QUEUE_UNAVAILABLE',
      message: 'Publish queue is temporarily unavailable. Please try again.'
    });
    expect(await postStore.list({ userId: 'seller-queue-down' })).toEqual([]);
  });

  it('keeps an idempotent post and repairs its missing queue job on retry', async () => {
    const app = express();
    const router = express.Router();
    const postStore = createPostStore();
    const inMemoryQueue = createInMemoryPublishQueue();
    const enqueue = vi
      .fn(inMemoryQueue.enqueue)
      .mockRejectedValueOnce(new Error('redis down'));
    const publishQueue = { ...inMemoryQueue, enqueue };
    const userId = 'seller-queue-repair';
    const authMiddleware = (
      _request: express.Request,
      response: express.Response,
      next: express.NextFunction
    ) => {
      response.locals.authUser = {
        id: userId,
        provider: 'mock',
        phoneVerified: true,
        subscriptionPlan: 'PRO'
      };
      next();
    };
    app.use(express.json());
    registerPostRoutes(
      router,
      postStore,
      publishQueue,
      authMiddleware,
      createUserStore(),
      createSubscriptionStore(),
      createInMemoryPlatformPublishStore(),
      { now: futureNow }
    );
    app.use(router);
    const body = {
      clientRequestId: 'repair-on-retry',
      caption: 'Durable create before queue repair',
      videoS3Key: ownedUploadKey(userId, 'repair.mp4'),
      platforms: ['TIKTOK']
    };

    await request(app).post('/posts').send(body).expect(503);
    expect(await postStore.list({ userId })).toHaveLength(1);

    const replay = await request(app).post('/posts').send(body).expect(200);
    expect(replay.body.idempotentReplay).toBe(true);
    expect(await postStore.list({ userId })).toHaveLength(1);
    expect(await inMemoryQueue.list({ userId })).toHaveLength(1);

    const [committedPost] = await postStore.list({ userId });
    await postStore.updateStatus({ postId: committedPost.id, status: 'FAILED' });
    await request(app)
      .post('/posts')
      .send(body)
      .expect(409)
      .expect(({ body: responseBody }) => {
        expect(responseBody.code).toBe('IDEMPOTENT_POST_FAILED');
        expect(responseBody.postId).toBe(committedPost.id);
      });
  });

  it('never rolls back a shared committed row when another instance repairs its queue job', async () => {
    const postStore = createPostStore();
    const inMemoryPublishQueue = createInMemoryPublishQueue();
    let rejectFirstEnqueue!: (error: Error) => void;
    let markFirstEnqueueStarted!: () => void;
    const firstEnqueueStarted = new Promise<void>((resolve) => {
      markFirstEnqueueStarted = resolve;
    });
    let enqueueCalls = 0;
    const remove = vi.fn(inMemoryPublishQueue.remove);
    const publishQueue = {
      ...inMemoryPublishQueue,
      remove,
      enqueue: vi.fn((post: QueuedPost) => {
        enqueueCalls += 1;
        if (enqueueCalls === 1) {
          markFirstEnqueueStarted();
          return new Promise<Awaited<ReturnType<typeof inMemoryPublishQueue.enqueue>>>(
            (_resolve, reject) => {
              rejectFirstEnqueue = reject;
            }
          );
        }
        return inMemoryPublishQueue.enqueue(post);
      })
    };
    const userId = 'seller-cross-instance';
    const authMiddleware = (
      _request: express.Request,
      response: express.Response,
      next: express.NextFunction
    ) => {
      response.locals.authUser = {
        id: userId,
        provider: 'mock',
        phoneVerified: true,
        subscriptionPlan: 'PRO'
      };
      next();
    };
    const buildInstance = () => {
      const app = express();
      const router = express.Router();
      app.use(express.json());
      registerPostRoutes(
        router,
        postStore,
        publishQueue,
        authMiddleware,
        createUserStore(),
        createSubscriptionStore(),
        createInMemoryPlatformPublishStore()
      );
      app.use(router);
      return app;
    };
    const body = {
      clientRequestId: 'draft-cross-instance',
      caption: 'One durable post',
      videoS3Key: ownedUploadKey(userId, 'cross-instance.mp4'),
      platforms: ['TIKTOK']
    };

    const firstResponse = request(buildInstance())
      .post('/posts')
      .send(body)
      .then((response) => response);
    await firstEnqueueStarted;
    const repairedResponse = await request(buildInstance())
      .post('/posts')
      .send(body)
      .expect(200);
    rejectFirstEnqueue(new Error('first instance lost Redis'));

    expect((await firstResponse).status).toBe(503);
    expect(repairedResponse.body.idempotentReplay).toBe(true);
    expect(await postStore.list({ userId })).toHaveLength(1);
    expect(await publishQueue.list({ userId })).toHaveLength(1);
    expect(remove).not.toHaveBeenCalled();
  });

  it('keeps the original schedule when publish queue reschedule fails', async () => {
    const app = express();
    const router = express.Router();
    const postStore = createPostStore();
    const publishQueue = {
      ...createInMemoryPublishQueue(),
      reschedule: vi.fn(async () => {
        throw new Error('redis down');
      })
    };
    const authMiddleware = (_request: express.Request, response: express.Response, next: express.NextFunction) => {
      response.locals.authUser = {
        id: 'seller-reschedule-down',
        provider: 'mock',
        phoneVerified: true,
        subscriptionPlan: 'PRO'
      };
      next();
    };
    const originalRunAt = '2026-06-02T10:00:00.000Z';
    const post = await postStore.create({
      userId: 'seller-reschedule-down',
      caption: 'Original schedule',
      videoS3Key: ownedUploadKey('seller-reschedule-down', 'original.mp4'),
      platforms: ['TIKTOK'],
      scheduledAt: originalRunAt
    });

    app.use(express.json());
    registerPostRoutes(
      router,
      postStore,
      publishQueue,
      authMiddleware,
      createUserStore(),
      createSubscriptionStore(),
      createInMemoryPlatformPublishStore(),
      { now: futureNow }
    );
    app.use(router);

    const response = await request(app)
      .patch(`/posts/${post.id}`)
      .send({ scheduledAt: '2026-06-03T10:00:00.000Z' })
      .expect(503);

    expect(response.body).toEqual({
      status: 'error',
      code: 'PUBLISH_QUEUE_UNAVAILABLE',
      message: 'Publish queue is temporarily unavailable. Please try again.'
    });

    const [storedPost] = await postStore.list({ userId: 'seller-reschedule-down' });
    expect(storedPost.scheduledAt).toBe(originalRunAt);
  });

  it('rejects request-body subscription plan overrides in production', async () => {
    const app = createApp({
      config: {
        ...readServerConfig({}),
        nodeEnv: 'production'
      }
    });

    const response = await request(app)
      .post('/posts')
      .set('x-postdee-phone-verified', 'true')
      .send({
        caption: 'Do not trust client plan',
        videoS3Key: ownedUploadKey('local-dev-user', 'client-plan.mp4'),
        platforms: ['TIKTOK'],
        subscriptionPlan: 'PRO',
        scheduledAt: '2026-06-02T10:00:00.000Z'
      })
      .expect(403);

    expect(response.body).toEqual({
      status: 'error',
      code: 'SUBSCRIPTION_PLAN_OVERRIDE_DISABLED',
      message: 'subscriptionPlan overrides are only available in local mock development'
    });
  });

  it('lists only scheduled posts when requested by the calendar', async () => {
    const app = createApp();

    await request(app)
      .post('/posts')
      .set('x-postdee-user-id', 'calendar-seller')
      .set('x-postdee-subscription-plan', 'PRO')
      .send({
        caption: 'Immediate clip',
        videoS3Key: ownedUploadKey('calendar-seller', 'immediate-video.mp4'),
        platforms: ['TIKTOK']
      })
      .expect(201);

    const scheduledResponse = await request(app)
      .post('/posts')
      .set('x-postdee-user-id', 'calendar-seller')
      .set('x-postdee-subscription-plan', 'PRO')
      .send({
        caption: 'Scheduled calendar clip',
        videoS3Key: ownedUploadKey('calendar-seller', 'scheduled-video.mp4'),
        platforms: ['YOUTUBE_SHORTS', 'INSTAGRAM_REELS'],
        scheduledAt: '2026-06-07T11:30:00.000Z'
      })
      .expect(201);

    const listResponse = await request(app)
      .get('/posts?scheduled=true')
      .set('x-postdee-user-id', 'calendar-seller')
      .expect(200);

    expect(listResponse.body.posts).toEqual([
      { ...scheduledResponse.body.post, platformResults: [] }
    ]);
  });

  it('scopes post lists and Basic monthly limits by authenticated user', async () => {
    const app = createApp();

    for (let index = 0; index < 3; index += 1) {
      await request(app)
        .post('/posts')
        .set('x-postdee-user-id', 'seller-a')
        .set('x-postdee-phone-verified', 'true')
        .send({
          caption: `Seller A post ${index + 1}`,
          videoS3Key: ownedUploadKey('seller-a', `seller-a-video-${index + 1}.mp4`),
          platforms: ['TIKTOK']
        })
        .expect(201);
    }

    await request(app)
      .post('/posts')
      .set('x-postdee-user-id', 'seller-a')
      .set('x-postdee-phone-verified', 'true')
      .send({
        caption: 'Seller A post 4',
        videoS3Key: ownedUploadKey('seller-a', 'seller-a-video-4.mp4'),
        platforms: ['TIKTOK']
      })
      .expect(402);

    const sellerBCreateResponse = await request(app)
      .post('/posts')
      .set('x-postdee-user-id', 'seller-b')
      .set('x-postdee-phone-verified', 'true')
      .send({
        caption: 'Seller B first post',
        videoS3Key: ownedUploadKey('seller-b', 'seller-b-video-1.mp4'),
        platforms: ['INSTAGRAM_REELS']
      })
      .expect(201);

    expect(sellerBCreateResponse.body.post).toMatchObject({
      userId: 'seller-b',
      caption: 'Seller B first post'
    });

    const sellerAListResponse = await request(app)
      .get('/posts')
      .set('x-postdee-user-id', 'seller-a')
      .expect(200);
    const sellerBListResponse = await request(app)
      .get('/posts')
      .set('x-postdee-user-id', 'seller-b')
      .expect(200);

    expect(sellerAListResponse.body.posts).toHaveLength(3);
    expect(
      sellerAListResponse.body.posts.every((post: { userId: string }) => post.userId === 'seller-a')
    ).toBe(true);
    expect(sellerBListResponse.body.posts).toEqual([
      { ...sellerBCreateResponse.body.post, platformResults: [] }
    ]);
  });

  it('upserts the auth user before creating a Prisma-backed post', async () => {
    const createdAt = new Date('2026-06-01T00:00:00.000Z');
    const post = {
      findMany: vi.fn().mockResolvedValue([]),
      create: vi.fn().mockResolvedValue({
        id: 'post-1',
        userId: 'seller-prisma',
        caption: 'Prisma post',
        videoS3Key: ownedUploadKey('seller-prisma', 'prisma-video.mp4'),
        selectedPlatforms: ['TIKTOK'],
        scheduledAt: null,
        status: 'QUEUED',
        createdAt
      })
    };
    const prisma = {
      user: {
        updateMany: vi.fn(),
        upsert: vi.fn().mockResolvedValue({
          id: 'seller-prisma',
          firebaseUid: 'mock:seller-prisma',
          email: 'seller@example.com',
          displayName: undefined,
          createdAt,
          updatedAt: createdAt
        })
      },
      post,
      $transaction: vi.fn(
        async (operation: (client: { post: typeof post }) => Promise<unknown>) =>
          operation({ post })
      ),
      template: {
        findMany: vi.fn(),
        count: vi.fn(),
        create: vi.fn(),
        deleteMany: vi.fn()
      }
    };
    const app = createApp({
      config: readServerConfig({
        DATABASE_URL: 'postgresql://postdee:postdee_password@localhost:5432/postdee',
        POST_STORE: 'prisma'
      }),
      prisma: withAppPrismaFixture(prisma)
    });

    const response = await request(app)
      .post('/posts')
      .set('x-postdee-user-id', 'seller-prisma')
      .set('x-postdee-email', 'seller@example.com')
      .set('x-postdee-phone-verified', 'true')
      .send({
        caption: 'Prisma post',
        videoS3Key: ownedUploadKey('seller-prisma', 'prisma-video.mp4'),
        platforms: ['TIKTOK']
      })
      .expect(201);

    expect(prisma.user.upsert).toHaveBeenCalledWith(
      expect.objectContaining({
        where: { id: 'seller-prisma' }
      })
    );
    expect(prisma.post.create).toHaveBeenCalledWith(
      expect.objectContaining({
        data: expect.objectContaining({
          userId: 'seller-prisma'
        })
      })
    );
    expect(response.body.post).toMatchObject({
      id: 'post-1',
      userId: 'seller-prisma'
    });
  });

  it('creates an immediate post for the Basic plan', async () => {
    const app = createApp();

    const createResponse = await request(app)
      .post('/posts')
      .set('x-postdee-phone-verified', 'true')
      .send({
        caption: 'Basic real-time post',
        videoS3Key: ownedUploadKey('local-dev-user', 'basic-video.mp4'),
        platforms: ['FACEBOOK_REELS']
      })
      .expect(201);

    expect(createResponse.body.post).toMatchObject({
      caption: 'Basic real-time post',
      videoS3Key: ownedUploadKey('local-dev-user', 'basic-video.mp4'),
      platforms: ['FACEBOOK_REELS'],
      status: 'QUEUED'
    });
    expect(createResponse.body.post.scheduledAt).toBeUndefined();
    expect(createResponse.body.publishJob).toMatchObject({
      postId: createResponse.body.post.id,
      runAt: expect.any(String),
      status: 'READY'
    });
  });

  it('rejects scheduled posts for the Basic plan', async () => {
    const app = createApp();

    const response = await request(app)
      .post('/posts')
      .set('x-postdee-phone-verified', 'true')
      .send({
        caption: 'Basic scheduled post',
        videoS3Key: ownedUploadKey('local-dev-user', 'basic-video.mp4'),
        platforms: ['TIKTOK'],
        scheduledAt: '2026-06-02T10:00:00.000Z'
      })
      .expect(402);

    expect(response.body).toEqual({
      status: 'error',
      code: 'PAID_PLAN_REQUIRED',
      message: 'Cloud Scheduling requires the Starter or Pro plan'
    });
  });

  it('allows scheduled posts for mock Starter users without a body override', async () => {
    const app = createApp();

    const response = await request(app)
      .post('/posts')
      .set('x-postdee-user-id', 'seller-starter')
      .set('x-postdee-subscription-plan', 'STARTER')
      .send({
        caption: 'Scheduled from Starter subscription',
        videoS3Key: ownedUploadKey('seller-starter', 'starter-video.mp4'),
        platforms: ['YOUTUBE_SHORTS'],
        scheduledAt: '2026-06-02T10:00:00.000Z'
      })
      .expect(201);

    expect(response.body.post).toMatchObject({
      userId: 'seller-starter',
      scheduledAt: '2026-06-02T10:00:00.000Z'
    });
    expect(response.body.publishJob).toMatchObject({
      status: 'SCHEDULED'
    });
  });

  it('allows scheduled posts for mock Pro users without a body override', async () => {
    const app = createApp();

    const response = await request(app)
      .post('/posts')
      .set('x-postdee-user-id', 'seller-pro')
      .set('x-postdee-subscription-plan', 'PRO')
      .send({
        caption: 'Scheduled from subscription store',
        videoS3Key: ownedUploadKey('seller-pro', 'pro-video.mp4'),
        platforms: ['YOUTUBE_SHORTS'],
        scheduledAt: '2026-06-02T10:00:00.000Z'
      })
      .expect(201);

    expect(response.body.post).toMatchObject({
      userId: 'seller-pro',
      scheduledAt: '2026-06-02T10:00:00.000Z'
    });
    expect(response.body.publishJob).toMatchObject({
      status: 'SCHEDULED'
    });
  });

  it('rejects Basic posts after the monthly free limit', async () => {
    const app = createApp();

    for (let index = 0; index < 3; index += 1) {
      await request(app)
        .post('/posts')
        .set('x-postdee-phone-verified', 'true')
        .send({
          caption: `Basic post ${index + 1}`,
          videoS3Key: ownedUploadKey('local-dev-user', `basic-video-${index + 1}.mp4`),
          platforms: ['TIKTOK']
        })
        .expect(201);
    }

    const response = await request(app)
      .post('/posts')
      .set('x-postdee-phone-verified', 'true')
      .send({
        caption: 'Basic post 4',
        videoS3Key: ownedUploadKey('local-dev-user', 'basic-video-4.mp4'),
        platforms: ['TIKTOK']
      })
      .expect(402);

    expect(response.body).toEqual({
      status: 'error',
      code: 'POST_LIMIT_REACHED',
      message: 'Basic plan is limited to 3 post units per month'
    });
  });

  it('counts monthly limits by selected platform units', async () => {
    const app = createApp();

    await request(app)
      .post('/posts')
      .set('x-postdee-user-id', 'seller-basic-units')
      .set('x-postdee-phone-verified', 'true')
      .send({
        caption: 'Basic two-unit post',
        videoS3Key: ownedUploadKey('seller-basic-units', 'basic-two-unit-video.mp4'),
        platforms: ['TIKTOK', 'YOUTUBE_SHORTS']
      })
      .expect(201);

    const response = await request(app)
      .post('/posts')
      .set('x-postdee-user-id', 'seller-basic-units')
      .set('x-postdee-phone-verified', 'true')
      .send({
        caption: 'Basic would exceed units',
        videoS3Key: ownedUploadKey('seller-basic-units', 'basic-over-unit-video.mp4'),
        platforms: ['INSTAGRAM_REELS', 'FACEBOOK_REELS']
      })
      .expect(402);

    expect(response.body).toEqual({
      status: 'error',
      code: 'POST_LIMIT_REACHED',
      message: 'Basic plan is limited to 3 post units per month'
    });
  });

  it('blocks Starter posts when selected platforms would exceed 120 monthly units', async () => {
    const app = createApp();
    const userId = 'seller-starter-units';

    for (let index = 0; index < 29; index += 1) {
      await request(app)
        .post('/posts')
        .set('x-postdee-user-id', userId)
        .set('x-postdee-subscription-plan', 'STARTER')
        .send({
          caption: `Starter four-unit post ${index + 1}`,
          videoS3Key: ownedUploadKey(userId, `starter-four-unit-${index + 1}.mp4`),
          platforms: allPlatforms
        })
        .expect(201);
    }

    await request(app)
      .post('/posts')
      .set('x-postdee-user-id', userId)
      .set('x-postdee-subscription-plan', 'STARTER')
      .send({
        caption: 'Starter three-unit post',
        videoS3Key: ownedUploadKey(userId, 'starter-three-unit.mp4'),
        platforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS']
      })
      .expect(201);

    const response = await request(app)
      .post('/posts')
      .set('x-postdee-user-id', userId)
      .set('x-postdee-subscription-plan', 'STARTER')
      .send({
        caption: 'Starter would exceed units',
        videoS3Key: ownedUploadKey(userId, 'starter-over-unit.mp4'),
        platforms: ['TIKTOK', 'YOUTUBE_SHORTS']
      })
      .expect(402);

    expect(response.body).toEqual({
      status: 'error',
      code: 'POST_LIMIT_REACHED',
      message: 'Starter included monthly post units and available purchased credits are exhausted'
    });
  });

  it('enforces the 400 Business post-unit boundary per channel and keeps the Pro scheduling window', async () => {
    const { app, userId, store } = createPlanScheduleApp('BUSINESS');
    for (let index = 0; index < 99; index++) {
      await store.createWithinMonthlyLimit({ userId, caption: 'four-unit fixture',
        videoS3Key: ownedUploadKey(userId, `seed-${index}.mp4`), platforms: allPlatforms as Platform[],
        monthlyPostUnitLimit: 400, now: futureNow().toISOString() });
    }
    await store.createWithinMonthlyLimit({ userId, caption: 'three-unit fixture',
      videoS3Key: ownedUploadKey(userId, 'seed-three.mp4'), platforms: allPlatforms.slice(0, 3) as Platform[],
      monthlyPostUnitLimit: 400, now: futureNow().toISOString() });
    const post = (platforms: string[], file: string) => request(app).post('/posts').send({
      caption: 'Business boundary', videoS3Key: ownedUploadKey(userId, file), platforms
    });
    await post(allPlatforms.slice(0, 2), 'two-over.mp4').expect(402);
    await post(['TIKTOK'], 'exactly-400.mp4').expect(201);
    await post(['TIKTOK'], 'over-400.mp4').expect(402);
    expect(await store.countMonthlyPostUnits({ userId, now: futureNow().toISOString() })).toBe(400);
  });

  it('accepts Business in the existing local-only post plan override', async () => {
    const app = createApp();
    const userId = 'business-local-override';
    await request(app).post('/posts').set('x-postdee-user-id', userId).send({
      caption: 'Business override', videoS3Key: ownedUploadKey(userId, 'clip.mp4'),
      platforms: ['TIKTOK'], subscriptionPlan: 'BUSINESS'
    }).expect(201);
  });

  it('blocks Pro posts when selected platforms would exceed 250 monthly units', async () => {
    const app = createApp();
    const userId = 'seller-pro-units';

    for (let index = 0; index < 62; index += 1) {
      await request(app)
        .post('/posts')
        .set('x-postdee-user-id', userId)
        .set('x-postdee-subscription-plan', 'PRO')
        .send({
          caption: `Pro four-unit post ${index + 1}`,
          videoS3Key: ownedUploadKey(userId, `pro-four-unit-${index + 1}.mp4`),
          platforms: allPlatforms
        })
        .expect(201);
    }

    const response = await request(app)
      .post('/posts')
      .set('x-postdee-user-id', userId)
      .set('x-postdee-subscription-plan', 'PRO')
      .send({
        caption: 'Pro would exceed units',
        videoS3Key: ownedUploadKey(userId, 'pro-over-unit.mp4'),
        platforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS']
      })
      .expect(402);

    expect(response.body).toEqual({
      status: 'error',
      code: 'POST_LIMIT_REACHED',
      message: 'Pro included monthly post units and available purchased credits are exhausted'
    });
  });

  it('rejects Basic posts until the user verifies a phone number', async () => {
    const app = createApp();

    const response = await request(app)
      .post('/posts')
      .send({
        caption: 'Unverified Basic post',
        videoS3Key: ownedUploadKey('local-dev-user', 'basic-unverified-video.mp4'),
        platforms: ['TIKTOK']
      })
      .expect(403);

    expect(response.body).toEqual({
      status: 'error',
      code: 'PHONE_VERIFICATION_REQUIRED',
      message: 'Phone verification is required to use the Basic free post quota'
    });
  });

  it('allows Basic posts in a new month after the previous month reached the free limit', async () => {
    vi.useFakeTimers({
      toFake: ['Date']
    });

    try {
      const app = createApp({ now: () => new Date() });

      vi.setSystemTime(new Date('2026-05-31T12:00:00.000Z'));

      for (let index = 0; index < 3; index += 1) {
        await request(app)
          .post('/posts')
          .set('x-postdee-user-id', 'seller-monthly-reset')
          .set('x-postdee-phone-verified', 'true')
          .send({
            caption: `May post ${index + 1}`,
            videoS3Key: ownedUploadKey('seller-monthly-reset', `may-video-${index + 1}.mp4`),
            platforms: ['TIKTOK']
          })
          .expect(201);
      }

      vi.setSystemTime(new Date('2026-06-01T12:00:00.000Z'));

      const response = await request(app)
        .post('/posts')
        .set('x-postdee-user-id', 'seller-monthly-reset')
        .set('x-postdee-phone-verified', 'true')
        .send({
          caption: 'June post 1',
          videoS3Key: ownedUploadKey('seller-monthly-reset', 'june-video-1.mp4'),
          platforms: ['TIKTOK']
        })
        .expect(201);

      expect(response.body.post).toMatchObject({
        userId: 'seller-monthly-reset',
        caption: 'June post 1'
      });

      const subscriptionResponse = await request(app)
        .get('/billing/subscription')
        .set('x-postdee-user-id', 'seller-monthly-reset')
        .set('x-postdee-phone-verified', 'true')
        .expect(200);

      expect(subscriptionResponse.body.subscription).toMatchObject({
        usedPostsThisMonth: 1,
        remainingPostsThisMonth: 2
      });
    } finally {
      vi.useRealTimers();
    }
  });

  it('rejects posts without required fields or platforms', async () => {
    const app = createApp();

    const response = await request(app)
      .post('/posts')
      .send({
        caption: '',
        videoS3Key: ownedUploadKey('local-dev-user', 'demo-video.mp4'),
        platforms: []
      })
      .expect(400);

    expect(response.body).toEqual({
      status: 'error',
      message: 'caption, videoS3Key, and at least one valid platform are required'
    });
  });

  const createScheduledPost = async (app: ReturnType<typeof createApp>) => {
    const response = await request(app)
      .post('/posts')
      .send({
        caption: 'scheduled clip',
        videoS3Key: ownedUploadKey('local-dev-user', 'scheduled.mp4'),
        platforms: ['TIKTOK'],
        subscriptionPlan: 'PRO',
        scheduledAt: '2026-06-10T10:00:00.000Z'
      })
      .expect(201);

    return response.body.post.id as string;
  };

  it('reschedules a queued post and persists the new time', async () => {
    const app = createApp();
    const postId = await createScheduledPost(app);

    const patchResponse = await request(app)
      .patch(`/posts/${postId}`)
      .set('x-postdee-subscription-plan', 'PRO')
      .send({ scheduledAt: '2026-06-12T15:30:00.000Z' })
      .expect(200);

    expect(patchResponse.body.post.scheduledAt).toBe('2026-06-12T15:30:00.000Z');

    const listResponse = await request(app).get('/posts?scheduled=true').expect(200);
    expect(listResponse.body.posts[0].scheduledAt).toBe('2026-06-12T15:30:00.000Z');
  });

  it('reschedules the existing publish queue job when a scheduled post moves', async () => {
    const app = createApp();
    const postId = await createScheduledPost(app);

    await request(app)
      .patch(`/posts/${postId}`)
      .set('x-postdee-subscription-plan', 'PRO')
      .send({ scheduledAt: '2026-06-12T15:30:00.000Z' })
      .expect(200);

    const queueResponse = await request(app).get('/queue/jobs').expect(200);

    expect(queueResponse.body.jobs).toHaveLength(1);
    expect(queueResponse.body.jobs[0]).toMatchObject({
      postId,
      runAt: '2026-06-12T15:30:00.000Z',
      status: 'SCHEDULED'
    });
  });

  it('persists publish-now before a ready queue worker can claim the post', async () => {
    const app = express();
    const router = express.Router();
    const postStore = createPostStore();
    const inMemoryPublishQueue = createInMemoryPublishQueue();
    const originalRunAt = '2026-06-03T10:00:00.000Z';
    const post = await postStore.create({
      userId: 'seller-publish-now-order',
      caption: 'Persist before ready queue',
      videoS3Key: ownedUploadKey('seller-publish-now-order', 'ordering.mp4'),
      platforms: ['TIKTOK'],
      scheduledAt: originalRunAt
    });
    await inMemoryPublishQueue.enqueue(post);
    const publishQueue = {
      ...inMemoryPublishQueue,
      reschedule: vi.fn(async (readyPost: QueuedPost) => {
        expect((await postStore.list({ userId: post.userId }))[0].scheduledAt).toBeUndefined();
        expect(
          await postStore.claimForPublish({
            postId: post.id,
            expectedRunAt: '2026-06-01T00:00:00.000Z'
          })
        ).toBe(true);
        return inMemoryPublishQueue.reschedule(readyPost);
      })
    };
    const authMiddleware = (
      _request: express.Request,
      response: express.Response,
      next: express.NextFunction
    ) => {
      response.locals.authUser = {
        id: post.userId,
        provider: 'mock',
        phoneVerified: true,
        subscriptionPlan: 'PRO'
      };
      next();
    };
    registerPostRoutes(
      router,
      postStore,
      publishQueue,
      authMiddleware,
      createUserStore(),
      createSubscriptionStore(),
      createInMemoryPlatformPublishStore(),
      { now: futureNow }
    );
    app.use(router);

    await request(app)
      .post(`/posts/${post.id}/publish-now`)
      .expect(200)
      .expect(({ body }) => {
        expect(body.publishJob).toMatchObject({ postId: post.id, status: 'READY' });
      });
    const [storedAfterClaim] = await postStore.list({ userId: post.userId });
    expect(storedAfterClaim).toMatchObject({ status: 'PUBLISHING' });
    expect(storedAfterClaim.scheduledAt).toBeUndefined();
  });

  it('does not roll a publish-now compensation back over a worker claim', async () => {
    const app = express();
    const router = express.Router();
    const postStore = createPostStore();
    const originalRunAt = '2026-06-03T10:00:00.000Z';
    const post = await postStore.create({
      userId: 'seller-publish-now-claimed',
      caption: 'Worker claims during queue transition',
      videoS3Key: ownedUploadKey('seller-publish-now-claimed', 'claimed.mp4'),
      platforms: ['TIKTOK'],
      scheduledAt: originalRunAt
    });
    const publishQueue = {
      ...createInMemoryPublishQueue(),
      reschedule: vi.fn(async () => {
        expect(
          await postStore.claimForPublish({
            postId: post.id,
            expectedRunAt: '2026-06-01T00:00:00.000Z'
          })
        ).toBe(true);
        throw new Error('queue acknowledgement lost after worker claim');
      })
    };
    const authMiddleware = (
      _request: express.Request,
      response: express.Response,
      next: express.NextFunction
    ) => {
      response.locals.authUser = {
        id: post.userId,
        provider: 'mock',
        phoneVerified: true,
        subscriptionPlan: 'PRO'
      };
      next();
    };
    registerPostRoutes(
      router,
      postStore,
      publishQueue,
      authMiddleware,
      createUserStore(),
      createSubscriptionStore(),
      createInMemoryPlatformPublishStore(),
      { now: futureNow }
    );
    app.use(router);

    await request(app).post(`/posts/${post.id}/publish-now`).expect(503);
    const [storedPost] = await postStore.list({ userId: post.userId });
    expect(storedPost).toMatchObject({ status: 'PUBLISHING' });
    expect(storedPost.scheduledAt).toBeUndefined();
  });

  it('does not let another user publish an owned scheduled post now', async () => {
    const app = createApp();
    const ownerHeaders = {
      'x-postdee-user-id': 'publish-now-owner',
      'x-postdee-phone-verified': 'true'
    };
    const created = await request(app)
      .post('/posts')
      .set(ownerHeaders)
      .send({
        clientRequestId: 'publish-now-owner-request',
        caption: 'Owner schedule',
        videoS3Key: ownedUploadKey('publish-now-owner', 'owner.mp4'),
        platforms: ['TIKTOK'],
        subscriptionPlan: 'PRO',
        scheduledAt: '2026-06-02T12:00:00.000Z'
      })
      .expect(201);

    await request(app)
      .post(`/posts/${created.body.post.id}/publish-now`)
      .set('x-postdee-user-id', 'publish-now-other-user')
      .expect(404);
    const ownerPosts = await request(app).get('/posts').set(ownerHeaders).expect(200);
    expect(ownerPosts.body.posts[0].scheduledAt).toBe('2026-06-02T12:00:00.000Z');
  });

  it('serializes reschedule and publish-now queue transitions for one post', async () => {
    const app = express();
    const router = express.Router();
    const postStore = createPostStore();
    const originalRunAt = '2026-06-02T10:00:00.000Z';
    const replacementRunAt = '2026-06-03T10:00:00.000Z';
    const post = await postStore.create({
      userId: 'seller-reschedule-publish-now',
      caption: 'Serialize publish now',
      videoS3Key: ownedUploadKey(
        'seller-reschedule-publish-now',
        'serialize-publish-now.mp4'
      ),
      platforms: ['YOUTUBE_SHORTS'],
      scheduledAt: originalRunAt
    });
    const inMemoryPublishQueue = createInMemoryPublishQueue();
    await inMemoryPublishQueue.enqueue(post);
    let releaseFirstQueue!: () => void;
    const firstQueueGate = new Promise<void>((resolve) => {
      releaseFirstQueue = resolve;
    });
    let markFirstQueueStarted!: () => void;
    const firstQueueStarted = new Promise<void>((resolve) => {
      markFirstQueueStarted = resolve;
    });
    let rescheduleCalls = 0;
    const publishQueue = {
      ...inMemoryPublishQueue,
      reschedule: vi.fn(async (queuedPost: QueuedPost) => {
        rescheduleCalls += 1;
        if (rescheduleCalls === 1) {
          markFirstQueueStarted();
          await firstQueueGate;
        }
        return inMemoryPublishQueue.reschedule(queuedPost);
      })
    };
    let markPublishNowAuthenticated!: () => void;
    const publishNowAuthenticated = new Promise<void>((resolve) => {
      markPublishNowAuthenticated = resolve;
    });
    const authMiddleware = (
      request: express.Request,
      response: express.Response,
      next: express.NextFunction
    ) => {
      if (request.header('x-request-label') === 'publish-now') {
        markPublishNowAuthenticated();
      }
      response.locals.authUser = {
        id: post.userId,
        provider: 'mock',
        phoneVerified: true,
        subscriptionPlan: 'PRO'
      };
      next();
    };
    app.use(express.json());
    registerPostRoutes(
      router,
      postStore,
      publishQueue,
      authMiddleware,
      createUserStore(),
      createSubscriptionStore(),
      createInMemoryPlatformPublishStore(),
      { now: futureNow }
    );
    app.use(router);

    const rescheduleResponse = request(app)
      .patch(`/posts/${post.id}`)
      .send({ scheduledAt: replacementRunAt })
      .then((response) => response);
    await firstQueueStarted;
    const publishNowResponse = request(app)
      .post(`/posts/${post.id}/publish-now`)
      .set('x-request-label', 'publish-now')
      .send({})
      .then((response) => response);
    await publishNowAuthenticated;
    await new Promise<void>((resolve) => setImmediate(resolve));
    expect(publishQueue.reschedule).toHaveBeenCalledOnce();

    releaseFirstQueue();
    expect((await rescheduleResponse).status).toBe(200);
    expect((await publishNowResponse).status).toBe(200);
    expect(publishQueue.reschedule).toHaveBeenCalledTimes(2);
    const [storedPost] = await postStore.list({ userId: post.userId });
    expect(storedPost.scheduledAt).toBeUndefined();
    expect(await inMemoryPublishQueue.list({ userId: post.userId })).toEqual([
      expect.objectContaining({ postId: post.id, status: 'READY' })
    ]);
  });

  it('cancels a queued post so it no longer appears', async () => {
    const app = createApp();
    const postId = await createScheduledPost(app);

    await request(app).delete(`/posts/${postId}`).expect(200);

    const listResponse = await request(app).get('/posts').expect(200);
    expect(listResponse.body.posts).toEqual([]);
  });

  it('removes the existing publish queue job when a scheduled post is canceled', async () => {
    const app = createApp();
    const postId = await createScheduledPost(app);

    await request(app).delete(`/posts/${postId}`).expect(200);

    const queueResponse = await request(app).get('/queue/jobs').expect(200);

    expect(queueResponse.body.jobs).toEqual([]);
  });

  it('returns 404 when rescheduling a post that does not exist', async () => {
    const app = createApp();

    await request(app)
      .patch('/posts/missing-id')
      .send({ scheduledAt: '2026-06-12T15:30:00.000Z' })
      .expect(404);
  });
});
