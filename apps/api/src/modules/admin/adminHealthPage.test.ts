import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { deferred, flush, openAdminBrowser, reply, type AdminBrowser, type AdminReply, type AdminRequest, type TestElement } from './adminBrowserHarness.mjs';

// The "ตรวจสุขภาพระบบ" page (web/admin-health.js) run against fixture responses in the
// shape of POST /admin/api/health/report (spec Feature D).
const HEALTH_NOTES = [
  'หน้านี้อ่านจากข้อมูลที่บันทึกในระบบของ PostDee เท่านั้น ไม่ได้ตรวจผู้ให้บริการภายนอกแบบสด',
  'ความล้มเหลวของ AI แคปชันและการส่งแจ้งเตือนยังไม่ถูกบันทึกในฐานข้อมูล ต้องดูจากระบบเก็บข้อผิดพลาด',
  'ผลการส่งนับจากผลสุดท้ายของแต่ละช่องทางที่อัปเดตในช่วงเวลานั้น โพสต์ที่ส่งถึงช่องทางรวมการส่งเป็นร่างด้วย',
  'เกณฑ์ "ควรดู" และ "มีปัญหา" เป็นเกณฑ์เริ่มต้นที่ตั้งไว้ในระบบ'
];
const check = (id: string, title: string, level: string, value: string, detail: string, items: Record<string, unknown>[] = []) => ({ id, title, level, value, detail, items });

/** A full sample of POST /admin/api/health/report with every check, in the server's fixed order (also used by the local preview). */
const HEALTH_SAMPLE_RESPONSE = {
  asOf: '2026-12-03T07:59:30.000Z', checkedAt: '2026-12-03T08:00:00.000Z',
  overall: { level: 'PROBLEM', watch: 3, problem: 1 },
  checks: [
    check('scheduled', 'โพสต์ที่เลยเวลาแล้วยังไม่ถูกส่ง', 'WATCH', '2 โพสต์', 'โพสต์เลยเวลาที่ตั้งไว้แล้วยังไม่ถูกส่ง ถ้ายังค้างอยู่ให้ตรวจระบบส่งโพสต์', [
      { text: 'TikTok, Instagram Reels · ช้าไป 42 นาที', at: '2026-12-03T07:17:00.000Z', userId: 'user-late', email: 'late@example.com' },
      { text: 'YouTube Shorts · ช้าไป 15 นาที', at: '2026-12-03T07:44:00.000Z' }]),
    check('publishing', 'โพสต์ที่ค้างสถานะกำลังส่ง', 'OK', 'ไม่มี', 'ไม่มีโพสต์ที่ค้างสถานะกำลังส่งนานเกิน 30 นาที'),
    check('failures', 'อัตราส่งไม่สำเร็จใน 24 ชั่วโมง', 'PROBLEM', 'ไม่สำเร็จ 35%', 'ส่งไม่สำเร็จ 14 จาก 40 ครั้ง ตรวจสาเหตุด้านล่าง'),
    check('retrying', 'โพสต์ที่ระบบกำลังลองส่งซ้ำ', 'OK', 'ไม่มี', 'ไม่มีโพสต์ที่ลองส่งซ้ำตั้งแต่ 3 ครั้งขึ้นไป'),
    check('providerDeletes', 'คำสั่งลบโพสต์ที่ยังค้าง', 'OK', '1 รายการ', 'คำสั่งลบที่ค้างไม่ถึง 24 ชั่วโมง ระบบจะลองต่อเอง', [
      { text: 'ค้างมา 3 ชั่วโมง', at: '2026-12-03T05:00:00.000Z' }]),
    check('uploads', 'การอัปโหลดที่ค้าง', 'WATCH', '1 รายการ', 'มีการอัปโหลดที่ค้างเกินเวลา'),
    check('webhooks', 'การแจ้งผลจากผู้ให้บริการที่ยังไม่ถูกประมวลผล', 'OK', 'ไม่มี', 'ประมวลผลการแจ้งผลครบแล้ว'),
    check('support', 'แชตช่วยเหลือที่รอทีมตอบ', 'WATCH', '1 เรื่อง', 'มีลูกค้ารอคำตอบนานกว่า 12 ชั่วโมง', [
      { text: 'รอมา 14 ชั่วโมง', at: '2026-12-02T18:00:00.000Z', userId: 'user-waiting', email: 'waiting@example.com' }]),
    check('media', 'ไฟล์วิดีโอที่ครบกำหนดลบแต่ยังลบไม่เสร็จ', 'OK', 'ไม่มี', 'ลบไฟล์ที่ครบกำหนดเรียบร้อย'),
    check('accountDeletions', 'การลบบัญชีที่ยังไม่เสร็จ', 'OK', 'ไม่มี', 'ไม่มีการลบบัญชีที่ค้าง')
  ],
  deliveries: [
    { platform: 'ALL', published24h: 26, failed24h: 14, successPercent24h: 65, published7d: 310, failed7d: 30, successPercent7d: 91.17647058823529 },
    { platform: 'TIKTOK', published24h: 12, failed24h: 10, successPercent24h: 54.54545454545454, published7d: 150, failed7d: 20, successPercent7d: 88.23529411764706 },
    { platform: 'INSTAGRAM_REELS', published24h: 14, failed24h: 4, successPercent24h: 77.77777777777777, published7d: 160, failed7d: 10, successPercent7d: 94.11764705882354 },
    { platform: 'THREADS', published24h: 0, failed24h: 0, successPercent24h: null, published7d: 0, failed7d: 0, successPercent7d: null }
  ],
  failureReasons: [{ reason: 'ช่องทางปฏิเสธไฟล์วิดีโอ', count: 9 }, { reason: 'การเชื่อมต่อบัญชีหมดอายุ', count: 5 }],
  failureReasonsSampled: false,
  info: [
    { title: 'กลุ่มบัญชีที่ระบบเตือนหรือถอดอัตโนมัติใน 7 วัน', value: 'เตือน 2 ครั้ง · ถอด 1 ครั้ง', detail: 'กลุ่มบัญชีที่ไม่มีช่องทางเชื่อมอยู่ถูกเตือนก่อนถอด' },
    { title: 'การดึงสถิติโพสต์ครั้งล่าสุด', value: 'ดึงล่าสุด', detail: 'ระบบดึงสถิติของโพสต์ที่ส่งแล้วเป็นระยะ', at: '2026-12-03T07:30:00.000Z' },
    { title: 'อัปโหลดใน 24 ชั่วโมง', value: 'สำเร็จ 41 จาก 44 ครั้ง', detail: 'นับการอัปโหลดที่เริ่มใน 24 ชั่วโมงที่ผ่านมา', at: null }
  ],
  notes: HEALTH_NOTES
};

const report = (extra: Record<string, unknown> = {}) => ({ ...structuredClone(HEALTH_SAMPLE_RESPONSE), ...extra });
const bangkok = (iso: string) => new Intl.DateTimeFormat('th-TH', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Bangkok' }).format(new Date(iso));
const levels = (values: string[]) => ({ overall: { level: 'OK', watch: values.filter(level => level === 'WATCH').length, problem: values.filter(level => level === 'PROBLEM').length },
  checks: values.map((level, index) => check(`c${index}`, `เรื่องที่ ${index + 1}`, level, 'ไม่มี', 'คำอธิบาย')) });

type Fixture = { ui: AdminBrowser; reports(): AdminRequest[]; setReport(next: Record<string, unknown> | (() => AdminReply | Promise<AdminReply>)): void };
const openHealth = async (options: { role?: 'OWNER' | 'VIEWER'; navigate?: boolean; first?: Record<string, unknown> } = {}): Promise<Fixture> => {
  let current: () => AdminReply | Promise<AdminReply> = () => reply(options.first ?? report());
  const ui = await openAdminBrowser({ pageFiles: ['admin-health.js'], role: options.role, routes: { 'health/report': () => current() } });
  if (options.navigate ?? true) await ui.clickNav('ตรวจสุขภาพระบบ');
  return { ui, reports: () => ui.requestsTo('health/report'),
    setReport: next => { current = typeof next === 'function' ? next as () => AdminReply : () => reply(next); } };
};
const refresh = async (ui: AdminBrowser) => { await ui.button('รีเฟรชข้อมูล').click(); await flush(); };
const checks = (ui: AdminBrowser) => ui.queryAll('.rp-check');
const checkSummary = (element: TestElement) => [element.querySelector('h3')!.textContent, element.querySelector('.rp-chip')!.textContent];
const headline = (ui: AdminBrowser) => ui.query('.rp-headline')!;
const section = (ui: AdminBrowser, heading: string) => ui.queryAll('section').find(item => item.querySelector('h2')?.textContent === heading)!;
const bodyRows = (table: TestElement) => table.querySelector('tbody')!.querySelectorAll('tr').map(row => row.querySelectorAll('td').map(td => td.textContent));
const noBrokenText = (ui: AdminBrowser) => {
  for (const word of ['undefined', 'null', 'NaN', 'Infinity', '[object Object]']) expect(ui.text(), word).not.toContain(word);
  expect(ui.text()).not.toContain('แสดงหน้านี้ไม่ได้');
};

describe('administrator system health page', () => {
  beforeEach(() => { vi.useFakeTimers(); vi.setSystemTime(new Date('2026-12-03T08:00:00Z')); });
  afterEach(() => { vi.useRealTimers(); });

  it('appears right after the overview for owners and viewers', async () => {
    const { ui } = await openHealth({ navigate: false });
    const labels = ui.navLabels(); expect(labels.slice(0, 2)).toEqual(['ภาพรวม', 'ตรวจสุขภาพระบบ']);
    const viewer = await openHealth({ role: 'VIEWER' });
    expect(viewer.ui.navLabels().slice(0, 2)).toEqual(['ภาพรวม', 'ตรวจสุขภาพระบบ']);
    expect(viewer.reports()).toHaveLength(1); expect(viewer.ui.query('.rp-health')).not.toBeNull();
  });

  it('loads the report and renders every section, problems first', async () => {
    const { ui, reports } = await openHealth();
    expect(reports()).toHaveLength(1); expect(reports()[0].method).toBe('POST'); expect(reports()[0].body).toEqual({});
    expect(ui.query('h1')!.textContent).toBe('ตรวจสุขภาพระบบ');
    expect(ui.query('.refresh-status')!.textContent).toContain('อ้างอิงข้อมูลเมื่อ');
    expect(headline(ui).textContent).toBe('มีปัญหา 1 เรื่อง และควรดูอีก 3 เรื่อง'); expect(headline(ui).classList.contains('rp-level-problem')).toBe(true);
    expect(ui.queryAll('h2').map(heading => heading.textContent)).toEqual(['รายการตรวจ', 'ผลการส่งตามช่องทาง', 'สาเหตุที่ส่งไม่สำเร็จบ่อยที่สุดใน 24 ชั่วโมง', 'ข้อมูลอื่น']);

    // Sorted PROBLEM, WATCH, OK and stable inside a level.
    expect(checks(ui).map(checkSummary)).toEqual([
      ['อัตราส่งไม่สำเร็จใน 24 ชั่วโมง', 'มีปัญหา'],
      ['โพสต์ที่เลยเวลาแล้วยังไม่ถูกส่ง', 'ควรดู'], ['การอัปโหลดที่ค้าง', 'ควรดู'], ['แชตช่วยเหลือที่รอทีมตอบ', 'ควรดู'],
      ['โพสต์ที่ค้างสถานะกำลังส่ง', 'ปกติ'], ['โพสต์ที่ระบบกำลังลองส่งซ้ำ', 'ปกติ'], ['คำสั่งลบโพสต์ที่ยังค้าง', 'ปกติ'],
      ['การแจ้งผลจากผู้ให้บริการที่ยังไม่ถูกประมวลผล', 'ปกติ'], ['ไฟล์วิดีโอที่ครบกำหนดลบแต่ยังลบไม่เสร็จ', 'ปกติ'], ['การลบบัญชีที่ยังไม่เสร็จ', 'ปกติ']]);
    const [failures, scheduled, uploads, support, , , deletes] = checks(ui);
    expect(failures.classList.contains('rp-check-problem')).toBe(true); expect(failures.querySelector('.rp-chip')!.classList.contains('rp-level-problem')).toBe(true);
    expect(scheduled.querySelector('.rp-chip')!.classList.contains('rp-level-watch')).toBe(true);
    expect(deletes.querySelector('.rp-chip')!.classList.contains('rp-level-ok')).toBe(true);
    expect(failures.querySelector('.rp-check-value')!.textContent).toBe('ไม่สำเร็จ 35%');
    expect(failures.textContent).toContain('ส่งไม่สำเร็จ 14 จาก 40 ครั้ง ตรวจสาเหตุด้านล่าง');
    // Status is words, not icons.
    expect(ui.query('.rp-checks')!.querySelectorAll('svg')).toHaveLength(0);

    // Item lists: open for WATCH and PROBLEM, closed for OK, absent when there is nothing to list.
    expect(failures.querySelector('details')).toBeNull(); expect(uploads.querySelector('details')).toBeNull();
    expect(scheduled.querySelector('details')!.getAttribute('open')).not.toBeNull();
    expect(scheduled.querySelector('summary')!.textContent).toBe('ดูรายการ (2)');
    expect(support.querySelector('details')!.getAttribute('open')).not.toBeNull();
    expect(deletes.querySelector('details')!.getAttribute('open')).toBeNull(); expect(deletes.querySelector('summary')!.textContent).toBe('ดูรายการ (1)');
    const items = scheduled.querySelectorAll('li');
    expect(items[0].textContent).toBe(`TikTok, Instagram Reels · ช้าไป 42 นาที${bangkok('2026-12-03T07:17:00.000Z')}late@example.com`);
    expect(items[1].textContent).toBe(`YouTube Shorts · ช้าไป 15 นาที${bangkok('2026-12-03T07:44:00.000Z')}`); expect(items[1].querySelector('button')).toBeNull();

    const deliveries = section(ui, 'ผลการส่งตามช่องทาง').querySelector('table')!;
    expect(deliveries.querySelector('thead')!.querySelectorAll('th').map(th => th.textContent)).toEqual(['ช่องทาง', '24 ชั่วโมง', '7 วัน', 'สำเร็จ', 'ไม่สำเร็จ', '% สำเร็จ', 'สำเร็จ', 'ไม่สำเร็จ', '% สำเร็จ']);
    expect(bodyRows(deliveries)).toEqual([
      ['ทุกช่องทาง', '26', '14', '65%', '310', '30', '91.2%'], ['TikTok', '12', '10', '54.5%', '150', '20', '88.2%'],
      ['Instagram Reels', '14', '4', '77.8%', '160', '10', '94.1%'], ['Threads', '0', '0', '—', '0', '0', '—']]);
    expect(section(ui, 'สาเหตุที่ส่งไม่สำเร็จบ่อยที่สุดใน 24 ชั่วโมง').querySelectorAll('li').map(li => li.textContent)).toEqual(['ช่องทางปฏิเสธไฟล์วิดีโอ9 ครั้ง', 'การเชื่อมต่อบัญชีหมดอายุ5 ครั้ง']);
    expect(ui.text()).not.toContain('นับจาก 500 รายการล่าสุด');
    expect(ui.queryAll('.rp-info-row').map(row => [row.querySelector('h3')!.textContent, row.querySelector('.rp-check-value')!.textContent])).toEqual([
      ['กลุ่มบัญชีที่ระบบเตือนหรือถอดอัตโนมัติใน 7 วัน', 'เตือน 2 ครั้ง · ถอด 1 ครั้ง'],
      ['การดึงสถิติโพสต์ครั้งล่าสุด', `ดึงล่าสุด ${bangkok('2026-12-03T07:30:00.000Z')}`], ['อัปโหลดใน 24 ชั่วโมง', 'สำเร็จ 41 จาก 44 ครั้ง']]);
    expect(ui.text()).toContain('ระบบดึงสถิติของโพสต์ที่ส่งแล้วเป็นระยะ');
    const notices = ui.queryAll('.notice').map(notice => notice.textContent);
    for (const note of HEALTH_NOTES) expect(notices).toContain(note);
    noBrokenText(ui);
  });

  it('opens a member from an item', async () => {
    const { ui } = await openHealth();
    const members = ui.queryAll('.rp-member'); expect(members.map(item => item.textContent)).toEqual(['late@example.com', 'waiting@example.com']);
    await members[1].click(); await flush();
    expect(ui.requestsTo('member').at(-1)!.body).toEqual({ userId: 'user-waiting' });
    expect(ui.query('.drawer')).not.toBeNull();
  });

  it('words the headline for each mix of levels', async () => {
    const { ui, setReport } = await openHealth({ first: levels(['OK', 'OK']) });
    expect(headline(ui).textContent).toBe('ทุกอย่างปกติ'); expect(headline(ui).classList.contains('rp-level-ok')).toBe(true);
    setReport(levels(['WATCH', 'OK', 'WATCH'])); await refresh(ui);
    expect(headline(ui).textContent).toBe('มี 2 เรื่องที่ควรดู'); expect(headline(ui).classList.contains('rp-level-watch')).toBe(true);
    setReport(levels(['OK', 'PROBLEM'])); await refresh(ui);
    expect(headline(ui).textContent).toBe('มีปัญหา 1 เรื่อง');
    expect(checks(ui).map(checkSummary)).toEqual([['เรื่องที่ 2', 'มีปัญหา'], ['เรื่องที่ 1', 'ปกติ']]);
  });

  it('treats an unknown level as worth a look and counts the checks when the summary is missing', async () => {
    const { ui } = await openHealth({ first: { overall: null, checks: [
      check('a', 'เรื่องปกติ', 'OK', 'ไม่มี', 'ปกติ', [{ text: 'รายการ', at: null }]),
      check('b', 'เรื่องใหม่', 'SOMETHING_NEW', '1 รายการ', 'ระดับที่หน้านี้ไม่รู้จัก', [{ text: 'รายการใหม่', at: 'not a date', userId: 'user-x' }]),
      { id: 'c', title: 'ไม่มีระดับ', value: 3, items: 'x' }] } });
    expect(checks(ui).map(checkSummary)).toEqual([['เรื่องใหม่', 'ควรดู'], ['ไม่มีระดับ', 'ควรดู'], ['เรื่องปกติ', 'ปกติ']]);
    expect(checks(ui)[0].querySelector('details')!.getAttribute('open')).not.toBeNull();
    expect(checks(ui)[1].querySelector('.rp-check-value')!.textContent).toBe('—');
    expect(headline(ui).textContent).toBe('มี 2 เรื่องที่ควรดู');
    // A member item without an email still opens the member.
    await ui.button('ดูข้อมูลสมาชิก').click(); await flush();
    expect(ui.requestsTo('member').at(-1)!.body).toEqual({ userId: 'user-x' });
    noBrokenText(ui);
  });

  it('shows the empty states, the sampling note and puts the all-channels row first', async () => {
    const { ui } = await openHealth({ first: report({
      deliveries: [{ platform: 'TIKTOK', published24h: 1, failed24h: 0, successPercent24h: 100, published7d: 1, failed7d: 0, successPercent7d: 100 },
        { platform: 'PINTEREST', published24h: 0, failed24h: 1, successPercent24h: 0, published7d: 0, failed7d: 1, successPercent7d: 0 },
        { platform: 'ALL', published24h: 1, failed24h: 1, successPercent24h: 50, published7d: 1, failed7d: 1, successPercent7d: 50 }],
      failureReasons: [], failureReasonsSampled: true, info: [], checks: [] }) });
    expect(bodyRows(section(ui, 'ผลการส่งตามช่องทาง').querySelector('table')!).map(row => row[0])).toEqual(['ทุกช่องทาง', 'TikTok', 'ช่องทางอื่น']);
    expect(ui.text()).toContain('ไม่มีการส่งไม่สำเร็จใน 24 ชั่วโมงที่ผ่านมา'); expect(ui.text()).toContain('นับจาก 500 รายการล่าสุด');
    expect(ui.text()).toContain('ยังไม่มีข้อมูลอื่น'); expect(checks(ui)).toHaveLength(0);
    // The summary from the server still drives the headline when the check list is empty.
    expect(headline(ui).textContent).toBe('มีปัญหา 1 เรื่อง และควรดูอีก 3 เรื่อง');
  });

  it('survives partial or malformed responses', async () => {
    const { ui, setReport } = await openHealth({ first: { asOf: 'not a date' } });
    expect(headline(ui).textContent).toBe('ยังไม่มีผลการตรวจ');
    expect(ui.text()).toContain('ยังไม่มีผลการส่งใน 7 วันที่ผ่านมา');
    expect(ui.query('.refresh-status')!.textContent).toContain('ยังไม่มีข้อมูลที่ยืนยันแล้ว');
    noBrokenText(ui);
    for (const broken of [{ overall: 'x', checks: {}, deliveries: 'x', failureReasons: null, info: {}, notes: [null, 3, 'ok'] },
      { checks: [null, 3, 'x', { items: [null, 'x', { userId: 5 }] }], deliveries: [null, { platform: 5 }, { platform: 'ALL', published24h: 'x' }],
        failureReasons: [{ reason: 5 }, null, { reason: 'ok', count: null }], info: [{ title: 'ข้อมูล', value: null, at: 'x' }, null] }]) {
      setReport(broken); await refresh(ui);
      expect(ui.query('.rp-health'), JSON.stringify(broken)).not.toBeNull(); expect(ui.query('.error')).toBeNull(); noBrokenText(ui);
      expect(ui.query('.rp-headline')).not.toBeNull();
    }
    expect(ui.queryAll('.rp-check').map(item => item.querySelector('.rp-chip')!.textContent)).toEqual(['ควรดู', 'ควรดู', 'ควรดู', 'ควรดู']);
    expect(bodyRows(section(ui, 'ผลการส่งตามช่องทาง').querySelector('table')!)).toEqual([['ทุกช่องทาง', '—', '—', '—', '—', '—', '—']]);
    expect(section(ui, 'สาเหตุที่ส่งไม่สำเร็จบ่อยที่สุดใน 24 ชั่วโมง').querySelectorAll('li').map(li => li.textContent)).toEqual(['ok— ครั้ง']);
    expect(ui.queryAll('.rp-info-row').map(row => row.querySelector('.rp-check-value')!.textContent)).toEqual(['—']);
  });

  it('shows a refused report in the core error banner in Thai, with a working retry', async () => {
    const { ui, setReport } = await openHealth({ navigate: false });
    setReport(() => reply({ code: 'ADMIN_HEALTH_UNAVAILABLE' }, 503));
    await ui.clickNav('ตรวจสุขภาพระบบ');
    expect(ui.query('.error')!.textContent).toContain('ยังโหลดข้อมูลสุขภาพระบบไม่ได้ กรุณาลองใหม่');
    setReport(() => reply({ code: 'ADMIN_FILTER_INVALID' }, 400)); await ui.button('ลองโหลดใหม่').click(); await flush();
    expect(ui.query('.error')!.textContent).toContain('คำขอตรวจสุขภาพระบบไม่ถูกต้อง กรุณาโหลดหน้านี้ใหม่');
    setReport(report()); await ui.button('ลองโหลดใหม่').click(); await flush();
    expect(ui.query('.error')).toBeNull(); expect(headline(ui).textContent).toBe('มีปัญหา 1 เรื่อง และควรดูอีก 3 เรื่อง');
  });

  it('never paints a report that arrives after the administrator moved to another view', async () => {
    const { ui, setReport } = await openHealth({ navigate: false });
    const slow = deferred<AdminReply>(); setReport(() => slow.promise);
    void ui.clickNav('ตรวจสุขภาพระบบ'); await flush();
    await ui.controls.navigate('members'); await flush();
    slow.resolve(reply(report())); await flush();
    expect(ui.query('h1')!.textContent).toBe('สมาชิก'); expect(ui.query('.rp-health')).toBeNull();
    setReport(levels(['OK'])); await ui.clickNav('ตรวจสุขภาพระบบ');
    expect(headline(ui).textContent).toBe('ทุกอย่างปกติ');
  });
});
