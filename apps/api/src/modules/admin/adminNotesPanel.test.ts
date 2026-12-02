import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { deferred, fixtureMember, flush, openAdminBrowser, reply, type AdminBrowser, type AdminReply, type AdminRequest, type AdminRoute, TestElement } from './adminBrowserHarness.mjs';

// The internal notes panel (web/admin-notes.js) in the member drawer, run against fixture
// responses in the shape of POST /admin/api/notes/list, notes/add and notes/delete.
type Note = { id: string; body: string; createdAt: string; author: { id: string; role: 'OWNER' | 'VIEWER' | null; you: boolean }; canDelete: boolean };
const note = (id: string, body: string, createdAt: string, author: Note['author'], canDelete = true): Note => ({ id, body, createdAt, author, canDelete });
const NOTES: Note[] = [
  note('n3', 'ลูกค้าแจ้งทางอีเมล\nขอให้ตรวจโพสต์ที่ค้าง', '2026-12-03T07:00:00.000Z', { id: 'owner-uid', role: 'OWNER', you: true }),
  note('n2', 'โทรคุยแล้ว', '2026-12-02T07:00:00.000Z', { id: 'viewer-uid', role: 'VIEWER', you: false }),
  note('n1', 'บันทึกจากเจ้าของอีกคน', '2026-12-01T07:00:00.000Z', { id: 'owner-2', role: 'OWNER', you: false }),
  note('n0', 'บันทึกเก่า', '2026-11-30T07:00:00.000Z', { id: 'gone-uid', role: null, you: false })
];
const bangkok = (iso: string) => new Intl.DateTimeFormat('th-TH', { dateStyle: 'medium', timeStyle: 'short', timeZone: 'Asia/Bangkok' }).format(new Date(iso));
const listReply = (notes: Note[] = NOTES) => reply({ notes: structuredClone(notes), limit: 100, checkedAt: '2026-12-03T08:00:00.000Z' });
const member = (id: string) => ({ ...fixtureMember, id, email: `${id}@example.com` });

type Fixture = { ui: AdminBrowser; lists(): AdminRequest[]; adds(): AdminRequest[]; deletes(): AdminRequest[]; ids: string[] };
const openNotes = async (options: { role?: 'OWNER' | 'VIEWER'; routes?: Record<string, AdminRoute>; open?: boolean } = {}): Promise<Fixture> => {
  const ui = await openAdminBrowser({ pageFiles: ['admin-notes.js'], role: options.role, routes: {
    member: request => reply({ member: member(String(request.body.userId)), checkedAt: '2026-12-03T08:00:00.000Z' }),
    'notes/list': () => listReply(),
    'notes/add': request => reply({ status: 'ok', note: note(String(request.body.id), String(request.body.body), '2026-12-03T08:00:00.000Z', { id: 'owner-uid', role: 'OWNER', you: true }) }),
    'notes/delete': () => reply({ status: 'ok' }),
    ...options.routes } });
  // Every new id is distinct, so a replay is visible as the same id.
  const ids: string[] = []; ui.global.crypto = { randomUUID: () => { const id = `uuid-${ids.length + 1}`; ids.push(id); return id; } };
  if (options.open ?? true) { await ui.controls.openMember({ id: 'fixture-member' }); await flush(); }
  return { ui, ids, lists: () => ui.requestsTo('notes/list'), adds: () => ui.requestsTo('notes/add'), deletes: () => ui.requestsTo('notes/delete') };
};
const panel = (ui: AdminBrowser) => { const found = ui.query('.notes-panel'); if (!found) throw new Error('Missing notes panel'); return found; };
const notes = (ui: AdminBrowser) => panel(ui).querySelectorAll('.note');
const noteSummary = (item: TestElement) => [item.querySelector('.note-body')!.textContent, item.querySelector('.note-meta')!.textContent,
  item.querySelectorAll('button').map(button => button.textContent).join('|')];
const draft = (ui: AdminBrowser) => { const found = panel(ui).querySelector('textarea'); if (!found) throw new Error('Missing note draft'); return found; };
const type = async (ui: AdminBrowser, text: string) => { const input = draft(ui); input.value = text; await input.emit('input'); };
const panelButton = (ui: AdminBrowser, text: string, scope: TestElement = panel(ui)) => {
  const found = scope.querySelectorAll('button').find(item => item.textContent === text); if (!found) throw new Error(`Missing panel button: ${text}`); return found;
};
const save = async (ui: AdminBrowser) => { await panelButton(ui, 'บันทึก').click(); await flush(); };
const counter = (ui: AdminBrowser) => panel(ui).querySelector('.notes-counter')!.textContent;
const alerts = (ui: AdminBrowser) => panel(ui).querySelectorAll('[role=alert]').map(item => item.textContent);
const noBrokenText = (ui: AdminBrowser) => { for (const word of ['undefined', 'null', 'NaN', '[object Object]']) expect(panel(ui).textContent, word).not.toContain(word); };

describe('administrator internal notes panel', () => {
  beforeEach(() => { vi.useFakeTimers(); vi.setSystemTime(new Date('2026-12-03T08:00:00Z')); });
  afterEach(() => { vi.useRealTimers(); });

  it('lists the notes of the opened member, newest first, with authors and delete only where allowed', async () => {
    const { ui, lists } = await openNotes();
    expect(lists()).toHaveLength(1); expect(lists()[0].method).toBe('POST'); expect(lists()[0].body).toEqual({ userId: 'fixture-member' });
    expect(panel(ui).querySelector('h3')!.textContent).toBe('บันทึกภายใน');
    expect(panel(ui).textContent).toContain('เฉพาะผู้ดูแลเห็น · ลูกค้าไม่เห็นบันทึกนี้');
    expect(notes(ui).map(noteSummary)).toEqual([
      ['ลูกค้าแจ้งทางอีเมล\nขอให้ตรวจโพสต์ที่ค้าง', `คุณ · ${bangkok('2026-12-03T07:00:00.000Z')}`, 'ลบ'],
      ['โทรคุยแล้ว', `ผู้ดูแล · ${bangkok('2026-12-02T07:00:00.000Z')}`, 'ลบ'],
      ['บันทึกจากเจ้าของอีกคน', `เจ้าของระบบ · ${bangkok('2026-12-01T07:00:00.000Z')}`, 'ลบ'],
      ['บันทึกเก่า', `ผู้ดูแลที่ไม่อยู่ในระบบแล้ว · ${bangkok('2026-11-30T07:00:00.000Z')}`, 'ลบ']]);
    expect(notes(ui)[0].querySelector('.note-body')!.classList.contains('pre-line')).toBe(true);
    // The panel sits in the drawer, before the action buttons.
    const children = ui.query('.drawer')!.children;
    expect(children.indexOf(panel(ui))).toBeLessThan(children.findIndex(child => child instanceof TestElement && child.classList.contains('stack')));
    expect(draft(ui).getAttribute('maxlength')).toBe('1000');
    expect(draft(ui).getAttribute('placeholder')).toBe('เช่น ลูกค้าแจ้งทางอีเมลว่า… (ห้ามใส่รหัสผ่านหรือข้อมูลบัตร)');
    expect(panel(ui).textContent).toContain('เพิ่มบันทึก');
    noBrokenText(ui);
  });

  it('shows viewers every note but the delete button only on notes they may delete', async () => {
    const viewerNotes = [note('v2', 'ของฉัน', '2026-12-03T07:00:00.000Z', { id: 'viewer-uid', role: 'VIEWER', you: true }),
      note('v1', 'ของเจ้าของ', '2026-12-02T07:00:00.000Z', { id: 'owner-uid', role: 'OWNER', you: false }, false)];
    const { ui } = await openNotes({ role: 'VIEWER', routes: { 'notes/list': () => listReply(viewerNotes) } });
    expect(notes(ui).map(noteSummary)).toEqual([
      ['ของฉัน', `คุณ · ${bangkok('2026-12-03T07:00:00.000Z')}`, 'ลบ'], ['ของเจ้าของ', `เจ้าของระบบ · ${bangkok('2026-12-02T07:00:00.000Z')}`, '']]);
    expect(draft(ui)).toBeTruthy(); expect(panelButton(ui, 'บันทึก')).toBeTruthy();
  });

  it('shows loading, an error with a working retry, and the empty state', async () => {
    const gate = deferred<AdminReply>();
    const { ui, lists } = await openNotes({ routes: { 'notes/list': () => gate.promise } });
    expect(panel(ui).textContent).toContain('กำลังโหลดบันทึก…'); expect(notes(ui)).toHaveLength(0);
    gate.resolve(reply({ code: 'ADMIN_NOTES_UNAVAILABLE' }, 503)); await flush();
    expect(alerts(ui)).toEqual(['ยังโหลดหรือบันทึกไม่ได้ กรุณาลองใหม่']);
    ui.route('notes/list', () => listReply([]));
    await panelButton(ui, 'ลองใหม่').click(); await flush();
    expect(lists()).toHaveLength(2); expect(alerts(ui)).toEqual([]);
    expect(panel(ui).textContent).toContain('ยังไม่มีบันทึกสำหรับสมาชิกนี้');
    // A member who is gone reads the console's own text.
    ui.route('notes/list', () => reply({ code: 'ADMIN_MEMBER_NOT_FOUND' }, 404));
    await ui.controls.openMember({ id: 'fixture-member' }); await flush();
    expect(alerts(ui)).toEqual(['ไม่พบบัญชีสมาชิกนี้แล้ว']);
    noBrokenText(ui);
  });

  it('adds a note with one id per draft, replays it after a failure and puts the saved note on top', async () => {
    const gate = deferred<AdminReply>(); let mode: 'network' | 'slow' | 'ok' = 'network';
    const { ui, adds, ids } = await openNotes({ routes: { 'notes/add': request => {
      if (mode === 'network') throw new TypeError('Failed to fetch');
      if (mode === 'slow') return gate.promise;
      return reply({ status: 'ok', note: note(String(request.body.id), String(request.body.body), '2026-12-03T08:00:00.000Z', { id: 'owner-uid', role: 'OWNER', you: true }) });
    } } });
    const saveButton = () => panelButton(ui, 'บันทึก');
    expect(counter(ui)).toBe('0/1,000'); expect(saveButton().disabled).toBe(true);
    await type(ui, '   \n  '); expect(saveButton().disabled).toBe(true); expect(counter(ui)).toBe('6/1,000');
    await type(ui, '  ลูกค้าขอเลื่อนวันโพสต์\nรอยืนยัน  '); expect(saveButton().disabled).toBe(false);
    expect(counter(ui)).toBe('35/1,000');
    await save(ui);
    expect(adds()).toHaveLength(1); expect(adds()[0].body).toEqual({ id: 'uuid-1', userId: 'fixture-member', body: 'ลูกค้าขอเลื่อนวันโพสต์\nรอยืนยัน' });
    expect(alerts(ui)).toEqual(['เชื่อมต่อระบบไม่ได้ กรุณาตรวจอินเทอร์เน็ตแล้วลองใหม่']);
    expect(draft(ui).value).toBe('  ลูกค้าขอเลื่อนวันโพสต์\nรอยืนยัน  ');
    // Saving again replays the same id; while it runs the button is disabled.
    mode = 'slow'; await saveButton().click(); await flush();
    expect(adds()[1].body).toEqual(adds()[0].body);
    expect(panel(ui).querySelectorAll('button').find(item => item.textContent === 'กำลังบันทึก…')!.disabled).toBe(true);
    expect(alerts(ui)).toEqual([]);
    gate.resolve(reply({ status: 'ok', note: note('uuid-1', 'ลูกค้าขอเลื่อนวันโพสต์\nรอยืนยัน', '2026-12-03T08:00:00.000Z', { id: 'owner-uid', role: 'OWNER', you: true }) }));
    await flush();
    expect(notes(ui)).toHaveLength(5); expect(noteSummary(notes(ui)[0])).toEqual(['ลูกค้าขอเลื่อนวันโพสต์\nรอยืนยัน', `คุณ · ${bangkok('2026-12-03T08:00:00.000Z')}`, 'ลบ']);
    expect(draft(ui).value).toBe(''); expect(counter(ui)).toBe('0/1,000'); expect(saveButton().disabled).toBe(true);
    // The next note gets a new id.
    mode = 'ok'; await type(ui, 'บันทึกถัดไป'); await save(ui);
    expect(adds()[2].body).toEqual({ id: ids[1], userId: 'fixture-member', body: 'บันทึกถัดไป' }); expect(ids[1]).not.toBe('uuid-1');
    expect(notes(ui).map(item => item.querySelector('.note-body')!.textContent).slice(0, 2)).toEqual(['บันทึกถัดไป', 'ลูกค้าขอเลื่อนวันโพสต์\nรอยืนยัน']);
  });

  it('starts a new id after a conflict and reloads the list', async () => {
    const { ui, adds, lists } = await openNotes({ routes: { 'notes/add': () => reply({ code: 'ADMIN_REQUEST_CONFLICT' }, 409) } });
    await type(ui, 'แก้หลังส่งไม่สำเร็จ'); await save(ui);
    expect(alerts(ui)).toEqual(['บันทึกนี้ถูกแก้หลังส่งไม่สำเร็จ กดบันทึกอีกครั้งเพื่อส่งเป็นบันทึกใหม่']);
    expect(lists()).toHaveLength(2); expect(draft(ui).value).toBe('แก้หลังส่งไม่สำเร็จ');
    ui.route('notes/add', request => reply({ status: 'ok', note: note(String(request.body.id), String(request.body.body), '2026-12-03T08:00:00.000Z', { id: 'owner-uid', role: 'OWNER', you: true }) }));
    await save(ui);
    expect(adds().map(request => request.body.id)).toEqual(['uuid-1', 'uuid-2']); expect(alerts(ui)).toEqual([]);
  });

  it('maps the note error codes to plain Thai inside the panel', async () => {
    const { ui } = await openNotes();
    for (const [code, status, text] of [['ADMIN_NOTE_INVALID', 400, 'พิมพ์บันทึก 1–1,000 ตัวอักษร'],
      ['ADMIN_NOTE_LIMIT', 409, 'สมาชิกนี้มีบันทึกครบ 100 รายการแล้ว ลบบันทึกเก่าก่อน'],
      ['ADMIN_NOTES_UNAVAILABLE', 503, 'ยังโหลดหรือบันทึกไม่ได้ กรุณาลองใหม่'], ['ADMIN_MEMBER_NOT_FOUND', 404, 'ไม่พบบัญชีสมาชิกนี้แล้ว']] as const) {
      ui.route('notes/add', () => reply({ code }, status)); await type(ui, `ข้อความ ${code}`); await save(ui);
      expect(alerts(ui), code).toEqual([text]);
      expect(panel(ui).querySelector('[role=alert]')!.classList.contains('error')).toBe(true);
    }
  });

  it('replaces the form when the member has the most notes allowed', async () => {
    const full = Array.from({ length: 100 }, (_, index) => note(`f${index}`, `บันทึก ${index}`, '2026-12-01T07:00:00.000Z', { id: 'owner-uid', role: 'OWNER', you: true }));
    const { ui } = await openNotes({ routes: { 'notes/list': () => listReply(full) } });
    expect(notes(ui)).toHaveLength(100); expect(panel(ui).querySelector('textarea')).toBeNull();
    expect(panel(ui).textContent).toContain('ครบ 100 บันทึกแล้ว ลบบันทึกเก่าก่อนเพิ่มใหม่');
    expect(panel(ui).querySelectorAll('button').some(item => item.textContent === 'บันทึก')).toBe(false);

    // Reaching the limit with a save also replaces the form.
    const ninetyNine = full.slice(1);
    const second = await openNotes({ routes: { 'notes/list': () => listReply(ninetyNine) } });
    await type(second.ui, 'บันทึกที่ร้อย'); await save(second.ui);
    expect(notes(second.ui)).toHaveLength(100); expect(panel(second.ui).querySelector('textarea')).toBeNull();
    expect(panel(second.ui).textContent).toContain('ครบ 100 บันทึกแล้ว');
  });

  it('asks inside the note before deleting, can cancel, and reloads after a delete', async () => {
    const { ui, deletes, lists } = await openNotes();
    const target = () => notes(ui).find(item => item.querySelector('.note-body')!.textContent === 'โทรคุยแล้ว')!;
    await panelButton(ui, 'ลบ', target()).click();
    expect(target().textContent).toContain('ลบบันทึกนี้ถาวร?');
    expect(panelButton(ui, 'ยืนยันลบ', target()).classList.contains('danger')).toBe(true);
    expect(notes(ui).filter(item => item.textContent.includes('ลบบันทึกนี้ถาวร?'))).toHaveLength(1);
    await panelButton(ui, 'ยกเลิก', target()).click();
    expect(target().textContent).not.toContain('ลบบันทึกนี้ถาวร?'); expect(deletes()).toHaveLength(0);

    ui.route('notes/list', () => listReply(NOTES.filter(item => item.id !== 'n2')));
    await panelButton(ui, 'ลบ', target()).click(); await panelButton(ui, 'ยืนยันลบ', target()).click(); await flush();
    expect(deletes()).toHaveLength(1); expect(deletes()[0].body).toEqual({ id: 'n2', userId: 'fixture-member' });
    expect(lists()).toHaveLength(2); expect(target()).toBeUndefined(); expect(notes(ui)).toHaveLength(3); expect(alerts(ui)).toEqual([]);
  });

  it('treats a note that is already gone as deleted and shows a refused delete inside the note', async () => {
    const { ui, lists } = await openNotes({ routes: { 'notes/delete': request => request.body.id === 'n1'
      ? reply({ code: 'ADMIN_NOTE_NOT_FOUND' }, 404) : reply({ code: 'ADMIN_NOTE_FORBIDDEN' }, 403) } });
    const byBody = (body: string) => notes(ui).find(item => item.querySelector('.note-body')!.textContent === body);
    ui.route('notes/list', () => listReply(NOTES.filter(item => item.id !== 'n1')));
    await panelButton(ui, 'ลบ', byBody('บันทึกจากเจ้าของอีกคน')!).click();
    await panelButton(ui, 'ยืนยันลบ', byBody('บันทึกจากเจ้าของอีกคน')!).click(); await flush();
    expect(byBody('บันทึกจากเจ้าของอีกคน')).toBeUndefined(); expect(alerts(ui)).toEqual([]); expect(lists()).toHaveLength(2);

    await panelButton(ui, 'ลบ', byBody('บันทึกเก่า')!).click();
    await panelButton(ui, 'ยืนยันลบ', byBody('บันทึกเก่า')!).click(); await flush();
    const refused = byBody('บันทึกเก่า')!;
    expect(refused.querySelector('[role=alert]')!.textContent).toBe('ลบได้เฉพาะบันทึกของตัวเอง เจ้าของระบบลบได้ทุกบันทึก');
    expect(notes(ui)).toHaveLength(3);
  });

  it('never shows a slow answer for a previous member under the next member', async () => {
    const slow = deferred<AdminReply>();
    const { ui, lists } = await openNotes({ open: false, routes: { 'notes/list': request => request.body.userId === 'member-a' ? slow.promise
      : listReply([note('b1', 'บันทึกของสมาชิก B', '2026-12-03T07:00:00.000Z', { id: 'owner-uid', role: 'OWNER', you: true })]) } });
    await ui.controls.openMember({ id: 'member-a' }); await flush();
    expect(panel(ui).textContent).toContain('กำลังโหลดบันทึก…');
    await ui.controls.openMember({ id: 'member-b' }); await flush();
    expect(lists().map(request => request.body.userId)).toEqual(['member-a', 'member-b']);
    expect(lists()[0].signal.aborted).toBe(true);
    slow.resolve(listReply([note('a1', 'บันทึกของสมาชิก A', '2026-12-03T07:00:00.000Z', { id: 'owner-uid', role: 'OWNER', you: true })])); await flush();
    expect(ui.query('.drawer')!.textContent).toContain('member-b@example.com');
    expect(notes(ui).map(item => item.querySelector('.note-body')!.textContent)).toEqual(['บันทึกของสมาชิก B']);

    // Closing the drawer also drops a late answer.
    const late = deferred<AdminReply>(); ui.route('notes/list', () => late.promise);
    await ui.controls.openMember({ id: 'member-c' }); await flush();
    await panelButton(ui, 'ปิด', ui.query('.drawer')!).click();
    late.resolve(listReply([note('c1', 'บันทึกของสมาชิก C', '2026-12-03T07:00:00.000Z', { id: 'owner-uid', role: 'OWNER', you: true })])); await flush();
    expect(ui.text()).not.toContain('บันทึกของสมาชิก C');
  });

  it('keeps the draft and the typing focus across a console render, and clears it for another member', async () => {
    const { ui } = await openNotes();
    await type(ui, 'ร่างที่ยังไม่บันทึก'); const before = draft(ui); before.focus();
    ui.controls.render(); await flush();
    expect(draft(ui).value).toBe('ร่างที่ยังไม่บันทึก'); expect(counter(ui)).toBe('19/1,000');
    expect(panelButton(ui, 'บันทึก').disabled).toBe(false);
    expect(ui.document.activeElement).toBe(draft(ui));
    expect(notes(ui)).toHaveLength(4);
    // Reopening the same member keeps the draft; another member starts empty.
    await ui.controls.openMember({ id: 'fixture-member' }); await flush();
    expect(draft(ui).value).toBe('ร่างที่ยังไม่บันทึก');
    await ui.controls.openMember({ id: 'member-b' }); await flush();
    expect(draft(ui).value).toBe(''); expect(counter(ui)).toBe('0/1,000');
  });

  it('never saves a draft under another member after the drawer moved on', async () => {
    const slow = deferred<AdminReply>();
    const { ui, adds } = await openNotes({ routes: { 'notes/add': () => slow.promise } });
    await type(ui, 'ของสมาชิกแรก'); await save(ui);
    await ui.controls.openMember({ id: 'member-b' }); await flush();
    slow.resolve(reply({ status: 'ok', note: note('uuid-1', 'ของสมาชิกแรก', '2026-12-03T08:00:00.000Z', { id: 'owner-uid', role: 'OWNER', you: true }) })); await flush();
    expect(adds()).toHaveLength(1); expect(adds()[0].body.userId).toBe('fixture-member');
    expect(panel(ui).textContent).not.toContain('ของสมาชิกแรก'); expect(panelButton(ui, 'บันทึก').disabled).toBe(true);
  });

  it('survives malformed list answers', async () => {
    const { ui } = await openNotes({ routes: { 'notes/list': () => reply({ notes: [null, 5, { id: 'x' }, { id: 'y', body: 'มีแค่ข้อความ', author: 'x', createdAt: 'not a date' }], limit: 'x' }) } });
    expect(notes(ui).map(noteSummary)).toEqual([['—', 'ผู้ดูแลที่ไม่อยู่ในระบบแล้ว · —', ''], ['มีแค่ข้อความ', 'ผู้ดูแลที่ไม่อยู่ในระบบแล้ว · —', '']]);
    expect(draft(ui)).toBeTruthy(); noBrokenText(ui);
  });
});
