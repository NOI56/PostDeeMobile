import request from 'supertest';
import type { AutomaticPlatform } from './modules/reminders/reminderChannels.js';
import { describe, expect, it, vi } from 'vitest';

import { createApp } from './app.js';
import { readServerConfig } from './config/env.js';
import { createFakePostProxyClient } from './modules/postProxy/fakePostProxyClient.js';
import { PostProxyApiError, PostProxyRequestError } from './modules/postProxy/postProxyClient.js';
import { createInMemoryPlatformPublishStore } from './modules/platformPublishes/platformPublishStore.js';
import type { Platform } from './modules/posts/postStore.js';
import { createInMemorySocialConnectionStore } from './modules/socialConnections/socialConnectionStore.js';
import type { VideoStorage } from './modules/storage/videoStorage.js';
import type { PostProxyScheduleGuard } from './modules/postProxy/postProxyScheduleGuard.js';
import type { PublishScheduler } from './workers/publishScheduler.js';

// SOCIAL_PUBLISHER=postproxy: caption edits, reschedules, publish now, cancel
// and disconnects keep PostProxy's copy of a waiting post in step.
const startMs = Date.parse('2026-11-22T10:00:00.000Z');
const seller = 'seller';
const minute = 60_000;
const second = 1_000;

const postProxyEnv = {
  SOCIAL_PUBLISHER: 'postproxy',
  POSTPROXY_API_KEY: 'postproxy-test-key',
  POSTPROXY_WEBHOOK_SECRET: 'whsec-changes-test',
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

const slugs = { TIKTOK: 'tiktok', YOUTUBE_SHORTS: 'youtube', INSTAGRAM_REELS: 'instagram', FACEBOOK_REELS: 'facebook', THREADS: 'threads' } as const;
// Automatic platforms only.
const settingsFor = {
  TIKTOK: { publishMode: 'INBOX_DRAFT' },
  YOUTUBE_SHORTS: { title: 'First title', visibility: 'public', madeForKids: false, containsSyntheticMedia: false },
  INSTAGRAM_REELS: { shareToFeed: true },
  FACEBOOK_REELS: { publishMode: 'PUBLISH' },
  THREADS: {}
} satisfies Record<AutomaticPlatform, Record<string, unknown>> as Partial<Record<Platform, Record<string, unknown>>>;

const transient = () => new PostProxyRequestError({ operation: 'test', kind: 'network' });
const refused = () => new PostProxyApiError({ operation: 'test', status: 422, kind: 'validation' });

const createChangesApp = async (env: Record<string, string> = {}) => {
  let currentMs = startMs;
  const now = () => new Date(currentMs);
  const fake = createFakePostProxyClient({ now });
  const socialConnectionStore = createInMemorySocialConnectionStore();
  const platformPublishStore = createInMemoryPlatformPublishStore();
  const app = createApp({
    config: readServerConfig({ ...postProxyEnv, ...env }),
    postProxyClient: fake,
    socialConnectionStore,
    platformPublishStore,
    videoStorage: videoStorage(),
    now
  });
  const group = await fake.createProfileGroup({ name: 'set 1', idempotencyKey: 'changes-group' });
  await socialConnectionStore.savePostProxyGroup!({ userId: seller, setNumber: 1, groupId: group.id });
  const profiles: Partial<Record<Platform, string>> = {};
  const connect = async (platform: AutomaticPlatform) => {
    const slug = slugs[platform];
    const profile = fake.simulateConnection({ groupId: group.id, platform: slug, platformId: `${slug}-1` });
    profiles[platform] = profile.id;
    await socialConnectionStore.upsert({
      userId: seller, platform, provider: 'POSTPROXY', postPeerAccountId: profile.id,
      externalAccountId: slug === 'facebook' ? 'page-1' : `${slug}-1`,
      ...(slug === 'facebook' ? { providerPlacementId: 'page-1' } : {})
    });
  };
  const scheduler = app.locals.publishScheduler as PublishScheduler;
  const as = (method: 'get' | 'patch' | 'post' | 'delete', path: string) =>
    request(app)[method](path).set('x-postdee-user-id', seller).set('x-postdee-subscription-plan', 'PRO');
  const createPost = async (platforms: Platform[], scheduledAt?: string) => {
    const response = await as('post', '/posts').send({
      caption: 'Launch day', videoS3Key: `uploads/${seller}/clip/video.mp4`, subscriptionPlan: 'PRO', platforms,
      platformSettings: Object.fromEntries(platforms.map((platform) => [platform, settingsFor[platform]])),
      ...(scheduledAt ? { scheduledAt } : {})
    });
    expect(response.status).toBe(201);
    return response.body.post as { id: string; updatedAt: string; scheduledAt?: string };
  };
  const rowsOf = (postId: string) => platformPublishStore.provider.listForPost(postId);
  const remoteIdOf = async (postId: string, platform: Platform) =>
    (await rowsOf(postId)).find((row) => row.platform === platform)?.providerPostId;
  const readPost = async (postId: string) => (await as('get', `/posts/${postId}`)).body.post;
  return {
    app, fake, socialConnectionStore, platformPublishStore, group, profiles, connect, scheduler, as, createPost,
    rowsOf, remoteIdOf, readPost,
    setNow: (ms: number) => { currentMs = ms; },
    at: (msFromStart: number) => new Date(startMs + msFromStart).toISOString()
  };
};

describe('PostProxy caption edits', () => {
  it('sends the caption to accepted rows 6:01 before the time and closes the window at 5:59', async () => {
    const harness = await createChangesApp();
    await harness.connect('INSTAGRAM_REELS');
    const scheduledAt = harness.at(60 * minute);
    const post = await harness.createPost(['INSTAGRAM_REELS'], scheduledAt);
    await harness.scheduler.runOnce();
    const remoteId = (await harness.remoteIdOf(post.id, 'INSTAGRAM_REELS'))!;

    harness.setNow(Date.parse(scheduledAt) - 6 * minute - second);
    const edited = await harness.as('patch', `/posts/${post.id}/caption`).send({ caption: 'Edited caption' });
    expect(edited.status).toBe(200);
    expect(edited.body.post.caption).toBe('Edited caption');
    expect(harness.fake.readPostInput(remoteId)).toMatchObject({ body: 'Edited caption', scheduledAt });

    harness.setNow(Date.parse(scheduledAt) - 6 * minute + second);
    const updatePost = vi.spyOn(harness.fake, 'updatePost');
    const closed = await harness.as('patch', `/posts/${post.id}/caption`).send({ caption: 'Too late' });
    expect(closed.status).toBe(409);
    expect(closed.body).toMatchObject({ code: 'POST_EDIT_WINDOW_CLOSED', minutesBefore: 6 });
    expect(updatePost).not.toHaveBeenCalled();
    expect((await harness.readPost(post.id)).caption).toBe('Edited caption');
  });

  it('sends the YouTube title in its platform parameters', async () => {
    const harness = await createChangesApp();
    await harness.connect('YOUTUBE_SHORTS');
    const post = await harness.createPost(['YOUTUBE_SHORTS'], harness.at(60 * minute));
    await harness.scheduler.runOnce();
    const remoteId = (await harness.remoteIdOf(post.id, 'YOUTUBE_SHORTS'))!;

    await harness.as('patch', `/posts/${post.id}/caption`).send({ caption: 'Description', youtubeTitle: 'New title' }).expect(200);

    expect(harness.fake.readPostInput(remoteId)).toMatchObject({
      body: 'Description',
      platforms: { youtube: { title: 'New title', privacy_status: 'public', made_for_kids: false } }
    });
  });

  it('answers POST_EDIT_WINDOW_CLOSED when PostProxy refuses, and 503 when it cannot be reached, changing nothing', async () => {
    const harness = await createChangesApp();
    await harness.connect('TIKTOK');
    const post = await harness.createPost(['TIKTOK'], harness.at(60 * minute));
    await harness.scheduler.runOnce();
    const remoteId = (await harness.remoteIdOf(post.id, 'TIKTOK'))!;

    harness.fake.failNext(refused());
    const refusal = await harness.as('patch', `/posts/${post.id}/caption`).send({ caption: 'Refused' });
    expect(refusal.status).toBe(409);
    expect(refusal.body).toMatchObject({ code: 'POST_EDIT_WINDOW_CLOSED', minutesBefore: 6 });

    harness.fake.failNext(transient());
    const unavailable = await harness.as('patch', `/posts/${post.id}/caption`).send({ caption: 'Unavailable' });
    expect(unavailable.status).toBe(503);
    expect(unavailable.body).toMatchObject({ code: 'PUBLISH_QUEUE_UNAVAILABLE' });

    expect((await harness.readPost(post.id)).caption).toBe('Launch day');
    expect(harness.fake.readPostInput(remoteId)?.body).toBe('Launch day');
    // The 503s did not keep the owner's operation ticket: account deletion is not blocked.
    await harness.as('delete', '/account').expect(200);
  });

  it('puts already changed platforms back when a later platform fails', async () => {
    const harness = await createChangesApp();
    await harness.connect('TIKTOK');
    await harness.connect('INSTAGRAM_REELS');
    const post = await harness.createPost(['TIKTOK', 'INSTAGRAM_REELS'], harness.at(60 * minute));
    await harness.scheduler.runOnce();
    const tiktokId = (await harness.remoteIdOf(post.id, 'TIKTOK'))!;
    const instagramId = (await harness.remoteIdOf(post.id, 'INSTAGRAM_REELS'))!;
    const realUpdate = harness.fake.updatePost.bind(harness.fake);
    let calls = 0;
    vi.spyOn(harness.fake, 'updatePost').mockImplementation(async (id, input, options) => {
      calls += 1;
      if (calls === 2) throw transient();
      return realUpdate(id, input, options);
    });

    await harness.as('patch', `/posts/${post.id}/caption`).send({ caption: 'Half done' }).expect(503);

    expect(harness.fake.readPostInput(tiktokId)?.body).toBe('Launch day');
    expect(harness.fake.readPostInput(instagramId)?.body).toBe('Launch day');
    expect((await harness.readPost(post.id)).caption).toBe('Launch day');
  });

  it('changes rows still in the outbox locally and moves them to the next generation', async () => {
    const harness = await createChangesApp();
    await harness.connect('TIKTOK');
    const post = await harness.createPost(['TIKTOK'], harness.at(60 * minute));
    const updatePost = vi.spyOn(harness.fake, 'updatePost');

    await harness.as('patch', `/posts/${post.id}/caption`).send({ caption: 'Before hand-over' }).expect(200);
    expect(updatePost).not.toHaveBeenCalled();
    expect((await harness.rowsOf(post.id))[0]).toMatchObject({ providerGeneration: 1 });

    const createPost = vi.spyOn(harness.fake, 'createPost');
    await harness.scheduler.runOnce();
    expect(createPost).toHaveBeenCalledWith(expect.objectContaining({
      body: 'Before hand-over', idempotencyKey: `pd:${post.id}:TIKTOK:g1`
    }));
  });

  it('deletes a create that was in flight with the old caption', async () => {
    const harness = await createChangesApp();
    await harness.connect('TIKTOK');
    const post = await harness.createPost(['TIKTOK'], harness.at(60 * minute));
    const realCreate = harness.fake.createPost.bind(harness.fake);
    const deletePost = vi.spyOn(harness.fake, 'deletePost');
    vi.spyOn(harness.fake, 'createPost').mockImplementationOnce(async (input) => {
      // The member edits the caption while PostProxy creates the old version.
      await harness.as('patch', `/posts/${post.id}/caption`).send({ caption: 'Edited meanwhile' }).expect(200);
      return realCreate(input);
    });

    await harness.scheduler.runOnce();
    expect(deletePost).toHaveBeenCalledWith('post_1');
    await harness.scheduler.runOnce();
    const remoteId = (await harness.remoteIdOf(post.id, 'TIKTOK'))!;
    expect(remoteId).not.toBe('post_1');
    expect(harness.fake.readPostInput(remoteId)?.body).toBe('Edited meanwhile');
  });
});

describe('PostProxy reschedule', () => {
  it('moves accepted rows at 6:01, refuses at 5:59 and refuses posts set to publish now', async () => {
    const harness = await createChangesApp();
    await harness.connect('INSTAGRAM_REELS');
    const scheduledAt = harness.at(60 * minute);
    const post = await harness.createPost(['INSTAGRAM_REELS'], scheduledAt);
    await harness.scheduler.runOnce();
    const remoteId = (await harness.remoteIdOf(post.id, 'INSTAGRAM_REELS'))!;
    const later = harness.at(3 * 60 * minute);

    harness.setNow(Date.parse(scheduledAt) - 6 * minute - second);
    const moved = await harness.as('patch', `/posts/${post.id}`).send({ scheduledAt: later });
    expect(moved.status).toBe(200);
    expect(moved.body.post.scheduledAt).toBe(later);
    expect(harness.fake.readPostInput(remoteId)?.scheduledAt).toBe(later);
    expect((await harness.rowsOf(post.id))[0]?.providerNextAttemptAt).toBe(new Date(Date.parse(later) + 15 * minute).toISOString());

    harness.setNow(Date.parse(later) - 6 * minute + second);
    const closed = await harness.as('patch', `/posts/${post.id}`).send({ scheduledAt: harness.at(5 * 60 * minute) });
    expect(closed.status).toBe(409);
    expect(closed.body).toMatchObject({ code: 'POST_EDIT_WINDOW_CLOSED', minutesBefore: 6 });

    const now = await harness.createPost(['INSTAGRAM_REELS']);
    const postNow = await harness.as('patch', `/posts/${now.id}`).send({ scheduledAt: harness.at(10 * 60 * minute) });
    expect(postNow.status).toBe(409);
    expect(postNow.body.code).toBe('POST_EDIT_WINDOW_CLOSED');
  });

  it('keeps the old time when PostProxy refuses or cannot be reached', async () => {
    const harness = await createChangesApp();
    await harness.connect('TIKTOK');
    const scheduledAt = harness.at(60 * minute);
    const post = await harness.createPost(['TIKTOK'], scheduledAt);
    await harness.scheduler.runOnce();

    harness.fake.failNext(refused());
    expect((await harness.as('patch', `/posts/${post.id}`).send({ scheduledAt: harness.at(120 * minute) })).body.code)
      .toBe('POST_EDIT_WINDOW_CLOSED');
    harness.fake.failNext(transient());
    await harness.as('patch', `/posts/${post.id}`).send({ scheduledAt: harness.at(120 * minute) }).expect(503);
    expect((await harness.readPost(post.id)).scheduledAt).toBe(scheduledAt);
  });
});

describe('PostProxy publish now', () => {
  it('deletes accepted rows at PostProxy and has the outbox create them again without a time', async () => {
    const harness = await createChangesApp();
    await harness.connect('TIKTOK');
    await harness.connect('INSTAGRAM_REELS');
    const scheduledAt = harness.at(60 * minute);
    const post = await harness.createPost(['TIKTOK', 'INSTAGRAM_REELS'], scheduledAt);
    await harness.scheduler.runOnce();
    const oldIds = [await harness.remoteIdOf(post.id, 'TIKTOK'), await harness.remoteIdOf(post.id, 'INSTAGRAM_REELS')];

    harness.setNow(Date.parse(scheduledAt) - 5 * minute - second);
    const published = await harness.as('post', `/posts/${post.id}/publish-now`);
    expect(published.status).toBe(200);
    expect(published.body.post.scheduledAt).toBeUndefined();
    for (const id of oldIds) await expect(harness.fake.getPost(id!)).rejects.toMatchObject({ kind: 'not_found' });
    expect((await harness.rowsOf(post.id)).map((row) => [row.providerPostId, row.providerGeneration]))
      .toEqual([[undefined, 1], [undefined, 1]]);

    const createPost = vi.spyOn(harness.fake, 'createPost');
    await harness.scheduler.runOnce();
    expect(createPost).toHaveBeenCalledTimes(2);
    for (const [input] of createPost.mock.calls) {
      expect(input.scheduledAt).toBeUndefined();
      expect(input.idempotencyKey).toMatch(/:g1$/);
    }
  });

  it('answers success without changes within 5 minutes of the time', async () => {
    const harness = await createChangesApp();
    await harness.connect('TIKTOK');
    const scheduledAt = harness.at(60 * minute);
    const post = await harness.createPost(['TIKTOK'], scheduledAt);
    await harness.scheduler.runOnce();
    const remoteId = (await harness.remoteIdOf(post.id, 'TIKTOK'))!;
    const deletePost = vi.spyOn(harness.fake, 'deletePost');

    harness.setNow(Date.parse(scheduledAt) - 5 * minute + second);
    const response = await harness.as('post', `/posts/${post.id}/publish-now`);
    expect(response.status).toBe(200);
    expect(response.body.post.scheduledAt).toBe(scheduledAt);
    expect(deletePost).not.toHaveBeenCalled();
    expect(await harness.remoteIdOf(post.id, 'TIKTOK')).toBe(remoteId);
  });

  it('keeps the schedule when PostProxy cannot delete, recreating what it already deleted', async () => {
    const harness = await createChangesApp();
    await harness.connect('TIKTOK');
    await harness.connect('INSTAGRAM_REELS');
    const scheduledAt = harness.at(60 * minute);
    const post = await harness.createPost(['TIKTOK', 'INSTAGRAM_REELS'], scheduledAt);
    await harness.scheduler.runOnce();
    const realDelete = harness.fake.deletePost.bind(harness.fake);
    let calls = 0;
    vi.spyOn(harness.fake, 'deletePost').mockImplementation(async (id, options) => {
      calls += 1;
      if (calls === 2) throw transient();
      return realDelete(id, options);
    });

    const response = await harness.as('post', `/posts/${post.id}/publish-now`);
    expect(response.status).toBe(503);
    expect(response.body.code).toBe('PUBLISH_QUEUE_UNAVAILABLE');
    expect((await harness.readPost(post.id)).scheduledAt).toBe(scheduledAt);
    // The first platform was deleted: it is created again with its time.
    const createPost = vi.spyOn(harness.fake, 'createPost');
    await harness.scheduler.runOnce();
    expect(createPost).toHaveBeenCalledTimes(1);
    expect(createPost.mock.calls[0]![0]).toMatchObject({ scheduledAt });
  });

  it('changes rows still in the outbox locally', async () => {
    const harness = await createChangesApp();
    await harness.connect('TIKTOK');
    const post = await harness.createPost(['TIKTOK'], harness.at(60 * minute));
    const deletePost = vi.spyOn(harness.fake, 'deletePost');

    await harness.as('post', `/posts/${post.id}/publish-now`).expect(200);
    expect(deletePost).not.toHaveBeenCalled();
    const createPost = vi.spyOn(harness.fake, 'createPost');
    await harness.scheduler.runOnce();
    expect(createPost.mock.calls[0]![0].scheduledAt).toBeUndefined();
  });
});

describe('PostProxy cancel', () => {
  it('deletes accepted rows at PostProxy before the local delete and its refund at 5:01', async () => {
    const harness = await createChangesApp();
    await harness.connect('TIKTOK');
    const scheduledAt = harness.at(60 * minute);
    const post = await harness.createPost(['TIKTOK'], scheduledAt);
    await harness.scheduler.runOnce();
    const remoteId = (await harness.remoteIdOf(post.id, 'TIKTOK'))!;
    const used = async () => (await harness.as('get', '/billing/subscription')).body.subscription.usedPostsThisMonth;
    const usedBefore = await used();

    harness.setNow(Date.parse(scheduledAt) - 5 * minute - second);
    await harness.as('delete', `/posts/${post.id}`).expect(200);

    await expect(harness.fake.getPost(remoteId)).rejects.toMatchObject({ kind: 'not_found' });
    await harness.as('get', `/posts/${post.id}`).expect(404);
    expect(await used()).toBe(usedBefore - 1);
  });

  it('refuses at 4:59 once PostProxy holds a platform, but always cancels rows still in the outbox', async () => {
    const harness = await createChangesApp();
    await harness.connect('TIKTOK');
    const scheduledAt = harness.at(60 * minute);
    const accepted = await harness.createPost(['TIKTOK'], scheduledAt);
    await harness.scheduler.runOnce();
    const outboxOnly = await harness.createPost(['TIKTOK'], scheduledAt);

    harness.setNow(Date.parse(scheduledAt) - 5 * minute + second);
    const refusedCancel = await harness.as('delete', `/posts/${accepted.id}`);
    expect(refusedCancel.status).toBe(409);
    expect(refusedCancel.body).toMatchObject({ code: 'POST_CANCEL_WINDOW_CLOSED' });
    expect((await harness.readPost(accepted.id)).status).toBe('QUEUED');

    await harness.as('delete', `/posts/${outboxOnly.id}`).expect(200);
    await harness.as('get', `/posts/${outboxOnly.id}`).expect(404);
  });

  it('keeps the post when PostProxy cannot delete, and accepts a post PostProxy no longer has', async () => {
    const harness = await createChangesApp();
    await harness.connect('TIKTOK');
    const post = await harness.createPost(['TIKTOK'], harness.at(60 * minute));
    await harness.scheduler.runOnce();
    const remoteId = (await harness.remoteIdOf(post.id, 'TIKTOK'))!;

    harness.fake.failNext(transient());
    const unavailable = await harness.as('delete', `/posts/${post.id}`);
    expect(unavailable.status).toBe(503);
    expect(unavailable.body.code).toBe('PUBLISH_QUEUE_UNAVAILABLE');
    expect((await harness.readPost(post.id)).status).toBe('QUEUED');

    await harness.fake.deletePost(remoteId);
    await harness.as('delete', `/posts/${post.id}`).expect(200);
  });
});

describe('PostProxy disconnect', () => {
  it('cancels the account\'s waiting platforms as FAILED and settles the post once', async () => {
    const harness = await createChangesApp();
    await harness.connect('TIKTOK');
    await harness.connect('INSTAGRAM_REELS');
    const both = await harness.createPost(['TIKTOK', 'INSTAGRAM_REELS'], harness.at(60 * minute));
    const tiktokOnly = await harness.createPost(['TIKTOK'], harness.at(60 * minute));
    await harness.scheduler.runOnce();
    const tiktokIds = [await harness.remoteIdOf(both.id, 'TIKTOK'), await harness.remoteIdOf(tiktokOnly.id, 'TIKTOK')];

    await harness.as('delete', '/social-connections/TIKTOK').expect(200);

    for (const id of tiktokIds) await expect(harness.fake.getPost(id!)).rejects.toMatchObject({ kind: 'not_found' });
    const single = await harness.readPost(tiktokOnly.id);
    expect(single.status).toBe('FAILED');
    expect(single.platformResults).toEqual([
      expect.objectContaining({ platform: 'TIKTOK', status: 'FAILED', errorMessage: 'Publishing to this platform failed. Please try again later.' })
    ]);
    const mixed = await harness.readPost(both.id);
    expect(mixed.status).toBe('QUEUED');
    expect(mixed.platformResults).toEqual(expect.arrayContaining([
      expect.objectContaining({ platform: 'TIKTOK', status: 'FAILED' }),
      expect.objectContaining({ platform: 'INSTAGRAM_REELS', status: 'PENDING' })
    ]));
  });
});

describe('PostProxy account deletion', () => {
  it('deletes waiting PostProxy posts before the groups', async () => {
    const harness = await createChangesApp();
    await harness.connect('TIKTOK');
    await harness.createPost(['TIKTOK'], harness.at(60 * minute));
    await harness.scheduler.runOnce();
    const callsBefore = harness.fake.calls.length;

    await harness.as('delete', '/account').expect(200);

    const calls = harness.fake.calls.slice(callsBefore);
    expect(calls.indexOf('deletePost')).toBeGreaterThanOrEqual(0);
    expect(calls.indexOf('deletePost')).toBeLessThan(calls.indexOf('deleteProfileGroup'));
  });

  it('still deletes the account when PostProxy cannot delete a post, because the group goes with it', async () => {
    const harness = await createChangesApp();
    await harness.connect('TIKTOK');
    await harness.createPost(['TIKTOK'], harness.at(60 * minute));
    await harness.scheduler.runOnce();
    harness.fake.failNext(transient());

    await harness.as('delete', '/account').expect(200);
    await expect(harness.fake.getProfileGroup(harness.group.id)).rejects.toMatchObject({ kind: 'not_found' });
  });
});

describe('Facebook Page draft availability', () => {
  it('reports pageDraftEnabled false with the PostProxy publisher and true otherwise', async () => {
    const harness = await createChangesApp();
    const postProxy = await harness.as('get', '/social-connections').expect(200);
    const facebookOf = (body: { connections: Array<{ platform: string }>; accountSets: Array<{ connections: Array<{ platform: string }> }> }) => [
      body.connections.find((status) => status.platform === 'FACEBOOK_REELS'),
      body.accountSets[0]!.connections.find((status) => status.platform === 'FACEBOOK_REELS')
    ];
    expect(facebookOf(postProxy.body)).toEqual([
      expect.objectContaining({ pageDraftEnabled: false }), expect.objectContaining({ pageDraftEnabled: false })
    ]);
    expect(postProxy.body.connections.find((status: { platform: string }) => status.platform === 'TIKTOK'))
      .not.toHaveProperty('pageDraftEnabled');

    const other = createApp({ config: readServerConfig({}), socialConnectionStore: createInMemorySocialConnectionStore() });
    const legacy = await request(other).get('/social-connections').set('x-postdee-user-id', seller).expect(200);
    expect(facebookOf(legacy.body)).toEqual([
      expect.objectContaining({ pageDraftEnabled: true }), expect.objectContaining({ pageDraftEnabled: true })
    ]);
  });
});

describe('Instagram through Facebook sign-in', () => {
  // 2026-12-16: Instagram's own sign-in handed phones to the Instagram app,
  // so the app offers Facebook sign-in where PostProxy connects Instagram.
  it('is offered with the PostProxy publisher and refused where PostPeer connects', async () => {
    const harness = await createChangesApp();
    const postProxy = await harness.as('get', '/social-connections').expect(200);
    const instagramOf = (body: { connections: Array<{ platform: string }>; accountSets: Array<{ connections: Array<{ platform: string }> }> }) => [
      body.connections.find((status) => status.platform === 'INSTAGRAM_REELS'),
      body.accountSets[0]!.connections.find((status) => status.platform === 'INSTAGRAM_REELS')
    ];
    expect(instagramOf(postProxy.body)).toEqual([
      expect.objectContaining({ facebookLoginAvailable: true }), expect.objectContaining({ facebookLoginAvailable: true })
    ]);
    expect(postProxy.body.connections.find((status: { platform: string }) => status.platform === 'TIKTOK'))
      .not.toHaveProperty('facebookLoginAvailable');

    const other = createApp({ config: readServerConfig({}), socialConnectionStore: createInMemorySocialConnectionStore() });
    const legacy = await request(other).get('/social-connections').set('x-postdee-user-id', seller).expect(200);
    expect(instagramOf(legacy.body)).toEqual([
      expect.objectContaining({ facebookLoginAvailable: false }), expect.objectContaining({ facebookLoginAvailable: false })
    ]);
    const refused = await request(other).post('/social-connections/INSTAGRAM_REELS/connect')
      .set('x-postdee-user-id', seller).send({ instagramLogin: 'facebook' }).expect(409);
    expect(refused.body.code).toBe('SOCIAL_CONNECTION_LOGIN_NOT_AVAILABLE');
  });
});

describe('PostProxy schedule guard wiring', () => {
  it('runs on the scheduler poll in postproxy mode only', async () => {
    const harness = await createChangesApp();
    const guard = harness.app.locals.postProxyScheduleGuard as PostProxyScheduleGuard;
    const runIfDue = vi.spyOn(guard, 'runIfDue');
    await harness.scheduler.runOnce();
    expect(runIfDue).toHaveBeenCalledTimes(1);

    expect(createApp({ config: readServerConfig({}) }).locals.postProxyScheduleGuard).toBeUndefined();
  });
});

describe('PostProxy change rules, refunds and due times', () => {
  it('answers every post with its change rules: cancel closes only once PostProxy holds a platform', async () => {
    const harness = await createChangesApp();
    await harness.connect('TIKTOK');
    const created = await harness.as('post', '/posts').send({
      caption: 'Launch day', videoS3Key: `uploads/${seller}/clip/video.mp4`, subscriptionPlan: 'PRO',
      platforms: ['TIKTOK'], platformSettings: { TIKTOK: settingsFor.TIKTOK }, scheduledAt: harness.at(60 * minute)
    }).expect(201);
    const outboxOnly = { captionEditClosesSecondsBefore: 360, rescheduleClosesSecondsBefore: 360, cancelClosesSecondsBefore: null };
    expect(created.body.post.changeRules).toEqual(outboxOnly);
    expect((await harness.readPost(created.body.post.id)).changeRules).toEqual(outboxOnly);

    await harness.scheduler.runOnce();
    const held = { captionEditClosesSecondsBefore: 360, rescheduleClosesSecondsBefore: 360, cancelClosesSecondsBefore: 300 };
    expect((await harness.readPost(created.body.post.id)).changeRules).toEqual(held);
    const listed = (await harness.as('get', '/posts')).body.posts.find((post: { id: string }) => post.id === created.body.post.id);
    expect(listed.changeRules).toEqual(held);
    const edited = await harness.as('patch', `/posts/${created.body.post.id}/caption`).send({ caption: 'Edited' }).expect(200);
    expect(edited.body.post.changeRules).toEqual(held);
  });

  it('refuses a new time within 6 minutes from now, whatever the current time', async () => {
    const harness = await createChangesApp();
    await harness.connect('TIKTOK');
    const post = await harness.createPost(['TIKTOK'], harness.at(2 * 60 * minute));
    await harness.scheduler.runOnce();

    const tooSoon = await harness.as('patch', `/posts/${post.id}`).send({ scheduledAt: harness.at(5 * minute) });
    expect(tooSoon.status).toBe(409);
    expect(tooSoon.body).toMatchObject({ code: 'POST_EDIT_WINDOW_CLOSED', minutesBefore: 6 });
    expect((await harness.readPost(post.id)).scheduledAt).toBe(harness.at(2 * 60 * minute));
    await harness.as('patch', `/posts/${post.id}`).send({ scheduledAt: harness.at(7 * minute) }).expect(200);
  });

  it('sends a post created two days ago when the seller taps publish now', async () => {
    const harness = await createChangesApp();
    await harness.connect('TIKTOK');
    const post = await harness.createPost(['TIKTOK'], harness.at(3 * 24 * 60 * minute));
    await harness.scheduler.runOnce();
    const firstId = await harness.remoteIdOf(post.id, 'TIKTOK');

    harness.setNow(startMs + 2 * 24 * 60 * minute);
    await harness.as('post', `/posts/${post.id}/publish-now`).expect(200);
    const createPost = vi.spyOn(harness.fake, 'createPost');
    await harness.scheduler.runOnce();

    expect(createPost).toHaveBeenCalledTimes(1);
    expect(createPost.mock.calls[0]![0].scheduledAt).toBeUndefined();
    const read = await harness.readPost(post.id);
    expect(read.status).toBe('QUEUED');
    expect(read.platformResults).toEqual([expect.objectContaining({ platform: 'TIKTOK', status: 'PENDING' })]);
    expect(await harness.remoteIdOf(post.id, 'TIKTOK')).not.toBe(firstId);
  });

  it('shows the returned credit on a platform PostProxy refused, and gives the unit back', async () => {
    const harness = await createChangesApp();
    await harness.connect('TIKTOK');
    await harness.connect('INSTAGRAM_REELS');
    const used = async () => (await harness.as('get', '/billing/subscription')).body.subscription.usedPostsThisMonth;
    const post = await harness.createPost(['TIKTOK', 'INSTAGRAM_REELS']);
    const usedBefore = await used();
    harness.fake.failNext(refused());
    await harness.scheduler.runOnce();

    const read = await harness.readPost(post.id);
    expect(read.platformResults).toEqual(expect.arrayContaining([
      expect.objectContaining({ platform: 'TIKTOK', status: 'FAILED', refunded: true }),
      expect.objectContaining({ platform: 'INSTAGRAM_REELS', status: 'PENDING' })
    ]));
    expect(read.platformResults.find((result: { platform: string }) => result.platform === 'INSTAGRAM_REELS'))
      .not.toHaveProperty('refunded');
    expect(read).not.toHaveProperty('refundedPlatforms');
    expect(await used()).toBe(usedBefore - 1);
  });

  it('deletes the PostProxy post too when creation is rolled back after the outbox handed it over', async () => {
    const harness = await createChangesApp();
    await harness.connect('TIKTOK');
    const provider = harness.platformPublishStore.provider;
    const ensurePending = provider.ensurePending.bind(provider);
    const publishing = harness.app.locals.postProxyPublishing as { sendOutboxOnce: () => Promise<void> };
    let handedOver: string | undefined;
    vi.spyOn(provider, 'ensurePending').mockImplementationOnce(async (input) => {
      await ensurePending(input);
      // The outbox picks the rows up before this step fails.
      await publishing.sendOutboxOnce();
      handedOver = (await provider.listForPost(input.postId))[0]?.providerPostId;
      throw new Error('queue bookkeeping failed');
    });
    const errors = vi.spyOn(console, 'error').mockImplementation(() => undefined);

    const response = await harness.as('post', '/posts').send({
      caption: 'Launch day', videoS3Key: `uploads/${seller}/clip/video.mp4`, subscriptionPlan: 'PRO',
      platforms: ['TIKTOK'], platformSettings: { TIKTOK: settingsFor.TIKTOK }
    });
    errors.mockRestore();

    expect(response.status).toBe(503);
    expect(handedOver).toBeDefined();
    await expect(harness.fake.getPost(handedOver!)).rejects.toMatchObject({ kind: 'not_found' });
    expect((await harness.as('get', '/posts')).body.posts).toEqual([]);
  });
});

describe('other publishers', () => {
  it('answer posts with the earlier change rules', async () => {
    const app = createApp({ config: readServerConfig({}), now: () => new Date(startMs) });
    const created = await request(app).post('/posts').set('x-postdee-user-id', seller).send({
      caption: 'Launch day', videoS3Key: `uploads/${seller}/clip/video.mp4`, subscriptionPlan: 'PRO',
      platforms: ['TIKTOK'], platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } },
      scheduledAt: new Date(startMs + 60 * minute).toISOString()
    }).expect(201);
    const earlier = { captionEditClosesSecondsBefore: 60, rescheduleClosesSecondsBefore: null, cancelClosesSecondsBefore: null };
    expect(created.body.post.changeRules).toEqual(earlier);
    const read = await request(app).get(`/posts/${created.body.post.id}`).set('x-postdee-user-id', seller).expect(200);
    expect(read.body.post.changeRules).toEqual(earlier);
  });

  it('keep the 60-second caption edit window and local-only changes for posts without a provider', async () => {
    let currentMs = startMs;
    const app = createApp({ config: readServerConfig({}), now: () => new Date(currentMs) });
    const created = await request(app).post('/posts').set('x-postdee-user-id', seller).send({
      caption: 'Launch day', videoS3Key: `uploads/${seller}/clip/video.mp4`, subscriptionPlan: 'PRO',
      platforms: ['TIKTOK'], platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } },
      scheduledAt: new Date(startMs + 60 * minute).toISOString()
    }).expect(201);
    currentMs = startMs + 60 * minute - 2 * minute;
    const edited = await request(app).patch(`/posts/${created.body.post.id}/caption`).set('x-postdee-user-id', seller)
      .send({ caption: 'Two minutes before' });
    expect(edited.status).toBe(200);
    const nowResponse = await request(app).post(`/posts/${created.body.post.id}/publish-now`).set('x-postdee-user-id', seller);
    expect(nowResponse.status).toBe(200);
    expect(nowResponse.body.publishJob).toBeDefined();
  });
});
