import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { flush, openAdminBrowser, reply, type AdminBrowser, type AdminReply, type AdminRequest, type TestElement } from './adminBrowserHarness.mjs';

// The "ความจุและการขาย" page (web/admin-capacity.js) run against fixture responses in the
// shape of POST /admin/api/capacity/report and capacity/settings.
const defaults = () => ({
  sales: { STARTER: { mode: 'OPEN', cap: null }, PRO: { mode: 'OPEN', cap: null }, BUSINESS: { mode: 'OPEN', cap: null }, EXTRA_ACCOUNT_SETS: { mode: 'OPEN' } },
  alerts: { youtubePaid: { watch: 300, problem: 800 }, youtubeFree: { dailyCap: 5, watchPercent: 80 }, freeCredits: { monthlyCredits: 20, watchPercent: 80 },
    otherChannels: { watch: 1000, problem: 3000 }, failures: { watchCount: 10, watchPercent: 10, problemCount: 30, problemPercent: 25 }, planCapWatchPercent: 90 }
});
const check = (extra: Record<string, unknown>) => ({ id: 'x', kind: 'POSTS', platform: null, provider: null, plan: null, value: 0, attempts: null,
  watchAt: null, problemAt: null, level: 'OK', lastSentLevel: null, lastSentAt: null, ...extra });
const SENT = '2026-12-04T06:00:00.000Z';
const capacityReport = () => ({ checkedAt: '2026-12-04T07:45:00.000Z', windowHours: 24, checks: [
  check({ id: 'posts:YOUTUBE_SHORTS:PAID', platform: 'YOUTUBE_SHORTS', provider: 'PAID', value: 320, watchAt: 300, problemAt: 800, level: 'WATCH', lastSentLevel: 'WATCH', lastSentAt: SENT }),
  check({ id: 'posts:YOUTUBE_SHORTS:FREE', platform: 'YOUTUBE_SHORTS', provider: 'FREE', value: 5, watchAt: 4, problemAt: 5, level: 'PROBLEM' }),
  check({ id: 'credits:FREE', kind: 'FREE_CREDITS', provider: 'FREE', value: 3, watchAt: 16, problemAt: 20 }),
  check({ id: 'posts:TIKTOK', platform: 'TIKTOK', value: 40, watchAt: 1000, problemAt: 3000 }),
  check({ id: 'failures:INSTAGRAM_REELS', kind: 'FAILURES', platform: 'INSTAGRAM_REELS', value: 2, attempts: 40, watchAt: 10, problemAt: 30 }),
  check({ id: 'limitFailure:THREADS', kind: 'LIMIT_FAILURE', platform: 'THREADS', value: 1, watchAt: 1, level: 'WATCH' }),
  check({ id: 'planCap:PRO', kind: 'PLAN_CAP', plan: 'PRO', value: 12, watchAt: 9, problemAt: 10, level: 'PROBLEM' })] });
const proCapped = () => { const settings = defaults(); settings.sales.PRO = { mode: 'CAPPED', cap: 10 } as never; return settings; };
const report = (extra: Record<string, unknown> = {}) => ({
  checkedAt: '2026-12-04T08:00:00.000Z', settings: proCapped(), settingsSaved: true, settingsVersion: 3, settingsUpdatedAt: '2026-12-03T08:00:00.000Z',
  plans: [{ plan: 'STARTER', mode: 'OPEN', cap: null, paying: 4, trials: 0, overshoot: 0 }, { plan: 'PRO', mode: 'CAPPED', cap: 10, paying: 12, trials: 2, overshoot: 2 },
    { plan: 'BUSINESS', mode: 'OPEN', cap: null, paying: 1, trials: 1, overshoot: 0 }],
  extraAccountSets: { mode: 'OPEN' }, report: capacityReport(), ...extra
});
const bangkok = (iso: string) => new Intl.DateTimeFormat('th-TH', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Bangkok' }).format(new Date(iso));

type Fixture = { ui: AdminBrowser; reports(): AdminRequest[]; saves(): AdminRequest[];
  setReport(next: Record<string, unknown>): void; setSave(next: (request: AdminRequest) => AdminReply): void };
const openCapacity = async (options: { role?: 'OWNER' | 'VIEWER'; navigate?: boolean; first?: Record<string, unknown> } = {}): Promise<Fixture> => {
  let current = options.first ?? report();
  let saveReply = (request: AdminRequest) => reply({ status: 'ok', settings: request.body.settings, settingsVersion: 4, settingsUpdatedAt: '2026-12-04T08:00:01.000Z' });
  const ui = await openAdminBrowser({ pageFiles: ['admin-health.js', 'admin-growth.js', 'admin-capacity.js'], role: options.role,
    routes: { 'capacity/report': () => reply(structuredClone(current)), 'capacity/settings': request => saveReply(request) } });
  if (options.navigate ?? true) await ui.clickNav('ความจุและการขาย');
  return { ui, reports: () => ui.requestsTo('capacity/report'), saves: () => ui.requestsTo('capacity/settings'),
    setReport: next => { current = next; }, setSave: next => { saveReply = next; } };
};
const section = (ui: AdminBrowser, heading: string) => ui.queryAll('section').find(item => item.querySelector('h2')?.textContent === heading)!;
const bodyRows = (table: TestElement) => table.querySelector('tbody')!.querySelectorAll('tr').map(row => row.querySelectorAll('td').map(td => td.textContent));
const field = (ui: AdminBrowser, key: string) => { const found = ui.query(`[data-focus=capacity-${key}]`); if (!found) throw new Error(`Missing field ${key}`); return found; };
const type = async (ui: AdminBrowser, key: string, value: string) => { const input = field(ui, key); input.value = value; await input.emit('input'); };
const choose = async (ui: AdminBrowser, key: string, value: string) => { const select = field(ui, key); select.value = value; await select.emit('change'); await flush(); };
const noBrokenText = (ui: AdminBrowser) => {
  for (const word of ['undefined', 'null', 'NaN', 'Infinity', '[object Object]']) expect(ui.text(), word).not.toContain(word);
  expect(ui.text()).not.toContain('แสดงหน้านี้ไม่ได้');
  expect(ui.text()).not.toMatch(/PostProxy|PostPeer/);
};

describe('administrator capacity and sales page', () => {
  beforeEach(() => { vi.useFakeTimers(); vi.setSystemTime(new Date('2026-12-04T08:00:00Z')); });
  afterEach(() => { vi.useRealTimers(); });

  it('appears after the growth page for owners and viewers', async () => {
    for (const role of ['OWNER', 'VIEWER'] as const) {
      const { ui } = await openCapacity({ role, navigate: false });
      expect(ui.navLabels().slice(0, 4)).toEqual(['ภาพรวม', 'ตรวจสุขภาพระบบ', 'การเติบโต', 'ความจุและการขาย']);
    }
  });

  it('shows each plan with its mode, cap, paying members, trials and overshoot', async () => {
    const { ui, reports } = await openCapacity();
    expect(reports()).toHaveLength(1); expect(reports()[0].body).toEqual({});
    expect(ui.query('h1')!.textContent).toBe('ความจุและการขาย');
    expect(bodyRows(section(ui, 'การขายแพ็กเกจ').querySelector('table')!)).toEqual([
      ['Starter', 'เปิดขาย', '—', '4', '0', '—'], ['Pro', 'จำกัดจำนวน', '10', '12', '2', 'เกิน 2 คน'],
      ['Business', 'เปิดขาย', '—', '1', '1', '—'], ['ชุดบัญชีเสริม', 'เปิดขาย', '—', '—', '—', '—']]);
    expect(ui.query('.cap-over')!.textContent).toBe('เกิน 2 คน');
    expect(ui.query('.refresh-status')!.textContent).toContain(`อ้างอิงข้อมูลเมื่อ ${bangkok('2026-12-04T08:00:00.000Z')}`);
    expect(ui.text()).toContain('Google Play Console');
    noBrokenText(ui);
  });

  it('lists every capacity check with a bar, its levels, a text badge and the last push', async () => {
    const { ui } = await openCapacity();
    const live = section(ui, 'ตัวเลขความจุตอนนี้');
    expect(live.textContent).toContain(`ตรวจล่าสุด ${bangkok('2026-12-04T07:45:00.000Z')}`);
    expect(bodyRows(live.querySelector('table')!)).toEqual([
      ['โพสต์ YouTube Shorts ผ่านผู้ให้บริการโพสต์ของลูกค้าเสียเงิน ใน 24 ชั่วโมง', '320 โพสต์', 'ควรดู 300 · มีปัญหา 800', 'ควรดู', `${bangkok(SENT)} (ควรดู)`],
      ['โพสต์ YouTube Shorts ผ่านผู้ให้บริการโพสต์ของสมาชิกฟรี ใน 24 ชั่วโมง', '5 โพสต์', 'ควรดู 4 · มีปัญหา 5', 'มีปัญหา', 'ยังไม่เคยแจ้ง'],
      ['เครดิตของผู้ให้บริการโพสต์ของสมาชิกฟรีที่ใช้เดือนนี้ (UTC)', '3 เครดิต', 'ควรดู 16 · มีปัญหา 20', 'ปกติ', 'ยังไม่เคยแจ้ง'],
      ['โพสต์ TikTok ใน 24 ชั่วโมง', '40 โพสต์', 'ควรดู 1,000 · มีปัญหา 3,000', 'ปกติ', 'ยังไม่เคยแจ้ง'],
      ['ส่งไม่สำเร็จบน Instagram Reels ใน 24 ชั่วโมง', '2 จาก 40 ครั้ง', 'ควรดู 10 · มีปัญหา 30', 'ปกติ', 'ยังไม่เคยแจ้ง'],
      ['ส่งไม่สำเร็จเพราะติดโควตาหรือจำกัดจำนวนบน Threads', '1 ครั้ง', 'ควรดู 1', 'ควรดู', 'ยังไม่เคยแจ้ง'],
      ['สมาชิกที่จ่ายเงินแพ็กเกจ Pro เทียบกับจำนวนสูงสุดที่ตั้งไว้', '12 คน', 'ควรดู 9 · มีปัญหา 10', 'มีปัญหา', 'ยังไม่เคยแจ้ง']]);
    const bars = live.querySelectorAll('.cap-bar');
    expect(bars).toHaveLength(7);
    // 320 of 800, coloured by its level, with the watch mark at 300 and the problem mark at the end.
    expect(bars[0].querySelector('.cap-bar-fill')!.className).toBe('cap-bar-fill cap-bar-watch');
    expect(bars[0].querySelector('.cap-bar-fill')!.getAttribute('data-width')).toBe('40%');
    expect(bars[0].querySelectorAll('.cap-bar-mark').map(mark => mark.getAttribute('data-left'))).toEqual(['37.5%', '100%']);
    expect(bars[1].querySelector('.cap-bar-fill')!.className).toBe('cap-bar-fill cap-bar-problem');
    // Over the problem level the scale grows to the value, so the bar is full and the marks move left.
    expect(bars[6].querySelector('.cap-bar-fill')!.getAttribute('data-width')).toBe('100%');
    expect(bars[6].querySelectorAll('.cap-bar-mark').map(mark => mark.getAttribute('data-left'))).toEqual(['75%', '83.3%']);
    // A limit failure has only a watch level.
    expect(bars[5].querySelectorAll('.cap-bar-mark')).toHaveLength(1);
    expect(live.querySelectorAll('.rp-chip').map(chip => chip.className)).toContain('rp-chip rp-level-problem');
    expect(live.querySelectorAll('svg')).toEqual([]);
    noBrokenText(ui);
  });

  it('says the numbers are not available when there is no report, and when it failed', async () => {
    const none = await openCapacity({ first: report({ report: null }) });
    expect(section(none.ui, 'ตัวเลขความจุตอนนี้').textContent).toContain('ยังไม่มีตัวเลขความจุในระบบนี้');
    expect(bodyRows(section(none.ui, 'การขายแพ็กเกจ').querySelector('table')!)).toHaveLength(4);
    const failed = await openCapacity({ first: report({ report: null, reportError: true }) });
    expect(section(failed.ui, 'ตัวเลขความจุตอนนี้').textContent).toContain('อ่านตัวเลขความจุไม่ได้ในรอบนี้');
    noBrokenText(failed.ui);
  });

  it('shows a viewer the same page read-only', async () => {
    const { ui } = await openCapacity({ role: 'VIEWER' });
    expect(ui.findButton('แก้ไขการขายและระดับแจ้งเตือน')).toBeNull();
    expect(ui.text()).toContain('บัญชีผู้ดูแลนี้ดูได้อย่างเดียว');
    expect(ui.query('table')).not.toBeNull();
  });

  it('notes when nobody has saved yet', async () => {
    const { ui } = await openCapacity({ first: report({ settings: defaults(), settingsSaved: false, settingsVersion: 0, settingsUpdatedAt: null }) });
    expect(ui.text()).toContain('ยังใช้ค่าเริ่มต้น: ทุกแพ็กเกจเปิดขาย');
  });

  it('lets an owner edit modes and alert levels, shows the cap only when capped, and checks the numbers', async () => {
    const { ui, saves } = await openCapacity();
    await ui.button('แก้ไขการขายและระดับแจ้งเตือน').click();
    expect(ui.findButton('รีเฟรชข้อมูล')!.disabled).toBe(true);
    expect(ui.query('[data-focus=capacity-cap-STARTER]')).toBeNull();
    expect((field(ui, 'cap-PRO') as TestElement).value).toBe('10');
    expect(ui.text()).toContain('ตอนนี้จ่ายเงินอยู่ 12 คน');
    expect(field(ui, 'mode-PRO').getAttribute('aria-label')).toBe('การขาย Pro');
    expect(field(ui, 'mode-EXTRA_ACCOUNT_SETS').querySelectorAll('option').map(option => option.textContent)).toEqual(['เปิดขาย', 'ปิดการขาย']);
    expect(ui.text()).toContain('ระดับควรดูเริ่มต้น 300 คือสัญญาณให้เริ่มยื่นขอเพิ่มโควตา YouTube กับ Google');
    expect(ui.text()).toContain('คัดลอกจำนวน YouTube Shorts ต่อวันจากแพ็กเกจ');
    expect(ui.text()).toContain('คัดลอกจำนวนเครดิตต่อเดือนจากแพ็กเกจ');
    await choose(ui, 'mode-STARTER', 'CAPPED');
    expect((field(ui, 'cap-STARTER') as TestElement).value).toBe('');
    await type(ui, 'alert-youtubePaid-watch', '900');
    await type(ui, 'alert-failures-watchPercent', '101');
    await ui.button('ตรวจสอบก่อนบันทึก').click();
    expect(ui.text()).toContain('ยังตรวจสอบไม่ผ่าน');
    expect(ui.text()).toContain('กรอกจำนวนเต็มตั้งแต่ 1 ถึง 1,000,000');
    expect(ui.text()).toContain('ระดับมีปัญหาต้องมากกว่าระดับควรดู');
    expect(ui.text()).toContain('กรอกจำนวนเต็มตั้งแต่ 1 ถึง 100');
    expect(saves()).toHaveLength(0);
    await ui.button('ยกเลิก').click();
    expect(ui.findButton('แก้ไขการขายและระดับแจ้งเตือน')).not.toBeNull();
  });

  it('asks for confirmation before closing or capping, then saves exactly the settings and reloads', async () => {
    const { ui, saves, reports } = await openCapacity();
    await ui.button('แก้ไขการขายและระดับแจ้งเตือน').click();
    await choose(ui, 'mode-PRO', 'CLOSED');
    expect(ui.query('[data-focus=capacity-cap-PRO]')).toBeNull();
    await choose(ui, 'mode-BUSINESS', 'CAPPED'); await type(ui, 'cap-BUSINESS', '1');
    await choose(ui, 'mode-EXTRA_ACCOUNT_SETS', 'CLOSED');
    await type(ui, 'alert-youtubePaid-watch', '250');
    await ui.button('ตรวจสอบก่อนบันทึก').click();
    const confirm = ui.query('.cap-confirm')!;
    expect(confirm.querySelectorAll('li').map(item => item.textContent)).toEqual([
      'สมาชิกใหม่จะซื้อแพ็กเกจ Pro ไม่ได้ สมาชิกเดิมไม่กระทบ',
      'ตอนนี้มีสมาชิกที่จ่ายเงินแพ็กเกจ Business 1 คน ครบ 1 คนแล้ว สมาชิกใหม่จะซื้อแพ็กเกจนี้ไม่ได้ทันที สมาชิกเดิมไม่กระทบ',
      'สมาชิกจะซื้อชุดบัญชีเสริมเพิ่มไม่ได้ ชุดที่ซื้อไว้แล้วยังใช้ได้ตามเดิม']);
    expect(ui.query('.cap-review-list')!.querySelectorAll('li').map(item => item.textContent)).toEqual([
      'Pro: จำกัดจำนวน 10 คน → ปิดการขาย', 'Business: เปิดขาย → จำกัดจำนวน 1 คน', 'ชุดบัญชีเสริม: เปิดขาย → ปิดการขาย',
      'YouTube Shorts ผ่านผู้ให้บริการโพสต์ของลูกค้าเสียเงิน (โพสต์ใน 24 ชั่วโมง): ควรดูเมื่อถึง (โพสต์): 300 → 250']);
    await ui.button('ยืนยันและบันทึก').click(); await flush();
    expect(saves()).toHaveLength(1);
    const expected = defaults();
    Object.assign(expected.sales, { PRO: { mode: 'CLOSED', cap: null }, BUSINESS: { mode: 'CAPPED', cap: 1 }, EXTRA_ACCOUNT_SETS: { mode: 'CLOSED' } });
    expected.alerts.youtubePaid.watch = 250;
    expect(saves()[0].body).toEqual({ expectedVersion: 3, settings: expected });
    expect(reports()).toHaveLength(2);
    expect(ui.state().success).toBe('บันทึกการขายและระดับแจ้งเตือนแล้ว');
    expect(ui.query('.cap-editor')).toBeNull();
  });

  it('saves without the confirmation box when nothing is closed, and not at all when nothing changed', async () => {
    const { ui, saves } = await openCapacity();
    await ui.button('แก้ไขการขายและระดับแจ้งเตือน').click();
    await ui.button('ตรวจสอบก่อนบันทึก').click();
    expect(ui.text()).toContain('ยังไม่มีค่าที่เปลี่ยน'); expect(ui.button('บันทึก').disabled).toBe(true);
    await ui.button('กลับไปแก้ไข').click();
    await choose(ui, 'mode-PRO', 'OPEN');
    await ui.button('ตรวจสอบก่อนบันทึก').click();
    expect(ui.query('.cap-confirm')).toBeNull();
    await ui.button('บันทึก').click(); await flush();
    expect(saves()).toHaveLength(1);
  });

  it('reloads the latest values when another window saved first', async () => {
    const { ui, saves, reports, setSave, setReport } = await openCapacity();
    setSave(() => reply({ code: 'ADMIN_CAPACITY_CHANGED' }, 409));
    await ui.button('แก้ไขการขายและระดับแจ้งเตือน').click();
    await choose(ui, 'mode-STARTER', 'CLOSED');
    await ui.button('ตรวจสอบก่อนบันทึก').click();
    setReport(report({ settingsVersion: 5 }));
    await ui.button('ยืนยันและบันทึก').click(); await flush();
    expect(saves()).toHaveLength(1);
    expect(reports()).toHaveLength(2);
    expect(ui.query('.cap-editor')).toBeNull();
    expect(ui.text()).toContain('มีการบันทึกค่าใหม่จากหน้าต่างอื่นแล้ว หน้านี้โหลดค่าล่าสุดให้แล้ว');
    setSave(request => reply({ status: 'ok', settings: request.body.settings, settingsVersion: 6, settingsUpdatedAt: null }));
    await ui.button('แก้ไขการขายและระดับแจ้งเตือน').click();
    expect(ui.text()).not.toContain('มีการบันทึกค่าใหม่จากหน้าต่างอื่นแล้ว');
    await choose(ui, 'mode-STARTER', 'CLOSED');
    await ui.button('ตรวจสอบก่อนบันทึก').click(); await ui.button('ยืนยันและบันทึก').click(); await flush();
    expect(saves()[1].body.expectedVersion).toBe(5);
  });

  it('keeps the editor open with a message when the save fails otherwise', async () => {
    const { ui, setSave } = await openCapacity();
    setSave(() => reply({ code: 'ADMIN_CAPACITY_INVALID' }, 400));
    await ui.button('แก้ไขการขายและระดับแจ้งเตือน').click();
    await choose(ui, 'mode-STARTER', 'CLOSED');
    await ui.button('ตรวจสอบก่อนบันทึก').click(); await ui.button('ยืนยันและบันทึก').click(); await flush();
    expect(ui.query('.cap-editor')).not.toBeNull();
    expect(ui.text()).toContain('ตัวเลขไม่ถูกต้อง ตรวจช่องที่กรอกแล้วลองอีกครั้ง');
  });

  it('shows its own message when the report cannot be loaded', async () => {
    const ui = await openAdminBrowser({ pageFiles: ['admin-capacity.js'], routes: { 'capacity/report': () => reply({ code: 'ADMIN_CAPACITY_UNAVAILABLE' }, 503) } });
    await ui.clickNav('ความจุและการขาย');
    expect(ui.text()).toContain('ยังโหลดหรือบันทึกข้อมูลความจุและการขายไม่ได้ กรุณาลองใหม่');
  });
});
