import { afterEach, describe, expect, it, vi } from 'vitest';

import { createInMemoryPlatformPublishStore } from '../modules/platformPublishes/platformPublishStore.js';
import { createPostStore, type PostStore } from '../modules/posts/postStore.js';
import type { BullMqPublishJobData } from '../modules/queue/bullMqPublishQueue.js';
import { createPublishScheduler } from './publishScheduler.js';
import {
  processPublishJobForPost,
  ProviderRefusedPublishError,
  PublishOutcomeUnknownError,
  type PlatformPublishInput
} from './publishWorker.js';

// Owner rule (2026-12-06): a post credit is spent only on a post that went
// out. The in-process publisher (PostPeer, which the free plan uses) returns
// the unit of every platform that failed for sure; a platform whose outcome is
// unknown keeps its unit, since it may have been published.

const now = '2026-12-06T04:00:00.000Z';

const published = ({ platform, postId }: PlatformPublishInput) => ({
  platform,
  status: 'PUBLISHED' as const,
  deliveryOutcome: 'LIVE' as const,
  externalPostId: `${platform}-${postId}`,
  publishedAt: now
});

const createFreePost = async (userId: string, platforms: Array<'TIKTOK' | 'YOUTUBE_SHORTS'>) => {
  const postStore = createPostStore();
  const post = await postStore.create({
    userId, caption: 'Clip', videoS3Key: `uploads/${userId}/clip.mp4`, platforms
  });
  return { postStore, post };
};

const jobFor = (post: { id: string; userId: string; platforms: string[]; scheduledAt?: string }) => ({
  userId: post.userId,
  postId: post.id,
  caption: 'Clip',
  videoS3Key: `uploads/${post.userId}/clip.mp4`,
  platforms: post.platforms,
  runAt: post.scheduledAt ?? now,
  status: post.scheduledAt ? 'SCHEDULED' : 'READY'
}) as BullMqPublishJobData;

const readUnits = (postStore: PostStore, userId: string) => postStore.countMonthlyPostUnits({ userId, now });

describe('post units of platforms that failed on the in-process publisher', () => {
  afterEach(() => { vi.restoreAllMocks(); });

  it('returns the unit of a platform that failed while the other one was published', async () => {
    const { postStore, post } = await createFreePost('free-partial', ['TIKTOK', 'YOUTUBE_SHORTS']);
    expect(await readUnits(postStore, 'free-partial')).toBe(2);
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const publisher = {
      publish: vi.fn(async (input: PlatformPublishInput) => {
        if (input.platform === 'YOUTUBE_SHORTS') throw new Error('PostPeer publish to YOUTUBE_SHORTS failed: quota');
        return published(input);
      })
    };

    const result = await processPublishJobForPost({
      jobData: jobFor(post), postStore, publisher, platformPublishStore: createInMemoryPlatformPublishStore(),
      now: () => now
    });

    expect(result.status).toBe('PARTIAL_FAILED');
    expect(post.status).toBe('PARTIAL_PUBLISHED');
    expect(post.refundedPlatforms).toEqual(['YOUTUBE_SHORTS']);
    expect(await readUnits(postStore, 'free-partial')).toBe(1);
  });

  it('returns every unit when every platform failed', async () => {
    const { postStore, post } = await createFreePost('free-all-failed', ['TIKTOK', 'YOUTUBE_SHORTS']);
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const publisher = { publish: vi.fn(async () => { throw new Error('PostPeer publish failed with status 400'); }) };
    const notifyPublishResult = vi.fn(async () => undefined);

    await processPublishJobForPost({
      jobData: jobFor(post), postStore, publisher, platformPublishStore: createInMemoryPlatformPublishStore(),
      notifier: { notifyPublishResult }, now: () => now
    });

    expect(post.status).toBe('FAILED');
    expect(post.refundedPlatforms).toEqual(['TIKTOK', 'YOUTUBE_SHORTS']);
    expect(await readUnits(postStore, 'free-all-failed')).toBe(0);
    expect(notifyPublishResult.mock.calls).toEqual([[{
      userId: 'free-all-failed', postId: post.id, outcome: 'FAILED', failedPlatforms: ['TIKTOK', 'YOUTUBE_SHORTS']
    }]]);
  });

  it('returns the unit of a platform the provider refused without creating anything', async () => {
    const { postStore, post } = await createFreePost('free-refused', ['YOUTUBE_SHORTS']);
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const publisher = {
      publish: vi.fn(async () => { throw new ProviderRefusedPublishError('NO_CREDITS', 'PostPeer refused with 402'); })
    };

    await processPublishJobForPost({
      jobData: jobFor(post), postStore, publisher, platformPublishStore: createInMemoryPlatformPublishStore(),
      now: () => now
    });

    expect(post.status).toBe('FAILED');
    expect(post.refundedPlatforms).toEqual(['YOUTUBE_SHORTS']);
    expect(await readUnits(postStore, 'free-refused')).toBe(0);
  });

  it('keeps the unit of a platform whose outcome is unknown, since it may have been published', async () => {
    const { postStore, post } = await createFreePost('free-unknown', ['TIKTOK', 'YOUTUBE_SHORTS']);
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const publisher = {
      publish: vi.fn(async (input: PlatformPublishInput) => {
        if (input.platform === 'TIKTOK') throw new PublishOutcomeUnknownError('create request timed out');
        throw new Error('PostPeer publish to YOUTUBE_SHORTS failed: quota');
      })
    };

    const result = await processPublishJobForPost({
      jobData: jobFor(post), postStore, publisher, platformPublishStore: createInMemoryPlatformPublishStore(),
      now: () => now
    });

    expect(result.requiresReconciliation).toBe(true);
    expect(post.refundedPlatforms).toEqual(['YOUTUBE_SHORTS']);
    expect(await readUnits(postStore, 'free-unknown')).toBe(1);
  });

  it('returns nothing when every platform was published', async () => {
    const { postStore, post } = await createFreePost('free-published', ['TIKTOK', 'YOUTUBE_SHORTS']);
    const publisher = { publish: vi.fn(async (input: PlatformPublishInput) => published(input)) };

    await processPublishJobForPost({
      jobData: jobFor(post), postStore, publisher, platformPublishStore: createInMemoryPlatformPublishStore(),
      now: () => now
    });

    expect(post.status).toBe('PUBLISHED');
    expect(post.refundedPlatforms).toBeUndefined();
    expect(await readUnits(postStore, 'free-published')).toBe(2);
  });

  it('returns every unit of a scheduled post failed because the paid plan ended', async () => {
    const postStore = createPostStore();
    const post = await postStore.create({
      userId: 'plan-ended', caption: 'Clip', videoS3Key: 'uploads/plan-ended/clip.mp4',
      platforms: ['TIKTOK', 'YOUTUBE_SHORTS'], scheduledAt: now
    });
    const publisher = { publish: vi.fn(async (input: PlatformPublishInput) => published(input)) };

    await processPublishJobForPost({
      jobData: jobFor(post), postStore, publisher, platformPublishStore: createInMemoryPlatformPublishStore(),
      readOwnerPlan: async () => 'BASIC', now: () => now
    });

    expect(publisher.publish).not.toHaveBeenCalled();
    expect(post.status).toBe('FAILED');
    expect(post.refundedPlatforms).toEqual(['TIKTOK', 'YOUTUBE_SHORTS']);
    expect(await readUnits(postStore, 'plan-ended')).toBe(0);
  });

  it('keeps the stored result and push when a unit cannot be returned', async () => {
    const { postStore, post } = await createFreePost('free-refund-down', ['YOUTUBE_SHORTS']);
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const brokenStore: PostStore = {
      ...postStore,
      refundProviderPlatform: async () => { throw new Error('database unavailable'); }
    };
    const publisher = { publish: vi.fn(async () => { throw new Error('PostPeer publish failed with status 400'); }) };
    const notifyPublishResult = vi.fn(async () => undefined);

    const result = await processPublishJobForPost({
      jobData: jobFor(post), postStore: brokenStore, publisher,
      platformPublishStore: createInMemoryPlatformPublishStore(), notifier: { notifyPublishResult }, now: () => now
    });

    expect(result.status).toBe('FAILED');
    expect(post.status).toBe('FAILED');
    expect(notifyPublishResult.mock.calls).toEqual([[{
      userId: 'free-refund-down', postId: post.id, outcome: 'FAILED', failedPlatforms: ['YOUTUBE_SHORTS']
    }]]);
  });

  it('returns every unit when a queue job fails for good before any provider call', async () => {
    const { postStore, post } = await createFreePost('queue-never-sent', ['TIKTOK', 'YOUTUBE_SHORTS']);
    const publisher = { publish: vi.fn(async (input: PlatformPublishInput) => published(input)) };

    await expect(processPublishJobForPost({
      jobData: jobFor(post),
      postStore: { ...postStore, findOwned: async () => { throw new Error('database unavailable'); } },
      publisher, platformPublishStore: createInMemoryPlatformPublishStore(), now: () => now
    })).rejects.toThrow('database unavailable');

    expect(publisher.publish).not.toHaveBeenCalled();
    expect(post.status).toBe('FAILED');
    expect(post.refundedPlatforms).toEqual(['TIKTOK', 'YOUTUBE_SHORTS']);
  });

  it('keeps every unit when a queue job fails after a provider call', async () => {
    const { postStore, post } = await createFreePost('queue-after-provider', ['TIKTOK']);
    const publisher = { publish: vi.fn(async (input: PlatformPublishInput) => published(input)) };

    await expect(processPublishJobForPost({
      jobData: jobFor(post), postStore, publisher, now: () => now,
      platformPublishStore: { recordResults: async () => { throw new Error('result database unavailable'); } }
    })).rejects.toThrow('result database unavailable');

    expect(publisher.publish).toHaveBeenCalledOnce();
    expect(post.status).toBe('FAILED');
    expect(post.refundedPlatforms).toBeUndefined();
  });

  it('leaves a thrown failure to a caller that may still retry the post', async () => {
    const { postStore, post } = await createFreePost('caller-retries', ['TIKTOK']);

    await expect(processPublishJobForPost({
      jobData: jobFor(post),
      postStore: { ...postStore, findOwned: async () => { throw new Error('database unavailable'); } },
      platformPublishStore: createInMemoryPlatformPublishStore(), now: () => now,
      sendThrownFailurePush: () => false
    })).rejects.toThrow('database unavailable');

    expect(post.refundedPlatforms).toBeUndefined();
  });

  it('returns every unit when the scheduler gives up before any provider call', async () => {
    const { postStore, post } = await createFreePost('free-never-sent', ['TIKTOK', 'YOUTUBE_SHORTS']);
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const publisher = { publish: vi.fn(async (input: PlatformPublishInput) => published(input)) };

    await createPublishScheduler({
      postStore: { ...postStore, findOwned: async () => { throw new Error('database unavailable'); } },
      platformPublishStore: createInMemoryPlatformPublishStore(), publisher,
      maxPrePublishAttempts: 2, sleep: async () => undefined, now: () => now
    }).runOnce();

    expect(publisher.publish).not.toHaveBeenCalled();
    expect(post.status).toBe('FAILED');
    expect(post.refundedPlatforms).toEqual(['TIKTOK', 'YOUTUBE_SHORTS']);
    expect(await readUnits(postStore, 'free-never-sent')).toBe(0);
  });

  it('keeps every unit when the scheduler fails a post after a provider call', async () => {
    const { postStore, post } = await createFreePost('free-after-provider', ['TIKTOK']);
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const publisher = { publish: vi.fn(async (input: PlatformPublishInput) => published(input)) };

    await createPublishScheduler({
      postStore,
      platformPublishStore: { recordResults: async () => { throw new Error('result database unavailable'); } },
      publisher, sleep: async () => undefined, now: () => now
    }).runOnce();

    // The provider may already have the post.
    expect(post.status).toBe('FAILED');
    expect(post.refundedPlatforms).toBeUndefined();
    expect(await readUnits(postStore, 'free-after-provider')).toBe(1);
  });
});
