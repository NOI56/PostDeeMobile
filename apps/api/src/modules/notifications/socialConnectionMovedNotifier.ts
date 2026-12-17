import type { DeviceTokenStore } from '../devices/deviceTokenStore.js';
import type { AppLanguage } from '../shared/appLanguage.js';
import { readBrandPlatform, type AutomaticPlatform } from '../reminders/reminderChannels.js';
import type { SocialConnectionPlatform } from '../socialConnections/socialConnectionStore.js';
import { sendLocalizedPush } from './localizedPush.js';
import { type PushSender, createMockPushSender } from './pushSender.js';

export type NotifySocialConnectionMoved = (input: {
  userId: string;
  platform: SocialConnectionPlatform;
  displayName?: string;
}) => Promise<void>;

// By brand: a reminder platform reads as its social platform.
const platformLabels: Record<AutomaticPlatform, string> = {
  TIKTOK: 'TikTok',
  YOUTUBE_SHORTS: 'YouTube',
  INSTAGRAM_REELS: 'Instagram',
  FACEBOOK_REELS: 'Facebook',
  THREADS: 'Threads'
};

export const socialConnectionMovedMessage = (
  language: AppLanguage,
  platform: SocialConnectionPlatform,
  displayName?: string
) => {
  const label = platformLabels[readBrandPlatform(platform)];
  const name = displayName?.trim();
  if (language === 'vi') {
    return {
      title: `Tài khoản ${label} đã được chuyển`,
      body: `Tài khoản ${label}${name ? ` "${name}"` : ''} đã được kết nối với một tài khoản PostDee khác. ` +
        `Các bài đăng ${label} đã lên lịch của bạn đã bị hủy. Nếu bạn không thực hiện việc này, hãy kết nối lại tại trang Kết nối kênh.`
    };
  }
  if (language === 'tl') {
    return {
      title: `Nailipat ang ${label} account`,
      body: `Ang ${label} account mo${name ? ` "${name}"` : ''} ay nakakonekta na sa ibang PostDee account. ` +
        `Nakansela ang mga naka-iskedyul mong ${label} post. Kung hindi ikaw ang gumawa nito, ikonekta itong muli sa pahinang “Ikonekta ang mga channel”.`
    };
  }
  if (language === 'ja') {
    return {
      title: `${label}アカウントが移動されました`,
      body: `${label}アカウント${name ? `「${name}」` : ''}が別のPostDeeアカウントに連携されました。` +
        `予約していた${label}の投稿はキャンセルされました。心当たりがない場合は、「チャンネルを連携」ページで再連携してください。`
    };
  }
  if (language === 'es') {
    return {
      title: `Se movió la cuenta de ${label}`,
      body: `Tu cuenta de ${label}${name ? ` "${name}"` : ''} se conectó a otra cuenta de PostDee. ` +
        `Se cancelaron tus publicaciones programadas de ${label}. Si no fuiste tú, vuelve a conectarla en la página Conectar canales.`
    };
  }
  if (language === 'pt') {
    return {
      title: `A conta do ${label} foi movida`,
      body: `Sua conta do ${label}${name ? ` "${name}"` : ''} foi conectada a outra conta PostDee. ` +
        `Seus posts agendados no ${label} foram cancelados. Se não foi você, reconecte-a na página Conectar canais.`
    };
  }
  if (language === 'en') {
    return {
      title: `${label} account moved`,
      body: `Your ${label} account${name ? ` "${name}"` : ''} was connected to another PostDee account. ` +
        `Your scheduled ${label} posts were cancelled. If this wasn't you, reconnect it on the Connect channels page.`
    };
  }
  return {
    title: `ย้ายบัญชี ${label} ไปแล้ว`,
    body: `บัญชี ${label}${name ? ` "${name}"` : ''} ถูกเชื่อมกับบัญชี PostDee อื่นแล้ว ` +
      `โพสต์ ${label} ที่ตั้งเวลาไว้ถูกยกเลิก หากไม่ได้ทำเอง ให้เชื่อมต่อใหม่ในหน้าเชื่อมต่อช่องทาง`
  };
};

/**
 * Tells the previous holder that a social account left their PostDee account.
 * It never names the member who took it. `userId` lets Mobile ignore a push
 * addressed to another signed-in owner.
 */
export const createSocialConnectionMovedNotifier = ({
  deviceTokenStore,
  pushSender = createMockPushSender()
}: {
  deviceTokenStore: DeviceTokenStore;
  pushSender?: PushSender;
}): NotifySocialConnectionMoved => async ({ userId, platform, displayName }) => {
  await sendLocalizedPush({
    userId,
    deviceTokenStore,
    pushSender,
    messageForLanguage: (language) => socialConnectionMovedMessage(language, platform, displayName),
    data: { userId, type: 'social_connection_moved', platform }
  });
};
