import { describe, expect, it, vi } from 'vitest';

import { createInMemoryDeviceTokenStore } from '../devices/deviceTokenStore.js';
import { APP_LANGUAGES } from '../shared/appLanguage.js';
import { createPublishNotifier, publishResultMessage } from './publishNotifier.js';

// A destination whose result could not be confirmed may hold the post, so its
// push never says the post failed; it asks the member to check that app
// before posting again (launch audit 2026-12-08, B2/B3).

const failureWords: RegExp[] = [
  /fail/i, /could not be sent/i, // en
  /ไม่สำเร็จ/, // th
  /thất bại/i, /không thể gửi/i, // vi
  /nabigo/i, /hindi naipadala/i, // tl
  /失敗/, /送信できません/, // ja
  /falló/i, /no se pudo enviar/i, // es
  /falhou/i, /possível enviar/i // pt
];

describe('push for a post whose result could not be confirmed', () => {
  it('names the destinations and asks to check them, in Thai and English', () => {
    expect(publishResultMessage('FAILED', 'th', ['TIKTOK'], ['TIKTOK'])).toEqual({
      title: 'ยังยืนยันผลโพสต์ไม่ได้',
      body: 'ยังยืนยันไม่ได้ว่าโพสต์ขึ้นใน TikTok หรือไม่ กรุณาเช็กในแอป TikTok ก่อนโพสต์ใหม่'
    });
    expect(publishResultMessage('FAILED', 'en', ['TIKTOK', 'YOUTUBE_SHORTS'], ['TIKTOK', 'YOUTUBE_SHORTS'])).toEqual({
      title: 'Post not confirmed',
      body: 'We could not confirm whether the post reached TikTok and YouTube Shorts. ' +
        'Check TikTok and YouTube Shorts before posting again.'
    });
  });

  it.each(APP_LANGUAGES)('never says the post failed in %s', (language) => {
    const messages = [
      publishResultMessage('FAILED', language, ['TIKTOK'], ['TIKTOK']),
      publishResultMessage('FAILED', language, ['TIKTOK', 'INSTAGRAM_REELS'], ['TIKTOK', 'INSTAGRAM_REELS']),
      publishResultMessage('FAILED', language, ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'],
        ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS'])
    ];
    const failed = publishResultMessage('FAILED', language);

    for (const message of messages) {
      expect(message.title).not.toBe(failed.title);
      for (const word of failureWords) {
        expect(`${message.title} ${message.body}`).not.toMatch(word);
      }
      expect(`${message.title} ${message.body}`).not.toMatch(/postpeer|postproxy/i);
    }
  });

  it('keeps the partly-published title and uses the generic body for many or unknown destinations', () => {
    const partial = publishResultMessage('PARTIAL_PUBLISHED', 'en');
    const many = publishResultMessage('PARTIAL_PUBLISHED', 'en', undefined,
      ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS']);

    expect(many).toEqual({
      title: partial.title,
      body: 'We could not confirm whether the post reached some channels. Check those apps before posting again.'
    });
    expect(publishResultMessage('FAILED', 'th', undefined, ['SOMETHING_NEW']).body)
      .toBe('ยังยืนยันไม่ได้ว่าโพสต์ขึ้นในบางช่องทางหรือไม่ กรุณาเช็กในแอปของช่องทางนั้นก่อนโพสต์ใหม่');
  });

  it('keeps the existing copy when nothing is unconfirmed or the post published', () => {
    expect(publishResultMessage('FAILED', 'en', ['TIKTOK'], [])).toEqual(publishResultMessage('FAILED', 'en', ['TIKTOK']));
    expect(publishResultMessage('PUBLISHED', 'en', undefined, ['TIKTOK'])).toEqual(publishResultMessage('PUBLISHED', 'en'));
  });

  it('sends the unconfirmed copy through the notifier', async () => {
    const deviceTokenStore = createInMemoryDeviceTokenStore();
    await deviceTokenStore.register({ userId: 'u1', token: 't1' });
    const send = vi.fn(async () => undefined);

    await createPublishNotifier({ deviceTokenStore, pushSender: { send } }).notifyPublishResult({
      userId: 'u1', postId: 'p1', outcome: 'FAILED', failedPlatforms: ['TIKTOK'], unconfirmedPlatforms: ['TIKTOK']
    });

    expect(send).toHaveBeenCalledWith({
      tokens: ['t1'],
      title: 'ยังยืนยันผลโพสต์ไม่ได้',
      body: 'ยังยืนยันไม่ได้ว่าโพสต์ขึ้นใน TikTok หรือไม่ กรุณาเช็กในแอป TikTok ก่อนโพสต์ใหม่',
      data: { postId: 'p1', userId: 'u1', type: 'publish_result', outcome: 'FAILED' }
    });
  });
});
