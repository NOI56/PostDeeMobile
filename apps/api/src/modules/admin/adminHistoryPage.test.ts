import { readFileSync } from 'node:fs';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { deferred, flush, openAdminBrowser, reply, type AdminBrowser, type AdminReply, type AdminRequest, type TestElement } from './adminBrowserHarness.mjs';

// The "ประวัติรวม" page (web/admin-history.js) run against fixture responses in the shape
// of POST /admin/api/history/list.

// Every page file the console ships, in the order web/admin.html loads them, so the menu test
// covers the real page set. (admin-directory.js comes from another change; re-run once it exists.)
const SHIPPED_PAGE_FILES = [...readFileSync(new URL('./web/admin.html', import.meta.url), 'utf8').matchAll(/\/admin\/assets\/(admin-[a-z]+\.js)/g)].map(match => match[1]);

const OWNER_MENU = ['ภาพรวม', 'ตรวจสุขภาพระบบ', 'การเติบโต', 'ความจุและการขาย', 'สถานะระบบ', 'แชทช่วยเหลือ', 'สมาชิก', 'ค้นหาสมาชิกขั้นสูง', 'โพสต์', 'สิทธิ์ทดลอง', 'ช่องทางที่เชื่อม',
  'รายงาน', 'ต้นทุนและกำไร', 'รายได้', 'ประวัติผู้ดูแล', 'ประวัติรวม', 'ประวัติการลบบัญชี'];
const VIEWER_MENU = OWNER_MENU.filter(label => !['ต้นทุนและกำไร', 'รายได้'].includes(label));

const bangkok = (iso: string) => new Intl.DateTimeFormat('th-TH', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Bangkok' }).format(new Date(iso));
const shop = { id: 'member-shop', email: 'shop@example.com', displayName: 'ร้านขายดี' };
const phoneOnly = { id: 'member-phone', email: '', displayName: null };
const you = { id: 'owner-uid', role: 'OWNER', you: true };
const otherOwner = { id: 'owner-2', role: 'OWNER', you: false };
const viewer = { id: 'viewer-uid', role: 'VIEWER', you: false };
const gone = { id: 'old-admin', role: null, you: false };
let sequence = 0;
const row = (kind: string, detail: Record<string, unknown>, extra: Record<string, unknown> = {}) => {
  sequence++; const source = kind.startsWith('TRIAL_') ? 'TRIAL' : kind === 'ACCOUNT_DELETION' ? 'DELETION' : 'LOG';
  return { id: `${source}:${sequence}`, source, kind, category: 'OTHER', createdAt: `2026-12-03T0${sequence % 8}:00:00.000Z`, actor: you,
    member: null, memberId: null, detail, ...extra };
};
const EXPIRES = '2026-12-10T08:00:00.000Z';
const COMPLETED = '2026-12-02T09:30:00.000Z';
const ROWS = [
  row('TRIAL_GRANT', { plan: 'PRO', days: 7, reason: 'ลูกค้าขอทดลอง', before: null, after: { plan: 'PRO', startsAt: '2026-12-03T08:00:00.000Z', expiresAt: EXPIRES, revokedAt: null } }, { member: shop }),
  row('TRIAL_EXTEND', { plan: 'STARTER', days: 14, reason: 'ต่อให้เพราะระบบล่ม', before: {}, after: { plan: 'STARTER', expiresAt: EXPIRES } }, { member: phoneOnly, actor: otherOwner }),
  row('TRIAL_REVOKE', { plan: 'BUSINESS', days: 0, reason: 'ให้ผิดบัญชี', before: {}, after: { plan: 'BUSINESS', expiresAt: EXPIRES, revokedAt: '2026-12-03T01:00:00.000Z' } }, { member: shop }),
  row('ACCOUNT_DELETION', { status: 'COMPLETED', reason: 'คำขอทางอีเมล', lastErrorCode: null, completedAt: COMPLETED }, { memberId: 'deleted-uid-1' }),
  row('ACCOUNT_DELETION', { status: 'PENDING', reason: 'คำขอซ้ำ', lastErrorCode: 'ACCOUNT_MEDIA_CLEANUP_FAILED', completedAt: null }, { memberId: 'deleted-uid-2' }),
  row('STORE_PAGE_UNPUBLISH', { slug: 'shop-a', reason: 'เนื้อหาไม่เหมาะสม' }, { member: shop, actor: viewer }),
  row('INCIDENT_CREATE', { incidentId: 'i1', title: 'TikTok ส่งช้า', stage: 'INVESTIGATING', platforms: ['TIKTOK'] }),
  row('INCIDENT_UPDATE', { incidentId: 'i1', title: 'TikTok ส่งช้า (พบสาเหตุ)', stage: 'IDENTIFIED', platforms: [] }),
  row('INCIDENT_RESOLVE', { incidentId: 'i1', title: 'TikTok กลับมาปกติ', stage: 'RESOLVED', platforms: [], backfilled: true }, { actor: gone }),
  row('COST_SETTINGS_SAVE', { version: 4 }),
  row('SUPPORT_BOT_SWITCH', { enabled: true }),
  row('SUPPORT_BOT_SWITCH', { enabled: false, backfilled: true }),
  row('MEMBER_NOTE_ADD', { noteId: 'n1' }, { member: shop }),
  row('MEMBER_NOTE_DELETE', { noteId: 'n1', noteAuthorId: 'owner-uid' }, { member: shop }),
  row('MEMBER_NOTE_DELETE', { noteId: 'n2', noteAuthorId: 'viewer-uid' }, { member: shop }),
  row('MEMBER_EXPORT', { rows: 1234, filters: {} }),
  row('MEMBER_EXPORT', { rows: 2, filters: { query: 'ร้าน', plan: 'BASIC', trial: 'NONE', signedUpFrom: '2026-11-01', signedUpThrough: '2026-11-30', activity: 'INACTIVE_30D',
    channel: 'TIKTOK', billing: 'PROBLEM', posts: 'NONE', notes: 'SOME' } }),
  row('MEMBER_EXPORT', { rows: 0, filters: { channel: 'ANY', signedUpFrom: '2026-11-01' } }),
  row('CAPACITY_SETTINGS_SAVE', { version: 2, changes: [{ field: 'sales.PRO.mode', from: 'OPEN', to: 'CAPPED' }, { field: 'sales.PRO.cap', from: null, to: 1500 },
    { field: 'sales.EXTRA_ACCOUNT_SETS.mode', from: 'OPEN', to: 'CLOSED' }, { field: 'sales.STARTER.cap', from: 10, to: 20 },
    { field: 'alerts.youtubePaid.watch', from: 300, to: 250 }, { field: 'alerts.planCapWatchPercent', from: 90, to: 80 }] }),
  row('CAPACITY_SETTINGS_SAVE', { version: 3, changes: [] }),
  row('SOMETHING_NEW', { anything: 1 })
];
const page = (rows: unknown[], extra: Record<string, unknown> = {}) => reply({ rows: structuredClone(rows), asOf: '2026-12-03T07:59:30.000Z', checkedAt: '2026-12-03T08:00:00.000Z', ...extra });

type Fixture = { ui: AdminBrowser; lists(): AdminRequest[]; setList(next: (request: AdminRequest) => AdminReply | Promise<AdminReply>): void };
const openHistory = async (options: { role?: 'OWNER' | 'VIEWER'; navigate?: boolean; pageFiles?: string[]; first?: (request: AdminRequest) => AdminReply | Promise<AdminReply> } = {}): Promise<Fixture> => {
  let current = options.first ?? (() => page(ROWS));
  const ui = await openAdminBrowser({ pageFiles: options.pageFiles ?? ['admin-history.js'], role: options.role,
    routes: { 'history/list': request => current(request), 'health/report': () => reply({}), 'growth/report': () => reply({}), 'directory/search': () => reply({ rows: [], total: 0 }) } });
  if (options.navigate ?? true) await ui.clickNav('ประวัติรวม');
  return { ui, lists: () => ui.requestsTo('history/list'), setList: next => { current = next; } };
};
const bodyRows = (ui: AdminBrowser) => ui.query('table')!.querySelector('tbody')!.querySelectorAll('tr').map(tr => tr.querySelectorAll('td').map(td => td.textContent));
const select = (ui: AdminBrowser, key: string) => { const found = ui.query(`[data-focus=history-${key}]`); if (!found) throw new Error(`Missing filter ${key}`); return found; };
const change = async (element: TestElement, value: string) => { element.value = value; await element.emit('change'); await flush(); };
const search = async (ui: AdminBrowser, text: string) => {
  const input = select(ui, 'query'); input.value = text; await input.emit('input');
  await ui.query('form.history-search')!.emit('submit'); await flush();
};
const noBrokenText = (ui: AdminBrowser) => {
  for (const word of ['undefined', 'null', 'NaN', 'Infinity', '[object Object]']) expect(ui.text(), word).not.toContain(word);
  expect(ui.text()).not.toContain('แสดงหน้านี้ไม่ได้');
};

describe('administrator unified history page', () => {
  beforeEach(() => { vi.useFakeTimers(); vi.setSystemTime(new Date('2026-12-03T08:00:00Z')); });
  afterEach(() => { vi.useRealTimers(); });

  it('appears right after the trial audit for owners and viewers, with every shipped page in its place', async () => {
    expect(SHIPPED_PAGE_FILES).toEqual(['admin-costs.js', 'admin-revenue.js', 'admin-health.js', 'admin-growth.js', 'admin-capacity.js', 'admin-directory.js', 'admin-notes.js', 'admin-history.js']);
    const owner = await openHistory({ pageFiles: SHIPPED_PAGE_FILES, navigate: false });
    expect(owner.ui.navLabels()).toEqual(OWNER_MENU); expect(OWNER_MENU).toHaveLength(17);
    const viewerUi = await openHistory({ pageFiles: SHIPPED_PAGE_FILES, role: 'VIEWER' });
    expect(viewerUi.ui.navLabels()).toEqual(VIEWER_MENU); expect(VIEWER_MENU).toHaveLength(15);
    expect(viewerUi.lists()).toHaveLength(1); expect(viewerUi.ui.query('table')).not.toBeNull();
  });

  it('loads the first page without filters and shows the intro, columns and footer note', async () => {
    const { ui, lists } = await openHistory();
    expect(lists()).toHaveLength(1); expect(lists()[0].method).toBe('POST'); expect(lists()[0].body).toEqual({});
    expect(ui.query('h1')!.textContent).toBe('ประวัติรวม');
    expect(ui.text()).toContain('รวมทุกการจัดการของผู้ดูแลไว้ที่เดียว: สิทธิ์ทดลอง การลบบัญชี การปิดหน้าร้าน ประกาศสถานะ การตั้งค่า บันทึกภายใน และการส่งออกรายชื่อ');
    expect(ui.query('table')!.querySelectorAll('th').map(th => [th.textContent, th.getAttribute('scope')])).toEqual(
      [['เมื่อ', 'col'], ['ผู้ทำ', 'col'], ['การจัดการ', 'col'], ['สมาชิก', 'col'], ['รายละเอียด', 'col']]);
    const wrap = ui.query('.table-wrap')!; expect(wrap.getAttribute('tabindex')).toBe('0'); expect(wrap.getAttribute('aria-label')).toContain('เลื่อนแนวนอนได้');
    expect(ui.text()).toContain('รายการเกี่ยวกับสมาชิกถูกลบพร้อมบัญชีของสมาชิกคนนั้น · ประวัติการลบบัญชีเก็บไม่เกิน 3 ปี · การปิดหน้าร้านก่อนวันที่ 3 ธ.ค. 2026 อยู่ใน log ของระบบเท่านั้น');
    expect(ui.query('.refresh-status')!.textContent).toContain(`อ้างอิงข้อมูลเมื่อ ${bangkok('2026-12-03T07:59:30.000Z')}`);
    expect(ui.query('.search')).not.toBeNull(); expect(ui.query('.search')!.classList.contains('history-search')).toBe(true);
    noBrokenText(ui);
  });

  it('renders every kind with its label, actor and plain detail', async () => {
    const { ui } = await openHistory();
    const rows = bodyRows(ui);
    expect(rows).toHaveLength(ROWS.length);
    expect(rows.map(cells => cells[0])).toEqual(ROWS.map(item => bangkok(item.createdAt)));
    expect(rows.map(cells => cells.slice(1))).toEqual([
      ['คุณ', 'ให้สิทธิ์ทดลอง', 'ร้านขายดีshop@example.com', `Pro · 7 วัน · เหตุผล: ลูกค้าขอทดลอง · สิ้นสุด ${bangkok(EXPIRES)}`],
      ['เจ้าของระบบowner-2', 'ต่อเวลาทดลอง', 'member-phone', `Starter · 14 วัน · เหตุผล: ต่อให้เพราะระบบล่ม · สิ้นสุด ${bangkok(EXPIRES)}`],
      ['คุณ', 'ยกเลิกสิทธิ์ทดลอง', 'ร้านขายดีshop@example.com', 'Business · เหตุผล: ให้ผิดบัญชี'],
      ['คุณ', 'ลบบัญชีตามคำขอ', 'บัญชีที่ถูกลบdeleted-uid-1', `ลบเรียบร้อย · เหตุผล: คำขอทางอีเมล · เสร็จเมื่อ ${bangkok(COMPLETED)}`],
      ['คุณ', 'ลบบัญชีตามคำขอ', 'บัญชีที่ถูกลบdeleted-uid-2', 'ยังไม่เสร็จ · เหตุผล: คำขอซ้ำ'],
      ['ผู้ดูแลviewer-uid', 'ปิดหน้าร้าน', 'ร้านขายดีshop@example.com', 'หน้าร้าน shop-a · เหตุผล: เนื้อหาไม่เหมาะสม'],
      ['คุณ', 'สร้างประกาศสถานะ', '—', 'TikTok ส่งช้า'],
      ['คุณ', 'แก้ไขประกาศสถานะ', '—', 'TikTok ส่งช้า (พบสาเหตุ)'],
      ['ไม่อยู่ในระบบแล้วold-admin', 'ปิดประกาศสถานะ', '—', 'TikTok กลับมาปกติ · บันทึกย้อนหลังจากข้อมูลเดิม'],
      ['คุณ', 'บันทึกการตั้งค่าต้นทุน', '—', 'ครั้งที่ 4'],
      ['คุณ', 'เปิดน้องดี ผู้ช่วย AI', '—', '—'],
      ['คุณ', 'ปิดน้องดี ผู้ช่วย AI', '—', 'บันทึกย้อนหลังจากข้อมูลเดิม'],
      ['คุณ', 'เพิ่มบันทึกภายใน', 'ร้านขายดีshop@example.com', '—'],
      ['คุณ', 'ลบบันทึกภายใน', 'ร้านขายดีshop@example.com', 'ลบบันทึกของตัวเอง'],
      ['คุณ', 'ลบบันทึกภายใน', 'ร้านขายดีshop@example.com', 'ลบบันทึกของผู้ดูแลคนอื่น'],
      ['คุณ', 'ส่งออกรายชื่อสมาชิก', '—', '1,234 บัญชี · ไม่มีตัวกรอง'],
      ['คุณ', 'ส่งออกรายชื่อสมาชิก', '—', '2 บัญชี · ตัวกรอง: คำค้น “ร้าน” · แพ็กเกจ ฟรี · สิทธิ์ทดลอง: ไม่เคยได้รับ · ไม่ได้ใช้งานเกิน 30 วัน · เชื่อม TikTok · '
        + 'ยังไม่เคยสร้างโพสต์ · มีปัญหาการชำระเงิน · มีบันทึกภายใน · สมัครตั้งแต่ 2026-11-01 ถึง 2026-11-30 (UTC)'],
      ['คุณ', 'ส่งออกรายชื่อสมาชิก', '—', '0 บัญชี · ตัวกรอง: เชื่อมแล้วอย่างน้อย 1 ช่องทาง · สมัครตั้งแต่ 2026-11-01 (UTC)'],
      ['คุณ', 'บันทึกการตั้งค่าความจุและการขาย', '—', 'ครั้งที่ 2 · Starter: สูงสุด 20 คน · Pro: จำกัดจำนวน สูงสุด 1,500 คน · ชุดบัญชีเสริม: ปิดการขาย · เปลี่ยนระดับแจ้งเตือน 2 ค่า'],
      ['คุณ', 'บันทึกการตั้งค่าความจุและการขาย', '—', 'ครั้งที่ 3 · ไม่มีค่าที่เปลี่ยน'],
      ['คุณ', 'SOMETHING_NEW', '—', '—']]);
    // Several owners can exist, so the actor id is shown under the role.
    expect(ui.query('tbody')!.querySelectorAll('tr')[1].querySelector('.history-actor-id')!.classList.contains('muted')).toBe(true);
    noBrokenText(ui);
  });

  it('words a capacity push mode change in Thai, with or without a version', async () => {
    const { ui } = await openHistory({ first: () => page([
      row('CAPACITY_SETTINGS_SAVE', { changes: [{ field: 'alertPush.mode', from: 'ALL', to: 'PROBLEM_ONLY' }] }),
      row('CAPACITY_SETTINGS_SAVE', { changes: [{ field: 'alertPush.mode', from: 'PROBLEM_ONLY', to: 'OFF' }] }),
      row('CAPACITY_SETTINGS_SAVE', { changes: [{ field: 'alertPush.mode', from: 'OFF', to: 'ALL' }] }),
      row('CAPACITY_SETTINGS_SAVE', { changes: [{ field: 'alertPush.mode', from: 'ALL', to: 'SOMETHING_NEW' }] }),
      row('CAPACITY_SETTINGS_SAVE', { version: 5, changes: [{ field: 'alertPush.mode', from: null, to: 'OFF' }, { field: 'sales.PRO.mode', from: 'OPEN', to: 'CLOSED' }] })]) });
    expect(bodyRows(ui).map(cells => cells.slice(2))).toEqual([
      ['บันทึกการตั้งค่าความจุและการขาย', '—', 'การแจ้งเตือนเข้ามือถือ: แจ้งทุกระดับ → แจ้งเฉพาะระดับ มีปัญหา'],
      ['บันทึกการตั้งค่าความจุและการขาย', '—', 'การแจ้งเตือนเข้ามือถือ: แจ้งเฉพาะระดับ มีปัญหา → ไม่แจ้งเข้ามือถือ'],
      ['บันทึกการตั้งค่าความจุและการขาย', '—', 'การแจ้งเตือนเข้ามือถือ: ไม่แจ้งเข้ามือถือ → แจ้งทุกระดับ'],
      ['บันทึกการตั้งค่าความจุและการขาย', '—', 'การแจ้งเตือนเข้ามือถือ: แจ้งทุกระดับ → SOMETHING_NEW'],
      ['บันทึกการตั้งค่าความจุและการขาย', '—', 'ครั้งที่ 5 · Pro: ปิดการขาย · การแจ้งเตือนเข้ามือถือ: — → ไม่แจ้งเข้ามือถือ']]);
    noBrokenText(ui);
  });

  it('never shows note text or cost amounts from a log detail', async () => {
    const { ui } = await openHistory({ first: () => page([row('MEMBER_NOTE_ADD', { noteId: 'n9', body: 'ความลับของลูกค้า' }, { member: shop }),
      row('COST_SETTINGS_SAVE', { version: 2, thbPerUsd: 34.5, planPriceThb: { PRO: 299 } })]) });
    expect(ui.text()).not.toContain('ความลับของลูกค้า'); expect(ui.text()).not.toContain('34.5'); expect(ui.text()).not.toContain('299');
  });

  it('opens the member from a row', async () => {
    const { ui } = await openHistory();
    const buttons = ui.query('tbody')!.querySelectorAll('button.text');
    expect(buttons[0].textContent).toBe('ร้านขายดีshop@example.com');
    await buttons[0].click(); await flush();
    expect(ui.requestsTo('member').at(-1)!.body).toEqual({ userId: 'member-shop' }); expect(ui.query('.drawer')).not.toBeNull();
    // A deleted account has no button, only its UID.
    const deletion = ui.query('tbody')!.querySelectorAll('tr')[3];
    expect(deletion.querySelector('button')).toBeNull(); expect(deletion.textContent).toContain('deleted-uid-1');
  });

  it('sends each filter that is set, searches on submit and clears everything', async () => {
    const { ui, lists } = await openHistory();
    const category = select(ui, 'category');
    expect(category.querySelectorAll('option').map(option => [option.getAttribute('value'), option.textContent])).toEqual([
      ['', 'ทั้งหมด'], ['TRIAL', 'สิทธิ์ทดลอง'], ['ACCOUNT_DELETION', 'ลบบัญชี'], ['STORE_PAGE', 'ปิดหน้าร้าน'], ['NOTICE', 'ประกาศสถานะ'],
      ['SETTINGS', 'การตั้งค่า'], ['NOTE', 'บันทึกภายใน'], ['EXPORT', 'ส่งออกรายชื่อ']]);
    expect(select(ui, 'actor').querySelectorAll('option').map(option => [option.getAttribute('value'), option.textContent])).toEqual([['', 'ทุกคน'], ['ME', 'เฉพาะฉัน']]);
    expect(ui.text()).toContain('ประเภท'); expect(ui.text()).toContain('ผู้ทำ'); expect(ui.text()).toContain('ตั้งแต่ (UTC)'); expect(ui.text()).toContain('ถึง (UTC)');

    await change(category, 'NOTE'); expect(lists().at(-1)!.body).toEqual({ category: 'NOTE' });
    await change(select(ui, 'actor'), 'ME'); expect(lists().at(-1)!.body).toEqual({ category: 'NOTE', actor: 'ME' });
    await change(select(ui, 'from'), '2026-12-01'); expect(lists().at(-1)!.body).toEqual({ category: 'NOTE', actor: 'ME', from: '2026-12-01' });
    await change(select(ui, 'through'), '2026-12-03'); expect(lists().at(-1)!.body).toEqual({ category: 'NOTE', actor: 'ME', from: '2026-12-01', through: '2026-12-03' });
    // The selects keep their values after the page is drawn again.
    expect(select(ui, 'category').querySelector('[selected]')!.getAttribute('value')).toBe('NOTE');
    expect(select(ui, 'from').getAttribute('value')).toBe('2026-12-01');

    const before = lists().length;
    const input = select(ui, 'query'); expect(input.getAttribute('placeholder')).toBe('ชื่อ อีเมล หรือรหัสบัญชีของสมาชิก'); expect(input.getAttribute('maxlength')).toBe('120');
    input.value = 'shop@'; await input.emit('input'); await flush(); expect(lists()).toHaveLength(before);
    await ui.query('form.history-search')!.emit('submit'); await flush();
    expect(lists().at(-1)!.body).toEqual({ category: 'NOTE', actor: 'ME', from: '2026-12-01', through: '2026-12-03', query: 'shop@' });
    expect(select(ui, 'query').getAttribute('value')).toBe('shop@');

    await change(select(ui, 'actor'), ''); expect(lists().at(-1)!.body).toEqual({ category: 'NOTE', from: '2026-12-01', through: '2026-12-03', query: 'shop@' });
    await ui.button('ล้างตัวกรอง').click(); await flush();
    expect(lists().at(-1)!.body).toEqual({});
    expect(select(ui, 'query').getAttribute('value')).toBe(''); expect(select(ui, 'category').querySelector('[selected]')!.getAttribute('value')).toBe('');
  });

  it('appends the next page, pauses the automatic refresh and restarts from the first page on a filter change', async () => {
    const { ui, lists, setList } = await openHistory({ first: request => request.body.cursor ? page([ROWS[5]], { asOf: '2026-12-03T07:59:40.000Z' }) : page(ROWS.slice(0, 2), { nextCursor: 'cursor-2' }) });
    expect(bodyRows(ui)).toHaveLength(2);
    await vi.advanceTimersByTimeAsync(60000);
    expect(lists().map(request => request.body)).toEqual([{}, {}]);

    await ui.button('โหลดรายการถัดไป').click(); await flush();
    expect(lists().at(-1)!.body).toEqual({ cursor: 'cursor-2' });
    expect(bodyRows(ui).map(cells => cells[2])).toEqual(['ให้สิทธิ์ทดลอง', 'ต่อเวลาทดลอง', 'ปิดหน้าร้าน']);
    expect(ui.findButton('โหลดรายการถัดไป')).toBeNull();
    expect(ui.query('.refresh-status')!.textContent).toContain('พักการรีเฟรชระหว่างทำรายการ');
    // The freshness line keeps the first page's time.
    expect(ui.query('.refresh-status')!.textContent).toContain(bangkok('2026-12-03T07:59:30.000Z'));
    await vi.advanceTimersByTimeAsync(180000); expect(lists()).toHaveLength(3);

    setList(() => page([ROWS[3]]));
    await change(select(ui, 'category'), 'ACCOUNT_DELETION');
    expect(lists().at(-1)!.body).toEqual({ category: 'ACCOUNT_DELETION' }); expect(bodyRows(ui)).toHaveLength(1);
    expect(ui.document.activeElement?.getAttribute('data-focus')).toBe('history-category');
    // The console skips an automatic refresh while a filter has focus; leave the select first.
    ui.document.activeElement = null;
    await vi.advanceTimersByTimeAsync(60000); expect(lists()).toHaveLength(5); expect(lists().at(-1)!.body).toEqual({ category: 'ACCOUNT_DELETION' });
  });

  it('keeps the rows and shows an error when the next page fails', async () => {
    const { ui } = await openHistory({ first: request => request.body.cursor ? reply({ code: 'ADMIN_HISTORY_UNAVAILABLE' }, 503) : page(ROWS.slice(0, 2), { nextCursor: 'cursor-2' }) });
    await ui.button('โหลดรายการถัดไป').click(); await flush();
    expect(bodyRows(ui)).toHaveLength(2);
    expect(ui.query('.rp-history')!.querySelector('[role=alert]')!.textContent).toContain('ยังโหลดประวัติไม่ได้ กรุณาลองใหม่');
    expect(ui.button('โหลดรายการถัดไป').disabled).toBe(false);
  });

  it('never paints an older answer over a newer one', async () => {
    const slow = deferred<AdminReply>();
    const { ui, setList } = await openHistory();
    setList(request => request.body.category === 'TRIAL' ? slow.promise : page([ROWS[9]]));
    void change(select(ui, 'category'), 'TRIAL'); await flush();
    await change(select(ui, 'category'), 'SETTINGS');
    slow.resolve(page(ROWS.slice(0, 3))); await flush();
    expect(bodyRows(ui).map(cells => cells[2])).toEqual(['บันทึกการตั้งค่าต้นทุน']);

    // A slow next page is dropped when a filter changes meanwhile.
    const slowMore = deferred<AdminReply>();
    setList(request => request.body.cursor ? slowMore.promise : page(ROWS.slice(0, 1), { nextCursor: 'cursor-x' }));
    await change(select(ui, 'category'), ''); void ui.button('โหลดรายการถัดไป').click(); await flush();
    setList(() => page([ROWS[10]]));
    await change(select(ui, 'category'), 'SETTINGS');
    slowMore.resolve(page([ROWS[4]])); await flush();
    expect(bodyRows(ui).map(cells => cells[2])).toEqual(['เปิดน้องดี ผู้ช่วย AI']);
  });

  it('tells an empty history apart from filters that match nothing', async () => {
    const { ui } = await openHistory({ first: () => page([]) });
    expect(ui.query('table')).toBeNull();
    expect(ui.query('.empty')!.textContent).toContain('ยังไม่มีประวัติการจัดการ');
    await change(select(ui, 'category'), 'EXPORT');
    expect(ui.query('.empty')!.textContent).toContain('ไม่พบประวัติที่ตรงกับตัวกรอง');
    const clear = ui.query('.empty')!.querySelectorAll('button').find(item => item.textContent === 'ล้างตัวกรอง')!;
    await clear.click(); await flush();
    expect(ui.requestsTo('history/list').at(-1)!.body).toEqual({}); expect(ui.query('.empty')!.textContent).toContain('ยังไม่มีประวัติการจัดการ');
  });

  it('shows a failed load in the core error banner and keeps the last good rows', async () => {
    const { ui, setList } = await openHistory();
    setList(() => reply({ code: 'ADMIN_HISTORY_UNAVAILABLE' }, 503));
    await change(select(ui, 'category'), 'TRIAL');
    expect(ui.query('.error')!.textContent).toContain('ยังโหลดประวัติไม่ได้ กรุณาลองใหม่');
    expect(bodyRows(ui)).toHaveLength(ROWS.length);
    setList(() => page(ROWS.slice(0, 3)));
    await ui.button('ลองโหลดใหม่').click(); await flush();
    expect(ui.query('.error')).toBeNull(); expect(bodyRows(ui)).toHaveLength(3);
  });

  it('shows a loading line before the first answer and survives malformed answers', async () => {
    const gate = deferred<AdminReply>();
    const { ui, setList } = await openHistory({ navigate: false, first: () => gate.promise });
    void ui.clickNav('ประวัติรวม'); await flush();
    expect(ui.text()).toContain('กำลังโหลดข้อมูล…');
    gate.resolve(reply({ rows: [null, 5, { kind: 7, actor: 'x', member: 'y', detail: [] }, { kind: 'TRIAL_GRANT', detail: { plan: 5, days: 'x', after: 'x' }, actor: {} },
      { kind: 'MEMBER_EXPORT', detail: { rows: null, filters: 'x' } }, { kind: 'ACCOUNT_DELETION', detail: null, memberId: 5 }], nextCursor: 5, asOf: 'not a date' })); await flush();
    expect(bodyRows(ui)).toHaveLength(4); expect(ui.findButton('โหลดรายการถัดไป')).toBeNull();
    expect(ui.query('.refresh-status')!.textContent).toContain('ยังไม่มีข้อมูลที่ยืนยันแล้ว');
    noBrokenText(ui);
    setList(() => reply('not an object')); await ui.button('รีเฟรชข้อมูล').click(); await flush();
    expect(ui.query('.empty')).not.toBeNull(); noBrokenText(ui);
  });
});
