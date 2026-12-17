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
  createReminderAccountTargetResolver
} from '../socialConnections/socialAccountTargets.js';
import { createInMemorySocialConnectionStore } from '../socialConnections/socialConnectionStore.js';
import { createSubscriptionStore, type SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { createUserStore } from '../users/userStore.js';

// Posts to reminder channels (2026-12-16; reminder platforms since
// 2026-12-18): stored as reminder posts, open to every plan, never mixed with
// automatic platforms, unit-free on Pro and Business, and exempt from the
// daily per-platform limits. A Facebook profile and group go as one post with
// two rows.
describe('post routes: reminder channels', () => {
  const userId = 'seller-reminder';
  const startedAt = Date.parse('2026-12-18T00:00:00.000Z');
  const hour = 60 * 60 * 1000;
  const at = (offsetMs: number) => new Date(startedAt + offsetMs).toISOString();
  const reminderHeader = { 'X-PostDee-Platforms': 'THREADS,INSTAGRAM_PERSONAL,FACEBOOK_PROFILE,FACEBOOK_GROUP' };
  const tikTokDraft = { TIKTOK: { publishMode: 'INBOX_DRAFT' } };

  const createFixture = async ({
    plan = 'PRO' as SubscriptionPlan, enabled = true, accountLimit = 2, freePlanOnPostPeer = false
  } = {}) => {
    const now = () => new Date(startedAt);
    let clock = startedAt - 48 * hour;
    const socialStore = createInMemorySocialConnectionStore({ now: () => new Date((clock += 60_000)).toISOString() });
    // Set 1: an automatic Instagram and Facebook Page beside an Instagram
    // personal account, a Facebook profile and a group.
    await socialStore.upsert({
      userId, platform: 'INSTAGRAM_REELS', setNumber: 1, postPeerAccountId: 'ig-pro', displayName: '@shop',
      externalAccountId: 'ig-ext', provider: 'POSTPROXY'
    });
    await socialStore.saveReminderConnection!({
      userId, platform: 'INSTAGRAM_PERSONAL', setNumber: 1, displayName: 'My IG', mode: 'create'
    });
    await socialStore.saveReminderConnection!({
      userId, platform: 'FACEBOOK_PROFILE', setNumber: 1, displayName: 'My profile', mode: 'create'
    });
    await socialStore.saveReminderConnection!({
      userId, platform: 'FACEBOOK_GROUP', setNumber: 1, displayName: 'My group', mode: 'create'
    });
    await socialStore.saveReminderConnection!({
      userId, platform: 'INSTAGRAM_PERSONAL', setNumber: 2, displayName: 'Second IG', mode: 'create'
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
          resolvePlatformTarget: createReminderAccountTargetResolver(socialStore)
        }
      }
    );
    app.use(router);
    let file = 0;
    const post = (body: Record<string, unknown> = {}, headers: Record<string, string> = reminderHeader) =>
      request(app).post('/posts').set(headers).send({
        caption: 'New stock today', videoS3Key: `uploads/${userId}/clip/video-${(file += 1)}.mp4`,
        platforms: ['INSTAGRAM_PERSONAL'], ...body
      });
    return { app, store, queue, enqueue, platformPublishStore, post };
  };

  it('stores a post to reminder platforms as a reminder post with waiting reminder rows', async () => {
    const { app, store, platformPublishStore, post } = await createFixture();
    const created = await post({
      platforms: ['INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP'], scheduledAt: at(2 * hour)
    }).expect(201);
    expect(created.body.post).toMatchObject({ deliveryMode: 'REMINDER', platformAccountNames: {
      INSTAGRAM_PERSONAL: 'My IG', FACEBOOK_PROFILE: 'My profile', FACEBOOK_GROUP: 'My group'
    } });
    expect(JSON.stringify(created.body)).not.toContain('reminder:');
    const stored = await store.findOwned({ postId: created.body.post.id, userId });
    expect(stored).toMatchObject({ publishProvider: 'REMINDER', status: 'QUEUED' });
    expect(stored!.platformTargets!.FACEBOOK_GROUP!.accountId).toMatch(/^reminder:/);
    const rows = await platformPublishStore.reminder.listForPost(created.body.post.id);
    expect(rows.map((row) => [row.platform, row.status, row.notifiedAt])).toEqual([
      ['INSTAGRAM_PERSONAL', 'PENDING', undefined], ['FACEBOOK_PROFILE', 'PENDING', undefined],
      ['FACEBOOK_GROUP', 'PENDING', undefined]
    ]);
    // Never a PostProxy row.
    expect(await platformPublishStore.provider.listForPost(created.body.post.id)).toEqual([]);
    const detail = await request(app).get(`/posts/${created.body.post.id}`).set(reminderHeader).expect(200);
    expect(detail.body.post.deliveryMode).toBe('REMINDER');
    expect(detail.body.post.platformResults).toEqual(expect.arrayContaining([
      expect.objectContaining({ platform: 'FACEBOOK_GROUP', status: 'PENDING', deliveryMode: 'REMINDER', memberAction: 'WAITING' })
    ]));
  });

  it('sends the automatic Instagram and the Instagram personal account as separate posts of one set', async () => {
    const { store, platformPublishStore, post } = await createFixture();
    const automatic = await post({
      platforms: ['INSTAGRAM_REELS'], platformSettings: { INSTAGRAM_REELS: { shareToFeed: true } }
    }).expect(201);
    const reminder = await post({ platforms: ['INSTAGRAM_PERSONAL'] }).expect(201);
    expect((await store.findOwned({ postId: automatic.body.post.id, userId }))).toMatchObject({
      publishProvider: 'POSTPROXY', platformTargets: { INSTAGRAM_REELS: { accountId: 'ig-pro' } }
    });
    expect((await store.findOwned({ postId: reminder.body.post.id, userId }))?.publishProvider).toBe('REMINDER');
    expect(await platformPublishStore.provider.listForPost(automatic.body.post.id)).toHaveLength(1);
    expect(await platformPublishStore.reminder.listForPost(reminder.body.post.id)).toHaveLength(1);
  });

  it.each([
    ['PRO', 0], ['BUSINESS', 0], ['STARTER', 2]
  ] as const)('counts a %s Facebook profile and group post as %i monthly units', async (plan, units) => {
    const { store, post } = await createFixture({ plan });
    await post({ platforms: ['FACEBOOK_PROFILE', 'FACEBOOK_GROUP'] }).expect(201);
    expect(await store.countMonthlyPostUnits({ userId, now: at(0) })).toBe(units);
  });

  it('opens reminder posts to Basic, whose plan lock refuses the automatic Instagram', async () => {
    const { store, post } = await createFixture({ plan: 'BASIC', freePlanOnPostPeer: true });
    const created = await post({ platforms: ['FACEBOOK_PROFILE', 'FACEBOOK_GROUP'] }).expect(201);
    expect((await store.findOwned({ postId: created.body.post.id, userId }))?.publishProvider).toBe('REMINDER');
    const locked = await post({
      platforms: ['INSTAGRAM_REELS'], platformSettings: { INSTAGRAM_REELS: { shareToFeed: true } }
    }).expect(403);
    expect(locked.body.code).toBe('PLAN_PLATFORM_NOT_INCLUDED');
  });

  it.each([
    ['no header', {}],
    ['the Play build', { 'X-PostDee-Platforms': 'THREADS' }],
    ['the retired REMINDER token', { 'X-PostDee-Platforms': 'THREADS,REMINDER' }],
    ['another reminder platform', { 'X-PostDee-Platforms': 'THREADS,FACEBOOK_PROFILE' }]
  ])('refuses an app that does not name the platform (%s) with 409 REMINDER_CHANNEL_APP_UPDATE_REQUIRED', async (_name, headers) => {
    const { store, enqueue, post } = await createFixture();
    const refused = await post({ platforms: ['FACEBOOK_PROFILE', 'FACEBOOK_GROUP'] }, headers).expect(409);
    expect(refused.body.code).toBe('REMINDER_CHANNEL_APP_UPDATE_REQUIRED');
    expect(await store.list({ userId })).toEqual([]);
    expect(enqueue).not.toHaveBeenCalled();
  });

  it.each([
    [['INSTAGRAM_REELS', 'INSTAGRAM_PERSONAL'], { INSTAGRAM_REELS: { shareToFeed: true }, INSTAGRAM_PERSONAL: {} }],
    [['TIKTOK', 'FACEBOOK_GROUP'], { ...tikTokDraft, FACEBOOK_GROUP: {} }]
  ])('refuses a post mixing reminder and automatic platforms (%o)', async (platforms, platformSettings) => {
    const { store, post } = await createFixture();
    const refused = await post({ platforms, platformSettings }).expect(409);
    expect(refused.body.code).toBe('REMINDER_CHANNEL_SEPARATE_POST');
    expect(await store.list({ userId })).toEqual([]);
  });

  it('refuses new reminder posts while the switch is off', async () => {
    const { store, post } = await createFixture({ enabled: false });
    expect((await post().expect(409)).body.code).toBe('REMINDER_CHANNELS_DISABLED');
    expect(await store.list({ userId })).toEqual([]);
  });

  it('takes only a caption as a reminder platform\'s settings', async () => {
    const { store, post } = await createFixture();
    const created = await post({
      platforms: ['INSTAGRAM_PERSONAL', 'FACEBOOK_GROUP'],
      platformSettings: { INSTAGRAM_PERSONAL: { caption: ' For Instagram ' }, FACEBOOK_GROUP: {} }
    }).expect(201);
    expect((await store.findOwned({ postId: created.body.post.id, userId }))?.platformSettings).toEqual({
      INSTAGRAM_PERSONAL: { caption: 'For Instagram' }, FACEBOOK_GROUP: {}
    });
    for (const settings of [
      { FACEBOOK_GROUP: { publishMode: 'PAGE_DRAFT' } },
      { FACEBOOK_GROUP: { publishMode: 'PUBLISH' } },
      { FACEBOOK_GROUP: { caption: '' } }
    ]) {
      expect((await post({ platforms: ['FACEBOOK_GROUP'], platformSettings: settings }).expect(400)).body.code)
        .toBe('INVALID_PLATFORM_SETTINGS');
    }
    expect((await post({
      platforms: ['INSTAGRAM_PERSONAL'], platformSettings: { INSTAGRAM_PERSONAL: { shareToFeed: true } }
    }).expect(400)).body.code).toBe('INVALID_PLATFORM_SETTINGS');
  });

  // First comment and note to self (2026-12-17).
  it('stores a trimmed first comment and note to self per reminder platform and drops empty ones', async () => {
    const { app, store, post } = await createFixture();
    const created = await post({
      platforms: ['INSTAGRAM_PERSONAL', 'FACEBOOK_GROUP'],
      platformSettings: {
        INSTAGRAM_PERSONAL: { caption: 'For Instagram', firstComment: ' Price 99 ', note: ' Song A ' },
        FACEBOOK_GROUP: { firstComment: '   ', note: '' }
      }
    }).expect(201);
    const expected = {
      INSTAGRAM_PERSONAL: { caption: 'For Instagram', firstComment: 'Price 99', note: 'Song A' }, FACEBOOK_GROUP: {}
    };
    expect(created.body.post.platformSettings).toEqual(expected);
    expect((await store.findOwned({ postId: created.body.post.id, userId }))?.platformSettings).toEqual(expected);
    const detail = await request(app).get(`/posts/${created.body.post.id}`).set(reminderHeader).expect(200);
    expect(detail.body.post.platformSettings).toEqual(expected);
  });

  it.each([
    ['a first comment over 2196 UTF-16 units', { firstComment: 'x'.repeat(2197) }],
    ['a note over 1000 UTF-16 units', { note: 'น้ำ'.repeat(334) }],
    ['a non-string first comment', { firstComment: 99 }],
    ['a null note', { note: null }],
    ['an unknown key beside them', { firstComment: 'a', firstComments: 'b' }]
  ])('refuses %s with 400 INVALID_PLATFORM_SETTINGS', async (_name, settings) => {
    const { store, post } = await createFixture();
    const refused = await post({ platforms: ['FACEBOOK_PROFILE'], platformSettings: { FACEBOOK_PROFILE: settings } })
      .expect(400);
    expect(refused.body.code).toBe('INVALID_PLATFORM_SETTINGS');
    expect(await store.list({ userId })).toEqual([]);
  });

  it('replays the same first comment and note, and refuses a different one on the same request id', async () => {
    const { post } = await createFixture();
    const body = (note: string) => ({
      clientRequestId: 'reminder-texts-1', videoS3Key: `uploads/${userId}/clip/same.mp4`,
      platformSettings: { INSTAGRAM_PERSONAL: { firstComment: 'Price 99', note } }
    });
    const created = await post(body('Song A')).expect(201);
    const replayed = await post(body(' Song A ')).expect(200);
    expect(replayed.body).toMatchObject({ idempotentReplay: true, post: { id: created.body.post.id } });
    expect((await post(body('Song B')).expect(409)).body.code).toBe('IDEMPOTENCY_KEY_REUSED');
  });

  it('checks a reminder platform\'s caption against its brand\'s limit', async () => {
    const { post } = await createFixture();
    const refused = await post({
      platforms: ['INSTAGRAM_PERSONAL'], platformSettings: { INSTAGRAM_PERSONAL: { caption: 'x'.repeat(2201) } }
    }).expect(400);
    expect(refused.body).toMatchObject({
      code: 'PLATFORM_CAPTION_INVALID', platform: 'INSTAGRAM_PERSONAL', reason: 'INSTAGRAM_CAPTION_TOO_LONG', maxLength: 2200
    });
    // Facebook takes far longer captions.
    await post({
      platforms: ['FACEBOOK_PROFILE'], platformSettings: { FACEBOOK_PROFILE: { caption: 'x'.repeat(5000) } }
    }).expect(201);
  });

  it('refuses a reminder channel in a locked set and a kind the set does not hold', async () => {
    const { post } = await createFixture({ accountLimit: 1 });
    expect((await post({ accountSet: 2 }).expect(409)).body.code).toBe('SOCIAL_ACCOUNT_LOCKED');
    const unlocked = await createFixture({ accountLimit: 2 });
    expect((await unlocked.post({ platforms: ['FACEBOOK_GROUP'], accountSet: 2 }).expect(409)).body.code)
      .toBe('PLATFORM_TARGET_UNAVAILABLE');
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
      await post({ platforms: ['FACEBOOK_PROFILE', 'FACEBOOK_GROUP'], scheduledAt: at(hour + index * 10 * 60 * 1000) })
        .expect(201);
    }
    await request(app).post('/posts/daily-limit-check').set(reminderHeader).send({
      posts: Array.from({ length: 20 }, (_, index) => ({
        platforms: ['INSTAGRAM_PERSONAL'], scheduledAt: at(5 * hour + index * 60_000)
      }))
    }).expect(200);
  });
});
