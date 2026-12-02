import { describe, expect, it, vi } from 'vitest';

import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import type { Platform, QueuedPost } from '../posts/postStore.js';
import { createFakePostProxyClient } from './fakePostProxyClient.js';
import { postProxyPostLostMessage } from './postProxyPublishing.js';
import { createPostProxyPostSync } from './postProxyPostSync.js';

// A post one platform already received (live, or failed with its unit kept)
// is a delivery record: deleting it must not erase it or return that unit.
const now = '2026-12-03T10:00:00.000Z';
const at = '2026-12-03T09:00:00.000Z';

const createHarness = async (platforms: Platform[]) => {
  const client = createFakePostProxyClient();
  const deletePost = vi.spyOn(client, 'deletePost');
  const platformPublishStore = createInMemoryPlatformPublishStore();
  const provider = platformPublishStore.provider;
  const settlePost = vi.fn(async () => undefined);
  const sync = createPostProxyPostSync({ client, platformPublishStore, settlePost, now: () => new Date(now) });
  const post: QueuedPost = {
    id: 'p1', userId: 'owner', caption: 'Launch', videoS3Key: 'uploads/owner/clip.mp4', platforms,
    scheduledAt: at, status: 'QUEUED', createdAt: at, updatedAt: at, publishProvider: 'POSTPROXY'
  };
  await provider.ensurePending({ postId: 'p1', userId: 'owner', platforms, nextAttemptAt: at, dueAt: at });
  const accept = (platform: Platform, providerPostId: string) => provider.markAccepted({
    postId: 'p1', platform, generation: 0, providerPostId, acceptedAt: at, nextCheckAt: now, dueAt: at
  });
  const publish = async (platform: Platform, providerPostId: string) => {
    await accept(platform, providerPostId);
    await provider.complete({
      postId: 'p1', platform, expectedProviderPostId: providerPostId,
      outcome: { status: 'PUBLISHED', deliveryOutcome: 'LIVE', publishedAt: now }
    });
  };
  const rowOf = async (platform: Platform) => (await provider.listForPost('p1')).find((row) => row.platform === platform);
  return { sync, provider, post, accept, publish, rowOf, deletePost, settlePost };
};

describe('PostProxy post sync with a platform already delivered', () => {
  it('keeps the post, cancels the platform still in the outbox and settles the post', async () => {
    const { sync, post, publish, rowOf, deletePost, settlePost } = await createHarness(['TIKTOK', 'INSTAGRAM_REELS']);
    await publish('TIKTOK', 'pp_tiktok');

    const remove = vi.fn(async () => true);
    await expect(sync.cancelPost({ post, remove })).resolves.toBe(false);
    expect(remove).not.toHaveBeenCalled();

    await expect(sync.keepDeliveredPost({ post })).resolves.toEqual({ cancelledPlatforms: ['INSTAGRAM_REELS'] });
    expect(await rowOf('TIKTOK')).toMatchObject({ status: 'PUBLISHED' });
    expect(await rowOf('INSTAGRAM_REELS')).toMatchObject({ status: 'FAILED', refundable: true });
    expect(deletePost).not.toHaveBeenCalled();
    expect(settlePost).toHaveBeenCalledWith('p1', 'owner');
  });

  it('deletes a waiting platform PostProxy accepted before failing it', async () => {
    const { sync, post, publish, accept, rowOf, deletePost } = await createHarness(['TIKTOK', 'INSTAGRAM_REELS']);
    await publish('TIKTOK', 'pp_tiktok');
    await accept('INSTAGRAM_REELS', 'pp_instagram');

    await expect(sync.keepDeliveredPost({ post })).resolves.toEqual({ cancelledPlatforms: ['INSTAGRAM_REELS'] });
    expect(deletePost).toHaveBeenCalledWith('pp_instagram');
    expect(await rowOf('INSTAGRAM_REELS')).toMatchObject({ status: 'FAILED', refundable: true });
  });

  it('treats a failure whose unit was kept as delivered, and a refunded one as not', async () => {
    const kept = await createHarness(['TIKTOK', 'INSTAGRAM_REELS']);
    await kept.accept('TIKTOK', 'pp_tiktok');
    await kept.provider.complete({
      postId: 'p1', platform: 'TIKTOK', expectedProviderPostId: 'pp_tiktok',
      outcome: { status: 'FAILED', errorMessage: 'Rejected' }
    });
    await expect(kept.sync.keepDeliveredPost({ post: kept.post })).resolves.toEqual({ cancelledPlatforms: ['INSTAGRAM_REELS'] });

    const refunded = await createHarness(['TIKTOK', 'INSTAGRAM_REELS']);
    await refunded.provider.complete({
      postId: 'p1', platform: 'TIKTOK', expectedProviderPostId: null, refundable: true,
      outcome: { status: 'FAILED', errorMessage: postProxyPostLostMessage }
    });
    await expect(refunded.sync.keepDeliveredPost({ post: refunded.post })).resolves.toBeUndefined();
    expect(refunded.settlePost).not.toHaveBeenCalled();
    const remove = vi.fn(async () => true);
    await expect(refunded.sync.cancelPost({ post: refunded.post, remove })).resolves.toBe(true);
    expect(remove).toHaveBeenCalledTimes(1);
  });

  it('changes nothing for a post no platform received yet', async () => {
    const { sync, post, rowOf, settlePost } = await createHarness(['TIKTOK', 'INSTAGRAM_REELS']);
    await expect(sync.keepDeliveredPost({ post })).resolves.toBeUndefined();
    expect(await rowOf('INSTAGRAM_REELS')).toMatchObject({ status: 'PENDING' });
    expect(settlePost).not.toHaveBeenCalled();
  });

  it('keeps a single-platform post whose only platform is live but not yet settled', async () => {
    const { sync, post, publish, settlePost } = await createHarness(['TIKTOK']);
    await publish('TIKTOK', 'pp_tiktok');
    const remove = vi.fn(async () => true);

    await expect(sync.cancelPost({ post, remove, onProviderFailure: 'continue' })).resolves.toBe(false);
    expect(remove).not.toHaveBeenCalled();
    await expect(sync.keepDeliveredPost({ post })).resolves.toEqual({ cancelledPlatforms: [] });
    expect(settlePost).toHaveBeenCalledWith('p1', 'owner');
  });

  it('never removes a platform that was already delivered from its post', async () => {
    const { sync, post, publish, rowOf } = await createHarness(['TIKTOK', 'INSTAGRAM_REELS']);
    await publish('TIKTOK', 'pp_tiktok');
    const remove = vi.fn(async () => ({ ...post, platforms: ['INSTAGRAM_REELS'] as Platform[] }));

    await expect(sync.removePlatform({ post, platform: 'TIKTOK', remove, onProviderFailure: 'continue' }))
      .resolves.toBeUndefined();
    expect(remove).not.toHaveBeenCalled();
    expect(await rowOf('TIKTOK')).toMatchObject({ status: 'PUBLISHED' });

    // A platform still waiting leaves as before.
    await expect(sync.removePlatform({ post, platform: 'INSTAGRAM_REELS', remove })).resolves.toBeDefined();
    expect(remove).toHaveBeenCalledTimes(1);
  });
});
