import type { DeviceTokenStore } from '../devices/deviceTokenStore.js';
import type { AppLanguage } from '../shared/appLanguage.js';
import { sendLocalizedPush } from './localizedPush.js';
import { type PushSender, createMockPushSender } from './pushSender.js';

const messageForLanguage = (language: AppLanguage) => ({
  en: { title: 'New message for the PostDee team', body: 'Open the admin console to read and reply.' },
  th: { title: 'มีข้อความใหม่ถึงทีมงาน PostDee', body: 'เปิดเว็บแอดมินเพื่ออ่านและตอบกลับ' },
  vi: { title: 'Có tin nhắn mới gửi đến đội ngũ PostDee', body: 'Mở trang quản trị để đọc và trả lời.' },
  tl: { title: 'May bagong mensahe para sa PostDee team', body: 'Buksan ang admin console para basahin at sagutin.' },
  ja: { title: 'PostDeeチーム宛ての新しいメッセージ', body: '管理コンソールを開いて確認・返信してください。' },
  es: { title: 'Nuevo mensaje para el equipo de PostDee', body: 'Abre la consola de administración para leer y responder.' },
  pt: { title: 'Nova mensagem para a equipe PostDee', body: 'Abra o painel de administração para ler e responder.' }
})[language];

/** Notify allowlisted administrators on their own registered devices. */
export const createSupportTeamNotifier = ({
  deviceTokenStore,
  adminUserIds,
  pushSender = createMockPushSender()
}: {
  deviceTokenStore: DeviceTokenStore;
  adminUserIds: string[];
  pushSender?: PushSender;
}) => async () => {
  await Promise.allSettled([...new Set(adminUserIds)].map(async userId => {
    // A customer message or identity must never appear on an administrator's lock screen.
    await sendLocalizedPush({
      userId,
      deviceTokenStore,
      pushSender,
      messageForLanguage,
      data: { userId, type: 'support_new_message' }
    });
  }));
};

const publishingPausedMessageForLanguage = (language: AppLanguage) => ({
  en: { title: 'PostDee publishing is paused', body: 'Waiting posts are kept and tried again. Check the publishing service.' },
  th: { title: 'การส่งโพสต์ของ PostDee หยุดชั่วคราว', body: 'โพสต์ที่รออยู่จะถูกเก็บไว้และลองส่งใหม่ กรุณาตรวจระบบส่งโพสต์' },
  vi: { title: 'PostDee tạm dừng đăng bài', body: 'Các bài đang chờ được giữ lại và sẽ thử lại. Hãy kiểm tra dịch vụ đăng bài.' },
  tl: { title: 'Naka-pause ang pag-post ng PostDee', body: 'Itinatabi ang mga naghihintay na post at susubukan ulit. Tingnan ang publishing service.' },
  ja: { title: 'PostDeeの投稿送信を一時停止しました', body: '待機中の投稿は保持され、再試行されます。投稿サービスを確認してください。' },
  es: { title: 'Las publicaciones de PostDee están en pausa', body: 'Las publicaciones en espera se conservan y se volverán a intentar. Revisa el servicio de publicación.' },
  pt: { title: 'Os posts da PostDee estão pausados', body: 'Os posts em espera são mantidos e serão enviados de novo. Verifique o serviço de publicação.' }
})[language];

// Alerts are at most this often per reason.
export const publishingPausedAlertIntervalMs = 60 * 60_000;

/**
 * Tells allowlisted administrators that social publishing paused because the
 * publishing service refused calls (a code such as NO_CREDITS, never a member
 * or post). One push per reason per hour; best effort. Members see nothing.
 */
export const createPublishingPausedTeamNotifier = ({
  deviceTokenStore,
  adminUserIds,
  pushSender = createMockPushSender(),
  now = () => new Date()
}: {
  deviceTokenStore: DeviceTokenStore;
  adminUserIds: string[];
  pushSender?: PushSender;
  now?: () => Date;
}) => {
  const lastSentAtMs = new Map<string, number>();
  return async ({ reason }: { reason: string }) => {
    const current = now().getTime();
    const last = lastSentAtMs.get(reason);
    if (last !== undefined && current - last < publishingPausedAlertIntervalMs) return;
    lastSentAtMs.set(reason, current);
    await Promise.allSettled([...new Set(adminUserIds)].map(async userId => {
      await sendLocalizedPush({
        userId,
        deviceTokenStore,
        pushSender,
        messageForLanguage: publishingPausedMessageForLanguage,
        data: { userId, type: 'team_publishing_paused', reason }
      });
    }));
  };
};
