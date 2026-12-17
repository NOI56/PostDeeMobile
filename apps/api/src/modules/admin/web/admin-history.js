// Admin page "ประวัติรวม" (owners and viewers): every administrator action in one list,
// newest first: trial changes, account deletions, store page takedowns, status notices,
// settings, internal notes and member exports. Read only. Details are plain Thai sentences
// built from the stored detail; note text and money amounts are never shown. Registered
// through the PostDeeAdminPages registry (see admin.js); it must stay a classic script.
(() => {
  const messages = {
    ADMIN_HISTORY_UNAVAILABLE: 'ยังโหลดประวัติไม่ได้ กรุณาลองใหม่'
  };
  const CATEGORIES = [['', 'ทั้งหมด'], ['TRIAL', 'สิทธิ์ทดลอง'], ['ACCOUNT_DELETION', 'ลบบัญชี'], ['STORE_PAGE', 'ปิดหน้าร้าน'], ['NOTICE', 'ประกาศสถานะ'],
    ['SETTINGS', 'การตั้งค่า'], ['NOTE', 'บันทึกภายใน'], ['EXPORT', 'ส่งออกรายชื่อ']];
  const KIND_LABELS = {
    TRIAL_GRANT: 'ให้สิทธิ์ทดลอง', TRIAL_EXTEND: 'ต่อเวลาทดลอง', TRIAL_REVOKE: 'ยกเลิกสิทธิ์ทดลอง', ACCOUNT_DELETION: 'ลบบัญชีตามคำขอ',
    STORE_PAGE_UNPUBLISH: 'ปิดหน้าร้าน', INCIDENT_CREATE: 'สร้างประกาศสถานะ', INCIDENT_UPDATE: 'แก้ไขประกาศสถานะ', INCIDENT_RESOLVE: 'ปิดประกาศสถานะ',
    COST_SETTINGS_SAVE: 'บันทึกการตั้งค่าต้นทุน', MEMBER_NOTE_ADD: 'เพิ่มบันทึกภายใน', MEMBER_NOTE_DELETE: 'ลบบันทึกภายใน', MEMBER_EXPORT: 'ส่งออกรายชื่อสมาชิก',
    CAPACITY_SETTINGS_SAVE: 'บันทึกการตั้งค่าความจุและการขาย'
  };
  const ACTOR_ROLES = { OWNER: 'เจ้าของระบบ', VIEWER: 'ผู้ดูแล' };
  const PLAN_LABELS = { BASIC: 'ฟรี', STARTER: 'Starter', PRO: 'Pro', BUSINESS: 'Business' };
  const PLATFORM_LABELS = { TIKTOK: 'TikTok', YOUTUBE_SHORTS: 'YouTube Shorts', INSTAGRAM_REELS: 'Instagram Reels', FACEBOOK_REELS: 'Facebook Reels', THREADS: 'Threads',
    INSTAGRAM_PERSONAL: 'IG ส่วนตัว (แจ้งเตือน)', FACEBOOK_PROFILE: 'FB โปรไฟล์ส่วนตัว (แจ้งเตือน)', FACEBOOK_GROUP: 'FB กลุ่ม (แจ้งเตือน)' };
  // The member export filters worded and ordered like the summary line of the advanced member
  // search page (web/admin-directory.js), so an export reads the same in both places.
  const EXPORT_FILTERS = [
    ['query', value => `คำค้น “${value}”`],
    ['plan', value => `แพ็กเกจ ${PLAN_LABELS[value] ?? value}`],
    ['trial', value => `สิทธิ์ทดลอง: ${({ ACTIVE: 'ใช้งานอยู่', NOT_STARTED: 'ยังไม่เริ่ม', ENDED: 'สิ้นสุดแล้ว', NONE: 'ไม่เคยได้รับ' })[value] ?? value}`],
    ['activity', value => ({ ACTIVE_7D: 'ใช้งานใน 7 วัน', ACTIVE_30D: 'ใช้งานใน 30 วัน', INACTIVE_30D: 'ไม่ได้ใช้งานเกิน 30 วัน', INACTIVE_90D: 'ไม่ได้ใช้งานเกิน 90 วัน' })[value] ?? `การใช้งาน ${value}`],
    ['channel', value => value === 'ANY' ? 'เชื่อมแล้วอย่างน้อย 1 ช่องทาง' : value === 'NONE' ? 'ยังไม่เชื่อมเลย' : `เชื่อม ${PLATFORM_LABELS[value] ?? value}`],
    ['posts', value => value === 'SOME' ? 'เคยสร้างโพสต์' : value === 'NONE' ? 'ยังไม่เคยสร้างโพสต์' : `โพสต์ ${value}`],
    ['billing', value => value === 'PROBLEM' ? 'มีปัญหาการชำระเงิน' : `การชำระเงิน ${value}`],
    ['notes', value => value === 'SOME' ? 'มีบันทึกภายใน' : `บันทึกภายใน ${value}`]
  ];
  const signUpWords = (from, through) => from && through ? `สมัครตั้งแต่ ${from} ถึง ${through} (UTC)` : from ? `สมัครตั้งแต่ ${from} (UTC)` : through ? `สมัครถึง ${through} (UTC)` : null;
  const EMPTY_FILTERS = { category: '', actor: '', from: '', through: '', query: '' };

  const fmtCount = new Intl.NumberFormat('th-TH');
  const num = value => typeof value === 'number' && Number.isFinite(value) ? value : null;
  const obj = value => value && typeof value === 'object' && !Array.isArray(value) ? value : {};
  const list = value => Array.isArray(value) ? value : [];
  const str = value => typeof value === 'string' ? value : '';
  const count = value => fmtCount.format(num(value) ?? 0);
  const validTime = value => typeof value === 'string' && Number.isFinite(Date.parse(value));
  const cleanRows = value => list(value).filter(item => item && typeof item === 'object' && !Array.isArray(item));
  // Moves focus after a rerender; a test DOM without focus support must not break the page.
  const focusOn = key => { try { globalThis.document?.querySelector?.(`[data-focus=${key}]`)?.focus?.(); } catch { /* focus is best effort */ } };

  function exportFilters(filters) {
    const known = new Set([...EXPORT_FILTERS.map(([key]) => key), 'signedUpFrom', 'signedUpThrough']);
    const parts = EXPORT_FILTERS.filter(([key]) => str(filters[key])).map(([key, word]) => word(filters[key]));
    const signUp = signUpWords(str(filters.signedUpFrom), str(filters.signedUpThrough)); if (signUp) parts.push(signUp);
    for (const [key, value] of Object.entries(filters)) if (!known.has(key) && str(value)) parts.push(`${key} ${value}`);
    return parts.length ? `ตัวกรอง: ${parts.join(' · ')}` : 'ไม่มีตัวกรอง';
  }
  // A capacity save in plain words: each plan or extra-set sales change, then how many alert levels changed,
  // then the team phone push choice (saved on its own, logged without a version).
  const SALES_PRODUCTS = { STARTER: 'Starter', PRO: 'Pro', BUSINESS: 'Business', EXTRA_ACCOUNT_SETS: 'ชุดบัญชีเสริม' };
  const SALES_MODES = { OPEN: 'เปิดขาย', CLOSED: 'ปิดการขาย', CAPPED: 'จำกัดจำนวน' };
  const PUSH_MODES = { ALL: 'แจ้งทุกระดับ', PROBLEM_ONLY: 'แจ้งเฉพาะระดับ มีปัญหา', OFF: 'ไม่แจ้งเข้ามือถือ' };
  const pushMode = value => PUSH_MODES[value] ?? (str(value) || '—');
  function capacityChanges(detail) {
    const changes = cleanRows(detail.changes).filter(change => str(change.field));
    const parts = [];
    for (const [product, label] of Object.entries(SALES_PRODUCTS)) {
      const mode = changes.find(change => change.field === `sales.${product}.mode`); const cap = changes.find(change => change.field === `sales.${product}.cap`);
      const capText = cap && num(cap.to) != null ? `สูงสุด ${count(cap.to)} คน` : null;
      if (mode) parts.push(`${label}: ${SALES_MODES[mode.to] ?? str(mode.to)}${mode.to === 'CAPPED' && capText ? ` ${capText}` : ''}`);
      else if (capText) parts.push(`${label}: ${capText}`);
    }
    const alerts = changes.filter(change => change.field.startsWith('alerts.')).length;
    if (alerts) parts.push(`เปลี่ยนระดับแจ้งเตือน ${count(alerts)} ค่า`);
    const push = changes.find(change => change.field === 'alertPush.mode');
    if (push) parts.push(`การแจ้งเตือนเข้ามือถือ: ${pushMode(push.from)} → ${pushMode(push.to)}`);
    if (detail.changesOmitted === true) parts.push('เปลี่ยนหลายค่า');
    else if (Array.isArray(detail.changes) && !changes.length) parts.push('ไม่มีค่าที่เปลี่ยน');
    return parts;
  }
  function kindLabel(row) {
    const kind = str(row.kind);
    if (kind === 'SUPPORT_BOT_SWITCH') { const enabled = obj(row.detail).enabled;
      return enabled === true ? 'เปิดน้องดี ผู้ช่วย AI' : enabled === false ? 'ปิดน้องดี ผู้ช่วย AI' : 'เปลี่ยนการตั้งค่า น้องดี ผู้ช่วย AI'; }
    return KIND_LABELS[kind] ?? (kind || '—');
  }

  function create(ctx) {
    const { h, button, fieldSelect } = ctx;
    let filters = { ...EMPTY_FILTERS }; let queryInput = '';
    let data = null; let loadedMore = false; let moreBusy = false; let moreError = ''; let seq = 0; let moreController = null;

    const time = value => validTime(value) ? ctx.when(value) : '—';
    const requestBody = () => Object.fromEntries(Object.entries(filters).filter(([, value]) => value));
    const filtered = request => Object.keys(obj(request)).length > 0;
    function reloadKeepingFocus(key) {
      const loading = ctx.reload(); if (key) focusOn(key);
      void Promise.resolve(loading).then(() => {
        const active = globalThis.document?.activeElement;
        if (key && (!active || active === globalThis.document?.body || active.getAttribute?.('data-focus') === key)) focusOn(key);
      });
    }
    const apply = (key, value) => { filters = { ...filters, [key]: value }; reloadKeepingFocus(`history-${key}`); };
    const clear = () => { filters = { ...EMPTY_FILTERS }; queryInput = ''; reloadKeepingFocus(null); };

    function detailText(row) {
      const kind = str(row.kind); const detail = obj(row.detail); const parts = [];
      const reason = () => { if (str(detail.reason)) parts.push(`เหตุผล: ${detail.reason}`); };
      switch (kind) {
        case 'TRIAL_GRANT': case 'TRIAL_EXTEND': case 'TRIAL_REVOKE': {
          if (str(detail.plan)) parts.push(ctx.translate(detail.plan));
          if (kind !== 'TRIAL_REVOKE' && num(detail.days) != null) parts.push(`${count(detail.days)} วัน`);
          reason();
          // A revoked trial's stored end date is no longer when it ends, so it is left out.
          const after = obj(detail.after); if (kind !== 'TRIAL_REVOKE' && validTime(after.expiresAt)) parts.push(`สิ้นสุด ${ctx.when(after.expiresAt)}`);
          break;
        }
        case 'ACCOUNT_DELETION':
          parts.push(detail.status === 'COMPLETED' ? 'ลบเรียบร้อย' : 'ยังไม่เสร็จ'); reason();
          if (validTime(detail.completedAt)) parts.push(`เสร็จเมื่อ ${ctx.when(detail.completedAt)}`);
          break;
        case 'STORE_PAGE_UNPUBLISH': if (str(detail.slug)) parts.push(`หน้าร้าน ${detail.slug}`); reason(); break;
        case 'INCIDENT_CREATE': case 'INCIDENT_UPDATE': case 'INCIDENT_RESOLVE': if (str(detail.title)) parts.push(detail.title); break;
        case 'COST_SETTINGS_SAVE': if (num(detail.version) != null) parts.push(`ครั้งที่ ${count(detail.version)}`); break;
        case 'CAPACITY_SETTINGS_SAVE': if (num(detail.version) != null) parts.push(`ครั้งที่ ${count(detail.version)}`); parts.push(...capacityChanges(detail)); break;
        case 'MEMBER_NOTE_DELETE':
          if (str(detail.noteAuthorId)) parts.push(detail.noteAuthorId === str(obj(row.actor).id) ? 'ลบบันทึกของตัวเอง' : 'ลบบันทึกของผู้ดูแลคนอื่น');
          break;
        case 'MEMBER_EXPORT': if (num(detail.rows) != null) parts.push(`${count(detail.rows)} บัญชี`); parts.push(exportFilters(obj(detail.filters))); break;
        default: break;
      }
      if ((Object.hasOwn(KIND_LABELS, kind) || kind === 'SUPPORT_BOT_SWITCH') && detail.backfilled === true) parts.push('บันทึกย้อนหลังจากข้อมูลเดิม');
      return parts.length ? parts.join(' · ') : '—';
    }
    function actorCell(row) {
      const actor = obj(row.actor);
      if (actor.you === true) return 'คุณ';
      return h('span', {}, h('span', {}, ACTOR_ROLES[actor.role] ?? 'ไม่อยู่ในระบบแล้ว'), str(actor.id) ? h('div', { class: 'muted history-actor-id' }, actor.id) : null);
    }
    function memberCell(row) {
      const member = obj(row.member); const id = str(member.id);
      if (id) {
        const email = str(member.email); const name = str(member.displayName) || email || id;
        return button(h('span', {}, h('span', { class: 'member-name' }, name), email && email !== name ? h('div', { class: 'member-email' }, email) : null),
          () => ctx.openMember({ id, email }), 'text history-member');
      }
      if (row.kind === 'ACCOUNT_DELETION') return h('span', {}, h('span', {}, 'บัญชีที่ถูกลบ'), str(row.memberId) ? h('div', { class: 'muted history-actor-id' }, row.memberId) : null);
      return '—';
    }
    function table(rows) {
      return h('div', { class: 'table-wrap', tabindex: 0, 'aria-label': 'ตารางประวัติรวม เลื่อนแนวนอนได้' },
        h('table', { class: 'rp-table history-table' },
          h('thead', {}, h('tr', {}, ['เมื่อ', 'ผู้ทำ', 'การจัดการ', 'สมาชิก', 'รายละเอียด'].map(caption => h('th', { scope: 'col' }, caption)))),
          h('tbody', {}, rows.map(row => h('tr', {}, h('td', { class: 'rp-nowrap' }, time(row.createdAt)), h('td', {}, actorCell(row)), h('td', {}, kindLabel(row)),
            h('td', {}, memberCell(row)), h('td', { class: 'history-detail' }, detailText(row)))))));
    }
    function emptyState() {
      if (filtered(data.request)) return h('div', { class: 'empty', role: 'status' }, h('h2', {}, 'ไม่พบประวัติที่ตรงกับตัวกรอง'),
        h('p', {}, 'ลองเปลี่ยนคำค้น ประเภท หรือช่วงวันที่ หรือดูประวัติทั้งหมด'), button('ล้างตัวกรอง', clear));
      return h('div', { class: 'empty', role: 'status' }, h('h2', {}, 'ยังไม่มีประวัติการจัดการ'),
        h('p', {}, 'ประวัติจะแสดงเมื่อผู้ดูแลให้สิทธิ์ทดลอง ลบบัญชี ปิดหน้าร้าน ประกาศสถานะ เปลี่ยนการตั้งค่า เพิ่มบันทึกภายใน หรือส่งออกรายชื่อ'));
    }
    function controls() {
      const category = fieldSelect('ประเภท', CATEGORIES, filters.category, value => apply('category', value));
      category.querySelector('select')?.setAttribute('data-focus', 'history-category');
      const actor = fieldSelect('ผู้ทำ', [['', 'ทุกคน'], ['ME', 'เฉพาะฉัน']], filters.actor, value => apply('actor', value === 'ME' ? 'ME' : ''));
      actor.querySelector('select')?.setAttribute('data-focus', 'history-actor');
      const day = (caption, key) => h('label', {}, caption, h('input', { type: 'date', value: filters[key], 'data-focus': `history-${key}`,
        'aria-label': `ประวัติ${caption}`, onchange: event => apply(key, str(event.target.value)) }));
      const input = h('input', { type: 'search', value: queryInput, maxlength: 120, placeholder: 'ชื่อ อีเมล หรือรหัสบัญชีของสมาชิก', 'aria-label': 'ชื่อ อีเมล หรือรหัสบัญชีของสมาชิก',
        'data-focus': 'history-query', oninput: event => { queryInput = str(event.target.value); } });
      return [h('div', { class: 'filters history-filters' }, category, actor, day('ตั้งแต่ (UTC)', 'from'), day('ถึง (UTC)', 'through')),
        h('form', { class: 'search history-search', role: 'search', onsubmit: event => { event.preventDefault(); apply('query', queryInput.trim()); } },
          h('label', {}, input), h('button', { type: 'submit', class: 'primary', disabled: ctx.busy() }, 'ค้นหา'), button('ล้างตัวกรอง', clear))];
    }
    async function loadMore() {
      if (!data?.nextCursor || moreBusy || ctx.busy()) return;
      const ticket = ++seq; const controller = new AbortController(); moreController = controller;
      moreBusy = true; moreError = ''; ctx.rerender();
      try {
        const result = await ctx.api('history/list', { ...data.request, cursor: data.nextCursor }, { signal: controller.signal });
        if (ticket !== seq || controller.signal.aborted) return;
        const page = obj(result);
        data = { ...data, rows: [...data.rows, ...cleanRows(page.rows)], nextCursor: str(page.nextCursor) || null }; loadedMore = true;
      } catch (failure) {
        if (ticket !== seq || controller.signal.aborted) return;
        moreError = str(failure?.message) || messages.ADMIN_HISTORY_UNAVAILABLE;
      } finally {
        if (ticket === seq) { moreBusy = false; moreController = null; ctx.rerender(); focusOn('history-more'); }
      }
    }

    return {
      async load({ signal }) {
        // A newer read (a filter change or a refresh) always wins over a slower one, including a next page.
        const ticket = ++seq; moreController?.abort(); moreController = null; moreBusy = false; moreError = '';
        const request = requestBody();
        const result = await ctx.api('history/list', request, { signal });
        if (ticket !== seq || signal?.aborted) return;
        const page = obj(result);
        data = { rows: cleanRows(page.rows), nextCursor: str(page.nextCursor) || null, asOf: validTime(page.asOf) ? page.asOf : null, request };
        loadedMore = false;
      },
      render() {
        const busy = ctx.busy();
        return h('div', { class: 'rp rp-history' },
          h('p', { class: 'notice' }, 'รวมทุกการจัดการของผู้ดูแลไว้ที่เดียว: สิทธิ์ทดลอง การลบบัญชี การปิดหน้าร้าน ประกาศสถานะ การตั้งค่า บันทึกภายใน และการส่งออกรายชื่อ'),
          controls(),
          !data ? (busy ? h('div', { class: 'empty', role: 'status' }, 'กำลังโหลดข้อมูล…') : null)
            : data.rows.length ? [h('p', { class: 'count' }, busy ? 'กำลังโหลด…' : `แสดง ${count(data.rows.length)} รายการ`), table(data.rows)] : emptyState(),
          moreError ? h('p', { class: 'error', role: 'alert' }, moreError) : null,
          data?.nextCursor && data.rows.length ? button(moreBusy ? 'กำลังโหลด…' : 'โหลดรายการถัดไป', () => { void loadMore(); }, 'next', { disabled: moreBusy || busy, 'data-focus': 'history-more' }) : null,
          h('p', { class: 'notice history-footer' }, 'รายการเกี่ยวกับสมาชิกถูกลบพร้อมบัญชีของสมาชิกคนนั้น · ประวัติการลบบัญชีเก็บไม่เกิน 3 ปี · การปิดหน้าร้านก่อนวันที่ 3 ธ.ค. 2026 อยู่ใน log ของระบบเท่านั้น'));
      },
      asOf: () => data?.asOf ?? null,
      // The automatic refresh reads the first page again, so it waits while later pages are shown.
      paused: () => loadedMore || moreBusy
    };
  }

  (globalThis.PostDeeAdminPages ??= []).push({
    id: 'history', name: 'ประวัติรวม', after: 'audit', ownerOnly: false, messages,
    // A list with a clock.
    iconPath: 'M4 6h10M4 12h6M4 18h6M17 11v4l2.5 1.5M23 15a6 6 0 1 1-12 0 6 6 0 0 1 12 0',
    create
  });
})();
