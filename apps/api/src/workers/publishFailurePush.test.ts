import { describe, expect, it, vi } from 'vitest';

import { createInMemoryPlatformPublishStore } from '../modules/platformPublishes/platformPublishStore.js';
import { createPostStore, type PostStore } from '../modules/posts/postStore.js';
import type { BullMqPublishJobData } from '../modules/queue/bullMqPublishQueue.js';
import { createPublishScheduler } from './publishScheduler.js';
import { processPublishJobForPost, type PlatformPublishInput } from './publishWorker.js';

// The member hears "failed" only when nothing will try the post again, and
// exactly once. The in-process scheduler retries a failure thrown before any
// provider call, so the worker's push must not go out ahead of that retry.

const published = ({ platform, postId }: PlatformPublishInput) => ({
  platform,
  status: 'PUBLISHED' as const,
  deliveryOutcome: 'LIVE' as const,
  externalPostId: `${platform}-${postId}`,
  publishedAt: '2026-06-01T00:00:00.000Z'
});

const createQueuedPost = async (userId: string) => {
  const postStore = createPostStore();
  const post = await postStore.create({
    userId, caption: 'Clip', videoS3Key: `uploads/${userId}/clip.mp4`, platforms: ['TIKTOK']
  });
  return { postStore, post };
};

describe('publish failure push', () => {
  it('sends no "failed" push before a retry that then publishes', async () => {
    const { postStore, post } = await createQueuedPost('seller-retry-publishes');
    let readFailures = 1;
    // A database hiccup right after the claim, before any provider call.
    const flakyStore: PostStore = {
      ...postStore,
      findOwned: async (input) => {
        if (readFailures > 0) {
          readFailures -= 1;
          throw new Error('database temporarily unavailable');
        }
        return postStore.findOwned(input);
      }
    };
    const publisher = { publish: vi.fn(async (input: PlatformPublishInput) => published(input)) };
    const notifyPublishResult = vi.fn(async () => undefined);
    const sleep = vi.fn(async () => undefined);
    vi.spyOn(console, 'error').mockImplementation(() => undefined);

    try {
      await createPublishScheduler({
        postStore: flakyStore, platformPublishStore: createInMemoryPlatformPublishStore(), publisher,
        notifier: { notifyPublishResult }, sleep
      }).runOnce();
    } finally { vi.restoreAllMocks(); }

    expect(sleep).toHaveBeenCalledOnce();
    expect(publisher.publish).toHaveBeenCalledOnce();
    expect(post.status).toBe('PUBLISHED');
    expect(notifyPublishResult.mock.calls).toEqual([
      [{ userId: 'seller-retry-publishes', postId: post.id, outcome: 'PUBLISHED' }]
    ]);
  });

  it('sends exactly one "failed" push once every retry has failed before a provider call', async () => {
    const { postStore, post } = await createQueuedPost('seller-retries-fail');
    // Every attempt passes the check before the claim and fails the one after it.
    let ownerChecks = 0;
    const assertOwnerActive = vi.fn(async () => {
      ownerChecks += 1;
      if (ownerChecks % 2 === 0) throw new Error('database unavailable');
    });
    const publisher = { publish: vi.fn(async (input: PlatformPublishInput) => published(input)) };
    const notifyPublishResult = vi.fn(async () => undefined);
    const onPostSettled = vi.fn(async () => undefined);

    await createPublishScheduler({
      postStore, platformPublishStore: createInMemoryPlatformPublishStore(), publisher,
      notifier: { notifyPublishResult }, assertOwnerActive, onPostSettled,
      maxPrePublishAttempts: 3, sleep: async () => undefined
    }).runOnce();

    expect(assertOwnerActive).toHaveBeenCalledTimes(6);
    expect(publisher.publish).not.toHaveBeenCalled();
    expect(post.status).toBe('FAILED');
    expect(onPostSettled.mock.calls).toEqual([[post.id]]);
    expect(notifyPublishResult.mock.calls).toEqual([
      [{ userId: 'seller-retries-fail', postId: post.id, outcome: 'FAILED' }]
    ]);
  });

  it('sends one "failed" push when a failure after a provider call ends the post', async () => {
    const { postStore, post } = await createQueuedPost('seller-after-provider');
    const publisher = { publish: vi.fn(async (input: PlatformPublishInput) => published(input)) };
    const notifyPublishResult = vi.fn(async () => undefined);
    const sleep = vi.fn(async () => undefined);
    vi.spyOn(console, 'error').mockImplementation(() => undefined);

    try {
      await createPublishScheduler({
        postStore,
        platformPublishStore: { recordResults: async () => { throw new Error('result database unavailable'); } },
        publisher, notifier: { notifyPublishResult }, sleep
      }).runOnce();
    } finally { vi.restoreAllMocks(); }

    // Never retried: the provider may already have the post.
    expect(sleep).not.toHaveBeenCalled();
    expect(publisher.publish).toHaveBeenCalledOnce();
    expect(post.status).toBe('FAILED');
    expect(notifyPublishResult.mock.calls).toEqual([
      [{ userId: 'seller-after-provider', postId: post.id, outcome: 'FAILED' }]
    ]);
  });

  it.each([
    { name: 'go back to the queue', maxPrePublishAttempts: 3 },
    { name: 'be failed again on the last attempt', maxPrePublishAttempts: 1 }
  ])('sends one "failed" push when the failed post cannot $name', async ({ maxPrePublishAttempts }) => {
    const { postStore, post } = await createQueuedPost('seller-requeue-fails');
    let failedWrites = 0;
    const brokenStore: PostStore = {
      ...postStore,
      findOwned: async () => { throw new Error('database temporarily unavailable'); },
      // Only the worker's FAILED write gets through.
      updateStatus: async (input) => {
        if (input.status === 'QUEUED') throw new Error('database unavailable');
        if (input.status === 'FAILED' && ++failedWrites > 1) throw new Error('database unavailable');
        return postStore.updateStatus(input);
      }
    };
    const publisher = { publish: vi.fn(async (input: PlatformPublishInput) => published(input)) };
    const notifyPublishResult = vi.fn(async () => undefined);
    vi.spyOn(console, 'error').mockImplementation(() => undefined);

    try {
      await createPublishScheduler({
        postStore: brokenStore, platformPublishStore: createInMemoryPlatformPublishStore(), publisher,
        notifier: { notifyPublishResult }, maxPrePublishAttempts, sleep: async () => undefined
      }).runOnce();
    } finally { vi.restoreAllMocks(); }

    // The worker stored FAILED and nothing will try the post again.
    expect(post.status).toBe('FAILED');
    expect(publisher.publish).not.toHaveBeenCalled();
    expect(notifyPublishResult.mock.calls).toEqual([
      [{ userId: 'seller-requeue-fails', postId: post.id, outcome: 'FAILED' }]
    ]);
  });

  it('sends no push when a failure before the claim leaves the post queued', async () => {
    const { postStore, post } = await createQueuedPost('seller-pre-claim');
    const assertOwnerActive = vi.fn(async () => { throw new Error('database unavailable'); });
    const notifyPublishResult = vi.fn(async () => undefined);
    vi.spyOn(console, 'error').mockImplementation(() => undefined);

    try {
      await createPublishScheduler({
        postStore: {
          ...postStore,
          updateStatus: async (input) => {
            if (input.status === 'QUEUED') throw new Error('database unavailable');
            return postStore.updateStatus(input);
          }
        },
        platformPublishStore: createInMemoryPlatformPublishStore(),
        notifier: { notifyPublishResult }, assertOwnerActive, sleep: async () => undefined
      }).runOnce();
    } finally { vi.restoreAllMocks(); }

    // Never claimed: the next poll tries it again.
    expect(post.status).toBe('QUEUED');
    expect(notifyPublishResult).not.toHaveBeenCalled();
  });
});

describe('processPublishJobForPost thrown failure push', () => {
  const jobData = {
    userId: 'u1', postId: 'p1', platforms: ['TIKTOK'], runAt: '2026-06-26T00:00:00.000Z', status: 'READY'
  } as unknown as BullMqPublishJobData;
  const createStore = () => {
    const statuses: string[] = [];
    const store = {
      claimForPublish: vi.fn(async () => true),
      findOwned: vi.fn(async () => { throw new Error('database temporarily unavailable'); }),
      updateStatus: vi.fn(async ({ status }: { status: string }) => { statuses.push(status); })
    } as unknown as PostStore;
    return { store, statuses };
  };

  it('sends the "failed" push for a thrown failure by default, since a BullMQ retry stops at FAILED', async () => {
    const { store, statuses } = createStore();
    const notifyPublishResult = vi.fn(async () => undefined);

    await expect(processPublishJobForPost({
      jobData, postStore: store, notifier: { notifyPublishResult }
    })).rejects.toThrow('database temporarily unavailable');

    expect(statuses).toEqual(['FAILED']);
    expect(notifyPublishResult.mock.calls).toEqual([[{ userId: 'u1', postId: 'p1', outcome: 'FAILED' }]]);
  });

  it('leaves the "failed" push to a caller that takes the thrown failure over', async () => {
    const { store, statuses } = createStore();
    const notifyPublishResult = vi.fn(async () => undefined);
    const sendThrownFailurePush = vi.fn(() => false);

    await expect(processPublishJobForPost({
      jobData, postStore: store, notifier: { notifyPublishResult }, sendThrownFailurePush
    })).rejects.toThrow('database temporarily unavailable');

    // Asked only once FAILED is stored.
    expect(statuses).toEqual(['FAILED']);
    expect(sendThrownFailurePush).toHaveBeenCalledOnce();
    expect(notifyPublishResult).not.toHaveBeenCalled();
  });
});
