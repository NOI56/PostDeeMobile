import express from 'express';
import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from '../../app.js';
import { readServerConfig } from '../../config/env.js';
import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import { createFakePostProxyClient } from '../postProxy/fakePostProxyClient.js';
import type { PostProxyPublishing } from '../postProxy/postProxyPublishing.js';
import { createInMemoryPublishQueue } from '../queue/publishQueue.js';
import { createInMemorySocialConnectionStore } from '../socialConnections/socialConnectionStore.js';
import type { VideoStorage } from '../storage/videoStorage.js';
import { createSubscriptionStore } from '../subscriptions/subscriptionStore.js';
import { createUserStore } from '../users/userStore.js';
import { registerPostRoutes } from './postRoutes.js';
import { createPostStore, type Platform, type PostStore } from './postStore.js';

// DELETE /posts/:id on a PostProxy post that one platform already received:
// the post and that platform's result stay, its unit is not returned, and
// only the platforms still waiting are cancelled (their units go back).
const nowMs = Date.parse('2026-12-03T10:00:00.000Z');
const seller = 'seller';
const minute = 60_000;

const videoStorage = (): VideoStorage => ({
  supportsOwnerCleanup: true,
  createUpload: vi.fn(),
  createDownloadAccess: vi.fn(async (videoS3Key: string) => ({
    videoS3Key, storageProvider: 'r2' as const, accessType: 'signed-url' as const,
    downloadUrl: `https://r2.example/${videoS3Key}?signature=1`
  })),
  deleteVideo: vi.fn(async () => undefined),
  deleteAllVideosForOwner: vi.fn(async () => undefined)
});

const slugs = { TIKTOK: 'tiktok', INSTAGRAM_REELS: 'instagram' } as const;
const settingsFor = { TIKTOK: { publishMode: 'INBOX_DRAFT' }, INSTAGRAM_REELS: { shareToFeed: true } };
type TestPlatform = keyof typeof slugs;

const createHarness = async () => {
  const fake = createFakePostProxyClient({ now: () => new Date(nowMs) });
  const socialConnectionStore = createInMemorySocialConnectionStore();
  const platformPublishStore = createInMemoryPlatformPublishStore();
  const app = createApp({
    config: readServerConfig({
      SOCIAL_PUBLISHER: 'postproxy',
      POSTPROXY_API_KEY: 'postproxy-test-key',
      POSTPROXY_WEBHOOK_SECRET: 'whsec-delete-delivered',
      PUBLIC_API_BASE_URL: 'https://api.postdee.test'
    }),
    postProxyClient: fake,
    socialConnectionStore,
    platformPublishStore,
    videoStorage: videoStorage(),
    now: () => new Date(nowMs)
  });
  const group = await fake.createProfileGroup({ name: 'set 1', idempotencyKey: 'delete-delivered-group' });
  await socialConnectionStore.savePostProxyGroup!({ userId: seller, setNumber: 1, groupId: group.id });
  for (const platform of Object.keys(slugs) as TestPlatform[]) {
    const slug = slugs[platform];
    const profile = fake.simulateConnection({ groupId: group.id, platform: slug, platformId: `${slug}-1` });
    await socialConnectionStore.upsert({
      userId: seller, platform, provider: 'POSTPROXY', postPeerAccountId: profile.id, externalAccountId: `${slug}-1`
    });
  }
  const provider = platformPublishStore.provider;
  const publishing = app.locals.postProxyPublishing as PostProxyPublishing;
  const as = (method: 'get' | 'post' | 'delete', path: string) =>
    request(app)[method](path).set('x-postdee-user-id', seller).set('x-postdee-subscription-plan', 'PRO');
  const used = async () => (await as('get', '/billing/subscription')).body.subscription.usedPostsThisMonth as number;
  const createPost = async (platforms: TestPlatform[], scheduledAt?: string) => {
    const response = await as('post', '/posts').send({
      caption: 'Launch day', videoS3Key: `uploads/${seller}/clip/video.mp4`, subscriptionPlan: 'PRO', platforms,
      platformSettings: Object.fromEntries(platforms.map((platform) => [platform, settingsFor[platform]])),
      ...(scheduledAt ? { scheduledAt } : {})
    });
    expect(response.status).toBe(201);
    return response.body.post.id as string;
  };
  const rowOf = async (postId: string, platform: Platform) =>
    (await provider.listForPost(postId)).find((row) => row.platform === platform);
  // The platform goes live (the result arrives) while the post still waits
  // for its other platforms.
  const goLive = async (postId: string, platform: Platform) => {
    const row = await rowOf(postId, platform);
    expect(row?.providerPostId).toBeDefined();
    expect(await provider.complete({
      postId, platform, expectedProviderPostId: row!.providerPostId!,
      outcome: { status: 'PUBLISHED', deliveryOutcome: 'LIVE', publishedAt: new Date(nowMs).toISOString() }
    })).toBe(true);
  };
  // The outbox hands the post over; PostProxy then lost the Instagram post,
  // so that platform waits in the outbox to be created again (like a retry
  // after a 429 or 5xx) while TikTok is already with PostProxy.
  const sendWithOneWaiting = async (postId: string) => {
    await publishing.sendOutboxOnce();
    const instagramId = (await rowOf(postId, 'INSTAGRAM_REELS'))?.providerPostId;
    expect(instagramId).toBeDefined();
    await fake.deletePost(instagramId!);
    expect(await provider.requeue({
      postId, platform: 'INSTAGRAM_REELS', expectedProviderPostId: instagramId!,
      nextAttemptAt: new Date(nowMs + 10 * minute).toISOString()
    })).toBe(true);
    expect(await rowOf(postId, 'TIKTOK')).toMatchObject({ status: 'PENDING', providerPostId: expect.any(String) });
    expect((await rowOf(postId, 'INSTAGRAM_REELS'))?.providerPostId).toBeUndefined();
    return { live: 'TIKTOK' as const, waiting: 'INSTAGRAM_REELS' as const };
  };
  return { fake, provider, publishing, as, used, createPost, rowOf, goLive, sendWithOneWaiting };
};

describe('DELETE /posts/:id after a platform received the post', () => {
  it('keeps a post published now that is live on one platform and cancels the one still in the outbox', async () => {
    const harness = await createHarness();
    const usedBefore = await harness.used();
    const postId = await harness.createPost(['TIKTOK', 'INSTAGRAM_REELS']);
    expect(await harness.used()).toBe(usedBefore + 2);
    const { live, waiting } = await harness.sendWithOneWaiting(postId);
    await harness.goLive(postId, live);
    const createPost = vi.spyOn(harness.fake, 'createPost');

    const response = await harness.as('delete', `/posts/${postId}`);

    expect(response.status).toBe(409);
    expect(response.body).toMatchObject({
      status: 'error', code: 'POST_ALREADY_PUBLISHED', cancelledPlatforms: [waiting],
      post: { id: postId, status: 'PARTIAL_PUBLISHED' }
    });
    const read = await harness.as('get', `/posts/${postId}`).expect(200);
    expect(read.body.post.status).toBe('PARTIAL_PUBLISHED');
    expect(read.body.post.platformResults).toEqual(expect.arrayContaining([
      expect.objectContaining({ platform: live, status: 'PUBLISHED' }),
      expect.objectContaining({ platform: waiting, status: 'FAILED', refunded: true })
    ]));
    // Only the platform that never went out gives its unit back.
    expect(await harness.used()).toBe(usedBefore + 1);
    // The cancelled platform is never created at PostProxy afterwards.
    await harness.publishing.sendOutboxOnce();
    expect(createPost).not.toHaveBeenCalled();

    // Asking again changes nothing: the post is no longer waiting.
    const again = await harness.as('delete', `/posts/${postId}`);
    expect(again.status).toBe(404);
    expect(await harness.used()).toBe(usedBefore + 1);
    await harness.as('get', `/posts/${postId}`).expect(200);
  });

  it('keeps a single-platform post that is live before its status settled, returning nothing', async () => {
    const harness = await createHarness();
    const usedBefore = await harness.used();
    const postId = await harness.createPost(['TIKTOK']);
    // The result is stored, but the post status has not caught up yet (it
    // waits for the settle pass).
    await harness.provider.markAccepted({
      postId, platform: 'TIKTOK', generation: 0, providerPostId: 'pp_single',
      acceptedAt: new Date(nowMs).toISOString(), nextCheckAt: new Date(nowMs).toISOString(),
      dueAt: new Date(nowMs).toISOString()
    });
    await harness.goLive(postId, 'TIKTOK');
    expect((await harness.as('get', `/posts/${postId}`)).body.post.status).toBe('QUEUED');

    const response = await harness.as('delete', `/posts/${postId}`);

    expect(response.status).toBe(409);
    expect(response.body).toMatchObject({ code: 'POST_ALREADY_PUBLISHED', cancelledPlatforms: [] });
    const read = await harness.as('get', `/posts/${postId}`).expect(200);
    expect(read.body.post.status).toBe('PUBLISHED');
    expect(await harness.used()).toBe(usedBefore + 1);
  });

  it('still deletes a post whose platforms are all waiting, returning every unit', async () => {
    const harness = await createHarness();
    const usedBefore = await harness.used();
    const now = await harness.createPost(['TIKTOK', 'INSTAGRAM_REELS']);
    await harness.sendWithOneWaiting(now);
    const scheduled = await harness.createPost(['TIKTOK', 'INSTAGRAM_REELS'], new Date(nowMs + 60 * minute).toISOString());

    await harness.as('delete', `/posts/${scheduled}`).expect(200);
    await harness.as('get', `/posts/${scheduled}`).expect(404);
    expect(await harness.used()).toBe(usedBefore + 2);

    // Past its time, the accepted platform still closes the cancel as before.
    const closed = await harness.as('delete', `/posts/${now}`);
    expect(closed.status).toBe(409);
    expect(closed.body.code).toBe('POST_CANCEL_WINDOW_CLOSED');
  });
});

// The other publisher: the database store keeps a waiting post one platform
// already received (its delete matches nothing), so the answer says the post
// was kept instead of claiming it does not exist. Nothing is cancelled.
describe('DELETE /posts/:id of a kept post on the other publisher', () => {
  const owner = 'kept-owner';
  const buildApp = (store: PostStore) => {
    const app = express();
    app.use(express.json());
    const router = express.Router();
    registerPostRoutes(router, store, createInMemoryPublishQueue(), (_request, response, next) => {
      response.locals.authUser = { id: owner, provider: 'mock' };
      next();
    }, createUserStore(), { ...createSubscriptionStore(), getPlan: async () => 'PRO' as const },
    createInMemoryPlatformPublishStore(), { now: () => new Date(nowMs) });
    app.use(router);
    return app;
  };
  const createWaiting = (store: PostStore) => store.create({
    userId: owner, caption: 'kept', videoS3Key: `uploads/${owner}/kept/video.mp4`,
    platforms: ['TIKTOK', 'INSTAGRAM_REELS'], scheduledAt: new Date(nowMs + 60 * minute).toISOString()
  });

  it('answers POST_ALREADY_PUBLISHED with the post and no cancelled platforms when the store keeps it', async () => {
    const store = createPostStore();
    const post = await createWaiting(store);
    const keeping: PostStore = { ...store, remove: async () => false };

    const response = await request(buildApp(keeping)).delete(`/posts/${post.id}`);

    expect(response.status).toBe(409);
    expect(response.body).toMatchObject({
      status: 'error', code: 'POST_ALREADY_PUBLISHED', cancelledPlatforms: [], post: { id: post.id }
    });
    // Nothing was cancelled, so the message does not say so.
    expect(response.body.message).toBe('This post already reached at least one platform, so it was kept.');
    expect(await store.findOwned({ postId: post.id, userId: owner })).toBeDefined();
  });

  it('still answers 404 for a post that is gone or no longer waiting', async () => {
    const store = createPostStore();
    const app = buildApp(store);
    await request(app).delete('/posts/missing').expect(404);
    const post = await createWaiting(store);
    await request(app).delete(`/posts/${post.id}`).expect(200);
    await request(app).delete(`/posts/${post.id}`).expect(404);
  });
});
