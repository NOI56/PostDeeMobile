// System health for the admin console (owner and viewer). Pure: the raw facts
// read from PostDee's own database (adminHealthStore.ts) become checks with a
// level and plain Thai text, so the page stays generic. No clock: every age is
// measured from the snapshot's asOf. Routes live in adminHealthRoutes.ts.
import { adminPublishFailure } from './adminPublishFailure.js';

export type HealthLevel = 'OK' | 'WATCH' | 'PROBLEM';
export type HealthItem = { text: string; at: string | null; userId?: string; email?: string };
export type HealthCheck = { id: string; title: string; level: HealthLevel;
  value: string;
  detail: string;
  items: HealthItem[] };
export type HealthDeliveryRow = { platform: string; published24h: number; failed24h: number; successPercent24h: number | null;
  published7d: number; failed7d: number; successPercent7d: number | null };
export type HealthInfo = { title: string; value: string; detail: string; at?: string | null };
export type HealthFigures = {
  overall: { level: HealthLevel; watch: number; problem: number };
  checks: HealthCheck[];
  deliveries: HealthDeliveryRow[];
  failureReasons: { reason: string; count: number }[];
  failureReasonsSampled: boolean;
  info: HealthInfo[];
  notes: string[];
};

export const healthPlatforms = ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS', 'THREADS',
  'SHOPEE_VIDEO', 'LAZADA_VIDEO'] as const;
export type HealthPlatform = typeof healthPlatforms[number];
const platformLabels: Record<HealthPlatform, string> = { TIKTOK: 'TikTok', YOUTUBE_SHORTS: 'YouTube Shorts',
  INSTAGRAM_REELS: 'Instagram Reels', FACEBOOK_REELS: 'Facebook Reels', THREADS: 'Threads',
  SHOPEE_VIDEO: 'Shopee Video', LAZADA_VIDEO: 'Lazada Video' };

// Raw snapshot from the store. Every list holds the total count and at most
// healthThresholds.items rows, oldest `at` first; `at` is the ISO time the row
// has been waiting since. userId/email are null when the row has no member
// that still exists.
export type HealthRawRow = { at: string; userId: string | null; email: string | null };
export type HealthRawList<T = object> = { count: number; items: (HealthRawRow & T)[] };
export type HealthUploadStage = 'UPLOADING' | 'COMPLETING';
export type HealthDeletionSource = 'ADMIN' | 'MEMBER';
export type HealthMediaSource = 'POST' | 'CANCELLED_POST';
export type HealthSnapshot = {
  asOf: string;
  /** Posts past their time and not yet sent: in-process QUEUED posts and provider outbox rows not yet accepted. */
  scheduled: HealthRawList<{ platforms: HealthPlatform[] }>;
  /** In-process posts stuck PUBLISHING and provider-accepted rows still without a result. */
  publishing: HealthRawList<{ platforms: HealthPlatform[] }>;
  /** Outbox rows not yet accepted after healthThresholds.retryingAttempts create attempts, one row per platform. */
  retrying: HealthRawList<{ platforms: HealthPlatform[]; attempts: number }>;
  providerDeletes: { count: number; oldest: string | null };
  uploads: HealthRawList<{ stage: HealthUploadStage }>;
  /** Webhook deliveries of the last 24 hours not processed 10 minutes after receipt. */
  webhooks: { count: number; oldest: string | null };
  support: HealthRawList;
  media: HealthRawList<{ source: HealthMediaSource; platforms: HealthPlatform[] }>;
  accountDeletions: HealthRawList<{ source: HealthDeletionSource }>;
  /** Final results by platform; only platforms with at least one row in the last 7 days. */
  deliveries: { platform: HealthPlatform; published24h: number; failed24h: number; published7d: number; failed7d: number }[];
  /** errorMessage of the newest FAILED rows of the last 24 hours, at most healthThresholds.failureSample. */
  failedMessages24h: (string | null)[];
  groupCleanup7d: { warned: number; removed: number };
  /** Latest stats check within healthThresholds.statsLookbackMs, or null. */
  statsCheckedAt: string | null;
  uploads24h: { completed: number; total: number };
};

const minute = 60_000;
const hour = 60 * minute;
const day = 24 * hour;
// Detection rules (used by the store) and level rules (used here). "More
// than" and "over" are strict; "or more" includes the bound.
export const healthThresholds = Object.freeze({
  items: 10,
  scheduledLateMs: 10 * minute, scheduledProblemLateMs: 60 * minute, scheduledProblemCount: 10,
  publishingStuckMs: 30 * minute, publishingProblemMs: 3 * hour, publishingProblemCount: 10,
  failuresMinResults: 20, failuresWatchPercent: 10, failuresProblemPercent: 30,
  retryingAttempts: 3, retryingProblemCount: 20,
  providerDeletesWatchMs: 24 * hour, providerDeletesProblemMs: 72 * hour,
  uploadsExpiredMs: hour, uploadsCompletingMs: 15 * minute, uploadsProblemCount: 10,
  webhooksDelayMs: 10 * minute, webhooksLookbackMs: 24 * hour, webhooksProblemMs: 2 * hour, webhooksProblemCount: 20,
  supportWatchMs: 12 * hour, supportProblemMs: 48 * hour,
  mediaOverdueMs: 24 * hour, mediaProblemMs: 72 * hour,
  accountDeletionMs: hour, accountDeletionProblemMs: 24 * hour,
  failureSample: 500, failureReasons: 5, statsLookbackMs: 30 * day, statsPublishedLookbackMs: 60 * day,
  cleanupLookbackMs: 7 * day, deliveriesShortMs: day, deliveriesLongMs: 7 * day
});
const t = healthThresholds;

export const healthReportNotes: readonly string[] = Object.freeze([
  'หน้านี้อ่านจากข้อมูลที่บันทึกในระบบของ PostDee เท่านั้น ไม่ได้ตรวจผู้ให้บริการภายนอกแบบสด',
  'ความล้มเหลวของ AI แคปชันและการส่งแจ้งเตือนยังไม่ถูกบันทึกในฐานข้อมูล ต้องดูจากระบบเก็บข้อผิดพลาด',
  'ผลการส่งนับจากผลสุดท้ายของแต่ละช่องทางที่อัปเดตในช่วงเวลานั้น โพสต์ที่ส่งถึงช่องทางรวมการส่งเป็นร่างด้วย',
  'เกณฑ์ "ควรดู" และ "มีปัญหา" เป็นเกณฑ์เริ่มต้นที่ตั้งไว้ในระบบ'
]);

/** Under 60 minutes in minutes, under 48 hours in hours, otherwise in days (rounded down). */
export const healthDuration = (ms: number) => {
  const minutes = Math.floor(Math.max(0, ms) / minute);
  if (minutes < 1) return 'ไม่ถึง 1 นาที';
  if (minutes < 60) return `${minutes} นาที`;
  const hours = Math.floor(minutes / 60);
  return hours < 48 ? `${hours} ชั่วโมง` : `${Math.floor(hours / 24)} วัน`;
};
export const healthPlatformLabel = (platform: HealthPlatform) => platformLabels[platform];
const percent = (part: number, whole: number) => whole > 0 ? Math.round(part / whole * 1000) / 10 : null;
const levelRank: Record<HealthLevel, number> = { OK: 0, WATCH: 1, PROBLEM: 2 };

const sorted = <T extends object>(list: HealthRawList<T>): (HealthRawRow & T)[] =>
  [...list.items].sort((a, b) => Date.parse(a.at) - Date.parse(b.at)).slice(0, t.items);
const item = (row: HealthRawRow, text: string): HealthItem => ({ text, at: row.at,
  ...(row.userId ? { userId: row.userId, ...(row.email ? { email: row.email } : {}) } : {}) });
const withPlatforms = (platforms: HealthPlatform[], text: string) =>
  platforms.length ? `${platforms.map(healthPlatformLabel).join(', ')} · ${text}` : text;

export const computeHealthReport = (snapshot: HealthSnapshot): HealthFigures => {
  const asOfMs = Date.parse(snapshot.asOf);
  if (!Number.isFinite(asOfMs)) throw new Error('Health snapshot has no valid asOf');
  const age = (at: string | null | undefined) => at ? Math.max(0, asOfMs - Date.parse(at)) : 0;
  const oldestOf = (rows: HealthRawRow[]) => age(rows[0]?.at);

  const checks: HealthCheck[] = [];
  const add = (check: HealthCheck) => { checks.push(check); };

  // scheduled
  {
    const rows = sorted(snapshot.scheduled); const n = snapshot.scheduled.count; const oldest = oldestOf(rows);
    const level: HealthLevel = n === 0 ? 'OK'
      : oldest > t.scheduledProblemLateMs || n >= t.scheduledProblemCount ? 'PROBLEM' : 'WATCH';
    add({ id: 'scheduled', title: 'โพสต์ที่เลยเวลาแล้วยังไม่ถูกส่ง', level, value: n ? `${n} โพสต์` : 'ไม่มี',
      detail: n === 0 ? 'ไม่มีโพสต์ที่เลยเวลาโพสต์มาเกิน 10 นาทีแล้วยังไม่ได้ส่งออกไป'
        : `มีโพสต์ที่เลยเวลาโพสต์มาเกิน 10 นาทีแต่ยังไม่ได้ส่งออกไป อันที่ช้าที่สุดช้าไป ${healthDuration(oldest)} ` +
          'ตรวจว่าผู้ให้บริการโพสต์รับงานได้ตามปกติ ระบบจะลองส่งเองต่อไป และจะเลิกส่งพร้อมแจ้งสมาชิกเมื่อเลยเวลาไป 24 ชั่วโมง',
      items: rows.map(r => item(r, withPlatforms(r.platforms, `ช้าไป ${healthDuration(age(r.at))}`))) });
  }
  // publishing
  {
    const rows = sorted(snapshot.publishing); const n = snapshot.publishing.count; const oldest = oldestOf(rows);
    const level: HealthLevel = n === 0 ? 'OK'
      : oldest > t.publishingProblemMs || n >= t.publishingProblemCount ? 'PROBLEM' : 'WATCH';
    add({ id: 'publishing', title: 'โพสต์ที่ค้างสถานะกำลังส่ง', level, value: n ? `${n} โพสต์` : 'ไม่มี',
      detail: n === 0 ? 'ไม่มีโพสต์ที่ส่งออกไปแล้วแต่ยังไม่รู้ผลเกิน 30 นาที'
        : `มีโพสต์ที่ส่งออกไปแล้วแต่ยังไม่รู้ผลเกิน 30 นาที นานที่สุด ${healthDuration(oldest)} ` +
          'ระบบยังตรวจผลเองเป็นระยะ ถ้าค้างนาน ให้ตรวจโพสต์บนช่องทางก่อนให้สมาชิกส่งซ้ำ',
      items: rows.map(r => item(r, withPlatforms(r.platforms, `ค้างมา ${healthDuration(age(r.at))}`))) });
  }
  // failures
  const all24 = snapshot.deliveries.reduce((sum, d) => ({ published: sum.published + d.published24h, failed: sum.failed + d.failed24h }),
    { published: 0, failed: 0 });
  {
    const total = all24.published + all24.failed;
    const share = total > 0 ? all24.failed / total * 100 : 0;
    const shown = percent(all24.failed, total) ?? 0;
    const small = total < t.failuresMinResults;
    const level: HealthLevel = small ? 'OK' : share >= t.failuresProblemPercent ? 'PROBLEM' : share >= t.failuresWatchPercent ? 'WATCH' : 'OK';
    add({ id: 'failures', title: 'อัตราส่งไม่สำเร็จใน 24 ชั่วโมง', level,
      value: total === 0 ? 'ไม่มีผลการส่ง' : `ไม่สำเร็จ ${all24.failed} จาก ${total} ครั้ง (${shown}%)`,
      detail: small ? `มีผลการส่งใน 24 ชั่วโมงน้อยกว่า ${t.failuresMinResults} ครั้ง ตัวอย่างยังน้อยเกินกว่าจะสรุปอัตราได้`
        : level === 'OK' ? `ส่งไม่สำเร็จน้อยกว่า ${t.failuresWatchPercent}% ของผลการส่งทั้งหมด`
          : `ส่งไม่สำเร็จตั้งแต่ ${level === 'PROBLEM' ? t.failuresProblemPercent : t.failuresWatchPercent}% ขึ้นไป ` +
            'ดูช่องทางและสาเหตุที่ไม่สำเร็จบ่อยในตารางด้านล่าง',
      items: [] });
  }
  // retrying
  {
    const rows = sorted(snapshot.retrying); const n = snapshot.retrying.count;
    const level: HealthLevel = n === 0 ? 'OK' : n >= t.retryingProblemCount ? 'PROBLEM' : 'WATCH';
    add({ id: 'retrying', title: 'โพสต์ที่ระบบกำลังลองส่งซ้ำ', level, value: n ? `${n} รายการ` : 'ไม่มี',
      detail: n === 0 ? `ไม่มีโพสต์ที่ผู้ให้บริการโพสต์ยังไม่รับหลังลองส่ง ${t.retryingAttempts} ครั้งขึ้นไป`
        : `ผู้ให้บริการโพสต์ยังไม่รับโพสต์เหล่านี้หลังลองส่งไปแล้ว ${t.retryingAttempts} ครั้งขึ้นไป ระบบลองซ้ำเองทุกไม่กี่นาที ` +
          'ถ้ามีหลายรายการพร้อมกัน ให้ตรวจสถานะและการชำระเงินกับผู้ให้บริการโพสต์',
      items: rows.map(r => item(r, withPlatforms(r.platforms, `ลองส่งแล้ว ${r.attempts} ครั้ง`))) });
  }
  // providerDeletes
  {
    const n = snapshot.providerDeletes.count; const oldest = n ? age(snapshot.providerDeletes.oldest) : 0;
    const level: HealthLevel = n === 0 || oldest < t.providerDeletesWatchMs ? 'OK'
      : oldest > t.providerDeletesProblemMs ? 'PROBLEM' : 'WATCH';
    add({ id: 'providerDeletes', title: 'คำสั่งลบโพสต์ที่ยังค้าง', level, value: n ? `${n} รายการ` : 'ไม่มี',
      detail: n === 0 ? 'ไม่มีคำสั่งลบโพสต์ที่ผู้ให้บริการโพสต์ค้างอยู่'
        : level === 'OK' ? `มีคำสั่งลบโพสต์ที่ผู้ให้บริการโพสต์ ระบบกำลังลองลบเองอยู่ (นานสุด ${healthDuration(oldest)})`
          : `มีคำสั่งลบโพสต์ที่ผู้ให้บริการโพสต์ค้างเกิน 24 ชั่วโมง นานสุด ${healthDuration(oldest)} ระบบยังลองลบเองทุกชั่วโมง ` +
            'ถ้ายังค้าง ให้ตรวจว่าโพสต์ที่ยกเลิกแล้วไม่ถูกเผยแพร่',
      items: [] });
  }
  // uploads
  {
    const rows = sorted(snapshot.uploads); const n = snapshot.uploads.count;
    const level: HealthLevel = n === 0 ? 'OK' : n >= t.uploadsProblemCount ? 'PROBLEM' : 'WATCH';
    add({ id: 'uploads', title: 'การอัปโหลดที่ค้าง', level, value: n ? `${n} รายการ` : 'ไม่มี',
      detail: n === 0 ? 'ไม่มีการอัปโหลดที่ค้าง'
        : 'มีการอัปโหลดที่หมดเวลาเกิน 1 ชั่วโมงแล้วยังไม่ถูกเก็บกวาด หรือค้างขั้นรวมไฟล์เกิน 15 นาที ' +
          'ปกติระบบเก็บกวาดเองทุก 10 นาที ถ้ายังค้าง ให้ตรวจที่เก็บไฟล์วิดีโอและระบบเก็บข้อผิดพลาด',
      items: rows.map(r => item(r, r.stage === 'UPLOADING'
        ? `อัปโหลดไม่เสร็จ หมดเวลาไปแล้ว ${healthDuration(age(r.at))}` : `ค้างขั้นรวมไฟล์มา ${healthDuration(age(r.at))}`)) });
  }
  // webhooks
  {
    const n = snapshot.webhooks.count; const oldest = n ? age(snapshot.webhooks.oldest) : 0;
    const level: HealthLevel = n === 0 ? 'OK'
      : oldest > t.webhooksProblemMs || n >= t.webhooksProblemCount ? 'PROBLEM' : 'WATCH';
    add({ id: 'webhooks', title: 'การแจ้งผลจากผู้ให้บริการที่ยังไม่ถูกประมวลผล', level, value: n ? `${n} รายการ` : 'ไม่มี',
      detail: n === 0 ? 'ไม่มีการแจ้งผลจากผู้ให้บริการโพสต์ใน 24 ชั่วโมงที่ผ่านมาที่ค้างเกิน 10 นาที'
        : `มีการแจ้งผลจากผู้ให้บริการโพสต์ใน 24 ชั่วโมงที่ผ่านมาที่ประมวลผลไม่สำเร็จ นานสุด ${healthDuration(oldest)} ` +
          'ผู้ให้บริการจะส่งซ้ำเอง และระบบยังตรวจผลโพสต์เองทุกไม่กี่นาที ถ้าค้างนาน ให้ดูระบบเก็บข้อผิดพลาด',
      items: [] });
  }
  // support
  {
    const rows = sorted(snapshot.support); const n = snapshot.support.count; const oldest = oldestOf(rows);
    const level: HealthLevel = n === 0 || oldest < t.supportWatchMs ? 'OK' : oldest > t.supportProblemMs ? 'PROBLEM' : 'WATCH';
    add({ id: 'support', title: 'แชตช่วยเหลือที่รอทีมตอบ', level, value: n ? `${n} แชต` : 'ไม่มี',
      detail: n === 0 ? 'ไม่มีแชตที่รอทีมตอบ'
        : level === 'OK' ? `มีแชตที่รอทีมตอบ รอนานสุด ${healthDuration(oldest)} ตอบได้ที่หน้าแชตช่วยเหลือ`
          : `มีแชตที่รอทีมตอบเกิน ${level === 'PROBLEM' ? '48' : '12'} ชั่วโมง รอนานสุด ${healthDuration(oldest)} ตอบได้ที่หน้าแชตช่วยเหลือ`,
      items: rows.map(r => item(r, `รอมา ${healthDuration(age(r.at))}`)) });
  }
  // media
  {
    const rows = sorted(snapshot.media); const n = snapshot.media.count; const oldest = oldestOf(rows);
    const level: HealthLevel = n === 0 ? 'OK' : oldest > t.mediaProblemMs ? 'PROBLEM' : 'WATCH';
    add({ id: 'media', title: 'ไฟล์วิดีโอที่ครบกำหนดลบแต่ยังลบไม่เสร็จ', level, value: n ? `${n} รายการ` : 'ไม่มี',
      detail: n === 0 ? 'ไม่มีไฟล์วิดีโอที่ครบกำหนดลบเกิน 24 ชั่วโมงแล้วยังลบไม่เสร็จ'
        : `มีไฟล์วิดีโอที่ครบกำหนดลบเกิน 24 ชั่วโมงแล้วแต่ยังลบออกจากที่เก็บไฟล์ไม่สำเร็จ นานสุด ${healthDuration(oldest)} ` +
          'ระบบลองลบซ้ำเองทุก 30 นาที ถ้ายังค้าง ให้ตรวจสถานะและสิทธิ์ของที่เก็บไฟล์วิดีโอ',
      items: rows.map(r => item(r, r.source === 'CANCELLED_POST'
        ? `ไฟล์ของโพสต์ที่ถูกยกเลิก · ครบกำหนดลบมาแล้ว ${healthDuration(age(r.at))}`
        : withPlatforms(r.platforms, `ครบกำหนดลบมาแล้ว ${healthDuration(age(r.at))}`))) });
  }
  // accountDeletions
  {
    const rows = sorted(snapshot.accountDeletions); const n = snapshot.accountDeletions.count; const oldest = oldestOf(rows);
    const level: HealthLevel = n === 0 ? 'OK' : oldest > t.accountDeletionProblemMs ? 'PROBLEM' : 'WATCH';
    add({ id: 'accountDeletions', title: 'การลบบัญชีที่ยังไม่เสร็จ', level, value: n ? `${n} บัญชี` : 'ไม่มี',
      detail: n === 0 ? 'ไม่มีการลบบัญชีที่เริ่มแล้วเกิน 1 ชั่วโมงแต่ยังไม่เสร็จ'
        : `มีการลบบัญชีที่เริ่มแล้วเกิน 1 ชั่วโมงแต่ยังไม่เสร็จ นานสุด ${healthDuration(oldest)} บัญชีเหล่านี้ถูกล็อกไว้และอาจยังมีข้อมูลเหลือ ` +
          'ให้สั่งลบซ้ำจากประวัติการลบบัญชี หรือแจ้งสมาชิกให้ลองลบบัญชีอีกครั้ง',
      items: rows.map(r => item(r, `${r.source === 'ADMIN' ? 'ผู้ดูแลสั่งลบ' : 'สมาชิกขอลบเอง'} · ค้างมา ${healthDuration(age(r.at))}`)) });
  }

  const deliveryRow = (platform: string, d: { published24h: number; failed24h: number; published7d: number; failed7d: number }): HealthDeliveryRow => ({
    platform, published24h: d.published24h, failed24h: d.failed24h, successPercent24h: percent(d.published24h, d.published24h + d.failed24h),
    published7d: d.published7d, failed7d: d.failed7d, successPercent7d: percent(d.published7d, d.published7d + d.failed7d) });
  const byPlatform = healthPlatforms.flatMap(platform => {
    const rows = snapshot.deliveries.filter(d => d.platform === platform);
    if (!rows.length) return [];
    const sum = rows.reduce((s, d) => ({ published24h: s.published24h + d.published24h, failed24h: s.failed24h + d.failed24h,
      published7d: s.published7d + d.published7d, failed7d: s.failed7d + d.failed7d }), { published24h: 0, failed24h: 0, published7d: 0, failed7d: 0 });
    return sum.published7d + sum.failed7d > 0 ? [deliveryRow(platform, sum)] : [];
  });
  const total = byPlatform.reduce((s, d) => ({ published24h: s.published24h + d.published24h, failed24h: s.failed24h + d.failed24h,
    published7d: s.published7d + d.published7d, failed7d: s.failed7d + d.failed7d }), { published24h: 0, failed24h: 0, published7d: 0, failed7d: 0 });

  const reasons = new Map<string, number>();
  const sample = snapshot.failedMessages24h.slice(0, t.failureSample);
  for (const message of sample) {
    const reason = adminPublishFailure(message);
    reasons.set(reason, (reasons.get(reason) ?? 0) + 1);
  }
  const failureReasons = [...reasons.entries()].map(([reason, count]) => ({ reason, count }))
    .sort((a, b) => b.count - a.count || (a.reason < b.reason ? -1 : a.reason > b.reason ? 1 : 0)).slice(0, t.failureReasons);

  const info: HealthInfo[] = [
    { title: 'กลุ่มบัญชีที่ระบบเตือนหรือถอดอัตโนมัติใน 7 วัน',
      value: `เตือน ${snapshot.groupCleanup7d.warned} ครั้ง · ถอด ${snapshot.groupCleanup7d.removed} ครั้ง`,
      detail: 'นับจากบันทึกการเตือนและการถอดกลุ่มบัญชีอัตโนมัติ เมื่อชุดบัญชีถูกล็อก ไม่ได้ใช้งาน หรือการเชื่อมต่อมีปัญหา ดูรายละเอียดรายสมาชิกได้ที่หน้าสมาชิก' },
    snapshot.statsCheckedAt
      ? { title: 'การดึงสถิติโพสต์ครั้งล่าสุด', value: 'ดึงล่าสุด', at: snapshot.statsCheckedAt,
        detail: 'ระบบดึงยอดดู ยอดถูกใจ ความคิดเห็น และการแชร์ของโพสต์ที่ส่งผ่านผู้ให้บริการโพสต์ของแพ็กเกจที่จ่ายเงินเป็นระยะ ภายใน 30 วันหลังเผยแพร่' }
      : { title: 'การดึงสถิติโพสต์ครั้งล่าสุด', value: 'ไม่มีการดึงใน 30 วันที่ผ่านมา', at: null,
        detail: 'ยังไม่มีการดึงสถิติโพสต์ใน 30 วันที่ผ่านมา ถ้าเปิดการดึงสถิติไว้และมีโพสต์ของแพ็กเกจที่จ่ายเงิน ควรตรวจระบบดึงสถิติ' },
    { title: 'อัปโหลดใน 24 ชั่วโมง', value: `สำเร็จ ${snapshot.uploads24h.completed} จาก ${snapshot.uploads24h.total} ครั้ง`,
      detail: 'นับการเริ่มอัปโหลดคลิปใน 24 ชั่วโมงที่ผ่านมา รายการที่ยังไม่สำเร็จรวมการอัปโหลดที่สมาชิกยกเลิกเองและที่ยังอัปโหลดอยู่' }
  ];

  const problem = checks.filter(c => c.level === 'PROBLEM').length;
  const watch = checks.filter(c => c.level === 'WATCH').length;
  const level = checks.reduce<HealthLevel>((worst, c) => levelRank[c.level] > levelRank[worst] ? c.level : worst, 'OK');
  return {
    overall: { level, watch, problem },
    checks,
    deliveries: [deliveryRow('ALL', total), ...byPlatform],
    failureReasons,
    failureReasonsSampled: all24.failed > sample.length,
    info,
    notes: [...healthReportNotes]
  };
};

/** Appends checks built elsewhere (the capacity rows) after the fixed ones and recounts the overall level. */
export const addHealthChecks = (figures: HealthFigures, extra: HealthCheck[]): HealthFigures => {
  if (!extra.length) return figures;
  const checks = [...figures.checks, ...extra];
  const level = checks.reduce<HealthLevel>((worst, c) => levelRank[c.level] > levelRank[worst] ? c.level : worst, 'OK');
  return { ...figures, checks,
    overall: { level, watch: checks.filter(c => c.level === 'WATCH').length, problem: checks.filter(c => c.level === 'PROBLEM').length } };
};

/** A snapshot with nothing in it, for a server without a database. */
export const emptyHealthSnapshot = (asOf: Date): HealthSnapshot => ({
  asOf: asOf.toISOString(),
  scheduled: { count: 0, items: [] }, publishing: { count: 0, items: [] }, retrying: { count: 0, items: [] },
  providerDeletes: { count: 0, oldest: null }, uploads: { count: 0, items: [] }, webhooks: { count: 0, oldest: null },
  support: { count: 0, items: [] }, media: { count: 0, items: [] }, accountDeletions: { count: 0, items: [] },
  deliveries: [], failedMessages24h: [], groupCleanup7d: { warned: 0, removed: 0 }, statsCheckedAt: null,
  uploads24h: { completed: 0, total: 0 }
});
