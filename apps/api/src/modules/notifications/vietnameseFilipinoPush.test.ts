import { describe, expect, it, vi } from 'vitest';

import { createInMemoryDeviceTokenStore } from '../devices/deviceTokenStore.js';
import { normalizeAppLanguage } from '../shared/appLanguage.js';
import { createPublishNotifier } from './publishNotifier.js';
import { socialConnectionDisconnectedMessage } from './socialConnectionDisconnectedNotifier.js';
import { socialConnectionMovedMessage } from './socialConnectionMovedNotifier.js';
import { createSupportReplyNotifier } from './supportReplyNotifier.js';

describe('Vietnamese and Filipino push delivery', () => {
  it('groups four device languages and preserves the legacy Thai default', async () => {
    const store = createInMemoryDeviceTokenStore();
    for (const code of ['th', 'en', 'vi', 'fil-PH', undefined]) {
      await store.register({ userId: 'owner', token: code ?? 'legacy', language: normalizeAppLanguage(code) });
    }
    await store.register({ userId: 'other', token: 'private', language: 'en' });
    const send = vi.fn(async () => undefined);
    await createPublishNotifier({ deviceTokenStore: store, pushSender: { send } })
      .notifyPublishResult({ userId: 'owner', postId: 'post', outcome: 'PUBLISHED' });
    expect(send).toHaveBeenCalledTimes(4);
    expect(send).toHaveBeenCalledWith(expect.objectContaining({ tokens: ['th', 'legacy'], title: 'ส่งคลิปสำเร็จ' }));
    expect(send).toHaveBeenCalledWith(expect.objectContaining({ tokens: ['vi'], title: 'Đã gửi video',
      body: 'Video của bạn đã được gửi đến các kênh đã chọn. Nhấn để xem kết quả.' }));
    expect(send).toHaveBeenCalledWith(expect.objectContaining({ tokens: ['fil-PH'], title: 'Naipadala ang video',
      body: 'Naipadala na ang video mo sa mga napiling channel. I-tap para makita ang resulta.' }));
  });

  it.each([
    ['vi', 'Đã gửi video đến một số kênh', 'Không thể gửi video đến TikTok và YouTube Shorts. Nhấn để xem chi tiết.'],
    ['fil', 'Naipadala ang video sa ilang channel', 'Hindi naipadala ang video mo sa TikTok at YouTube Shorts. I-tap para sa detalye.']
  ])('names the failed channels of a partial post in %s', async (code, title, body) => {
    const store = createInMemoryDeviceTokenStore();
    await store.register({ userId: 'owner', token: 'device', language: normalizeAppLanguage(code) });
    const send = vi.fn(async () => undefined);
    await createPublishNotifier({ deviceTokenStore: store, pushSender: { send } }).notifyPublishResult({
      userId: 'owner', postId: 'post', outcome: 'PARTIAL_PUBLISHED', failedPlatforms: ['YOUTUBE_SHORTS', 'TIKTOK']
    });
    expect(send).toHaveBeenCalledWith({ tokens: ['device'], title, body,
      data: { userId: 'owner', postId: 'post', type: 'publish_result', outcome: 'PARTIAL_PUBLISHED' } });
  });

  it.each([
    ['vi', 'Đội ngũ PostDee đã trả lời', 'Nhấn để đọc câu trả lời trong cuộc trò chuyện hỗ trợ.'],
    ['tl', 'Sumagot ang PostDee team', 'I-tap para basahin ang sagot sa support chat mo.']
  ])('keeps the support-reply lock screen private in %s', async (code, title, body) => {
    const store = createInMemoryDeviceTokenStore();
    await store.register({ userId: 'owner', token: 'device', language: normalizeAppLanguage(code) });
    const send = vi.fn(async () => undefined);
    await createSupportReplyNotifier({ deviceTokenStore: store, pushSender: { send } })('owner');
    expect(send).toHaveBeenCalledWith({ tokens: ['device'], title, body,
      data: { userId: 'owner', type: 'support_reply' } });
  });

  it.each(['vi', 'tl'] as const)('words the %s disconnected-account notice with the account and set names', code => {
    const message = socialConnectionDisconnectedMessage(code, {
      platform: 'INSTAGRAM_REELS', displayName: 'ร้าน A & B', setNumber: 2
    });
    expect(message.title).toContain('Instagram');
    expect(message.body).toContain('"ร้าน A & B"');
    expect(message.body).toContain(code === 'vi' ? 'Tài khoản 2' : 'Account 2');
    expect(message.body).not.toContain('หลุดการเชื่อมต่อ');
    expect(message.body).not.toContain('lost its connection');
  });

  it.each(['vi', 'tl'] as const)('preserves account names in the %s moved-account notice', code => {
    const message = socialConnectionMovedMessage(code, 'TIKTOK', 'ร้าน A & B');
    expect(message.title).toContain('TikTok');
    expect(message.body).toContain('"ร้าน A & B"');
    expect(message.body).not.toContain('ถูกเชื่อมกับบัญชี');
    expect(message.body).not.toContain('was connected');
  });
});
