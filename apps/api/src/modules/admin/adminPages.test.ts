import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { deferred, flush, openAdminBrowser, reply, type AdminBrowserOptions, type AdminReply } from './adminBrowserHarness.mjs';

// The extension page registry in web/admin.js, driven through a small fixture page.
const builtInNav = ['ภาพรวม', 'สถานะระบบ', 'แชทช่วยเหลือ', 'สมาชิก', 'โพสต์', 'สิทธิ์ทดลอง', 'ช่องทางที่เชื่อม', 'รายงาน', 'ประวัติผู้ดูแล', 'ประวัติการลบบัญชี'];
type Ctx = { h: (...args: unknown[]) => unknown; button: (...args: unknown[]) => unknown; api: (path: string, body?: unknown, options?: { signal?: AbortSignal }) => Promise<{ rows: string[]; asOf: string | null }>;
  notify(message: string): void; openMember(row: { id: string }): Promise<void>; role(): string };
const fixture = (extra: Record<string, unknown> = {}) => {
  const created: Ctx[] = []; const loads: { automatic: boolean; signal: AbortSignal; instance: number }[] = [];
  const control = { paused: false };
  const page = { id: 'costs', name: 'ต้นทุนทดสอบ', iconPath: 'M5 21V12', after: 'reports',
    messages: { ADMIN_FIXTURE_FAILED: 'โหลดต้นทุนทดสอบไม่ได้', ADMIN_DATA_UNAVAILABLE: 'page must not replace core text' },
    create(ctx: Ctx) {
      created.push(ctx); const instance = created.length; let rows: string[] = []; let asOf: string | null = null;
      return {
        async load({ automatic, signal }: { automatic: boolean; signal: AbortSignal }) {
          loads.push({ automatic, signal, instance });
          const data = await ctx.api('fixture/data', undefined, { signal }); rows = data.rows; asOf = data.asOf;
        },
        render: () => [ctx.h('p', { class: 'fixture-page' }, `instance ${instance}: ${rows.join(',')}`),
          ctx.button('บันทึกทดสอบ', () => ctx.notify('บันทึกต้นทุนแล้ว')), ctx.button('เปิดสมาชิก', () => ctx.openMember({ id: 'fixture-member' }))],
        asOf: () => asOf,
        paused: () => control.paused
      };
    }, ...extra };
  return { page, created, loads, control };
};
const data = (rows: string[], asOf = new Date().toISOString()) => reply({ rows, asOf });
const open = (pages: Record<string, unknown>[], options: AdminBrowserOptions = {}) =>
  openAdminBrowser({ pages, routes: { 'fixture/data': () => data(['a', 'b']) }, ...options });

describe('administrator extension pages', () => {
  beforeEach(() => { vi.useFakeTimers(); vi.setSystemTime(new Date('2026-10-18T08:00:00Z')); });
  afterEach(() => { vi.useRealTimers(); });

  it('keeps today\'s navigation when no page is registered', async () => {
    const ui = await openAdminBrowser();
    expect(ui.navLabels()).toEqual(builtInNav);
    expect(ui.state().view).toBe('members'); expect(ui.query('.search')).not.toBeNull();
  });

  it('places a page after its anchor, keeps registration order and creates it only when opened', async () => {
    const first = fixture(); const second = fixture({ id: 'margins', name: 'กำไรทดสอบ' }); const last = fixture({ id: 'extra', name: 'หน้าท้ายสุด', after: undefined });
    const ui = await open([first.page, second.page, last.page]);
    expect(ui.navLabels()).toEqual([...builtInNav.slice(0, 8), 'ต้นทุนทดสอบ', 'กำไรทดสอบ', ...builtInNav.slice(8), 'หน้าท้ายสุด']);
    expect(first.created).toHaveLength(0);
  });

  it('loads and renders the page without the search form, table, CSV or load-more controls', async () => {
    const { page, loads } = fixture(); const ui = await open([page]); const viewReads = ui.requestsTo('view').length;
    await ui.clickNav('ต้นทุนทดสอบ');
    expect(loads.map(load => load.automatic)).toEqual([false]);
    expect(ui.query('.fixture-page')!.textContent).toBe('instance 1: a,b');
    expect(ui.query('h1')!.textContent).toBe('ต้นทุนทดสอบ');
    for (const selector of ['.search', 'table', '.tools', '.empty', '.next', '.filters']) expect(ui.query(selector), selector).toBeNull();
    expect(ui.findButton('ดาวน์โหลด CSV หน้านี้')).toBeNull();
    expect(ui.button('รีเฟรชข้อมูล')).toBeTruthy(); expect(ui.query('.footer-note')).not.toBeNull();
    expect(ui.requestsTo('view')).toHaveLength(viewReads);
    expect(ui.query('nav')!.querySelector('[aria-current=page]')!.textContent).toBe('ต้นทุนทดสอบ');
  });

  it('returns to the top of the window when another page is opened', async () => {
    // A long report page leaves the window scrolled down; the next page must start at its heading.
    const scrolls: string[] = []; const { page } = fixture({ scrolls });
    const ui = await open([page], { pageScripts: ['window.scrollTo = (x, y) => { globalThis.PostDeeAdminPages[0].scrolls.push(x + "," + y); };'] });
    expect(scrolls).toEqual([]);
    await ui.clickNav('ต้นทุนทดสอบ'); expect(scrolls).toEqual(['0,0']);
    await ui.clickNav('สมาชิก'); expect(scrolls).toEqual(['0,0', '0,0']);
    await ui.controls.refreshData(); expect(scrolls).toHaveLength(2);
  });

  it('renders the page while its first load is still running, so it can show a loading line', async () => {
    const { page } = fixture(); const ui = await open([page]); const gate = deferred<AdminReply>();
    ui.route('fixture/data', () => gate.promise);
    const opening = ui.controls.navigate('costs'); await flush();
    expect(ui.state().busy).toBe(true); expect(ui.query('.fixture-page')!.textContent).toBe('instance 1: ');
    gate.resolve(data(['ready'])); await opening; await flush();
    expect(ui.query('.fixture-page')!.textContent).toBe('instance 1: ready');
  });

  it('shows a rejected load in the core error banner with a working retry', async () => {
    const { page } = fixture(); const ui = await open([page]);
    ui.route('fixture/data', () => reply({ code: 'ADMIN_FIXTURE_FAILED' }, 503));
    await ui.clickNav('ต้นทุนทดสอบ');
    expect(ui.query('.error')!.textContent).toContain('โหลดต้นทุนทดสอบไม่ได้');
    ui.route('fixture/data', () => data(['retried']));
    await ui.button('ลองโหลดใหม่').click(); await flush();
    expect(ui.query('.error')).toBeNull(); expect(ui.query('.fixture-page')!.textContent).toBe('instance 1: retried');
    // A page message never replaces a core one.
    ui.route('fixture/data', () => reply({ code: 'ADMIN_DATA_UNAVAILABLE' }, 503));
    await ui.button('รีเฟรชข้อมูล').click(); await flush();
    expect(ui.query('.error')!.textContent).toContain('ยังโหลดข้อมูลไม่ได้');
    expect(ui.query('.fixture-page')!.textContent).toBe('instance 1: retried');
  });

  it('feeds asOf to the freshness line and marks it stale after two minutes', async () => {
    const { page } = fixture(); const ui = await open([page], { routes: { 'fixture/data': () => data(['x'], '2026-10-18T07:59:00.000Z') } });
    await ui.clickNav('ต้นทุนทดสอบ');
    const status = () => ui.query('.refresh-status')!.textContent;
    expect(status()).toContain('อ้างอิงข้อมูลเมื่อ'); expect(status()).toContain('18 ต.ค.'); expect(status()).not.toContain('อาจไม่เป็นปัจจุบัน');
    await vi.advanceTimersByTimeAsync(60000);
    expect(status()).toContain('ข้อมูลอาจไม่เป็นปัจจุบัน');
  });

  it('refreshes automatically every 60 seconds and pauses while the page says so', async () => {
    const { page, loads, control } = fixture(); const ui = await open([page]);
    await ui.clickNav('ต้นทุนทดสอบ');
    await vi.advanceTimersByTimeAsync(60000);
    expect(loads.map(load => load.automatic)).toEqual([false, true]);
    control.paused = true; ui.controls.render();
    expect(ui.button('รีเฟรชข้อมูล').disabled).toBe(true);
    expect(ui.query('.refresh-status')!.textContent).toContain('พักการรีเฟรชระหว่างทำรายการ');
    await vi.advanceTimersByTimeAsync(180000); expect(loads).toHaveLength(2);
    control.paused = false;
    await vi.advanceTimersByTimeAsync(60000); expect(loads).toHaveLength(3);
  });

  it('never paints a slow load after the administrator moved to a built-in view or signed out', async () => {
    const { page, loads } = fixture(); const ui = await open([page]);
    const slow = deferred<AdminReply>(); ui.route('fixture/data', () => slow.promise);
    void ui.clickNav('ต้นทุนทดสอบ'); await flush();
    await ui.controls.navigate('members'); await flush();
    expect(loads[0].signal.aborted).toBe(true);
    slow.resolve(data(['late'])); await flush();
    expect(ui.text()).not.toContain('late'); expect(ui.query('h1')!.textContent).toBe('สมาชิก'); expect(ui.query('.search')).not.toBeNull();
    expect(ui.state().busy).toBe(false); expect(ui.query('.error')).toBeNull();
    ui.route('fixture/data', () => data(['fresh'])); await ui.clickNav('ต้นทุนทดสอบ');
    expect(ui.query('.fixture-page')!.textContent).toBe('instance 1: fresh');

    const afterLogout = deferred<AdminReply>(); ui.route('fixture/data', () => afterLogout.promise);
    void ui.button('รีเฟรชข้อมูล').click(); await flush(); await ui.controls.logout();
    afterLogout.resolve(data(['late-after-logout'])); await flush();
    expect(ui.text()).not.toContain('late-after-logout'); expect(ui.query('.login')).not.toBeNull();
  });

  it('shows ctx.notify as the success line only while the page is open, and opens members', async () => {
    const { page, created } = fixture(); const ui = await open([page]);
    await ui.clickNav('ต้นทุนทดสอบ');
    await ui.button('บันทึกทดสอบ').click();
    expect(ui.query('.success')!.textContent).toBe('บันทึกต้นทุนแล้ว');
    await ui.button('เปิดสมาชิก').click(); await flush();
    expect(ui.query('.drawer')!.textContent).toContain('member@example.com');
    await ui.button('ปิด').click();
    await ui.controls.navigate('members'); created[0].notify('ไม่ควรแสดง');
    expect(ui.query('.success')).toBeNull();
  });

  it('drops page instances on logout so the next sign-in starts fresh', async () => {
    const { page, created } = fixture(); const ui = await open([page]);
    await ui.clickNav('ต้นทุนทดสอบ'); expect(ui.query('.fixture-page')!.textContent).toContain('instance 1');
    const stale = created[0];
    await ui.controls.logout(); await ui.controls.login(); await flush();
    expect(created).toHaveLength(2); expect(ui.query('.fixture-page')!.textContent).toContain('instance 2');
    await expect(stale.api('fixture/data')).rejects.toThrow();
  });

  it('ignores invalid, built-in and duplicate page ids without breaking the console', async () => {
    const valid = fixture();
    const ui = await open([fixture({ id: 'Costs', name: 'ตัวใหญ่' }).page, fixture({ id: 'members', name: 'ทับสมาชิก' }).page,
      fixture({ id: 'cost-x', name: 'มีขีด' }).page, fixture({ id: 'nocreate', name: 'ไม่มี create', create: undefined }).page,
      valid.page, fixture({ id: 'costs', name: 'ซ้ำ' }).page, null as unknown as Record<string, unknown>]);
    expect(ui.navLabels()).toEqual([...builtInNav.slice(0, 8), 'ต้นทุนทดสอบ', ...builtInNav.slice(8)]);
    await ui.controls.navigate('members'); expect(ui.query('h1')!.textContent).toBe('สมาชิก');
  });

  it('registers a classic page script that runs before admin.js', async () => {
    const script = `(globalThis.PostDeeAdminPages ??= []).push({ id: 'scripted', name: 'หน้าจากสคริปต์', iconPath: 'M3 3h18',
      create(ctx) { return { async load() {}, render() { return ctx.h('p', { class: 'scripted' }, 'role ' + ctx.role() + ' ' + ctx.environment()); }, asOf() { return null; } }; } });`;
    const ui = await openAdminBrowser({ pageScripts: [script] });
    expect(ui.navLabels().at(-1)).toBe('หน้าจากสคริปต์');
    await ui.clickNav('หน้าจากสคริปต์');
    expect(ui.query('.scripted')!.textContent).toBe('role OWNER LOCAL');
    expect(ui.query('.refresh-status')!.textContent).toContain('ยังไม่มีข้อมูลที่ยืนยันแล้ว');
  });

  it('shows an owner-only page to owners and hides it from viewers', async () => {
    const owner = fixture({ ownerOnly: true }); const ownerUi = await open([owner.page]);
    expect(ownerUi.navLabels()).toContain('ต้นทุนทดสอบ');
    await ownerUi.clickNav('ต้นทุนทดสอบ'); expect(ownerUi.query('.fixture-page')).not.toBeNull();

    const viewer = fixture({ ownerOnly: true }); const viewerUi = await open([viewer.page], { role: 'VIEWER' });
    expect(viewerUi.navLabels()).toEqual(builtInNav);
    await viewerUi.controls.navigate('costs'); await flush();
    expect(viewerUi.state().view).toBe('members'); expect(viewer.created).toHaveLength(0);
    expect(viewerUi.requestsTo('fixture/data')).toHaveLength(0);
  });

  it('does not carry an owner-only page into a viewer sign-in on the same browser', async () => {
    const { page, created } = fixture({ ownerOnly: true }); let role = 'OWNER';
    const ui = await open([page], { routes: { 'fixture/data': () => data(['a']), session: () => reply({ role, environment: 'LOCAL' }) } });
    await ui.clickNav('ต้นทุนทดสอบ'); expect(created).toHaveLength(1);
    await ui.controls.logout(); role = 'VIEWER'; await ui.controls.login(); await flush();
    expect(ui.state().view).toBe('members'); expect(ui.navLabels()).toEqual(builtInNav); expect(created).toHaveLength(1);
    expect(ui.query('.fixture-page')).toBeNull();
  });

  it('lets a page read a CSV answer as text and still reports a refused CSV in Thai', async () => {
    const csvReply: AdminReply = { ok: true, status: 200, json: async () => { throw new Error('not JSON'); }, text: async () => 'id,email\r\nu1,a@example.com' };
    const results: unknown[] = [];
    const { page, created } = fixture(); const ui = await open([page], { routes: { 'fixture/data': () => data(['a']), 'fixture/export': () => csvReply,
      'fixture/json': () => reply({ ok: 1 }), 'fixture/refused': () => reply({ code: 'ADMIN_FIXTURE_FAILED' }, 409) } });
    await ui.clickNav('ต้นทุนทดสอบ'); const ctx = created[0] as unknown as { api(path: string, body?: unknown, options?: { csv?: boolean }): Promise<unknown> };
    results.push(await ctx.api('fixture/export', { plan: 'PRO' }, { csv: true }));
    results.push(await ctx.api('fixture/json', {}, { csv: false }), await ctx.api('fixture/json', {}));
    expect(results).toEqual(['id,email\r\nu1,a@example.com', { ok: 1 }, { ok: 1 }]);
    expect(ui.requestsTo('fixture/export')[0]).toMatchObject({ method: 'POST', body: { plan: 'PRO' } });
    await expect(ctx.api('fixture/refused', {}, { csv: true })).rejects.toThrow('โหลดต้นทุนทดสอบไม่ได้');
  });
});

// The member panel registry in web/admin.js (globalThis.PostDeeAdminMemberPanels), driven through fixture panels.
type PanelCtx = { h: (...args: unknown[]) => { setAttribute(name: string, value: string): void }; button: (...args: unknown[]) => unknown; when(value: string): string;
  translate(value: string): string; role(): string; api(path: string, body?: unknown, options?: { signal?: AbortSignal; csv?: boolean }): Promise<unknown> };
type PanelFixture = { id: string; messages?: Record<string, string>; create?: (ctx: PanelCtx) => unknown };
const panelFixture = (id = 'notes', extra: Partial<PanelFixture> = {}) => {
  const calls: string[] = []; const contexts: PanelCtx[] = [];
  const panel: PanelFixture = { id, messages: { ADMIN_PANEL_FIXTURE: 'ข้อความแผงทดสอบ', ADMIN_DATA_UNAVAILABLE: 'panel must not replace core text' },
    create(ctx) {
      contexts.push(ctx); const instance = contexts.length; calls.push(`create ${instance}`); let shown = '';
      return {
        open(member: { id: string }) { calls.push(`open ${instance} ${member.id}`); shown = member.id; },
        render(member: { id: string }) { calls.push(`render ${instance} ${member.id}`); const node = ctx.h('section', { class: `panel-${id}` }, `panel ${instance} ${shown} ${ctx.role()}`); return node; },
        close() { calls.push(`close ${instance}`); }
      };
    }, ...extra };
  return { panel, calls, contexts };
};
// Panels reach the vm through an ignored page entry (its id is not a valid page id), so their closures stay in the test.
const withPanels = (panels: unknown[], options: AdminBrowserOptions = {}) => openAdminBrowser({ ...options,
  pages: [{ id: 'Panels', panels }], pageScripts: ['globalThis.PostDeeAdminMemberPanels = globalThis.PostDeeAdminPages.find(page => page && page.panels).panels;'] });
const drawer = (ui: Awaited<ReturnType<typeof openAdminBrowser>>) => ui.query('.drawer')!;
const drawerButton = (ui: Awaited<ReturnType<typeof openAdminBrowser>>, text: string) => {
  const found = drawer(ui).querySelectorAll('button').find(item => item.textContent === text); if (!found) throw new Error(`Missing drawer button: ${text}`); return found;
};

describe('administrator member panels', () => {
  beforeEach(() => { vi.useFakeTimers(); vi.setSystemTime(new Date('2026-10-18T08:00:00Z')); });
  afterEach(() => { vi.useRealTimers(); });

  it('creates a panel on first use, opens it with the member and renders it between the facts and the actions', async () => {
    const { panel, calls } = panelFixture(); const ui = await withPanels([panel]);
    expect(calls).toEqual([]);
    await ui.controls.openMember({ id: 'fixture-member' }); await flush();
    expect(calls).toEqual(['create 1', 'open 1 fixture-member', 'render 1 fixture-member']);
    const children = drawer(ui).children; const node = drawer(ui).querySelector('.panel-notes')!;
    expect(node.textContent).toBe('panel 1 fixture-member OWNER');
    const index = children.indexOf(node);
    const facts = children.findIndex(child => child.textContent.startsWith('สมัครเมื่อ'));
    const actions = children.findIndex(child => child.textContent.startsWith('การเปิดข้อมูลสมาชิกยังไม่เปลี่ยนสิทธิ์'));
    expect(facts).toBeGreaterThan(-1); expect(index).toBeGreaterThan(facts); expect(index).toBeLessThan(actions);
    expect(index).toBeLessThan(children.indexOf(drawer(ui).querySelector('.drawer-actions')!));
  });

  it('renders the panel on every member-details render, never in the trial or deletion forms, and closes it with the drawer', async () => {
    const { panel, calls } = panelFixture(); const ui = await withPanels([panel]);
    await ui.controls.openMember({ id: 'fixture-member' }); await flush(); calls.length = 0;
    await drawerButton(ui, 'ให้สิทธิ์ทดลอง').click();
    expect(drawer(ui).querySelector('.panel-notes')).toBeNull(); expect(calls).toEqual([]);
    await drawerButton(ui, 'กลับไปข้อมูลสมาชิก').click();
    expect(drawer(ui).querySelector('.panel-notes')).not.toBeNull(); expect(calls).toEqual(['render 1 fixture-member']);
    await drawerButton(ui, 'ลบบัญชีนี้').click();
    expect(drawer(ui).querySelector('.panel-notes')).toBeNull();
    await drawerButton(ui, 'กลับไปข้อมูลสมาชิก').click(); ui.controls.render();
    expect(calls).toEqual(['render 1 fixture-member', 'render 1 fixture-member', 'render 1 fixture-member']);
    await drawerButton(ui, 'ปิด').click();
    expect(ui.query('.drawer')).toBeNull(); expect(calls.at(-1)).toBe('close 1');
    // The next drawer reuses the instance and opens it again.
    await ui.controls.openMember({ id: 'fixture-member' }); await flush();
    expect(calls.slice(-2)).toEqual(['open 1 fixture-member', 'render 1 fixture-member']);
  });

  it('shows the panel to viewers', async () => {
    const { panel } = panelFixture(); const ui = await withPanels([panel], { role: 'VIEWER' });
    await ui.controls.openMember({ id: 'fixture-member' }); await flush();
    expect(drawer(ui).querySelector('.panel-notes')!.textContent).toBe('panel 1 fixture-member VIEWER');
    expect(drawer(ui).textContent).toContain('บัญชีผู้ดูแลนี้มีสิทธิ์ดูข้อมูลเท่านั้น');
    expect(drawer(ui).querySelectorAll('.stack')).toHaveLength(0);
  });

  it('gives panels a guarded context and drops them on logout', async () => {
    const { panel, calls, contexts } = panelFixture(); const ui = await withPanels([panel], { routes: { 'notes/list': () => reply({ notes: [] }),
      'fixture/refused': () => reply({ code: 'ADMIN_PANEL_FIXTURE' }, 409), 'fixture/core': () => reply({ code: 'ADMIN_DATA_UNAVAILABLE' }, 503) } });
    await ui.controls.openMember({ id: 'fixture-member' }); await flush();
    const ctx = contexts[0];
    expect(Object.keys(ctx).sort()).toEqual(['api', 'button', 'h', 'role', 'translate', 'when']);
    expect(ctx.translate('PRO')).toBe('Pro'); expect(ctx.when('2026-10-18T08:00:00Z')).toContain('2569');
    await expect(ctx.api('notes/list', { userId: 'fixture-member' })).resolves.toEqual({ notes: [] });
    await expect(ctx.api('fixture/refused', {})).rejects.toThrow('ข้อความแผงทดสอบ');
    await expect(ctx.api('fixture/core', {})).rejects.toThrow('ยังโหลดข้อมูลไม่ได้');
    await ui.controls.logout();
    expect(calls.at(-1)).toBe('close 1');
    await expect(ctx.api('notes/list', { userId: 'fixture-member' })).rejects.toThrow();
    await ui.controls.login(); await flush(); await ui.controls.openMember({ id: 'fixture-member' }); await flush();
    expect(contexts).toHaveLength(2); expect(drawer(ui).querySelector('.panel-notes')!.textContent).toContain('panel 2');
  });

  it('keeps the drawer working when a panel throws', async () => {
    const good = panelFixture('good');
    const brokenCreate = panelFixture('brokencreate', { create: () => { throw new Error('create failed'); } });
    const brokenRender = panelFixture('brokenrender', { create: () => ({ open() { throw new Error('open failed'); }, render() { throw new Error('render failed'); },
      close() { throw new Error('close failed'); } }) });
    const rejecting = panelFixture('rejecting', { create: () => ({ open: () => Promise.reject(new Error('async open failed')), render: () => null, close: () => Promise.reject(new Error('x')) }) });
    const ui = await withPanels([brokenCreate.panel, brokenRender.panel, rejecting.panel, good.panel]);
    await ui.controls.openMember({ id: 'fixture-member' }); await flush();
    expect(drawer(ui).textContent).toContain('member@example.com');
    expect(drawer(ui).querySelector('.panel-good')!.textContent).toBe('panel 1 fixture-member OWNER');
    const errors = drawer(ui).querySelectorAll('.error');
    expect(errors.map(error => [error.textContent, error.getAttribute('role')])).toEqual([
      ['แสดงส่วนนี้ไม่ได้ ปิดแล้วเปิดข้อมูลสมาชิกใหม่', 'alert'], ['แสดงส่วนนี้ไม่ได้ ปิดแล้วเปิดข้อมูลสมาชิกใหม่', 'alert']]);
    await drawerButton(ui, 'ปิด').click(); await flush();
    expect(ui.query('.drawer')).toBeNull(); expect(good.calls.at(-1)).toBe('close 1');
  });

  it('ignores invalid and duplicate panel ids', async () => {
    const valid = panelFixture('notes');
    const invalid = [panelFixture('Notes'), panelFixture('with-dash'), panelFixture('notes'), panelFixture('nocreate', { create: undefined }), panelFixture('')];
    const ui = await withPanels([null, 5, ...[valid, ...invalid].map(item => item.panel)]);
    await ui.controls.openMember({ id: 'fixture-member' }); await flush();
    expect(valid.calls).toEqual(['create 1', 'open 1 fixture-member', 'render 1 fixture-member']);
    for (const item of invalid) expect(item.calls).toEqual([]);
    expect(drawer(ui).querySelectorAll('.panel-notes')).toHaveLength(1);
  });
});
