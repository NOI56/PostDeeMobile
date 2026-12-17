import { describe, expect, it, vi } from 'vitest';

import { createInMemoryDeviceTokenStore } from '../devices/deviceTokenStore.js';
import { APP_LANGUAGES } from '../shared/appLanguage.js';
import {
  createFirstCommentNotifier,
  firstCommentMessage,
  firstCommentNotPostedPushType,
  firstCommentUnconfirmedPushType
} from './firstCommentNotifier.js';
import type { PushMessage } from './pushSender.js';

describe('first comment pushes', () => {
  it.each([
    ['th', 'คอมเมนต์แรกไม่ขึ้นบน TikTok',
      'คอมเมนต์แรกของโพสต์นี้ไม่ขึ้นบน TikTok แตะเพื่อเปิดโพสต์แล้วคัดลอกไปวางเอง'],
    ['en', 'First comment not posted on TikTok',
      'Your first comment didn\'t go up on TikTok. Tap to open the post and copy it to paste it yourself.'],
    ['vi', 'Bình luận đầu tiên chưa được đăng trên TikTok',
      'Bình luận đầu tiên của bạn chưa được đăng trên TikTok. Nhấn để mở bài đăng và sao chép để tự dán.'],
    ['tl', 'Hindi na-post ang unang komento sa TikTok',
      'Hindi na-post ang unang komento mo sa TikTok. I-tap para buksan ang post at kopyahin ito para i-paste mo.'],
    ['ja', 'TikTokで最初のコメントが投稿されませんでした',
      'TikTokで最初のコメントが投稿されませんでした。タップして投稿を開き、コピーしてご自身で貼り付けてください。'],
    ['es', 'El primer comentario no se publicó en TikTok',
      'Tu primer comentario no se publicó en TikTok. Toca para abrir la publicación y copiarlo para pegarlo tú.'],
    ['pt', 'O primeiro comentário não foi publicado no TikTok',
      'Seu primeiro comentário não foi publicado no TikTok. Toque para abrir a publicação e copiá-lo para colar você mesmo.']
  ] as const)('words the %s not-posted push', (language, title, body) => {
    expect(firstCommentMessage(language, 'NOT_POSTED', 'TIKTOK')).toEqual({ title, body });
  });

  it.each([
    ['th', 'เช็กคอมเมนต์แรกบน Instagram',
      'ไม่พบคอมเมนต์แรกใต้โพสต์บน Instagram แตะเพื่อเปิดโพสต์ ถ้าไม่มีคัดลอกไปวางเองได้'],
    ['en', 'Check your first comment on Instagram',
      'We couldn\'t find your first comment under the post on Instagram. Tap to open the post; if it\'s missing, copy it and paste it yourself.'],
    ['vi', 'Kiểm tra bình luận đầu tiên trên Instagram',
      'Không tìm thấy bình luận đầu tiên của bạn dưới bài đăng trên Instagram. Nhấn để mở bài đăng; nếu không có, hãy sao chép và tự dán.'],
    ['tl', 'Tingnan ang unang komento sa Instagram',
      'Hindi namin makita ang unang komento mo sa ilalim ng post sa Instagram. I-tap para buksan ang post; kung wala, kopyahin ito at i-paste mo.'],
    ['ja', 'Instagramの最初のコメントを確認してください',
      'Instagramの投稿の下に最初のコメントが見つかりませんでした。タップして投稿を開き、ない場合はコピーしてご自身で貼り付けてください。'],
    ['es', 'Revisa tu primer comentario en Instagram',
      'No encontramos tu primer comentario debajo de la publicación en Instagram. Toca para abrir la publicación; si falta, cópialo y pégalo tú.'],
    ['pt', 'Confira seu primeiro comentário no Instagram',
      'Não encontramos seu primeiro comentário embaixo da publicação no Instagram. Toque para abrir a publicação; se estiver faltando, copie e cole você mesmo.']
  ] as const)('words the %s unconfirmed push', (language, title, body) => {
    expect(firstCommentMessage(language, 'UNCONFIRMED', 'INSTAGRAM_REELS')).toEqual({ title, body });
  });

  it('names each platform by its brand and never a publishing service', () => {
    const labels = {
      TIKTOK: 'TikTok', YOUTUBE_SHORTS: 'YouTube', INSTAGRAM_REELS: 'Instagram', FACEBOOK_REELS: 'Facebook', THREADS: 'Threads'
    } as const;
    for (const language of APP_LANGUAGES) {
      for (const [platform, label] of Object.entries(labels) as Array<[keyof typeof labels, string]>) {
        for (const kind of ['NOT_POSTED', 'UNCONFIRMED'] as const) {
          const message = firstCommentMessage(language, kind, platform);
          expect(message.title).toContain(label);
          expect(message.body).toContain(label);
          expect(`${message.title} ${message.body}`).not.toMatch(/postproxy|postpeer|postdee/i);
        }
      }
    }
  });

  it('sends one push per language group with the post and platform', async () => {
    const deviceTokenStore = createInMemoryDeviceTokenStore();
    await deviceTokenStore.register({ userId: 'seller', token: 'th-device', language: 'th' });
    await deviceTokenStore.register({ userId: 'seller', token: 'en-device', language: 'en' });
    await deviceTokenStore.register({ userId: 'other', token: 'other-device', language: 'th' });
    const send = vi.fn(async (_message: PushMessage) => undefined);
    const notify = createFirstCommentNotifier({ deviceTokenStore, pushSender: { send } });

    await notify({ userId: 'seller', postId: 'post-1', platform: 'YOUTUBE_SHORTS', kind: 'NOT_POSTED' });
    await notify({ userId: 'seller', postId: 'post-2', platform: 'THREADS', kind: 'UNCONFIRMED' });

    expect(send).toHaveBeenCalledTimes(4);
    const messages = send.mock.calls.map(([message]) => message);
    expect(messages).toContainEqual({
      tokens: ['th-device'], ...firstCommentMessage('th', 'NOT_POSTED', 'YOUTUBE_SHORTS'),
      data: { userId: 'seller', type: firstCommentNotPostedPushType, postId: 'post-1', platform: 'YOUTUBE_SHORTS' }
    });
    expect(messages).toContainEqual({
      tokens: ['en-device'], ...firstCommentMessage('en', 'UNCONFIRMED', 'THREADS'),
      data: { userId: 'seller', type: firstCommentUnconfirmedPushType, postId: 'post-2', platform: 'THREADS' }
    });
    expect(messages.flatMap((message) => message.tokens)).not.toContain('other-device');
    expect(firstCommentNotPostedPushType).toBe('first_comment_not_posted');
    expect(firstCommentUnconfirmedPushType).toBe('first_comment_unconfirmed');
  });
});
