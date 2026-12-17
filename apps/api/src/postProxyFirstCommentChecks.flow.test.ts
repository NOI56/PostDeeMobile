import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from './app.js';
import { readServerConfig } from './config/env.js';
import { createFakePostProxyClient } from './modules/postProxy/fakePostProxyClient.js';
import type { PostProxyPublishing } from './modules/postProxy/postProxyPublishing.js';
import { createInMemoryPlatformPublishStore } from './modules/platformPublishes/platformPublishStore.js';
import type { Platform } from './modules/posts/postStore.js';
import type { PushMessage } from './modules/notifications/pushSender.js';
import { createInMemorySocialConnectionStore } from './modules/socialConnections/socialConnectionStore.js';
import type { VideoStorage } from './modules/storage/videoStorage.js';
import type { PublishScheduler } from './workers/publishScheduler.js';

// First comment checks end to end (2026-12-18): after PostProxy publishes, the
// scheduler poll looks for each automatic first comment, GET /posts/:id
// answers `firstComment.status` per platform, TikTok's comment is pinned, and
// a comment that did not go up pushes the member once.
const startMs = Date.parse('2026-12-18T10:00:00.000Z');
const seller = 'seller';
const minute = 60_000;

const env = {
  SOCIAL_PUBLISHER: 'postproxy',
  POSTPROXY_API_KEY: 'postproxy-test-key',
  POSTPROXY_WEBHOOK_SECRET: 'whsec-first-comment-checks',
  PUBLIC_API_BASE_URL: 'https://api.postdee.test',
  TIKTOK_DIRECT_POST_ENABLED: 'true'
};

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

const slugs = {
  INSTAGRAM_REELS: 'instagram', FACEBOOK_REELS: 'facebook', TIKTOK: 'tiktok', YOUTUBE_SHORTS: 'youtube', THREADS: 'threads'
} as const;

const createChecksApp = async () => {
  let currentMs = startMs;
  const now = () => new Date(currentMs);
  const fake = createFakePostProxyClient({ now });
  const socialConnectionStore = createInMemorySocialConnectionStore();
  const platformPublishStore = createInMemoryPlatformPublishStore();
  const send = vi.fn(async (_message: PushMessage) => ({ invalidTokens: [] as string[] }));
  const app = createApp({
    config: readServerConfig(env),
    postProxyClient: fake,
    socialConnectionStore,
    platformPublishStore,
    videoStorage: videoStorage(),
    supportPushSender: { send },
    now
  });
  const group = await fake.createProfileGroup({ name: 'set 1', idempotencyKey: 'checks-group' });
  await socialConnectionStore.savePostProxyGroup!({ userId: seller, setNumber: 1, groupId: group.id });
  for (const [platform, slug] of Object.entries(slugs) as Array<[keyof typeof slugs, string]>) {
    const profile = fake.simulateConnection({ groupId: group.id, platform: slug as never, platformId: `${slug}-1` });
    await socialConnectionStore.upsert({
      userId: seller, platform, provider: 'POSTPROXY', postPeerAccountId: profile.id,
      externalAccountId: slug === 'facebook' ? 'page-1' : `${slug}-1`,
      ...(slug === 'facebook' ? { providerPlacementId: 'page-1' } : {})
    });
  }
  const as = (method: 'get' | 'post', path: string) =>
    request(app)[method](path).set('x-postdee-user-id', seller).set('x-postdee-subscription-plan', 'PRO')
      .set('x-postdee-phone-verified', 'true').set('x-postdee-platforms', 'THREADS');
  await as('post', '/devices').send({ token: 'fcm-Token_th:APA91b-abc', platform: 'ANDROID', language: 'th' }).expect(200);
  await as('post', '/devices').send({ token: 'fcm-Token_en:APA91b-abc', platform: 'ANDROID', language: 'en' }).expect(200);
  const publishing = app.locals.postProxyPublishing as PostProxyPublishing;
  const remoteIdOf = async (postId: string, platform: Platform) =>
    (await platformPublishStore.provider.listForPost(postId)).find((row) => row.platform === platform)!.providerPostId!;
  const publish = async (postId: string, platform: keyof typeof slugs) => {
    const remoteId = await remoteIdOf(postId, platform);
    fake.setPlatformResult(remoteId, { platform: slugs[platform], status: 'published', permalink: `https://${slugs[platform]}.test/p` });
    await publishing.webhookHandlers['platform_post.published']!({
      id: `whevt_${platform}`, type: 'platform_post.published',
      data: { object: { post_id: remoteId, platform: slugs[platform], platform_id: `${slugs[platform]}-video` } }
    });
  };
  const firstCommentsOf = async (path: string) => {
    const response = await as('get', path).expect(200);
    return Object.fromEntries((response.body.post.platformResults as Array<{ platform: string; firstComment?: unknown }>)
      .map((result) => [result.platform, result.firstComment]));
  };
  return {
    app, fake, send, as, publish, remoteIdOf, firstCommentsOf,
    scheduler: app.locals.publishScheduler as PublishScheduler,
    setMinutes: (minutes: number) => { currentMs = startMs + minutes * minute; }
  };
};

describe('First comment checks through the app', () => {
  it('answers each platform\'s first comment status, pins TikTok\'s, and pushes once when one did not go up', async () => {
    const harness = await createChecksApp();
    const options = await harness.as('get', '/social-connections/TIKTOK/publishing-options').expect(200);
    const created = await harness.as('post', '/posts').send({
      caption: 'Launch day', videoS3Key: `uploads/${seller}/clip/video.mp4`, subscriptionPlan: 'PRO',
      platforms: ['INSTAGRAM_REELS', 'FACEBOOK_REELS', 'TIKTOK', 'THREADS'],
      platformSettings: {
        INSTAGRAM_REELS: { shareToFeed: true, firstComment: 'Price 99, DM us' },
        FACEBOOK_REELS: { publishMode: 'PUBLISH', firstComment: 'Link in bio' },
        TIKTOK: {
          publishMode: 'DIRECT_POST', privacyLevel: 'PUBLIC_TO_EVERYONE', disableComment: false,
          disableDuet: true, disableStitch: false, brandContentToggle: false, brandOrganicToggle: false,
          isAigc: false, videoDurationSeconds: 12, musicUsageConfirmed: true, brandedContentPolicyConfirmed: false,
          creatorInfoRevision: options.body.creatorInfoRevision as string, firstComment: 'Price 99'
        },
        THREADS: {}
      }
    }).expect(201);
    const postId = created.body.post.id as string;
    const path = `/posts/${postId}`;

    await harness.scheduler.runOnce();
    // Waiting rows carry nothing yet.
    expect(await harness.firstCommentsOf(path)).toEqual({
      INSTAGRAM_REELS: undefined, FACEBOOK_REELS: undefined, TIKTOK: undefined, THREADS: undefined
    });
    // Facebook's comment fails at the platform.
    const facebookId = await harness.remoteIdOf(postId, 'FACEBOOK_REELS');
    harness.fake.updateComment(facebookId, harness.fake.readComments(facebookId)[0]!.id, { status: 'failed' });
    for (const platform of ['INSTAGRAM_REELS', 'FACEBOOK_REELS', 'TIKTOK', 'THREADS'] as const) {
      await harness.publish(postId, platform);
    }

    expect(await harness.firstCommentsOf(path)).toEqual({
      INSTAGRAM_REELS: { status: 'WAITING' }, FACEBOOK_REELS: { status: 'WAITING' }, TIKTOK: { status: 'WAITING' },
      THREADS: undefined
    });

    harness.setMinutes(5);
    await harness.scheduler.runOnce();
    expect(await harness.firstCommentsOf(path)).toEqual({
      INSTAGRAM_REELS: { status: 'POSTED' }, FACEBOOK_REELS: { status: 'NOT_POSTED' }, TIKTOK: { status: 'WAITING' },
      THREADS: undefined
    });
    // The list answers the same field.
    const listed = await harness.as('get', '/posts').expect(200);
    expect((listed.body.posts as Array<{ id: string; platformResults: Array<{ platform: string; firstComment?: unknown }> }>)
      .find((post) => post.id === postId)!.platformResults
      .find((result) => result.platform === 'FACEBOOK_REELS')!.firstComment).toEqual({ status: 'NOT_POSTED' });

    harness.setMinutes(15);
    await harness.scheduler.runOnce();
    // The pin was asked for: the member reads POSTED until it is confirmed.
    expect((await harness.firstCommentsOf(path)).TIKTOK).toEqual({ status: 'POSTED' });
    harness.setMinutes(25);
    await harness.scheduler.runOnce();
    expect((await harness.firstCommentsOf(path)).TIKTOK).toEqual({ status: 'PINNED' });

    harness.setMinutes(6 * 60);
    await harness.scheduler.runOnce();
    const pushes = harness.send.mock.calls.map(([message]) => message)
      .filter((message) => message.data?.type?.startsWith('first_comment'));
    expect(pushes).toHaveLength(2);
    expect(pushes).toContainEqual({
      tokens: ['fcm-Token_en:APA91b-abc'],
      title: 'First comment not posted on Facebook',
      body: 'Your first comment didn\'t go up on Facebook. Tap to open the post and copy it to paste it yourself.',
      data: { userId: seller, type: 'first_comment_not_posted', postId, platform: 'FACEBOOK_REELS' }
    });
    expect(pushes).toContainEqual(expect.objectContaining({
      tokens: ['fcm-Token_th:APA91b-abc'], title: 'คอมเมนต์แรกไม่ขึ้นบน Facebook'
    }));
    // No push names the comment.
    expect(JSON.stringify(pushes)).not.toContain('Link in bio');
  });
});
