import { afterEach, describe, expect, it, vi } from 'vitest';

import { createInMemoryPlatformPublishStore } from '../modules/platformPublishes/platformPublishStore.js';
import { createPostStore } from '../modules/posts/postStore.js';
import { inProcessStalePublishMs } from './inProcessPublishResults.js';
import { reconcileInterruptedPublishes } from './interruptedPublishRecovery.js';
import { createPublishScheduler } from './publishScheduler.js';
import {
  PublishResultPendingError,
  type PlatformPublishInput,
  type PlatformPublishResultCheck,
  type PlatformPublishSuccess
} from './publishWorker.js';

// The in-process scheduler with a publisher that can hand a post over before
// it is final (PostPeer): a post still processing stays PUBLISHING without
// blocking readiness, and its result check finishes it with one push.

const start = Date.parse('2026-12-08T03:00:00.000Z');

const createScheduler = async () => {
  let current = start;
  const now = () => new Date(current).toISOString();
  const postStore = createPostStore();
  const platformPublishStore = createInMemoryPlatformPublishStore();
  const post = await postStore.create({
    userId: 'free-member', caption: 'Clip', videoS3Key: 'uploads/free-member/clip.mp4', platforms: ['TIKTOK']
  });
  let check: PlatformPublishResultCheck = { status: 'PUBLISHING' };
  const publisher = {
    publish: vi.fn(async (input: PlatformPublishInput) => {
      const saved = await input.onProviderAccepted?.({
        providerPostId: 'pp-1', nextCheckAt: new Date(current + 3 * 60_000).toISOString()
      });
      if (!saved) throw new Error('expected the scheduler to save the waiting platform');
      throw new PublishResultPendingError('pp-1');
    }),
    checkResult: vi.fn(async () => check)
  };
  const notifyPublishResult = vi.fn(async () => undefined);
  const onPostSettled = vi.fn(async () => undefined);
  const scheduler = createPublishScheduler({
    postStore, platformPublishStore, publisher, notifier: { notifyPublishResult }, onPostSettled, now,
    intervalMs: 60_000
  });
  return {
    scheduler, postStore, platformPublishStore, post, publisher, notifyPublishResult, onPostSettled,
    advance: (ms: number) => { current += ms; },
    setCheck: (value: PlatformPublishResultCheck) => { check = value; }
  };
};

describe('publish scheduler with background result checks', () => {
  afterEach(() => { vi.restoreAllMocks(); });

  it('keeps a post PostPeer is still processing PUBLISHING, ready, and finishes it later with one push', async () => {
    const fixture = await createScheduler();
    await fixture.scheduler.start();
    try {
      await fixture.scheduler.runOnce();

      expect(fixture.post.status).toBe('PUBLISHING');
      expect(fixture.notifyPublishResult).not.toHaveBeenCalled();
      expect(fixture.onPostSettled).not.toHaveBeenCalled();
      await expect(fixture.scheduler.checkReady!()).resolves.toBeUndefined();

      fixture.advance(4 * 60_000);
      fixture.setCheck({
        platform: 'TIKTOK', status: 'PUBLISHED', externalPostId: 'tiktok-video', providerPostId: 'pp-1',
        deliveryOutcome: 'PRIVATE', publishedAt: new Date(start + 4 * 60_000).toISOString()
      });
      await fixture.scheduler.runOnce();
      await fixture.scheduler.runOnce();

      expect(fixture.post.status).toBe('PUBLISHED');
      expect(fixture.notifyPublishResult.mock.calls).toEqual([[{
        userId: 'free-member', postId: fixture.post.id, outcome: 'PUBLISHED'
      }]]);
      expect(fixture.onPostSettled).toHaveBeenCalledOnce();
      expect(fixture.publisher.publish).toHaveBeenCalledOnce();
    } finally {
      fixture.scheduler.stop();
    }
  });

  it('settles a post at once when the check finished its waiting platform while another platform was still publishing', async () => {
    let current = start;
    const now = () => new Date(current).toISOString();
    const postStore = createPostStore();
    const platformPublishStore = createInMemoryPlatformPublishStore();
    const post = await postStore.create({
      userId: 'free-member', caption: 'Clip', videoS3Key: 'uploads/free-member/clip.mp4',
      platforms: ['TIKTOK', 'YOUTUBE_SHORTS']
    });
    let releaseYouTube!: () => void;
    const youTubeHeld = new Promise<void>((resolve) => { releaseYouTube = resolve; });
    const publisher = {
      publish: vi.fn(async (input: PlatformPublishInput): Promise<PlatformPublishSuccess> => {
        if (input.platform === 'TIKTOK') {
          await input.onProviderAccepted?.({ providerPostId: 'pp-tiktok', nextCheckAt: now() });
          throw new PublishResultPendingError('pp-tiktok');
        }
        // A slow publish call that outlasts the TikTok result check.
        await youTubeHeld;
        return {
          platform: input.platform, status: 'PUBLISHED', externalPostId: 'https://youtube.test/shorts/v',
          deliveryOutcome: 'LIVE', publishedAt: now()
        };
      }),
      checkResult: vi.fn(async (): Promise<PlatformPublishResultCheck> => ({
        platform: 'TIKTOK', status: 'PUBLISHED', externalPostId: 'tiktok-video', providerPostId: 'pp-tiktok',
        deliveryOutcome: 'PRIVATE', publishedAt: now()
      }))
    };
    const notifyPublishResult = vi.fn(async () => undefined);
    const onPostSettled = vi.fn(async () => undefined);
    const scheduler = createPublishScheduler({
      postStore, platformPublishStore, publisher, notifier: { notifyPublishResult }, onPostSettled, now,
      intervalMs: 60_000
    });
    const statusOf = async () => (await postStore.findOwned({ postId: post.id, userId: 'free-member' }))?.status;
    const tikTokStatus = async () =>
      (await platformPublishStore.listForPostIds([post.id])).find((record) => record.platform === 'TIKTOK')?.status;

    const firstPoll = scheduler.runOnce();
    await vi.waitFor(() => expect(publisher.publish).toHaveBeenCalledTimes(2));
    // The next poll's result check finishes TikTok; YouTube is still running,
    // so that check cannot settle the post.
    current += 31_000;
    const secondPoll = scheduler.runOnce();
    await vi.waitFor(async () => expect(await tikTokStatus()).toBe('PUBLISHED'));
    expect(await statusOf()).toBe('PUBLISHING');
    expect(notifyPublishResult).not.toHaveBeenCalled();

    releaseYouTube();
    await firstPoll;
    await secondPoll;

    // Settled by the run that ended last, not 15 minutes later.
    expect(await statusOf()).toBe('PUBLISHED');
    expect(notifyPublishResult.mock.calls).toEqual([[{ userId: 'free-member', postId: post.id, outcome: 'PUBLISHED' }]]);
    expect(onPostSettled).toHaveBeenCalledExactlyOnceWith(post.id);

    // Later polls change nothing and push nothing more.
    current += 31_000;
    await scheduler.runOnce();
    expect(notifyPublishResult).toHaveBeenCalledOnce();
    expect(onPostSettled).toHaveBeenCalledOnce();
    scheduler.stop();
  });

  it('finishes a publish a restart interrupted, after the threshold, without operator reconciliation', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const fixture = await createScheduler();
    await fixture.postStore.claimForPublish({ postId: fixture.post.id, expectedRunAt: fixture.post.createdAt });
    fixture.post.updatedAt = new Date(start - 60_000).toISOString();
    await fixture.scheduler.start();
    try {
      await expect(fixture.scheduler.checkReady!()).resolves.toBeUndefined();
      await fixture.scheduler.runOnce();
      expect(fixture.post.status).toBe('PUBLISHING');

      fixture.advance(inProcessStalePublishMs);
      await fixture.scheduler.runOnce();

      expect(fixture.post.status).toBe('FAILED');
      expect(fixture.publisher.publish).not.toHaveBeenCalled();
      expect(fixture.notifyPublishResult).toHaveBeenCalledWith({
        userId: 'free-member', postId: fixture.post.id, outcome: 'FAILED',
        failedPlatforms: ['TIKTOK'], unconfirmedPlatforms: ['TIKTOK']
      });
    } finally {
      fixture.scheduler.stop();
    }
  });

  it('still needs an operator at startup for a state the checks do not handle', async () => {
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    const fixture = await createScheduler();
    await fixture.postStore.claimForPublish({ postId: fixture.post.id, expectedRunAt: fixture.post.createdAt });
    await fixture.platformPublishStore.provider.ensurePending({
      postId: fixture.post.id, userId: 'free-member', platforms: ['TIKTOK'], nextAttemptAt: fixture.post.createdAt
    });
    await fixture.scheduler.start();
    try {
      await expect(fixture.scheduler.checkReady!()).rejects.toThrow('Publish scheduler unavailable');
    } finally {
      fixture.scheduler.stop();
    }
  });
});

describe('startup recovery with background result checks', () => {
  const createInterrupted = async () => {
    const postStore = createPostStore();
    const post = await postStore.create({
      userId: 'seller', caption: 'Clip', videoS3Key: 'uploads/seller/clip.mp4', platforms: ['TIKTOK', 'YOUTUBE_SHORTS']
    });
    await postStore.claimForPublish({ postId: post.id, expectedRunAt: post.createdAt });
    return { postStore, post, platformPublishStore: createInMemoryPlatformPublishStore() };
  };

  it('leaves posts the checks finish by themselves without asking for an operator', async () => {
    const { postStore, post, platformPublishStore } = await createInterrupted();
    await platformPublishStore.inProcess.markAccepted({
      postId: post.id, userId: 'seller', platform: 'TIKTOK', providerPostId: 'pp-1',
      acceptedAt: post.createdAt, nextCheckAt: post.createdAt
    });

    expect(await reconcileInterruptedPublishes({ postStore, platformPublishStore, resultsCheckedInBackground: true }))
      .toEqual({ recovered: 0, requiresReconciliation: 0 });
    // Without the checks the same post still needs an operator.
    expect(await reconcileInterruptedPublishes({ postStore, platformPublishStore }))
      .toEqual({ recovered: 0, requiresReconciliation: 1 });
    expect(post.status).toBe('PUBLISHING');
  });

  it('still finishes posts whose every platform has a saved final result', async () => {
    const { postStore, post, platformPublishStore } = await createInterrupted();
    await platformPublishStore.recordResults({
      postId: post.id,
      results: post.platforms.map((platform) => ({ platform, status: 'FAILED' as const, errorMessage: 'safe failure' }))
    });

    expect(await reconcileInterruptedPublishes({ postStore, platformPublishStore, resultsCheckedInBackground: true }))
      .toEqual({ recovered: 1, requiresReconciliation: 0 });
    expect(post.status).toBe('FAILED');
  });
});
