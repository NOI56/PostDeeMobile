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

  it('keeps a post refused for the API key queued, tries it once, and tells the team once', async () => {
    const postStore = createPostStore();
    const platformPublishStore = createInMemoryPlatformPublishStore();
    const post = await postStore.create({
      userId: 'seller-key', caption: 'Clip', videoS3Key: 'uploads/seller-key/clip.mp4', platforms: ['TIKTOK']
    });
    const publisher = {
      publish: vi.fn(async () => { throw new ProviderRefusedPublishError('UNAUTHORIZED', 'key refused'); })
    };
    const onProviderRefusing = vi.fn();
    const notifyPublishResult = vi.fn(async () => undefined);
    const errors = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    let clock = Date.now();
    const scheduler = createPublishScheduler({
      postStore, platformPublishStore, publisher, notifier: { notifyPublishResult }, onProviderRefusing,
      now: () => new Date(clock).toISOString()
    });

    await scheduler.runOnce();

    // Not retried in place: a refused key does not come back within seconds.
    expect(publisher.publish).toHaveBeenCalledOnce();
    expect((await postStore.findOwned({ postId: post.id, userId: 'seller-key' }))?.status).toBe('QUEUED');
    expect(notifyPublishResult).not.toHaveBeenCalled();
    expect(errors).toHaveBeenCalledWith('Social publishing paused', {
      code: 'PUBLISH_PROVIDER_UNAUTHORIZED', resumeInSeconds: 600
    });
    expect(onProviderRefusing).toHaveBeenCalledExactlyOnceWith({ reason: 'UNAUTHORIZED', refusingForMinutes: 0 });

    // Tried again after the pause and refused again: no second alert within the hour.
    clock += 11 * minute;
    await scheduler.runOnce();
    expect(publisher.publish).toHaveBeenCalledTimes(2);
    expect(onProviderRefusing).toHaveBeenCalledOnce();
  });

  it('tells the team when the service stays unavailable for 30 minutes, not before', async () => {
    vi.useFakeTimers();
    const postStore = createPostStore();
    const platformPublishStore = createInMemoryPlatformPublishStore();
    await postStore.create({
      userId: 'seller-down', caption: 'Clip', videoS3Key: 'uploads/seller-down/clip.mp4', platforms: ['YOUTUBE_SHORTS']
    });
    const onProviderRefusing = vi.fn();
    vi.spyOn(console, 'error').mockImplementation(() => undefined);
    vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    let clock = Date.now();
    const scheduler = createPublishScheduler({
      postStore, platformPublishStore, onProviderRefusing,
      publisher: { publish: async () => { throw new ProviderRefusedPublishError('UNAVAILABLE', 'down'); } },
      now: () => new Date(clock).toISOString()
    });
    // Each poll retries the refusal in place a few seconds before deferring the post.
    const poll = async () => {
      const run = scheduler.runOnce();
      await vi.advanceTimersByTimeAsync(10_000);
      await run;
    };

    for (let elapsed = 0; elapsed < 30 * minute; elapsed += 2 * minute) {
      await poll();
      clock += 2 * minute;
    }
    expect(onProviderRefusing).not.toHaveBeenCalled();

    await poll();
    expect(onProviderRefusing).toHaveBeenCalledExactlyOnceWith({ reason: 'UNAVAILABLE', refusingForMinutes: 30 });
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
