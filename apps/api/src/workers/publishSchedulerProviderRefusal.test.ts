import { afterEach, describe, expect, it, vi } from 'vitest';

import { createInMemoryPlatformPublishStore } from '../modules/platformPublishes/platformPublishStore.js';
import { createPostStore } from '../modules/posts/postStore.js';
import { createPublishScheduler, providerRefusalMaxWaitMs } from './publishScheduler.js';
import { ProviderRefusedPublishError, type PlatformPublishInput } from './publishWorker.js';

const minute = 60_000;

const published = ({ platform, postId }: PlatformPublishInput) => ({
  platform,
  status: 'PUBLISHED' as const,
  deliveryOutcome: 'LIVE' as const,
  externalPostId: `${platform}-${postId}`,
  publishedAt: new Date().toISOString()
});

afterEach(() => {
  vi.restoreAllMocks();
  vi.useRealTimers();
});

describe('publish scheduler after a provider refusal', () => {
  it('keeps a refused post queued, pauses publishing, alerts once, and sends it when credits are back', async () => {
    const postStore = createPostStore();
    const platformPublishStore = createInMemoryPlatformPublishStore();
    const post = await postStore.create({
      userId: 'seller-refused', caption: 'Clip', videoS3Key: 'uploads/seller-refused/clip.mp4', platforms: ['TIKTOK']
    });
    let creditsBack = false;
    const publisher = {
      publish: vi.fn(async (input: PlatformPublishInput) => {
        if (!creditsBack) throw new ProviderRefusedPublishError('NO_CREDITS', 'no credits');
        return published(input);
      })
    };
    const notifyPublishResult = vi.fn(async () => undefined);
    const errors = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    let clock = Date.now();
    const scheduler = createPublishScheduler({
      postStore, platformPublishStore, publisher, notifier: { notifyPublishResult },
      now: () => new Date(clock).toISOString()
    });

    await scheduler.runOnce();

    expect((await postStore.findOwned({ postId: post.id, userId: 'seller-refused' }))?.status).toBe('QUEUED');
    expect(await platformPublishStore.listForPostIds([post.id])).toEqual([]);
    expect(notifyPublishResult).not.toHaveBeenCalled();
    expect(errors).toHaveBeenCalledWith('Social publishing paused', {
      code: 'PUBLISH_PROVIDER_NO_CREDITS', resumeInSeconds: 600
    });

    // Still paused five minutes later: nothing is tried.
    clock += 5 * minute;
    await scheduler.runOnce();
    expect(publisher.publish).toHaveBeenCalledOnce();

    creditsBack = true;
    clock += 6 * minute;
    await scheduler.runOnce();

    expect(publisher.publish).toHaveBeenCalledTimes(2);
    expect((await postStore.findOwned({ postId: post.id, userId: 'seller-refused' }))?.status).toBe('PUBLISHED');
    expect(errors.mock.calls.filter(([message]) => message === 'Social publishing paused')).toHaveLength(1);
  });

  it('fails a refused post once it has waited a day past its time, as before', async () => {
    const postStore = createPostStore();
    const platformPublishStore = createInMemoryPlatformPublishStore();
    const clock = Date.now();
    const post = await postStore.create({
      userId: 'seller-late', caption: 'Clip', videoS3Key: 'uploads/seller-late/clip.mp4', platforms: ['TIKTOK'],
      scheduledAt: new Date(clock - providerRefusalMaxWaitMs - minute).toISOString()
    });
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    const scheduler = createPublishScheduler({
      postStore, platformPublishStore,
      publisher: { publish: async () => { throw new ProviderRefusedPublishError('NO_CREDITS', 'no credits'); } },
      now: () => new Date(clock).toISOString()
    });

    await scheduler.runOnce();

    expect((await postStore.findOwned({ postId: post.id, userId: 'seller-late' }))?.status).toBe('FAILED');
    expect(await platformPublishStore.listForPostIds([post.id]))
      .toEqual([expect.objectContaining({ platform: 'TIKTOK', status: 'FAILED' })]);
  });

  it('pauses for the provider Retry-After after a rate limit, within bounds', async () => {
    vi.useFakeTimers();
    const postStore = createPostStore();
    const platformPublishStore = createInMemoryPlatformPublishStore();
    await postStore.create({
      userId: 'seller-busy', caption: 'Clip', videoS3Key: 'uploads/seller-busy/clip.mp4', platforms: ['TIKTOK']
    });
    const errors = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    const scheduler = createPublishScheduler({
      postStore, platformPublishStore,
      publisher: { publish: async () => { throw new ProviderRefusedPublishError('RATE_LIMITED', 'slow down', 120_000); } }
    });

    const run = scheduler.runOnce();
    await vi.advanceTimersByTimeAsync(60_000);
    await run;

    expect(errors).toHaveBeenCalledWith('Social publishing paused', {
      code: 'PUBLISH_PROVIDER_RATE_LIMITED', resumeInSeconds: 120
    });
  });
});
