import request from 'supertest';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from './app.js';
import { readServerConfig } from './config/env.js';
import { createFakePostProxyClient } from './modules/postProxy/fakePostProxyClient.js';
import { createInMemoryPlatformPublishStore } from './modules/platformPublishes/platformPublishStore.js';
import { createInMemorySocialConnectionStore } from './modules/socialConnections/socialConnectionStore.js';
import type { VideoStorage } from './modules/storage/videoStorage.js';
import type { PublishScheduler } from './workers/publishScheduler.js';

// Threads (2026-12-01) end to end with SOCIAL_PUBLISHER=postproxy: POST /posts
// checks the 500-character caption and the topic, the outbox hands the row to
// PostProxy as platforms.threads, and every other publishing mode refuses it.
const nowMs = Date.parse('2026-12-01T10:00:00.000Z');
const hour = 60 * 60 * 1000;
const seller = 'seller';

const postProxyEnv = {
  SOCIAL_PUBLISHER: 'postproxy',
  POSTPROXY_API_KEY: 'postproxy-test-key',
  POSTPROXY_WEBHOOK_SECRET: 'whsec-threads-test',
  PUBLIC_API_BASE_URL: 'https://api.postdee.test'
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

const createThreadsApp = async () => {
  const fake = createFakePostProxyClient({ now: () => new Date(nowMs) });
  const socialConnectionStore = createInMemorySocialConnectionStore();
  const platformPublishStore = createInMemoryPlatformPublishStore();
  const app = createApp({
    config: readServerConfig(postProxyEnv),
    postProxyClient: fake,
    socialConnectionStore,
    platformPublishStore,
    videoStorage: videoStorage(),
    now: () => new Date(nowMs)
  });
  const group = await fake.createProfileGroup({ name: 'set 1', idempotencyKey: 'threads-group' });
  await socialConnectionStore.savePostProxyGroup!({ userId: seller, setNumber: 1, groupId: group.id });
  const connect = async (platform: 'THREADS' | 'INSTAGRAM_REELS', slug: 'threads' | 'instagram') => {
    const profile = fake.simulateConnection({ groupId: group.id, platform: slug, platformId: `${slug}-1` });
    await socialConnectionStore.upsert({
      userId: seller, platform, provider: 'POSTPROXY', postPeerAccountId: profile.id, externalAccountId: `${slug}-1`
    });
    return profile.id;
  };
  let file = 0;
  const createPost = (body: Record<string, unknown>) =>
    request(app).post('/posts').set('x-postdee-user-id', seller).send({
      caption: 'New stock today', videoS3Key: `uploads/${seller}/clip/video-${(file += 1)}.mp4`,
      subscriptionPlan: 'BUSINESS', platforms: ['THREADS'], platformSettings: { THREADS: {} }, ...body
    });
  return {
    app, fake, platformPublishStore, connect, createPost,
    scheduler: app.locals.publishScheduler as PublishScheduler
  };
};

describe('Threads posting through PostProxy', () => {
  it('sends the Threads caption, the cleaned topic and the Instagram file, without a cover', async () => {
    const { fake, connect, createPost, scheduler, platformPublishStore } = await createThreadsApp();
    const threadsProfile = await connect('THREADS', 'threads');
    await connect('INSTAGRAM_REELS', 'instagram');
    const instagramFile = `uploads/${seller}/clip/video-ig.mp4`;

    const created = await createPost({
      caption: 'Shared caption for every channel #ThaiFood',
      platforms: ['INSTAGRAM_REELS', 'THREADS'],
      platformVideoS3Keys: { INSTAGRAM_REELS: instagramFile, THREADS: instagramFile },
      coverImageS3Key: `uploads/${seller}/clip/cover.jpg`,
      platformSettings: {
        INSTAGRAM_REELS: { shareToFeed: true },
        THREADS: { caption: 'Short Threads caption', topicTag: '  #Thai Food  ' }
      }
    });
    expect(created.status).toBe(201);
    expect(created.body.post.platforms).toEqual(['INSTAGRAM_REELS', 'THREADS']);
    expect(created.body.post.platformSettings.THREADS).toEqual({ caption: 'Short Threads caption', topicTag: 'Thai Food' });

    const createRemote = vi.spyOn(fake, 'createPost');
    await scheduler.runOnce();
    const rows = await platformPublishStore.provider.listForPost(created.body.post.id as string);
    expect(rows.find(({ platform }) => platform === 'THREADS')!.providerPostId).toBeTruthy();
    const sent = createRemote.mock.calls.map(([input]) => input).find((input) => 'threads' in (input.platforms ?? {}));
    expect(sent).toMatchObject({
      body: 'Short Threads caption',
      profileIds: [threadsProfile],
      mediaUrls: [`https://r2.example/${instagramFile}?signature=1`]
    });
    // Only the topic: no cover, AI label or draft for Threads.
    expect(sent!.platforms).toEqual({ threads: { topic_tag: 'Thai Food' } });
  });

  it('sends no topic_tag without a topic', async () => {
    const { fake, connect, createPost, scheduler, platformPublishStore } = await createThreadsApp();
    await connect('THREADS', 'threads');
    const created = await createPost({});
    expect(created.status).toBe(201);
    await scheduler.runOnce();
    const [row] = await platformPublishStore.provider.listForPost(created.body.post.id as string);
    expect(fake.readPostInput(row!.providerPostId!)).toMatchObject({ body: 'New stock today', platforms: { threads: {} } });
  });

  it('refuses a Threads caption over 500 characters, the shared one included', async () => {
    const { connect, createPost } = await createThreadsApp();
    await connect('THREADS', 'threads');
    const issue = {
      status: 'error', code: 'PLATFORM_CAPTION_INVALID', platform: 'THREADS', reason: 'THREADS_CAPTION_TOO_LONG',
      maxLength: 500, unit: 'utf16_units',
      message: 'Threads posts must not exceed 500 characters. Shorten the Threads caption before posting.'
    };
    expect((await createPost({ caption: 'a'.repeat(501) })).body).toEqual(issue);
    expect((await createPost({ platformSettings: { THREADS: { caption: 'b'.repeat(501) } } })).body).toEqual(issue);
    // A long shared caption is fine when Threads has its own short one.
    expect((await createPost({ caption: 'c'.repeat(501), platformSettings: { THREADS: { caption: 'd'.repeat(500) } } })).status)
      .toBe(201);
  });

  it.each([
    { topicTag: 'Thai.Food' },
    { topicTag: 'R&D' },
    { topicTag: '   ' },
    { topicTag: '#' },
    { topicTag: '' },
    { topicTag: 'x'.repeat(51) }
  ])('refuses the topic $topicTag with THREADS_TOPIC_INVALID', async ({ topicTag }) => {
    const { connect, createPost } = await createThreadsApp();
    await connect('THREADS', 'threads');
    const refused = await createPost({ platformSettings: { THREADS: { topicTag } } });
    expect(refused.status).toBe(400);
    expect(refused.body).toMatchObject({ status: 'error', code: 'THREADS_TOPIC_INVALID' });
  });

  it('accepts a 50-character topic and a null topic, and refuses other Threads settings', async () => {
    const { connect, createPost } = await createThreadsApp();
    await connect('THREADS', 'threads');
    expect((await createPost({ platformSettings: { THREADS: { topicTag: `#${'ไ'.repeat(50)}` } } })).status).toBe(201);
    const withNull = await createPost({ platformSettings: { THREADS: { topicTag: null } } });
    expect(withNull.status).toBe(201);
    expect(withNull.body.post.platformSettings.THREADS).toEqual({});
    for (const settings of [{ topicTag: 5 }, { topicTag: 'ok', isAiGenerated: true }, { publishMode: 'PAGE_DRAFT' }]) {
      expect((await createPost({ platformSettings: { THREADS: settings } })).body.code).toBe('INVALID_PLATFORM_SETTINGS');
    }
  });

  it('allows 15 Threads posts per account in 24 hours', async () => {
    const { connect, createPost } = await createThreadsApp();
    await connect('THREADS', 'threads');
    for (let index = 0; index < 15; index += 1) {
      await createPost({ scheduledAt: new Date(nowMs + hour + index * 10 * 60 * 1000).toISOString() }).expect(201);
    }
    const refused = await createPost({ scheduledAt: new Date(nowMs + 5 * hour).toISOString() });
    expect(refused.status).toBe(409);
    expect(refused.body).toMatchObject({
      code: 'PLATFORM_DAILY_LIMIT_REACHED', platform: 'THREADS', limit: 15,
      message: 'Threads allows at most 15 posts per account in 24 hours. Choose another time.'
    });
  });

  it('shows Threads readiness only to an app that names it', async () => {
    const { app, connect } = await createThreadsApp();
    await connect('THREADS', 'threads');
    const older = await request(app).get('/social-connections/publishing-readiness').set('x-postdee-user-id', seller);
    expect(older.status).toBe(200);
    expect((older.body.connections as { platform: string }[]).map(({ platform }) => platform))
      .toEqual(['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS']);
    const current = await request(app).get('/social-connections/publishing-readiness')
      .set('x-postdee-user-id', seller).set('X-PostDee-Platforms', 'THREADS');
    expect(current.body.connections.at(-1)).toMatchObject({ platform: 'THREADS', state: 'ready' });
    for (const set of current.body.accountSets as { connections: { platform: string }[] }[]) {
      expect(set.connections.at(-1)).toMatchObject({ platform: 'THREADS' });
    }
  });
});

describe('Threads outside PostProxy publishing', () => {
  it('refuses Threads posts and daily-limit checks with PLATFORM_NOT_AVAILABLE', async () => {
    const app = createApp();
    const send = (path: string, body: Record<string, unknown>) =>
      request(app).post(path).set('x-postdee-user-id', seller).send(body);
    const notAvailable = { status: 'error', code: 'PLATFORM_NOT_AVAILABLE', message: 'Threads is not available yet' };

    const post = await send('/posts', {
      caption: 'hello', videoS3Key: `uploads/${seller}/clip/video.mp4`, subscriptionPlan: 'PRO',
      platforms: ['TIKTOK', 'THREADS'], platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' }, THREADS: {} }
    });
    expect(post.status).toBe(409);
    expect(post.body).toEqual(notAvailable);
    const check = await send('/posts/daily-limit-check', { posts: [{ platforms: ['THREADS'] }] });
    expect(check.status).toBe(409);
    expect(check.body).toEqual(notAvailable);
    const connect = await send('/social-connections/THREADS/connect', {});
    expect(connect.status).toBe(409);
    expect(connect.body).toEqual(notAvailable);
  });
});
