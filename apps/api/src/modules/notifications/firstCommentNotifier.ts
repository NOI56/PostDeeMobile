import type { DeviceTokenStore } from '../devices/deviceTokenStore.js';
import type { AutomaticPlatform } from '../reminders/reminderChannels.js';
import type { AppLanguage } from '../shared/appLanguage.js';
import { sendLocalizedPush } from './localizedPush.js';
import { type PushSender, createMockPushSender } from './pushSender.js';

export const firstCommentNotPostedPushType = 'first_comment_not_posted';
export const firstCommentUnconfirmedPushType = 'first_comment_unconfirmed';

// NOT_POSTED: PostProxy reports the comment failed. UNCONFIRMED: it was
// still not found (or still in progress) when the checks ended.
export type FirstCommentNoticeKind = 'NOT_POSTED' | 'UNCONFIRMED';

export type NotifyFirstComment = (input: {
  userId: string; postId: string; platform: AutomaticPlatform; kind: FirstCommentNoticeKind;
}) => Promise<void>;

const platformLabels: Record<AutomaticPlatform, string> = {
  TIKTOK: 'TikTok',
  YOUTUBE_SHORTS: 'YouTube',
  INSTAGRAM_REELS: 'Instagram',
  FACEBOOK_REELS: 'Facebook',
  THREADS: 'Threads'
};

type Message = { title: string; body: string };

const notPostedMessages: Record<AppLanguage, (label: string) => Message> = {
  th: (label) => ({
    title: `คอมเมนต์แรกไม่ขึ้นบน ${label}`,
    body: `คอมเมนต์แรกของโพสต์นี้ไม่ขึ้นบน ${label} แตะเพื่อเปิดโพสต์แล้วคัดลอกไปวางเอง`
  }),
  en: (label) => ({
    title: `First comment not posted on ${label}`,
    body: `Your first comment didn't go up on ${label}. Tap to open the post and copy it to paste it yourself.`
  }),
  vi: (label) => ({
    title: `Bình luận đầu tiên chưa được đăng trên ${label}`,
    body: `Bình luận đầu tiên của bạn chưa được đăng trên ${label}. Nhấn để mở bài đăng và sao chép để tự dán.`
  }),
  tl: (label) => ({
    title: `Hindi na-post ang unang komento sa ${label}`,
    body: `Hindi na-post ang unang komento mo sa ${label}. I-tap para buksan ang post at kopyahin ito para i-paste mo.`
  }),
  ja: (label) => ({
    title: `${label}で最初のコメントが投稿されませんでした`,
    body: `${label}で最初のコメントが投稿されませんでした。タップして投稿を開き、コピーしてご自身で貼り付けてください。`
  }),
  es: (label) => ({
    title: `El primer comentario no se publicó en ${label}`,
    body: `Tu primer comentario no se publicó en ${label}. Toca para abrir la publicación y copiarlo para pegarlo tú.`
  }),
  pt: (label) => ({
    title: `O primeiro comentário não foi publicado no ${label}`,
    body: `Seu primeiro comentário não foi publicado no ${label}. Toque para abrir a publicação e copiá-lo para colar você mesmo.`
  })
};

const unconfirmedMessages: Record<AppLanguage, (label: string) => Message> = {
  th: (label) => ({
    title: `เช็กคอมเมนต์แรกบน ${label}`,
    body: `ไม่พบคอมเมนต์แรกใต้โพสต์บน ${label} แตะเพื่อเปิดโพสต์ ถ้าไม่มีคัดลอกไปวางเองได้`
  }),
  en: (label) => ({
    title: `Check your first comment on ${label}`,
    body: `We couldn't find your first comment under the post on ${label}. ` +
      'Tap to open the post; if it\'s missing, copy it and paste it yourself.'
  }),
  vi: (label) => ({
    title: `Kiểm tra bình luận đầu tiên trên ${label}`,
    body: `Không tìm thấy bình luận đầu tiên của bạn dưới bài đăng trên ${label}. ` +
      'Nhấn để mở bài đăng; nếu không có, hãy sao chép và tự dán.'
  }),
  tl: (label) => ({
    title: `Tingnan ang unang komento sa ${label}`,
    body: `Hindi namin makita ang unang komento mo sa ilalim ng post sa ${label}. ` +
      'I-tap para buksan ang post; kung wala, kopyahin ito at i-paste mo.'
  }),
  ja: (label) => ({
    title: `${label}の最初のコメントを確認してください`,
    body: `${label}の投稿の下に最初のコメントが見つかりませんでした。タップして投稿を開き、ない場合はコピーしてご自身で貼り付けてください。`
  }),
  es: (label) => ({
    title: `Revisa tu primer comentario en ${label}`,
    body: `No encontramos tu primer comentario debajo de la publicación en ${label}. ` +
      'Toca para abrir la publicación; si falta, cópialo y pégalo tú.'
  }),
  pt: (label) => ({
    title: `Confira seu primeiro comentário no ${label}`,
    body: `Não encontramos seu primeiro comentário embaixo da publicação no ${label}. ` +
      'Toque para abrir a publicação; se estiver faltando, copie e cole você mesmo.'
  })
};

// Never names a provider and never quotes the comment.
export const firstCommentMessage = (
  language: AppLanguage,
  kind: FirstCommentNoticeKind,
  platform: AutomaticPlatform
): Message => (kind === 'NOT_POSTED' ? notPostedMessages : unconfirmedMessages)[language](platformLabels[platform]);

/**
 * Tells a member that a post's automatic first comment did not go up
 * (`first_comment_not_posted`) or could not be found when the checks ended
 * (`first_comment_unconfirmed`), once per platform row (the checker sends it
 * only after its own compare-and-set). `postId` lets a tap open the post;
 * `userId` lets Mobile ignore a push addressed to another signed-in owner.
 */
export const createFirstCommentNotifier = ({
  deviceTokenStore,
  pushSender = createMockPushSender()
}: {
  deviceTokenStore: DeviceTokenStore;
  pushSender?: PushSender;
}): NotifyFirstComment => async ({ userId, postId, platform, kind }) => {
  await sendLocalizedPush({
    userId,
    deviceTokenStore,
    pushSender,
    messageForLanguage: (language) => firstCommentMessage(language, kind, platform),
    data: {
      userId,
      type: kind === 'NOT_POSTED' ? firstCommentNotPostedPushType : firstCommentUnconfirmedPushType,
      postId,
      platform
    }
  });
};
