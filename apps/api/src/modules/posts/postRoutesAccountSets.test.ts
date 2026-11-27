import express from 'express';
import request from 'supertest';
import { describe, expect, it } from 'vitest';

import { createInMemoryPublishQueue } from '../queue/publishQueue.js';
import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import {
  createAccountSetNumberReader,
  createSocialAccountTargetResolver
} from '../socialConnections/socialAccountTargets.js';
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
  const createFixture = async ({ plan = 'PRO', multiAccountEnabled = true, setLimit = 2,
    publishProvider, withTargets = true, failSetReads = false }: {
    plan?: SubscriptionPlan; multiAccountEnabled?: boolean; setLimit?: number | null;
    publishProvider?: 'POSTPROXY'; withTargets?: boolean; failSetReads?: boolean;
  } = {}) => {
    let clock = Date.parse('2026-11-13T00:00:00.000Z');
    const socialStore = createInMemorySocialConnectionStore({ now: () => new Date((clock += 60_000)).toISOString() });
    await socialStore.upsert({ userId, platform: 'TIKTOK', setNumber: 1, postPeerAccountId: 'acct-shop-a', displayName: '@shop_a', externalAccountId: 'ext-a' });
    await socialStore.upsert({ userId, platform: 'TIKTOK', setNumber: 2, postPeerAccountId: 'acct-shop-b', displayName: '@shop_b', externalAccountId: 'ext-b' });
    await socialStore.upsert({ userId, platform: 'YOUTUBE_SHORTS', setNumber: 1, postPeerAccountId: 'yt-shop-a', displayName: 'Shop A', externalAccountId: 'yt-a' });
    // Connection reads made to show account sets on post answers.
    const setReads = { count: 0 };
    const setReader = createAccountSetNumberReader({
      listConnections: async (input) => {
        setReads.count += 1;
        if (failSetReads) throw new Error('connections unavailable');
        return socialStore.listConnections(input);
      }
    });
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
        ...(withTargets ? { resolvePlatformTarget: createSocialAccountTargetResolver(socialStore) } : {}),
        readAccountSetNumbers: setReader,
        ...(publishProvider ? { publishProvider } : {})
      }
    );
    app.use(router);
    return { app, store, socialStore, setReads };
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

  // The calendar keeps each account set's posts apart (2026-11-27): every
  // post answer names the set the post goes to.
  describe('the account set of a post', () => {
    const target = (accountId: string, displayName: string) => ({
      accountId, displayName, connectedAt: '2026-11-13T00:01:00.000Z'
    });

    it('saves the chosen set and answers with it on create, list, page and detail', async () => {
      const { app, store, setReads } = await createFixture();
      const created = await request(app).post('/posts').send(postBody({ accountSet: 2 })).expect(201);
      expect(created.body.post.accountSet).toBe(2);
      const [stored] = await store.list({ userId });
      expect(stored?.accountSet).toBe(2);
      expect((await request(app).get('/posts').expect(200)).body.posts[0].accountSet).toBe(2);
      expect((await request(app).get('/posts?pageSize=10').expect(200)).body.posts[0].accountSet).toBe(2);
      expect((await request(app).get(`/posts/${stored!.id}`).expect(200)).body.post.accountSet).toBe(2);
      // Stored sets need no connection read.
      expect(setReads.count).toBe(0);
    });

    it('saves the primary set when no set is chosen', async () => {
      const { app, store } = await createFixture();
      const created = await request(app).post('/posts').send(postBody()).expect(201);
      expect(created.body.post.accountSet).toBe(1);
      const [stored] = await store.list({ userId });
      expect(stored?.accountSet).toBe(1);
    });

    it('saves the primary set when the member made set 2 the primary set', async () => {
      const { app, store, socialStore } = await createFixture();
      await socialStore.setActiveAccountSets!({ userId, setNumbers: [2], now: '2026-11-13T12:00:00.000Z' });
      const created = await request(app).post('/posts').send(postBody()).expect(201);
      expect(created.body.post.platformAccountNames).toEqual({ TIKTOK: '@shop_b' });
      expect(created.body.post.accountSet).toBe(2);
      const [stored] = await store.list({ userId });
      expect(stored?.accountSet).toBe(2);
    });

    it('saves the set in PostProxy mode too', async () => {
      const { app, store } = await createFixture({ publishProvider: 'POSTPROXY' });
      const created = await request(app).post('/posts').send(postBody({ accountSet: 2 })).expect(201);
      expect(created.body.post.accountSet).toBe(2);
      const [stored] = await store.list({ userId });
      expect(stored).toMatchObject({ publishProvider: 'POSTPROXY', accountSet: 2 });
    });

    it('leaves the set out of a post made without connected accounts', async () => {
      const { app, store } = await createFixture({ withTargets: false });
      const created = await request(app).post('/posts').send(postBody({ accountSet: 2 })).expect(201);
      expect('accountSet' in created.body.post).toBe(false);
      const [stored] = await store.list({ userId });
      expect(stored?.accountSet).toBeUndefined();
    });

    it('works out the set of older posts from current connections, reading them once per request', async () => {
      const { app, store, setReads } = await createFixture();
      const base = { userId, caption: 'Older post', videoS3Key, platforms: ['TIKTOK' as const] };
      const setTwo = await store.create({ ...base, platformTargets: { TIKTOK: target('acct-shop-b', '@shop_b') } });
      const setOne = await store.create({ ...base, platformTargets: { TIKTOK: target('acct-shop-a', '@shop_a') } });
      const gone = await store.create({ ...base, platformTargets: { TIKTOK: target('acct-removed', '@old') } });
      const noTargets = await store.create(base);
      const stored = await store.create({ ...base, accountSet: 3,
        platformTargets: { TIKTOK: target('acct-shop-a', '@shop_a') } });

      const listed = (await request(app).get('/posts').expect(200)).body.posts as Array<Record<string, unknown>>;
      const answerOf = (id: string) => listed.find((post) => post.id === id)!;
      expect(answerOf(setTwo.id).accountSet).toBe(2);
      expect(answerOf(setOne.id).accountSet).toBe(1);
      expect('accountSet' in answerOf(gone.id)).toBe(false);
      expect('accountSet' in answerOf(noTargets.id)).toBe(false);
      // The stored column wins over the current connections.
      expect(answerOf(stored.id).accountSet).toBe(3);
      expect(setReads.count).toBe(1);

      setReads.count = 0;
      const page = (await request(app).get('/posts?pageSize=10').expect(200)).body;
      expect(page.posts).toHaveLength(5);
      expect(setReads.count).toBe(1);
      setReads.count = 0;
      expect((await request(app).get(`/posts/${setTwo.id}`).expect(200)).body.post.accountSet).toBe(2);
      expect(setReads.count).toBe(1);
      // The derived set is only shown; the row is not rewritten.
      expect((await store.findOwned({ postId: setTwo.id, userId }))?.accountSet).toBeUndefined();
    });

    it('still answers when the connections cannot be read, without the derived set', async () => {
      const { app, store } = await createFixture({ failSetReads: true });
      const legacy = await store.create({ userId, caption: 'Older post', videoS3Key, platforms: ['TIKTOK'],
        platformTargets: { TIKTOK: target('acct-shop-b', '@shop_b') } });
      const response = await request(app).get(`/posts/${legacy.id}`).expect(200);
      expect('accountSet' in response.body.post).toBe(false);
      expect(response.body.post.platformAccountNames).toEqual({ TIKTOK: '@shop_b' });
    });

    it('keeps the set through a new time and a caption edit', async () => {
      const { app, store } = await createFixture();
      await request(app).post('/posts').send(postBody({ accountSet: 2, scheduledAt: '2026-11-20T10:00:00.000Z' }))
        .expect(201);
      const [created] = await store.list({ userId });
      const moved = await request(app).patch(`/posts/${created!.id}`)
        .send({ scheduledAt: '2026-11-21T10:00:00.000Z' }).expect(200);
      expect(moved.body.post.accountSet).toBe(2);
      const edited = await request(app).patch(`/posts/${created!.id}/caption`)
        .send({ caption: 'Edited caption', expectedUpdatedAt: moved.body.post.updatedAt }).expect(200);
      expect(edited.body.post.accountSet).toBe(2);
      expect((await store.findOwned({ postId: created!.id, userId }))?.accountSet).toBe(2);
    });
  });
});
