import express from 'express';
import request from 'supertest';
import { afterEach, describe, expect, it, vi } from 'vitest';

import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import { createInMemoryPublishQueue } from '../queue/publishQueue.js';
import { createSubscriptionStore } from '../subscriptions/subscriptionStore.js';
import { createUserStore } from '../users/userStore.js';
import { createPostMediaRetentionSweeper, type PostMediaRetentionStore } from './postMediaRetention.js';
import { registerPostRoutes } from './postRoutes.js';
import { createPostStore, releasedPostMediaGraceHours, type CreatePostInput } from './postStore.js';

const hourMs = 60 * 60 * 1000;
const hoursFromNow = (hours: number) => () => new Date(Date.now() + hours * hourMs);
const key = (userId: string, upload: string, file = 'clip.mp4') => `uploads/${userId}/${upload}/${file}`;

type Store = ReturnType<typeof createPostStore>;

const scheduled = () => new Date(Date.now() + 10 * 24 * hourMs).toISOString();

const createWaitingPost = (store: Store, input: Partial<CreatePostInput> & { userId?: string } = {}) => {
  const userId = input.userId ?? 'seller';
  return store.create({
    caption: 'Clip', videoS3Key: key(userId, 'clip'), platforms: ['TIKTOK'], scheduledAt: scheduled(),
    ...input, userId
  });
};

const sweep = async (store: Store, hours: number, deleteObject = vi.fn(async (_key: string): Promise<void> => undefined)) => {
  await createPostMediaRetentionSweeper({
    store: store as PostMediaRetentionStore, deleteObject, now: hoursFromNow(hours)
  }).runOnce();
  return deleteObject;
};

const deletedKeys = (deleteObject: ReturnType<typeof vi.fn>) =>
  deleteObject.mock.calls.map(([deleted]) => deleted as string).sort();

afterEach(() => {
  vi.restoreAllMocks();
});

describe('files of deleted posts', () => {
  it('keeps the owner-facing grace of one day', () => {
    expect(releasedPostMediaGraceHours).toBe(24);
  });

  it('deletes every file a deleted waiting post named, the platform copies and thumbnail included, a day later', async () => {
    vi.spyOn(console, 'log').mockImplementation(() => undefined);
    const store = createPostStore();
    const post = await createWaitingPost(store, {
      platforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'FACEBOOK_REELS'],
      platformVideoS3Keys: {
        // One black-bar copy serves two platforms.
        YOUTUBE_SHORTS: key('seller', 'portrait', 'portrait.mp4'),
        FACEBOOK_REELS: key('seller', 'portrait', 'portrait.mp4')
      },
      coverImageS3Key: key('seller', 'cover', 'cover.jpg'),
      thumbnailS3Key: key('seller', 'thumb', 'postdee-thumbnail.jpg')
    });

    await expect(store.remove({ postId: post.id, userId: 'seller' })).resolves.toBe(true);

    // Not inside the first day: the member may post the saved upload again.
    expect(await sweep(store, releasedPostMediaGraceHours - 1)).not.toHaveBeenCalled();

    const deleteObject = await sweep(store, releasedPostMediaGraceHours + 1);
    expect(deletedKeys(deleteObject)).toEqual([
      key('seller', 'clip'),
      key('seller', 'cover', 'cover.jpg'),
      key('seller', 'portrait', 'portrait.mp4'),
      key('seller', 'thumb', 'postdee-thumbnail.jpg')
    ].sort());

    // Recorded: nothing is deleted twice.
    expect(await sweep(store, releasedPostMediaGraceHours + 2)).not.toHaveBeenCalled();
  });

  it('keeps a file another waiting post still names, and deletes it once that post is deleted too', async () => {
    vi.spyOn(console, 'log').mockImplementation(() => undefined);
    const store = createPostStore();
    // One upload, one post per channel; the Facebook and YouTube posts share a black-bar copy.
    const portrait = key('seller', 'portrait', 'portrait.mp4');
    const tiktok = await createWaitingPost(store, { thumbnailS3Key: key('seller', 'thumb', 'thumb.jpg') });
    const facebook = await createWaitingPost(store, {
      platforms: ['FACEBOOK_REELS'], platformVideoS3Keys: { FACEBOOK_REELS: portrait },
      thumbnailS3Key: key('seller', 'thumb', 'thumb.jpg')
    });
    const youtube = await createWaitingPost(store, {
      platforms: ['YOUTUBE_SHORTS'], platformVideoS3Keys: { YOUTUBE_SHORTS: portrait }
    });

    await store.remove({ postId: facebook.id, userId: 'seller' });
    await store.remove({ postId: tiktok.id, userId: 'seller' });

    // The YouTube post still needs the clip and the black-bar copy. Only the
    // thumbnail is named by nobody any more.
    const first = await sweep(store, releasedPostMediaGraceHours + 1);
    expect(deletedKeys(first)).toEqual([key('seller', 'thumb', 'thumb.jpg')]);
    expect(await store.findOwned({ postId: youtube.id, userId: 'seller' })).toBeDefined();

    // The kept files are not deleted on later runs while the post waits.
    expect(await sweep(store, releasedPostMediaGraceHours + 2)).not.toHaveBeenCalled();

    // Released again, so the day of grace starts again.
    await store.remove({ postId: youtube.id, userId: 'seller' });
    expect(await sweep(store, releasedPostMediaGraceHours - 1)).not.toHaveBeenCalled();
    const last = await sweep(store, releasedPostMediaGraceHours + 1);
    expect(deletedKeys(last)).toEqual([key('seller', 'clip'), portrait].sort());
  });

  it('leaves a file a finished post still names to that post\'s media retention', async () => {
    const store = createPostStore();
    const sent = await createWaitingPost(store);
    await store.updateStatus({ postId: sent.id, status: 'PUBLISHED' });
    const waiting = await createWaitingPost(store, { platforms: ['YOUTUBE_SHORTS'] });

    await store.remove({ postId: waiting.id, userId: 'seller' });

    expect(await sweep(store, releasedPostMediaGraceHours + 1)).not.toHaveBeenCalled();
    await expect(store.hasDeletedMedia!({ userId: 'seller', storageKeys: [key('seller', 'clip')] })).resolves.toBe(false);
  });

  it('keeps a released file that a new post names again before the sweep', async () => {
    const store = createPostStore();
    const first = await createWaitingPost(store);
    await store.remove({ postId: first.id, userId: 'seller' });

    const again = await store.createWithinMonthlyLimit({
      userId: 'seller', caption: 'Again', videoS3Key: key('seller', 'clip'), platforms: ['TIKTOK'],
      monthlyPostUnitLimit: 100, now: new Date().toISOString()
    });
    expect(again).toMatchObject({ ok: true });

    expect(await sweep(store, releasedPostMediaGraceHours + 1)).not.toHaveBeenCalled();
  });

  it('refuses a new post naming a released file whose deletion has started', async () => {
    const store = createPostStore();
    const post = await createWaitingPost(store, { thumbnailS3Key: key('seller', 'thumb', 'thumb.jpg') });
    await store.remove({ postId: post.id, userId: 'seller' });
    vi.spyOn(console, 'log').mockImplementation(() => undefined);
    await sweep(store, releasedPostMediaGraceHours + 1);

    await expect(store.hasDeletedMedia!({ userId: 'seller', storageKeys: [key('seller', 'clip')] })).resolves.toBe(true);
    await expect(store.createWithinMonthlyLimit({
      userId: 'seller', caption: 'Again', videoS3Key: key('seller', 'clip'), platforms: ['TIKTOK'],
      monthlyPostUnitLimit: 100, now: new Date().toISOString()
    })).resolves.toEqual({ ok: false, reason: 'UPLOAD_MEDIA_EXPIRED' });
  });

  it('retries a failed deletion on later runs until it is recorded', async () => {
    const store = createPostStore();
    const post = await createWaitingPost(store, { coverImageS3Key: key('seller', 'cover', 'cover.jpg') });
    await store.remove({ postId: post.id, userId: 'seller' });
    const errors = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const logs = vi.spyOn(console, 'log').mockImplementation(() => undefined);
    // The cover fails; the clip goes if it comes first.
    const failing = vi.fn(async (storageKey: string) => {
      if (storageKey === key('seller', 'cover', 'cover.jpg')) throw new Error('storage unavailable');
    });

    await sweep(store, releasedPostMediaGraceHours + 1, failing);

    expect(errors).toHaveBeenCalledWith('Post media expiry incomplete', { code: 'POST_MEDIA_EXPIRY_INCOMPLETE', count: 1 });
    // After the failure no new file is claimed, so the clip may still wait.
    const clipClaimed = failing.mock.calls.some(([deleted]) => deleted === key('seller', 'clip'));
    // The file counts as gone already: no new post may name it.
    await expect(store.hasDeletedMedia!({ userId: 'seller', storageKeys: [key('seller', 'cover', 'cover.jpg')] }))
      .resolves.toBe(true);

    const retry = await sweep(store, releasedPostMediaGraceHours + 2);
    expect(deletedKeys(retry)).toEqual(clipClaimed
      ? [key('seller', 'cover', 'cover.jpg')]
      : [key('seller', 'clip'), key('seller', 'cover', 'cover.jpg')].sort());
    expect(logs).toHaveBeenLastCalledWith('Released post media deleted', { files: clipClaimed ? 0 : 1, retried: 1 });

    expect(await sweep(store, releasedPostMediaGraceHours + 3)).not.toHaveBeenCalled();
  });

  it('never looks at another owner when deciding whether a file is still named', async () => {
    vi.spyOn(console, 'log').mockImplementation(() => undefined);
    const store = createPostStore();
    // Same storage key text under another owner (keys are owner-scoped in practice).
    const mine = await createWaitingPost(store, { userId: 'seller-a', videoS3Key: 'uploads/shared-name/clip.mp4' });
    await createWaitingPost(store, { userId: 'seller-b', videoS3Key: 'uploads/shared-name/clip.mp4' });

    await store.remove({ postId: mine.id, userId: 'seller-a' });

    expect(deletedKeys(await sweep(store, releasedPostMediaGraceHours + 1))).toEqual(['uploads/shared-name/clip.mp4']);
    await expect(store.hasDeletedMedia!({ userId: 'seller-b', storageKeys: ['uploads/shared-name/clip.mp4'] }))
      .resolves.toBe(false);
  });

  it('logs counts only, never owners, posts or file names', async () => {
    const store = createPostStore();
    const post = await createWaitingPost(store, { coverImageS3Key: key('seller', 'cover', 'cover.jpg') });
    await store.remove({ postId: post.id, userId: 'seller' });
    const logs = vi.spyOn(console, 'log').mockImplementation(() => undefined);

    await sweep(store, releasedPostMediaGraceHours + 1);

    expect(logs).toHaveBeenCalledExactlyOnceWith('Released post media deleted', { files: 2, retried: 0 });
  });

  it('claims no new released files in a run after a deletion fails', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const store = createPostStore();
    for (const upload of ['one', 'two']) {
      const post = await createWaitingPost(store, { videoS3Key: key('seller', upload) });
      await store.remove({ postId: post.id, userId: 'seller' });
    }
    const failing = vi.fn(async (_key: string) => { throw new Error('storage unavailable'); });

    await sweep(store, releasedPostMediaGraceHours + 1, failing);

    expect(failing).toHaveBeenCalledOnce();
    // The other file was never claimed, so it can still be posted again.
    const claimed = await Promise.all(['one', 'two'].map((upload) =>
      store.hasDeletedMedia!({ userId: 'seller', storageKeys: [key('seller', upload)] })));
    expect(claimed.filter(Boolean)).toHaveLength(1);
  });

  it('forgets released files with the account', async () => {
    const store = createPostStore();
    const post = await createWaitingPost(store);
    await store.remove({ postId: post.id, userId: 'seller' });

    await store.deleteAllForUser!('seller');

    expect(await store.listReleasedMedia!({ releasedBefore: hoursFromNow(48)().toISOString(), limit: 10 })).toEqual([]);
  });
});

describe('DELETE /posts/:id and storage', () => {
  const userId = 'seller-delete';

  const appWith = (store: Store) => {
    const app = express();
    const router = express.Router();
    app.use(express.json());
    registerPostRoutes(
      router, store, createInMemoryPublishQueue(),
      (_request, response, next) => {
        response.locals.authUser = { id: userId, provider: 'mock', phoneVerified: true };
        next();
      },
      createUserStore(), createSubscriptionStore(), createInMemoryPlatformPublishStore()
    );
    app.use(router);
    return app;
  };

  it('answers at once without waiting for storage, and a failing storage never loses the deletion', async () => {
    const store = createPostStore();
    const app = appWith(store);
    const created = await request(app).post('/posts').send({
      clientRequestId: 'delete-me', caption: 'Clip', videoS3Key: key(userId, 'clip'),
      thumbnailS3Key: key(userId, 'thumb', 'postdee-thumbnail.jpg'),
      platforms: ['TIKTOK'], platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } }
    }).expect(201);

    await request(app).delete(`/posts/${created.body.post.id}`).expect(200, { status: 'ok' });
    await request(app).get(`/posts/${created.body.post.id}`).expect(404);
    await request(app).delete(`/posts/${created.body.post.id}`).expect(404);

    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    vi.spyOn(console, 'log').mockImplementation(() => undefined);
    const down = vi.fn(async (_key: string) => { throw new Error('storage unavailable'); });
    await sweep(store, releasedPostMediaGraceHours + 1, down);
    expect(down).toHaveBeenCalled();

    const up = await sweep(store, releasedPostMediaGraceHours + 2);
    expect(deletedKeys(up)).toEqual([key(userId, 'clip'), key(userId, 'thumb', 'postdee-thumbnail.jpg')].sort());
  });

  it('refuses a deleted clip with UPLOAD_MEDIA_EXPIRED but a deleted thumbnail with POST_THUMBNAIL_INVALID', async () => {
    const store = createPostStore();
    const app = appWith(store);
    const tiktok = { TIKTOK: { publishMode: 'INBOX_DRAFT' } };
    const created = await request(app).post('/posts').send({
      clientRequestId: 'first', caption: 'Clip', videoS3Key: key(userId, 'clip'),
      thumbnailS3Key: key(userId, 'thumb', 'postdee-thumbnail.jpg'), platforms: ['TIKTOK'], platformSettings: tiktok
    }).expect(201);
    await request(app).delete(`/posts/${created.body.post.id}`).expect(200);
    vi.spyOn(console, 'log').mockImplementation(() => undefined);
    await sweep(store, releasedPostMediaGraceHours + 1);

    const clip = await request(app).post('/posts').send({
      clientRequestId: 'again', caption: 'Clip', videoS3Key: key(userId, 'clip'), platforms: ['TIKTOK'], platformSettings: tiktok
    }).expect(409);
    expect(clip.body).toMatchObject({ code: 'UPLOAD_MEDIA_EXPIRED' });

    const thumbnail = await request(app).post('/posts').send({
      clientRequestId: 'new-clip', caption: 'Clip', videoS3Key: key(userId, 'new-clip'),
      thumbnailS3Key: key(userId, 'thumb', 'postdee-thumbnail.jpg'), platforms: ['TIKTOK'], platformSettings: tiktok
    }).expect(409);
    expect(thumbnail.body).toMatchObject({ code: 'POST_THUMBNAIL_INVALID' });
    // Sent again without it, as the app does.
    await request(app).post('/posts').send({
      clientRequestId: 'new-clip', caption: 'Clip', videoS3Key: key(userId, 'new-clip'), platforms: ['TIKTOK'], platformSettings: tiktok
    }).expect(201);
  });
});
