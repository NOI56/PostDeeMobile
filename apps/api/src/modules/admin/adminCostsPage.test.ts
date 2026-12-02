import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { deferred, flush, openAdminBrowser, reply, type AdminBrowser, type AdminReply, type AdminRequest, type TestElement } from './adminBrowserHarness.mjs';

// The owner-only "ต้นทุนและกำไร" page (web/admin-costs.js) run against fixture
// responses in the shape of POST /admin/api/costs/report and costs/settings.
const notes = [
  'ตัวเลขทั้งหมดเป็นประมาณการจากการใช้งานที่บันทึกไว้และยอดที่เจ้าของระบบกรอก ไม่ใช่ใบแจ้งหนี้',
  'รายได้คิดจากราคาอ้างอิงของประเทศไทยหลังหัก VAT และค่าธรรมเนียมร้านค้า ราคาจริงในแต่ละประเทศอาจต่างออกไป',
  'แพ็กเกจและจำนวนชุดบัญชีที่เชื่อมเป็นสถานะปัจจุบัน ไม่ใช่สถานะย้อนหลังของเดือนที่เลือก',
  'สมาชิกที่ได้สิทธิ์ทดลองนับตามแพ็กเกจที่ซื้อจริง จึงไม่มีรายได้จากสิทธิ์ทดลอง',
  'ยังไม่รวมค่า SMS ยืนยันเบอร์โทร ภาษี และค่าใช้จ่ายที่ยังไม่ได้กรอก'
];
const settings = () => ({
  thbPerUsd: 34, storeFeePercent: 15, vatPercent: 7, planPriceThb: { STARTER: 199, PRO: 299, BUSINESS: 399 },
  postingProvider: { baseMonthlyUsd: 49, includedGroups: 20, extraGroupUsd: 2 },
  lines: [
    { id: 'ai', label: 'AI แคปชันและถอดเสียง', amount: null, currency: 'USD', basis: 'CAPTION_CREDITS' },
    { id: 'storage', label: 'พื้นที่เก็บไฟล์วิดีโอ', amount: 12.5, currency: 'USD', basis: 'UPLOAD_BYTES' },
    { id: 'server', label: 'เซิร์ฟเวอร์และฐานข้อมูล', amount: 1234.5, currency: 'THB', basis: 'FIXED' },
    { id: 'bot', label: 'ผู้ช่วยตอบแชท', amount: 5, currency: 'USD', basis: 'BOT_REPLIES' }
  ]
});
const plan = (name: string, members: number, active: number, usage: number, revenue: number) => ({
  plan: name, members, active, usageCostThb: usage, revenueThb: revenue, contributionThb: revenue - usage,
  usageCostPerMemberThb: usage / members, revenuePerMemberThb: revenue / members, contributionPerMemberThb: (revenue - usage) / members
});
const report = (extra: Record<string, unknown> = {}) => ({
  month: '2026-12', currentMonth: true,
  window: { from: '2026-12-01T00:00:00.000Z', until: '2026-12-02T08:00:00.000Z', timezone: 'UTC' },
  asOf: '2026-12-02T07:59:30.000Z', checkedAt: '2026-12-02T08:00:00.000Z',
  settings: settings(), settingsSaved: false, settingsVersion: 3, settingsUpdatedAt: null,
  missing: ['ai'],
  members: { total: 1200, active: 450, paying: 12 },
  totals: { costThb: 12345.5, costUsd: 363.1, fixedCostThb: 3070.5, usageCostThb: 9275, revenueThb: 9876.54, profitThb: -2468.96,
    costPerMemberThb: 10.29, costPerActiveThb: 27.43, costPerPayingThb: 1028.79 },
  breakEven: { payingNow: 12, payingNeeded: 31, contributionPerPayingThb: 171.2, reason: null },
  provider: { groupsUsed: 17, includedGroups: 20, extraGroups: 0, baseThb: 1666, extraThb: 0, averagePerGroupThb: 98, extraGroupThb: 68, freeDeliveries: 1234, paidDeliveries: 210 },
  lines: [
    { id: 'ai', label: 'AI แคปชันและถอดเสียง', basis: 'CAPTION_CREDITS', amountThb: null, amountUsd: null, units: 412, perUnitThb: null, allocated: 'USAGE' },
    { id: 'storage', label: 'พื้นที่เก็บไฟล์วิดีโอ', basis: 'UPLOAD_BYTES', amountThb: 425, amountUsd: 12.5, units: 85.25, perUnitThb: 4.9853, allocated: 'USAGE' },
    { id: 'server', label: 'เซิร์ฟเวอร์และฐานข้อมูล', basis: 'FIXED', amountThb: 1234.5, amountUsd: 36.31, units: 0, perUnitThb: null, allocated: 'FIXED' },
    { id: 'bot', label: 'ผู้ช่วยตอบแชท', basis: 'BOT_REPLIES', amountThb: 170, amountUsd: 5, units: 0, perUnitThb: null, allocated: 'FIXED' }
  ],
  plans: [plan('BASIC', 1188, 440, 1200, 0), plan('STARTER', 6, 5, 300, 948.66), plan('PRO', 5, 5, 1500, 1182.15), plan('BUSINESS', 1, 1, 120, 315.48)],
  top: [
    { userId: 'user-heavy', email: 'heavy@example.com', displayName: 'ร้านขายดี', plan: 'PRO', groups: 2, captionCredits: 40, freeDeliveries: 0,
      paidDeliveries: 55, uploadGb: 3.2, botReplies: 0, usageCostThb: 412.75, revenueThb: 236.43, contributionThb: -176.32 },
    { userId: 'user-good', email: 'good@example.com', displayName: null, plan: 'BUSINESS', groups: 1, captionCredits: 10, freeDeliveries: 0,
      paidDeliveries: 20, uploadGb: 1.125, botReplies: 2, usageCostThb: 120, revenueThb: 315.48, contributionThb: 195.48 }
  ],
  lossMakingPaying: 1,
  notes,
  ...extra
});

type Fixture = { ui: AdminBrowser; reports(): AdminRequest[]; setReport(next: Record<string, unknown> | (() => AdminReply | Promise<AdminReply>)): void };
const openCosts = async (options: { role?: 'OWNER' | 'VIEWER'; navigate?: boolean; first?: Record<string, unknown> } = {}): Promise<Fixture> => {
  let current: () => AdminReply | Promise<AdminReply> = () => reply(options.first ?? report());
  const ui = await openAdminBrowser({ pageFiles: ['admin-costs.js'], role: options.role,
    routes: { 'costs/report': () => current(), 'costs/settings': request => reply({ status: 'ok', settings: request.body.settings, settingsVersion: 4, settingsUpdatedAt: '2026-12-02T08:00:01.000Z' }) } });
  if (options.navigate ?? true) await ui.clickNav('ต้นทุนและกำไร');
  return { ui, reports: () => ui.requestsTo('costs/report'),
    setReport: next => { current = typeof next === 'function' ? next as () => AdminReply : () => reply(next); } };
};
const refresh = async (ui: AdminBrowser) => { await ui.button('รีเฟรชข้อมูล').click(); await flush(); };
const card = (ui: AdminBrowser, label: string) => ui.queryAll('.summary-item').find(item => item.querySelector('.muted')!.textContent === label)?.textContent ?? '';
const rows = (ui: AdminBrowser, table: string) => ui.query(`table.${table}`)!.querySelectorAll('tr').slice(1);
const field = (ui: AdminBrowser, key: string) => { const found = ui.query(`[data-focus=costs-${key}]`); if (!found) throw new Error(`Missing field ${key}`); return found; };
const type = async (ui: AdminBrowser, key: string, value: string) => { const input = field(ui, key); input.value = value; await input.emit('input'); };
const choose = async (select: TestElement, value: string) => { select.value = value; await select.emit('change'); await flush(); };
const openEditor = async (ui: AdminBrowser) => { await ui.button('ตั้งค่าต้นทุน').click(); };
const noBrokenText = (ui: AdminBrowser) => {
  for (const word of ['undefined', 'null', 'NaN', 'Infinity', '[object Object]']) expect(ui.text(), word).not.toContain(word);
  expect(ui.text()).not.toContain('แสดงหน้านี้ไม่ได้');
};

describe('administrator cost and profit page', () => {
  beforeEach(() => { vi.useFakeTimers(); vi.setSystemTime(new Date('2026-12-02T08:00:00Z')); });
  afterEach(() => { vi.useRealTimers(); });

  it('appears right after the report view for owners and not at all for viewers', async () => {
    const { ui } = await openCosts({ navigate: false });
    const labels = ui.navLabels(); expect(labels[labels.indexOf('รายงาน') + 1]).toBe('ต้นทุนและกำไร');

    const viewer = await openCosts({ role: 'VIEWER', navigate: false });
    expect(viewer.ui.navLabels()).not.toContain('ต้นทุนและกำไร');
    await viewer.ui.controls.navigate('costs'); await flush();
    expect(viewer.ui.state().view).toBe('members'); expect(viewer.reports()).toHaveLength(0);
  });

  it('loads the current month and renders every section with formatted numbers', async () => {
    const { ui, reports } = await openCosts();
    expect(reports()).toHaveLength(1); expect(reports()[0].method).toBe('POST'); expect(reports()[0].body).toEqual({ month: '2026-12' });
    expect(ui.query('h1')!.textContent).toBe('ต้นทุนและกำไร');
    const month = field(ui, 'month');
    expect(month.querySelectorAll('option').map(option => [option.getAttribute('value'), option.textContent])).toEqual([
      ['2026-12', 'เดือนนี้ (ถึงตอนนี้)'], ['2026-11', '2026-11'], ['2026-10', '2026-10'], ['2026-09', '2026-09'], ['2026-08', '2026-08'], ['2026-07', '2026-07']]);
    expect(ui.text()).toContain('เดือน (UTC)'); expect(ui.text()).toContain('ข้อมูลเดือน 2026-12');
    expect(ui.query('.refresh-status')!.textContent).toContain('อ้างอิงข้อมูลเมื่อ');

    expect(card(ui, 'ต้นทุนรวมต่อเดือน')).toContain('฿12,345.50'); expect(card(ui, 'ต้นทุนรวมต่อเดือน')).toContain('≈ $363.10');
    expect(card(ui, 'รายได้สุทธิประมาณการต่อเดือน')).toContain('฿9,876.54');
    expect(card(ui, 'ขาดทุนประมาณการ')).toBe('ขาดทุนประมาณการ฿2,468.96'); expect(card(ui, 'กำไรประมาณการ')).toBe('');
    expect(card(ui, 'ต้นทุนต่อสมาชิกทั้งหมด')).toBe('ต้นทุนต่อสมาชิกทั้งหมด฿10.291,200 คน');
    expect(card(ui, 'ต้นทุนต่อคนที่ใช้งาน')).toBe('ต้นทุนต่อคนที่ใช้งาน฿27.43450 คน');
    expect(card(ui, 'ต้นทุนต่อคนที่จ่ายเงิน')).toBe('ต้นทุนต่อคนที่จ่ายเงิน฿1,028.7912 คน');
    expect(card(ui, 'จุดคุ้มทุน')).toBe('จุดคุ้มทุนต้องมีลูกค้าจ่ายเงินประมาณ 31 คน (ตอนนี้ 12 คน)');

    const provider = ui.query('.costs-provider')!;
    expect(provider.querySelector('h2')!.textContent).toBe('ผู้ให้บริการโพสต์ของลูกค้าเสียเงิน');
    expect(provider.textContent).toContain('ใช้ไป 17 จาก 20 ชุดบัญชีที่รวมในค่าเหมา');
    const progress = provider.querySelector('progress')!; expect(progress.getAttribute('max')).toBe('20'); expect(progress.getAttribute('value')).toBe('17');
    expect(provider.textContent).toContain('เฉลี่ย ฿98.00 ต่อชุดต่อเดือน');
    expect(provider.textContent).toContain('โพสต์ของสมาชิกฟรีที่ส่งสำเร็จเดือนนี้: 1,234');

    const headings = ui.queryAll('h2').map(heading => heading.textContent);
    expect(headings).toEqual(['ผู้ให้บริการโพสต์ของลูกค้าเสียเงิน', 'แยกตามแพ็กเกจ', 'รายการต้นทุนต่อเดือน', 'สมาชิกที่ต้นทุนสูงสุด 20 อันดับ']);
    expect(ui.query('table.costs-plans')!.querySelectorAll('th').map(th => th.textContent)).toEqual(['แพ็กเกจ', 'สมาชิก', 'ใช้งานในเดือน', 'ต้นทุนตามการใช้ต่อคน', 'รายได้สุทธิต่อคน', 'กำไรก่อนค่าคงที่ต่อคน', 'กำไรก่อนค่าคงที่รวม']);
    expect(ui.queryAll('th').every(th => th.getAttribute('scope') === 'col')).toBe(true);
    const wraps = ui.queryAll('.table-wrap'); expect(wraps).toHaveLength(3);
    for (const wrap of wraps) { expect(wrap.getAttribute('tabindex')).toBe('0'); expect(wrap.getAttribute('aria-label')).toContain('เลื่อนแนวนอนได้'); }
    const plans = rows(ui, 'costs-plans').map(row => row.querySelectorAll('td').map(td => td.textContent));
    expect(plans.map(row => row[0])).toEqual(['ฟรี', 'Starter', 'Pro', 'Business']);
    expect(plans[0]).toEqual(['ฟรี', '1,188', '440', '฿1.01', '฿0.00', '-฿1.01', '-฿1,200.00']);
    expect(plans[1]).toEqual(['Starter', '6', '5', '฿50.00', '฿158.11', '฿108.11', '฿648.66']);
    expect(rows(ui, 'costs-plans')[0].querySelectorAll('td')[1].classList.contains('num')).toBe(true);

    const lines = rows(ui, 'costs-lines').map(row => row.querySelectorAll('td').map(td => td.textContent));
    expect(lines[0]).toEqual(['ค่าเหมาผู้ให้บริการโพสต์ของลูกค้าเสียเงิน', '฿1,666.00 (≈ $49.00)', 'ค่าคงที่', '17 ชุดบัญชี', '—']);
    expect(lines[1]).toEqual(['AI แคปชันและถอดเสียง', 'ยังไม่ได้กรอก', 'ตามเครดิต AI แคปชันที่ใช้', '412 เครดิต', '—']);
    expect(lines[2]).toEqual(['พื้นที่เก็บไฟล์วิดีโอ', '฿425.00 (≈ $12.50)', 'ตามขนาดไฟล์ที่อัปโหลด (GB)', '85.25 GB', '฿4.9853 ต่อ GB']);
    expect(lines[3]).toEqual(['เซิร์ฟเวอร์และฐานข้อมูล', '฿1,234.50 (≈ $36.31)', 'ค่าคงที่ ไม่ขึ้นกับการใช้', '—', '—']);
    expect(lines[4]).toEqual(['ผู้ช่วยตอบแชท', '฿170.00 (≈ $5.00)', 'ตามจำนวนคำตอบของผู้ช่วย AIเดือนนี้ยังไม่มีการใช้ จึงนับเป็นค่าคงที่', '0 คำตอบ', '—']);
    expect(lines).toHaveLength(5);

    expect(ui.text()).toContain('ลูกค้าจ่ายเงินที่ต้นทุนสูงกว่ารายได้: 1 คน');
    expect(ui.query('table.costs-top')!.querySelectorAll('th').map(th => th.textContent)).toEqual(['สมาชิก', 'แพ็กเกจที่ซื้อ', 'ชุดบัญชี', 'AI (เครดิต)', 'โพสต์ที่ส่งสำเร็จ', 'อัปโหลด (GB)', 'ต้นทุนตามการใช้', 'รายได้สุทธิ', 'ส่วนต่าง']);
    const top = rows(ui, 'costs-top').map(row => row.querySelectorAll('td').map(td => td.textContent));
    expect(top[0]).toEqual(['ร้านขายดีheavy@example.com', 'Pro', '2', '40', '55', '3.2', '฿412.75', '฿236.43', '-฿176.32ขาดทุน']);
    expect(top[1]).toEqual(['good@example.com', 'Business', '1', '10', '20', '1.125', '฿120.00', '฿315.48', '฿195.48']);
    const notices = ui.queryAll('.notice').map(notice => notice.textContent);
    for (const note of notes) expect(notices).toContain(note);
    noBrokenText(ui);
  });

  it('shows the unsaved-defaults and missing-amount notices only while they apply', async () => {
    const defaultsText = 'ตัวเลขนี้ใช้ค่าเริ่มต้นที่ระบบใส่ไว้ให้ ยังไม่ได้ยืนยันจากเจ้าของระบบ กด “ตั้งค่าต้นทุน” เพื่อใส่ยอดจริง';
    const { ui, setReport } = await openCosts({ first: report({ missing: ['ai', 'posting-provider'] }) });
    const notices = () => ui.queryAll('.notice').map(notice => notice.textContent);
    expect(notices()).toContain(defaultsText);
    expect(notices()).toContain('ยังไม่รวมในยอด เพราะยังไม่ได้กรอก: AI แคปชันและถอดเสียง, ผู้ให้บริการโพสต์ของลูกค้าเสียเงิน');
    setReport(report({ settingsSaved: true, settingsVersion: 4, missing: [] })); await refresh(ui);
    expect(notices()).not.toContain(defaultsText); expect(ui.text()).not.toContain('ยังไม่รวมในยอด');
    setReport(report({ settingsSaved: true, missing: ['free-posting', 'unknown-line'] })); await refresh(ui);
    // A missing line the report no longer lists is still named, by its id.
    expect(notices()).toContain('ยังไม่รวมในยอด เพราะยังไม่ได้กรอก: free-posting, unknown-line');
  });

  it('explains each break-even case', async () => {
    const { ui, setReport } = await openCosts();
    setReport(report({ breakEven: { payingNow: 0, payingNeeded: null, contributionPerPayingThb: null, reason: 'NO_PAYING_MEMBERS' } })); await refresh(ui);
    expect(card(ui, 'จุดคุ้มทุน')).toBe('จุดคุ้มทุนยังไม่มีลูกค้าจ่ายเงิน จึงยังคำนวณไม่ได้');
    setReport(report({ breakEven: { payingNow: 12, payingNeeded: null, contributionPerPayingThb: -20, reason: 'NEGATIVE_CONTRIBUTION' } })); await refresh(ui);
    expect(card(ui, 'จุดคุ้มทุน')).toBe('จุดคุ้มทุนลูกค้าจ่ายเงินแต่ละคนยังมีต้นทุนสูงกว่ารายได้ จึงยังไม่มีจุดคุ้มทุน');
    setReport(report({ breakEven: { payingNow: 1250, payingNeeded: 1500, contributionPerPayingThb: 20, reason: null } })); await refresh(ui);
    expect(card(ui, 'จุดคุ้มทุน')).toBe('จุดคุ้มทุนต้องมีลูกค้าจ่ายเงินประมาณ 1,500 คน (ตอนนี้ 1,250 คน)');
    setReport(report({ totals: { ...report().totals, profitThb: 50.5 } })); await refresh(ui);
    expect(card(ui, 'กำไรประมาณการ')).toBe('กำไรประมาณการ฿50.50'); expect(ui.query('.costs-loss-card')).toBeNull();
  });

  it('warns near the included account sets and shows the over-limit cost', async () => {
    const { ui, setReport } = await openCosts();
    const near = 'ใกล้เต็มจำนวนที่รวมในค่าเหมา ชุดที่เกินคิดเพิ่มชุดละ ฿68.00 ต่อเดือน';
    expect(ui.query('.costs-provider')!.textContent).toContain(near);

    setReport(report({ provider: { ...report().provider, groupsUsed: 15 } })); await refresh(ui);
    expect(ui.query('.costs-provider')!.textContent).not.toContain('ใกล้เต็ม'); expect(ui.text()).not.toContain('เกินมา');

    setReport(report({ provider: { ...report().provider, groupsUsed: 16 } })); await refresh(ui);
    expect(ui.query('.costs-provider')!.textContent).toContain(near);

    setReport(report({ provider: { ...report().provider, groupsUsed: 23, extraGroups: 3, extraThb: 204, averagePerGroupThb: 81.3 } })); await refresh(ui);
    const provider = ui.query('.costs-provider')!.textContent;
    expect(provider).toContain('เกินมา 3 ชุด คิดเพิ่ม ฿204.00 ต่อเดือน'); expect(provider).toContain('ใช้ไป 23 จาก 20 ชุดบัญชีที่รวมในค่าเหมา');
    expect(ui.query('progress')!.getAttribute('value')).toBe('20');
    expect(rows(ui, 'costs-lines')[1].querySelectorAll('td').map(td => td.textContent)).toEqual(['ชุดบัญชีที่เกินค่าเหมา', '฿204.00 (≈ $6.00)', 'ตามจำนวนชุดบัญชีที่เชื่อม', '3 ชุดบัญชี', '฿68.00 ต่อชุด']);

    setReport(report({ provider: { ...report().provider, groupsUsed: 19, extraGroupThb: null } })); await refresh(ui);
    expect(ui.query('.costs-provider')!.textContent).toContain('ใกล้เต็มจำนวนที่รวมในค่าเหมา และยังไม่ได้กรอกค่าชุดที่เกิน');

    setReport(report({ provider: { ...report().provider, groupsUsed: 15, includedGroups: null, averagePerGroupThb: null } })); await refresh(ui);
    expect(ui.query('.costs-provider')!.textContent).toContain('ใช้ไป 15 ชุดบัญชี'); expect(ui.query('progress')).toBeNull();
    expect(ui.query('.costs-provider')!.textContent).not.toContain('เฉลี่ย');
    noBrokenText(ui);
  });

  it('flags loss-making rows in words and opens a member from the top table', async () => {
    const { ui, setReport } = await openCosts();
    const [heavy, good] = rows(ui, 'costs-top');
    const margin = (row: TestElement) => row.querySelectorAll('td').at(-1)!;
    expect(margin(heavy).classList.contains('costs-loss')).toBe(true); expect(margin(heavy).querySelector('.costs-flag')!.textContent).toBe('ขาดทุน');
    expect(margin(good).classList.contains('costs-loss')).toBe(false); expect(good.textContent).not.toContain('ขาดทุน');

    await ui.query('.costs-member')!.click(); await flush();
    expect(ui.requestsTo('member').at(-1)!.body).toEqual({ userId: 'user-heavy' });
    expect(ui.query('.drawer')).not.toBeNull();
    await ui.button('ปิด').click();

    // A free member has no revenue, so the amount shows without the loss flag: the flags match the count above the table.
    setReport(report({ top: [{ ...report().top[0], userId: 'user-free', plan: 'BASIC', revenueThb: 0, contributionThb: -88.5 }, report().top[0]] })); await refresh(ui);
    const [free, paying] = rows(ui, 'costs-top');
    expect(margin(free).textContent).toBe('-฿88.50'); expect(margin(free).classList.contains('costs-loss')).toBe(false);
    expect(margin(paying).querySelector('.costs-flag')!.textContent).toBe('ขาดทุน');

    setReport(report({ top: [], lossMakingPaying: 0 })); await refresh(ui);
    expect(ui.query('table.costs-top')).toBeNull();
    expect(ui.text()).toContain('ยังไม่มีสมาชิกที่มีต้นทุนตามการใช้ในเดือนนี้'); expect(ui.text()).toContain('ลูกค้าจ่ายเงินที่ต้นทุนสูงกว่ารายได้: 0 คน');
  });

  it('reloads the chosen month and keeps it through automatic refreshes', async () => {
    const { ui, reports } = await openCosts();
    await choose(field(ui, 'month'), '2026-11');
    expect(reports().at(-1)!.body).toEqual({ month: '2026-11' });
    expect(field(ui, 'month').querySelector('[selected]')!.getAttribute('value')).toBe('2026-11');
    // The administrator moves on from the select; the core pauses automatic refresh while a select has focus.
    ui.document.activeElement = null;
    await vi.advanceTimersByTimeAsync(60000);
    expect(reports()).toHaveLength(3); expect(reports().at(-1)!.body).toEqual({ month: '2026-11' });
    await choose(field(ui, 'month'), '2026-12');
    expect(reports().at(-1)!.body).toEqual({ month: '2026-12' });
  });

  it('prints a dash for missing values and survives partial or malformed responses', async () => {
    const { ui, setReport } = await openCosts({ first: report({
      totals: { costThb: null, costUsd: null, revenueThb: null, profitThb: null, costPerMemberThb: null, costPerActiveThb: null, costPerPayingThb: null },
      members: {}, breakEven: { payingNow: 0, payingNeeded: null, reason: null },
      provider: { groupsUsed: null, includedGroups: 20, extraGroups: null, averagePerGroupThb: null, extraGroupThb: null, freeDeliveries: null },
      lines: [{ id: 'ai', label: 'AI', basis: 'CAPTION_CREDITS', amountThb: 10, amountUsd: null, units: null, perUnitThb: null, allocated: 'USAGE' }],
      plans: [{ plan: 'BASIC', members: 0, active: 0, usageCostThb: 0, revenueThb: 0, contributionThb: 0, usageCostPerMemberThb: null, revenuePerMemberThb: null, contributionPerMemberThb: null }],
      top: [{ userId: 'user-x', email: 'x@example.com', displayName: null, plan: 'STARTER', usageCostThb: null }],
      lossMakingPaying: null }) });
    expect(card(ui, 'ต้นทุนรวมต่อเดือน')).toBe('ต้นทุนรวมต่อเดือน—'); expect(card(ui, 'กำไรประมาณการ')).toBe('กำไรประมาณการ—');
    expect(card(ui, 'ต้นทุนต่อสมาชิกทั้งหมด')).toBe('ต้นทุนต่อสมาชิกทั้งหมด—— คน'); expect(card(ui, 'จุดคุ้มทุน')).toBe('จุดคุ้มทุน—');
    expect(rows(ui, 'costs-plans')[0].querySelectorAll('td').map(td => td.textContent)).toEqual(['ฟรี', '0', '0', '—', '—', '—', '฿0.00']);
    expect(rows(ui, 'costs-lines')[1].querySelectorAll('td').map(td => td.textContent)).toEqual(['AI', '฿10.00', 'ตามเครดิต AI แคปชันที่ใช้', '—', '—']);
    expect(rows(ui, 'costs-top')[0].querySelectorAll('td').map(td => td.textContent)).toEqual(['x@example.com', 'Starter', '—', '—', '—', '—', '—', '—', '—']);
    noBrokenText(ui);

    for (const broken of [{}, { month: '2026-12' }, { settings: null, totals: 'x', plans: 'x', lines: null, top: {}, notes: [null, 3, 'ok'], missing: 'ai', provider: [], window: { from: 'not a date' } }]) {
      setReport(broken); await refresh(ui);
      expect(ui.query('.costs'), JSON.stringify(broken)).not.toBeNull(); expect(ui.query('.error')).toBeNull(); noBrokenText(ui);
      expect(ui.text()).toContain('ต้นทุนรวมต่อเดือน');
    }
  });

  it('opens the editor with the current settings and pauses the automatic refresh while it is open', async () => {
    const { ui, reports } = await openCosts();
    await openEditor(ui);
    expect(ui.query('.costs-editor')).not.toBeNull(); expect(ui.query('table')).toBeNull(); expect(ui.findButton('ตั้งค่าต้นทุน')).toBeNull();
    expect(ui.document.activeElement).toBe(field(ui, 'thbPerUsd'));
    expect(ui.text()).toContain('คัดลอกยอดจากใบแจ้งหนี้ของเดือนล่าสุดมาใส่ได้เลย ช่องที่เว้นว่างจะไม่ถูกนับ และหน้าหลักจะบอกว่ายังไม่ได้กรอก');
    expect(Object.fromEntries(['thbPerUsd', 'storeFeePercent', 'vatPercent', 'price-STARTER', 'price-PRO', 'price-BUSINESS', 'baseMonthlyUsd', 'includedGroups', 'extraGroupUsd']
      .map(key => [key, field(ui, key).value]))).toEqual({ thbPerUsd: '34', storeFeePercent: '15', vatPercent: '7', 'price-STARTER': '199', 'price-PRO': '299',
      'price-BUSINESS': '399', baseMonthlyUsd: '49', includedGroups: '20', extraGroupUsd: '2' });
    expect(ui.queryAll('.costs-line')).toHaveLength(4);
    expect([0, 1, 2, 3].map(index => [field(ui, `line-${index}-label`).value, field(ui, `line-${index}-amount`).value])).toEqual([
      ['AI แคปชันและถอดเสียง', ''], ['พื้นที่เก็บไฟล์วิดีโอ', '12.5'], ['เซิร์ฟเวอร์และฐานข้อมูล', '1234.5'], ['ผู้ช่วยตอบแชท', '5']]);
    expect(field(ui, 'line-2-currency').querySelector('[selected]')!.getAttribute('value')).toBe('THB');
    expect(field(ui, 'line-1-basis').querySelector('[selected]')!.getAttribute('value')).toBe('UPLOAD_BYTES');
    // Every input and select sits inside its own visible label.
    expect(ui.queryAll('label').filter(label => label.querySelector('input') || label.querySelector('select')).length).toBe(ui.query('.costs-editor')!.querySelectorAll('input, select').length);

    expect(ui.button('รีเฟรชข้อมูล').disabled).toBe(true);
    expect(ui.query('.refresh-status')!.textContent).toContain('พักการรีเฟรชระหว่างทำรายการ');
    ui.document.activeElement = null;
    await vi.advanceTimersByTimeAsync(180000);
    expect(reports()).toHaveLength(1);
    await ui.button('ยกเลิก').click();
    expect(ui.query('.costs-editor')).toBeNull(); expect(ui.document.activeElement).toBe(ui.button('ตั้งค่าต้นทุน'));
    await vi.advanceTimersByTimeAsync(60000);
    expect(reports()).toHaveLength(2);
  });

  it('adds and removes cost lines up to the limit of 20 with unique ids', async () => {
    const { ui } = await openCosts();
    await openEditor(ui);
    await ui.button('เพิ่มรายการ').click();
    expect(ui.queryAll('.costs-line')).toHaveLength(5); expect(ui.document.activeElement).toBe(field(ui, 'line-4-label'));
    expect(field(ui, 'line-4-label').value).toBe(''); expect(field(ui, 'line-4-amount').value).toBe('');
    await type(ui, 'line-4-label', 'ค่าโดเมน'); await type(ui, 'line-4-amount', '450');
    await choose(field(ui, 'line-4-currency'), 'THB');
    await type(ui, 'line-0-amount', '30');
    // Removing a line keeps what was typed in the others.
    await ui.queryAll('button').filter(item => item.textContent === 'ลบ')[1].click();
    expect(ui.queryAll('.costs-line')).toHaveLength(4);
    expect([0, 1, 2, 3].map(index => field(ui, `line-${index}-label`).value)).toEqual(['AI แคปชันและถอดเสียง', 'เซิร์ฟเวอร์และฐานข้อมูล', 'ผู้ช่วยตอบแชท', 'ค่าโดเมน']);
    expect(field(ui, 'line-0-amount').value).toBe('30'); expect(field(ui, 'line-3-currency').querySelector('[selected]')!.getAttribute('value')).toBe('THB');
    expect(ui.document.activeElement).toBe(ui.button('เพิ่มรายการ'));

    while (ui.queryAll('.costs-line').length < 20) await ui.button('เพิ่มรายการ').click();
    expect(ui.button('เพิ่มรายการ').disabled).toBe(true); expect(ui.text()).toContain('เพิ่มได้สูงสุด 20 รายการ');
    await ui.button('เพิ่มรายการ').click(); expect(ui.queryAll('.costs-line')).toHaveLength(20);
    for (let index = 4; index < 20; index++) await type(ui, `line-${index}-label`, `รายการ ${index}`);
    await ui.button('ตรวจสอบก่อนบันทึก').click(); await ui.button('บันทึก').click(); await flush();
    const sent = ui.requestsTo('costs/settings')[0].body.settings as { lines: { id: string }[] };
    const ids = sent.lines.map(line => line.id);
    expect(ids).toHaveLength(20); expect(new Set(ids).size).toBe(20);
    for (const id of ids) expect(id).toMatch(/^[a-z0-9-]{1,40}$/);
    expect(ids.slice(0, 4)).toEqual(['ai', 'server', 'bot', 'line-1']);
  });

  it('blocks the review step with a Thai message next to each invalid field', async () => {
    const { ui } = await openCosts();
    await openEditor(ui);
    const cases: [string, string, string][] = [
      ['thbPerUsd', '0', 'กรอกตัวเลขมากกว่า 0 และไม่เกิน 1,000'],
      ['thbPerUsd', '1000.5', 'กรอกตัวเลขมากกว่า 0 และไม่เกิน 1,000'],
      ['thbPerUsd', '', 'กรอกตัวเลขมากกว่า 0 และไม่เกิน 1,000'],
      ['storeFeePercent', '101', 'กรอกตัวเลขตั้งแต่ 0 ถึง 100'],
      ['vatPercent', 'เจ็ด', 'กรอกตัวเลขตั้งแต่ 0 ถึง 100'],
      ['price-PRO', '-1', 'กรอกตัวเลขตั้งแต่ 0 ถึง 1,000,000'],
      ['price-BUSINESS', '1000001', 'กรอกตัวเลขตั้งแต่ 0 ถึง 1,000,000'],
      ['baseMonthlyUsd', '10000001', 'กรอกตัวเลขตั้งแต่ 0 ถึง 10,000,000 หรือเว้นว่างไว้'],
      ['includedGroups', '2.5', 'กรอกจำนวนเต็มตั้งแต่ 0 ถึง 100,000 หรือเว้นว่างไว้'],
      ['includedGroups', '100001', 'กรอกจำนวนเต็มตั้งแต่ 0 ถึง 100,000 หรือเว้นว่างไว้'],
      ['extraGroupUsd', '1e3', 'กรอกตัวเลขตั้งแต่ 0 ถึง 10,000,000 หรือเว้นว่างไว้'],
      ['line-0-label', '   ', 'ใส่ชื่อรายการ 1–60 ตัวอักษร ในบรรทัดเดียว'],
      ['line-0-label', 'ก'.repeat(61), 'ใส่ชื่อรายการ 1–60 ตัวอักษร ในบรรทัดเดียว'],
      ['line-0-label', 'สองบรรทัด\nต่อกัน', 'ใส่ชื่อรายการ 1–60 ตัวอักษร ในบรรทัดเดียว'],
      ['line-1-amount', '12..5', 'กรอกตัวเลขตั้งแต่ 0 ถึง 10,000,000 หรือเว้นว่างไว้']
    ];
    for (const [key, bad, message] of cases) {
      const original = field(ui, key).value;
      await type(ui, key, bad); await ui.button('ตรวจสอบก่อนบันทึก').click();
      expect(ui.query('.review'), key).toBeNull(); expect(ui.findButton('บันทึก')).toBeNull();
      const input = field(ui, key);
      expect(input.value).toBe(bad); expect(input.getAttribute('aria-invalid')).toBe('true');
      expect(ui.query(`#${input.getAttribute('aria-describedby')}`)!.textContent, key).toBe(message);
      expect(ui.query('.costs-editor')!.querySelector('.error')!.textContent).toBe('ยังตรวจสอบไม่ผ่าน แก้ช่องที่มีข้อความแจ้งก่อน');
      expect(ui.document.activeElement).toBe(input);
      await type(ui, key, original);
    }
    expect(ui.requestsTo('costs/settings')).toHaveLength(0);
    await ui.button('ตรวจสอบก่อนบันทึก').click();
    expect(ui.query('.review')).not.toBeNull(); expect(ui.query('.costs-field-error')).toBeNull();
  });

  it('reviews and saves the exact settings with the loaded version, then reloads the report', async () => {
    const { ui, reports } = await openCosts();
    await openEditor(ui);
    await type(ui, 'thbPerUsd', '35.5'); await type(ui, 'storeFeePercent', '30'); await type(ui, 'vatPercent', '0');
    await type(ui, 'price-STARTER', '1,990'); await type(ui, 'baseMonthlyUsd', ''); await type(ui, 'includedGroups', ' '); await type(ui, 'extraGroupUsd', '$2.50');
    await type(ui, 'line-0-amount', '120'); await choose(field(ui, 'line-0-currency'), 'THB'); await choose(field(ui, 'line-0-basis'), 'FIXED');
    await type(ui, 'line-1-amount', '1,234.50'); await type(ui, 'line-3-label', '  ผู้ช่วยตอบแชท  '); await type(ui, 'line-3-amount', '');
    await ui.button('ตรวจสอบก่อนบันทึก').click();
    const review = ui.query('.review')!.textContent;
    for (const text of ['อัตราแลกเปลี่ยน (บาทต่อ 1 USD): 35.5', 'ค่าธรรมเนียมร้านค้า (%): 30', 'VAT (%): 0',
      'ราคาแพ็กเกจต่อเดือน (บาท): Starter ฿1,990.00 · Pro ฿299.00 · Business ฿399.00',
      'ค่าเหมาต่อเดือน (USD) ยังไม่ได้กรอก', 'จำนวนชุดบัญชีที่รวมในค่าเหมา ยังไม่ได้กรอก', 'ค่าชุดที่เกิน ต่อชุดต่อเดือน (USD) $2.50',
      'AI แคปชันและถอดเสียง: ฿120.00 · ค่าคงที่ ไม่ขึ้นกับการใช้', 'พื้นที่เก็บไฟล์วิดีโอ: $1,234.50 · ตามขนาดไฟล์ที่อัปโหลด (GB)',
      'เซิร์ฟเวอร์และฐานข้อมูล: ฿1,234.50 · ค่าคงที่ ไม่ขึ้นกับการใช้', 'ผู้ช่วยตอบแชท: ยังไม่ได้กรอก · ตามจำนวนคำตอบของผู้ช่วย AI']) expect(review).toContain(text);
    expect(ui.document.activeElement).toBe(ui.button('บันทึก'));
    // Going back keeps every typed value.
    await ui.button('กลับไปแก้ไข').click(); expect(field(ui, 'price-STARTER').value).toBe('1,990');
    await ui.button('ตรวจสอบก่อนบันทึก').click();

    const saving = deferred<AdminReply>(); ui.route('costs/settings', () => saving.promise);
    void ui.button('บันทึก').click(); await flush();
    expect(ui.button('กำลังบันทึก…').disabled).toBe(true); expect(ui.button('กลับไปแก้ไข').disabled).toBe(true);
    expect(ui.button('รีเฟรชข้อมูล').disabled).toBe(true);
    const sent = ui.requestsTo('costs/settings');
    expect(sent).toHaveLength(1); expect(sent[0].method).toBe('POST');
    expect(sent[0].body).toEqual({ expectedVersion: 3, settings: {
      thbPerUsd: 35.5, storeFeePercent: 30, vatPercent: 0, planPriceThb: { STARTER: 1990, PRO: 299, BUSINESS: 399 },
      postingProvider: { baseMonthlyUsd: null, includedGroups: null, extraGroupUsd: 2.5 },
      lines: [
        { id: 'ai', label: 'AI แคปชันและถอดเสียง', amount: 120, currency: 'THB', basis: 'FIXED' },
        { id: 'storage', label: 'พื้นที่เก็บไฟล์วิดีโอ', amount: 1234.5, currency: 'USD', basis: 'UPLOAD_BYTES' },
        { id: 'server', label: 'เซิร์ฟเวอร์และฐานข้อมูล', amount: 1234.5, currency: 'THB', basis: 'FIXED' },
        { id: 'bot', label: 'ผู้ช่วยตอบแชท', amount: null, currency: 'USD', basis: 'BOT_REPLIES' }
      ] } });
    saving.resolve(reply({ status: 'ok', settings: sent[0].body.settings, settingsVersion: 4, settingsUpdatedAt: '2026-12-02T08:00:01.000Z' })); await flush(); await flush(); await flush();
    expect(ui.query('.success')!.textContent).toBe('บันทึกค่าต้นทุนแล้ว');
    expect(ui.query('.costs-editor')).toBeNull(); expect(reports()).toHaveLength(2); expect(ui.query('table.costs-plans')).not.toBeNull();
  });

  it('keeps the editor and what was typed when the save is refused, and reloads after cancelling a conflict', async () => {
    const { ui, reports } = await openCosts();
    await openEditor(ui);
    ui.route('costs/settings', () => reply({ code: 'ADMIN_COSTS_INVALID' }, 400));
    await type(ui, 'thbPerUsd', '36'); await ui.button('ตรวจสอบก่อนบันทึก').click(); await ui.button('บันทึก').click(); await flush();
    expect(ui.query('.costs-editor')!.querySelector('.error')!.textContent).toBe('ตัวเลขหรือชื่อรายการไม่ถูกต้อง ตรวจช่องที่กรอกแล้วลองอีกครั้ง');
    expect(field(ui, 'thbPerUsd').value).toBe('36');

    ui.route('costs/settings', () => reply({ code: 'ADMIN_OWNER_REQUIRED' }, 403));
    await ui.button('ตรวจสอบก่อนบันทึก').click(); await ui.button('บันทึก').click(); await flush();
    expect(ui.query('.costs-editor')!.querySelector('.error')!.textContent).toBe('เฉพาะเจ้าของระบบดูหรือแก้ไขต้นทุนและกำไรได้');

    ui.route('costs/settings', () => reply({ code: 'ADMIN_COSTS_CHANGED' }, 409));
    await ui.button('ตรวจสอบก่อนบันทึก').click(); await ui.button('บันทึก').click(); await flush();
    expect(ui.query('.costs-editor')!.querySelector('.error')!.textContent).toBe('มีการบันทึกค่าใหม่จากหน้าต่างอื่นแล้ว โหลดข้อมูลล่าสุดก่อนแก้ไขอีกครั้ง');
    expect(field(ui, 'thbPerUsd').value).toBe('36'); expect(ui.query('.success')).toBeNull(); expect(reports()).toHaveLength(1);
    expect(ui.requestsTo('costs/settings').every(request => request.body.expectedVersion === 3)).toBe(true);
    await ui.button('ยกเลิก').click(); await flush();
    expect(ui.query('.costs-editor')).toBeNull(); expect(reports()).toHaveLength(2);
  });

  it('discards changes on cancel', async () => {
    const { ui, reports } = await openCosts();
    await openEditor(ui);
    await type(ui, 'thbPerUsd', '40'); await ui.button('เพิ่มรายการ').click(); await type(ui, 'line-0-label', 'เปลี่ยนชื่อ');
    await ui.button('ยกเลิก').click();
    expect(ui.query('table.costs-plans')).not.toBeNull(); expect(ui.requestsTo('costs/settings')).toHaveLength(0); expect(reports()).toHaveLength(1);
    await openEditor(ui);
    expect(field(ui, 'thbPerUsd').value).toBe('34'); expect(field(ui, 'line-0-label').value).toBe('AI แคปชันและถอดเสียง'); expect(ui.queryAll('.costs-line')).toHaveLength(4);
  });

  it('shows a loading line, then a refused report in the core error banner with a working retry', async () => {
    const { ui, setReport } = await openCosts({ navigate: false });
    setReport(() => reply({ code: 'ADMIN_COSTS_UNAVAILABLE' }, 503));
    await ui.clickNav('ต้นทุนและกำไร');
    expect(ui.query('.error')!.textContent).toContain('ยังโหลดหรือบันทึกข้อมูลต้นทุนไม่ได้ กรุณาลองใหม่');
    expect(ui.text()).not.toContain('กำลังโหลดข้อมูล…'); expect(ui.button('ตั้งค่าต้นทุน').disabled).toBe(true);
    // The core creates the page on its first load, so the loading line shows from the second load on.
    const slow = deferred<AdminReply>(); setReport(() => slow.promise);
    void ui.button('ลองโหลดใหม่').click(); await flush();
    expect(ui.text()).toContain('กำลังโหลดข้อมูล…'); expect(ui.button('ตั้งค่าต้นทุน').disabled).toBe(true);
    slow.resolve(reply({ code: 'ADMIN_COSTS_UNAVAILABLE' }, 503)); await flush();
    expect(ui.text()).not.toContain('กำลังโหลดข้อมูล…'); expect(ui.query('.error')).not.toBeNull();

    setReport(() => reply({ code: 'ADMIN_OWNER_REQUIRED' }, 403)); await refresh(ui);
    expect(ui.query('.error')!.textContent).toContain('เฉพาะเจ้าของระบบดูหรือแก้ไขต้นทุนและกำไรได้'); expect(ui.query('.error')!.textContent).not.toContain('สิทธิ์ทดลอง');
    setReport(() => reply({ code: 'ADMIN_FILTER_INVALID' }, 400)); await refresh(ui);
    expect(ui.query('.error')!.textContent).toContain('เลือกเดือนนี้ไม่ได้ เลือกเดือนจากรายการแล้วลองอีกครั้ง');
    setReport(() => reply({ code: 'ADMIN_SOMETHING_NEW' }, 500)); await refresh(ui);
    expect(ui.query('.error')!.textContent).toContain('ยังโหลดหรือบันทึกข้อมูลต้นทุนไม่ได้ กรุณาลองใหม่');

    setReport(report()); await ui.button('ลองโหลดใหม่').click(); await flush();
    expect(ui.query('.error')).toBeNull(); expect(card(ui, 'ต้นทุนรวมต่อเดือน')).toContain('฿12,345.50'); expect(ui.button('ตั้งค่าต้นทุน').disabled).toBe(false);
  });

  it('never paints a report that arrives after the administrator moved to another view', async () => {
    const { ui, setReport } = await openCosts({ navigate: false });
    const slow = deferred<AdminReply>(); setReport(() => slow.promise);
    void ui.clickNav('ต้นทุนและกำไร'); await flush();
    await ui.controls.navigate('members'); await flush();
    slow.resolve(reply(report({ totals: { ...report().totals, costThb: 777 } }))); await flush();
    expect(ui.query('h1')!.textContent).toBe('สมาชิก'); expect(ui.query('.costs')).toBeNull(); expect(ui.text()).not.toContain('฿777.00');
    setReport(report({ totals: { ...report().totals, costThb: 5 } })); await ui.clickNav('ต้นทุนและกำไร');
    expect(card(ui, 'ต้นทุนรวมต่อเดือน')).toContain('฿5.00'); expect(ui.text()).not.toContain('฿777.00');
  });
});
