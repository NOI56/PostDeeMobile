import { describe, expect, it } from 'vitest';
import { addHealthChecks, computeHealthReport, emptyHealthSnapshot, healthDuration, healthReportNotes, healthThresholds as t,
  type HealthCheck, type HealthPlatform, type HealthRawRow, type HealthSnapshot } from './adminHealth.js';

const asOf = new Date('2026-12-02T08:00:00.000Z');
const minute = 60_000; const hour = 60 * minute; const day = 24 * hour;
const ago = (ms: number) => new Date(asOf.getTime() - ms).toISOString();
const snap = (change: Partial<HealthSnapshot> = {}): HealthSnapshot => ({ ...emptyHealthSnapshot(asOf), ...change });
const check = (snapshot: HealthSnapshot, id: string) => computeHealthReport(snapshot).checks.find(c => c.id === id)!;
const row = (ms: number, extra: Partial<HealthRawRow> = {}): HealthRawRow => ({ at: ago(ms), userId: null, email: null, ...extra });
const posts = (ages: number[], platforms: HealthPlatform[] = ['TIKTOK']) => ({ count: ages.length,
  items: ages.slice(0, 10).map((ms, i) => ({ ...row(ms, { userId: `u${i}`, email: `u${i}@example.test` }), platforms })) });
const levels = (snapshot: HealthSnapshot) => Object.fromEntries(computeHealthReport(snapshot).checks.map(c => [c.id, c.level]));

describe('admin system health report', () => {
  it('reports an empty service as all OK with the checks in the fixed order', () => {
    const figures = computeHealthReport(snap());
    expect(figures.checks.map(c => c.id)).toEqual(['scheduled', 'publishing', 'failures', 'retrying', 'providerDeletes',
      'uploads', 'webhooks', 'support', 'media', 'accountDeletions']);
    expect(figures.overall).toEqual({ level: 'OK', watch: 0, problem: 0 });
    expect(figures.checks.every(c => c.level === 'OK' && c.items.length === 0 && c.title && c.value && c.detail)).toBe(true);
    expect(figures.checks.find(c => c.id === 'scheduled')!.value).toBe('ไม่มี');
    expect(figures.deliveries).toEqual([{ platform: 'ALL', published24h: 0, failed24h: 0, successPercent24h: null,
      published7d: 0, failed7d: 0, successPercent7d: null }]);
    expect(figures.failureReasons).toEqual([]);
    expect(figures.failureReasonsSampled).toBe(false);
    expect(figures.info).toEqual([
      expect.objectContaining({ title: 'กลุ่มบัญชีที่ระบบเตือนหรือถอดอัตโนมัติใน 7 วัน', value: 'เตือน 0 ครั้ง · ถอด 0 ครั้ง' }),
      expect.objectContaining({ title: 'การดึงสถิติโพสต์ครั้งล่าสุด', value: 'ไม่มีการดึงใน 30 วันที่ผ่านมา', at: null }),
      expect.objectContaining({ title: 'อัปโหลดใน 24 ชั่วโมง', value: 'สำเร็จ 0 จาก 0 ครั้ง' })]);
    expect(figures.info[0]).not.toHaveProperty('at');
    expect(figures.notes).toEqual([...healthReportNotes]);
    expect(figures.notes).toHaveLength(4);
    expect(JSON.stringify(figures)).not.toMatch(/NaN|Infinity|undefined|PostProxy|PostPeer/);
  });

  it('formats durations in minutes, hours and days', () => {
    expect(healthDuration(0)).toBe('ไม่ถึง 1 นาที');
    expect(healthDuration(59_999)).toBe('ไม่ถึง 1 นาที');
    expect(healthDuration(minute)).toBe('1 นาที');
    expect(healthDuration(59 * minute + 59_000)).toBe('59 นาที');
    expect(healthDuration(hour)).toBe('1 ชั่วโมง');
    expect(healthDuration(48 * hour - 1)).toBe('47 ชั่วโมง');
    expect(healthDuration(48 * hour)).toBe('2 วัน');
    expect(healthDuration(10 * day + 23 * hour)).toBe('10 วัน');
    expect(healthDuration(-5)).toBe('ไม่ถึง 1 นาที');
  });

  it('levels late scheduled posts by the oldest delay and the count', () => {
    expect(check(snap({ scheduled: posts([20 * minute]) }), 'scheduled').level).toBe('WATCH');
    expect(check(snap({ scheduled: posts([60 * minute]) }), 'scheduled').level).toBe('WATCH');
    expect(check(snap({ scheduled: posts([60 * minute + 1]) }), 'scheduled').level).toBe('PROBLEM');
    expect(check(snap({ scheduled: posts(Array(9).fill(11 * minute)) }), 'scheduled').level).toBe('WATCH');
    expect(check(snap({ scheduled: posts(Array(10).fill(11 * minute)) }), 'scheduled').level).toBe('PROBLEM');
    const late = check(snap({ scheduled: { count: 12, items: [
      { ...row(42 * minute, { userId: 'u1', email: 'u1@example.test' }), platforms: ['TIKTOK', 'INSTAGRAM_REELS'] },
      { ...row(3 * hour, { userId: 'u2', email: 'u2@example.test' }), platforms: ['YOUTUBE_SHORTS'] }] } }), 'scheduled');
    expect(late).toMatchObject({ level: 'PROBLEM', value: '12 โพสต์' });
    // Oldest first, whatever order the source used.
    expect(late.items).toEqual([
      { text: 'YouTube Shorts · ช้าไป 3 ชั่วโมง', at: ago(3 * hour), userId: 'u2', email: 'u2@example.test' },
      { text: 'TikTok, Instagram Reels · ช้าไป 42 นาที', at: ago(42 * minute), userId: 'u1', email: 'u1@example.test' }]);
    expect(late.detail).toContain('3 ชั่วโมง');
  });

  it('levels stuck publishing by 3 hours and 10 posts', () => {
    expect(check(snap({ publishing: posts([31 * minute]) }), 'publishing').level).toBe('WATCH');
    expect(check(snap({ publishing: posts([3 * hour]) }), 'publishing').level).toBe('WATCH');
    expect(check(snap({ publishing: posts([3 * hour + 1]) }), 'publishing').level).toBe('PROBLEM');
    expect(check(snap({ publishing: posts(Array(10).fill(31 * minute)) }), 'publishing').level).toBe('PROBLEM');
    expect(check(snap({ publishing: posts([45 * minute], ['THREADS']) }), 'publishing').items[0].text).toBe('Threads · ค้างมา 45 นาที');
  });

  it('levels the failure share only from 20 results on', () => {
    const results = (published: number, failed: number) => snap({ deliveries: [
      { platform: 'TIKTOK', published24h: published, failed24h: failed, published7d: published, failed7d: failed }] });
    expect(check(results(0, 19), 'failures')).toMatchObject({ level: 'OK', value: 'ไม่สำเร็จ 19 จาก 19 ครั้ง (100%)' });
    expect(check(results(0, 19), 'failures').detail).toContain('น้อยกว่า 20 ครั้ง');
    expect(check(results(19, 1), 'failures').level).toBe('OK');
    expect(check(results(19, 2), 'failures').level).toBe('OK');
    expect(check(results(18, 2), 'failures')).toMatchObject({ level: 'WATCH', value: 'ไม่สำเร็จ 2 จาก 20 ครั้ง (10%)' });
    expect(check(results(901, 99), 'failures').level).toBe('OK');
    expect(check(results(14, 6), 'failures').level).toBe('PROBLEM');
    expect(check(results(15, 6), 'failures').level).toBe('WATCH');
    expect(check(results(0, 0), 'failures')).toMatchObject({ level: 'OK', value: 'ไม่มีผลการส่ง' });
    // 29.9% stays WATCH; 30% is PROBLEM.
    expect(check(results(701, 299), 'failures').level).toBe('WATCH');
    expect(check(results(700, 300), 'failures').level).toBe('PROBLEM');
  });

  it('levels retrying rows by count and shows the attempts', () => {
    const retrying = (n: number) => ({ count: n, items: Array.from({ length: Math.min(n, 10) }, (_, i) =>
      ({ ...row(i * minute), platforms: ['FACEBOOK_REELS'] as HealthPlatform[], attempts: 4 })) });
    expect(check(snap({ retrying: retrying(1) }), 'retrying')).toMatchObject({ level: 'WATCH', value: '1 รายการ' });
    expect(check(snap({ retrying: retrying(19) }), 'retrying').level).toBe('WATCH');
    expect(check(snap({ retrying: retrying(20) }), 'retrying').level).toBe('PROBLEM');
    expect(check(snap({ retrying: retrying(1) }), 'retrying').items).toEqual([{ text: 'Facebook Reels · ลองส่งแล้ว 4 ครั้ง', at: ago(0) }]);
    expect(check(snap({ retrying: retrying(15) }), 'retrying').items).toHaveLength(10);
  });

  it('keeps provider deletes OK under 24 hours and a problem over 72', () => {
    const deletes = (n: number, ms: number) => snap({ providerDeletes: { count: n, oldest: ago(ms) } });
    expect(check(deletes(3, 24 * hour - 1), 'providerDeletes')).toMatchObject({ level: 'OK', value: '3 รายการ' });
    expect(check(deletes(1, 24 * hour), 'providerDeletes').level).toBe('WATCH');
    expect(check(deletes(1, 72 * hour), 'providerDeletes').level).toBe('WATCH');
    expect(check(deletes(1, 72 * hour + 1), 'providerDeletes').level).toBe('PROBLEM');
    expect(check(snap({ providerDeletes: { count: 0, oldest: null } }), 'providerDeletes').level).toBe('OK');
  });

  it('levels stuck uploads by count and words each stage', () => {
    const uploads = (n: number) => ({ count: n, items: Array.from({ length: Math.min(n, 10) }, (_, i) =>
      ({ ...row(2 * hour + i, { userId: 'u', email: 'u@example.test' }), stage: i % 2 ? 'COMPLETING' as const : 'UPLOADING' as const })) });
    expect(check(snap({ uploads: uploads(9) }), 'uploads').level).toBe('WATCH');
    expect(check(snap({ uploads: uploads(10) }), 'uploads').level).toBe('PROBLEM');
    const items = check(snap({ uploads: uploads(2) }), 'uploads').items;
    expect(items.map(i => i.text)).toEqual(['ค้างขั้นรวมไฟล์มา 2 ชั่วโมง', 'อัปโหลดไม่เสร็จ หมดเวลาไปแล้ว 2 ชั่วโมง']);
  });

  it('levels unprocessed webhooks by 2 hours and 20 deliveries', () => {
    const hooks = (n: number, ms: number) => snap({ webhooks: { count: n, oldest: ago(ms) } });
    expect(check(hooks(1, 11 * minute), 'webhooks').level).toBe('WATCH');
    expect(check(hooks(19, 2 * hour), 'webhooks').level).toBe('WATCH');
    expect(check(hooks(1, 2 * hour + 1), 'webhooks').level).toBe('PROBLEM');
    expect(check(hooks(20, 11 * minute), 'webhooks').level).toBe('PROBLEM');
  });

  it('keeps short support waits OK but still counts them', () => {
    const waits = (ms: number) => snap({ support: { count: 2, items: [row(ms, { userId: 'm', email: 'm@example.test' }), row(minute)] } });
    expect(check(waits(12 * hour - 1), 'support')).toMatchObject({ level: 'OK', value: '2 แชต' });
    expect(check(waits(12 * hour), 'support').level).toBe('WATCH');
    expect(check(waits(48 * hour), 'support').level).toBe('WATCH');
    expect(check(waits(48 * hour + 1), 'support').level).toBe('PROBLEM');
    expect(check(waits(5 * hour), 'support').items).toEqual([
      { text: 'รอมา 5 ชั่วโมง', at: ago(5 * hour), userId: 'm', email: 'm@example.test' }, { text: 'รอมา 1 นาที', at: ago(minute) }]);
  });

  it('levels overdue media deletion by the oldest and words cancelled posts apart', () => {
    const media = (ms: number) => snap({ media: { count: 2, items: [
      { ...row(ms, { userId: 'u', email: 'u@example.test' }), source: 'POST', platforms: ['TIKTOK'] },
      { ...row(25 * hour, { userId: 'u', email: 'u@example.test' }), source: 'CANCELLED_POST', platforms: [] }] } });
    expect(check(media(72 * hour), 'media').level).toBe('WATCH');
    expect(check(media(72 * hour + 1), 'media').level).toBe('PROBLEM');
    expect(check(media(3 * day), 'media').items.map(i => i.text)).toEqual(['TikTok · ครบกำหนดลบมาแล้ว 3 วัน',
      'ไฟล์ของโพสต์ที่ถูกยกเลิก · ครบกำหนดลบมาแล้ว 25 ชั่วโมง']);
  });

  it('levels unfinished account deletions by 24 hours and hides members that are gone', () => {
    const deletions = (ms: number) => snap({ accountDeletions: { count: 2, items: [
      { ...row(ms), source: 'ADMIN' }, { ...row(2 * hour, { userId: 'u', email: 'u@example.test' }), source: 'MEMBER' }] } });
    expect(check(deletions(24 * hour), 'accountDeletions')).toMatchObject({ level: 'WATCH', value: '2 บัญชี' });
    expect(check(deletions(24 * hour + 1), 'accountDeletions').level).toBe('PROBLEM');
    expect(check(deletions(30 * hour), 'accountDeletions').items).toEqual([
      { text: 'ผู้ดูแลสั่งลบ · ค้างมา 30 ชั่วโมง', at: ago(30 * hour) },
      { text: 'สมาชิกขอลบเอง · ค้างมา 2 ชั่วโมง', at: ago(2 * hour), userId: 'u', email: 'u@example.test' }]);
  });

  it('counts the worst level and how many checks are at each', () => {
    const snapshot = snap({ scheduled: posts([2 * hour]), support: posts([13 * hour]), uploads: { count: 1, items: [] },
      providerDeletes: { count: 1, oldest: ago(hour) } });
    expect(levels(snapshot)).toMatchObject({ scheduled: 'PROBLEM', support: 'WATCH', uploads: 'WATCH', providerDeletes: 'OK' });
    expect(computeHealthReport(snapshot).overall).toEqual({ level: 'PROBLEM', watch: 2, problem: 1 });
    expect(computeHealthReport(snap({ support: posts([13 * hour]) })).overall).toEqual({ level: 'WATCH', watch: 1, problem: 0 });
  });

  it('builds delivery rows with an ALL row first and platforms in a fixed order', () => {
    const figures = computeHealthReport(snap({ deliveries: [
      { platform: 'THREADS', published24h: 0, failed24h: 0, published7d: 2, failed7d: 1 },
      { platform: 'TIKTOK', published24h: 3, failed24h: 1, published7d: 9, failed7d: 1 },
      { platform: 'INSTAGRAM_REELS', published24h: 0, failed24h: 0, published7d: 0, failed7d: 0 }] }));
    expect(figures.deliveries).toEqual([
      { platform: 'ALL', published24h: 3, failed24h: 1, successPercent24h: 75, published7d: 11, failed7d: 2, successPercent7d: 84.6 },
      { platform: 'TIKTOK', published24h: 3, failed24h: 1, successPercent24h: 75, published7d: 9, failed7d: 1, successPercent7d: 90 },
      { platform: 'THREADS', published24h: 0, failed24h: 0, successPercent24h: null, published7d: 2, failed7d: 1, successPercent7d: 66.7 }]);
  });

  it('groups failure reasons through the console translation, top 5, and flags a sample', () => {
    const known = 'TikTok did not accept this post. Check the TikTok account and the video before trying again.';
    const messages = [...Array(4).fill(known), null, 'raw provider text', ...Array(3).fill('SOCIAL_ACCOUNT_RECONNECT_REQUIRED'),
      'Threads is not available yet', 'The video could not be processed for publishing. Export the video again before trying again.',
      'Publishing to this platform failed. Please try again later.'];
    const figures = computeHealthReport(snap({ failedMessages24h: messages,
      deliveries: [{ platform: 'TIKTOK', published24h: 0, failed24h: messages.length, published7d: 0, failed7d: messages.length }] }));
    expect(figures.failureReasons).toHaveLength(5);
    expect(figures.failureReasons.slice(0, 3)).toEqual([
      { reason: 'TikTok ไม่รับโพสต์ ตรวจบัญชี TikTok และคลิปก่อนลองใหม่', count: 4 },
      { reason: 'บัญชีนี้ต้องเชื่อมต่อใหม่ ยังไม่ได้ส่ง', count: 3 },
      { reason: 'ไม่มีสาเหตุที่ยืนยันได้จากข้อมูลที่บันทึก ตรวจผลในแอปและช่องทางก่อนส่งซ้ำ', count: 2 }]);
    expect(figures.failureReasons.slice(3).every(r => r.count === 1)).toBe(true);
    expect(JSON.stringify(figures.failureReasons)).not.toContain('raw provider text');
    expect(figures.failureReasonsSampled).toBe(false);
    const sampled = computeHealthReport(snap({ failedMessages24h: Array(t.failureSample).fill(null),
      deliveries: [{ platform: 'TIKTOK', published24h: 0, failed24h: 650, published7d: 0, failed7d: 650 }] }));
    expect(sampled.failureReasonsSampled).toBe(true);
    expect(sampled.failureReasons).toEqual([{ reason: 'ไม่มีสาเหตุที่ยืนยันได้จากข้อมูลที่บันทึก ตรวจผลในแอปและช่องทางก่อนส่งซ้ำ', count: 500 }]);
  });

  it('fills the info rows from the snapshot', () => {
    const figures = computeHealthReport(snap({ groupCleanup7d: { warned: 3, removed: 1 }, statsCheckedAt: ago(2 * hour),
      uploads24h: { completed: 7, total: 9 } }));
    expect(figures.info.map(i => [i.value, i.at])).toEqual([['เตือน 3 ครั้ง · ถอด 1 ครั้ง', undefined], ['ดึงล่าสุด', ago(2 * hour)],
      ['สำเร็จ 7 จาก 9 ครั้ง', undefined]]);
  });

  it('never names outside providers or uses English in its texts', () => {
    const everything = snap({ scheduled: posts([2 * hour]), publishing: posts([4 * hour]), retrying: { count: 1, items: [] },
      providerDeletes: { count: 1, oldest: ago(80 * hour) }, uploads: { count: 1, items: [] }, webhooks: { count: 1, oldest: ago(3 * hour) },
      support: posts([50 * hour]), media: { count: 1, items: [] }, accountDeletions: { count: 1, items: [] },
      deliveries: [{ platform: 'TIKTOK', published24h: 1, failed24h: 30, published7d: 1, failed7d: 30 }] });
    const figures = computeHealthReport(everything);
    expect(figures.checks.every((c: HealthCheck) => c.level !== 'OK')).toBe(true);
    const text = figures.checks.flatMap(c => [c.title, c.value, c.detail]).concat(figures.info.flatMap(i => [i.title, i.value, i.detail]));
    for (const line of text) expect(line).not.toMatch(/PostProxy|PostPeer|Cloudflare|R2|Firebase|Sentry|RevenueCat|Gemini|Dot\b/);
  });

  it('adds extra checks after the fixed ones and counts them in the overall level', () => {
    const base = computeHealthReport(snap({ support: posts([13 * hour]) }));
    expect(addHealthChecks(base, [])).toEqual(base);
    const extra: HealthCheck[] = [{ id: 'capacity:a', title: 'ก', level: 'PROBLEM', value: '1', detail: 'd', items: [] },
      { id: 'capacity:b', title: 'ข', level: 'WATCH', value: '2', detail: 'd', items: [] }];
    const figures = addHealthChecks(base, extra);
    expect(figures.checks.map(c => c.id).slice(-2)).toEqual(['capacity:a', 'capacity:b']);
    expect(figures.checks).toHaveLength(12);
    expect(figures.overall).toEqual({ level: 'PROBLEM', watch: 2, problem: 1 });
    expect(base.checks).toHaveLength(10);
  });

  it('rejects a snapshot without a valid asOf', () => {
    expect(() => computeHealthReport({ ...snap(), asOf: 'not a time' })).toThrow();
  });
});
