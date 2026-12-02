// Member panel "บันทึกภายใน" in the member drawer (owners and viewers): short internal notes
// about a member that customers never see. Registered through the PostDeeAdminMemberPanels
// registry (see admin.js); it must stay a classic script, so no import/export.
//
// The console rebuilds the drawer on every render, so the panel keeps one root node and one
// draft textarea per instance and repaints only its own parts: typing is never redrawn away.
// A draft keeps one browser-made id until the server confirms it, so pressing save again after
// a failure replays the same note instead of adding a second one.
(() => {
  const messages = {
    ADMIN_NOTE_INVALID: 'พิมพ์บันทึก 1–1,000 ตัวอักษร',
    ADMIN_NOTE_LIMIT: 'สมาชิกนี้มีบันทึกครบ 100 รายการแล้ว ลบบันทึกเก่าก่อน',
    ADMIN_NOTE_NOT_FOUND: 'ไม่พบบันทึกนี้แล้ว',
    ADMIN_NOTE_FORBIDDEN: 'ลบได้เฉพาะบันทึกของตัวเอง เจ้าของระบบลบได้ทุกบันทึก',
    ADMIN_NOTES_UNAVAILABLE: 'ยังโหลดหรือบันทึกไม่ได้ กรุณาลองใหม่'
  };
  // The core text for this code talks about trial requests, so the panel uses its own.
  const ownMessages = {
    ADMIN_REQUEST_CONFLICT: 'บันทึกนี้ถูกแก้หลังส่งไม่สำเร็จ กดบันทึกอีกครั้งเพื่อส่งเป็นบันทึกใหม่'
  };
  const MAX_LENGTH = 1000;
  const AUTHOR_ROLES = { OWNER: 'เจ้าของระบบ', VIEWER: 'ผู้ดูแล' };

  const fmtCount = new Intl.NumberFormat('th-TH');
  const num = value => typeof value === 'number' && Number.isFinite(value) ? value : null;
  const obj = value => value && typeof value === 'object' && !Array.isArray(value) ? value : {};
  const list = value => Array.isArray(value) ? value : [];
  const str = value => typeof value === 'string' ? value : '';
  const validTime = value => typeof value === 'string' && Number.isFinite(Date.parse(value));
  const errorText = failure => messages[failure?.code] ?? ownMessages[failure?.code] ?? (str(failure?.message) || messages.ADMIN_NOTES_UNAVAILABLE);
  const cleanNotes = value => list(value).map(obj).filter(item => str(item.id));
  const focus = element => { try { element?.focus?.(); } catch { /* focus is best effort */ } };

  function create(ctx) {
    const { h, button } = ctx;
    // Per member: memberEpoch changes on every open and close, so an answer for an
    // earlier drawer is never painted; loadSeq orders list reads inside one drawer.
    let memberId = null; let memberEpoch = 0; let loadSeq = 0; let controller = null;
    let status = 'idle'; let loadError = ''; let notes = []; let limit = 100;
    let draft = ''; let draftId = null; let saving = false; let formError = '';
    let confirmId = null; let deletingId = null; let noteErrors = {};

    const listNode = h('div', { class: 'notes-list-slot' });
    const textarea = h('textarea', { maxlength: MAX_LENGTH, rows: 4, 'data-focus': 'notes-draft', 'aria-label': 'เพิ่มบันทึก',
      placeholder: 'เช่น ลูกค้าแจ้งทางอีเมลว่า… (ห้ามใส่รหัสผ่านหรือข้อมูลบัตร)', oninput: event => { draft = String(event.target.value ?? ''); paintForm(); } });
    const counterNode = h('span', { class: 'muted notes-counter', 'aria-live': 'polite' });
    const saveButton = button('บันทึก', () => { void save(); }, 'primary notes-save');
    const formErrorNode = h('div', { class: 'notes-form-error' });
    const form = h('div', { class: 'notes-form' }, h('label', { class: 'notes-draft' }, h('span', { class: 'label' }, 'เพิ่มบันทึก'), textarea),
      formErrorNode, h('div', { class: 'notes-form-actions' }, counterNode, saveButton));
    const formSlot = h('div', { class: 'notes-form-slot' });
    const root = h('section', { class: 'notes-panel', 'aria-label': 'บันทึกภายใน' },
      h('h3', {}, 'บันทึกภายใน'), h('p', { class: 'muted notes-sub' }, 'เฉพาะผู้ดูแลเห็น · ลูกค้าไม่เห็นบันทึกนี้'), listNode, formSlot);

    const full = () => status === 'ready' && notes.length >= limit;
    function paintForm() {
      if (full()) { formSlot.replaceChildren(h('p', { class: 'notice notes-full' }, `ครบ ${fmtCount.format(limit)} บันทึกแล้ว ลบบันทึกเก่าก่อนเพิ่มใหม่`)); return; }
      if (formSlot.children[0] !== form) formSlot.replaceChildren(form);
      if (textarea.value !== draft) textarea.value = draft;
      counterNode.textContent = `${fmtCount.format(draft.length)}/${fmtCount.format(MAX_LENGTH)}`;
      saveButton.disabled = saving || !draft.trim(); saveButton.textContent = saving ? 'กำลังบันทึก…' : 'บันทึก';
      formErrorNode.replaceChildren(...(formError ? [h('p', { class: 'error', role: 'alert' }, formError)] : []));
    }
    function author(raw) {
      const who = obj(raw);
      return who.you === true ? 'คุณ' : AUTHOR_ROLES[who.role] ?? 'ผู้ดูแลที่ไม่อยู่ในระบบแล้ว';
    }
    function noteView(item) {
      const id = item.id; const confirming = confirmId === id; const deleting = deletingId === id;
      const actions = item.canDelete !== true ? null : confirming
        ? h('div', { class: 'notes-confirm', role: 'group', 'aria-label': 'ยืนยันการลบบันทึก' }, h('p', {}, 'ลบบันทึกนี้ถาวร?'),
          h('div', { class: 'notes-actions' }, button(deleting ? 'กำลังลบ…' : 'ยืนยันลบ', () => { void remove(id); }, 'danger', { disabled: deleting, 'data-focus': `notes-confirm-${id}` }),
            button('ยกเลิก', () => { confirmId = null; paintList(); focus(root.querySelector(`[data-focus=notes-delete-${id}]`)); }, '', { disabled: deleting, 'data-focus': `notes-cancel-${id}` })))
        : h('div', { class: 'notes-actions' }, button('ลบ', () => { confirmId = id; delete noteErrors[id]; paintList(); focus(root.querySelector(`[data-focus=notes-cancel-${id}]`)); },
          'notes-delete', { disabled: !!deletingId, 'data-focus': `notes-delete-${id}`, 'aria-label': 'ลบบันทึกนี้' }));
      return h('li', { class: 'note' }, h('p', { class: 'pre-line note-body' }, str(item.body) || '—'),
        h('p', { class: 'muted note-meta' }, `${author(item.author)} · ${validTime(item.createdAt) ? ctx.when(item.createdAt) : '—'}`),
        actions, noteErrors[id] ? h('p', { class: 'error', role: 'alert' }, noteErrors[id]) : null);
    }
    function paintList() {
      if (status === 'loading') listNode.replaceChildren(h('p', { class: 'muted notes-state', role: 'status' }, 'กำลังโหลดบันทึก…'));
      else if (status === 'error') listNode.replaceChildren(h('div', { class: 'notes-state' }, h('p', { class: 'error', role: 'alert' }, loadError),
        button('ลองใหม่', () => { load(); }, '', { 'data-focus': 'notes-retry' })));
      else if (status === 'ready' && !notes.length) listNode.replaceChildren(h('p', { class: 'muted notes-state', role: 'status' }, 'ยังไม่มีบันทึกสำหรับสมาชิกนี้'));
      else if (status === 'ready') listNode.replaceChildren(h('ul', { class: 'notes-list' }, notes.map(noteView)));
      else listNode.replaceChildren();
      paintForm();
    }
    // quiet keeps the shown notes while the list is read again (after a save or delete).
    function load(quiet = false) {
      if (!memberId) return;
      const ticket = ++loadSeq; const epochAt = memberEpoch; const userId = memberId;
      controller?.abort(); controller = new AbortController(); const signal = controller.signal;
      if (!quiet || status !== 'ready') { status = 'loading'; paintList(); }
      Promise.resolve().then(() => ctx.api('notes/list', { userId }, { signal })).then(result => {
        if (ticket !== loadSeq || epochAt !== memberEpoch || signal.aborted) return;
        const data = obj(result); notes = cleanNotes(data.notes); limit = num(data.limit) ?? 100;
        status = 'ready'; loadError = ''; if (!notes.some(item => item.id === confirmId)) confirmId = null; paintList();
      }, failure => {
        if (ticket !== loadSeq || epochAt !== memberEpoch || signal.aborted) return;
        if (quiet && status === 'ready') return;
        status = 'error'; loadError = errorText(failure); paintList();
      });
    }
    async function save() {
      const body = draft.trim(); if (!memberId || saving || !body || full()) return;
      draftId ??= crypto.randomUUID();
      const epochAt = memberEpoch; const id = draftId; const userId = memberId;
      saving = true; formError = ''; paintForm();
      try {
        const result = await ctx.api('notes/add', { id, userId, body });
        if (epochAt !== memberEpoch) return;
        const saved = obj(obj(result).note);
        draft = ''; draftId = null; textarea.value = '';
        if (str(saved.id) && !notes.some(item => item.id === saved.id)) notes = [saved, ...notes];
        if (status !== 'ready') load(true);
      } catch (failure) {
        if (epochAt !== memberEpoch) return;
        formError = errorText(failure);
        // The same id now names another stored note: the next press sends a new note.
        if (failure?.code === 'ADMIN_REQUEST_CONFLICT') { draftId = null; load(true); }
      } finally {
        if (epochAt === memberEpoch) { saving = false; paintList(); if (!full() && !formError) focus(textarea); }
      }
    }
    async function remove(id) {
      if (!memberId || deletingId) return;
      const epochAt = memberEpoch; const userId = memberId;
      deletingId = id; delete noteErrors[id]; paintList();
      let done = false;
      try { await ctx.api('notes/delete', { id, userId }); done = true; } catch (failure) {
        if (epochAt !== memberEpoch) return;
        // Already deleted (by another administrator or an earlier try): same outcome.
        if (failure?.code === 'ADMIN_NOTE_NOT_FOUND') done = true; else noteErrors[id] = errorText(failure);
      } finally {
        if (epochAt === memberEpoch) {
          deletingId = null; confirmId = null;
          if (done) { notes = notes.filter(item => item.id !== id); load(true); }
          paintList(); if (done) focus(full() ? root : textarea);
        }
      }
    }
    function reset(next) {
      memberEpoch++; loadSeq++; controller?.abort(); controller = null;
      status = 'idle'; loadError = ''; notes = []; limit = 100; saving = false; formError = ''; confirmId = null; deletingId = null; noteErrors = {};
      if (next !== memberId) { draft = ''; draftId = null; textarea.value = ''; }
      memberId = next;
    }

    return {
      open(member) { const id = str(obj(member).id); reset(id || null); load(); paintList(); },
      render(member) {
        const id = str(obj(member).id);
        if (id && id !== memberId) { reset(id); load(); }
        // The console moves focus to the drawer's first control after a render; put it back while typing.
        const active = globalThis.document?.activeElement;
        if (active === textarea) { const start = textarea.selectionStart; const end = textarea.selectionEnd;
          void Promise.resolve().then(() => { focus(textarea); try { textarea.setSelectionRange?.(start, end); } catch { /* best effort */ } }); }
        paintList();
        return root;
      },
      // Keeps the member id, so reopening the same member still has the unsent draft.
      close() { const keep = memberId; reset(keep); memberId = keep; paintList(); }
    };
  }

  (globalThis.PostDeeAdminMemberPanels ??= []).push({ id: 'notes', messages, create });
})();
