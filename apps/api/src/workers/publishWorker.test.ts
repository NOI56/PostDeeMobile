import { describe, expect, it, vi } from 'vitest';

import type { Platform } from '../modules/posts/postStore.js';
import type { RunWithActiveOwner } from '../modules/account/ownerOperationQueue.js';
import { createOwnerOperationRunner } from '../modules/account/prismaOwnerOperationCoordinator.js';
import type { BullMqPublishJobData } from '../modules/queue/bullMqPublishQueue.js';
import { createTikTokDirectPostDisabledError } from '../modules/posts/tikTokDirectSettings.js';
import {
  type PlatformPublishInput,
  type PlatformPublishSuccess,
  ProviderRefusedPublishError,
  PublishOutcomeUnknownError,
  RetryablePublishError,
  processPublishJob,
  processPublishJobForPost
} from './publishWorker.js';

const makeFakePostStore = ({
  status = 'QUEUED',
  // The worker publishes the claimed post's platforms, not the job data's.
  platforms = ['TIKTOK', 'YOUTUBE_SHORTS']
}: { status?: string; platforms?: Platform[] } = {}) => {
  const statuses: string[] = [];

  return {
    statuses,
    // eslint-disable-next-line @typescript-eslint/no-explicit-any
    store: {
      claimForPublish: async () => {
        if (status !== 'QUEUED') {
          return false;
        }

        status = 'PUBLISHING';
        statuses.push('PUBLISHING');
        return true;
      },
      findOwned: async () => ({
        id: 'post-1', userId: 'seller-1', status, caption: 'Caption', platforms: [...platforms]
      }),
      updateStatus: async ({ status }: { status: string }) => {
        statuses.push(status);
      }
      // eslint-disable-next-line @typescript-eslint/no-explicit-any
    } as any
  };
};

const publishedResult = (platform: Platform): PlatformPublishSuccess => ({
  platform,
  status: 'PUBLISHED' as const,
  deliveryOutcome: 'LIVE',
  externalPostId: `mock-${platform}`,
  publishedAt: '2026-06-01T00:00:00.000Z'
});

describe('processPublishJobForPost', () => {
  it('uses destination captions and falls back to shared text only for an omitted override', async () => {
    const publish = vi.fn(async ({ platform }: PlatformPublishInput) => publishedResult(platform));
    await processPublishJob({ jobData: {
      userId: 'owner', postId: 'per-platform', caption: 'Shared Facebook text',
      videoS3Key: 'uploads/owner/video.mp4',
      platforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'],
      platformSettings: {
        TIKTOK: { publishMode: 'INBOX_DRAFT', caption: 'TikTok text' },
        YOUTUBE_SHORTS: { visibility: 'private', caption: 'YouTube text' },
        INSTAGRAM_REELS: { shareToFeed: true, caption: 'Instagram text' },
        FACEBOOK_REELS: { publishMode: 'PUBLISH' }
      }, runAt: '2026-06-01T00:00:00.000Z', status: 'READY'
    }, publisher: { publish } });
    for (const [platform, caption] of [
      ['TIKTOK', 'TikTok text'], ['YOUTUBE_SHORTS', 'YouTube text'],
      ['INSTAGRAM_REELS', 'Instagram text'], ['FACEBOOK_REELS', 'Shared Facebook text']
    ]) expect(publish).toHaveBeenCalledWith(expect.objectContaining({ platform, caption }));
    expect(publish).toHaveBeenCalledTimes(4);
  });

  it('sends a platform its own video file and every other platform the main video', async () => {
    const publish = vi.fn(async ({ platform }: PlatformPublishInput) => publishedResult(platform));
    const storage = { deleteVideo: vi.fn(async (_key: string) => undefined) };
    const result = await processPublishJob({ jobData: {
      userId: 'owner', postId: 'landscape-post', caption: 'Landscape clip',
      videoS3Key: 'uploads/owner/original.mp4',
      platformVideoS3Keys: {
        YOUTUBE_SHORTS: 'uploads/owner/portrait.mp4',
        FACEBOOK_REELS: 'uploads/owner/portrait.mp4'
      },
      coverImageS3Key: 'uploads/owner/cover.jpg',
      platforms: ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'],
      runAt: '2026-06-01T00:00:00.000Z', status: 'READY'
    }, publisher: { publish }, storage, deleteVideoAfterPublish: true });

    expect(publish.mock.calls.map(([input]) => [input.platform, input.videoS3Key])).toEqual([
      ['TIKTOK', 'uploads/owner/original.mp4'],
      ['YOUTUBE_SHORTS', 'uploads/owner/portrait.mp4'],
      ['INSTAGRAM_REELS', 'uploads/owner/original.mp4'],
      ['FACEBOOK_REELS', 'uploads/owner/portrait.mp4']
    ]);
    // Opt-in cleanup deletes each distinct file once.
    expect(storage.deleteVideo.mock.calls.map(([key]) => key)).toEqual([
      'uploads/owner/original.mp4', 'uploads/owner/portrait.mp4', 'uploads/owner/cover.jpg'
    ]);
    expect(result.cleanup).toEqual({
      status: 'DELETED',
      videoS3Key: 'uploads/owner/original.mp4',
      platformVideoS3Keys: {
        YOUTUBE_SHORTS: 'uploads/owner/portrait.mp4',
        FACEBOOK_REELS: 'uploads/owner/portrait.mp4'
      },
      coverImageS3Key: 'uploads/owner/cover.jpg'
    });
  });

  it('takes the platform video files from the claimed post, not the queued job', async () => {
    const { store } = makeFakePostStore({ platforms: ['TIKTOK', 'FACEBOOK_REELS'] });
    const claimedPost = {
      id: 'post-1', userId: 'seller-1', status: 'PUBLISHING', caption: 'Caption',
      platforms: ['TIKTOK', 'FACEBOOK_REELS'],
      platformVideoS3Keys: { FACEBOOK_REELS: 'uploads/seller-1/portrait.mp4' }
    };
    store.findOwned = async () => claimedPost;
    const publish = vi.fn(async ({ platform }: PlatformPublishInput) => publishedResult(platform));

    // An old job has no map, a newer one may carry a stale one: the stored post wins.
    for (const queued of [undefined, { FACEBOOK_REELS: 'uploads/seller-1/stale.mp4' }]) {
      publish.mockClear();
      claimedPost.status = 'PUBLISHING';
      store.claimForPublish = async () => true;
      await processPublishJobForPost({
        jobData: {
          userId: 'seller-1', postId: 'post-1', caption: 'Caption', videoS3Key: 'uploads/seller-1/original.mp4',
          ...(queued ? { platformVideoS3Keys: queued } : {}),
          platforms: ['TIKTOK', 'FACEBOOK_REELS'], runAt: '2026-06-01T00:00:00.000Z', status: 'READY'
        },
        postStore: store,
        publisher: { publish },
        platformPublishStore: { recordResults: vi.fn(async () => []) }
      });
      expect(Object.fromEntries(publish.mock.calls.map(([input]) => [input.platform, input.videoS3Key]))).toEqual({
        TIKTOK: 'uploads/seller-1/original.mp4',
        FACEBOOK_REELS: 'uploads/seller-1/portrait.mp4'
      });
    }
  });

  const jobData: BullMqPublishJobData = {
    userId: 'seller-1',
    postId: 'post-1',
    caption: 'Caption',
    videoS3Key: 'uploads/video.mp4',
    platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
    runAt: '2026-06-01T00:00:00.000Z',
    status: 'READY' as const
  };

  it('holds owner work until provider, receipts, final status and notification all settle', async () => {
    const { store } = makeFakePostStore({ platforms: ['TIKTOK'] });
    const stage = () => {
      let enter!: () => void;
      let finish!: () => void;
      const entered = new Promise<void>((resolve) => { enter = resolve; });
      const pending = new Promise<void>((resolve) => { finish = resolve; });
      return { enter, finish, entered, pending };
    };
    const provider = stage();
    const receipt = stage();
    const status = stage();
    const notification = stage();
    let owner: string | undefined;
    let released = false;
    const runWithActiveOwner: RunWithActiveOwner = async (ownerId, operation) => {
      owner = ownerId;
      try { return await operation(); } finally { released = true; }
    };
    store.updateStatus = async () => { status.enter(); await status.pending; };
    const operation = processPublishJobForPost({
      jobData: { ...jobData, platforms: ['TIKTOK'] },
      postStore: store,
      runWithActiveOwner,
      publisher: { publish: async ({ platform }) => {
        provider.enter(); await provider.pending; return publishedResult(platform);
      } },
      platformPublishStore: { recordResults: async () => {
        receipt.enter(); await receipt.pending; return [];
      } },
      notifier: { notifyPublishResult: async () => {
        notification.enter(); await notification.pending;
      } }
    });
    for (const boundary of [provider, receipt, status, notification]) {
      await boundary.entered;
      expect(owner).toBe(jobData.userId);
      expect(released).toBe(false);
      boundary.finish();
    }
    await expect(operation).resolves.toMatchObject({ status: 'PUBLISHED' });
    expect(released).toBe(true);
  });

  it('does not claim or contact providers when shared owner admission rejects', async () => {
    const { store, statuses } = makeFakePostStore();
    const publisher = { publish: vi.fn(async ({ platform }: PlatformPublishInput) => publishedResult(platform)) };
    const runWithActiveOwner: RunWithActiveOwner = async () => {
      throw new Error('owner admission denied');
    };
    await expect(processPublishJobForPost({ jobData, postStore: store, publisher, runWithActiveOwner }))
      .rejects.toThrow('owner admission denied');
    expect(statuses).toEqual([]);
    expect(publisher.publish).not.toHaveBeenCalled();
  });

  it('fails closed on ownerless jobs when shared coordination is configured', async () => {
    const { store, statuses } = makeFakePostStore();
    const publisher = { publish: vi.fn(async ({ platform }: PlatformPublishInput) => publishedResult(platform)) };
    const runWithActiveOwner: RunWithActiveOwner = async (_ownerId, operation) => operation();
    await expect(processPublishJobForPost({
      jobData: { ...jobData, userId: undefined }, postStore: store, publisher, runWithActiveOwner
    })).rejects.toThrow('Publish job owner is required');
    expect(statuses).toEqual([]);
    expect(publisher.publish).not.toHaveBeenCalled();
  });

  it.each([
    { name: 'unknown provider result', failure: new PublishOutcomeUnknownError('provider outcome not confirmed'), retained: true },
    { name: 'terminal provider rejection', failure: new Error('provider rejected the request'), retained: false }
  ])('retains the durable owner ticket only for $name after a resolved FAILED result', async ({ failure, retained }) => {
    const { store, statuses } = makeFakePostStore({ platforms: ['TIKTOK'] });
    const tickets = new Set<string>();
    const runWithActiveOwner = createOwnerOperationRunner({
      admit: async (ownerId) => { tickets.add(ownerId); return 'fixture-operation'; },
      release: async (ownerId) => { tickets.delete(ownerId); }
    });
    const logging = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    try {
      const result = await processPublishJobForPost({
        jobData: { ...jobData, platforms: ['TIKTOK'] }, postStore: store, runWithActiveOwner,
        publisher: { publish: async () => { throw failure; } },
        platformPublishStore: { recordResults: async () => [] }
      });
      expect(result.status).toBe('FAILED');
      expect(result.requiresReconciliation).toBe(retained ? true : undefined);
      expect(statuses).toEqual(['PUBLISHING', 'FAILED']);
      expect(tickets.has(jobData.userId!)).toBe(retained);
    } finally { logging.mockRestore(); }
  });

  it('does not claim or publish a post after account deletion starts', async () => {
    const { store, statuses } = makeFakePostStore();
    const publisher = { publish: vi.fn(async ({ platform }: PlatformPublishInput) => publishedResult(platform)) };

    await expect(
      processPublishJobForPost({
        jobData,
        postStore: store,
        publisher,
        storage: { deleteVideo: async () => undefined },
        platformPublishStore: { recordResults: async () => [] },
        assertOwnerActive: async () => {
          throw new Error('account deletion in progress');
        }
      })
    ).rejects.toThrow('account deletion in progress');

    expect(statuses).toEqual([]);
    expect(publisher.publish).not.toHaveBeenCalled();
  });

  it('fails a claimed post closed when account deletion starts between the precheck and provider call', async () => {
    const { store, statuses } = makeFakePostStore();
    const publisher = { publish: vi.fn(async ({ platform }: PlatformPublishInput) => publishedResult(platform)) };
    const assertOwnerActive = vi
      .fn()
      .mockResolvedValueOnce(undefined)
      .mockRejectedValueOnce(new Error('account deletion in progress'));

    await expect(
      processPublishJobForPost({
        jobData,
        postStore: store,
        publisher,
        storage: { deleteVideo: async () => undefined },
        platformPublishStore: { recordResults: async () => [] },
        assertOwnerActive
      })
    ).rejects.toThrow('account deletion in progress');

    expect(assertOwnerActive).toHaveBeenCalledTimes(2);
    expect(statuses).toEqual(['PUBLISHING', 'FAILED']);
    expect(publisher.publish).not.toHaveBeenCalled();
  });

  it('advances the post to PUBLISHED when every platform succeeds', async () => {
    const { store, statuses } = makeFakePostStore();

    await processPublishJobForPost({
      jobData,
      postStore: store,
      publisher: { publish: async ({ platform }: PlatformPublishInput) => publishedResult(platform) },
      storage: { deleteVideo: async () => undefined },
      platformPublishStore: { recordResults: async () => [] }
    });

    expect(statuses).toEqual(['PUBLISHING', 'PUBLISHED']);
  });

  it('advances the post to PARTIAL_PUBLISHED when some platforms fail', async () => {
    const { store, statuses } = makeFakePostStore();

    await processPublishJobForPost({
      jobData,
      postStore: store,
      publisher: {
        publish: async ({ platform }: PlatformPublishInput) => {
          if (platform === 'YOUTUBE_SHORTS') {
            throw new Error('youtube down');
          }

          return publishedResult(platform);
        }
      },
      storage: { deleteVideo: async () => undefined },
      platformPublishStore: { recordResults: async () => [] }
    });

    expect(statuses).toEqual(['PUBLISHING', 'PARTIAL_PUBLISHED']);
  });

  it('puts a post the provider refused on every platform back in the queue, with no result or notification', async () => {
    const { store, statuses } = makeFakePostStore();
    const recordResults = vi.fn(async () => []);
    const notifyPublishResult = vi.fn(async () => undefined);

    const result = await processPublishJobForPost({
      jobData,
      postStore: store,
      publisher: { publish: async () => { throw new ProviderRefusedPublishError('NO_CREDITS', 'no credits'); } },
      platformPublishStore: { recordResults },
      notifier: { notifyPublishResult },
      deferProviderRefusals: true
    });

    expect(result).toMatchObject({ status: 'DEFERRED', providerRefusal: { reason: 'NO_CREDITS' } });
    expect(statuses).toEqual(['PUBLISHING', 'QUEUED']);
    expect(recordResults).not.toHaveBeenCalled();
    expect(notifyPublishResult).not.toHaveBeenCalled();
  });

  it('still fails a refused post when deferral is not allowed', async () => {
    const { store, statuses } = makeFakePostStore();

    const result = await processPublishJobForPost({
      jobData,
      postStore: store,
      publisher: { publish: async () => { throw new ProviderRefusedPublishError('NO_CREDITS', 'no credits'); } },
      platformPublishStore: { recordResults: async () => [] }
    });

    expect(result).toMatchObject({ status: 'FAILED', providerRefusal: { reason: 'NO_CREDITS' } });
    expect(statuses).toEqual(['PUBLISHING', 'FAILED']);
  });

  it('marks the post FAILED when the job throws', async () => {
    const { store, statuses } = makeFakePostStore();

    await expect(
      processPublishJobForPost({
        jobData,
        postStore: store,
        publisher: { publish: async ({ platform }: PlatformPublishInput) => publishedResult(platform) },
        storage: { deleteVideo: async () => undefined },
        platformPublishStore: {
          recordResults: async () => {
            throw new Error('db down');
          }
        }
      })
    ).rejects.toThrow();

    expect(statuses).toEqual(['PUBLISHING', 'FAILED']);
  });

  it('keeps a published post successful when video cleanup fails', async () => {
    const { store, statuses } = makeFakePostStore();

    const result = await processPublishJobForPost({
      jobData,
      postStore: store,
      publisher: { publish: async ({ platform }: PlatformPublishInput) => publishedResult(platform) },
      storage: {
        deleteVideo: async () => {
          throw new Error('r2 cleanup down');
        }
      },
      platformPublishStore: { recordResults: async () => [] },
      deleteVideoAfterPublish: true
    });

    expect(statuses).toEqual(['PUBLISHING', 'PUBLISHED']);
    expect(result.status).toBe('PUBLISHED');
    expect(result.cleanup).toEqual({
      status: 'FAILED',
      videoS3Key: 'uploads/video.mp4',
      errorMessage: 'Video cleanup failed. Please try again later.'
    });
  });

  it('skips already finished posts so retry jobs do not publish twice', async () => {
    const { store, statuses } = makeFakePostStore({ status: 'PUBLISHED' });
    const publisher = {
      publish: vi.fn(async ({ platform }: PlatformPublishInput) => publishedResult(platform))
    };

    const result = await processPublishJobForPost({
      jobData,
      postStore: store,
      publisher,
      storage: { deleteVideo: async () => undefined },
      platformPublishStore: { recordResults: async () => [] }
    });

    expect(publisher.publish).not.toHaveBeenCalled();
    expect(statuses).toEqual([]);
    expect(result).toEqual({
      postId: 'post-1',
      status: 'SKIPPED',
      platformResults: [],
      cleanup: {
        status: 'SKIPPED',
        videoS3Key: 'uploads/video.mp4'
      }
    });
  });

  it('skips a post already being published so a recovery attempt does not create duplicates', async () => {
    const { store, statuses } = makeFakePostStore({ status: 'PUBLISHING' });
    const publisher = {
      publish: vi.fn(async ({ platform }: PlatformPublishInput) => publishedResult(platform))
    };

    const result = await processPublishJobForPost({
      jobData,
      postStore: store,
      publisher,
      storage: { deleteVideo: async () => undefined },
      platformPublishStore: { recordResults: async () => [] }
    });

    expect(publisher.publish).not.toHaveBeenCalled();
    expect(statuses).toEqual([]);
    expect(result.status).toBe('SKIPPED');
  });
});

const baseJobData: BullMqPublishJobData = {
  postId: 'post-1',
  caption: 'Caption',
  videoS3Key: 'uploads/video.mp4',
  platforms: ['TIKTOK', 'YOUTUBE_SHORTS'],
  runAt: '2026-06-01T00:00:00.000Z',
  status: 'READY' as const
};

describe('processPublishJob', () => {
  it('retries an explicitly safe provider rejection with exponential backoff', async () => {
    const sleep = vi.fn(async () => undefined);
    const publisher = {
      publish: vi.fn(async ({ platform }: PlatformPublishInput) => {
        if (publisher.publish.mock.calls.length < 3) {
          throw new RetryablePublishError('provider explicitly rejected before accepting');
        }

        return publishedResult(platform);
      })
    };

    const result = await processPublishJob({
      jobData: {
        ...baseJobData,
        platforms: ['TIKTOK']
      },
      publisher,
      platformPublishStore: { recordResults: vi.fn(async () => []) },
      maxPublishAttempts: 3,
      publishRetryBackoffMs: 100,
      sleep
    });

    expect(publisher.publish).toHaveBeenCalledTimes(3);
    expect(sleep).toHaveBeenNthCalledWith(1, 100);
    expect(sleep).toHaveBeenNthCalledWith(2, 200);
    expect(result.status).toBe('PUBLISHED');
  });

  it('stops retrying an explicitly safe provider rejection at the configured limit', async () => {
    const sleep = vi.fn(async () => undefined);
    const publisher = {
      publish: vi.fn(async () => {
        throw new RetryablePublishError('provider still unavailable');
      })
    };

    const result = await processPublishJob({
      jobData: {
        ...baseJobData,
        platforms: ['TIKTOK']
      },
      publisher,
      platformPublishStore: { recordResults: vi.fn(async () => []) },
      maxPublishAttempts: 3,
      publishRetryBackoffMs: 100,
      sleep
    });

    expect(publisher.publish).toHaveBeenCalledTimes(3);
    expect(sleep).toHaveBeenCalledTimes(2);
    expect(result.status).toBe('FAILED');
  });

  it('does not retry used-up provider credits in place', async () => {
    const sleep = vi.fn(async () => undefined);
    const publisher = {
      publish: vi.fn(async () => { throw new ProviderRefusedPublishError('NO_CREDITS', 'no credits'); })
    };

    const result = await processPublishJob({
      jobData: { ...baseJobData, platforms: ['TIKTOK'] },
      publisher,
      platformPublishStore: { recordResults: vi.fn(async () => []) },
      maxPublishAttempts: 3,
      sleep
    });

    expect(publisher.publish).toHaveBeenCalledOnce();
    expect(sleep).not.toHaveBeenCalled();
    expect(result).toMatchObject({ status: 'FAILED', providerRefusal: { reason: 'NO_CREDITS' } });
  });

  it('waits at least the provider Retry-After before retrying a rate limit, at most 15 seconds', async () => {
    const sleep = vi.fn(async (_delayMs: number) => undefined);
    let calls = 0;
    const publisher = {
      publish: vi.fn(async ({ platform }: PlatformPublishInput) => {
        calls += 1;
        if (calls === 1) throw new ProviderRefusedPublishError('RATE_LIMITED', 'slow down', 5_000);
        if (calls === 2) throw new ProviderRefusedPublishError('RATE_LIMITED', 'slow down', 60_000);
        return publishedResult(platform);
      })
    };

    const result = await processPublishJob({
      jobData: { ...baseJobData, platforms: ['TIKTOK'] },
      publisher,
      platformPublishStore: { recordResults: vi.fn(async () => []) },
      maxPublishAttempts: 3,
      publishRetryBackoffMs: 100,
      sleep
    });

    expect(sleep.mock.calls.map(([delayMs]) => delayMs)).toEqual([5_000, 15_000]);
    expect(result.status).toBe('PUBLISHED');
    expect(result.providerRefusal).toBeUndefined();
  });

  it('returns DEFERRED and records nothing only when every platform was refused', async () => {
    const recordResults = vi.fn(async () => []);
    const refuseAll = {
      publish: vi.fn(async ({ platform }: PlatformPublishInput) => {
        throw platform === 'TIKTOK'
          ? new ProviderRefusedPublishError('RATE_LIMITED', 'slow down', 30_000)
          : new ProviderRefusedPublishError('NO_CREDITS', 'no credits');
      })
    };

    const deferred = await processPublishJob({
      jobData: baseJobData, publisher: refuseAll, platformPublishStore: { recordResults },
      maxPublishAttempts: 1, deferProviderRefusals: true
    });

    expect(deferred).toMatchObject({ status: 'DEFERRED', platformResults: [], providerRefusal: { reason: 'NO_CREDITS' } });
    expect(recordResults).not.toHaveBeenCalled();

    // One platform went through: never defer, or it would be posted twice.
    const mixed = await processPublishJob({
      jobData: baseJobData,
      publisher: {
        publish: async ({ platform }: PlatformPublishInput) => {
          if (platform === 'YOUTUBE_SHORTS') throw new ProviderRefusedPublishError('NO_CREDITS', 'no credits');
          return publishedResult(platform);
        }
      },
      platformPublishStore: { recordResults },
      maxPublishAttempts: 1,
      deferProviderRefusals: true
    });

    expect(mixed).toMatchObject({ status: 'PARTIAL_FAILED', providerRefusal: { reason: 'NO_CREDITS' } });
    expect(recordResults).toHaveBeenCalledOnce();
  });

  it('never defers when a platform outcome is unknown', async () => {
    const result = await processPublishJob({
      jobData: baseJobData,
      publisher: {
        publish: async ({ platform }: PlatformPublishInput) => {
          throw platform === 'TIKTOK'
            ? new PublishOutcomeUnknownError('maybe created')
            : new ProviderRefusedPublishError('NO_CREDITS', 'no credits');
        }
      },
      platformPublishStore: { recordResults: vi.fn(async () => []) },
      maxPublishAttempts: 1,
      deferProviderRefusals: true
    });

    expect(result).toMatchObject({ status: 'FAILED', requiresReconciliation: true });
  });

  it('does not retry an ambiguous provider error that could already have created a post', async () => {
    const sleep = vi.fn(async () => undefined);
    const publisher = {
      publish: vi.fn(async () => {
        throw new Error('publish outcome unknown after request was sent');
      })
    };

    const result = await processPublishJob({
      jobData: {
        ...baseJobData,
        platforms: ['TIKTOK']
      },
      publisher,
      platformPublishStore: { recordResults: vi.fn(async () => []) },
      maxPublishAttempts: 3,
      publishRetryBackoffMs: 100,
      sleep
    });

    expect(publisher.publish).toHaveBeenCalledTimes(1);
    expect(sleep).not.toHaveBeenCalled();
    expect(result.status).toBe('FAILED');
  });

  it('logs only safe metadata when a provider error contains identifiers or secrets', async () => {
    const sentinel =
      'provider secret=postpeer-live-secret externalPostId=provider-post-sensitive-123';
    const log = vi.spyOn(console, 'error').mockImplementation(() => undefined);

    try {
      await processPublishJob({
        jobData: {
          ...baseJobData,
          platforms: ['TIKTOK']
        },
        publisher: {
          publish: async () => {
            throw new Error(sentinel);
          }
        },
        platformPublishStore: { recordResults: vi.fn(async () => []) }
      });

      expect(log).toHaveBeenCalledWith('Publish worker operation failed', {
        category: 'PLATFORM_PUBLISH',
        code: 'PLATFORM_PUBLISH_FAILED',
        errorName: 'Error',
        platform: 'TIKTOK'
      });
      expect(JSON.stringify(log.mock.calls)).not.toContain(sentinel);
      expect(JSON.stringify(log.mock.calls)).not.toContain('postpeer-live-secret');
      expect(JSON.stringify(log.mock.calls)).not.toContain('provider-post-sensitive-123');
    } finally {
      log.mockRestore();
    }
  });

  it('does not expose a raw error just because it contains a known frame-rate token', async () => {
    const reason = 'frame_rate_check_failed secret=private-secret providerPostId=private-id';
    const log = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    try {
      const result = await processPublishJob({
        jobData: { ...baseJobData, platforms: ['TIKTOK'] },
        publisher: { publish: async () => { throw new Error(reason); } },
        platformPublishStore: { recordResults: vi.fn(async () => []) }
      });
      expect(result.platformResults[0]).toMatchObject({
        status: 'FAILED',
        errorMessage: 'Publishing to this platform failed. Please try again later.'
      });
      expect(JSON.stringify(result)).not.toContain(reason);
      expect(JSON.stringify(log.mock.calls)).not.toContain('private-secret');
      expect(JSON.stringify(log.mock.calls)).not.toContain('private-id');
    } finally {
      log.mockRestore();
    }
  });

  it('fails a disabled TikTok Direct Post permanently with fixed draft guidance', async () => {
    const sleep = vi.fn(async () => undefined);
    const publisher = { publish: vi.fn(async () => { throw createTikTokDirectPostDisabledError(); }) };
    const log = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    try {
      const result = await processPublishJob({
        jobData: { ...baseJobData, platforms: ['TIKTOK'] },
        publisher,
        platformPublishStore: { recordResults: vi.fn(async () => []) },
        maxPublishAttempts: 3,
        publishRetryBackoffMs: 100,
        sleep
      });
      expect(publisher.publish).toHaveBeenCalledTimes(1);
      expect(sleep).not.toHaveBeenCalled();
      expect(result).toMatchObject({
        status: 'FAILED',
        platformResults: [{
          platform: 'TIKTOK', status: 'FAILED',
          errorMessage: 'TikTok Direct Post is not available right now. No video was sent to TikTok. Send it to TikTok as a draft instead.'
        }]
      });
      expect(result.requiresReconciliation).not.toBe(true);
    } finally {
      log.mockRestore();
    }
  });

  it('surfaces an unconfirmed provider outcome without retrying the publish call', async () => {
    const sleep = vi.fn(async () => undefined);
    const publisher = {
      publish: vi.fn(async () => {
        throw new PublishOutcomeUnknownError('provider accepted the request but polling timed out');
      })
    };

    const result = await processPublishJob({
      jobData: {
        ...baseJobData,
        platforms: ['TIKTOK']
      },
      publisher,
      platformPublishStore: { recordResults: vi.fn(async () => []) },
      maxPublishAttempts: 3,
      publishRetryBackoffMs: 100,
      sleep
    });

    expect(publisher.publish).toHaveBeenCalledTimes(1);
    expect(sleep).not.toHaveBeenCalled();
    expect(result).toMatchObject({
      status: 'FAILED',
      requiresReconciliation: true,
      platformResults: [
        {
          platform: 'TIKTOK',
          status: 'FAILED',
          errorMessage:
            'Publishing result could not be confirmed. Check the platform before trying again.'
        }
      ]
    });
  });

  it('passes the post owner id to the platform publisher', async () => {
    const publisher = {
      publish: vi.fn(async ({ platform }: PlatformPublishInput) => ({
        platform,
        status: 'PUBLISHED' as const,
        deliveryOutcome: 'LIVE' as const,
        externalPostId: `mock-${platform}`,
        publishedAt: '2026-06-01T00:00:00.000Z'
      }))
    };

    await processPublishJob({
      jobData: {
        ...baseJobData,
        userId: 'seller-owner'
      },
      publisher,
      platformPublishStore: { recordResults: vi.fn(async () => []) }
    });

    expect(publisher.publish).toHaveBeenCalledWith(
      expect.objectContaining({
        userId: 'seller-owner',
        platform: 'TIKTOK'
      })
    );
    expect(publisher.publish).toHaveBeenCalledWith(
      expect.objectContaining({
        userId: 'seller-owner',
        platform: 'YOUTUBE_SHORTS'
      })
    );
  });

  it('passes the selected cover image and frame time to every platform publisher', async () => {
    const publisher = {
      publish: vi.fn(async ({ platform }: PlatformPublishInput) => publishedResult(platform))
    };

    await processPublishJob({
      jobData: {
        ...baseJobData,
        coverImageS3Key: 'uploads/covers/post-1.jpg',
        coverFrameTimeMs: 4200
      },
      publisher,
      platformPublishStore: { recordResults: vi.fn(async () => []) }
    });

    expect(publisher.publish).toHaveBeenCalledWith(
      expect.objectContaining({
        coverImageS3Key: 'uploads/covers/post-1.jpg',
        coverFrameTimeMs: 4200,
        platform: 'TIKTOK'
      })
    );
    expect(publisher.publish).toHaveBeenCalledWith(
      expect.objectContaining({
        coverImageS3Key: 'uploads/covers/post-1.jpg',
        coverFrameTimeMs: 4200,
        platform: 'YOUTUBE_SHORTS'
      })
    );
  });

  it('publishes to every selected platform and cleans up the uploaded video after all succeed', async () => {
    const publisher = {
      publish: vi.fn(async ({ platform }: PlatformPublishInput) => ({
        platform,
        status: 'PUBLISHED' as const,
        deliveryOutcome: 'LIVE' as const,
        externalPostId: `mock-${platform}`,
        publishedAt: '2026-06-01T00:00:00.000Z'
      }))
    };
    const storage = {
      deleteVideo: vi.fn(async () => undefined)
    };
    const platformPublishStore = {
      recordResults: vi.fn(async () => [])
    };

    const result = await processPublishJob({
      jobData: {
        ...baseJobData,
        coverImageS3Key: 'uploads/cover.jpg'
      },
      publisher,
      storage,
      platformPublishStore,
      deleteVideoAfterPublish: true
    });

    expect(publisher.publish).toHaveBeenCalledTimes(2);
    expect(publisher.publish).toHaveBeenCalledWith({
      postId: 'post-1',
      caption: 'Caption',
      videoS3Key: 'uploads/video.mp4',
      coverImageS3Key: 'uploads/cover.jpg',
      platform: 'TIKTOK'
    });
    expect(publisher.publish).toHaveBeenCalledWith({
      postId: 'post-1',
      caption: 'Caption',
      videoS3Key: 'uploads/video.mp4',
      coverImageS3Key: 'uploads/cover.jpg',
      platform: 'YOUTUBE_SHORTS'
    });
    expect(storage.deleteVideo).toHaveBeenCalledWith('uploads/video.mp4');
    expect(storage.deleteVideo).toHaveBeenCalledWith('uploads/cover.jpg');
    expect(storage.deleteVideo).toHaveBeenCalledTimes(2);
    expect(platformPublishStore.recordResults).toHaveBeenCalledWith({
      postId: 'post-1',
      results: [
        {
          platform: 'TIKTOK',
          status: 'PUBLISHED',
          deliveryOutcome: 'LIVE',
          externalPostId: 'mock-TIKTOK',
          publishedAt: '2026-06-01T00:00:00.000Z'
        },
        {
          platform: 'YOUTUBE_SHORTS',
          status: 'PUBLISHED',
          deliveryOutcome: 'LIVE',
          externalPostId: 'mock-YOUTUBE_SHORTS',
          publishedAt: '2026-06-01T00:00:00.000Z'
        }
      ]
    });
    expect(result).toEqual({
      postId: 'post-1',
      status: 'PUBLISHED',
      platformResults: [
        {
          platform: 'TIKTOK',
          status: 'PUBLISHED',
          deliveryOutcome: 'LIVE',
          externalPostId: 'mock-TIKTOK',
          publishedAt: '2026-06-01T00:00:00.000Z'
        },
        {
          platform: 'YOUTUBE_SHORTS',
          status: 'PUBLISHED',
          deliveryOutcome: 'LIVE',
          externalPostId: 'mock-YOUTUBE_SHORTS',
          publishedAt: '2026-06-01T00:00:00.000Z'
        }
      ],
      cleanup: {
        status: 'DELETED',
        videoS3Key: 'uploads/video.mp4',
        coverImageS3Key: 'uploads/cover.jpg'
      }
    });
  });

  it.each(['uploads/video.mp4', 'uploads/cover.jpg'])(
    'attempts every media cleanup when deleting %s fails',
    async (failingKey) => {
      const storage = {
        deleteVideo: vi.fn(async (key: string) => {
          if (key === failingKey) {
            throw new Error('r2 cleanup down');
          }
        })
      };

      const result = await processPublishJob({
        jobData: {
          ...baseJobData,
          coverImageS3Key: 'uploads/cover.jpg'
        },
        publisher: {
          publish: vi.fn(async ({ platform }: PlatformPublishInput) => publishedResult(platform))
        },
        storage,
        platformPublishStore: { recordResults: vi.fn(async () => []) },
        deleteVideoAfterPublish: true
      });

      expect(storage.deleteVideo).toHaveBeenCalledWith('uploads/video.mp4');
      expect(storage.deleteVideo).toHaveBeenCalledWith('uploads/cover.jpg');
      expect(storage.deleteVideo).toHaveBeenCalledTimes(2);
      expect(result).toMatchObject({
        status: 'PUBLISHED',
        cleanup: {
          status: 'FAILED',
          videoS3Key: 'uploads/video.mp4',
          coverImageS3Key: 'uploads/cover.jpg',
          errorMessage: 'Video cleanup failed. Please try again later.'
        }
      });
    }
  );

  it('does NOT delete the video by default, even when all platforms succeed', async () => {
    const publisher = {
      publish: vi.fn(async ({ platform }: PlatformPublishInput) => ({
        platform,
        status: 'PUBLISHED' as const,
        deliveryOutcome: 'LIVE' as const,
        externalPostId: `mock-${platform}`,
        publishedAt: '2026-06-01T00:00:00.000Z'
      }))
    };
    const storage = { deleteVideo: vi.fn(async (_key: string) => undefined) };
    const platformPublishStore = { recordResults: vi.fn(async () => []) };

    const result = await processPublishJob({
      jobData: baseJobData,
      publisher,
      storage,
      platformPublishStore
      // deleteVideoAfterPublish omitted -> defaults to false (safe for async
      // PostPeer media fetch).
    });

    expect(storage.deleteVideo).not.toHaveBeenCalled();
    expect(result.cleanup.status).toBe('SKIPPED');
  });

  it('skips cleanup and reports failed platform results when a platform publish fails', async () => {
    const publisher = {
      publish: vi.fn(async ({ platform }: PlatformPublishInput) => {
        if (platform === 'YOUTUBE_SHORTS') {
          throw new Error('YouTube API unavailable');
        }

        return {
          platform,
          status: 'PUBLISHED' as const,
          deliveryOutcome: 'LIVE' as const,
          externalPostId: `mock-${platform}`,
          publishedAt: '2026-06-01T00:00:00.000Z'
        };
      })
    };
    const storage = {
      deleteVideo: vi.fn(async () => undefined)
    };

    const result = await processPublishJob({
      jobData: baseJobData,
      publisher,
      storage
    });

    expect(storage.deleteVideo).not.toHaveBeenCalled();
    expect(result).toEqual({
      postId: 'post-1',
      status: 'PARTIAL_FAILED',
      platformResults: [
        {
          platform: 'TIKTOK',
          status: 'PUBLISHED',
          deliveryOutcome: 'LIVE',
          externalPostId: 'mock-TIKTOK',
          publishedAt: '2026-06-01T00:00:00.000Z'
        },
        {
          platform: 'YOUTUBE_SHORTS',
          status: 'FAILED',
          errorMessage: 'Publishing to this platform failed. Please try again later.'
        }
      ],
      cleanup: {
        status: 'SKIPPED',
        videoS3Key: 'uploads/video.mp4'
      }
    });
  });

  it('reports cleanup failure without failing an already published job', async () => {
    const publisher = {
      publish: vi.fn(async ({ platform }: PlatformPublishInput) => ({
        platform,
        status: 'PUBLISHED' as const,
        deliveryOutcome: 'LIVE' as const,
        externalPostId: `mock-${platform}`,
        publishedAt: '2026-06-01T00:00:00.000Z'
      }))
    };
    const storage = {
      deleteVideo: vi.fn(async () => {
        throw new Error('r2 cleanup down');
      })
    };

    const result = await processPublishJob({
      jobData: baseJobData,
      publisher,
      storage,
      deleteVideoAfterPublish: true
    });

    expect(storage.deleteVideo).toHaveBeenCalledWith('uploads/video.mp4');
    expect(result).toMatchObject({
      postId: 'post-1',
      status: 'PUBLISHED',
      cleanup: {
        status: 'FAILED',
        videoS3Key: 'uploads/video.mp4',
        errorMessage: 'Video cleanup failed. Please try again later.'
      }
    });
  });

  it('publishes each unique platform once for legacy jobs with duplicates', async () => {
    const publisher = {
      publish: vi.fn(async ({ platform }: PlatformPublishInput) => ({
        platform,
        status: 'PUBLISHED' as const,
        deliveryOutcome: 'LIVE' as const,
        externalPostId: `mock-${platform}`,
        publishedAt: '2026-06-01T00:00:00.000Z'
      }))
    };

    const result = await processPublishJob({
      jobData: {
        ...baseJobData,
        platforms: ['TIKTOK', 'TIKTOK', 'YOUTUBE_SHORTS']
      },
      publisher
    });

    expect(publisher.publish).toHaveBeenCalledTimes(2);
    expect(result.platformResults.map((item) => item.platform)).toEqual([
      'TIKTOK',
      'YOUTUBE_SHORTS'
    ]);
  });
});
