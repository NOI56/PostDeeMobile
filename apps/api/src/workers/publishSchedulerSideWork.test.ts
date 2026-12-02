import { afterEach, describe, expect, it, vi } from 'vitest';

import { createInMemoryPlatformPublishStore } from '../modules/platformPublishes/platformPublishStore.js';
import { createPostStore } from '../modules/posts/postStore.js';
import { createPublishScheduler } from './publishScheduler.js';
import type { PlatformPublishInput } from './publishWorker.js';

const deferred = () => {
  let resolve!: () => void;
  const promise = new Promise<void>((done) => { resolve = done; });
  return { promise, resolve };
};

// The free plan on PostPeer (and a rollback from PostProxy): the due-post
// loop sends free members' posts through PostPeer, where one publish may poll
// for minutes, and the side work runs PostProxy for paid members. Neither may
// wait for the other.
const createSchedulerWithSlowPublish = async ({
  runSideWork,
  intervalMs = 5_000
}: {
  runSideWork: () => Promise<void>;
  intervalMs?: number;
}) => {
  const postStore = createPostStore();
  await postStore.create({
    userId: 'free-member', caption: 'due', videoS3Key: 'uploads/free-member/a.mp4', platforms: ['TIKTOK']
  });
  const started = deferred();
  const publishing = deferred();
  const publish = vi.fn(async ({ platform }: PlatformPublishInput) => {
    started.resolve();
    await publishing.promise;
    return {
      platform, status: 'PUBLISHED' as const, deliveryOutcome: 'LIVE' as const, publishedAt: '2026-12-03T00:00:00.000Z'
    };
  });
  const scheduler = createPublishScheduler({
    postStore, platformPublishStore: createInMemoryPlatformPublishStore(), publisher: { publish }, runSideWork, intervalMs
  });
  return { scheduler, postStore, publish, started, publishing };
};

describe('publish scheduler side work next to the due-post loop', () => {
  afterEach(() => {
    vi.useRealTimers();
  });

  it('runs the side work while a slow due-post publish is still running', async () => {
    const runSideWork = vi.fn(async () => undefined);
    const { scheduler, publish, started, publishing } = await createSchedulerWithSlowPublish({ runSideWork });

    const first = scheduler.runOnce();
    await started.promise;
    await vi.waitFor(() => { expect(runSideWork).toHaveBeenCalledTimes(1); });
    // Another poll while the publish still runs: the side work runs again,
    // the due-post loop is not started a second time.
    const second = scheduler.runOnce();
    await vi.waitFor(() => { expect(runSideWork).toHaveBeenCalledTimes(2); });
    expect(publish).toHaveBeenCalledOnce();

    publishing.resolve();
    await Promise.all([first, second]);
    expect(publish).toHaveBeenCalledOnce();
  });

  it('keeps the side work on the scheduler interval while the due-post loop is busy', async () => {
    vi.useFakeTimers();
    const runSideWork = vi.fn(async () => undefined);
    const { scheduler, publish, started, publishing } = await createSchedulerWithSlowPublish({ runSideWork });
    await scheduler.start();

    await vi.advanceTimersByTimeAsync(5_000);
    await started.promise;
    expect(runSideWork).toHaveBeenCalledTimes(1);
    await vi.advanceTimersByTimeAsync(5_000);
    expect(runSideWork).toHaveBeenCalledTimes(2);
    await vi.advanceTimersByTimeAsync(5_000);
    expect(runSideWork).toHaveBeenCalledTimes(3);
    expect(publish).toHaveBeenCalledOnce();

    publishing.resolve();
    await scheduler.drain!();
  });

  it('never runs two side-work rounds at once, and a slow round does not hold the due-post loop', async () => {
    vi.useFakeTimers();
    const sideHeld = deferred();
    const runSideWork = vi.fn(async () => { await sideHeld.promise; });
    const postStore = createPostStore();
    const listDue = vi.spyOn(postStore, 'listDue');
    const scheduler = createPublishScheduler({
      postStore, platformPublishStore: createInMemoryPlatformPublishStore(), runSideWork, intervalMs: 5_000
    });
    await scheduler.start();

    await vi.advanceTimersByTimeAsync(15_000);
    // Three polls: the due-post loop ran each time, the side work once.
    expect(listDue).toHaveBeenCalledTimes(3);
    expect(runSideWork).toHaveBeenCalledTimes(1);
    const extra = scheduler.runOnce();
    expect(runSideWork).toHaveBeenCalledTimes(1);

    sideHeld.resolve();
    await extra;
    await vi.advanceTimersByTimeAsync(5_000);
    expect(runSideWork).toHaveBeenCalledTimes(2);
    await scheduler.drain!();
  });

  it('stops both on stop, and drains both before shutdown', async () => {
    vi.useFakeTimers();
    const sideHeld = deferred();
    const runSideWork = vi.fn(async () => { await sideHeld.promise; });
    const { scheduler, publish, started, publishing } = await createSchedulerWithSlowPublish({ runSideWork });
    await scheduler.start();
    await vi.advanceTimersByTimeAsync(5_000);
    await started.promise;
    expect(runSideWork).toHaveBeenCalledTimes(1);

    scheduler.stop();
    await vi.advanceTimersByTimeAsync(30_000);
    await scheduler.runOnce();
    expect(runSideWork).toHaveBeenCalledTimes(1);
    expect(publish).toHaveBeenCalledOnce();

    let drained = false;
    const drain = scheduler.drain!().then(() => { drained = true; });
    // Restarting is refused while either round is still running.
    await expect(scheduler.start()).rejects.toThrow('Publish scheduler is still draining');
    sideHeld.resolve();
    await vi.advanceTimersByTimeAsync(0);
    expect(drained).toBe(false);
    publishing.resolve();
    await drain;
    expect(drained).toBe(true);
  });

  it('keeps each side running when the other fails, and only the due-post loop sets readiness', async () => {
    const postStore = createPostStore();
    const runSideWork = vi.fn()
      .mockRejectedValueOnce(new Error('side work failed'))
      .mockResolvedValue(undefined);
    const scheduler = createPublishScheduler({
      postStore, platformPublishStore: createInMemoryPlatformPublishStore(), runSideWork
    });
    await scheduler.start();
    try {
      vi.spyOn(postStore, 'listDue').mockRejectedValueOnce(new Error('private database detail'));
      await expect(scheduler.runOnce()).rejects.toThrow();
      expect(runSideWork).toHaveBeenCalledTimes(1);
      await expect(scheduler.checkReady!()).rejects.toThrow('Publish scheduler unavailable');

      await scheduler.runOnce();
      expect(runSideWork).toHaveBeenCalledTimes(2);
      await expect(scheduler.checkReady!()).resolves.toBeUndefined();
    } finally {
      scheduler.stop();
    }
  });
});
