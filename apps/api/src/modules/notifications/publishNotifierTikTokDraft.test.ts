import { describe, expect, it, vi } from 'vitest';

import { createInMemoryDeviceTokenStore } from '../devices/deviceTokenStore.js';
import { APP_LANGUAGES } from '../shared/appLanguage.js';
import { createPublishNotifier, publishResultMessage, readDraftPlatforms } from './publishNotifier.js';

// A TikTok inbox draft is not posted yet: the push says it is in TikTok as a
// draft and to open TikTok to post it (launch audit 2026-12-08, B20).

describe('push for a post sent to TikTok as a draft', () => {
  it('tells the member to finish the draft in TikTok and keeps the delivered title', () => {
    expect(publishResultMessage('PUBLISHED', 'th', undefined, undefined, ['TIKTOK'])).toEqual({
      title: 'ส่งคลิปสำเร็จ',
      body: 'คลิปอยู่ใน TikTok เป็นร่างแล้ว เปิดแอป TikTok เพื่อกดโพสต์'
    });
    expect(publishResultMessage('PUBLISHED', 'en', undefined, undefined, ['TIKTOK'])).toEqual({
      title: 'Video delivered',
      body: 'Your video is in TikTok as a draft. Open TikTok to post it.'
    });
  });

  it('puts the draft sentence before the usual partly-published text', () => {
    expect(publishResultMessage('PARTIAL_PUBLISHED', 'en', ['INSTAGRAM_REELS'], undefined, ['TIKTOK'])).toEqual({
      title: 'Video partially delivered',
      body: 'Your video is in TikTok as a draft. Open TikTok to post it. ' +
        'Your video could not be sent to Instagram Reels. Tap for details.'
    });
    expect(publishResultMessage('PARTIAL_PUBLISHED', 'th', undefined, undefined, ['TIKTOK'])).toEqual({
      title: 'ส่งคลิปสำเร็จบางช่องทาง',
      body: 'คลิปอยู่ใน TikTok เป็นร่างแล้ว เปิดแอป TikTok เพื่อกดโพสต์ บางช่องทางส่งคลิปไม่สำเร็จ แตะเพื่อดูรายละเอียด'
    });
    expect(publishResultMessage('PARTIAL_PUBLISHED', 'ja', ['YOUTUBE_SHORTS'], ['YOUTUBE_SHORTS'], ['TIKTOK']).body)
      .toBe('動画はTikTokの下書きに入っています。TikTokを開いて投稿してください。' +
        'YouTube Shortsに投稿されたか確認できませんでした。もう一度投稿する前にYouTube Shortsを確認してください。');
  });

  it('changes nothing without a TikTok draft, for a failed post, or for a Facebook Page draft', () => {
    for (const language of APP_LANGUAGES) {
      expect(publishResultMessage('PUBLISHED', language, undefined, undefined, []))
        .toEqual(publishResultMessage('PUBLISHED', language));
      expect(publishResultMessage('PUBLISHED', language, undefined, undefined, ['FACEBOOK_REELS']))
        .toEqual(publishResultMessage('PUBLISHED', language));
      expect(publishResultMessage('FAILED', language, ['YOUTUBE_SHORTS'], undefined, ['TIKTOK']))
        .toEqual(publishResultMessage('FAILED', language, ['YOUTUBE_SHORTS']));
    }
  });

  it.each(APP_LANGUAGES)('words the draft in %s without naming a provider', (language) => {
    const published = publishResultMessage('PUBLISHED', language, undefined, undefined, ['TIKTOK']);
    const partial = publishResultMessage('PARTIAL_PUBLISHED', language, ['YOUTUBE_SHORTS'], undefined, ['TIKTOK']);

    expect(published.title).toBe(publishResultMessage('PUBLISHED', language).title);
    expect(published.body).not.toBe(publishResultMessage('PUBLISHED', language).body);
    expect(published.body).toContain('TikTok');
    expect(partial.body.startsWith(published.body)).toBe(true);
    expect(partial.body.endsWith(publishResultMessage('PARTIAL_PUBLISHED', language, ['YOUTUBE_SHORTS']).body)).toBe(true);
    expect(`${published.body} ${partial.body}`).not.toMatch(/postpeer|postproxy/i);
    if (language !== 'en') expect(published.body).not.toBe(publishResultMessage('PUBLISHED', 'en', undefined, undefined, ['TIKTOK']).body);
  });

  it('reads draft destinations only from delivered results', () => {
    expect(readDraftPlatforms([
      { platform: 'TIKTOK', status: 'PUBLISHED', deliveryOutcome: 'DRAFT' },
      { platform: 'TIKTOK', status: 'PUBLISHED', deliveryOutcome: 'DRAFT' },
      { platform: 'FACEBOOK_REELS', status: 'PUBLISHED', deliveryOutcome: 'DRAFT' },
      { platform: 'YOUTUBE_SHORTS', status: 'PUBLISHED', deliveryOutcome: 'LIVE' },
      { platform: 'INSTAGRAM_REELS', status: 'FAILED' },
      { platform: 'THREADS', status: 'PUBLISHED', deliveryOutcome: null }
    ])).toEqual(['TIKTOK', 'FACEBOOK_REELS']);
  });

  it('sends the draft wording through the notifier with the same data', async () => {
    const deviceTokenStore = createInMemoryDeviceTokenStore();
    await deviceTokenStore.register({ userId: 'seller', token: 'seller-token', platform: 'ANDROID', language: 'en' });
    const send = vi.fn(async () => undefined);

    await createPublishNotifier({ deviceTokenStore, pushSender: { send } }).notifyPublishResult({
      userId: 'seller', postId: 'post-1', outcome: 'PUBLISHED', draftPlatforms: ['TIKTOK']
    });

    expect(send).toHaveBeenCalledExactlyOnceWith({
      tokens: ['seller-token'],
      title: 'Video delivered',
      body: 'Your video is in TikTok as a draft. Open TikTok to post it.',
      data: { postId: 'post-1', userId: 'seller', type: 'publish_result', outcome: 'PUBLISHED' }
    });
  });
});
