import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from '../app.js';
import { readServerConfig } from '../config/env.js';
import { createFakePostProxyClient } from '../modules/postProxy/fakePostProxyClient.js';
import { createInMemoryPlatformPublishStore } from '../modules/platformPublishes/platformPublishStore.js';
import { createPostStore } from '../modules/posts/postStore.js';
import type { PostPeerConnectClient } from '../modules/socialConnections/postPeerConnectClient.js';
import { createInMemorySocialConnectionStore } from '../modules/socialConnections/socialConnectionStore.js';
import type { VideoStorage } from '../modules/storage/videoStorage.js';
import type { PublishScheduler } from './publishScheduler.js';
import type { PlatformPublisher } from './publishWorker.js';

// With the free plan on PostPeer, one member can have a PostPeer post in the
// due-post loop (made while on Basic) and a PostProxy post in the side work
// (made after upgrading) at the same time. A PostPeer publish may poll for
// minutes; both sides hold only the shared owner lifetime, never the
// per-owner queue with its 5-second admission, so neither refuses the other.

const nowMs = Date.parse('2026-12-01T10:00:00.000Z');

const createOverlapApp = () => {
  const fake = createFakePostProxyClient({ now: () => new Date(nowMs) });
  const socialConnectionStore = createInMemorySocialConnectionStore();
  const postStore = createPostStore();
  let releasePostPeer!: () => void;
  const postPeerHeld = new Promise<void>((resolve) => { releasePostPeer = resolve; });
  const platformPublisher: PlatformPublisher = {
    publish: vi.fn(async (input) => {
      await postPeerHeld;
      return { platform: input.platform, status: 'PUBLISHED' as const, deliveryOutcome: 'LIVE' as const,
        externalPostId: `ext-${input.postId}`, publishedAt: new Date(nowMs).toISOString() };
    })
  };
  const postPeerConnectClient = {
    supportsIntegrationCleanup: true,
    publishingReadinessConfigured: true,
    createProfile: vi.fn(async ({ userId }: { userId: string }) => ({ profileId: `postpeer-profile-${userId}` })),
    createConnectUrl: vi.fn(async () => ({ connectUrl: 'https://connect.postpeer.dev/tiktok' })),
    listIntegrations: vi.fn(async () => []),
    disconnectIntegration: vi.fn(async () => undefined),
    deleteProfile: vi.fn(async () => undefined)
  } satisfies PostPeerConnectClient;
  const videoStorage: VideoStorage = {
    supportsOwnerCleanup: true,
    createUpload: vi.fn(),
    createDownloadAccess: vi.fn(async (videoS3Key: string) => ({
      videoS3Key, storageProvider: 'r2' as const, accessType: 'signed-url' as const,
      downloadUrl: `https://r2.example/${videoS3Key}?signature=1`
    })),
    deleteVideo: vi.fn(async () => undefined),
    deleteAllVideosForOwner: vi.fn(async () => undefined)
  };
  const app = createApp({
    config: readServerConfig({
      SOCIAL_PUBLISHER: 'postproxy',
      POSTPROXY_API_KEY: 'postproxy-test-key',
      PUBLIC_API_BASE_URL: 'https://api.postdee.test',
      POSTPEER_API_KEY: 'postpeer-test-key',
      SOCIAL_FREE_PLAN_PUBLISHER: 'postpeer'
    }),
    postProxyClient: fake,
    postPeerConnectClient,
    postPeerTikTokClient: { getCreatorInfo: vi.fn() },
    platformPublisher,
    socialConnectionStore,
    postStore,
    platformPublishStore: createInMemoryPlatformPublishStore(),
    videoStorage,
    now: () => new Date(nowMs)
  });
  return {
    app, fake, socialConnectionStore, postStore, platformPublisher, releasePostPeer,
    scheduler: app.locals.publishScheduler as PublishScheduler
  };
};

const as = (userId: string, plan?: 'PRO') => (test: request.Test) => {
  test.set('x-postdee-user-id', userId).set('x-postdee-phone-verified', 'true');
  return plan ? test.set('x-postdee-subscription-plan', plan) : test;
};

describe('one member in the due-post loop and the PostProxy side work at once', () => {
  it('sends the PostProxy post and keeps the scheduler ready while the PostPeer publish runs', async () => {
    const { app, fake, socialConnectionStore, postStore, platformPublisher, releasePostPeer, scheduler } =
      createOverlapApp();
    const userId = 'seller-both-sides';
    // A post made on Basic through a PostPeer account; then the member
    // upgrades and connects a PostProxy account.
    await socialConnectionStore.upsert({
      userId, platform: 'YOUTUBE_SHORTS', postPeerAccountId: 'postpeer-youtube', externalAccountId: 'yt-ext'
    });
    const freePost = await as(userId)(request(app).post('/posts')).send({
      caption: 'Free post', videoS3Key: `uploads/${userId}/free/video.mp4`, platforms: ['YOUTUBE_SHORTS']
    });
    expect(freePost.status).toBe(201);
    const group = await fake.createProfileGroup({ name: `${userId} set 1`, idempotencyKey: `${userId}-1` });
    await socialConnectionStore.savePostProxyGroup!({ userId, setNumber: 1, groupId: group.id });
    const profile = fake.simulateConnection({ groupId: group.id, platform: 'tiktok', platformId: 'tt-ext' });
    await socialConnectionStore.upsert({
      userId, platform: 'TIKTOK', provider: 'POSTPROXY', postPeerAccountId: profile.id, externalAccountId: 'tt-ext'
    });
    await scheduler.start();
    try {
      const firstPoll = scheduler.runOnce();
      // The PostPeer publish now holds this member's work for as long as it polls.
      await vi.waitFor(() => { expect(platformPublisher.publish).toHaveBeenCalledOnce(); });

      const paidPost = await as(userId, 'PRO')(request(app).post('/posts')).send({
        caption: 'Paid post', videoS3Key: `uploads/${userId}/paid/video.mp4`, platforms: ['TIKTOK'],
        platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } }
      });
      expect(paidPost.status).toBe(201);
      const secondPoll = scheduler.runOnce();
      // Well inside the per-owner queue's 5-second admission.
      await vi.waitFor(() => { expect(fake.calls).toContain('createPost'); }, { timeout: 2_000 });
      expect((await postStore.findOwned({ postId: freePost.body.post.id, userId }))?.status).toBe('PUBLISHING');

      releasePostPeer();
      await Promise.all([firstPoll, secondPoll]);
      await expect(scheduler.checkReady!()).resolves.toBeUndefined();
      expect((await postStore.findOwned({ postId: freePost.body.post.id, userId }))?.status).toBe('PUBLISHED');
      expect(fake.calls.filter((call) => call === 'createPost')).toHaveLength(1);
    } finally {
      releasePostPeer();
      await scheduler.drain!();
    }
  });
});
