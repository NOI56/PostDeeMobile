import { describe, expect, it, vi } from 'vitest';

import { createInMemoryDeviceTokenStore } from '../devices/deviceTokenStore.js';
import { APP_LANGUAGES } from '../shared/appLanguage.js';
import {
  createPublisherRefusingTeamNotifier,
  publisherRefusingMessage,
  type PublisherRefusingReason
} from './supportTeamNotifier.js';

const reasons: PublisherRefusingReason[] = ['NO_CREDITS', 'UNAUTHORIZED', 'UNAVAILABLE', 'RATE_LIMITED'];
const thaiLetters = /[฀-๿]/;
const japaneseLetters = /[぀-ヿ一-鿿]/;

describe('publisher refusing team alert', () => {
  it('pushes each administrator once, in their language, with the reason and no member or provider name', async () => {
    const deviceTokenStore = createInMemoryDeviceTokenStore();
    await deviceTokenStore.register({ userId: 'owner', token: 'owner-token', platform: 'ANDROID', language: 'en' });
    await deviceTokenStore.register({ userId: 'viewer', token: 'viewer-token', platform: 'ANDROID', language: 'th' });
    await deviceTokenStore.register({ userId: 'member', token: 'member-token', platform: 'ANDROID' });
    const send = vi.fn(async () => undefined);
    const notify = createPublisherRefusingTeamNotifier({
      deviceTokenStore, adminUserIds: ['owner', 'viewer', 'owner'], scope: 'FREE_PLAN', pushSender: { send }
    });

    await notify({ reason: 'NO_CREDITS', refusingForMinutes: 0 });

    expect(send).toHaveBeenCalledTimes(2);
    expect(send).toHaveBeenCalledWith({
      tokens: ['owner-token'], title: 'Free plan posts cannot be sent',
      body: 'The posting service is out of credits. Waiting posts are tried again and fail 24 hours after their time.',
      data: { userId: 'owner', type: 'team_publishing_paused', reason: 'NO_CREDITS', publisher: 'FREE_PLAN' }
    });
    expect(send).toHaveBeenCalledWith(expect.objectContaining({
      tokens: ['viewer-token'], title: 'แพ็กเกจฟรีส่งโพสต์ไม่ได้',
      body: 'เครดิตของระบบส่งโพสต์หมด โพสต์ที่รออยู่จะลองส่งใหม่ และจะล้มเมื่อเลยเวลาโพสต์ 24 ชั่วโมง'
    }));
    expect(JSON.stringify(send.mock.calls)).not.toMatch(/member-token|PostProxy|PostPeer/);
  });

  it('says how long a service has been down and names every member\'s posts after a rollback', () => {
    expect(publisherRefusingMessage('en', { reason: 'UNAVAILABLE', refusingForMinutes: 31.7, scope: 'ALL' })).toEqual({
      title: 'PostDee posts cannot be sent',
      body: 'The posting service has been down for 31 minutes. Waiting posts are tried again and fail 24 hours after their time.'
    });
    expect(publisherRefusingMessage('ja', { reason: 'RATE_LIMITED', refusingForMinutes: 45, scope: 'FREE_PLAN' }).body)
      .toBe('投稿サービスが45分間リクエストを制限しています。待機中の投稿は再試行され、予定時刻の24時間後に失敗になります。');
  });

  it('has its own words in every push language, never a provider name', () => {
    for (const language of APP_LANGUAGES) {
      const bodies = new Set<string>();
      for (const reason of reasons) {
        for (const scope of ['FREE_PLAN', 'ALL'] as const) {
          const message = publisherRefusingMessage(language, { reason, refusingForMinutes: 30, scope });
          expect(message.title.length).toBeGreaterThan(0);
          expect(`${message.title} ${message.body}`).not.toMatch(/PostProxy|PostPeer/);
          if (language !== 'th') expect(`${message.title}${message.body}`).not.toMatch(thaiLetters);
          if (language === 'ja') expect(message.body).toMatch(japaneseLetters);
          if (reason === 'UNAVAILABLE' || reason === 'RATE_LIMITED') expect(message.body).toContain('30');
          bodies.add(message.body);
        }
      }
      expect(bodies.size).toBe(reasons.length);
      if (language !== 'en') {
        expect(publisherRefusingMessage(language, { reason: 'NO_CREDITS', refusingForMinutes: 0, scope: 'FREE_PLAN' }))
          .not.toEqual(publisherRefusingMessage('en', { reason: 'NO_CREDITS', refusingForMinutes: 0, scope: 'FREE_PLAN' }));
      }
    }
  });
});
