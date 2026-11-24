import express from 'express';
import request from 'supertest';
import { describe, expect, it } from 'vitest';

import { createInMemoryPublishQueue } from '../queue/publishQueue.js';
import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import { createSocialAccountTargetResolver } from '../socialConnections/socialAccountTargets.js';
import { createInMemorySocialConnectionStore } from '../socialConnections/socialConnectionStore.js';
import { createSubscriptionStore, type SubscriptionPlan } from '../subscriptions/subscriptionStore.js';
import { createUserStore } from '../users/userStore.js';
import { createPostStore } from './postStore.js';
import { registerPostRoutes } from './postRoutes.js';

// One post goes to ONE account set (owner decision 2026-11-14). `accountSet`
// picks it; missing means the primary set.
describe('post routes with account sets', () => {
  const userId = 'seller-sets';
  const now = () => new Date('2026-11-14T00:00:00.000Z');
  const videoS3Key = `uploads/${userId}/clip/video.mp4`;

  // `setLimit`: the member's sets (every plan includes one since 2026-11-24;
  // 2 = one bought set). Missing: the plan's limit.
  const createFixture = async ({ plan = 'PRO', multiAccountEnabled = true, setLimit = 2 }: {
    plan?: SubscriptionPlan; multiAccountEnabled?: boolean; setLimit?: number | null;
  } = {}) => {
    let clock = Date.parse('2026-11-13T00:00:00.000Z');
    const socialStore = createInMemorySocialConnectionStore({ now: () => new Date((clock += 60_000)).toISOString() });
    await socialStore.upsert({ userId, platform: 'TIKTOK', setNumber: 1, postPeerAccountId: 'acct-shop-a', displayName: '@shop_a', externalAccountId: 'ext-a' });
    await socialStore.upsert({ userId, platform: 'TIKTOK', setNumber: 2, postPeerAccountId: 'acct-shop-b', displayName: '@shop_b', externalAccountId: 'ext-b' });
    await socialStore.upsert({ userId, platform: 'YOUTUBE_SHORTS', setNumber: 1, postPeerAccountId: 'yt-shop-a', displayName: 'Shop A', externalAccountId: 'yt-a' });
    const app = express();
    const router = express.Router();
    const store = createPostStore();
    const subscriptionStore = createSubscriptionStore();
    subscriptionStore.getPlan = async () => plan;
    app.use(express.json());
    registerPostRoutes(
      router, store, createInMemoryPublishQueue(),
      (_request, response, next) => {
        response.locals.authUser = { id: userId, provider: 'mock', phoneVerified: true };
        next();
      },
      createUserStore(), subscriptionStore, createInMemoryPlatformPublishStore(),
      {
        now,
        allowSubscriptionPlanOverride: false,
        socialMultiAccountEnabled: multiAccountEnabled,
        ...(setLimit !== null && multiAccountEnabled ? { readSocialAccountSetLimit: async () => setLimit } : {}),
        resolvePlatformTarget: createSocialAccountTargetResolver(socialStore)
      }
    );
    app.use(router);
    return { app, store };
  };

  const postBody = (extra: Record<string, unknown> = {}) => ({
    caption: 'New stock today', videoS3Key, platforms: ['TIKTOK'],
    platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } },
    ...extra
  });

  it('binds every platform to the chosen set and shows the account name', async () => {
    const { app, store } = await createFixture();
    const response = await request(app).post('/posts').send(postBody({ accountSet: 2 })).expect(201);
    expect(response.body.post.platformAccountNames).toEqual({ TIKTOK: '@shop_b' });
    expect(JSON.stringify(response.body)).not.toContain('acct-shop-b');
    const [stored] = await store.list({ userId });
    expect(stored?.platformTargets?.TIKTOK).toMatchObject({ accountId: 'acct-shop-b' });
  });

  it('uses the primary set when no set is chosen', async () => {
    const { app, store } = await createFixture();
    const response = await request(app).post('/posts')
      .send(postBody({ platforms: ['TIKTOK', 'YOUTUBE_SHORTS'], platformSettings: {
        TIKTOK: { publishMode: 'INBOX_DRAFT' },
        YOUTUBE_SHORTS: { title: 'New stock', visibility: 'private', madeForKids: false, containsSyntheticMedia: false }
      } })).expect(201);
    expect(response.body.post.platformAccountNames).toEqual({ TIKTOK: '@shop_a', YOUTUBE_SHORTS: 'Shop A' });
    const [stored] = await store.list({ userId });
    expect(stored?.platformTargets?.TIKTOK).toMatchObject({ accountId: 'acct-shop-a' });
  });

  it('never mixes sets: a platform missing from the chosen set is unavailable', async () => {
    const { app, store } = await createFixture();
    const response = await request(app).post('/posts')
      .send(postBody({ accountSet: 2, platforms: ['TIKTOK', 'YOUTUBE_SHORTS'], platformSettings: {
        TIKTOK: { publishMode: 'INBOX_DRAFT' },
        YOUTUBE_SHORTS: { title: 'New stock', visibility: 'private', madeForKids: false, containsSyntheticMedia: false }
      } })).expect(409);
    expect(response.body.code).toBe('PLATFORM_TARGET_UNAVAILABLE');
    await expect(store.list({ userId })).resolves.toEqual([]);
  });

  it('refuses a set that is over the plan', async () => {
    const { app, store } = await createFixture({ plan: 'STARTER', setLimit: null });
    const response = await request(app).post('/posts').send(postBody({ accountSet: 2 })).expect(409);
    expect(response.body.code).toBe('SOCIAL_ACCOUNT_LOCKED');
    await expect(store.list({ userId })).resolves.toEqual([]);
  });

  it('refuses a former Pro or Business set 2 without a bought set: every plan includes one set', async () => {
    for (const plan of ['PRO', 'BUSINESS'] as const) {
      const { app, store } = await createFixture({ plan, setLimit: null });
      const response = await request(app).post('/posts').send(postBody({ accountSet: 2 })).expect(409);
      expect(response.body.code).toBe('SOCIAL_ACCOUNT_LOCKED');
      await expect(store.list({ userId })).resolves.toEqual([]);
      await request(app).post('/posts').send(postBody({ accountSet: 1 })).expect(201);
    }
  });

  it('treats every set but the primary as locked while the switch is off', async () => {
    const { app } = await createFixture({ plan: 'BUSINESS', multiAccountEnabled: false });
    const response = await request(app).post('/posts').send(postBody({ accountSet: 2 })).expect(409);
    expect(response.body.code).toBe('SOCIAL_ACCOUNT_LOCKED');
  });

  it.each([0, 4, 1.5, '2', true])('rejects accountSet %j', async (accountSet) => {
    const { app, store } = await createFixture();
    const response = await request(app).post('/posts').send(postBody({ accountSet })).expect(400);
    expect(response.body.code).toBe('ACCOUNT_SET_INVALID');
    await expect(store.list({ userId })).resolves.toEqual([]);
  });
});
