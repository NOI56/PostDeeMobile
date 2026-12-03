import type { DeviceTokenStore } from '../devices/deviceTokenStore.js';
import type { AppLanguage } from '../shared/appLanguage.js';
import { sendLocalizedPush } from './localizedPush.js';
import { type PushSender, createMockPushSender } from './pushSender.js';

const messageForLanguage = (language: AppLanguage) => ({
  en: { title: 'The PostDee team replied', body: 'Tap to read the reply in your support chat.' },
  th: { title: 'ทีมงาน PostDee ตอบกลับแล้ว', body: 'แตะเพื่ออ่านคำตอบในแชทกับทีมงาน' },
  vi: { title: 'Đội ngũ PostDee đã trả lời', body: 'Nhấn để đọc câu trả lời trong cuộc trò chuyện hỗ trợ.' },
  tl: { title: 'Sumagot ang PostDee team', body: 'I-tap para basahin ang sagot sa support chat mo.' },
  ja: { title: 'PostDeeチームから返信がありました', body: 'タップしてサポートチャットで返信を確認してください。' },
  es: { title: 'El equipo de PostDee respondió', body: 'Toca para leer la respuesta en tu chat de soporte.' },
  pt: { title: 'A equipe PostDee respondeu', body: 'Toque para ler a resposta no seu chat de suporte.' }
})[language];

/**
 * Pushes "the team replied" to a member's registered devices. The body stays
 * generic so a support conversation never shows on a lock screen. `userId` is
 * included because Mobile ignores pushes addressed to another signed-in owner.
 */
export const createSupportReplyNotifier = ({
  deviceTokenStore,
  pushSender = createMockPushSender()
}: {
  deviceTokenStore: DeviceTokenStore;
  pushSender?: PushSender;
}) => async (userId: string) => {
  await sendLocalizedPush({
    userId,
    deviceTokenStore,
    pushSender,
    messageForLanguage,
    data: { userId, type: 'support_reply' }
  });
};
