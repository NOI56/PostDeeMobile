import type { DeviceTokenStore } from '../devices/deviceTokenStore.js';
import type { DeliveryOutcome } from '../platformPublishes/platformPublishStore.js';
import type { Platform } from '../posts/postStore.js';
import type { AppLanguage } from '../shared/appLanguage.js';
import { sendLocalizedPush } from './localizedPush.js';
import { type PushSender, createMockPushSender } from './pushSender.js';

export type PublishOutcome = 'PUBLISHED' | 'PARTIAL_PUBLISHED' | 'FAILED';

export type PublishNotifier = {
  notifyPublishResult: (input: {
    userId?: string;
    postId: string;
    outcome: PublishOutcome;
    // Destinations that did not publish. A partial or failed push names them
    // when there are few; omitted, empty or unknown keeps the generic text.
    failedPlatforms?: readonly Platform[];
    // Failed destinations whose result could not be confirmed (the post may
    // be there). The push then never says "failed": it asks the member to
    // check those apps before posting again.
    unconfirmedPlatforms?: readonly Platform[];
    // Destinations that received the video as a draft the member still has
    // to post there (readDraftPlatforms). With TikTok among them, a published
    // or partly published post's push says the video is in TikTok as a draft
    // and to open TikTok to post it.
    draftPlatforms?: readonly Platform[];
  }) => Promise<void>;
};

export const createNoopPublishNotifier = (): PublishNotifier => ({
  notifyPublishResult: async () => undefined
});

/** Destinations whose result is a draft the member must finish there (TikTok inbox, Facebook Page draft). */
export const readDraftPlatforms = (
  results: ReadonlyArray<{ platform: Platform; status: string; deliveryOutcome?: DeliveryOutcome | null }>
): Platform[] => [...new Set(results
  .filter((result) => result.status === 'PUBLISHED' && result.deliveryOutcome === 'DRAFT')
  .map((result) => result.platform))];

// Social platform names only; never the publishing provider behind them.
// Reminder posts get no result push; their platforms are named for safety.
const platformDisplayNames: Record<Platform, string> = {
  TIKTOK: 'TikTok',
  YOUTUBE_SHORTS: 'YouTube Shorts',
  INSTAGRAM_REELS: 'Instagram Reels',
  FACEBOOK_REELS: 'Facebook Reels',
  THREADS: 'Threads',
  INSTAGRAM_PERSONAL: 'Instagram',
  FACEBOOK_PROFILE: 'Facebook',
  FACEBOOK_GROUP: 'Facebook'
};
const platformOrder = Object.keys(platformDisplayNames) as Platform[];

// Installed apps show the push in a top banner (title 2 lines, body 3), so
// only a short list is named; more keeps the generic "some channels" text.
export const maxNamedFailedPlatforms = 3;

// Display names in a stable order, or undefined for the generic text.
const readFailedPlatformNames = (failedPlatforms: readonly string[] | undefined) => {
  const unique = new Set(failedPlatforms ?? []);
  if (unique.size === 0 || unique.size > maxNamedFailedPlatforms ||
      [...unique].some((platform) => !platformOrder.includes(platform as Platform))) {
    return undefined;
  }
  return [...new Set(platformOrder.filter((platform) => unique.has(platform)).map((platform) => platformDisplayNames[platform]))];
};

const joinNames = (names: readonly string[], separator: string, lastSeparator: string) =>
  names.length < 2 ? names.join('') : `${names.slice(0, -1).join(separator)}${lastSeparator}${names.at(-1)}`;

// One body for partial and failed posts; the title says which it was.
const namedFailureBodies: Record<AppLanguage, (names: readonly string[]) => string> = {
  th: (names) => `${joinNames(names, ', ', ' และ ')} ส่งไม่สำเร็จ แตะเพื่อดูรายละเอียด`,
  en: (names) => `Your video could not be sent to ${joinNames(names, ', ', ' and ')}. Tap for details.`,
  vi: (names) => `Không thể gửi video đến ${joinNames(names, ', ', ' và ')}. Nhấn để xem chi tiết.`,
  tl: (names) => `Hindi naipadala ang video mo sa ${joinNames(names, ', ', ' at ')}. I-tap para sa detalye.`,
  ja: (names) => `${joinNames(names, '、', '、')}に動画を送信できませんでした。タップして詳細を確認してください。`,
  // Spanish "y" becomes "e" before an "i" sound ("TikTok e Instagram Reels").
  es: (names) => `Tu video no se pudo enviar a ${
    joinNames(names, ', ', names.at(-1)?.startsWith('I') ? ' e ' : ' y ')}. Toca para ver los detalles.`,
  pt: (names) => `Não foi possível enviar seu vídeo para ${joinNames(names, ', ', ' e ')}. Toque para ver os detalhes.`
};

// A failed post whose result could not be confirmed: never "failed".
const unconfirmedTitles: Record<AppLanguage, string> = {
  th: 'ยังยืนยันผลโพสต์ไม่ได้',
  en: 'Post not confirmed',
  vi: 'Chưa xác nhận được bài đăng',
  tl: 'Hindi pa makumpirma ang post',
  ja: '投稿を確認できませんでした',
  es: 'No pudimos confirmar la publicación',
  pt: 'Não foi possível confirmar a publicação'
};

// Names the destinations to check (same joins as the failure bodies).
const namedUnconfirmedBodies: Record<AppLanguage, (names: readonly string[]) => string> = {
  th: (names) => {
    const list = joinNames(names, ', ', ' และ ');
    return `ยังยืนยันไม่ได้ว่าโพสต์ขึ้นใน ${list} หรือไม่ กรุณาเช็กในแอป ${list} ก่อนโพสต์ใหม่`;
  },
  en: (names) => {
    const list = joinNames(names, ', ', ' and ');
    return `We could not confirm whether the post reached ${list}. Check ${list} before posting again.`;
  },
  vi: (names) => {
    const list = joinNames(names, ', ', ' và ');
    return `Chưa thể xác nhận bài đăng đã lên ${list} hay chưa. Hãy kiểm tra ${list} trước khi đăng lại.`;
  },
  tl: (names) => {
    const list = joinNames(names, ', ', ' at ');
    return `Hindi namin makumpirma kung naipost ito sa ${list}. Tingnan muna ang ${list} bago mag-post ulit.`;
  },
  ja: (names) => {
    const list = joinNames(names, '、', '、');
    return `${list}に投稿されたか確認できませんでした。もう一度投稿する前に${list}を確認してください。`;
  },
  es: (names) => {
    const list = joinNames(names, ', ', names.at(-1)?.startsWith('I') ? ' e ' : ' y ');
    return `No pudimos confirmar si la publicación llegó a ${list}. Revisa ${list} antes de publicar de nuevo.`;
  },
  pt: (names) => {
    const list = joinNames(names, ', ', ' e ');
    return `Não conseguimos confirmar se a publicação foi feita em ${list}. Confira ${list} antes de publicar de novo.`;
  }
};

// More destinations than the push names, or one it does not know.
const genericUnconfirmedBodies: Record<AppLanguage, string> = {
  th: 'ยังยืนยันไม่ได้ว่าโพสต์ขึ้นในบางช่องทางหรือไม่ กรุณาเช็กในแอปของช่องทางนั้นก่อนโพสต์ใหม่',
  en: 'We could not confirm whether the post reached some channels. Check those apps before posting again.',
  vi: 'Chưa thể xác nhận bài đăng đã lên một số kênh hay chưa. Hãy kiểm tra các ứng dụng đó trước khi đăng lại.',
  tl: 'Hindi namin makumpirma kung naipost ito sa ilang channel. Tingnan muna ang mga app na iyon bago mag-post ulit.',
  ja: '一部のチャンネルに投稿されたか確認できませんでした。もう一度投稿する前に各アプリを確認してください。',
  es: 'No pudimos confirmar si la publicación llegó a algunos canales. Revisa esas apps antes de publicar de nuevo.',
  pt: 'Não conseguimos confirmar se a publicação foi feita em alguns canais. Confira esses apps antes de publicar de novo.'
};

// TikTok received the video as a draft (its inbox): nobody sees it until the
// member posts it in TikTok. Worded like the app's "Finish posting in
// TikTok" card.
const tikTokDraftSentences: Record<AppLanguage, string> = {
  th: 'คลิปอยู่ใน TikTok เป็นร่างแล้ว เปิดแอป TikTok เพื่อกดโพสต์',
  en: 'Your video is in TikTok as a draft. Open TikTok to post it.',
  vi: 'Video đã vào TikTok dưới dạng bản nháp. Mở TikTok để đăng.',
  tl: 'Nasa TikTok na ang video bilang draft. Buksan ang TikTok para i-post ito.',
  ja: '動画はTikTokの下書きに入っています。TikTokを開いて投稿してください。',
  es: 'Tu video está en TikTok como borrador. Abre TikTok para publicarlo.',
  pt: 'Seu vídeo está no TikTok como rascunho. Abra o TikTok para postá-lo.'
};
// Japanese joins sentences without a space.
const sentenceSeparators: Record<AppLanguage, string> = {
  th: ' ', en: ' ', vi: ' ', tl: ' ', ja: '', es: ' ', pt: ' '
};

/**
 * The push text for a finished post. A partial or failed post names up to
 * `maxNamedFailedPlatforms` failed destinations in the body and keeps the
 * outcome's title; anything else gets the generic text. The app's notification
 * list re-words only the generic text after a language change; a named body
 * stays in the language it was sent in.
 *
 * With unconfirmed destinations (the post may be there) the body asks the
 * member to check them before posting again, and a failed post gets the
 * "not confirmed" title instead of "failed"; a partly published post keeps
 * its title.
 *
 * With a TikTok draft among the delivered destinations, a published post's
 * body says the video is in TikTok as a draft and to open TikTok to post it,
 * and a partly published post's body starts with that sentence before its
 * usual text. The title stays the outcome's, so the app still reads the
 * outcome from it; like a named body, this body is not re-worded later.
 */
export const publishResultMessage = (
  outcome: PublishOutcome,
  language: AppLanguage,
  failedPlatforms?: readonly string[],
  unconfirmedPlatforms?: readonly string[],
  draftPlatforms?: readonly string[]
): { title: string; body: string } => {
  const message = readResultMessage(outcome, language, failedPlatforms, unconfirmedPlatforms);
  if (outcome === 'FAILED' || !draftPlatforms?.includes('TIKTOK')) return message;
  const draftSentence = tikTokDraftSentences[language];
  return {
    title: message.title,
    body: outcome === 'PUBLISHED' ? draftSentence : `${draftSentence}${sentenceSeparators[language]}${message.body}`
  };
};

const readResultMessage = (
  outcome: PublishOutcome,
  language: AppLanguage,
  failedPlatforms?: readonly string[],
  unconfirmedPlatforms?: readonly string[]
): { title: string; body: string } => {
  const message = messageForOutcome(outcome, language);
  if (outcome !== 'PUBLISHED' && unconfirmedPlatforms && unconfirmedPlatforms.length > 0) {
    const unconfirmedNames = readFailedPlatformNames(unconfirmedPlatforms);
    return {
      title: outcome === 'FAILED' ? unconfirmedTitles[language] : message.title,
      body: unconfirmedNames ? namedUnconfirmedBodies[language](unconfirmedNames) : genericUnconfirmedBodies[language]
    };
  }
  const names = outcome === 'PUBLISHED' ? undefined : readFailedPlatformNames(failedPlatforms);
  return names ? { title: message.title, body: namedFailureBodies[language](names) } : message;
};

const messageForOutcome = (
  outcome: PublishOutcome,
  language: AppLanguage
): { title: string; body: string } => {
  if (language === 'vi') {
    switch (outcome) {
      case 'PUBLISHED': return {
        title: 'Đã gửi video',
        body: 'Video của bạn đã được gửi đến các kênh đã chọn. Nhấn để xem kết quả.'
      };
      case 'PARTIAL_PUBLISHED': return {
        title: 'Đã gửi video đến một số kênh',
        body: 'Không thể gửi video đến một số kênh. Nhấn để xem chi tiết.'
      };
      case 'FAILED': return {
        title: 'Không gửi được video',
        body: 'Không thể gửi video đến các kênh đã chọn. Nhấn để xem chi tiết.'
      };
    }
  }
  if (language === 'tl') {
    switch (outcome) {
      case 'PUBLISHED': return {
        title: 'Naipadala ang video',
        body: 'Naipadala na ang video mo sa mga napiling channel. I-tap para makita ang resulta.'
      };
      case 'PARTIAL_PUBLISHED': return {
        title: 'Naipadala ang video sa ilang channel',
        body: 'Hindi naipadala ang video mo sa ilang channel. I-tap para sa detalye.'
      };
      case 'FAILED': return {
        title: 'Hindi naipadala ang video',
        body: 'Hindi naipadala ang video mo sa mga napiling channel. I-tap para sa detalye.'
      };
    }
  }
  if (language === 'ja') {
    switch (outcome) {
      case 'PUBLISHED': return {
        title: '動画を配信しました',
        body: '選択したチャンネルに動画を送信しました。タップして結果を確認してください。'
      };
      case 'PARTIAL_PUBLISHED': return {
        title: '一部のチャンネルに動画を配信しました',
        body: '一部のチャンネルに動画を送信できませんでした。タップして詳細を確認してください。'
      };
      case 'FAILED': return {
        title: '動画の配信に失敗しました',
        body: '選択したチャンネルに動画を送信できませんでした。タップして詳細を確認してください。'
      };
    }
  }
  if (language === 'es') {
    switch (outcome) {
      case 'PUBLISHED': return {
        title: 'Video enviado',
        body: 'Tu video se envió a los canales elegidos. Toca para ver el resultado.'
      };
      case 'PARTIAL_PUBLISHED': return {
        title: 'Video enviado en parte',
        body: 'Tu video no se pudo enviar a algunos canales. Toca para ver los detalles.'
      };
      case 'FAILED': return {
        title: 'No se pudo enviar el video',
        body: 'Tu video no se pudo enviar a los canales elegidos. Toca para ver los detalles.'
      };
    }
  }
  if (language === 'pt') {
    switch (outcome) {
      case 'PUBLISHED': return {
        title: 'Vídeo enviado',
        body: 'Seu vídeo foi enviado para os canais selecionados. Toque para ver o resultado.'
      };
      case 'PARTIAL_PUBLISHED': return {
        title: 'Vídeo enviado em parte',
        body: 'Não foi possível enviar seu vídeo para alguns canais. Toque para ver os detalhes.'
      };
      case 'FAILED': return {
        title: 'Falha no envio do vídeo',
        body: 'Não foi possível enviar seu vídeo para os canais selecionados. Toque para ver os detalhes.'
      };
    }
  }
  if (language === 'en') {
    switch (outcome) {
      case 'PUBLISHED':
        return {
          title: 'Video delivered',
          body: 'Your video was sent to the selected channels. Tap to view the result.'
        };
      case 'PARTIAL_PUBLISHED':
        return {
          title: 'Video partially delivered',
          body: 'Your video could not be sent to some channels. Tap for details.'
        };
      case 'FAILED':
        return {
          title: 'Video delivery failed',
          body: 'Your video could not be sent to the selected channels. Tap for details.'
        };
    }
  }
  switch (outcome) {
    case 'PUBLISHED':
      return {
        title: 'ส่งคลิปสำเร็จ',
        body: 'ระบบส่งคลิปไปยังช่องทางที่เลือกเรียบร้อยแล้ว แตะเพื่อดูผลลัพธ์'
      };
    case 'PARTIAL_PUBLISHED':
      return {
        title: 'ส่งคลิปสำเร็จบางช่องทาง',
        body: 'บางช่องทางส่งคลิปไม่สำเร็จ แตะเพื่อดูรายละเอียด'
      };
    case 'FAILED':
      return {
        title: 'ส่งคลิปไม่สำเร็จ',
        body: 'ส่งคลิปไปยังช่องทางที่เลือกไม่สำเร็จ แตะเพื่อดูรายละเอียด'
      };
  }
};

/**
 * Sends a push notification to all of a user's registered devices when a publish
 * job finishes. Best-effort: a missing user id, no registered devices, or a
 * sender failure must never affect publishing.
 */
export const createPublishNotifier = ({
  deviceTokenStore,
  pushSender = createMockPushSender()
}: {
  deviceTokenStore: DeviceTokenStore;
  pushSender?: PushSender;
}): PublishNotifier => ({
  notifyPublishResult: async ({ userId, postId, outcome, failedPlatforms, unconfirmedPlatforms, draftPlatforms }) => {
    if (!userId) {
      return;
    }

    await sendLocalizedPush({
      userId,
      deviceTokenStore,
      pushSender,
      messageForLanguage: language =>
        publishResultMessage(outcome, language, failedPlatforms, unconfirmedPlatforms, draftPlatforms),
      // `outcome` lets an open app pick its result sound; older builds ignore it.
      data: { postId, userId, type: 'publish_result', outcome }
    });
  }
});
