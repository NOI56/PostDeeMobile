import { describe, expect, it, vi } from 'vitest';

import { createInMemoryPlatformPublishStore } from '../platformPublishes/platformPublishStore.js';
import type { QueuedPost } from '../posts/postStore.js';
import { createFakePostProxyClient } from './fakePostProxyClient.js';
import { PostProxyChangeRefusedError, createPostProxyPostSync } from './postProxyPostSync.js';

// Direct TikTok rows (deliveryProvider 'TIKTOK') never reach PostProxy: they
// change locally before TikTok accepted them and not at all afterwards.
const now = '2026-11-29T10:00:00.000Z';
const at = '2026-11-29T12:00:00.000Z';
const later = '2026-11-29T14:00:00.000Z';

const createHarness = async () => {
  const client = createFakePostProxyClient();
  const deletePost = vi.spyOn(client, 'deletePost');
  const updatePost = vi.spyOn(client, 'updatePost');
  const platformPublishStore = createInMemoryPlatformPublishStore();
  const provider = platformPublishStore.provider;
  const settlePost = vi.fn(async () => undefined);
  const sync = createPostProxyPostSync({ client, platformPublishStore, settlePost, now: () => new Date(now) });
  const post: QueuedPost = {
    id: 'p1', userId: 'owner', caption: 'Launch', videoS3Key: 'uploads/owner/clip.mp4', platforms: ['TIKTOK'],
    platformSettings: { TIKTOK: { publishMode: 'INBOX_DRAFT' } }, scheduledAt: at, status: 'QUEUED',
    createdAt: now, updatedAt: now, publishProvider: 'POSTPROXY'
  };
  await provider.ensurePending({
    postId: 'p1', userId: 'owner', platforms: ['TIKTOK'], nextAttemptAt: now, dueAt: at, tikTokDirect: true
  });
  const row = async () => (await provider.listForPost('p1'))[0]!;
  const send = () => provider.markAccepted({
    postId: 'p1', platform: 'TIKTOK', generation: 0, providerPostId: 'v_pub_1', acceptedAt: at, nextCheckAt: at, dueAt: at
  });
  return { sync, provider, post, row, send, deletePost, updatePost, settlePost };
};

describe('PostProxy post sync with direct TikTok rows', () => {
  it('moves a waiting TikTok row to the new time without calling PostProxy', async () => {
    const { sync, post, row, deletePost, updatePost } = await createHarness();
    const next = { ...post, scheduledAt: later };
    await sync.changeWaitingPost({ previous: post, next, commit: async () => next });
    expect(await row()).toMatchObject({ providerDueAt: later, providerNextAttemptAt: later, providerGeneration: 1 });

    const now_ = { ...post, scheduledAt: undefined };
    await sync.publishNow({ post: next, commit: async () => now_ });
    expect(await row()).toMatchObject({ providerDueAt: now, providerNextAttemptAt: now, providerGeneration: 2 });
    expect(deletePost).not.toHaveBeenCalled();
    expect(updatePost).not.toHaveBeenCalled();
  });

  it('cancels a waiting TikTok row locally and keeps it waiting for its time until removed', async () => {
    const { sync, post, row, deletePost } = await createHarness();
    const remove = vi.fn(async () => false);
    await expect(sync.cancelPost({ post, remove })).resolves.toBe(false);
    // The in-flight generation is gone; it still waits for its time.
    expect(await row()).toMatchObject({ providerGeneration: 1, providerNextAttemptAt: at });
    expect(deletePost).not.toHaveBeenCalled();
  });

  it('refuses changes once TikTok accepted the row, and hooks leave it to the TikTok runner', async () => {
    const { sync, post, row, send, deletePost, updatePost, settlePost } = await createHarness();
    await send();
    const commit = vi.fn(async () => post);
    await expect(sync.changeWaitingPost({ previous: post, next: post, commit })).rejects.toBeInstanceOf(PostProxyChangeRefusedError);
    await expect(sync.publishNow({ post, commit })).rejects.toBeInstanceOf(PostProxyChangeRefusedError);
    await expect(sync.cancelPost({ post, remove: async () => true })).rejects.toBeInstanceOf(PostProxyChangeRefusedError);
    await expect(sync.cancelPlatformPublish({ postId: 'p1', platform: 'TIKTOK' })).rejects.toBeInstanceOf(PostProxyChangeRefusedError);
    expect(commit).not.toHaveBeenCalled();

    // A disconnect fails waiting rows: a sent TikTok row is not one of them.
    await expect(sync.failWaitingRows({
      post, platforms: ['TIKTOK'], errorMessage: 'x', lastError: 'x', onProviderFailure: 'continue', refundable: true
    })).resolves.toBe(0);
    expect(await row()).toMatchObject({ status: 'PENDING', providerPostId: 'v_pub_1' });
    expect(settlePost).not.toHaveBeenCalled();

    // A transfer removes the post anyway ('continue'); TikTok is never asked.
    await expect(sync.cancelPost({ post, remove: async () => true, onProviderFailure: 'continue' })).resolves.toBe(true);
    expect(deletePost).not.toHaveBeenCalled();
    expect(updatePost).not.toHaveBeenCalled();
  });

  it('fails a waiting TikTok row locally for a hook, refunded', async () => {
    const { sync, post, row, settlePost, deletePost } = await createHarness();
    await expect(sync.failWaitingRows({
      post, platforms: ['TIKTOK'], errorMessage: 'gone', lastError: 'cancelled', onProviderFailure: 'continue', refundable: true
    })).resolves.toBe(1);
    expect(await row()).toMatchObject({ status: 'FAILED', refundable: true });
    expect(settlePost).toHaveBeenCalledTimes(1);
    expect(deletePost).not.toHaveBeenCalled();
  });
});
