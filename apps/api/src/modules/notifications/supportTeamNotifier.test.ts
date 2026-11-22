import { describe, expect, it, vi } from 'vitest';
import { createInMemoryDeviceTokenStore } from '../devices/deviceTokenStore.js';
import {
  createPublishingPausedTeamNotifier,
  createSupportTeamNotifier,
  publishingPausedAlertIntervalMs
} from './supportTeamNotifier.js';

describe('support team notifier', () => {
  it('notifies deduplicated allowed administrators with their recipient UID and no customer details', async () => {
    const deviceTokenStore = createInMemoryDeviceTokenStore();
    await deviceTokenStore.register({ userId: 'owner', token: 'owner-live', platform: 'ANDROID' });
    await deviceTokenStore.register({ userId: 'owner', token: 'owner-dead', platform: 'IOS' });
    await deviceTokenStore.register({ userId: 'viewer', token: 'viewer-live', platform: 'ANDROID' });
    await deviceTokenStore.register({ userId: 'member', token: 'member-private', platform: 'ANDROID' });
    const send = vi.fn(async () => ({ invalidTokens: ['owner-dead', 'member-private'] }));
    await createSupportTeamNotifier({ deviceTokenStore, adminUserIds: ['owner', 'viewer', 'owner'], pushSender: { send } })();
    expect(send).toHaveBeenCalledTimes(2);
    expect(send).toHaveBeenCalledWith({ tokens: ['owner-live', 'owner-dead'], title: 'มีข้อความใหม่ถึงทีมงาน PostDee',
      body: 'เปิดเว็บแอดมินเพื่ออ่านและตอบกลับ', data: { userId: 'owner', type: 'support_new_message' } });
    expect(send).toHaveBeenCalledWith(expect.objectContaining({ tokens: ['viewer-live'], data: { userId: 'viewer', type: 'support_new_message' } }));
    expect(JSON.stringify(send.mock.calls)).not.toContain('member-private');
    expect((await deviceTokenStore.listForUser('owner')).map(device => device.token)).toEqual(['owner-live']);
    expect((await deviceTokenStore.listForUser('member')).map(device => device.token)).toEqual(['member-private']);
  });
  it('skips administrators without registered devices and continues after one recipient fails', async () => {
    const deviceTokenStore = createInMemoryDeviceTokenStore();
    await deviceTokenStore.register({ userId: 'owner', token: 'owner-token' });
    await deviceTokenStore.register({ userId: 'viewer', token: 'viewer-token' });
    const send = vi.fn(async ({ tokens }: { tokens: string[] }) => {
      if (tokens.includes('owner-token')) throw new Error('Push unavailable');
    });
    await expect(createSupportTeamNotifier({ deviceTokenStore, adminUserIds: ['owner', 'viewer', 'no-device'], pushSender: { send } })()).resolves.toBeUndefined();
    expect(send).toHaveBeenCalledTimes(2);
    expect(send).toHaveBeenCalledWith(expect.objectContaining({ tokens: ['viewer-token'] }));
  });
});

describe('publishing paused team alert', () => {
  it('pushes administrators once per reason per hour, with the code only and no provider name', async () => {
    const deviceTokenStore = createInMemoryDeviceTokenStore();
    await deviceTokenStore.register({ userId: 'owner', token: 'owner-token', platform: 'ANDROID', language: 'en' });
    await deviceTokenStore.register({ userId: 'member', token: 'member-token', platform: 'ANDROID' });
    const send = vi.fn(async () => undefined);
    let current = new Date('2026-11-23T10:00:00.000Z');
    const notify = createPublishingPausedTeamNotifier({
      deviceTokenStore, adminUserIds: ['owner', 'owner'], pushSender: { send }, now: () => current
    });

    await notify({ reason: 'NO_CREDITS' });
    await notify({ reason: 'NO_CREDITS' });
    await notify({ reason: 'UNAUTHORIZED' });
    expect(send).toHaveBeenCalledTimes(2);
    expect(send).toHaveBeenCalledWith({
      tokens: ['owner-token'], title: 'PostDee publishing is paused',
      body: 'Waiting posts are kept and tried again. Check the publishing service.',
      data: { userId: 'owner', type: 'team_publishing_paused', reason: 'NO_CREDITS' }
    });
    expect(JSON.stringify(send.mock.calls)).not.toMatch(/member-token|PostProxy|PostPeer/);

    current = new Date(current.getTime() + publishingPausedAlertIntervalMs);
    await notify({ reason: 'NO_CREDITS' });
    expect(send).toHaveBeenCalledTimes(3);
  });
});
