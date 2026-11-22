import { describe, expect, it, vi } from 'vitest';

import { createInMemoryPlatformPublishStore } from '../modules/platformPublishes/platformPublishStore.js';
import { createPostStore } from '../modules/posts/postStore.js';
import { createPublishScheduler } from './publishScheduler.js';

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
