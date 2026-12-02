import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { deferred, flush, openAdminBrowser, reply, type AdminBrowser, type AdminReply, type AdminRequest, type TestElement } from './adminBrowserHarness.mjs';

// The "การเติบโต" page (web/admin-growth.js) run against fixture responses in the
// shape of POST /admin/api/growth/report (spec Feature C).
const GROWTH_NOTES = [
  'วันและสัปดาห์นับตามเวลา UTC (เวลาไทยเร็วกว่า 7 ชั่วโมง) วันและสัปดาห์ล่าสุดยังไม่ครบ',
  'ผู้ใช้งานนับจากครั้งล่าสุดที่สมาชิกใช้แอปขณะเข้าสู่ระบบ ซึ่งระบบจดไว้วันละครั้ง จึงยังดูย้อนหลังเป็นรายวันไม่ได้ และสมาชิกที่ไม่ได้ใช้แอปเลยตั้งแต่เริ่มจดจะไม่ถูกนับ',
  'ขั้นตอนการเริ่มใช้งานนับจากสถานะปัจจุบันของสมาชิก ไม่ได้เรียงตามลำดับเวลา',
  'โพสต์ที่ส่งถึงช่องทางรวมการส่งเป็นร่างด้วย',
  'อุปกรณ์และภาษานับเฉพาะสมาชิกที่เปิดรับการแจ้งเตือนในแอป'
];
type Day = { day: string; signups: number; posts: number; deliveries: number; captions: number };
const KEYS = ['signups', 'posts', 'deliveries', 'captions'] as const;
// `days` UTC days ending with 2026-12-03 (the day of asOf). Every fifth day is all zeros.
const growthSeries = (days: 30 | 90): Day[] => Array.from({ length: days }, (_, index) => {
  const day = new Date(Date.UTC(2026, 11, 3 - (days - 1 - index))).toISOString().slice(0, 10);
  return index % 5 === 0 ? { day, signups: 0, posts: 0, deliveries: 0, captions: 0 }
    : { day, signups: (index % 7) + 1, posts: (index % 4) * 3, deliveries: (index % 4) * 2, captions: index % 9 };
});
/** A full sample of POST /admin/api/growth/report for `days` (also used by the local preview). */
const growthSampleResponse = (days: 30 | 90) => {
  const series = growthSeries(days);
  const sum = (key: typeof KEYS[number]) => series.reduce((total, row) => total + row[key], 0);
  const peak = (key: typeof KEYS[number]) => Math.max(0, ...series.map(row => row[key]));
  return {
    asOf: '2026-12-03T07:59:30.000Z', checkedAt: '2026-12-03T08:00:00.000Z', days,
    totals: { signedUp: 1200, ageConfirmed: 1100, connected: 640, posted: 420, delivered: 380, paying: 12, onTrial: 4 },
    signups: { last7: 15, previous7: 12, last30: 60, previous30: 75, change7: 3, change7Percent: 25, change30: -15, change30Percent: -20 },
    active: { last24Hours: 90, last7Days: 300, last30Days: 520, tracked: 900, last7DaysPercent: 25, last30DaysPercent: 43.33333333333333 },
    series,
    seriesTotals: { signups: sum('signups'), posts: sum('posts'), deliveries: sum('deliveries'), captions: sum('captions') },
    seriesPeaks: { signups: peak('signups'), posts: peak('posts'), deliveries: peak('deliveries'), captions: peak('captions') },
    funnel: [
      { step: 'signedUp', cohort: 60, cohortPercent: 100, all: 1200, allPercent: 100 },
      { step: 'ageConfirmed', cohort: 55, cohortPercent: 91.66666666666666, all: 1100, allPercent: 91.66666666666666 },
      { step: 'connected', cohort: 30, cohortPercent: 50, all: 640, allPercent: 53.333333333333336 },
      { step: 'posted', cohort: 20, cohortPercent: 33.33333333333333, all: 420, allPercent: 35 },
      { step: 'delivered', cohort: 18, cohortPercent: 30, all: 380, allPercent: 31.666666666666664 },
      { step: 'paying', cohort: 2, cohortPercent: 3.3333333333333335, all: 12, allPercent: 1 }
    ],
    weeks: ['2026-10-12', '2026-10-19', '2026-10-26', '2026-11-02', '2026-11-09', '2026-11-16', '2026-11-23', '2026-11-30'].map((weekStart, index) => index === 0
      ? { weekStart, signedUp: 0, activeLast7Days: 0, posted: 0, paying: 0, activePercent: null, postedPercent: null, payingPercent: null }
      : { weekStart, signedUp: 10 + index, activeLast7Days: 4, posted: 5, paying: 1, activePercent: 400 / (10 + index), postedPercent: 500 / (10 + index), payingPercent: 100 / (10 + index) }),
    plans: { BASIC: 1188, STARTER: 6, PRO: 5, BUSINESS: 1 },
    channels: [
      { platform: 'TIKTOK', connections: 500, members: 480 }, { platform: 'INSTAGRAM_REELS', connections: 210, members: 200 },
      { platform: 'YOUTUBE_SHORTS', connections: 150, members: 149 }, { platform: 'FACEBOOK_REELS', connections: 90, members: 88 },
      { platform: 'THREADS', connections: 12, members: 12 }
    ],
    devices: [{ platform: 'android', members: 700 }, { platform: 'ios', members: 220 }, { platform: null, members: 5 }],
    languages: [{ language: 'th', members: 800 }, { language: 'en', members: 90 }, { language: 'vi', members: 20 }, { language: 'tl', members: 8 },
      { language: 'ja', members: 2 }, { language: null, members: 5 }],
    membersWithDevice: 925,
    notes: GROWTH_NOTES
  };
};
const GROWTH_SAMPLE_RESPONSE = growthSampleResponse(30);
const GROWTH_SAMPLE_RESPONSE_90_DAYS = growthSampleResponse(90);

const report = (extra: Record<string, unknown> = {}, days: 30 | 90 = 30) => ({ ...structuredClone(days === 90 ? GROWTH_SAMPLE_RESPONSE_90_DAYS : GROWTH_SAMPLE_RESPONSE), ...extra });
const longDay = (day: string) => new Intl.DateTimeFormat('th-TH', { day: 'numeric', month: 'short', year: 'numeric', timeZone: 'UTC' }).format(new Date(`${day}T00:00:00Z`));
const shortDay = (day: string) => new Intl.DateTimeFormat('th-TH', { day: 'numeric', month: 'short', timeZone: 'UTC' }).format(new Date(`${day}T00:00:00Z`));

type Fixture = { ui: AdminBrowser; reports(): AdminRequest[]; setReport(next: Record<string, unknown> | ((request: AdminRequest) => AdminReply | Promise<AdminReply>)): void };
const openGrowth = async (options: { role?: 'OWNER' | 'VIEWER'; navigate?: boolean; first?: Record<string, unknown> } = {}): Promise<Fixture> => {
  // By default the fixture answers with the sample for the period that was asked for.
  let current: (request: AdminRequest) => AdminReply | Promise<AdminReply> = request => reply(options.first ?? report({}, request.body.days === 90 ? 90 : 30));
  const ui = await openAdminBrowser({ pageFiles: ['admin-costs.js', 'admin-revenue.js', 'admin-health.js', 'admin-growth.js'], role: options.role,
    routes: { 'growth/report': request => current(request), 'health/report': () => reply({}) } });
  if (options.navigate ?? true) await ui.clickNav('การเติบโต');
  return { ui, reports: () => ui.requestsTo('growth/report'),
    setReport: next => { current = typeof next === 'function' ? next as (request: AdminRequest) => AdminReply : () => reply(next); } };
};
const refresh = async (ui: AdminBrowser) => { await ui.button('รีเฟรชข้อมูล').click(); await flush(); };
const card = (ui: AdminBrowser, label: string) => ui.queryAll('.summary-item').find(item => item.querySelector('.muted')!.textContent === label)?.textContent ?? '';
const bodyRows = (table: TestElement) => table.querySelector('tbody')!.querySelectorAll('tr').map(row => row.querySelectorAll('td').map(td => td.textContent));
const smallTable = (ui: AdminBrowser, title: string) => bodyRows(ui.queryAll('.rp-mix-item').find(item => item.querySelector('h3')!.textContent === title)!.querySelector('table')!);
const trend = (ui: AdminBrowser, label: string) => ui.queryAll('.rp-trend').find(item => item.querySelector('h3')!.textContent === label)!;
const periodSelect = (ui: AdminBrowser) => ui.query('[data-focus=growth-days]')!;
const noBrokenText = (ui: AdminBrowser) => {
  for (const word of ['undefined', 'null', 'NaN', 'Infinity', '[object Object]']) expect(ui.text(), word).not.toContain(word);
  expect(ui.text()).not.toContain('แสดงหน้านี้ไม่ได้');
};
const builtIn = ['ภาพรวม', 'สถานะระบบ', 'แชทช่วยเหลือ', 'สมาชิก', 'โพสต์', 'สิทธิ์ทดลอง', 'ช่องทางที่เชื่อม', 'รายงาน', 'ประวัติผู้ดูแล', 'ประวัติการลบบัญชี'];

describe('administrator growth page', () => {
  beforeEach(() => { vi.useFakeTimers(); vi.setSystemTime(new Date('2026-12-03T08:00:00Z')); });
  afterEach(() => { vi.useRealTimers(); });

  it('places the three report pages in the agreed nav order for owners and viewers', async () => {
    const { ui } = await openGrowth({ navigate: false });
    expect(ui.navLabels()).toEqual(['ภาพรวม', 'ตรวจสุขภาพระบบ', 'การเติบโต', ...builtIn.slice(1, 8), 'ต้นทุนและกำไร', 'รายได้', ...builtIn.slice(8)]);
    const viewer = await openGrowth({ role: 'VIEWER', navigate: false });
    expect(viewer.ui.navLabels()).toEqual(['ภาพรวม', 'ตรวจสุขภาพระบบ', 'การเติบโต', ...builtIn.slice(1)]);
    await viewer.ui.clickNav('การเติบโต');
    expect(viewer.reports()).toHaveLength(1); expect(viewer.ui.query('.rp-growth')).not.toBeNull();
  });

  it('loads 30 days and renders every section with formatted numbers', async () => {
    const { ui, reports } = await openGrowth();
    expect(reports()).toHaveLength(1); expect(reports()[0].method).toBe('POST'); expect(reports()[0].body).toEqual({ days: 30 });
    expect(ui.query('h1')!.textContent).toBe('การเติบโต');
    expect(periodSelect(ui).querySelectorAll('option').map(option => [option.getAttribute('value'), option.textContent])).toEqual([['30', '30 วันล่าสุด'], ['90', '90 วันล่าสุด']]);
    expect(periodSelect(ui).querySelector('[selected]')!.getAttribute('value')).toBe('30');
    expect(ui.text()).toContain('ช่วงเวลา');

    expect(card(ui, 'สมาชิกทั้งหมด')).toBe('สมาชิกทั้งหมด1,200');
    expect(card(ui, 'สมัครใหม่ 7 วันล่าสุด')).toBe('สมัครใหม่ 7 วันล่าสุด15มากกว่า 7 วันก่อนหน้า 3 คน (+25%)');
    expect(card(ui, 'สมัครใหม่ 30 วันล่าสุด')).toBe('สมัครใหม่ 30 วันล่าสุด60น้อยกว่า 30 วันก่อนหน้า 15 คน (-20%)');
    expect(card(ui, 'ใช้งานใน 7 วันล่าสุด')).toBe('ใช้งานใน 7 วันล่าสุด30025% ของสมาชิกทั้งหมด · ใน 24 ชั่วโมงล่าสุด 90 คน');
    expect(card(ui, 'ใช้งานใน 30 วันล่าสุด')).toBe('ใช้งานใน 30 วันล่าสุด52043.3% ของสมาชิกทั้งหมด · นับได้จากสมาชิก 900 คนที่ระบบเคยจด');
    expect(card(ui, 'สมาชิกที่จ่ายเงินอยู่')).toBe('สมาชิกที่จ่ายเงินอยู่12ใช้สิทธิ์ทดลองอยู่อีก 4 คน');

    expect(ui.queryAll('h2').map(heading => heading.textContent)).toEqual(['แนวโน้มรายวัน', 'การเริ่มใช้งาน', 'สมาชิกตามสัปดาห์ที่สมัคร', 'ส่วนผสม']);
    expect(ui.queryAll('.rp-trend').map(item => item.querySelector('h3')!.textContent)).toEqual(['สมัครใหม่', 'โพสต์ที่สร้าง', 'โพสต์ที่ส่งถึงช่องทาง', 'เครดิต AI แคปชันที่ใช้']);
    const { seriesTotals, seriesPeaks, series } = GROWTH_SAMPLE_RESPONSE;
    const signups = trend(ui, 'สมัครใหม่');
    expect(signups.querySelector('.rp-trend-figures')!.textContent).toBe(`รวม ${seriesTotals.signups} คน · วันที่มากที่สุด ${seriesPeaks.signups} คน`);
    const strip = signups.querySelector('.rp-strip')!;
    expect(strip.getAttribute('role')).toBe('img');
    expect(strip.getAttribute('aria-label')).toBe(`สมัครใหม่ 30 วัน รวม ${seriesTotals.signups} คน วันที่มากที่สุด ${seriesPeaks.signups} คน ตัวเลขรายวันอยู่ในตารางด้านล่าง`);
    expect(strip.classList.contains('rp-strip-dense')).toBe(false);
    const slots = strip.querySelectorAll('.rp-slot'); expect(slots).toHaveLength(30);
    // A zero day keeps its slot with no bar; every other day has one bar scaled to the peak.
    slots.forEach((slot, index) => {
      const value = series[index].signups; const bar = slot.querySelector('.rp-bar');
      expect(slot.getAttribute('title')).toContain(`${longDay(series[index].day)}: ${value} คน`);
      if (value === 0) { expect(bar).toBeNull(); return; }
      expect(bar!.getAttribute('title')).toBe(slot.getAttribute('title'));
      expect(bar!.getAttribute('data-height')).toBe(`${Math.round(value / seriesPeaks.signups * 1000) / 10}%`);
    });
    expect(slots.filter(slot => slot.querySelector('.rp-bar')?.getAttribute('data-height') === '100%').length).toBeGreaterThan(0);
    // Only the last (incomplete) day is drawn lighter.
    expect(strip.querySelectorAll('.rp-bar-partial')).toHaveLength(1);
    expect(slots.at(-1)!.querySelector('.rp-bar-partial')).not.toBeNull();
    expect(slots.at(-1)!.getAttribute('title')).toContain('(วันล่าสุด ยังไม่ครบวัน)');
    expect(signups.querySelector('.rp-strip-axis')!.querySelectorAll('span').map(span => span.textContent)).toEqual([shortDay('2026-11-04'), shortDay('2026-12-03')]);
    for (const label of ['โพสต์ที่สร้าง', 'โพสต์ที่ส่งถึงช่องทาง', 'เครดิต AI แคปชันที่ใช้']) expect(trend(ui, label).querySelectorAll('.rp-slot')).toHaveLength(30);

    const daily = ui.query('details.rp-daily')!;
    expect(daily.getAttribute('open')).toBeNull(); expect(daily.querySelector('summary')!.textContent).toBe('ดูตัวเลขรายวัน');
    expect(daily.querySelectorAll('th').map(th => th.textContent)).toEqual(['วันที่ (UTC)', 'สมัครใหม่', 'โพสต์ที่สร้าง', 'โพสต์ที่ส่งถึงช่องทาง', 'เครดิต AI แคปชันที่ใช้']);
    const days = bodyRows(daily.querySelector('table')!); expect(days).toHaveLength(30);
    const newest = series[29]; const oldest = series[0];
    expect(days[0]).toEqual([`${longDay(newest.day)}ยังไม่ครบวัน`, String(newest.signups), String(newest.posts), String(newest.deliveries), String(newest.captions)]);
    expect(days[29]).toEqual([longDay(oldest.day), '0', '0', '0', '0']);

    const funnel = ui.query('table.rp-funnel')!;
    expect(funnel.querySelector('thead')!.querySelectorAll('th').map(th => [th.textContent, th.getAttribute('colspan')])).toEqual([
      ['ขั้นตอน', null], ['สมัครในช่วงที่เลือก', '2'], ['สมาชิกทั้งหมด', '2'], ['คน', null], ['สัดส่วน', null], ['คน', null], ['สัดส่วน', null]]);
    expect(bodyRows(funnel)).toEqual([
      ['สมัครสมาชิก', '60', '100%', '1,200', '100%'], ['ยืนยันอายุ', '55', '91.7%', '1,100', '91.7%'],
      ['เชื่อมช่องทางอย่างน้อย 1 ช่อง', '30', '50%', '640', '53.3%'], ['สร้างโพสต์แล้ว', '20', '33.3%', '420', '35%'],
      ['มีโพสต์ส่งถึงช่องทาง', '18', '30%', '380', '31.7%'], ['จ่ายเงินอยู่ตอนนี้', '2', '3.3%', '12', '1%']]);

    const weeks = ui.query('table.rp-weeks')!;
    expect(weeks.querySelectorAll('th').map(th => th.textContent)).toEqual(['สัปดาห์ที่เริ่มวันจันทร์ (UTC)', 'สมัคร', 'ยังใช้งานใน 7 วันล่าสุด', 'เคยโพสต์', 'จ่ายเงินอยู่']);
    const weekRows = bodyRows(weeks); expect(weekRows).toHaveLength(8);
    expect(weekRows[0]).toEqual([longDay('2026-10-12'), '0', '0', '0', '0']);
    expect(weekRows[7]).toEqual([longDay('2026-11-30'), '17', '4 (23.5%)', '5 (29.4%)', '1 (5.9%)']);

    expect(smallTable(ui, 'แพ็กเกจ')).toEqual([['ฟรี', '1,188'], ['Starter', '6'], ['Pro', '5'], ['Business', '1']]);
    expect(smallTable(ui, 'ช่องทางที่เชื่อม')).toEqual([['TikTok', '500', '480'], ['Instagram Reels', '210', '200'], ['YouTube Shorts', '150', '149'],
      ['Facebook Reels', '90', '88'], ['Threads', '12', '12']]);
    expect(smallTable(ui, 'อุปกรณ์')).toEqual([['Android', '700'], ['iPhone / iPad', '220'], ['ไม่ระบุ', '5']]);
    expect(smallTable(ui, 'ภาษาของแอป')).toEqual([['ไทย', '800'], ['อังกฤษ', '90'], ['เวียดนาม', '20'], ['ฟิลิปปินส์', '8'], ['ญี่ปุ่น', '2'], ['ไม่ระบุ', '5']]);
    expect(ui.text()).toContain('สมาชิกที่เปิดรับการแจ้งเตือนในแอป 925 คน');
    expect(ui.queryAll('th').filter(th => !th.getAttribute('scope'))).toHaveLength(0);
    for (const wrap of ui.queryAll('.table-wrap')) { expect(wrap.getAttribute('tabindex')).toBe('0'); expect(wrap.getAttribute('aria-label')).toContain('เลื่อนแนวนอนได้'); }

    const notices = ui.queryAll('.notice').map(notice => notice.textContent);
    for (const note of GROWTH_NOTES) expect(notices).toContain(note);
    noBrokenText(ui);
  });

  it('describes the change in sign-ups in words', async () => {
    const { ui, setReport } = await openGrowth();
    const signups = (values: Record<string, unknown>) => report({ signups: { ...GROWTH_SAMPLE_RESPONSE.signups, ...values } });
    setReport(signups({ change7: -2, change7Percent: -40 })); await refresh(ui);
    expect(card(ui, 'สมัครใหม่ 7 วันล่าสุด')).toContain('น้อยกว่า 7 วันก่อนหน้า 2 คน (-40%)');
    setReport(signups({ change7: 0, change7Percent: 0 })); await refresh(ui);
    expect(card(ui, 'สมัครใหม่ 7 วันล่าสุด')).toContain('เท่ากับ 7 วันก่อนหน้า');
    setReport(signups({ last7: 4, previous7: 0, change7: 4, change7Percent: null })); await refresh(ui);
    expect(card(ui, 'สมัครใหม่ 7 วันล่าสุด')).toBe('สมัครใหม่ 7 วันล่าสุด4มากกว่า 7 วันก่อนหน้า 4 คน');
    setReport(signups({ change7: null })); await refresh(ui);
    expect(card(ui, 'สมัครใหม่ 7 วันล่าสุด')).toBe('สมัครใหม่ 7 วันล่าสุด15—');
  });

  it('reloads with 90 days when the period changes and keeps it through automatic refreshes', async () => {
    const { ui, reports } = await openGrowth();
    const select = periodSelect(ui); select.value = '90'; await select.emit('change'); await flush();
    expect(reports()).toHaveLength(2); expect(reports().at(-1)!.body).toEqual({ days: 90 });
    expect(periodSelect(ui).querySelector('[selected]')!.getAttribute('value')).toBe('90');
    const strip = trend(ui, 'สมัครใหม่').querySelector('.rp-strip')!;
    expect(strip.querySelectorAll('.rp-slot')).toHaveLength(90); expect(strip.classList.contains('rp-strip-dense')).toBe(true);
    expect(bodyRows(ui.query('details.rp-daily')!.querySelector('table')!)).toHaveLength(90);
    ui.document.activeElement = null;
    await vi.advanceTimersByTimeAsync(60000);
    expect(reports()).toHaveLength(3); expect(reports().at(-1)!.body).toEqual({ days: 90 });
    const back = periodSelect(ui); back.value = '30'; await back.emit('change'); await flush();
    expect(reports().at(-1)!.body).toEqual({ days: 30 });
  });

  it('shows the empty states and a dash for every null percent', async () => {
    const { ui } = await openGrowth({ first: report({
      totals: { signedUp: 0, ageConfirmed: 0, connected: 0, posted: 0, delivered: 0, paying: 0, onTrial: 0 },
      signups: { last7: 0, previous7: 0, last30: 0, previous30: 0, change7: 0, change7Percent: null, change30: 0, change30Percent: null },
      active: { last24Hours: 0, last7Days: 0, last30Days: 0, tracked: 0, last7DaysPercent: null, last30DaysPercent: null },
      series: GROWTH_SAMPLE_RESPONSE.series.map(row => ({ ...row, signups: 0, posts: 0, deliveries: 0, captions: 0 })),
      seriesTotals: { signups: 0, posts: 0, deliveries: 0, captions: 0 }, seriesPeaks: { signups: 0, posts: 0, deliveries: 0, captions: 0 },
      funnel: GROWTH_SAMPLE_RESPONSE.funnel.map(row => ({ ...row, cohort: 0, cohortPercent: null, all: 0, allPercent: null })),
      plans: { BASIC: 0, STARTER: 0, PRO: 0, BUSINESS: 0 }, channels: [], devices: [], languages: [], membersWithDevice: 0 }) });
    expect(card(ui, 'สมัครใหม่ 7 วันล่าสุด')).toContain('เท่ากับ 7 วันก่อนหน้า');
    expect(card(ui, 'ใช้งานใน 7 วันล่าสุด')).toContain('— ของสมาชิกทั้งหมด');
    // A period with no activity keeps every slot and draws no bar.
    expect(ui.queryAll('.rp-slot')).toHaveLength(120); expect(ui.queryAll('.rp-bar')).toHaveLength(0);
    expect(trend(ui, 'สมัครใหม่').querySelector('.rp-trend-figures')!.textContent).toBe('รวม 0 คน · วันที่มากที่สุด 0 คน');
    expect(bodyRows(ui.query('table.rp-funnel')!)[0]).toEqual(['สมัครสมาชิก', '0', '—', '0', '—']);
    expect(ui.text()).toContain('ยังไม่มีการเชื่อมช่องทาง');
    expect(ui.queryAll('.rp-mix-item').filter(item => item.textContent.includes('ยังไม่มีสมาชิกที่เปิดรับการแจ้งเตือน'))).toHaveLength(2);
    noBrokenText(ui);
  });

  it('labels unknown platforms, devices and languages and survives malformed responses', async () => {
    const { ui, setReport } = await openGrowth({ first: report({
      channels: [{ platform: 'PINTEREST', connections: 3, members: 3 }, { platform: null, connections: 'x' }],
      devices: [{ platform: 'Android', members: 2 }, { platform: 'harmony', members: 1 }, { platform: '', members: 1 }],
      languages: [{ language: 'fil', members: 3 }, { language: 'id', members: 1 }, { language: 'TH', members: 2 }],
      funnel: [{ step: 'somethingNew', cohort: 1, cohortPercent: 10, all: 2, allPercent: 1 }],
      series: [{ day: '2026-12-02', signups: 3 }, { day: 'not a day', signups: 9 }, { day: '2026-12-03', signups: 'x' }],
      seriesPeaks: null, seriesTotals: 'x', asOf: 'not a date' }) });
    expect(smallTable(ui, 'ช่องทางที่เชื่อม')).toEqual([['ช่องทางอื่น', '3', '3'], ['ช่องทางอื่น', '—', '—']]);
    expect(smallTable(ui, 'อุปกรณ์')).toEqual([['Android', '2'], ['อุปกรณ์อื่น', '1'], ['ไม่ระบุ', '1']]);
    expect(smallTable(ui, 'ภาษาของแอป')).toEqual([['ฟิลิปปินส์', '3'], ['ภาษาอื่น', '1'], ['ไทย', '2']]);
    expect(bodyRows(ui.query('table.rp-funnel')!)[0][0]).toBe('ขั้นตอนอื่น');
    // Only valid days are drawn; the peak falls back to the largest drawn value.
    const strip = trend(ui, 'สมัครใหม่').querySelector('.rp-strip')!;
    expect(strip.querySelectorAll('.rp-slot')).toHaveLength(2);
    expect(strip.querySelectorAll('.rp-bar').map(bar => bar.getAttribute('data-height'))).toEqual(['100%']);
    expect(trend(ui, 'สมัครใหม่').querySelector('.rp-trend-figures')!.textContent).toBe('รวม — คน · วันที่มากที่สุด 3 คน');
    expect(ui.query('.refresh-status')!.textContent).toContain('ยังไม่มีข้อมูลที่ยืนยันแล้ว');
    noBrokenText(ui);

    for (const broken of [{}, { days: 'x', totals: 'x', signups: [], active: null, series: {}, funnel: 'x', weeks: [null, 3], plans: [], channels: {}, devices: null, languages: 'x', notes: [null, 3, 'ok'] }]) {
      setReport(broken); await refresh(ui);
      expect(ui.query('.rp-growth'), JSON.stringify(broken)).not.toBeNull(); expect(ui.query('.error')).toBeNull(); noBrokenText(ui);
      expect(ui.text()).toContain('สมาชิกทั้งหมด'); expect(ui.text()).toContain('ยังไม่มีข้อมูลรายวัน');
    }
  });

  it('shows a refused report in the core error banner in Thai, with a working retry', async () => {
    const { ui, setReport } = await openGrowth({ navigate: false });
    setReport(() => reply({ code: 'ADMIN_GROWTH_UNAVAILABLE' }, 503));
    await ui.clickNav('การเติบโต');
    expect(ui.query('.error')!.textContent).toContain('ยังโหลดข้อมูลการเติบโตไม่ได้ กรุณาลองใหม่');
    setReport(() => reply({ code: 'ADMIN_FILTER_INVALID' }, 400)); await ui.button('ลองโหลดใหม่').click(); await flush();
    expect(ui.query('.error')!.textContent).toContain('เลือกช่วงเวลานี้ไม่ได้ เลือกจากรายการแล้วลองอีกครั้ง');
    setReport(() => reply({ code: 'ADMIN_SOMETHING_NEW' }, 500)); await refresh(ui);
    expect(ui.query('.error')!.textContent).toContain('ยังโหลดข้อมูลการเติบโตไม่ได้ กรุณาลองใหม่');
    setReport(report()); await ui.button('ลองโหลดใหม่').click(); await flush();
    expect(ui.query('.error')).toBeNull(); expect(card(ui, 'สมาชิกทั้งหมด')).toBe('สมาชิกทั้งหมด1,200');
  });

  it('never paints a report that arrives after the administrator moved to another view', async () => {
    const { ui, setReport } = await openGrowth({ navigate: false });
    const slow = deferred<AdminReply>(); setReport(() => slow.promise);
    void ui.clickNav('การเติบโต'); await flush();
    await ui.controls.navigate('members'); await flush();
    slow.resolve(reply(report({ totals: { ...GROWTH_SAMPLE_RESPONSE.totals, signedUp: 777 } }))); await flush();
    expect(ui.query('h1')!.textContent).toBe('สมาชิก'); expect(ui.query('.rp-growth')).toBeNull(); expect(ui.text()).not.toContain('777');
    setReport(report({ totals: { ...GROWTH_SAMPLE_RESPONSE.totals, signedUp: 5 } })); await ui.clickNav('การเติบโต');
    expect(card(ui, 'สมาชิกทั้งหมด')).toBe('สมาชิกทั้งหมด5');
  });
});
