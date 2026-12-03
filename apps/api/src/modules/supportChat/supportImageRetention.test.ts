import { randomUUID } from 'node:crypto';
import { describe, expect, it, vi } from 'vitest';
import { createMemorySupportChatStore } from './supportChat.js';
import { createSupportImageRetentionSweeper, supportImageRetentionDays } from './supportImageRetention.js';

const day = 86_400_000;
const sendPicture = (store: ReturnType<typeof createMemorySupportChatStore>, userId: string) => {
  const id = randomUUID();
  return store.postFromMember({ userId, id: randomUUID(), body: '', attachment: { kind: 'IMAGE', image: {
    id, storageKey: `uploads/${userId}/${id}/support-image.jpg`, contentType: 'image/jpeg', sizeBytes: 10, width: 1, height: 1,
    sha256: 'a'.repeat(64) } } });
};

describe('support image retention', () => {
  it('deletes the files of pictures older than the retention period and marks them expired', async () => {
    let time = new Date('2026-12-03T03:00:00.000Z');
    const store = createMemorySupportChatStore({ now: () => time });
    const old = await sendPicture(store, 'member');
    time = new Date(time.getTime() + 2 * day);
    const recent = await sendPicture(store, 'member');
    const remove = vi.fn(async () => undefined);
    time = new Date(Date.parse('2026-12-03T03:00:00.000Z') + supportImageRetentionDays * day + day);
    const sweeper = createSupportImageRetentionSweeper({ store, files: { remove }, now: () => time, batchSize: 1 });
    await sweeper.runOnce();
    expect(remove).toHaveBeenCalledExactlyOnceWith(`uploads/member/${old.image!.id}/support-image.jpg`);
    const read = await store.readForMember('member', {});
    expect(read.messages.find(message => message.id === old.id)?.image?.expired).toBe(true);
    expect(read.messages.find(message => message.id === recent.id)?.image?.expired).toBe(false);
    await sweeper.runOnce();
    expect(remove).toHaveBeenCalledTimes(1);
  });

  it('keeps a picture owed to the next run when its file could not be deleted', async () => {
    let time = new Date('2026-12-03T03:00:00.000Z');
    const store = createMemorySupportChatStore({ now: () => time });
    const sent = await sendPicture(store, 'member');
    await sendPicture(store, 'member');
    time = new Date(time.getTime() + (supportImageRetentionDays + 1) * day);
    const remove = vi.fn(async () => { throw new Error('storage down'); });
    const warn = vi.spyOn(console, 'warn').mockImplementation(() => undefined);
    const sweeper = createSupportImageRetentionSweeper({ store, files: { remove }, now: () => time });
    await sweeper.runOnce();
    // The first failure ends the run: storage is likely unavailable.
    expect(remove).toHaveBeenCalledTimes(1);
    expect((await store.readImage({ userId: 'member', imageId: sent.image!.id }))?.purgedAt).toBeNull();
    expect(warn).toHaveBeenCalled();
    warn.mockRestore();
  });

  it('has nothing left to purge after the member deletes their account', async () => {
    let time = new Date('2026-12-03T03:00:00.000Z');
    const store = createMemorySupportChatStore({ now: () => time });
    const sent = await sendPicture(store, 'member');
    await store.deleteAllForUser!('member');
    time = new Date(time.getTime() + (supportImageRetentionDays + 1) * day);
    expect(await store.listImagesToPurge({ before: time, limit: 10 })).toEqual([]);
    expect(await store.readImage({ userId: 'member', imageId: sent.image!.id })).toBeNull();
  });

  it('runs on a timer only after start and stops on drain', async () => {
    vi.useFakeTimers();
    try {
      const store = createMemorySupportChatStore();
      const listImagesToPurge = vi.spyOn(store, 'listImagesToPurge');
      const sweeper = createSupportImageRetentionSweeper({ store, files: { remove: async () => undefined },
        firstRunDelayMs: 1000, intervalMs: 5000 });
      await vi.advanceTimersByTimeAsync(10_000);
      expect(listImagesToPurge).not.toHaveBeenCalled();
      sweeper.start();
      await vi.advanceTimersByTimeAsync(1000);
      expect(listImagesToPurge).toHaveBeenCalledTimes(1);
      await sweeper.drain();
      await vi.advanceTimersByTimeAsync(20_000);
      expect(listImagesToPurge).toHaveBeenCalledTimes(1);
    } finally {
      vi.useRealTimers();
    }
  });
});
