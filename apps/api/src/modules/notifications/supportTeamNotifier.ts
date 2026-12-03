import type { CapacityCheck } from '../capacity/capacityReport.js';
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

/** One capacity check that crossed a level (capacity/capacityReport.ts). */
export type CapacityAlertPush = Pick<CapacityCheck,
  'id' | 'kind' | 'platform' | 'provider' | 'plan' | 'value' | 'attempts' | 'watchAt' | 'problemAt'> & { level: 'WATCH' | 'PROBLEM' };

const capacityPlatformNames: Record<string, string> = {
  TIKTOK: 'TikTok', YOUTUBE_SHORTS: 'YouTube Shorts', INSTAGRAM_REELS: 'Instagram Reels', FACEBOOK_REELS: 'Facebook Reels', THREADS: 'Threads'
};
const capacityPlanNames: Record<string, string> = { STARTER: 'Starter', PRO: 'Pro', BUSINESS: 'Business' };
const numberLocales: Record<AppLanguage, string> = {
  en: 'en', th: 'th', vi: 'vi', tl: 'fil', ja: 'ja', es: 'es-419', pt: 'pt-BR'
};

type CapacityCopy = {
  level: Record<CapacityAlertPush['level'], string>;
  paidYouTube: string; freeYouTube: string; freeMonth: string;
  posts: (platform: string) => string; failures: (platform: string) => string; limit: (platform: string) => string;
  plan: (plan: string) => string;
  postsDetail: (value: string, watchAt: string, problemAt: string) => string;
  freeMonthDetail: (value: string, of: string) => string;
  failuresDetail: (value: string, attempts: string) => string;
  limitDetail: (value: string) => string;
  planDetail: (value: string, cap: string) => string;
  open: string;
  separator: string;
};

// Plain words for the team: which channel or plan crossed which level, with
// the number. Paid and free posting are named by plan, never by the
// publishing services behind them.
const capacityCopy: Record<AppLanguage, CapacityCopy> = {
  en: {
    level: { WATCH: 'PostDee watch', PROBLEM: 'PostDee problem' },
    paidYouTube: 'YouTube Shorts on paid plans', freeYouTube: 'YouTube Shorts on the free plan', freeMonth: 'Free plan posting this month',
    posts: p => `${p} posts`, failures: p => `${p} failures`, limit: p => `${p} limit reached`, plan: p => `${p} plan members`,
    postsDetail: (v, w, p) => `${v} posts in 24 hours (watch from ${w}, problem from ${p}).`,
    freeMonthDetail: (v, of) => `${v} of ${of} posts used since the 1st (UTC).`,
    failuresDetail: (v, a) => `${v} of ${a} posts failed in 24 hours.`,
    limitDetail: v => `${v} posts failed in 24 hours because a limit was reached.`,
    planDetail: (v, cap) => `${v} paying members, cap ${cap}.`,
    open: 'Open the admin console to check.', separator: ' '
  },
  th: {
    level: { WATCH: 'PostDee เฝ้าระวัง', PROBLEM: 'PostDee มีปัญหา' },
    paidYouTube: 'YouTube Shorts ของแพ็กเกจเสียเงิน', freeYouTube: 'YouTube Shorts ของแพ็กเกจฟรี', freeMonth: 'การโพสต์ของแพ็กเกจฟรีเดือนนี้',
    posts: p => `โพสต์ ${p}`, failures: p => `${p} ส่งไม่สำเร็จ`, limit: p => `${p} ติดลิมิต`, plan: p => `สมาชิกแพ็กเกจ ${p}`,
    postsDetail: (v, w, p) => `${v} โพสต์ใน 24 ชั่วโมง (เฝ้าระวังที่ ${w} มีปัญหาที่ ${p})`,
    freeMonthDetail: (v, of) => `ใช้ไป ${v} จาก ${of} โพสต์ ตั้งแต่วันที่ 1 (เวลา UTC)`,
    failuresDetail: (v, a) => `ส่งไม่สำเร็จ ${v} จาก ${a} โพสต์ใน 24 ชั่วโมง`,
    limitDetail: v => `ส่งไม่สำเร็จเพราะติดลิมิต ${v} โพสต์ใน 24 ชั่วโมง`,
    planDetail: (v, cap) => `สมาชิกที่จ่ายเงิน ${v} คน จากเพดาน ${cap} คน`,
    open: 'เปิดเว็บแอดมินเพื่อตรวจสอบ', separator: ' '
  },
  vi: {
    level: { WATCH: 'PostDee cần theo dõi', PROBLEM: 'PostDee có vấn đề' },
    paidYouTube: 'YouTube Shorts của gói trả phí', freeYouTube: 'YouTube Shorts của gói miễn phí', freeMonth: 'Lượt đăng của gói miễn phí tháng này',
    posts: p => `Bài đăng ${p}`, failures: p => `${p} đăng không thành công`, limit: p => `${p} chạm giới hạn`, plan: p => `Thành viên gói ${p}`,
    postsDetail: (v, w, p) => `${v} bài trong 24 giờ (theo dõi từ ${w}, có vấn đề từ ${p}).`,
    freeMonthDetail: (v, of) => `Đã dùng ${v} trên ${of} bài từ ngày 1 (giờ UTC).`,
    failuresDetail: (v, a) => `${v} trên ${a} bài đăng không thành công trong 24 giờ.`,
    limitDetail: v => `${v} bài đăng không thành công trong 24 giờ vì chạm giới hạn.`,
    planDetail: (v, cap) => `${v} thành viên trả phí, mức tối đa ${cap}.`,
    open: 'Mở trang quản trị để kiểm tra.', separator: ' '
  },
  tl: {
    level: { WATCH: 'PostDee bantayan', PROBLEM: 'PostDee may problema' },
    paidYouTube: 'YouTube Shorts ng mga bayad na plan', freeYouTube: 'YouTube Shorts ng libreng plan',
    freeMonth: 'Pag-post ng libreng plan ngayong buwan',
    posts: p => `Mga post sa ${p}`, failures: p => `Mga pumalyang post sa ${p}`, limit: p => `Naabot ang limit ng ${p}`,
    plan: p => `Mga member ng ${p} plan`,
    postsDetail: (v, w, p) => `${v} post sa loob ng 24 oras (bantayan mula ${w}, problema mula ${p}).`,
    freeMonthDetail: (v, of) => `Nagamit ang ${v} sa ${of} post mula noong ika-1 (oras sa UTC).`,
    failuresDetail: (v, a) => `${v} sa ${a} post ang pumalya sa loob ng 24 oras.`,
    limitDetail: v => `${v} post ang pumalya sa loob ng 24 oras dahil naabot ang limit.`,
    planDetail: (v, cap) => `${v} nagbabayad na member, ang cap ay ${cap}.`,
    open: 'Buksan ang admin console para tingnan.', separator: ' '
  },
  ja: {
    level: { WATCH: 'PostDee 要注意', PROBLEM: 'PostDee 問題あり' },
    paidYouTube: '有料プランのYouTube Shorts', freeYouTube: '無料プランのYouTube Shorts', freeMonth: '今月の無料プランの投稿',
    posts: p => `${p}の投稿`, failures: p => `${p}の送信失敗`, limit: p => `${p}の上限到達`, plan: p => `${p}プランの会員`,
    postsDetail: (v, w, p) => `24時間で${v}件（要注意は${w}件から、問題は${p}件から）。`,
    freeMonthDetail: (v, of) => `1日（UTC）から${of}件中${v}件を使用。`,
    failuresDetail: (v, a) => `24時間で${a}件中${v}件が送信失敗。`,
    limitDetail: v => `24時間で上限到達により${v}件が送信失敗。`,
    planDetail: (v, cap) => `有料会員${v}人、上限${cap}人。`,
    open: '管理コンソールを開いて確認してください。', separator: ''
  },
  es: {
    level: { WATCH: 'PostDee en observación', PROBLEM: 'PostDee con problema' },
    paidYouTube: 'YouTube Shorts de los planes de pago', freeYouTube: 'YouTube Shorts del plan gratuito',
    freeMonth: 'Publicaciones del plan gratuito este mes',
    posts: p => `Publicaciones en ${p}`, failures: p => `Publicaciones fallidas en ${p}`, limit: p => `${p} llegó a su límite`,
    plan: p => `Miembros del plan ${p}`,
    postsDetail: (v, w, p) => `${v} publicaciones en 24 horas (observación desde ${w}, problema desde ${p}).`,
    freeMonthDetail: (v, of) => `${v} de ${of} publicaciones usadas desde el día 1 (hora UTC).`,
    failuresDetail: (v, a) => `${v} de ${a} publicaciones fallaron en 24 horas.`,
    limitDetail: v => `${v} publicaciones fallaron en 24 horas porque se llegó a un límite.`,
    planDetail: (v, cap) => `${v} miembros que pagan, tope ${cap}.`,
    open: 'Abre la consola de administración para revisarlo.', separator: ' '
  },
  pt: {
    level: { WATCH: 'PostDee em observação', PROBLEM: 'PostDee com problema' },
    paidYouTube: 'YouTube Shorts dos planos pagos', freeYouTube: 'YouTube Shorts do plano gratuito',
    freeMonth: 'Posts do plano gratuito neste mês',
    posts: p => `Posts no ${p}`, failures: p => `Posts com falha no ${p}`, limit: p => `${p} atingiu o limite`,
    plan: p => `Membros do plano ${p}`,
    postsDetail: (v, w, p) => `${v} posts em 24 horas (observação a partir de ${w}, problema a partir de ${p}).`,
    freeMonthDetail: (v, of) => `${v} de ${of} posts usados desde o dia 1 (horário UTC).`,
    failuresDetail: (v, a) => `${v} de ${a} posts falharam em 24 horas.`,
    limitDetail: v => `${v} posts falharam em 24 horas porque um limite foi atingido.`,
    planDetail: (v, cap) => `${v} membros pagantes, limite ${cap}.`,
    open: 'Abra o painel de administração para verificar.', separator: ' '
  }
};

export const capacityAlertMessage = (language: AppLanguage, alert: CapacityAlertPush) => {
  const copy = capacityCopy[language];
  const format = new Intl.NumberFormat(numberLocales[language]);
  const n = (value: number | null) => format.format(value ?? 0);
  const platform = capacityPlatformNames[alert.platform ?? ''] ?? alert.platform ?? '';
  const plan = capacityPlanNames[alert.plan ?? ''] ?? alert.plan ?? '';
  const [subject, detail] = (() => {
    switch (alert.kind) {
      case 'POSTS':
        return [alert.provider === 'PAID' ? copy.paidYouTube : alert.provider === 'FREE' ? copy.freeYouTube : copy.posts(platform),
          copy.postsDetail(n(alert.value), n(alert.watchAt), n(alert.problemAt))];
      case 'FREE_CREDITS':
        return [copy.freeMonth, copy.freeMonthDetail(n(alert.value), n(alert.problemAt))];
      case 'FAILURES':
        return [copy.failures(platform), copy.failuresDetail(n(alert.value), n(alert.attempts))];
      case 'LIMIT_FAILURE':
        return [copy.limit(platform), copy.limitDetail(n(alert.value))];
      case 'PLAN_CAP':
        return [copy.plan(plan), copy.planDetail(n(alert.value), n(alert.problemAt))];
    }
  })();
  return { title: `${copy.level[alert.level]}: ${subject}`, body: `${detail}${copy.separator}${copy.open}` };
};

/**
 * Tells allowlisted administrators that a capacity check (posts per channel,
 * free-plan use, failures, limits, a capped plan) reached WATCH or PROBLEM.
 * No member or post appears. It keeps no memory: the monitor decides when to
 * push from the last push stored per check (AdminCapacityAlert). Best effort.
 */
export const createCapacityTeamNotifier = ({
  deviceTokenStore,
  adminUserIds,
  pushSender = createMockPushSender()
}: {
  deviceTokenStore: DeviceTokenStore;
  adminUserIds: string[];
  pushSender?: PushSender;
}) => async (alert: CapacityAlertPush) => {
  await Promise.allSettled([...new Set(adminUserIds)].map(async userId => {
    await sendLocalizedPush({
      userId,
      deviceTokenStore,
      pushSender,
      messageForLanguage: language => capacityAlertMessage(language, alert),
      data: { userId, type: 'team_capacity_alert', checkId: alert.id, level: alert.level }
    });
  }));
};
