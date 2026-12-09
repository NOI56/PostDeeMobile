import { describe, expect, it } from 'vitest';

import {
  PostIdempotencyKeyReusedError,
  createPostStore,
  type CreatePostWithinMonthlyLimitInput
} from './postStore.js';

describe('createPostStore', () => {
  it('uses included monthly units first and keeps bank allocations across rollover and plan upgrades', async () => {
    const store = createPostStore({ monthlyAddonStore: {
      readCredits: async () => ({ postUnits: 100, aiCaptions: 50 })
    } });
    const input: CreatePostWithinMonthlyLimitInput = { userId: 'persistent-bank', caption: 'Bank allocation',
      videoS3Key: 'uploads/persistent-bank/video.mp4', platforms: ['TIKTOK'],
      monthlyPostUnitLimit: 1, includeMonthlyAddons: true, now: '2026-10-31T23:59:59.000Z' };
    await store.createWithinMonthlyLimit(input);
    const mixed = await store.createWithinMonthlyLimit({ ...input,
      platforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'] });
    expect(mixed.ok).toBe(true);
    expect(await store.countMonthlyPostUnits(input)).toBe(1);
    expect(await store.countAddonPostUnits(input)).toBe(3);
    await store.createWithinMonthlyLimit({ ...input, now: '2026-11-01T00:00:00.000Z' });
    expect(await store.countAddonPostUnits(input)).toBe(3);
    await store.createWithinMonthlyLimit({ ...input, monthlyPostUnitLimit: 250 });
    expect(await store.countAddonPostUnits(input)).toBe(3);
    if (!mixed.ok) throw new Error('Expected queued post');
    await store.remove({ userId: input.userId, postId: mixed.post.id });
    expect(await store.countAddonPostUnits(input)).toBe(0);
  });

  it('keeps concurrent addon submissions with the same client request id idempotent across the credit read', async () => {
    const store = createPostStore({ monthlyAddonStore: {
      readCredits: async () => ({ postUnits: 100, aiCaptions: 50 })
    } });
    const input: CreatePostWithinMonthlyLimitInput = {
      userId: 'addon-idempotent', clientRequestId: 'same-draft', caption: 'One post',
      videoS3Key: 'uploads/addon-idempotent/video.mp4', platforms: ['TIKTOK'],
      monthlyPostUnitLimit: 0, includeMonthlyAddons: true, now: '2026-10-21T00:00:00.000Z'
    };
    const results = await Promise.all(Array.from({ length: 10 }, () => store.createWithinMonthlyLimit(input)));
    expect(results.filter(result => result.ok && result.created)).toHaveLength(1);
    expect(results.filter(result => result.ok && !result.created)).toHaveLength(9);
    expect(await store.countMonthlyPostUnits(input)).toBe(0);
    expect(await store.countAddonPostUnits(input)).toBe(1);
  });

  it('uses bank units once under concurrent reservations and preserves replay after month rollover', async () => {
    const store = createPostStore({ monthlyAddonStore: {
      readCredits: async () => ({ postUnits: 100, aiCaptions: 50 })
    } });
    const input: CreatePostWithinMonthlyLimitInput = {
      userId: 'addon-owner', caption: 'Addon post', videoS3Key: 'uploads/addon-owner/video.mp4',
      platforms: ['TIKTOK'], monthlyPostUnitLimit: 0, includeMonthlyAddons: true,
      now: '2026-10-31T23:59:59.000Z'
    };
    const results = await Promise.all(Array.from({ length: 102 }, (_, index) =>
      store.createWithinMonthlyLimit({ ...input, clientRequestId: `addon-${index}` })));
    expect(results.filter((result) => result.ok)).toHaveLength(100);
    expect(await store.countMonthlyPostUnits(input)).toBe(0);
    expect(await store.countAddonPostUnits(input)).toBe(100);
    expect(await store.createWithinMonthlyLimit({ ...input, clientRequestId: 'addon-0',
      now: '2026-11-01T00:00:00.000Z' })).toMatchObject({ ok: true, created: false });
    expect(await store.createWithinMonthlyLimit({ ...input, clientRequestId: 'new-month',
      now: '2026-11-01T00:00:00.000Z' })).toEqual({ ok: false });
    expect(await store.createWithinMonthlyLimit({ ...input, clientRequestId: 'disabled',
      includeMonthlyAddons: false })).toEqual({ ok: false });
  });

  it('counts monthly platform units through the dedicated bounded usage API', async () => {
    const store = createPostStore();
    await store.createWithinMonthlyLimit({
      userId: 'seller-monthly-usage',
      caption: 'June units',
      videoS3Key: 'uploads/seller-monthly-usage/june.mp4',
      platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
      monthlyPostUnitLimit: 10,
      now: '2026-06-30T23:59:59.000Z'
    });
    await store.createWithinMonthlyLimit({
      userId: 'seller-monthly-usage',
      caption: 'July units',
      videoS3Key: 'uploads/seller-monthly-usage/july.mp4',
      platforms: ['INSTAGRAM_REELS'],
      monthlyPostUnitLimit: 10,
      now: '2026-07-01T00:00:00.000Z'
    });

    await expect(
      store.countMonthlyPostUnits({
        userId: 'seller-monthly-usage',
        now: '2026-06-15T10:00:00.000Z'
      })
    ).resolves.toBe(2);
  });

  it('checks monthly units and creates atomically for concurrent requests', async () => {
    const store = createPostStore();
    const createPost = (suffix: string) =>
      store.createWithinMonthlyLimit({
        userId: 'seller-concurrent',
        caption: `Concurrent ${suffix}`,
        videoS3Key: `uploads/seller-concurrent/${suffix}.mp4`,
        platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
        monthlyPostUnitLimit: 3,
        now: '2026-06-15T10:00:00.000Z'
      });

    const results = await Promise.all([createPost('a'), createPost('b')]);

    expect(results.filter((result) => result.ok)).toHaveLength(1);
    expect(results.filter((result) => !result.ok)).toHaveLength(1);
    await expect(store.list({ userId: 'seller-concurrent' })).resolves.toHaveLength(1);
  });

  // Basic's welcome grant (2026-12-07): a fixed window, not the calendar month.
  it('counts and spends a welcome-grant window atomically across a month boundary', async () => {
    const store = createPostStore();
    const quotaWindow = { start: '2026-12-20T00:00:00.000Z', end: '2027-01-19T00:00:00.000Z' };
    const create = (suffix: string, platforms: Array<'TIKTOK' | 'YOUTUBE_SHORTS' | 'INSTAGRAM_REELS'>, now: string,
      window: typeof quotaWindow | null = quotaWindow) =>
      store.createWithinMonthlyLimit({ userId: 'seller-window', caption: suffix,
        videoS3Key: `uploads/seller-window/${suffix}.mp4`, platforms, monthlyPostUnitLimit: 5,
        ...(window ? { quotaWindow: window } : {}), now });

    // Posted before the window (on a paid plan): never counted in it.
    expect((await create('before', ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS'], '2026-12-19T23:59:59.000Z', null)).ok)
      .toBe(true);
    expect((await create('december', ['TIKTOK', 'YOUTUBE_SHORTS'], '2026-12-25T00:00:00.000Z')).ok).toBe(true);
    const concurrent = await Promise.all([
      create('january-a', ['TIKTOK', 'YOUTUBE_SHORTS'], '2027-01-05T00:00:00.000Z'),
      create('january-b', ['TIKTOK', 'YOUTUBE_SHORTS'], '2027-01-05T00:00:00.000Z')
    ]);
    expect(concurrent.filter((result) => result.ok)).toHaveLength(1);
    await expect(store.countMonthlyPostUnits({ userId: 'seller-window', now: '2027-01-05T00:00:00.000Z', quotaWindow }))
      .resolves.toBe(4);
    // The calendar month (a paid plan's count) never counts posts paid for by
    // the welcome grant (2026-12-10).
    await expect(store.countMonthlyPostUnits({ userId: 'seller-window', now: '2027-01-05T00:00:00.000Z' })).resolves.toBe(0);
    expect((await create('last', ['TIKTOK'], '2027-01-10T00:00:00.000Z')).ok).toBe(true);
    expect((await create('over', ['TIKTOK'], '2027-01-10T00:00:00.000Z')).ok).toBe(false);
    // Nothing is left at or after the window's end.
    const fresh = createPostStore();
    expect((await fresh.createWithinMonthlyLimit({ userId: 'seller-late', caption: 'late', videoS3Key: 'uploads/seller-late/late.mp4',
      platforms: ['TIKTOK'], monthlyPostUnitLimit: 5, quotaWindow, now: quotaWindow.end })).ok).toBe(false);
  });

  it('replays the same client request inside the atomic quota operation without charging twice', async () => {
    const store = createPostStore();
    const input: CreatePostWithinMonthlyLimitInput = {
      userId: 'seller-idempotent',
      clientRequestId: 'draft-123',
      caption: 'โพสต์ครั้งเดียว',
      videoS3Key: 'uploads/seller-idempotent/video.mp4',
      mediaContentFingerprint: 'a'.repeat(64),
      platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
      monthlyPostUnitLimit: 2,
      now: '2026-06-15T10:00:00.000Z'
    };

    const first = await store.createWithinMonthlyLimit(input);
    const replay = await store.createWithinMonthlyLimit({
      ...input,
      videoS3Key: 'uploads/seller-idempotent/retry-upload.mp4',
      monthlyPostUnitLimit: 0
    });

    expect(first).toMatchObject({ ok: true, created: true });
    expect(replay).toMatchObject({
      ok: true,
      created: false,
      post: { id: first.ok ? first.post.id : '' }
    });
    await expect(store.list({ userId: input.userId })).resolves.toHaveLength(1);
  });

  it('rejects reusing a client request id for a different publishing intent', async () => {
    const store = createPostStore();
    const input: CreatePostWithinMonthlyLimitInput = {
      userId: 'seller-intent-conflict',
      clientRequestId: 'draft-conflict',
      caption: 'Original caption',
      videoS3Key: 'uploads/seller-intent-conflict/video.mp4',
      platforms: ['TIKTOK'],
      monthlyPostUnitLimit: 3,
      now: '2026-06-15T10:00:00.000Z'
    };

    await store.createWithinMonthlyLimit(input);
    await expect(
      store.createWithinMonthlyLimit({ ...input, caption: 'Changed caption' })
    ).rejects.toBeInstanceOf(PostIdempotencyKeyReusedError);
  });

  it('rejects changed media and accepts legacy retries only with the original media keys', async () => {
    const store = createPostStore();
    const input: CreatePostWithinMonthlyLimitInput = {
      userId: 'seller-media-conflict', clientRequestId: 'media-conflict',
      caption: 'Unchanged text', videoS3Key: 'uploads/original.mp4',
      coverImageS3Key: 'uploads/original.jpg', platforms: ['TIKTOK'],
      monthlyPostUnitLimit: 3, now: '2026-06-15T10:00:00.000Z'
    };
    await store.createWithinMonthlyLimit(input);
    await expect(store.createWithinMonthlyLimit({ ...input, monthlyPostUnitLimit: 0 }))
      .resolves.toMatchObject({ ok: true, created: false });
    for (const changed of [
      { videoS3Key: 'uploads/replaced.mp4' },
      { coverImageS3Key: 'uploads/replaced.jpg' }
    ]) {
      await expect(store.createWithinMonthlyLimit({ ...input, ...changed }))
        .rejects.toBeInstanceOf(PostIdempotencyKeyReusedError);
    }
    const fingerprintInput = { ...input, clientRequestId: 'with-fingerprint', mediaContentFingerprint: 'a'.repeat(64) };
    await store.createWithinMonthlyLimit(fingerprintInput);
    await expect(store.createWithinMonthlyLimit({ ...fingerprintInput, mediaContentFingerprint: 'b'.repeat(64) }))
      .rejects.toBeInstanceOf(PostIdempotencyKeyReusedError);
    await expect(store.list({ userId: input.userId })).resolves.toHaveLength(2);
  });

  it('reports one aggregate queued-or-publishing backlog total', async () => {
    const store = createPostStore();
    const queued = await store.create({
      userId: 'seller-queued',
      caption: 'queued',
      videoS3Key: 'uploads/queued.mp4',
      platforms: ['YOUTUBE_SHORTS']
    });
    const publishing = await store.create({
      userId: 'seller-publishing',
      caption: 'publishing',
      videoS3Key: 'uploads/publishing.mp4',
      platforms: ['YOUTUBE_SHORTS']
    });

    await store.claimForPublish({
      postId: publishing.id,
      expectedRunAt: publishing.scheduledAt ?? publishing.createdAt
    });
    await store.updateStatus({ postId: queued.id, status: 'FAILED' });
    await store.create({
      userId: 'seller-still-queued',
      caption: 'future queued',
      videoS3Key: 'uploads/future.mp4',
      platforms: ['YOUTUBE_SHORTS'],
      scheduledAt: '2030-01-01T00:00:00.000Z'
    });
    // PostProxy holds its own schedule: not a backlog for the in-process publisher.
    await store.create({
      userId: 'seller-postproxy', caption: 'held by PostProxy', videoS3Key: 'uploads/postproxy.mp4',
      platforms: ['TIKTOK'], publishProvider: 'POSTPROXY'
    });

    expect(await store.countPublishBacklog()).toBe(2);
  });

  it('keeps optional cover metadata with a queued post', async () => {
    const store = createPostStore();

    const post = await store.create({
      userId: 'seller-cover',
      caption: 'Post with a cover',
      videoS3Key: 'uploads/seller-cover/video/clip.mp4',
      coverImageS3Key: 'uploads/seller-cover/cover/cover.jpg',
      coverFrameTimeMs: 2_500,
      platforms: ['INSTAGRAM_REELS']
    });

    expect(post).toMatchObject({
      coverImageS3Key: 'uploads/seller-cover/cover/cover.jpg',
      coverFrameTimeMs: 2_500
    });
    await expect(store.list({ userId: 'seller-cover' })).resolves.toEqual([post]);
  });

  it('claims a queued post for publish only once', async () => {
    const store = createPostStore();
    const post = await store.create({
      userId: 'seller-1',
      caption: 'Queued post',
      videoS3Key: 'uploads/video.mp4',
      platforms: ['TIKTOK']
    });

    expect(
      await store.claimForPublish({
        postId: post.id,
        expectedRunAt: '2026-06-01T00:00:00.000Z'
      })
    ).toBe(true);

    const [claimedPost] = await store.list({ userId: 'seller-1' });
    expect(claimedPost.status).toBe('PUBLISHING');
    expect(
      await store.claimForPublish({
        postId: post.id,
        expectedRunAt: '2026-06-01T00:00:00.000Z'
      })
    ).toBe(false);
  });

  it('does not claim a rescheduled post from a stale queue job', async () => {
    const store = createPostStore();
    const oldRunAt = '2026-06-01T01:00:00.000Z';
    const newRunAt = '2026-06-01T02:00:00.000Z';
    const post = await store.create({
      userId: 'seller-1',
      caption: 'Scheduled post',
      videoS3Key: 'uploads/scheduled.mp4',
      platforms: ['TIKTOK'],
      scheduledAt: oldRunAt
    });

    await store.reschedule({
      postId: post.id,
      userId: 'seller-1',
      expectedScheduledAt: oldRunAt,
      scheduledAt: newRunAt
    });

    expect(
      await store.claimForPublish({
        postId: post.id,
        expectedRunAt: oldRunAt
      })
    ).toBe(false);

    const [queuedPost] = await store.list({ userId: 'seller-1' });
    expect(queuedPost.status).toBe('QUEUED');
    expect(
      await store.claimForPublish({
        postId: post.id,
        expectedRunAt: newRunAt
      })
    ).toBe(true);
  });

  it('uses compare-and-set schedule transitions for compensation and publish-now', async () => {
    const store = createPostStore();
    const originalRunAt = '2026-06-02T10:00:00.000Z';
    const replacementRunAt = '2026-06-03T10:00:00.000Z';
    const post = await store.create({
      userId: 'seller-transition',
      caption: 'Race-safe transition',
      videoS3Key: 'uploads/seller-transition/video.mp4',
      platforms: ['TIKTOK'],
      scheduledAt: originalRunAt
    });

    await expect(
      store.reschedule({
        postId: post.id,
        userId: post.userId,
        expectedScheduledAt: originalRunAt,
        scheduledAt: replacementRunAt
      })
    ).resolves.toMatchObject({ scheduledAt: replacementRunAt });
    await expect(
      store.reschedule({
        postId: post.id,
        userId: post.userId,
        expectedScheduledAt: originalRunAt,
        scheduledAt: '2026-06-04T10:00:00.000Z'
      })
    ).resolves.toBeUndefined();

    const readyPost = await store.publishNow({
      postId: post.id,
      userId: post.userId,
      expectedScheduledAt: replacementRunAt
    });
    expect(readyPost).toMatchObject({ id: post.id });
    expect(readyPost?.scheduledAt).toBeUndefined();
  });

  it('never refuses or takes an add-on unit for an unlimited (null limit) post, and still counts it', async () => {
    const store = createPostStore({ monthlyAddonStore: { readCredits: async () => ({ postUnits: 100, aiCaptions: 50 }) } });
    const now = '2026-06-15T10:00:00.000Z';
    for (let index = 0; index < 3; index += 1) {
      const result = await store.createWithinMonthlyLimit({ userId: 'business', caption: 'Unlimited',
        videoS3Key: `uploads/business/${index}.mp4`, platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
        monthlyPostUnitLimit: null, includeMonthlyAddons: true, now });
      expect(result).toMatchObject({ ok: true, created: true });
      if (result.ok) expect(result.post.addonPostUnits).toBeUndefined();
    }
    expect(await store.countMonthlyPostUnits({ userId: 'business', now })).toBe(6);
    expect(await store.countAddonPostUnits({ userId: 'business' })).toBe(0);
  });

  it('lists the posts of one owner near a time range, plus every waiting post without a schedule, for the daily limit', async () => {
    const store = createPostStore();
    const create = (userId: string, createdAt: string, scheduledAt?: string) => store.createWithinMonthlyLimit({
      userId, caption: 'x', videoS3Key: `uploads/${userId}/${createdAt}.mp4`, platforms: ['TIKTOK'],
      monthlyPostUnitLimit: 100, now: createdAt, ...(scheduledAt ? { scheduledAt } : {}) });
    await create('owner', '2026-06-01T00:00:00.000Z', '2026-06-15T12:00:00.000Z');
    await create('owner', '2026-06-01T00:00:00.000Z', '2026-06-25T12:00:00.000Z');
    await create('owner', '2026-06-02T00:00:00.000Z');
    await create('other', '2026-06-15T00:00:00.000Z');
    const listed = await store.listForPlatformDailyLimit!({ userId: 'owner',
      from: '2026-06-14T00:00:00.000Z', to: '2026-06-16T00:00:00.000Z' });
    expect(listed.map((post) => post.scheduledAt ?? 'post now')).toEqual(['2026-06-15T12:00:00.000Z', 'post now']);
  });

  it('keeps the account set a post was made for through edits, moves and platform removal', async () => {
    const store = createPostStore();
    const created = await store.createWithinMonthlyLimit({ userId: 'set-owner', caption: 'For set 2',
      videoS3Key: 'uploads/set-owner/video.mp4', platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
      scheduledAt: '2026-06-20T10:00:00.000Z', accountSet: 2, monthlyPostUnitLimit: 10,
      now: '2026-06-15T00:00:00.000Z' });
    if (!created.ok) throw new Error('Expected queued post');
    expect(created.post.accountSet).toBe(2);
    const moved = await store.reschedule({ postId: created.post.id, userId: 'set-owner',
      scheduledAt: '2026-06-21T10:00:00.000Z' });
    expect(moved?.accountSet).toBe(2);
    const edited = await store.updateCaption({ postId: created.post.id, userId: 'set-owner',
      expectedScheduledAt: '2026-06-21T10:00:00.000Z', expectedUpdatedAt: moved!.updatedAt!,
      caption: 'Edited', now: () => '2026-06-15T00:00:00.000Z' });
    expect(edited?.accountSet).toBe(2);
    expect((await store.removePlatform!({ postId: created.post.id, userId: 'set-owner',
      platform: 'YOUTUBE_SHORTS' }))?.accountSet).toBe(2);
    expect((await store.publishNow({ postId: created.post.id, userId: 'set-owner' }))?.accountSet).toBe(2);

    const unknown = await store.create({ userId: 'set-owner', caption: 'No set', videoS3Key: 'uploads/set-owner/b.mp4',
      platforms: ['TIKTOK'] });
    expect('accountSet' in unknown).toBe(false);
  });
});
