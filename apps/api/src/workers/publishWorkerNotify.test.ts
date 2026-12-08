import { describe, expect, it, vi } from 'vitest';

import type { PostStore } from '../modules/posts/postStore.js';
import type { BullMqPublishJobData } from '../modules/queue/bullMqPublishQueue.js';
import { processPublishJobForPost, type PlatformPublisher } from './publishWorker.js';

const baseJob = {
  userId: 'u1',
  postId: 'p1',
  platforms: ['TIKTOK'],
  runAt: '2026-06-26T00:00:00.000Z',
  status: 'READY'
} as unknown as BullMqPublishJobData;

const createPostStoreStub = () =>
  ({
    claimForPublish: vi.fn(async () => true),
    // The worker publishes the stored post's platform list, so the stub has one.
    findOwned: vi.fn(async () => ({ id: 'p1', userId: 'u1', status: 'PUBLISHING', caption: '', platforms: ['TIKTOK'] })),
    updateStatus: vi.fn(async () => undefined)
  }) as unknown as PostStore;

describe('processPublishJobForPost notifications', () => {
  it('notifies the post owner with the publish outcome', async () => {
    const notifyPublishResult = vi.fn(async () => undefined);

    await processPublishJobForPost({
      jobData: baseJob,
      postStore: createPostStoreStub(),
      notifier: { notifyPublishResult }
    });

    expect(notifyPublishResult).toHaveBeenCalledWith({
      userId: 'u1',
      postId: 'p1',
      outcome: 'PUBLISHED'
    });
  });

  it('names the platform that failed when only part of the post went out', async () => {
    const notifyPublishResult = vi.fn(async () => undefined);
    const postStore = {
      ...createPostStoreStub(),
      findOwned: vi.fn(async () => ({
        id: 'p1', userId: 'u1', status: 'PUBLISHING', caption: '', platforms: ['TIKTOK', 'YOUTUBE_SHORTS']
      }))
    } as unknown as PostStore;
    const publisher: PlatformPublisher = {
      publish: async ({ platform }) => {
        if (platform === 'YOUTUBE_SHORTS') throw new Error('upload rejected');
        return { platform, status: 'PUBLISHED', deliveryOutcome: 'LIVE', publishedAt: '2026-06-26T00:00:00.000Z' };
      }
    };
    vi.spyOn(console, 'error').mockImplementation(() => undefined);

    try {
      await processPublishJobForPost({
        jobData: { ...baseJob, platforms: ['TIKTOK', 'YOUTUBE_SHORTS'] },
        postStore, publisher, notifier: { notifyPublishResult }
      });
    } finally { vi.restoreAllMocks(); }

    expect(notifyPublishResult).toHaveBeenCalledExactlyOnceWith({
      userId: 'u1', postId: 'p1', outcome: 'PARTIAL_PUBLISHED', failedPlatforms: ['YOUTUBE_SHORTS']
    });
  });

  it('does not let a notification failure break publishing', async () => {
    const notifyPublishResult = vi.fn(async () => {
      throw new Error('push provider down');
    });

    const result = await processPublishJobForPost({
      jobData: baseJob,
      postStore: createPostStoreStub(),
      notifier: { notifyPublishResult }
    });

    expect(result.status).toBe('PUBLISHED');
  });

  it('tells the notifier which destinations got a draft the member must finish', async () => {
    const notifyPublishResult = vi.fn(async () => undefined);
    const publisher: PlatformPublisher = {
      publish: async ({ platform }) => ({
        platform, status: 'PUBLISHED', deliveryOutcome: platform === 'TIKTOK' ? 'DRAFT' : 'LIVE',
        publishedAt: '2026-06-26T00:00:00.000Z'
      })
    };
    const postStore = {
      ...createPostStoreStub(),
      findOwned: vi.fn(async () => ({
        id: 'p1', userId: 'u1', status: 'PUBLISHING', caption: '', platforms: ['TIKTOK', 'YOUTUBE_SHORTS']
      }))
    } as unknown as PostStore;

    await processPublishJobForPost({
      jobData: { ...baseJob, platforms: ['TIKTOK', 'YOUTUBE_SHORTS'] },
      postStore, publisher, notifier: { notifyPublishResult }
    });

    expect(notifyPublishResult).toHaveBeenCalledExactlyOnceWith({
      userId: 'u1', postId: 'p1', outcome: 'PUBLISHED', draftPlatforms: ['TIKTOK']
    });
  });
});
