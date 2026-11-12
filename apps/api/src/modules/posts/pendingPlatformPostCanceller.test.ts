import { describe, expect, it, vi } from 'vitest';

import { createPendingPlatformPostCanceller } from './pendingPlatformPostCanceller.js';
import { addonUnitsAfterPlatformRemoval, createPostStore, omitPlatformEntry } from './postStore.js';

describe('removePlatform (memory post store)', () => {
  it('drops one platform from a queued multi-platform post and keeps its schedule', async () => {
    const store = createPostStore();
    const post = await store.create({
      userId: 'owner', caption: 'c', videoS3Key: 'v.mp4', platforms: ['TIKTOK', 'INSTAGRAM_REELS'],
      scheduledAt: '2026-11-13T01:00:00.000Z',
      platformTargets: { TIKTOK: { accountId: 'a', connectedAt: '2026-11-01T00:00:00.000Z' }, INSTAGRAM_REELS: { accountId: 'b', connectedAt: '2026-11-01T00:00:00.000Z' } }
    });

    const updatedBefore = post.updatedAt!;

    const updated = await store.removePlatform!({ postId: post.id, userId: 'owner', platform: 'TIKTOK' });

    expect(updated).toMatchObject({ platforms: ['INSTAGRAM_REELS'], scheduledAt: '2026-11-13T01:00:00.000Z', status: 'QUEUED' });
    expect(updated?.platformTargets).toEqual({ INSTAGRAM_REELS: { accountId: 'b', connectedAt: '2026-11-01T00:00:00.000Z' } });
    expect(Date.parse(updated!.updatedAt!)).toBeGreaterThan(Date.parse(updatedBefore));
  });

  it('leaves single-platform, other-owner and non-queued posts alone', async () => {
    const store = createPostStore();
    const single = await store.create({ userId: 'owner', caption: 'c', videoS3Key: 'v.mp4', platforms: ['TIKTOK'] });
    const mixed = await store.create({ userId: 'owner', caption: 'c', videoS3Key: 'v.mp4', platforms: ['TIKTOK', 'YOUTUBE_SHORTS'] });
    await store.updateStatus({ postId: mixed.id, status: 'PUBLISHING' });

    await expect(store.removePlatform!({ postId: single.id, userId: 'owner', platform: 'TIKTOK' })).resolves.toBeUndefined();
    await expect(store.removePlatform!({ postId: single.id, userId: 'other', platform: 'TIKTOK' })).resolves.toBeUndefined();
    await expect(store.removePlatform!({ postId: mixed.id, userId: 'owner', platform: 'TIKTOK' })).resolves.toBeUndefined();
    expect((await store.findOwned({ postId: mixed.id, userId: 'owner' }))?.platforms).toEqual(['TIKTOK', 'YOUTUBE_SHORTS']);
  });

  it('returns add-on units before monthly units', () => {
    expect(addonUnitsAfterPlatformRemoval(2)).toBe(1);
    expect(addonUnitsAfterPlatformRemoval(0)).toBe(0);
    expect(addonUnitsAfterPlatformRemoval(undefined)).toBe(0);
    expect(omitPlatformEntry({ TIKTOK: 1, YOUTUBE_SHORTS: 2 }, 'TIKTOK')).toEqual({ YOUTUBE_SHORTS: 2 });
    expect(omitPlatformEntry(undefined, 'TIKTOK')).toBeUndefined();
  });
});

describe('createPendingPlatformPostCanceller', () => {
  it('removes single-platform posts from the queue and trims the rest, counting both', async () => {
    const store = createPostStore();
    const publishQueue = { remove: vi.fn(async () => undefined) };
    const only = await store.create({ userId: 'owner', caption: 'c', videoS3Key: 'v.mp4', platforms: ['FACEBOOK_REELS'] });
    const mixed = await store.create({ userId: 'owner', caption: 'c', videoS3Key: 'v.mp4', platforms: ['FACEBOOK_REELS', 'TIKTOK'] });
    const unrelated = await store.create({ userId: 'owner', caption: 'c', videoS3Key: 'v.mp4', platforms: ['TIKTOK'] });

    const result = await createPendingPlatformPostCanceller({ postStore: store, publishQueue })({
      userId: 'owner', platform: 'FACEBOOK_REELS'
    });

    expect(result).toEqual({ removedPosts: 1, trimmedPosts: 1 });
    expect(publishQueue.remove).toHaveBeenCalledExactlyOnceWith(only.id);
    const remaining = await store.list({ userId: 'owner' });
    expect(remaining.map((post) => post.id).sort()).toEqual([mixed.id, unrelated.id].sort());
    expect(remaining.find((post) => post.id === mixed.id)?.platforms).toEqual(['TIKTOK']);
  });
});
