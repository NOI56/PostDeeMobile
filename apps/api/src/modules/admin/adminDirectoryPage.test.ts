import { afterEach, beforeEach, describe, expect, it, vi, type Mock } from 'vitest';
import { deferred, flush, openAdminBrowser, reply, type AdminBrowser, type AdminReply, type AdminRequest, type TestElement } from './adminBrowserHarness.mjs';

// The "ค้นหาสมาชิกขั้นสูง" page (web/admin-directory.js) run against fixture responses in the
// shape of POST /admin/api/directory/search and /directory/export (batch 3 spec, shared contract 2).
const NOW = '2026-12-03T08:00:00.000Z';
const PAGE_NAME = 'ค้นหาสมาชิกขั้นสูง';
const EXPORT_BUTTON = 'ส่งออก CSV ทั้งหมดที่ตรงตัวกรอง';
const CSV = 'รหัสบัญชี,อีเมล\r\nuser-1,one@example.com\r\n';

type Row = Record<string, unknown>;
const member = (extra: Row = {}): Row => ({
  id: 'user-1', email: 'one@example.com', displayName: 'ร้านหนึ่ง', createdAt: '2026-11-01T03:00:00.000Z', lastActiveAt: '2026-12-02T00:00:00.000Z',
  paidPlan: 'PRO', paidExpiresAt: '2026-12-31T00:00:00.000Z', trial: null, trialStatus: 'NONE',
  postCount: 12, channelCount: 2, channels: ['TIKTOK', 'THREADS'], billingProblem: false, noteCount: 3, ...extra
});
const result = (rows: Row[], extra: Row = {}): Row => ({ rows, total: rows.length, totalCapped: false, filters: {},
  asOf: '2026-12-03T07:59:30.000Z', checkedAt: NOW, ...extra });
const bangkok = (iso: string) => new Intl.DateTimeFormat('th-TH', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Bangkok' }).format(new Date(iso));

type Handler = (request: AdminRequest) => AdminReply | Promise<AdminReply>;
type Fixture = { ui: AdminBrowser; searches(): AdminRequest[]; exports(): AdminRequest[]; setSearch(next: Row | Handler): void; setExport(next: Handler): void };
const openDirectory = async (options: { role?: 'OWNER' | 'VIEWER'; navigate?: boolean; first?: Row | Handler } = {}): Promise<Fixture> => {
  const asHandler = (next: Row | Handler): Handler => typeof next === 'function' ? next as Handler : () => reply(structuredClone(next));
  let search = asHandler(options.first ?? result([member()]));
  let exporter: Handler = () => csvReply(CSV);
  const ui = await openAdminBrowser({ pageFiles: ['admin-directory.js'], role: options.role,
    routes: { 'directory/search': request => search(request), 'directory/export': request => exporter(request) } });
  if (options.navigate ?? true) await ui.clickNav(PAGE_NAME);
  return { ui, searches: () => ui.requestsTo('directory/search'), exports: () => ui.requestsTo('directory/export'),
    setSearch: next => { search = asHandler(next); }, setExport: next => { exporter = next; } };
};
// A CSV answer that only works when the page asks for text: json() fails like it would on a real CSV body.
const csvReply = (text: string): AdminReply => ({ ok: true, status: 200, json: async () => { throw new SyntaxError('Unexpected token'); }, text: async () => text });

const field = (ui: AdminBrowser, key: string) => { const found = ui.query(`[data-focus=dir-${key}]`); if (!found) throw new Error(`Missing field ${key}`); return found; };
const choose = async (ui: AdminBrowser, key: string, value: string) => { const select = field(ui, key); select.value = value; await select.emit('change'); await flush(); };
const typeQuery = async (ui: AdminBrowser, value: string) => { const input = field(ui, 'query'); input.value = value; await input.emit('input'); await flush(); };
const submitSearch = async (ui: AdminBrowser) => { await ui.query('form.dir-search')!.emit('submit'); await flush(); };
const optionLabels = (select: TestElement) => select.querySelectorAll('option').map(option => option.textContent);
const bodyRows = (ui: AdminBrowser) => ui.query('table.dir-table')!.querySelector('tbody')!.querySelectorAll('tr');
const cells = (row: TestElement) => row.querySelectorAll('td').map(td => td.textContent);
const resultLine = (ui: AdminBrowser) => ui.query('.dir-result')!.textContent;
const pausedText = 'พักการรีเฟรชระหว่างทำรายการ';
const noBrokenText = (ui: AdminBrowser) => {
  for (const word of ['undefined', 'null', 'NaN', 'Infinity', '[object Object]', 'Invalid Date']) expect(ui.text(), word).not.toContain(word);
  expect(ui.text()).not.toContain('แสดงหน้านี้ไม่ได้');
};

describe('administrator advanced member search page', () => {
  beforeEach(() => { vi.useFakeTimers(); vi.setSystemTime(new Date(NOW)); });
  afterEach(() => { vi.useRealTimers(); });

  it('appears right after the member list for owners and viewers', async () => {
    const owner = await openDirectory({ navigate: false });
    expect(owner.ui.navLabels().slice(3, 5)).toEqual(['สมาชิก', PAGE_NAME]);
    expect(owner.searches()).toHaveLength(0);
    const viewer = await openDirectory({ role: 'VIEWER' });
    expect(viewer.ui.navLabels().slice(3, 5)).toEqual(['สมาชิก', PAGE_NAME]);
    expect(viewer.searches()).toHaveLength(1); expect(viewer.ui.query('.dir')).not.toBeNull();
  });

  it('loads the newest sign-ups without filters and offers every filter in plain Thai', async () => {
    const { ui, searches } = await openDirectory();
    expect(ui.query('h1')!.textContent).toBe(PAGE_NAME);
    expect(searches()).toHaveLength(1); expect(searches()[0].method).toBe('POST'); expect(searches()[0].body).toEqual({});
    expect(field(ui, 'query').getAttribute('maxlength')).toBe('120');
    expect(field(ui, 'query').getAttribute('aria-label')).toBe('ชื่อ อีเมล หรือรหัสบัญชี');
    expect(optionLabels(field(ui, 'plan'))).toEqual(['ทั้งหมด', 'ฟรี', 'Starter', 'Pro', 'Business']);
    expect(optionLabels(field(ui, 'trial'))).toEqual(['ทั้งหมด', 'ใช้งานอยู่', 'ยังไม่เริ่ม', 'สิ้นสุดแล้ว', 'ไม่เคยได้รับ']);
    expect(optionLabels(field(ui, 'activity'))).toEqual(['ทั้งหมด', 'ใช้งานใน 7 วัน', 'ใช้งานใน 30 วัน', 'ไม่ได้ใช้งานเกิน 30 วัน', 'ไม่ได้ใช้งานเกิน 90 วัน']);
    expect(optionLabels(field(ui, 'channel'))).toEqual(['ทั้งหมด', 'เชื่อมแล้วอย่างน้อย 1 ช่องทาง', 'ยังไม่เชื่อมเลย', 'TikTok', 'YouTube Shorts', 'Instagram Reels', 'Facebook Reels', 'Threads',
      'IG ส่วนตัว (แจ้งเตือน)', 'FB โปรไฟล์ส่วนตัว (แจ้งเตือน)', 'FB กลุ่ม (แจ้งเตือน)']);
    expect(optionLabels(field(ui, 'posts'))).toEqual(['ทั้งหมด', 'เคยสร้างโพสต์', 'ยังไม่เคยสร้างโพสต์']);
    expect(optionLabels(field(ui, 'billing'))).toEqual(['ทั้งหมด', 'มีปัญหาการชำระเงิน']);
    expect(optionLabels(field(ui, 'notes'))).toEqual(['ทั้งหมด', 'มีบันทึก']);
    expect(field(ui, 'signedUpFrom').getAttribute('type')).toBe('date'); expect(field(ui, 'signedUpThrough').getAttribute('type')).toBe('date');
    // Every select and date input sits inside a visible label.
    const labelled = ui.queryAll('label').filter(label => label.querySelector('select') || label.querySelector('input'));
    expect(labelled.map(label => label.textContent.split('ทั้งหมด')[0])).toEqual(expect.arrayContaining(['แพ็กเกจที่ซื้อ', 'สิทธิ์ทดลอง', 'การใช้งานล่าสุด', 'ช่องทางที่เชื่อม', 'โพสต์', 'การชำระเงิน', 'บันทึกภายใน', 'สมัครตั้งแต่ (UTC)', 'สมัครถึง (UTC)']));
    expect(ui.button('ล้างตัวกรอง').disabled).toBe(true);
    expect(ui.text()).toContain('บันทึกการใช้งานวันละครั้ง');
    expect(ui.text()).toContain('วันที่ในตัวกรองเป็นวันตามเวลา UTC');
    noBrokenText(ui);
  });

  it('sends each set filter at once, removes it again with "ทั้งหมด" and keeps the others', async () => {
    const { ui, searches } = await openDirectory();
    const steps: [string, string][] = [['plan', 'PRO'], ['trial', 'NOT_STARTED'], ['activity', 'INACTIVE_90D'], ['channel', 'THREADS'],
      ['posts', 'NONE'], ['billing', 'PROBLEM'], ['notes', 'SOME']];
    const expected: Record<string, string> = {};
    for (const [key, value] of steps) {
      await choose(ui, key, value); expected[key] = value;
      expect(searches().at(-1)!.body, key).toEqual(expected);
      expect(field(ui, key).querySelector('[selected]')!.getAttribute('value')).toBe(value);
    }
    const from = field(ui, 'signedUpFrom'); from.value = '2026-11-01'; await from.emit('change'); await flush();
    expect(searches().at(-1)!.body).toEqual({ ...expected, signedUpFrom: '2026-11-01' });
    const through = field(ui, 'signedUpThrough'); through.value = '2026-11-30'; await through.emit('change'); await flush();
    expect(searches().at(-1)!.body).toEqual({ ...expected, signedUpFrom: '2026-11-01', signedUpThrough: '2026-11-30' });
    expect(field(ui, 'signedUpFrom').getAttribute('max')).toBe('2026-11-30'); expect(field(ui, 'signedUpThrough').getAttribute('min')).toBe('2026-11-01');
    await choose(ui, 'plan', '');
    const { plan: _plan, ...rest } = expected;
    expect(searches().at(-1)!.body).toEqual({ ...rest, signedUpFrom: '2026-11-01', signedUpThrough: '2026-11-30' });
    expect(searches()).toHaveLength(1 + steps.length + 3);
    // The summary under the result line says what the list is filtered by.
    expect(ui.query('.dir-summary')!.textContent).toContain('ยังไม่เริ่ม');
    expect(ui.query('.dir-summary')!.textContent).toContain('สมัครตั้งแต่ 2026-11-01 ถึง 2026-11-30 (UTC)');
  });

  it('searches only when the form is submitted, trimmed, and clears every filter', async () => {
    const { ui, searches } = await openDirectory();
    await typeQuery(ui, '  ร้าน ');
    expect(searches()).toHaveLength(1);
    expect(ui.button('ล้างตัวกรอง').disabled).toBe(false);
    await submitSearch(ui);
    expect(searches()).toHaveLength(2); expect(searches().at(-1)!.body).toEqual({ query: 'ร้าน' });
    expect(field(ui, 'query').value).toBe('  ร้าน ');
    await choose(ui, 'billing', 'PROBLEM');
    expect(searches().at(-1)!.body).toEqual({ query: 'ร้าน', billing: 'PROBLEM' });
    // A whitespace-only search is "not set".
    await typeQuery(ui, '   '); await submitSearch(ui);
    expect(searches().at(-1)!.body).toEqual({ billing: 'PROBLEM' });
    await typeQuery(ui, 'one'); await submitSearch(ui);
    await ui.button('ล้างตัวกรอง').click(); await flush();
    expect(searches().at(-1)!.body).toEqual({});
    expect(field(ui, 'query').value).toBe(''); expect(field(ui, 'billing').querySelector('[selected]')!.getAttribute('value')).toBe('');
    expect(ui.button('ล้างตัวกรอง').disabled).toBe(true);
  });

  it('renders every column, each trial status, the capped total and the payment flag', async () => {
    const rows = [
      member(),
      member({ id: 'user-2', email: 'two@example.com', displayName: null, lastActiveAt: null, paidPlan: 'BASIC', paidExpiresAt: null,
        trial: { userId: 'user-2', plan: 'BUSINESS', startsAt: '2026-12-01T00:00:00.000Z', expiresAt: '2026-12-10T08:00:00.000Z', revokedAt: null, version: 1 },
        trialStatus: 'ACTIVE', postCount: 0, channelCount: 0, channels: [], billingProblem: true, noteCount: 0 }),
      member({ id: 'user-3', email: 'three@example.com', trialStatus: 'NOT_STARTED', paidPlan: 'STARTER', paidExpiresAt: null,
        trial: { userId: 'user-3', plan: 'PRO', startsAt: '2026-12-05T00:00:00.000Z', expiresAt: '2026-12-12T00:00:00.000Z', revokedAt: null, version: 1 } }),
      member({ id: 'user-4', email: 'four@example.com', trialStatus: 'ENDED', paidPlan: 'BUSINESS', paidExpiresAt: null, channels: ['YOUTUBE_SHORTS'], channelCount: 1,
        trial: { userId: 'user-4', plan: 'PRO', startsAt: '2026-11-01T00:00:00.000Z', expiresAt: '2026-11-08T00:00:00.000Z', revokedAt: null, version: 2 } })
    ];
    const { ui } = await openDirectory({ first: result(rows, { total: 10000, totalCapped: true, nextCursor: 'cursor-1' }) });
    expect(resultLine(ui)).toBe('พบมากกว่า 10,000 สมาชิก · แสดง 4 รายการ');
    expect(ui.query('.dir-result')!.getAttribute('role')).toBe('status');
    const wrap = ui.query('.table-wrap')!;
    expect(wrap.getAttribute('tabindex')).toBe('0'); expect(wrap.getAttribute('aria-label')).toContain('เลื่อนแนวนอนได้');
    expect(ui.query('table.dir-table')!.querySelector('thead')!.querySelectorAll('th').map(th => th.textContent))
      .toEqual(['สมาชิก', 'แพ็กเกจที่ซื้อ', 'สิทธิ์ทดลอง', 'สมัครเมื่อ', 'ใช้งานล่าสุด', 'ช่องทาง', 'โพสต์', 'บันทึก']);
    const [one, two, three, four] = bodyRows(ui).map(cells);
    expect(one).toEqual(['ร้านหนึ่งone@example.com', `Proถึง ${bangkok('2026-12-31T00:00:00.000Z')}`, 'ไม่มี', bangkok('2026-11-01T03:00:00.000Z'),
      bangkok('2026-12-02T00:00:00.000Z'), '2TikTok, Threads', '12', '3']);
    expect(two).toEqual(['two@example.com', 'ฟรีมีปัญหาการชำระเงิน', 'Business · เหลือ 7 วัน', bangkok('2026-11-01T03:00:00.000Z'), 'ยังไม่มีบันทึก', '0', '0', '—']);
    expect(three[1]).toBe('Starter'); expect(three[2]).toBe('ยังไม่เริ่ม');
    expect(four[1]).toBe('Business'); expect(four[2]).toBe('สิ้นสุดแล้ว'); expect(four[5]).toBe('1YouTube Shorts');
    expect(ui.query('.dir-flag')!.textContent).toBe('มีปัญหาการชำระเงิน');
    // Status is words, not icons.
    expect(ui.query('table.dir-table')!.querySelectorAll('svg')).toHaveLength(0);
    noBrokenText(ui);
  });

  it('writes the exact Thai count when the total is not capped', async () => {
    const { ui } = await openDirectory({ first: result([member()], { total: 1234 }) });
    expect(resultLine(ui)).toBe('พบ 1,234 สมาชิก · แสดง 1 รายการ');
  });

  it('opens a member in the drawer', async () => {
    const { ui } = await openDirectory();
    await ui.queryAll('.dir-member')[0].click(); await flush();
    expect(ui.requestsTo('member').at(-1)!.body).toEqual({ userId: 'user-1' });
    expect(ui.query('.drawer')).not.toBeNull();
  });

  it('appends the next page with the same filters and hides the button on the last page', async () => {
    const { ui, searches, setSearch } = await openDirectory();
    setSearch(request => reply(request.body.cursor === 'cursor-1'
      ? result([member({ id: 'user-51', email: 'fifty-one@example.com', displayName: null })], { total: 51, filters: { plan: 'PRO' } })
      : result([member()], { total: 51, nextCursor: 'cursor-1', filters: { plan: 'PRO' } })));
    await choose(ui, 'plan', 'PRO');
    expect(bodyRows(ui)).toHaveLength(1);
    await ui.button('โหลดรายการถัดไป').click(); await flush();
    expect(searches().at(-1)!.body).toEqual({ plan: 'PRO', cursor: 'cursor-1' });
    expect(bodyRows(ui).map(row => cells(row)[0])).toEqual(['ร้านหนึ่งone@example.com', 'fifty-one@example.com']);
    expect(resultLine(ui)).toBe('พบ 51 สมาชิก · แสดง 2 รายการ');
    expect(ui.findButton('โหลดรายการถัดไป')).toBeNull();
    // A filter change starts again from the first page.
    await choose(ui, 'posts', 'SOME');
    expect(searches().at(-1)!.body).toEqual({ plan: 'PRO', posts: 'SOME' });
    expect(bodyRows(ui)).toHaveLength(1); expect(ui.findButton('โหลดรายการถัดไป')).not.toBeNull();
  });

  it('pages with the filters of the loaded list after a filter change failed', async () => {
    const { ui, searches, setSearch } = await openDirectory();
    setSearch(() => reply(result([member()], { nextCursor: 'cursor-1' })));
    await choose(ui, 'plan', 'PRO');
    setSearch(() => reply({ code: 'ADMIN_DIRECTORY_UNAVAILABLE' }, 503));
    await choose(ui, 'trial', 'ACTIVE');
    expect(ui.query('.error')!.textContent).toContain('ยังโหลดรายชื่อสมาชิกไม่ได้ กรุณาลองใหม่');
    expect(bodyRows(ui)).toHaveLength(1);
    expect(ui.text()).toContain('รายการด้านล่างเป็นผลของตัวกรองก่อนหน้า');
    setSearch(() => reply(result([member({ id: 'user-2', email: 'two@example.com' })])));
    await ui.button('โหลดรายการถัดไป').click(); await flush();
    expect(searches().at(-1)!.body).toEqual({ plan: 'PRO', cursor: 'cursor-1' });
    expect(bodyRows(ui)).toHaveLength(2);
  });

  it('never lets a slower, older answer replace a newer one', async () => {
    const { ui, setSearch } = await openDirectory();
    const slow = deferred<AdminReply>();
    setSearch(request => request.body.plan === 'PRO' ? slow.promise
      : reply(result([member({ id: 'user-b', email: 'business@example.com', displayName: 'ร้านธุรกิจ' })], { total: 1 })));
    await choose(ui, 'plan', 'PRO');
    await choose(ui, 'plan', 'BUSINESS');
    expect(bodyRows(ui).map(row => cells(row)[0])).toEqual(['ร้านธุรกิจbusiness@example.com']);
    slow.resolve(reply(result([member({ id: 'user-p', email: 'pro@example.com', displayName: 'ร้านโปร' })]))); await flush();
    expect(bodyRows(ui).map(row => cells(row)[0])).toEqual(['ร้านธุรกิจbusiness@example.com']);
    expect(field(ui, 'plan').querySelector('[selected]')!.getAttribute('value')).toBe('BUSINESS');
    expect(ui.query('.error')).toBeNull();
  });

  it('tells an empty database apart from filters that match nobody', async () => {
    const { ui, searches, setSearch } = await openDirectory({ first: result([], { total: 0 }) });
    expect(ui.query('.empty')!.textContent).toContain('ยังไม่มีสมาชิก');
    expect(ui.button(EXPORT_BUTTON).disabled).toBe(true);
    await choose(ui, 'notes', 'SOME');
    expect(ui.query('.empty')!.textContent).toContain('ไม่พบสมาชิกที่ตรงกับตัวกรอง');
    setSearch(result([member()]));
    await ui.button('ล้างตัวกรองและดูทั้งหมด').click(); await flush();
    expect(searches().at(-1)!.body).toEqual({}); expect(bodyRows(ui)).toHaveLength(1);
  });

  it('shows a failed first load with a retry, then keeps the last good rows when a reload fails', async () => {
    const { ui, setSearch } = await openDirectory({ first: () => reply({ code: 'ADMIN_DIRECTORY_UNAVAILABLE' }, 503) });
    expect(ui.query('.error')!.textContent).toContain('ยังโหลดรายชื่อสมาชิกไม่ได้ กรุณาลองใหม่');
    expect(ui.query('.error')!.getAttribute('role')).toBe('alert');
    expect(ui.query('table.dir-table')).toBeNull();
    setSearch(result([member()]));
    await ui.button('ลองใหม่').click(); await flush();
    expect(ui.query('.error')).toBeNull(); expect(bodyRows(ui)).toHaveLength(1);
    expect(ui.button(EXPORT_BUTTON).disabled).toBe(false);
    setSearch(() => reply({ code: 'ADMIN_FILTER_INVALID' }, 400));
    await ui.button('รีเฟรชข้อมูล').click(); await flush();
    expect(ui.query('.error')!.textContent).toContain('ตัวกรองหรือช่วงวันที่ไม่ถูกต้อง');
    expect(bodyRows(ui)).toHaveLength(1);
    expect(ui.query('.refresh-status')!.textContent).toContain('ข้อมูลอาจไม่เป็นปัจจุบัน');
    setSearch(() => reply({ code: 'ADMIN_SOMETHING_NEW' }, 500));
    await ui.button('รีเฟรชข้อมูล').click(); await flush();
    expect(ui.query('.error')!.textContent).toContain('ยังโหลดรายชื่อสมาชิกไม่ได้ กรุณาลองใหม่');
  });

  it('refreshes the first page with the applied filters every minute until more pages are loaded', async () => {
    const { ui, searches, setSearch } = await openDirectory();
    setSearch(request => reply(request.body.cursor ? result([member({ id: 'user-2', email: 'two@example.com' })])
      : result([member()], { nextCursor: 'cursor-1', asOf: new Date().toISOString() })));
    await choose(ui, 'channel', 'NONE');
    ui.document.activeElement = null;
    await vi.advanceTimersByTimeAsync(60000);
    expect(searches()).toHaveLength(3); expect(searches().at(-1)!.body).toEqual({ channel: 'NONE' });
    expect(ui.query('.refresh-status')!.textContent).toContain('อ้างอิงข้อมูลเมื่อ');
    await ui.button('โหลดรายการถัดไป').click(); await flush();
    expect(searches()).toHaveLength(4); expect(bodyRows(ui)).toHaveLength(2);
    expect(ui.query('.refresh-status')!.textContent).toContain(pausedText);
    expect(ui.button('รีเฟรชข้อมูล').disabled).toBe(true);
    ui.document.activeElement = null;
    await vi.advanceTimersByTimeAsync(180000);
    expect(searches()).toHaveLength(4); expect(bodyRows(ui)).toHaveLength(2);
    // Changing a filter returns to the first page, and the minute refresh resumes.
    await choose(ui, 'channel', 'ANY');
    ui.document.activeElement = null;
    await vi.advanceTimersByTimeAsync(60000);
    expect(searches()).toHaveLength(6); expect(searches().at(-1)!.body).toEqual({ channel: 'ANY' });
  });

  it('shows viewers no export button, only who can export', async () => {
    const { ui } = await openDirectory({ role: 'VIEWER' });
    expect(ui.findButton(EXPORT_BUTTON)).toBeNull();
    expect(ui.text()).toContain('เฉพาะเจ้าของระบบส่งออกรายชื่อได้');
  });

  it('lets an owner export after an inline confirmation, sending the loaded filters as CSV', async () => {
    const { ui, exports, searches, setSearch, setExport } = await openDirectory();
    setSearch(request => reply(request.body.cursor ? result([member({ id: 'user-2' })], { total: 2 })
      : result([member()], { total: 2, nextCursor: 'cursor-1' })));
    await choose(ui, 'plan', 'PRO'); await typeQuery(ui, 'ร้าน'); await submitSearch(ui);
    await ui.button('โหลดรายการถัดไป').click(); await flush();
    expect(searches().at(-1)!.body).toEqual({ plan: 'PRO', query: 'ร้าน', cursor: 'cursor-1' });

    await ui.button(EXPORT_BUTTON).click(); await flush();
    const dialog = ui.query('.dir-confirm')!;
    expect(dialog.getAttribute('role')).toBe('alertdialog');
    expect(dialog.getAttribute('aria-labelledby')).toBe('dir-confirm-title');
    const text = dialog.textContent;
    expect(text).toContain('ไฟล์จะมีสมาชิก 2 คน');
    expect(text).toContain('รหัสบัญชี อีเมล ชื่อ');
    expect(text).toContain('ไม่มีข้อความในบันทึกภายใน เบอร์โทรศัพท์ หรือข้อมูลการชำระเงิน');
    expect(text).toContain('อยู่นอกการป้องกันของ PostDee');
    expect(text).toContain('ประวัติรวม');
    expect(ui.document.activeElement).toBe(ui.button('ยกเลิก'));
    expect(ui.findButton(EXPORT_BUTTON)).toBeNull();
    expect(field(ui, 'plan').disabled).toBe(true);
    expect(ui.query('.refresh-status')!.textContent).toContain(pausedText);

    // Cancel sends nothing; Escape closes it too.
    await ui.button('ยกเลิก').click(); await flush();
    expect(ui.query('.dir-confirm')).toBeNull(); expect(exports()).toHaveLength(0);
    expect(ui.document.activeElement).toBe(ui.button(EXPORT_BUTTON));
    await ui.button(EXPORT_BUTTON).click(); await flush();
    await ui.query('.dir-confirm')!.emit('keydown', { key: 'Escape' }); await flush();
    expect(ui.query('.dir-confirm')).toBeNull(); expect(exports()).toHaveLength(0);

    const slow = deferred<AdminReply>(); setExport(() => slow.promise);
    await ui.button(EXPORT_BUTTON).click(); await flush();
    // The click handler waits for the whole export, so do not await it while the answer is held back.
    void ui.button('ยืนยันส่งออก').click(); await flush();
    expect(exports()).toHaveLength(1); expect(exports()[0].method).toBe('POST');
    expect(exports()[0].body).toEqual({ plan: 'PRO', query: 'ร้าน' });
    expect(ui.button('กำลังเตรียมไฟล์…').disabled).toBe(true); expect(ui.button('ยกเลิก').disabled).toBe(true);
    ui.document.activeElement = null;
    await vi.advanceTimersByTimeAsync(60000);
    expect(searches()).toHaveLength(4);

    slow.resolve(csvReply(CSV)); await flush();
    expect(ui.document.downloads).toEqual(['postdee-members-20261203.csv']);
    const createObjectURL = (ui.global.URL as { createObjectURL: Mock }).createObjectURL;
    expect(createObjectURL).toHaveBeenCalledTimes(1);
    const blob = createObjectURL.mock.calls[0][0] as Blob;
    expect(blob.type).toBe('text/csv;charset=utf-8');
    expect(ui.query('.dir-confirm')).toBeNull();
    expect(ui.query('.success')!.textContent).toContain('postdee-members-20261203.csv');
    await vi.advanceTimersByTimeAsync(1000);
    expect((ui.global.URL as { revokeObjectURL: Mock }).revokeObjectURL).toHaveBeenCalledWith('blob:fixture');
    // Reading a Blob needs real timers.
    vi.useRealTimers();
    expect(await blob.text()).toBe(CSV);
  });

  it('says "มากกว่า 10,000" in the confirmation when the total is capped', async () => {
    const { ui } = await openDirectory({ first: result([member()], { total: 10000, totalCapped: true }) });
    await ui.button(EXPORT_BUTTON).click(); await flush();
    expect(ui.query('.dir-confirm')!.textContent).toContain('ไฟล์จะมีสมาชิกมากกว่า 10,000 คน');
    expect(ui.query('.dir-confirm')!.textContent).toContain('50,000');
  });

  it('explains refused exports in the page’s own words and downloads nothing', async () => {
    const { ui, setExport } = await openDirectory();
    const cases: [number, string, string][] = [
      [409, 'ADMIN_EXPORT_TOO_LARGE', 'ผลลัพธ์เกิน 50,000 บัญชี กรองให้แคบลงก่อนส่งออก'],
      [401, 'ADMIN_REAUTH_REQUIRED', 'เข้าสู่ระบบมาเกิน 15 นาทีแล้ว กรุณาออกจากระบบแล้วเข้าใหม่ก่อนส่งออก'],
      [403, 'ADMIN_OWNER_REQUIRED', 'เฉพาะเจ้าของระบบส่งออกรายชื่อได้'],
      [503, 'ADMIN_DIRECTORY_UNAVAILABLE', 'ยังโหลดรายชื่อสมาชิกไม่ได้ กรุณาลองใหม่']
    ];
    for (const [status, code, message] of cases) {
      setExport(() => reply({ code }, status));
      await ui.button(EXPORT_BUTTON).click(); await flush();
      await ui.button('ยืนยันส่งออก').click(); await flush();
      const alert = ui.query('.dir-export-error')!;
      expect(alert.textContent, code).toBe(message); expect(alert.getAttribute('role')).toBe('alert');
      expect(ui.query('.dir-confirm')).toBeNull();
    }
    // The trial-related core texts never show for the export.
    expect(ui.text()).not.toContain('สิทธิ์ทดลองได้'); expect(ui.text()).not.toContain('ก่อนเปลี่ยนสิทธิ์');
    expect(ui.document.downloads).toEqual([]);
    // A later successful export clears the old error.
    setExport(() => csvReply(CSV));
    await ui.button(EXPORT_BUTTON).click(); await flush(); await ui.button('ยืนยันส่งออก').click(); await flush();
    expect(ui.query('.dir-export-error')).toBeNull(); expect(ui.document.downloads).toHaveLength(1);
  });

  it('survives partial or malformed responses', async () => {
    const { ui, setSearch } = await openDirectory({ first: { asOf: 'not a date' } });
    expect(ui.query('.empty')!.textContent).toContain('ยังไม่มีสมาชิก');
    expect(ui.query('.refresh-status')!.textContent).toContain('ยังไม่มีข้อมูลที่ยืนยันแล้ว');
    noBrokenText(ui);
    for (const broken of [
      { rows: 'x', total: 'many', totalCapped: 'yes', nextCursor: 5 },
      { rows: [null, 3, 'x', {}, { id: 7, email: null, displayName: 5, createdAt: 'not a date', lastActiveAt: 'x', paidPlan: 'GOLD', paidExpiresAt: 'x',
        trial: 'x', trialStatus: 'ACTIVE', postCount: 'x', channelCount: null, channels: 'TIKTOK', billingProblem: 'yes', noteCount: -1 },
      { id: 'user-z', trialStatus: 'ACTIVE', trial: { plan: 'PRO', expiresAt: 'x' }, channels: [null, 'TIKTOK', 'PINTEREST'] }], total: null }
    ]) {
      setSearch(broken); await ui.button('รีเฟรชข้อมูล').click(); await flush();
      expect(ui.query('.dir'), JSON.stringify(broken)).not.toBeNull(); expect(ui.query('.error')).toBeNull(); noBrokenText(ui);
    }
    const rows = bodyRows(ui).map(cells);
    expect(rows).toHaveLength(3);
    expect(rows[0]).toEqual(['—', '—', '—', '—', '—', '—', '—', '—']);
    expect(rows[2][2]).toBe('ใช้งานอยู่'); expect(rows[2][5]).toBe('1TikTok');
    expect(resultLine(ui)).toBe('แสดง 3 รายการ');
  });
});
