import { describe, expect, it, vi } from 'vitest';

import { createInMemoryDeviceTokenStore } from '../devices/deviceTokenStore.js';
import { APP_LANGUAGES, type AppLanguage } from '../shared/appLanguage.js';
import type { PushMessage } from './pushSender.js';
import {
  createSocialConnectionDisconnectedNotifier,
  socialConnectionDisconnectedMessage,
  socialConnectionDisconnectedPushType
} from './socialConnectionDisconnectedNotifier.js';

const thaiLetters = /[฀-๿]/;

describe('social connection disconnected push', () => {
  it.each([
    ['th', 'Instagram หลุดการเชื่อมต่อ',
      'บัญชี Instagram "Shop A" หลุดการเชื่อมต่อ กดเพื่อเชื่อมต่อใหม่ให้โพสต์ที่ตั้งเวลาไว้ส่งออกตามเวลา'],
    ['en', 'Instagram disconnected',
      'Your Instagram account "Shop A" lost its connection. Tap to reconnect it so your scheduled posts go out on time.'],
    ['vi', 'Instagram đã mất kết nối',
      'Tài khoản Instagram "Shop A" đã mất kết nối. Nhấn để kết nối lại, để các bài đăng đã lên lịch được đăng đúng giờ.'],
    ['tl', 'Nadiskonekta ang Instagram',
      'Nawalan ng koneksyon ang Instagram account mo "Shop A". I-tap para ikonekta itong muli, para mai-post sa oras ang mga naka-iskedyul mong post.'],
    ['ja', 'Instagramの連携が切れました',
      'Instagramアカウント「Shop A」の連携が切れました。予約した投稿を時間どおりに送るには、タップして再連携してください。'],
    ['es', 'Instagram se desconectó',
      'Tu cuenta de Instagram "Shop A" perdió la conexión. Toca para volver a conectarla y que tus publicaciones programadas salgan a tiempo.'],
    ['pt', 'Instagram desconectado',
      'Sua conta do Instagram "Shop A" perdeu a conexão. Toque para reconectá-la e seus posts agendados saírem no horário.']
  ] as const)('words the %s notice for an account in set 1', (language, title, body) => {
    expect(socialConnectionDisconnectedMessage(language, {
      platform: 'INSTAGRAM_REELS', displayName: '  Shop A ', setNumber: 1
    })).toEqual({ title, body });
  });

  it.each([
    ['th', ' ในบัญชี 2', ' ใน "ร้านหลัก"'],
    ['en', ' in Account 2', ' in "ร้านหลัก"'],
    ['vi', ' trong Tài khoản 2', ' trong "ร้านหลัก"'],
    ['tl', ' sa Account 2', ' sa "ร้านหลัก"'],
    ['ja', '（アカウント2）', '（「ร้านหลัก」）'],
    ['es', ' en Cuenta 2', ' en "ร้านหลัก"'],
    ['pt', ' na Conta 2', ' em "ร้านหลัก"']
  ] as const)('names the account set in %s for set 2 or a named set', (language, numbered, named) => {
    const nameless = socialConnectionDisconnectedMessage(language, { platform: 'TIKTOK', setNumber: 2 });
    expect(nameless.body).toContain(numbered);
    const withName = socialConnectionDisconnectedMessage(language, {
      platform: 'TIKTOK', setNumber: 1, setName: ' ร้านหลัก '
    });
    expect(withName.body).toContain(named);
    // Set 1 without a name is not mentioned.
    const plain = socialConnectionDisconnectedMessage(language, { platform: 'TIKTOK', setNumber: 1, setName: '  ' });
    expect(plain.body).not.toContain(numbered.trim().replace(/[（）]/g, ''));
    expect(plain.body).not.toContain('"');
  });

  it('places the account name before the set in every language', () => {
    expect(socialConnectionDisconnectedMessage('en', {
      platform: 'YOUTUBE_SHORTS', displayName: 'Mina', setNumber: 3, setName: 'Second shop'
    }).body).toBe(
      'Your YouTube account "Mina" in "Second shop" lost its connection. Tap to reconnect it so your scheduled posts go out on time.'
    );
    expect(socialConnectionDisconnectedMessage('ja', {
      platform: 'THREADS', displayName: 'Mina', setNumber: 3
    }).body).toBe('Threadsアカウント「Mina」（アカウント3）の連携が切れました。予約した投稿を時間どおりに送るには、タップして再連携してください。');
    expect(socialConnectionDisconnectedMessage('th', {
      platform: 'FACEBOOK_REELS', displayName: 'เพจร้าน', setNumber: 2
    }).body).toBe('บัญชี Facebook "เพจร้าน" ในบัญชี 2 หลุดการเชื่อมต่อ กดเพื่อเชื่อมต่อใหม่ให้โพสต์ที่ตั้งเวลาไว้ส่งออกตามเวลา');
  });

  it('cuts long account and set names to 40 characters', () => {
    const long = 'A'.repeat(60);
    const message = socialConnectionDisconnectedMessage('en', {
      platform: 'TIKTOK', displayName: long, setNumber: 2, setName: `${'B'.repeat(45)} `
    });
    expect(message.body).toContain(` "${'A'.repeat(39)}…" in "${'B'.repeat(39)}…" `);
    expect(message.body).not.toContain('A'.repeat(40));
    const exact = socialConnectionDisconnectedMessage('en', { platform: 'TIKTOK', displayName: 'C'.repeat(40), setNumber: 1 });
    expect(exact.body).toContain(`"${'C'.repeat(40)}"`);
  });

  it('never names a provider and keeps Thai out of the other languages', () => {
    for (const language of APP_LANGUAGES) {
      for (const platform of ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS', 'THREADS'] as const) {
        const message = socialConnectionDisconnectedMessage(language, { platform, displayName: 'Shop', setNumber: 2 });
        const text = `${message.title} ${message.body}`;
        expect(text).not.toMatch(/postproxy|postpeer/i);
        if (language !== 'th') expect(text).not.toMatch(thaiLetters);
        else expect(text).toMatch(thaiLetters);
      }
    }
  });

  it('falls back to Thai for an unknown language', () => {
    expect(socialConnectionDisconnectedMessage('xx' as AppLanguage, { platform: 'TIKTOK', setNumber: 1 }))
      .toEqual(socialConnectionDisconnectedMessage('th', { platform: 'TIKTOK', setNumber: 1 }));
  });

  it('sends each device its language with the platform and set, and no post id', async () => {
    const deviceTokenStore = createInMemoryDeviceTokenStore();
    await deviceTokenStore.register({ userId: 'member', token: 'token-th', language: 'th' });
    await deviceTokenStore.register({ userId: 'member', token: 'token-ja', language: 'ja' });
    await deviceTokenStore.register({ userId: 'other', token: 'token-other', language: 'en' });
    const send = vi.fn(async (_message: PushMessage) => ({ invalidTokens: [] }));

    await createSocialConnectionDisconnectedNotifier({ deviceTokenStore, pushSender: { send } })({
      userId: 'member', platform: 'INSTAGRAM_REELS', displayName: 'Shop', setNumber: 2, setName: 'Main'
    });

    expect(send).toHaveBeenCalledTimes(2);
    const data = { userId: 'member', type: socialConnectionDisconnectedPushType, platform: 'INSTAGRAM_REELS', setNumber: '2' };
    expect(socialConnectionDisconnectedPushType).toBe('social_connection_disconnected');
    expect(send).toHaveBeenCalledWith({
      tokens: ['token-th'], ...socialConnectionDisconnectedMessage('th', {
        platform: 'INSTAGRAM_REELS', displayName: 'Shop', setNumber: 2, setName: 'Main'
      }), data
    });
    expect(send).toHaveBeenCalledWith({
      tokens: ['token-ja'], title: 'Instagramの連携が切れました',
      body: 'Instagramアカウント「Shop」（「Main」）の連携が切れました。予約した投稿を時間どおりに送るには、タップして再連携してください。',
      data
    });
    for (const [message] of send.mock.calls) {
      expect(message.data).not.toHaveProperty('postId');
      expect(message.tokens).not.toContain('token-other');
    }
  });
});
