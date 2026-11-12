import { describe, expect, it, vi } from 'vitest';

import type { DeviceTokenStore } from '../devices/deviceTokenStore.js';
import { createSocialConnectionMovedNotifier, socialConnectionMovedMessage } from './socialConnectionMovedNotifier.js';

describe('social connection moved push', () => {
  it('sends each device the message in its language and names no other member', async () => {
    const deviceTokenStore = {
      listForUser: vi.fn(async () => [
        { userId: 'holder', token: 'token-th', platform: 'ANDROID', language: 'th' },
        { userId: 'holder', token: 'token-en', platform: 'ANDROID', language: 'en' }
      ]),
      unregister: vi.fn(async () => undefined)
    } as unknown as DeviceTokenStore;
    const send = vi.fn(async () => ({ invalidTokens: [] }));

    await createSocialConnectionMovedNotifier({ deviceTokenStore, pushSender: { send } as never })({
      userId: 'holder', platform: 'TIKTOK', displayName: 'Welcome'
    });

    expect(send).toHaveBeenCalledWith(expect.objectContaining({
      tokens: ['token-th'],
      title: 'ย้ายบัญชี TikTok ไปแล้ว',
      data: { userId: 'holder', type: 'social_connection_moved', platform: 'TIKTOK' }
    }));
    expect(send).toHaveBeenCalledWith(expect.objectContaining({
      tokens: ['token-en'],
      title: 'TikTok account moved',
      body: 'Your TikTok account "Welcome" was connected to another PostDee account. Your scheduled TikTok posts were cancelled. If this wasn\'t you, reconnect it on the Connect channels page.'
    }));
  });

  it('drops the quoted name when the account has none', () => {
    expect(socialConnectionMovedMessage('th', 'YOUTUBE_SHORTS').body)
      .toBe('บัญชี YouTube ถูกเชื่อมกับบัญชี PostDee อื่นแล้ว โพสต์ YouTube ที่ตั้งเวลาไว้ถูกยกเลิก หากไม่ได้ทำเอง ให้เชื่อมต่อใหม่ในหน้าเชื่อมต่อช่องทาง');
    expect(socialConnectionMovedMessage('en', 'FACEBOOK_REELS', '  ').body).not.toContain('"');
  });
});
