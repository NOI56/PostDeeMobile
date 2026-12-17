import type { DeviceTokenStore } from '../devices/deviceTokenStore.js';
import type { AppLanguage } from '../shared/appLanguage.js';
import { readBrandPlatform, type AutomaticPlatform } from '../reminders/reminderChannels.js';
import type { SocialConnectionPlatform } from '../socialConnections/socialConnectionStore.js';
import { sendLocalizedPush } from './localizedPush.js';
import { type PushSender, createMockPushSender } from './pushSender.js';

export const socialConnectionDisconnectedPushType = 'social_connection_disconnected';

export type SocialConnectionDisconnectedNotice = {
  platform: SocialConnectionPlatform;
  // The social account's own name, when it has one.
  displayName?: string;
  // The account set holding it, and the member's own name for that set.
  setNumber: number;
  setName?: string;
};

export type NotifySocialConnectionDisconnected = (
  input: SocialConnectionDisconnectedNotice & { userId: string }
) => Promise<void>;

// By brand: a reminder platform reads as its social platform.
const platformLabels: Record<AutomaticPlatform, string> = {
  TIKTOK: 'TikTok',
  YOUTUBE_SHORTS: 'YouTube',
  INSTAGRAM_REELS: 'Instagram',
  FACEBOOK_REELS: 'Facebook',
  THREADS: 'Threads'
};

// Long names are cut so the lock screen stays readable.
const maxNameLength = 40;

const readShortName = (value?: string) => {
  const name = value?.trim();
  if (!name) return undefined;
  return name.length > maxNameLength ? `${name.slice(0, maxNameLength - 1)}…` : name;
};

// The set is named only when the member has more than one set in play (set 2
// and up) or gave it a name.
const readSetPart = (language: AppLanguage, setNumber: number, setName?: string) => {
  const name = readShortName(setName);
  if (!name && setNumber <= 1) return '';
  if (language === 'ja') return name ? `（「${name}」）` : `（アカウント${setNumber}）`;
  if (language === 'en') return name ? ` in "${name}"` : ` in Account ${setNumber}`;
  if (language === 'vi') return name ? ` trong "${name}"` : ` trong Tài khoản ${setNumber}`;
  if (language === 'tl') return name ? ` sa "${name}"` : ` sa Account ${setNumber}`;
  if (language === 'es') return name ? ` en "${name}"` : ` en Cuenta ${setNumber}`;
  if (language === 'pt') return name ? ` em "${name}"` : ` na Conta ${setNumber}`;
  return name ? ` ใน "${name}"` : ` ในบัญชี ${setNumber}`;
};

// Never names a provider: the platform rejected the account's sign-in, so the
// member reconnects it on Connect channels.
export const socialConnectionDisconnectedMessage = (
  language: AppLanguage,
  { platform, displayName, setNumber, setName }: SocialConnectionDisconnectedNotice
) => {
  const label = platformLabels[readBrandPlatform(platform)];
  const accountName = readShortName(displayName);
  const name = accountName ? (language === 'ja' ? `「${accountName}」` : ` "${accountName}"`) : '';
  const set = readSetPart(language, setNumber, setName);
  if (language === 'en') {
    return {
      title: `${label} disconnected`,
      body: `Your ${label} account${name}${set} lost its connection. Tap to reconnect it so your scheduled posts go out on time.`
    };
  }
  if (language === 'vi') {
    return {
      title: `${label} đã mất kết nối`,
      body: `Tài khoản ${label}${name}${set} đã mất kết nối. Nhấn để kết nối lại, để các bài đăng đã lên lịch được đăng đúng giờ.`
    };
  }
  if (language === 'tl') {
    return {
      title: `Nadiskonekta ang ${label}`,
      body: `Nawalan ng koneksyon ang ${label} account mo${name}${set}. ` +
        'I-tap para ikonekta itong muli, para mai-post sa oras ang mga naka-iskedyul mong post.'
    };
  }
  if (language === 'ja') {
    return {
      title: `${label}の連携が切れました`,
      body: `${label}アカウント${name}${set}の連携が切れました。予約した投稿を時間どおりに送るには、タップして再連携してください。`
    };
  }
  if (language === 'es') {
    return {
      title: `${label} se desconectó`,
      body: `Tu cuenta de ${label}${name}${set} perdió la conexión. ` +
        'Toca para volver a conectarla y que tus publicaciones programadas salgan a tiempo.'
    };
  }
  if (language === 'pt') {
    return {
      title: `${label} desconectado`,
      body: `Sua conta do ${label}${name}${set} perdeu a conexão. Toque para reconectá-la e seus posts agendados saírem no horário.`
    };
  }
  return {
    title: `${label} หลุดการเชื่อมต่อ`,
    body: `บัญชี ${label}${name}${set} หลุดการเชื่อมต่อ กดเพื่อเชื่อมต่อใหม่ให้โพสต์ที่ตั้งเวลาไว้ส่งออกตามเวลา`
  };
};

/**
 * Tells a member that one of their connected social accounts lost its
 * connection (the platform rejected its sign-in), so a scheduled post does
 * not fail unnoticed. `userId` lets Mobile ignore a push addressed to
 * another signed-in owner; a tap opens Connect channels.
 */
export const createSocialConnectionDisconnectedNotifier = ({
  deviceTokenStore,
  pushSender = createMockPushSender()
}: {
  deviceTokenStore: DeviceTokenStore;
  pushSender?: PushSender;
}): NotifySocialConnectionDisconnected => async ({ userId, ...notice }) => {
  await sendLocalizedPush({
    userId,
    deviceTokenStore,
    pushSender,
    messageForLanguage: (language) => socialConnectionDisconnectedMessage(language, notice),
    data: {
      userId,
      type: socialConnectionDisconnectedPushType,
      platform: notice.platform,
      setNumber: String(notice.setNumber)
    }
  });
};
