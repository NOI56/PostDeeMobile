import { describe, expect, it, vi } from 'vitest';

import { createInMemoryPlatformPublishStore } from '../modules/platformPublishes/platformPublishStore.js';
import { createPostStore } from '../modules/posts/postStore.js';
import { createPublishScheduler } from './publishScheduler.js';
import { ProviderRefusedPublishError } from './publishWorker.js';

// SOCIAL_PUBLISHER=postproxy: the poll runs the PostProxy outbox instead of
// the due-post loop, so the in-process publisher never sends anything.
describe('publish scheduler with replacement due work', () => {
  it('runs only the replacement work on each poll and keeps readiness healthy', async () => {
    const postStore = createPostStore();
    await postStore.create({ userId: 'owner', caption: 'due', videoS3Key: 'uploads/owner/a.mp4', platforms: ['TIKTOK'] });
    const listDue = vi.spyOn(postStore, 'listDue');
    const publish = vi.fn();
    const runDueWork = vi.fn(async () => undefined);
    const scheduler = createPublishScheduler({
      postStore, platformPublishStore: createInMemoryPlatformPublishStore(), publisher: { publish }, runDueWork
    });

    await scheduler.start();
    await scheduler.runOnce();
    await scheduler.runOnce();

    expect(runDueWork).toHaveBeenCalledTimes(2);
    expect(listDue).not.toHaveBeenCalled();
    expect(publish).not.toHaveBeenCalled();
    await expect(scheduler.checkReady!()).resolves.toBeUndefined();
    scheduler.stop();
  });

  // Since 2026-12-03 the side work no longer waits for the due-post loop
  // (publishSchedulerSideWork.test.ts); each poll still runs both.
  it('runs side work next to the due-post loop, also while the loop is paused, and never changes readiness', async () => {
    const postStore = createPostStore();
    await postStore.create({ userId: 'owner', caption: 'due', videoS3Key: 'uploads/owner/a.mp4', platforms: ['TIKTOK'] });
    const order: string[] = [];
    const publish = vi.fn(async () => {
      order.push('publish');
      throw new ProviderRefusedPublishError('NO_CREDITS', 'credits used up');
    });
    const runSideWork = vi.fn()
      .mockImplementationOnce(async () => { order.push('side'); })
      .mockImplementationOnce(async () => { order.push('side'); throw new Error('side work failed'); })
      .mockImplementation(async () => { order.push('side'); });
    const scheduler = createPublishScheduler({
      postStore, platformPublishStore: createInMemoryPlatformPublishStore(), publisher: { publish }, runSideWork,
      maxPrePublishAttempts: 1
    });
    const errors = vi.spyOn(console, 'error').mockImplementation(() => undefined);

    await scheduler.start();
    // The due post is refused, which pauses the due-post loop.
    await scheduler.runOnce();
    expect([...order].sort()).toEqual(['publish', 'side']);
    // Paused: only the side work runs; its failure is only reported.
    await scheduler.runOnce();
    await scheduler.runOnce();
    errors.mockRestore();
    expect(order.slice(2)).toEqual(['side', 'side']);
    expect(publish).toHaveBeenCalledTimes(1);
    await expect(scheduler.checkReady!()).resolves.toBeUndefined();
    scheduler.stop();
  });

  it('keeps every poll as before without side work while the loop is paused', async () => {
    const postStore = createPostStore();
    await postStore.create({ userId: 'owner', caption: 'due', videoS3Key: 'uploads/owner/a.mp4', platforms: ['TIKTOK'] });
    const listDue = vi.spyOn(postStore, 'listDue');
    const publish = vi.fn(async () => { throw new ProviderRefusedPublishError('NO_CREDITS', 'credits used up'); });
    const scheduler = createPublishScheduler({
      postStore, platformPublishStore: createInMemoryPlatformPublishStore(), publisher: { publish }, maxPrePublishAttempts: 1
    });
    const errors = vi.spyOn(console, 'error').mockImplementation(() => undefined);
    await scheduler.start();
    await scheduler.runOnce();
    const reads = listDue.mock.calls.length;
    await scheduler.runOnce();
    errors.mockRestore();
    expect(listDue).toHaveBeenCalledTimes(reads);
    scheduler.stop();
  });

  it('marks the poll unhealthy while the replacement work fails', async () => {
    const runDueWork = vi.fn().mockRejectedValueOnce(new Error('database down')).mockResolvedValue(undefined);
    const scheduler = createPublishScheduler({
      postStore: createPostStore(), platformPublishStore: createInMemoryPlatformPublishStore(), runDueWork
    });

    await scheduler.start();
    await expect(scheduler.runOnce()).rejects.toThrow('database down');
    await expect(scheduler.checkReady!()).rejects.toThrow('Publish scheduler unavailable');
    await scheduler.runOnce();
    await expect(scheduler.checkReady!()).resolves.toBeUndefined();
    scheduler.stop();
  });
});
