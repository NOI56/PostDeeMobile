import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { deferred, flush, openAdminBrowser, reply, type AdminBrowser, type AdminReply, type AdminRequest } from './adminBrowserHarness.mjs';

// The owner-only "รายได้" page (web/admin-revenue.js) run against fixture responses
// in the shape of POST /admin/api/revenue/report (spec Feature B).
const REVENUE_NOTES = [
  'รายได้เป็นประมาณการจากจำนวนสมาชิกที่แพ็กเกจยังใช้งานได้ คูณราคาอ้างอิงของประเทศไทย ไม่ใช่ยอดเงินที่ร้านค้าแอปโอนให้จริง ยอดจริงดูได้ที่แดชบอร์ดของร้านค้าแอป',
  'ราคา VAT ค่าธรรมเนียมร้านค้า และอัตราแลกเปลี่ยน ใช้ค่าที่ตั้งไว้ในหน้า "ต้นทุนและกำไร"',
  'ระบบยังไม่แยกแพ็กเกจรายปี การซื้อจากต่างประเทศ และการซื้อทดสอบ ทุกแพ็กเกจจึงคิดเป็นราคารายเดือนของประเทศไทย',
  'รอบบิลที่จะถึงคือวันที่สิทธิ์รอบปัจจุบันสิ้นสุด ระบบไม่รู้ว่าสมาชิกปิดการต่ออายุอัตโนมัติไว้หรือไม่',
  'สิทธิ์ทดลองที่ผู้ดูแลให้ไม่นับเป็นรายได้ การเปลี่ยนมาจ่ายเงินนับจากสมาชิกที่สิทธิ์ทดลองล่าสุดสิ้นสุดแล้วและมีแพ็กเกจที่ซื้อใช้งานอยู่ตอนนี้',
  'ชุดบัญชีเสริมที่มีปัญหาการชำระเงินยังไม่นับเป็นรายได้'
];

/** A full, internally consistent sample of POST /admin/api/revenue/report (also used by the local preview). */
const REVENUE_SAMPLE_RESPONSE = {
  asOf: '2026-12-03T07:59:30.000Z', checkedAt: '2026-12-03T08:00:00.000Z', settingsSaved: true,
  prices: { planPriceThb: { STARTER: 199, PRO: 299, BUSINESS: 399 }, vatPercent: 7, storeFeePercent: 15, thbPerUsd: 34 },
  members: { total: 1200, paying: 12, payingPercent: 1 },
  monthly: { grossThb: 3266, netThb: 2594.4859813084113, netUsd: 76.30841121495327, plansGrossThb: 3088, plansNetThb: 2453.0841121495328,
    extraSetsGrossThb: 178, extraSetsNetThb: 141.4018691588785, netPerPayingThb: 216.20716510903427, yearlyNetThb: 31133.831775700934 },
  plans: [
    { plan: 'STARTER', members: 6, priceThb: 199, grossThb: 1194, netThb: 948.4953271028037, sharePercent: 38.66544789762339, dueIn7Days: 1, dueIn30Days: 4, lapsed30Days: 1 },
    { plan: 'PRO', members: 5, priceThb: 299, grossThb: 1495, netThb: 1187.6168224299065, sharePercent: 48.41315864621236, dueIn7Days: 1, dueIn30Days: 2, lapsed30Days: 1 },
    { plan: 'BUSINESS', members: 1, priceThb: 399, grossThb: 399, netThb: 316.97196261682245, sharePercent: 12.92139345616425, dueIn7Days: 0, dueIn30Days: 1, lapsed30Days: 0 }
  ],
  extraSets: { members: 2, sets: 3, grossThb: 178, netThb: 141.4018691588785, billingIssue: 1, notRenewing: 0, expired30Days: 2 },
  dueSoon: { members7Days: 2, grossThb7Days: 498, members30Days: 7, grossThb30Days: 1691, list: [
    { userId: 'user-due-1', email: 'due1@example.com', displayName: 'ร้านใกล้ต่ออายุ', plan: 'STARTER', at: '2026-12-05T03:00:00.000Z', priceThb: 199 },
    { userId: 'user-due-2', email: 'due2@example.com', displayName: null, plan: 'PRO', at: '2026-12-08T10:30:00.000Z', priceThb: 299 }
  ] },
  lapsed: { members30Days: 2, grossThb30Days: 498, list: [
    { userId: 'user-lapsed-1', email: 'gone@example.com', displayName: 'ร้านหยุดจ่าย', plan: 'PRO', at: '2026-12-01T00:00:00.000Z', priceThb: 299 },
    { userId: 'user-lapsed-2', email: 'paused@example.com', displayName: null, plan: 'STARTER', at: '2026-11-20T12:00:00.000Z', priceThb: 199 }
  ] },
  trials: { activeNow: 4, activeByPlan: { STARTER: 1, PRO: 3, BUSINESS: 0 }, activeNowPaying: 1, ended30Days: 5, ended30DaysPaying: 2,
    conversion30DaysPercent: 40, endedEver: 20, endedEverPaying: 3, conversionEverPercent: 15 },
  notes: REVENUE_NOTES
};

const report = (extra: Record<string, unknown> = {}) => ({ ...structuredClone(REVENUE_SAMPLE_RESPONSE), ...extra });
const bangkok = (iso: string) => new Intl.DateTimeFormat('th-TH', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Bangkok' }).format(new Date(iso));

type Fixture = { ui: AdminBrowser; reports(): AdminRequest[]; setReport(next: Record<string, unknown> | (() => AdminReply | Promise<AdminReply>)): void };
const openRevenue = async (options: { role?: 'OWNER' | 'VIEWER'; navigate?: boolean; first?: Record<string, unknown> } = {}): Promise<Fixture> => {
  let current: () => AdminReply | Promise<AdminReply> = () => reply(options.first ?? report());
  const ui = await openAdminBrowser({ pageFiles: ['admin-costs.js', 'admin-revenue.js'], role: options.role, routes: { 'revenue/report': () => current() } });
  if (options.navigate ?? true) await ui.clickNav('รายได้');
  return { ui, reports: () => ui.requestsTo('revenue/report'),
    setReport: next => { current = typeof next === 'function' ? next as () => AdminReply : () => reply(next); } };
};
const refresh = async (ui: AdminBrowser) => { await ui.button('รีเฟรชข้อมูล').click(); await flush(); };
const card = (ui: AdminBrowser, label: string) => ui.queryAll('.summary-item').find(item => item.querySelector('.muted')!.textContent === label)?.textContent ?? '';
const rows = (ui: AdminBrowser, table: string) => ui.query(`table.${table}`)!.querySelector('tbody')!.querySelectorAll('tr').map(row => row.querySelectorAll('td').map(td => td.textContent));
const section = (ui: AdminBrowser, heading: string) => ui.queryAll('section').find(item => item.querySelector('h2')?.textContent === heading)?.textContent ?? '';
const noBrokenText = (ui: AdminBrowser) => {
  for (const word of ['undefined', 'null', 'NaN', 'Infinity', '[object Object]']) expect(ui.text(), word).not.toContain(word);
  expect(ui.text()).not.toContain('แสดงหน้านี้ไม่ได้');
};
const warning = 'ยังใช้ราคาและอัตราเริ่มต้น ตั้งค่าจริงได้ที่หน้า "ต้นทุนและกำไร"';

describe('administrator revenue page', () => {
  beforeEach(() => { vi.useFakeTimers(); vi.setSystemTime(new Date('2026-12-03T08:00:00Z')); });
  afterEach(() => { vi.useRealTimers(); });

  it('appears right after the cost page for owners and not at all for viewers', async () => {
    const { ui } = await openRevenue({ navigate: false });
    const labels = ui.navLabels(); expect(labels[labels.indexOf('ต้นทุนและกำไร') + 1]).toBe('รายได้');

    const viewer = await openRevenue({ role: 'VIEWER', navigate: false });
    expect(viewer.ui.navLabels()).not.toContain('รายได้');
    await viewer.ui.controls.navigate('revenue'); await flush();
    expect(viewer.ui.state().view).toBe('members'); expect(viewer.reports()).toHaveLength(0);
  });

  it('loads the report and renders every section with formatted numbers', async () => {
    const { ui, reports } = await openRevenue();
    expect(reports()).toHaveLength(1); expect(reports()[0].method).toBe('POST'); expect(reports()[0].body).toEqual({});
    expect(ui.query('h1')!.textContent).toBe('รายได้');
    expect(ui.query('.refresh-status')!.textContent).toContain('อ้างอิงข้อมูลเมื่อ');
    expect(ui.text()).not.toContain(warning);

    expect(card(ui, 'รายได้ต่อเดือนโดยประมาณ (หลังหัก VAT และค่าธรรมเนียมร้านค้า)')).toBe('รายได้ต่อเดือนโดยประมาณ (หลังหัก VAT และค่าธรรมเนียมร้านค้า)฿2,594.49≈ $76.31ก่อนหัก ฿3,266.00');
    expect(card(ui, 'สมาชิกที่จ่ายเงินอยู่')).toBe('สมาชิกที่จ่ายเงินอยู่12 คน1% ของสมาชิกทั้งหมด 1,200 คน');
    expect(card(ui, 'รายได้เฉลี่ยต่อสมาชิกที่จ่ายเงิน')).toBe('รายได้เฉลี่ยต่อสมาชิกที่จ่ายเงิน฿216.21ต่อคนต่อเดือน หลังหัก VAT และค่าธรรมเนียมร้านค้า');
    expect(card(ui, 'ถ้าคงที่แบบนี้ทั้งปี')).toBe('ถ้าคงที่แบบนี้ทั้งปี฿31,133.83ประมาณการ ไม่ใช่การคาดการณ์ยอดขาย');

    expect(ui.queryAll('h2').map(heading => heading.textContent)).toEqual(['รายได้ตามแพ็กเกจ', 'ชุดบัญชีเสริม', 'รอบบิลที่จะถึง',
      'แพ็กเกจที่สิ้นสุดใน 30 วันที่ผ่านมา และยังไม่กลับมาจ่าย', 'สิทธิ์ทดลอง']);
    expect(ui.query('table.rp-plans')!.querySelectorAll('th').map(th => th.textContent)).toEqual(['แพ็กเกจ', 'สมาชิกที่จ่าย', 'ราคาอ้างอิง', 'ก่อนหัก', 'หลังหัก', 'สัดส่วน']);
    expect(rows(ui, 'rp-plans')).toEqual([
      ['Starter', '6', '฿199.00', '฿1,194.00', '฿948.50', '38.7%'],
      ['Pro', '5', '฿299.00', '฿1,495.00', '฿1,187.62', '48.4%'],
      ['Business', '1', '฿399.00', '฿399.00', '฿316.97', '12.9%']]);
    expect(ui.query('table.rp-plans')!.querySelector('tfoot')!.querySelectorAll('td').map(td => td.textContent)).toEqual(['รวม', '12', '—', '฿3,088.00', '฿2,453.08', '100%']);
    expect(ui.queryAll('th').every(th => th.getAttribute('scope') === 'col')).toBe(true);
    const wraps = ui.queryAll('.table-wrap'); expect(wraps).toHaveLength(3);
    for (const wrap of wraps) { expect(wrap.getAttribute('tabindex')).toBe('0'); expect(wrap.getAttribute('aria-label')).toContain('เลื่อนแนวนอนได้'); }

    const sets = section(ui, 'ชุดบัญชีเสริม');
    for (const text of ['สมาชิกที่ซื้อ 2 คน · รวม 3 ชุด', 'รายได้ต่อเดือน ฿178.00 ก่อนหัก · ฿141.40 หลังหัก', 'มีปัญหาการชำระเงิน (ยังไม่นับเป็นรายได้): 1 คน',
      'ปิดการต่ออายุไว้: 0 คน', 'หมดอายุใน 30 วันที่ผ่านมา: 2 คน']) expect(sets).toContain(text);

    const due = section(ui, 'รอบบิลที่จะถึง');
    expect(due).toContain('ใน 7 วัน 2 คน รวม ฿498.00 (ก่อนหัก)'); expect(due).toContain('ใน 30 วัน 7 คน รวม ฿1,691.00 (ก่อนหัก)');
    expect(ui.query('table.rp-due')!.querySelectorAll('th').map(th => th.textContent)).toEqual(['สมาชิก', 'แพ็กเกจ', 'วันที่สิทธิ์รอบนี้สิ้นสุด']);
    expect(rows(ui, 'rp-due')).toEqual([
      ['due1@example.comร้านใกล้ต่ออายุ', 'Starter', bangkok('2026-12-05T03:00:00.000Z')],
      ['due2@example.com', 'Pro', bangkok('2026-12-08T10:30:00.000Z')]]);

    expect(section(ui, 'แพ็กเกจที่สิ้นสุดใน 30 วันที่ผ่านมา และยังไม่กลับมาจ่าย')).toContain('2 คน · รายได้ที่หายไปประมาณ ฿498.00 ต่อเดือน (ก่อนหัก)');
    expect(rows(ui, 'rp-lapsed')).toEqual([
      ['gone@example.comร้านหยุดจ่าย', 'Pro', bangkok('2026-12-01T00:00:00.000Z')],
      ['paused@example.com', 'Starter', bangkok('2026-11-20T12:00:00.000Z')]]);

    const trials = section(ui, 'สิทธิ์ทดลอง');
    for (const text of ['ใช้สิทธิ์ทดลองอยู่ตอนนี้ 4 คน (Starter 1 · Pro 3 · Business 0)', 'ในจำนวนนี้มีแพ็กเกจที่ซื้อเองอยู่แล้ว 1 คน',
      'สิทธิ์ทดลองสิ้นสุดใน 30 วันที่ผ่านมา 5 คน · ตอนนี้จ่ายเงินอยู่ 2 คน (40%)', 'สิทธิ์ทดลองที่สิ้นสุดแล้วทั้งหมด 20 คน · ตอนนี้จ่ายเงินอยู่ 3 คน (15%)']) expect(trials).toContain(text);

    const notices = ui.queryAll('.notice').map(notice => notice.textContent);
    for (const note of REVENUE_NOTES) expect(notices).toContain(note);
    noBrokenText(ui);
  });

  it('warns while the cost settings are still the defaults', async () => {
    const { ui, setReport } = await openRevenue({ first: report({ settingsSaved: false }) });
    expect(ui.query('.rp-warning')!.textContent).toBe(warning);
    setReport(report()); await refresh(ui);
    expect(ui.query('.rp-warning')).toBeNull();
  });

  it('shows the empty states and a dash for every null percent', async () => {
    const { ui } = await openRevenue({ first: report({
      members: { total: 0, paying: 0, payingPercent: null },
      monthly: { grossThb: 0, netThb: 0, netUsd: 0, plansGrossThb: 0, plansNetThb: 0, extraSetsGrossThb: 0, extraSetsNetThb: 0, netPerPayingThb: null, yearlyNetThb: 0 },
      plans: ['STARTER', 'PRO', 'BUSINESS'].map(plan => ({ plan, members: 0, priceThb: 199, grossThb: 0, netThb: 0, sharePercent: null, dueIn7Days: 0, dueIn30Days: 0, lapsed30Days: 0 })),
      extraSets: { members: 0, sets: 0, grossThb: 0, netThb: 0, billingIssue: 0, notRenewing: 0, expired30Days: 0 },
      dueSoon: { members7Days: 0, grossThb7Days: 0, members30Days: 0, grossThb30Days: 0, list: [] },
      lapsed: { members30Days: 0, grossThb30Days: 0, list: [] },
      trials: { activeNow: 0, activeByPlan: { STARTER: 0, PRO: 0, BUSINESS: 0 }, activeNowPaying: 0, ended30Days: 0, ended30DaysPaying: 0,
        conversion30DaysPercent: null, endedEver: 0, endedEverPaying: 0, conversionEverPercent: null } }) });
    expect(card(ui, 'สมาชิกที่จ่ายเงินอยู่')).toBe('สมาชิกที่จ่ายเงินอยู่0 คน— ของสมาชิกทั้งหมด 0 คน');
    expect(card(ui, 'รายได้เฉลี่ยต่อสมาชิกที่จ่ายเงิน')).toContain('—');
    expect(rows(ui, 'rp-plans').map(row => row.at(-1))).toEqual(['—', '—', '—']);
    expect(ui.query('table.rp-plans')!.querySelector('tfoot')!.querySelectorAll('td').at(-1)!.textContent).toBe('—');
    expect(ui.query('table.rp-due')).toBeNull(); expect(ui.query('table.rp-lapsed')).toBeNull();
    expect(ui.text()).toContain('ไม่มีรอบบิลที่จะถึงใน 7 วัน');
    expect(ui.text()).toContain('ไม่มีแพ็กเกจที่สิ้นสุดใน 30 วันที่ผ่านมาโดยยังไม่กลับมาจ่าย');
    expect(section(ui, 'สิทธิ์ทดลอง')).toContain('ตอนนี้จ่ายเงินอยู่ 0 คน (—)');
    noBrokenText(ui);
  });

  it('opens a member from the renewal and lapsed lists', async () => {
    const { ui } = await openRevenue();
    const members = ui.queryAll('.rp-member'); expect(members).toHaveLength(4);
    await members[0].click(); await flush();
    expect(ui.requestsTo('member').at(-1)!.body).toEqual({ userId: 'user-due-1' });
    expect(ui.query('.drawer')).not.toBeNull();
    await ui.button('ปิด').click();
    await ui.queryAll('.rp-member')[2].click(); await flush();
    expect(ui.requestsTo('member').at(-1)!.body).toEqual({ userId: 'user-lapsed-1' });
  });

  it('prints a dash for missing values and survives partial or malformed responses', async () => {
    const { ui, setReport } = await openRevenue({ first: report({
      monthly: { netThb: null, netUsd: 'x' }, members: {}, plans: [{ plan: 'GOLD', members: null }, 'x', null],
      dueSoon: { list: [{ userId: 'user-x', email: null, displayName: 'ไม่มีอีเมล', plan: 'GOLD', at: 'not a date' }, { email: 'no-id@example.com' }] },
      lapsed: { list: 'x' }, trials: { activeByPlan: null }, extraSets: [], asOf: 'not a date' }) });
    expect(card(ui, 'รายได้ต่อเดือนโดยประมาณ (หลังหัก VAT และค่าธรรมเนียมร้านค้า)')).toBe('รายได้ต่อเดือนโดยประมาณ (หลังหัก VAT และค่าธรรมเนียมร้านค้า)—ก่อนหัก —');
    expect(rows(ui, 'rp-plans')).toEqual([['แพ็กเกจอื่น', '—', '—', '—', '—', '—']]);
    expect(rows(ui, 'rp-due')).toEqual([['ไม่มีอีเมล', 'แพ็กเกจอื่น', '—']]);
    expect(section(ui, 'สิทธิ์ทดลอง')).toContain('ใช้สิทธิ์ทดลองอยู่ตอนนี้ — คน (Starter — · Pro — · Business —)');
    expect(ui.query('.refresh-status')!.textContent).toContain('ยังไม่มีข้อมูลที่ยืนยันแล้ว');
    noBrokenText(ui);

    for (const broken of [{}, { asOf: 5 }, { monthly: 'x', plans: {}, extraSets: null, dueSoon: [], lapsed: 3, trials: 'x', notes: [null, 3, 'ok'], members: [] }]) {
      setReport(broken); await refresh(ui);
      expect(ui.query('.rp-revenue'), JSON.stringify(broken)).not.toBeNull(); expect(ui.query('.error')).toBeNull(); noBrokenText(ui);
      expect(ui.text()).toContain('รายได้ต่อเดือนโดยประมาณ'); expect(ui.text()).toContain('ยังไม่มีข้อมูลรายได้ตามแพ็กเกจ');
    }
  });

  it('shows a refused report in the core error banner in Thai, with a working retry', async () => {
    const { ui, setReport } = await openRevenue({ navigate: false });
    setReport(() => reply({ code: 'ADMIN_REVENUE_UNAVAILABLE' }, 503));
    await ui.clickNav('รายได้');
    expect(ui.query('.error')!.textContent).toContain('ยังโหลดข้อมูลรายได้ไม่ได้ กรุณาลองใหม่');
    expect(ui.text()).not.toContain('กำลังโหลดข้อมูล…');
    const slow = deferred<AdminReply>(); setReport(() => slow.promise);
    void ui.button('ลองโหลดใหม่').click(); await flush();
    expect(ui.text()).toContain('กำลังโหลดข้อมูล…');
    slow.resolve(reply({ code: 'ADMIN_OWNER_REQUIRED' }, 403)); await flush();
    expect(ui.query('.error')!.textContent).toContain('เฉพาะเจ้าของระบบดูรายได้ได้'); expect(ui.query('.error')!.textContent).not.toContain('สิทธิ์ทดลอง');
    setReport(() => reply({ code: 'ADMIN_FILTER_INVALID' }, 400)); await refresh(ui);
    expect(ui.query('.error')!.textContent).toContain('คำขอรายงานรายได้ไม่ถูกต้อง กรุณาโหลดหน้านี้ใหม่');
    setReport(() => reply({ code: 'ADMIN_SOMETHING_NEW' }, 500)); await refresh(ui);
    expect(ui.query('.error')!.textContent).toContain('ยังโหลดข้อมูลรายได้ไม่ได้ กรุณาลองใหม่');
    setReport(report()); await ui.button('ลองโหลดใหม่').click(); await flush();
    expect(ui.query('.error')).toBeNull(); expect(card(ui, 'ถ้าคงที่แบบนี้ทั้งปี')).toContain('฿31,133.83');
  });

  it('never paints a report that arrives after the administrator moved to another view', async () => {
    const { ui, setReport } = await openRevenue({ navigate: false });
    const slow = deferred<AdminReply>(); setReport(() => slow.promise);
    void ui.clickNav('รายได้'); await flush();
    await ui.controls.navigate('members'); await flush();
    slow.resolve(reply(report({ monthly: { ...REVENUE_SAMPLE_RESPONSE.monthly, yearlyNetThb: 777 } }))); await flush();
    expect(ui.query('h1')!.textContent).toBe('สมาชิก'); expect(ui.query('.rp-revenue')).toBeNull(); expect(ui.text()).not.toContain('฿777.00');
    setReport(report({ monthly: { ...REVENUE_SAMPLE_RESPONSE.monthly, yearlyNetThb: 5 } })); await ui.clickNav('รายได้');
    expect(card(ui, 'ถ้าคงที่แบบนี้ทั้งปี')).toContain('฿5.00'); expect(ui.text()).not.toContain('฿777.00');
  });
});
