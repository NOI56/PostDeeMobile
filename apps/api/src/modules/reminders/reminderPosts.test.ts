import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import { registerPostRoutes } from '../posts/postRoutes.js';
import { createPostStore } from '../posts/postStore.js';
import { createInMemoryPublishQueue } from '../queue/publishQueue.js';
import { createMemberPostPublishingReader } from '../socialConnections/memberPostingProvider.js';
import {
  createPostProxySocialAccountTargetResolver,
  createReminderAccountTargetResolver,
  readReminderTargetPlatforms
} from '../socialConnections/socialAccountTargets.js';
import { createInMemorySocialConnectionStore } from '../socialConnections/socialConnectionStore.js';
import { createSubscriptionStore, type SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { createUserStore } from '../users/userStore.js';

// Posts to reminder channels (2026-12-16): stored as reminder posts, open to
// every plan, never mixed with automatic accounts, unit-free on Pro and
// Business, and exempt from the daily per-platform limits.
describe('post routes: reminder channels', () => {
  const userId = 'seller-reminder';
  const startedAt = Date.parse('2026-12-16T00:00:00.000Z');
  const hour = 60 * 60 * 1000;
  const at = (offsetMs: number) => new Date(startedAt + offsetMs).toISOString();
  const reminderHeader = { 'X-PostDee-Platforms': 'THREADS,REMINDER' };
  const tikTokDraft = { TIKTOK: { publishMode: 'INBOX_DRAFT' } };

  const createFixture = async ({
    plan = 'PRO' as SubscriptionPlan, enabled = true, accountLimit = 2, freePlanOnPostPeer = false
  } = {}) => {
    const now = () => new Date(startedAt);
    let clock = startedAt - 48 * hour;
    const socialStore = createInMemorySocialConnectionStore({ now: () => new Date((clock += 60_000)).toISOString() });
    await socialStore.saveReminderConnection!({
      userId, platform: 'INSTAGRAM_REELS', setNumber: 1, displayName: 'My IG', accountKind: 'PERSONAL', mode: 'create'
    });
    await socialStore.saveReminderConnection!({
      userId, platform: 'FACEBOOK_REELS', setNumber: 1, displayName: 'My profile', accountKind: 'PROFILE', mode: 'create'
    });
    await socialStore.saveReminderConnection!({
      userId, platform: 'INSTAGRAM_REELS', setNumber: 2, displayName: 'Second IG', accountKind: 'PERSONAL', mode: 'create'
    });
    await socialStore.upsert({
      userId, platform: 'TIKTOK', setNumber: 1, postPeerAccountId: 'tiktok-a', displayName: '@shop',
      externalAccountId: 'tiktok-ext-a', provider: 'POSTPROXY'
    });
    const store = createPostStore();
    const queue = createInMemoryPublishQueue();
    const enqueue = vi.spyOn(queue, 'enqueue');
    const platformPublishStore = createInMemoryPlatformPublishStore({ claimReminderPost: store.claimReminderPost });
    const subscriptionStore = createSubscriptionStore();
    subscriptionStore.getPlan = async () => plan;
    const app = express();
    const router = express.Router();
    app.use(express.json());
    registerPostRoutes(
      router, store, queue,
      (_request, response, next) => {
        response.locals.authUser = { id: userId, provider: 'mock', phoneVerified: true, phoneNumber: '+66800000001' };
        next();
      },
      createUserStore(), subscriptionStore, platformPublishStore,
      {
        now,
        allowSubscriptionPlanOverride: false,
        socialMultiAccountEnabled: true,
        readSocialAccountSetLimit: async () => accountLimit,
        publishProvider: 'POSTPROXY',
        resolvePlatformTarget: createPostProxySocialAccountTargetResolver(socialStore),
        ...(freePlanOnPostPeer ? { readMemberPublishing: createMemberPostPublishingReader(socialStore) } : {}),
        reminderChannels: {
          enabled,
          readReminderPlatforms: (input) => readReminderTargetPlatforms(socialStore, input),
          resolvePlatformTarget: createReminderAccountTargetResolver(socialStore)
        }
      }
    );
    app.use(router);
    let file = 0;
    const post = (body: Record<string, unknown> = {}, headers: Record<string, string> = reminderHeader) =>
      request(app).post('/posts').set(headers).send({
        caption: 'New stock today', videoS3Key: `uploads/${userId}/clip/video-${(file += 1)}.mp4`,
        platforms: ['INSTAGRAM_REELS'], ...body
      });
    return { app, store, queue, enqueue, platformPublishStore, post };
  };

  it('stores a post to a reminder channel as a reminder post with waiting reminder rows', async () => {
    const { app, store, platformPublishStore, post } = await createFixture();
    const created = await post({ platforms: ['INSTAGRAM_REELS', 'FACEBOOK_REELS'], scheduledAt: at(2 * hour) }).expect(201);
    expect(created.body.post).toMatchObject({ deliveryMode: 'REMINDER', platformAccountNames: {
      INSTAGRAM_REELS: 'My IG', FACEBOOK_REELS: 'My profile'
    } });
    expect(JSON.stringify(created.body)).not.toContain('reminder:');
    const stored = await store.findOwned({ postId: created.body.post.id, userId });
    expect(stored).toMatchObject({ publishProvider: 'REMINDER', status: 'QUEUED' });
    expect(stored!.platformTargets!.INSTAGRAM_REELS!.accountId).toMatch(/^reminder:/);
    const rows = await platformPublishStore.reminder.listForPost(created.body.post.id);
    expect(rows.map((row) => [row.platform, row.status, row.notifiedAt])).toEqual([
      ['INSTAGRAM_REELS', 'PENDING', undefined], ['FACEBOOK_REELS', 'PENDING', undefined]
    ]);
    // Never a PostProxy row.
    expect(await platformPublishStore.provider.listForPost(created.body.post.id)).toEqual([]);
    const detail = await request(app).get(`/posts/${created.body.post.id}`).expect(200);
    expect(detail.body.post.deliveryMode).toBe('REMINDER');
    expect(detail.body.post.platformResults).toEqual(expect.arrayContaining([
      expect.objectContaining({ platform: 'INSTAGRAM_REELS', status: 'PENDING', deliveryMode: 'REMINDER', memberAction: 'WAITING' })
    ]));
  });

  it.each([
    ['PRO', 0], ['BUSINESS', 0], ['STARTER', 2]
  ] as const)('counts %s reminder posts as %i monthly units', async (plan, units) => {
    const { store, post } = await createFixture({ plan });
    await post({ platforms: ['INSTAGRAM_REELS', 'FACEBOOK_REELS'] }).expect(201);
    expect(await store.countMonthlyPostUnits({ userId, now: at(0) })).toBe(units);
  });

  it('opens reminder posts to Basic, whose plan lock would refuse Instagram', async () => {
    const { store, post } = await createFixture({ plan: 'BASIC', freePlanOnPostPeer: true });
    const created = await post().expect(201);
    expect((await store.findOwned({ postId: created.body.post.id, userId }))?.publishProvider).toBe('REMINDER');
  });

  it('refuses older apps with 409 REMINDER_CHANNEL_APP_UPDATE_REQUIRED before storing anything', async () => {
    const { store, enqueue, post } = await createFixture();
    const refused = await post({}, {}).expect(409);
    expect(refused.body.code).toBe('REMINDER_CHANNEL_APP_UPDATE_REQUIRED');
    expect(await store.list({ userId })).toEqual([]);
    expect(enqueue).not.toHaveBeenCalled();
  });

  it('refuses a post mixing reminder and automatic accounts', async () => {
    const { store, post } = await createFixture();
    const refused = await post({
      platforms: ['INSTAGRAM_REELS', 'TIKTOK'],
      platformSettings: { ...tikTokDraft, INSTAGRAM_REELS: { shareToFeed: true } }
    }).expect(409);
    expect(refused.body.code).toBe('REMINDER_CHANNEL_SEPARATE_POST');
    expect(await store.list({ userId })).toEqual([]);
  });

  it('refuses new reminder posts while the switch is off', async () => {
    const { store, post } = await createFixture({ enabled: false });
    expect((await post().expect(409)).body.code).toBe('REMINDER_CHANNELS_DISABLED');
    expect(await store.list({ userId })).toEqual([]);
  });

  it('refuses a Facebook Page draft for a reminder post', async () => {
    const { post } = await createFixture();
    const refused = await post({
      platforms: ['FACEBOOK_REELS'], platformSettings: { FACEBOOK_REELS: { publishMode: 'PAGE_DRAFT' } }
    }).expect(400);
    expect(refused.body.code).toBe('FACEBOOK_PAGE_DRAFT_UNAVAILABLE');
  });

  it('refuses a reminder channel in a locked set', async () => {
    const { post } = await createFixture({ accountLimit: 1 });
    expect((await post({ accountSet: 2 }).expect(409)).body.code).toBe('SOCIAL_ACCOUNT_LOCKED');
  });

  it('leaves automatic posts unchanged', async () => {
    const { store, platformPublishStore, post } = await createFixture();
    const created = await post({ platforms: ['TIKTOK'], platformSettings: tikTokDraft }, {}).expect(201);
    expect((await store.findOwned({ postId: created.body.post.id, userId }))?.publishProvider).toBe('POSTPROXY');
    expect(created.body.post.deliveryMode).toBeUndefined();
    expect(await platformPublishStore.reminder.listForPost(created.body.post.id)).toEqual([]);
    expect(await platformPublishStore.provider.listForPost(created.body.post.id)).toHaveLength(1);
  });

  it('exempts reminder posts from the daily per-platform limit', async () => {
    const { app, post } = await createFixture();
    for (let index = 0; index < 20; index += 1) {
      await post({ scheduledAt: at(hour + index * 10 * 60 * 1000) }).expect(201);
    }
    await request(app).post('/posts/daily-limit-check').set(reminderHeader).send({
      posts: Array.from({ length: 20 }, (_, index) => ({
        platforms: ['INSTAGRAM_REELS'], scheduledAt: at(5 * hour + index * 60_000)
      }))
    }).expect(200);
  });
});
