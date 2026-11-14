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

// One post goes to one chosen account per platform (owner decision
// 2026-11-14). `platformAccounts` picks the account; missing means primary.
describe('post routes with several accounts per platform', () => {
  const userId = 'seller-accounts';
  const now = () => new Date('2026-11-14T00:00:00.000Z');
  const videoS3Key = `uploads/${userId}/clip/video.mp4`;

  const createFixture = async ({ plan = 'PRO', multiAccountEnabled = true }: {
    plan?: SubscriptionPlan; multiAccountEnabled?: boolean;
  } = {}) => {
    let clock = Date.parse('2026-11-13T00:00:00.000Z');
    const socialStore = createInMemorySocialConnectionStore({ now: () => new Date((clock += 60_000)).toISOString() });
    await socialStore.upsert({ userId, platform: 'TIKTOK', postPeerAccountId: 'acct-shop-a', displayName: '@shop_a', externalAccountId: 'ext-a', addAccount: true });
    await socialStore.upsert({ userId, platform: 'TIKTOK', postPeerAccountId: 'acct-shop-b', displayName: '@shop_b', externalAccountId: 'ext-b', addAccount: true });
    const [primary, second] = await socialStore.listConnections({ userId, platform: 'TIKTOK' });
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
        resolvePlatformTarget: createSocialAccountTargetResolver(socialStore)
      }
    );
    app.use(router);
    return { app, store, primary: primary!, second: second! };
  };

  const postBody = (extra: Record<string, unknown> = {}) => ({
    caption: 'New stock today', videoS3Key, platforms: ['TIKTOK'],
    platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } },
    ...extra
  });

  it('binds the post to the chosen account and shows its name', async () => {
    const { app, store, second } = await createFixture();
    const response = await request(app).post('/posts')
      .send(postBody({ platformAccounts: { TIKTOK: second.id } })).expect(201);
    expect(response.body.post.platformAccountNames).toEqual({ TIKTOK: '@shop_b' });
    expect(JSON.stringify(response.body)).not.toContain('acct-shop-b');
    const [stored] = await store.list({ userId });
    expect(stored?.platformTargets?.TIKTOK).toMatchObject({ accountId: 'acct-shop-b' });
  });

  it('uses the primary account when no account is chosen', async () => {
    const { app, store } = await createFixture();
    const response = await request(app).post('/posts').send(postBody()).expect(201);
    expect(response.body.post.platformAccountNames).toEqual({ TIKTOK: '@shop_a' });
    const [stored] = await store.list({ userId });
    expect(stored?.platformTargets?.TIKTOK).toMatchObject({ accountId: 'acct-shop-a' });
  });

  it('refuses an account that is over the plan', async () => {
    const { app, store, second } = await createFixture({ plan: 'STARTER' });
    const response = await request(app).post('/posts')
      .send(postBody({ platformAccounts: { TIKTOK: second.id } })).expect(409);
    expect(response.body.code).toBe('SOCIAL_ACCOUNT_LOCKED');
    await expect(store.list({ userId })).resolves.toEqual([]);
  });

  it('treats every second account as locked while the switch is off', async () => {
    const { app, second } = await createFixture({ plan: 'BUSINESS', multiAccountEnabled: false });
    const response = await request(app).post('/posts')
      .send(postBody({ platformAccounts: { TIKTOK: second.id } })).expect(409);
    expect(response.body.code).toBe('SOCIAL_ACCOUNT_LOCKED');
  });

  it('answers PLATFORM_TARGET_UNAVAILABLE for an account that is not the member\'s', async () => {
    const { app } = await createFixture();
    const response = await request(app).post('/posts')
      .send(postBody({ platformAccounts: { TIKTOK: 'someone-elses-connection' } })).expect(409);
    expect(response.body.code).toBe('PLATFORM_TARGET_UNAVAILABLE');
  });

  it.each([
    ['an array', ['x']],
    ['a platform that is not selected', { YOUTUBE_SHORTS: 'x' }],
    ['an unknown platform', { MYSPACE: 'x' }],
    ['an empty id', { TIKTOK: ' ' }],
    ['a non-string id', { TIKTOK: 12 }],
    ['an overlong id', { TIKTOK: 'x'.repeat(257) }]
  ])('rejects %s in platformAccounts', async (_label, platformAccounts) => {
    const { app, store } = await createFixture();
    const response = await request(app).post('/posts').send(postBody({ platformAccounts })).expect(400);
    expect(response.body.code).toBe('PLATFORM_ACCOUNTS_INVALID');
    await expect(store.list({ userId })).resolves.toEqual([]);
  });
});
