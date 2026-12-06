import { describe, expect, it, vi } from 'vitest';

import { createInMemoryDeviceTokenStore } from '../devices/deviceTokenStore.js';
import type { Platform } from '../posts/postStore.js';
import { createPublishNotifier, maxNamedFailedPlatforms } from './publishNotifier.js';

describe('publish notifier', () => {
  it('labels the exact recipient and sends only that owner device tokens', async () => {
    const deviceTokenStore = createInMemoryDeviceTokenStore();
    await deviceTokenStore.register({ userId: 'owner-a', token: 'token-a' });
    await deviceTokenStore.register({ userId: 'owner-b', token: 'token-b' });
    const send = vi.fn(async () => undefined);
    await createPublishNotifier({ deviceTokenStore, pushSender: { send } })
      .notifyPublishResult({ userId: 'owner-a', postId: 'private-a', outcome: 'PUBLISHED' });
    expect(send).toHaveBeenCalledWith(expect.objectContaining({
      tokens: ['token-a'],
      data: { postId: 'private-a', type: 'publish_result', userId: 'owner-a', outcome: 'PUBLISHED' }
    }));
  });

  it('sends a Thai push to every registered device on success', async () => {
    const deviceTokenStore = createInMemoryDeviceTokenStore();
    await deviceTokenStore.register({ userId: 'u1', token: 't1' });
    await deviceTokenStore.register({ userId: 'u1', token: 't2' });
    const send = vi.fn(async () => undefined);
    const notifier = createPublishNotifier({
      deviceTokenStore,
      pushSender: { send }
    });

    await notifier.notifyPublishResult({
      userId: 'u1',
      postId: 'p1',
      outcome: 'PUBLISHED'
    });

    expect(send).toHaveBeenCalledTimes(1);
    expect(send).toHaveBeenCalledWith({
      tokens: ['t1', 't2'],
      title: 'ส่งคลิปสำเร็จ',
      body: 'ระบบส่งคลิปไปยังช่องทางที่เลือกเรียบร้อยแล้ว แตะเพื่อดูผลลัพธ์',
      data: { postId: 'p1', userId: 'u1', type: 'publish_result', outcome: 'PUBLISHED' }
    });
  });

  it.each(['PUBLISHED', 'PARTIAL_PUBLISHED', 'FAILED'] as const)(
    'carries the %s outcome in the push data', async (outcome) => {
      const deviceTokenStore = createInMemoryDeviceTokenStore();
      await deviceTokenStore.register({ userId: 'u1', token: 't1' });
      const send = vi.fn(async () => undefined);
      await createPublishNotifier({ deviceTokenStore, pushSender: { send } })
        .notifyPublishResult({ userId: 'u1', postId: 'p1', outcome });
      expect(send).toHaveBeenCalledWith(expect.objectContaining({
        data: { postId: 'p1', userId: 'u1', type: 'publish_result', outcome }
      }));
    });

  it('uses partial-success copy for PARTIAL_PUBLISHED', async () => {
    const deviceTokenStore = createInMemoryDeviceTokenStore();
    await deviceTokenStore.register({ userId: 'u1', token: 't1' });
    const send = vi.fn(async () => undefined);
    const notifier = createPublishNotifier({
      deviceTokenStore,
      pushSender: { send }
    });

    await notifier.notifyPublishResult({
      userId: 'u1',
      postId: 'p1',
      outcome: 'PARTIAL_PUBLISHED'
    });

    expect(send).toHaveBeenCalledWith(
      expect.objectContaining({ title: 'ส่งคลิปสำเร็จบางช่องทาง' })
    );
  });

  it('names the failed channel of a partial post without changing the title or data', async () => {
    const deviceTokenStore = createInMemoryDeviceTokenStore();
    await deviceTokenStore.register({ userId: 'u1', token: 't1' });
    const send = vi.fn(async () => undefined);
    await createPublishNotifier({ deviceTokenStore, pushSender: { send } }).notifyPublishResult({
      userId: 'u1', postId: 'p1', outcome: 'PARTIAL_PUBLISHED', failedPlatforms: ['YOUTUBE_SHORTS']
    });
    expect(send).toHaveBeenCalledWith({
      tokens: ['t1'],
      title: 'ส่งคลิปสำเร็จบางช่องทาง',
      body: 'YouTube Shorts ส่งไม่สำเร็จ แตะเพื่อดูรายละเอียด',
      data: { postId: 'p1', userId: 'u1', type: 'publish_result', outcome: 'PARTIAL_PUBLISHED' }
    });
  });

  it.each([
    [['YOUTUBE_SHORTS', 'TIKTOK'], 'TikTok และ YouTube Shorts ส่งไม่สำเร็จ แตะเพื่อดูรายละเอียด'],
    [['THREADS', 'FACEBOOK_REELS', 'INSTAGRAM_REELS', 'THREADS'],
      'Instagram Reels, Facebook Reels และ Threads ส่งไม่สำเร็จ แตะเพื่อดูรายละเอียด']
  ] as const)('names up to three failed channels of a failed post in app order: %j', async (failedPlatforms, body) => {
    expect(maxNamedFailedPlatforms).toBe(3);
    const deviceTokenStore = createInMemoryDeviceTokenStore();
    await deviceTokenStore.register({ userId: 'u1', token: 't1' });
    const send = vi.fn(async () => undefined);
    await createPublishNotifier({ deviceTokenStore, pushSender: { send } })
      .notifyPublishResult({ userId: 'u1', postId: 'p1', outcome: 'FAILED', failedPlatforms });
    expect(send).toHaveBeenCalledWith(expect.objectContaining({ title: 'ส่งคลิปไม่สำเร็จ', body }));
  });

  it.each([
    ['PARTIAL_PUBLISHED', [], 'บางช่องทางส่งคลิปไม่สำเร็จ แตะเพื่อดูรายละเอียด'],
    ['PARTIAL_PUBLISHED', ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'],
      'บางช่องทางส่งคลิปไม่สำเร็จ แตะเพื่อดูรายละเอียด'],
    ['PARTIAL_PUBLISHED', ['TIKTOK', 'SHOPEE_VIDEO'], 'บางช่องทางส่งคลิปไม่สำเร็จ แตะเพื่อดูรายละเอียด'],
    ['FAILED', ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS', 'THREADS'],
      'ส่งคลิปไปยังช่องทางที่เลือกไม่สำเร็จ แตะเพื่อดูรายละเอียด'],
    ['PUBLISHED', ['TIKTOK'], 'ระบบส่งคลิปไปยังช่องทางที่เลือกเรียบร้อยแล้ว แตะเพื่อดูผลลัพธ์']
  ] as const)('keeps the generic %s text for the failed list %j', async (outcome, failedPlatforms, body) => {
    const deviceTokenStore = createInMemoryDeviceTokenStore();
    await deviceTokenStore.register({ userId: 'u1', token: 't1' });
    const send = vi.fn(async () => undefined);
    await createPublishNotifier({ deviceTokenStore, pushSender: { send } }).notifyPublishResult({
      userId: 'u1', postId: 'p1', outcome, failedPlatforms: failedPlatforms as unknown as Platform[]
    });
    expect(send).toHaveBeenCalledWith(expect.objectContaining({ body }));
  });

  it('does not send when the user has no registered devices', async () => {
    const deviceTokenStore = createInMemoryDeviceTokenStore();
    const send = vi.fn(async () => undefined);
    const notifier = createPublishNotifier({
      deviceTokenStore,
      pushSender: { send }
    });

    await notifier.notifyPublishResult({
      userId: 'u1',
      postId: 'p1',
      outcome: 'FAILED'
    });

    expect(send).not.toHaveBeenCalled();
  });

  it('unregisters tokens the push provider reports as no longer valid', async () => {
    const deviceTokenStore = createInMemoryDeviceTokenStore();
    await deviceTokenStore.register({ userId: 'u1', token: 'stale' });
    await deviceTokenStore.register({ userId: 'u1', token: 'live' });
    await deviceTokenStore.register({ userId: 'u2', token: 'other' });
    const notifier = createPublishNotifier({
      deviceTokenStore,
      pushSender: { send: async () => ({ invalidTokens: ['stale'] }) }
    });

    await notifier.notifyPublishResult({ userId: 'u1', postId: 'p1', outcome: 'PUBLISHED' });

    expect((await deviceTokenStore.listForUser('u1')).map((device) => device.token))
      .toEqual(['live']);
    expect(await deviceTokenStore.listForUser('u2')).toHaveLength(1);
  });

  it('does not send when there is no user id', async () => {
    const deviceTokenStore = createInMemoryDeviceTokenStore();
    await deviceTokenStore.register({ userId: 'u1', token: 't1' });
    const send = vi.fn(async () => undefined);
    const notifier = createPublishNotifier({
      deviceTokenStore,
      pushSender: { send }
    });

    await notifier.notifyPublishResult({ postId: 'p1', outcome: 'PUBLISHED' });

    expect(send).not.toHaveBeenCalled();
  });
});
