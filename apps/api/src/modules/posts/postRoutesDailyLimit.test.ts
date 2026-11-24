import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import { createInMemoryPublishQueue } from '../queue/publishQueue.js';
import {
  createPostProxySocialAccountTargetResolver,
  createSocialAccountTargetResolver
} from '../socialConnections/socialAccountTargets.js';
import { createInMemorySocialConnectionStore, readConnectionSetNumber } from '../socialConnections/socialConnectionStore.js';
import { createSubscriptionStore, type SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { createUserStore } from '../users/userStore.js';
import { registerPostRoutes } from './postRoutes.js';
import { createPostStore, type PostPublishProvider } from './postStore.js';

// Daily per-platform limit (owner decision 2026-11-24): 15 posts per
// connected account in any rolling 24 hours on every platform, 5 TikTok
// inbox drafts; refused before anything is stored, queued or charged.
describe('post routes: daily per-platform limit', () => {
  const userId = 'seller-daily';
  const hour = 60 * 60 * 1000;
  const startedAt = Date.parse('2026-11-24T00:00:00.000Z');
  const at = (offsetMs: number) => new Date(startedAt + offsetMs).toISOString();
  const youtubeSettings = { title: 'New stock', visibility: 'private', madeForKids: false, containsSyntheticMedia: false };

  const createFixture = async ({ plan = 'PRO' as SubscriptionPlan, publishProvider }: {
    plan?: SubscriptionPlan; publishProvider?: PostPublishProvider;
  } = {}) => {
    let current = startedAt;
    const now = () => new Date(current);
    let clock = startedAt - 48 * hour;
    const socialStore = createInMemorySocialConnectionStore({ now: () => new Date((clock += 60_000)).toISOString() });
    await socialStore.upsert({ userId, platform: 'TIKTOK', setNumber: 1, postPeerAccountId: 'tiktok-a', displayName: '@shop_a',
      externalAccountId: 'tiktok-ext-a', ...(publishProvider ? { provider: 'POSTPROXY' as const } : {}) });
    await socialStore.upsert({ userId, platform: 'TIKTOK', setNumber: 2, postPeerAccountId: 'tiktok-b', displayName: '@shop_b',
      externalAccountId: 'tiktok-ext-b', ...(publishProvider ? { provider: 'POSTPROXY' as const } : {}) });
    await socialStore.upsert({ userId, platform: 'YOUTUBE_SHORTS', setNumber: 1, postPeerAccountId: 'yt-a',
      externalAccountId: 'yt-ext-a', ...(publishProvider ? { provider: 'POSTPROXY' as const } : {}) });
    const store = createPostStore();
    const queue = createInMemoryPublishQueue();
    const enqueue = vi.spyOn(queue, 'enqueue');
    const platformPublishStore = createInMemoryPlatformPublishStore();
    const subscriptionStore = createSubscriptionStore();
    subscriptionStore.getPlan = async () => plan;
    const app = express();
    const router = express.Router();
    app.use(express.json());
    registerPostRoutes(
      router, store, queue,
      (_request, response, next) => {
        response.locals.authUser = { id: userId, provider: 'mock', phoneVerified: true };
        next();
      },
      createUserStore(), subscriptionStore, platformPublishStore,
      {
        now,
        allowSubscriptionPlanOverride: false,
        socialMultiAccountEnabled: true,
        // One included set plus one bought set.
        readSocialAccountSetLimit: async () => 2,
        resolvePlatformTarget: createSocialAccountTargetResolver(socialStore),
        readAccountSetNumber: async ({ platform, accountId }) => {
          const connection = (await socialStore.listConnections({ userId, platform: platform as 'TIKTOK' }))
            .find((candidate) => candidate.postPeerAccountId === accountId);
          return connection ? readConnectionSetNumber(connection) : undefined;
        },
        ...(publishProvider ? {
          publishProvider,
          resolvePlatformTarget: createPostProxySocialAccountTargetResolver(socialStore)
        } : {})
      }
    );
    app.use(router);
    let file = 0;
    const post = (body: Record<string, unknown> = {}) => request(app).post('/posts').send({
      caption: 'New stock today', videoS3Key: `uploads/${userId}/clip/video-${(file += 1)}.mp4`, platforms: ['TIKTOK'],
      ...body
    });
    // 15 TikTok posts to set 1, 10 minutes apart from one hour on.
    const fillTikTok = async (count = 15, extra: Record<string, unknown> = {}) => {
      for (let index = 0; index < count; index += 1) {
        await post({ scheduledAt: at(hour + index * 10 * 60 * 1000), ...extra }).expect(201);
      }
    };
    return { app, store, enqueue, platformPublishStore, post, fillTikTok, setNow: (offsetMs: number) => { current = startedAt + offsetMs; } };
  };

  it('refuses the 16th TikTok post of one account in 24 hours before storing or queuing it', async () => {
    const { store, enqueue, post, fillTikTok } = await createFixture();
    await fillTikTok();
    enqueue.mockClear();
    const refused = await post({ scheduledAt: at(5 * hour) }).expect(409);
    expect(refused.body).toEqual({
      status: 'error', code: 'PLATFORM_DAILY_LIMIT_REACHED',
      message: 'TikTok allows at most 15 posts per account in 24 hours. Choose another time.',
      platform: 'TIKTOK', limit: 15, accountSet: 1
    });
    expect(await store.list({ userId })).toHaveLength(15);
    expect(enqueue).not.toHaveBeenCalled();
    // Post now counts too, and the window rolls: a day after the first post
    // there is room again.
    await post().expect(409);
    await post({ scheduledAt: at(25 * hour) }).expect(201);
  });

  it('counts each account set on its own and refuses a multi-channel post as a whole', async () => {
    const { store, post, fillTikTok } = await createFixture();
    await fillTikTok();
    await post({ accountSet: 2, scheduledAt: at(5 * hour) }).expect(201);
    const mixed = await post({ platforms: ['YOUTUBE_SHORTS', 'TIKTOK'], scheduledAt: at(5 * hour),
      platformSettings: { YOUTUBE_SHORTS: youtubeSettings, TIKTOK: { publishMode: 'INBOX_DRAFT' } } }).expect(409);
    expect(mixed.body).toMatchObject({ code: 'PLATFORM_DAILY_LIMIT_REACHED', platform: 'TIKTOK', accountSet: 1 });
    expect(await store.list({ userId })).toHaveLength(16);
    await post({ platforms: ['YOUTUBE_SHORTS'], scheduledAt: at(5 * hour),
      platformSettings: { YOUTUBE_SHORTS: youtubeSettings } }).expect(201);
  });

  it('applies to Business too, whose monthly posts are unlimited', async () => {
    const { post, fillTikTok } = await createFixture({ plan: 'BUSINESS' });
    await fillTikTok();
    await post({ scheduledAt: at(2 * hour) }).expect(409);
  });

  it('refuses the 6th TikTok inbox draft while other TikTok posts still fit', async () => {
    const { post, fillTikTok } = await createFixture();
    const inbox = { platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } } };
    await fillTikTok(5, inbox);
    const refused = await post({ scheduledAt: at(6 * hour), ...inbox }).expect(409);
    expect(refused.body).toEqual({
      status: 'error', code: 'PLATFORM_DAILY_LIMIT_REACHED',
      message: 'TikTok accepts at most 5 inbox drafts per account in 24 hours. Choose another time.',
      platform: 'TIKTOK', limit: 5, accountSet: 1, draft: true
    });
    await post({ scheduledAt: at(6 * hour) }).expect(201);
  });

  it('answers a replay of an accepted post instead of refusing it', async () => {
    const { post, fillTikTok } = await createFixture();
    await fillTikTok(14);
    const body = { clientRequestId: 'last-one', scheduledAt: at(5 * hour), videoS3Key: `uploads/${userId}/clip/last.mp4` };
    await post(body).expect(201);
    const replay = await post(body).expect(200);
    expect(replay.body.idempotentReplay).toBe(true);
  });

  it('refuses a reschedule or publish now into a full 24 hours and keeps the post as it was', async () => {
    const { app, store, post, fillTikTok } = await createFixture();
    await fillTikTok();
    const later = (await post({ scheduledAt: at(30 * hour) }).expect(201)).body.post;
    const refused = await request(app).patch(`/posts/${later.id}`).send({ scheduledAt: at(4 * hour) }).expect(409);
    expect(refused.body).toMatchObject({ code: 'PLATFORM_DAILY_LIMIT_REACHED', platform: 'TIKTOK', limit: 15, accountSet: 1 });
    expect((await store.findOwned({ postId: later.id, userId }))?.scheduledAt).toBe(at(30 * hour));
    await request(app).post(`/posts/${later.id}/publish-now`).send({}).expect(409);
    expect((await store.findOwned({ postId: later.id, userId }))?.scheduledAt).toBe(at(30 * hour));
    // Moving a post within its own full window is fine: it is not counted twice.
    const [first] = (await store.list({ userId })).filter((candidate) => candidate.scheduledAt === at(hour));
    await request(app).patch(`/posts/${first!.id}`).send({ scheduledAt: at(2 * hour) }).expect(200);
    // Later on there is room.
    await request(app).patch(`/posts/${later.id}`).send({ scheduledAt: at(26 * hour) }).expect(200);
  });

  it('refuses a PostProxy post before its outbox rows exist', async () => {
    const { store, platformPublishStore, post } = await createFixture({ publishProvider: 'POSTPROXY' });
    const youtube = (offsetMs: number) => post({ platforms: ['YOUTUBE_SHORTS'], scheduledAt: at(offsetMs),
      platformSettings: { YOUTUBE_SHORTS: youtubeSettings } });
    for (let index = 0; index < 15; index += 1) await youtube(hour + index * 10 * 60 * 1000).expect(201);
    expect((await youtube(4 * hour).expect(409)).body).toMatchObject({ platform: 'YOUTUBE_SHORTS', limit: 15, accountSet: 1 });
    const posts = await store.list({ userId });
    expect(posts).toHaveLength(15);
    const rows = await platformPublishStore.listForPostIds!(posts.map((candidate) => candidate.id));
    expect(rows).toHaveLength(15);
  });

  describe('POST /posts/daily-limit-check', () => {
    it('checks the posts of a clip group together, before any of them is sent', async () => {
      const { app, store } = await createFixture();
      const part = (index: number, extra: Record<string, unknown> = {}) =>
        ({ platforms: ['TIKTOK'], scheduledAt: at(hour + index * hour), ...extra });
      const fifteen = Array.from({ length: 15 }, (_, index) => part(index));
      await request(app).post('/posts/daily-limit-check').send({ posts: fifteen }).expect(200, { status: 'ok' });
      const refused = await request(app).post('/posts/daily-limit-check')
        .send({ posts: [...fifteen, part(15)] }).expect(409);
      expect(refused.body).toMatchObject({ code: 'PLATFORM_DAILY_LIMIT_REACHED', platform: 'TIKTOK', limit: 15, accountSet: 1 });
      // Another set has its own count; drafts their own limit.
      await request(app).post('/posts/daily-limit-check')
        .send({ posts: [...fifteen.slice(0, 10), ...Array.from({ length: 6 }, (_, index) => part(index, { accountSet: 2 }))] })
        .expect(200);
      const drafts = Array.from({ length: 6 }, (_, index) =>
        part(index, { platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } } }));
      expect((await request(app).post('/posts/daily-limit-check').send({ posts: drafts }).expect(409)).body)
        .toMatchObject({ draft: true, limit: 5 });
      // Read-only.
      expect(await store.list({ userId })).toEqual([]);
    });

    it('counts the posts already stored', async () => {
      const { app, fillTikTok } = await createFixture();
      await fillTikTok(14);
      await request(app).post('/posts/daily-limit-check').send({ posts: [{ platforms: ['TIKTOK'], scheduledAt: at(2 * hour) }] })
        .expect(200);
      await request(app).post('/posts/daily-limit-check').send({ posts: [
        { platforms: ['TIKTOK'], scheduledAt: at(2 * hour) }, { platforms: ['TIKTOK', 'YOUTUBE_SHORTS'] }
      ] }).expect(409);
    });

    it.each([
      [{}],
      [{ posts: [] }],
      [{ posts: Array.from({ length: 51 }, () => ({ platforms: ['TIKTOK'] })) }],
      [{ posts: [{ platforms: ['MYSPACE'] }] }],
      [{ posts: [{ platforms: ['TIKTOK', 'TIKTOK'] }] }],
      [{ posts: [{ platforms: ['TIKTOK'], scheduledAt: 'tomorrow' }] }],
      [{ posts: [{ platforms: ['TIKTOK'], accountSet: 11 }] }],
      [{ posts: ['TIKTOK'] }]
    ])('refuses an invalid check %j', async (body) => {
      const { app } = await createFixture();
      const response = await request(app).post('/posts/daily-limit-check').send(body).expect(400);
      expect(response.body.code).toBe('INVALID_DAILY_LIMIT_CHECK');
    });

    it('answers like POST /posts for a locked or missing account', async () => {
      const { app } = await createFixture();
      expect((await request(app).post('/posts/daily-limit-check')
        .send({ posts: [{ platforms: ['TIKTOK'], accountSet: 3 }] }).expect(409)).body.code).toBe('SOCIAL_ACCOUNT_LOCKED');
      expect((await request(app).post('/posts/daily-limit-check')
        .send({ posts: [{ platforms: ['YOUTUBE_SHORTS'], accountSet: 2 }] }).expect(409)).body.code)
        .toBe('PLATFORM_TARGET_UNAVAILABLE');
    });
  });
});
