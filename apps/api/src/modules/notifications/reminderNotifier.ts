import type { DeviceToken, DeviceTokenStore } from '../devices/deviceTokenStore.js';
import type { Platform } from '../posts/postStore.js';
import { readBrandPlatform, reminderDeviceCapability } from '../reminders/reminderChannels.js';
import { normalizeAppLanguage, type AppLanguage } from '../shared/appLanguage.js';
import { type PushSender, createMockPushSender } from './pushSender.js';

export const postReminderPushType = 'post_reminder';

export type NotifyPostReminder = (input: { userId: string; postId: string; platforms: readonly Platform[] }) => Promise<void>;

// Social platform names only; never a provider PostDee runs on. Keyed by
// brand, so a Facebook profile and group in one post name Facebook once.
const reminderPlatformLabels: Partial<Record<Platform, string>> = {
  INSTAGRAM_REELS: 'Instagram',
  FACEBOOK_REELS: 'Facebook'
};

const joinLabels = (language: AppLanguage, labels: string[]) => {
  if (labels.length < 2) return labels[0] ?? '';
  const and: Record<AppLanguage, string> = {
    en: ' and ', th: ' และ ', vi: ' và ', tl: ' at ', ja: 'と', es: ' y ', pt: ' e '
  };
  return labels.join(and[language]);
};

/**
 * The reminder push (reminder channels): the post's time came, so the member
 * posts it by hand in the Instagram or Facebook app. `appCanFinish` is false
 * for a device whose app does not show the reminder screen for the reminder
 * platforms (no `reminder_platforms` capability on POST /devices; builds that
 * sent only the retired `reminders` included): its copy asks the member to
 * update PostDee.
 */
export const postReminderMessage = (
  language: AppLanguage,
  { platforms, appCanFinish }: { platforms: readonly Platform[]; appCanFinish: boolean }
) => {
  const labels = [...new Set(platforms.flatMap((platform) => {
    const label = reminderPlatformLabels[readBrandPlatform(platform)];
    return label ? [label] : [];
  }))];
  const where = joinLabels(language, labels.length > 0 ? labels : ['Instagram']);
  if (language === 'en') {
    return {
      title: `Time to post on ${where}`,
      body: appCanFinish
        ? 'Your reminder post is ready. Tap to copy the caption and save the video, post it, then mark it as posted.'
        : 'Your reminder post is ready. Update PostDee to finish it.'
    };
  }
  if (language === 'vi') {
    return {
      title: `Đến giờ đăng lên ${where}`,
      body: appCanFinish
        ? 'Bài đăng nhắc nhở của bạn đã sẵn sàng. Nhấn để sao chép chú thích và lưu video, đăng bài, rồi đánh dấu là đã đăng.'
        : 'Bài đăng nhắc nhở của bạn đã sẵn sàng. Hãy cập nhật PostDee để hoàn tất.'
    };
  }
  if (language === 'tl') {
    return {
      title: `Oras na para mag-post sa ${where}`,
      body: appCanFinish
        ? 'Handa na ang paalala mong post. I-tap para kopyahin ang caption at i-save ang video, i-post ito, saka markahan itong na-post na.'
        : 'Handa na ang paalala mong post. I-update ang PostDee para matapos ito.'
    };
  }
  if (language === 'ja') {
    return {
      title: `${where}に投稿する時間です`,
      body: appCanFinish
        ? 'リマインダー投稿の準備ができました。タップしてキャプションをコピーし、動画を保存して投稿したら、投稿済みにしてください。'
        : 'リマインダー投稿の準備ができました。PostDeeをアップデートして投稿を完了してください。'
    };
  }
  if (language === 'es') {
    return {
      title: `Es hora de publicar en ${where}`,
      body: appCanFinish
        ? 'Tu publicación con recordatorio está lista. Toca para copiar el texto y guardar el video, publícala y luego márcala como publicada.'
        : 'Tu publicación con recordatorio está lista. Actualiza PostDee para terminarla.'
    };
  }
  if (language === 'pt') {
    return {
      title: `Hora de postar no ${labels.length > 1 ? labels.join(' e no ') : where}`,
      body: appCanFinish
        ? 'Seu post com lembrete está pronto. Toque para copiar a legenda e salvar o vídeo, poste e depois marque como postado.'
        : 'Seu post com lembrete está pronto. Atualize o PostDee para concluir.'
    };
  }
  return {
    title: `ถึงเวลาโพสต์ลง ${where}`,
    body: appCanFinish
      ? 'โพสต์แจ้งเตือนของคุณพร้อมแล้ว แตะเพื่อคัดลอกแคปชั่นและบันทึกวิดีโอ โพสต์ แล้วกดว่าโพสต์แล้ว'
      : 'โพสต์แจ้งเตือนของคุณพร้อมแล้ว อัปเดต PostDee เพื่อโพสต์ให้เสร็จ'
  };
};

const canFinishInApp = (device: DeviceToken) => device.capabilities?.includes(reminderDeviceCapability) === true;

/**
 * Sends the one reminder push of a reminder post, grouped by each device's
 * language and whether its app can show the reminder. Best effort: a failed
 * read, send or cleanup is dropped (the reminder still shows in the app).
 * `userId` lets Mobile ignore a push addressed to another signed-in owner; a
 * tap opens the post's reminder screen. Android gets high priority.
 */
export const createPostReminderNotifier = ({
  deviceTokenStore,
  pushSender = createMockPushSender()
}: {
  deviceTokenStore: DeviceTokenStore;
  pushSender?: PushSender;
}): NotifyPostReminder => async ({ userId, postId, platforms }) => {
  let devices: DeviceToken[];
  try {
    devices = await deviceTokenStore.listForUser(userId);
  } catch {
    return;
  }
  const groups = new Map<string, { language: AppLanguage; appCanFinish: boolean; tokens: string[] }>();
  for (const device of devices) {
    // Old clients registered without a language and always used Thai.
    const language = normalizeAppLanguage(device.language) ?? 'th';
    const appCanFinish = canFinishInApp(device);
    const key = `${language}:${appCanFinish ? 1 : 0}`;
    const group = groups.get(key) ?? { language, appCanFinish, tokens: [] };
    group.tokens.push(device.token);
    groups.set(key, group);
  }
  const data = { type: postReminderPushType, postId, userId, platforms: [...new Set(platforms)].join(',') };
  await Promise.allSettled([...groups.values()].map(async ({ language, appCanFinish, tokens }) => {
    const result = await pushSender.send({
      tokens, ...postReminderMessage(language, { platforms, appCanFinish }), data, androidPriority: 'high'
    });
    await Promise.allSettled((result?.invalidTokens ?? [])
      .filter((token) => tokens.includes(token))
      .map((token) => deviceTokenStore.unregister({ userId, token })));
  }));
};
