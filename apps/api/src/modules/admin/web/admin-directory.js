// Admin page "ค้นหาสมาชิกขั้นสูง" (owners and viewers): filter every member by plan, trial,
// last activity, connected channels, posts, payment problems, internal notes and sign-up
// day, page through the result 50 at a time, and (owners only) download the whole
// filtered set as CSV after an inline confirmation. Registered through the
// PostDeeAdminPages registry (see admin.js); it must stay a classic script, so no import/export.
(() => {
  const messages = {
    ADMIN_DIRECTORY_UNAVAILABLE: 'ยังโหลดรายชื่อสมาชิกไม่ได้ กรุณาลองใหม่',
    ADMIN_EXPORT_TOO_LARGE: 'ผลลัพธ์เกิน 50,000 บัญชี กรองให้แคบลงก่อนส่งออก'
  };
  // The core texts for these codes talk about trials, so the export uses its own.
  const exportMessages = {
    ADMIN_REAUTH_REQUIRED: 'เข้าสู่ระบบมาเกิน 15 นาทีแล้ว กรุณาออกจากระบบแล้วเข้าใหม่ก่อนส่งออก',
    ADMIN_OWNER_REQUIRED: 'เฉพาะเจ้าของระบบส่งออกรายชื่อได้'
  };
  const coreMessageKept = new Set(['ADMIN_ACCESS_DENIED', 'ADMIN_FILTER_INVALID']);
  const DAY = 86400000;
  const CAP = 10000;
  const PLAN_LABELS = { BASIC: 'ฟรี', STARTER: 'Starter', PRO: 'Pro', BUSINESS: 'Business' };
  const PLATFORMS = ['TIKTOK', 'YOUTUBE_SHORTS', 'INSTAGRAM_REELS', 'FACEBOOK_REELS', 'THREADS', 'INSTAGRAM_PERSONAL', 'FACEBOOK_PROFILE', 'FACEBOOK_GROUP'];
  const PLATFORM_LABELS = { TIKTOK: 'TikTok', YOUTUBE_SHORTS: 'YouTube Shorts', INSTAGRAM_REELS: 'Instagram Reels', FACEBOOK_REELS: 'Facebook Reels', THREADS: 'Threads',
    INSTAGRAM_PERSONAL: 'IG ส่วนตัว (แจ้งเตือน)', FACEBOOK_PROFILE: 'FB โปรไฟล์ส่วนตัว (แจ้งเตือน)', FACEBOOK_GROUP: 'FB กลุ่ม (แจ้งเตือน)' };
  // Select filters in display order: [key, caption, [[value, label]...], words for the summary line].
  const SELECTS = [
    ['plan', 'แพ็กเกจที่ซื้อ', Object.entries(PLAN_LABELS), label => `แพ็กเกจ ${label}`],
    ['trial', 'สิทธิ์ทดลอง', [['ACTIVE', 'ใช้งานอยู่'], ['NOT_STARTED', 'ยังไม่เริ่ม'], ['ENDED', 'สิ้นสุดแล้ว'], ['NONE', 'ไม่เคยได้รับ']], label => `สิทธิ์ทดลอง: ${label}`],
    ['activity', 'การใช้งานล่าสุด', [['ACTIVE_7D', 'ใช้งานใน 7 วัน'], ['ACTIVE_30D', 'ใช้งานใน 30 วัน'], ['INACTIVE_30D', 'ไม่ได้ใช้งานเกิน 30 วัน'], ['INACTIVE_90D', 'ไม่ได้ใช้งานเกิน 90 วัน']], label => label],
    ['channel', 'ช่องทางที่เชื่อม', [['ANY', 'เชื่อมแล้วอย่างน้อย 1 ช่องทาง'], ['NONE', 'ยังไม่เชื่อมเลย'], ...PLATFORMS.map(id => [id, PLATFORM_LABELS[id]])],
      (label, value) => PLATFORMS.includes(value) ? `เชื่อม ${label}` : label],
    ['posts', 'โพสต์', [['SOME', 'เคยสร้างโพสต์'], ['NONE', 'ยังไม่เคยสร้างโพสต์']], label => label],
    ['billing', 'การชำระเงิน', [['PROBLEM', 'มีปัญหาการชำระเงิน']], label => label],
    ['notes', 'บันทึกภายใน', [['SOME', 'มีบันทึก']], () => 'มีบันทึกภายใน']
  ];
  const DATE_KEY = /^\d{4}-\d{2}-\d{2}$/;
  const FILTER_KEYS = ['query', ...SELECTS.map(([key]) => key), 'signedUpFrom', 'signedUpThrough'];

  const fmtCount = new Intl.NumberFormat('th-TH');
  const num = value => typeof value === 'number' && Number.isFinite(value) ? value : null;
  const obj = value => value && typeof value === 'object' && !Array.isArray(value) ? value : {};
  const isObj = value => !!value && typeof value === 'object' && !Array.isArray(value);
  const list = value => Array.isArray(value) ? value : [];
  const str = value => typeof value === 'string' ? value : '';
  const countOf = value => { const n = num(value); return n != null && n >= 0 ? n : null; };
  const count = value => { const n = countOf(value); return n == null ? '—' : fmtCount.format(n); };
  const validTime = value => typeof value === 'string' && Number.isFinite(Date.parse(value));
  const pageError = (failure, own = {}) => { const code = typeof failure?.code === 'string' ? failure.code : '';
    if (!code || coreMessageKept.has(code)) return failure;
    const mapped = new Error(own[code] ?? messages[code] ?? messages.ADMIN_DIRECTORY_UNAVAILABLE); mapped.status = failure.status; mapped.code = code; return mapped; };
  // Focus is best effort: a test DOM without focus support must not break the page.
  const activeFocusKey = () => { try { const key = globalThis.document?.activeElement?.getAttribute?.('data-focus'); return typeof key === 'string' && key.startsWith('dir-') ? key : null; } catch { return null; } };
  const focusOn = (key, selection) => { try { const element = globalThis.document?.querySelector?.(`[data-focus=${key}]`); if (!element) return;
    element.focus?.(); if (selection) element.setSelectionRange?.(...selection); } catch { /* focus is best effort */ } };
  const emptyFilters = () => Object.fromEntries(FILTER_KEYS.map(key => [key, '']));
  const sameFilters = (a, b) => FILTER_KEYS.every(key => (a[key] ?? '') === (b[key] ?? ''));
  const exportFileName = () => `postdee-members-${new Date().toISOString().slice(0, 10).replace(/-/g, '')}.csv`;

  function create(ctx) {
    const { h, button, fieldSelect } = ctx;
    let applied = emptyFilters(); let queryDraft = '';
    // The list on screen: the filters it was loaded with, its rows, the total and whether "load more" was used.
    let shown = null; let lastAsOf = null; let failed = false;
    let wantMore = false; let loadingMore = false; let seq = 0;
    let confirming = false; let exporting = false; let exportError = '';
    let focusTarget = null;

    const locked = () => confirming || exporting;
    const owner = () => ctx.role() === 'OWNER';
    // Only the set filters are sent; the search text is trimmed and "not set" when empty.
    const appliedFilters = () => { const out = {};
      for (const key of FILTER_KEYS) { const value = key === 'query' ? applied.query.trim().slice(0, 120) : applied[key]; if (value) out[key] = value; }
      return out; };
    const anySet = () => !!queryDraft.trim() || FILTER_KEYS.some(key => !!applied[key]);
    const syncClear = () => { try { const clear = globalThis.document?.querySelector?.('[data-focus=dir-clear]'); if (clear) clear.disabled = !anySet() || locked(); } catch { /* best effort */ } };
    function describe(filters) {
      const words = [];
      if (filters.query) words.push(`คำค้น “${filters.query}”`);
      for (const [key, , options, word] of SELECTS) { const option = options.find(([value]) => value === filters[key]); if (option) words.push(word(option[1], option[0])); }
      const from = filters.signedUpFrom; const through = filters.signedUpThrough;
      if (from && through) words.push(`สมัครตั้งแต่ ${from} ถึง ${through} (UTC)`);
      else if (from) words.push(`สมัครตั้งแต่ ${from} (UTC)`);
      else if (through) words.push(`สมัครถึง ${through} (UTC)`);
      return words;
    }

    function restart(focusKey) { wantMore = false; exportError = ''; if (focusKey) focusTarget = focusKey; void ctx.reload(); }
    function setFilter(key, value, focusKey) { if (locked()) return; applied = { ...applied, [key]: value }; restart(focusKey); }
    function submitQuery(event) { event?.preventDefault?.(); if (locked()) return; applied = { ...applied, query: queryDraft }; restart('dir-query'); }
    function clearAll() { if (locked()) return; applied = emptyFilters(); queryDraft = ''; restart('dir-query'); }
    function loadMore() { if (ctx.busy() || locked() || !shown?.nextCursor) return; wantMore = true; exportError = ''; void ctx.reload(); }

    function openConfirm() { if (!owner() || locked() || ctx.busy() || !shown?.rows.length) return; confirming = true; exportError = ''; focusTarget = 'dir-cancel'; ctx.rerender(); }
    function cancelConfirm() { if (!confirming || exporting) return; confirming = false; focusTarget = 'dir-export'; ctx.rerender(); }
    function download(text, name) {
      const url = URL.createObjectURL(new Blob([text], { type: 'text/csv;charset=utf-8' }));
      const link = h('a', { href: url, download: name }); link.click();
      setTimeout(() => URL.revokeObjectURL(url), 1000);
    }
    async function runExport() {
      if (!confirming || exporting || !shown) return;
      const filters = { ...shown.filters };
      exporting = true; exportError = ''; ctx.rerender();
      try {
        const text = await ctx.api('directory/export', filters, { csv: true });
        if (typeof text !== 'string') throw new Error(messages.ADMIN_DIRECTORY_UNAVAILABLE);
        const name = exportFileName(); download(text, name);
        exporting = false; confirming = false; focusTarget = 'dir-export';
        ctx.notify(`ส่งออกไฟล์ ${name} แล้ว · การส่งออกครั้งนี้บันทึกไว้ในหน้า “ประวัติรวม”`);
      } catch (failure) {
        exporting = false; confirming = false; exportError = pageError(failure, exportMessages).message || messages.ADMIN_DIRECTORY_UNAVAILABLE; focusTarget = 'dir-export';
        ctx.rerender();
      }
    }

    function searchForm() {
      const input = h('input', { type: 'search', value: queryDraft, maxlength: 120, placeholder: 'ชื่อ อีเมล หรือรหัสบัญชี', 'aria-label': 'ชื่อ อีเมล หรือรหัสบัญชี',
        'data-focus': 'dir-query', disabled: locked(), oninput: event => { queryDraft = String(event.target.value ?? ''); syncClear(); } });
      return h('form', { class: 'search dir-search', role: 'search', 'aria-label': 'ค้นหาสมาชิก', onsubmit: submitQuery },
        h('label', {}, input), h('button', { type: 'submit', class: 'primary', disabled: locked() }, 'ค้นหา'));
    }
    function filterBar() {
      const selects = SELECTS.map(([key, caption, options]) => {
        const field = fieldSelect(caption, [['', 'ทั้งหมด'], ...options], applied[key], value => setFilter(key, options.some(([id]) => id === value) ? value : '', `dir-${key}`));
        const select = field.querySelector('select'); select.setAttribute('data-focus', `dir-${key}`); if (locked()) select.disabled = true;
        return field;
      });
      const date = (key, caption, limits) => h('label', {}, caption, h('input', { type: 'date', value: applied[key], ...limits, 'data-focus': `dir-${key}`, disabled: locked(),
        onchange: event => { const value = String(event.target.value ?? ''); setFilter(key, DATE_KEY.test(value) ? value : '', `dir-${key}`); } }));
      return h('div', { class: 'filters dir-filters', role: 'group', 'aria-label': 'ตัวกรองสมาชิก' }, selects,
        date('signedUpFrom', 'สมัครตั้งแต่ (UTC)', { max: applied.signedUpThrough || null }),
        date('signedUpThrough', 'สมัครถึง (UTC)', { min: applied.signedUpFrom || null }),
        button('ล้างตัวกรอง', clearAll, 'dir-clear', { disabled: !anySet() || locked(), 'data-focus': 'dir-clear' }));
    }
    function resultText() {
      if (ctx.busy() && !(wantMore || loadingMore)) return 'กำลังโหลด…';
      if (!shown) return '';
      const showing = `แสดง ${fmtCount.format(shown.rows.length)} รายการ`;
      const found = shown.capped ? `พบมากกว่า ${fmtCount.format(CAP)} สมาชิก` : shown.total != null ? `พบ ${fmtCount.format(shown.total)} สมาชิก` : '';
      return found ? `${found} · ${showing}` : showing;
    }
    function exportArea() {
      if (!owner()) return h('p', { class: 'notice dir-viewer-note' }, 'เฉพาะเจ้าของระบบส่งออกรายชื่อได้');
      if (confirming) return null;
      return button('ส่งออก CSV ทั้งหมดที่ตรงตัวกรอง', openConfirm, 'dir-export', { disabled: ctx.busy() || !shown?.rows.length || locked(), 'data-focus': 'dir-export' });
    }
    function confirmPanel() {
      const filters = describe(shown.filters);
      const size = shown.capped ? `ไฟล์จะมีสมาชิกมากกว่า ${fmtCount.format(CAP)} คน` : shown.total != null ? `ไฟล์จะมีสมาชิก ${fmtCount.format(shown.total)} คน` : 'ไฟล์จะมีสมาชิกทุกคนที่ตรงตัวกรอง';
      return h('section', { class: 'dir-confirm', role: 'alertdialog', 'aria-modal': 'false', 'aria-labelledby': 'dir-confirm-title', 'aria-describedby': 'dir-confirm-body',
        onkeydown: event => { if (event.key === 'Escape') { event.preventDefault?.(); cancelConfirm(); } } },
        h('h2', { id: 'dir-confirm-title' }, 'ยืนยันการส่งออกรายชื่อสมาชิก'),
        h('div', { id: 'dir-confirm-body' },
          h('p', {}, `${size} ตามตัวกรอง: ${filters.length ? filters.join(' · ') : 'ไม่มีตัวกรอง (สมาชิกทุกคน)'}`),
          shown.capped ? h('p', {}, `ส่งออกได้ครั้งละไม่เกิน ${fmtCount.format(50000)} บัญชี ถ้าเกินระบบจะไม่สร้างไฟล์ ให้กรองให้แคบลงก่อน`) : null,
          h('p', {}, 'ในไฟล์มี: รหัสบัญชี อีเมล ชื่อ วันที่สมัคร วันที่ใช้งานล่าสุด แพ็กเกจที่ซื้อและสิทธิ์ทดลอง จำนวนโพสต์ จำนวนช่องทางและชื่อแพลตฟอร์มที่เชื่อม สถานะปัญหาการชำระเงิน และจำนวนบันทึกภายใน'),
          h('p', {}, 'ไม่มีข้อความในบันทึกภายใน เบอร์โทรศัพท์ หรือข้อมูลการชำระเงิน'),
          h('p', {}, 'เมื่อดาวน์โหลดแล้ว ไฟล์จะอยู่นอกการป้องกันของ PostDee เจ้าของระบบต้องรับผิดชอบเก็บไฟล์ให้ปลอดภัย และลบเมื่อไม่ใช้แล้ว'),
          h('p', {}, 'การส่งออกครั้งนี้จะถูกบันทึกไว้ในหน้า “ประวัติรวม”')),
        exporting ? h('p', { class: 'notice', role: 'status' }, 'กำลังเตรียมไฟล์ อาจใช้เวลาสักครู่สำหรับรายชื่อจำนวนมาก') : null,
        h('div', { class: 'dir-actions' },
          button(exporting ? 'กำลังเตรียมไฟล์…' : 'ยืนยันส่งออก', runExport, 'primary', { disabled: exporting, 'data-focus': 'dir-confirm' }),
          button('ยกเลิก', cancelConfirm, '', { disabled: exporting, 'data-focus': 'dir-cancel' })));
    }

    const time = value => validTime(value) ? ctx.when(value) : '—';
    function memberCell(row, index) {
      const id = str(row.id); const name = str(row.displayName); const email = str(row.email);
      const content = h('span', {}, h('span', { class: 'member-name' }, name || email || id || '—'), name && email ? h('div', { class: 'member-email' }, email) : null);
      return id ? button(content, () => ctx.openMember({ id, email }), 'text dir-member', { 'data-focus': `dir-member-${index}` }) : content;
    }
    function trialText(row) {
      const status = row.trialStatus;
      if (status === 'NONE') return 'ไม่มี';
      if (status === 'NOT_STARTED') return 'ยังไม่เริ่ม';
      if (status === 'ENDED') return 'สิ้นสุดแล้ว';
      if (status !== 'ACTIVE') return '—';
      const trial = obj(row.trial); const plan = PLAN_LABELS[trial.plan]; const end = Date.parse(trial.expiresAt);
      if (!plan || !Number.isFinite(end)) return 'ใช้งานอยู่';
      return `${plan} · เหลือ ${fmtCount.format(Math.max(1, Math.ceil((end - Date.now()) / DAY)))} วัน`;
    }
    function channelCell(row) {
      const names = Array.isArray(row.channels) ? PLATFORMS.filter(id => row.channels.includes(id)) : null;
      const total = countOf(row.channelCount) ?? (names ? names.length : null);
      return [total == null ? '—' : fmtCount.format(total), names?.length ? h('div', { class: 'muted' }, names.map(id => PLATFORM_LABELS[id]).join(', ')) : null];
    }
    function tableView(rows) {
      const head = ['สมาชิก', 'แพ็กเกจที่ซื้อ', 'สิทธิ์ทดลอง', 'สมัครเมื่อ', 'ใช้งานล่าสุด', 'ช่องทาง', 'โพสต์', 'บันทึก'];
      return h('div', { class: 'table-wrap', tabindex: 0, 'aria-label': 'ตารางผลการค้นหาสมาชิก เลื่อนแนวนอนได้' },
        h('table', { class: 'dir-table' }, h('thead', {}, h('tr', {}, head.map((caption, index) => h('th', { scope: 'col', class: index >= 5 ? 'num' : null }, caption)))),
          h('tbody', {}, rows.map((row, index) => { const notes = countOf(row.noteCount);
            return h('tr', {},
              h('td', {}, memberCell(row, index)),
              h('td', {}, h('span', {}, PLAN_LABELS[row.paidPlan] ?? '—'), validTime(row.paidExpiresAt) ? h('div', { class: 'muted' }, `ถึง ${ctx.when(row.paidExpiresAt)}`) : null,
                row.billingProblem === true ? h('div', {}, h('span', { class: 'dir-flag' }, 'มีปัญหาการชำระเงิน')) : null),
              h('td', {}, trialText(row)),
              h('td', { class: 'dir-nowrap' }, time(row.createdAt)),
              h('td', { class: 'dir-nowrap' }, row.lastActiveAt === null ? 'ยังไม่มีบันทึก' : time(row.lastActiveAt)),
              h('td', { class: 'num' }, channelCell(row)),
              h('td', { class: 'num' }, count(row.postCount)),
              h('td', { class: 'num' }, notes ? fmtCount.format(notes) : '—')); }))));
    }
    function listView() {
      if (!shown) {
        if (ctx.busy()) return h('div', { class: 'empty', role: 'status' }, 'กำลังโหลดข้อมูล…');
        return h('div', { class: 'empty', role: 'status' }, h('h2', {}, failed ? 'ยังโหลดรายชื่อสมาชิกไม่ได้' : 'ยังไม่ได้โหลดรายชื่อสมาชิก'),
          h('p', {}, 'ลองโหลดข้อมูลอีกครั้ง'), button('ลองใหม่', () => { void ctx.reload(); }));
      }
      if (shown.rows.length) return tableView(shown.rows);
      if (!describe(shown.filters).length) return h('div', { class: 'empty', role: 'status' }, h('h2', {}, 'ยังไม่มีสมาชิก'), h('p', {}, 'สมาชิกจะแสดงเมื่อมีบัญชีเข้ามาใช้งาน PostDee'));
      return h('div', { class: 'empty', role: 'status' }, h('h2', {}, 'ไม่พบสมาชิกที่ตรงกับตัวกรอง'), h('p', {}, 'ลองเปลี่ยนหรือล้างตัวกรอง'),
        button('ล้างตัวกรองและดูทั้งหมด', clearAll, '', { disabled: locked() }));
    }

    return {
      async load({ automatic, signal } = {}) {
        // The minute refresh never collapses a list the administrator has paged through.
        if (automatic && shown?.extended) return;
        const more = !automatic && wantMore && !!shown?.nextCursor; wantMore = false;
        const filters = more ? { ...shown.filters } : appliedFilters();
        const body = more ? { ...filters, cursor: shown.nextCursor } : filters;
        const ticket = ++seq; loadingMore = more;
        let answer;
        try { answer = await ctx.api('directory/search', body, { signal }); } catch (failure) {
          if (ticket === seq) { loadingMore = false; if (!signal?.aborted) failed = true; }
          throw pageError(failure);
        }
        // A newer request (filter change, load more, refresh) always wins over a slower older answer.
        if (ticket !== seq || signal?.aborted) return;
        loadingMore = false; failed = false;
        const d = obj(answer); const rows = list(d.rows).filter(isObj);
        const total = countOf(d.total); const capped = d.totalCapped === true; const nextCursor = str(d.nextCursor) || null;
        if (more && shown) {
          const first = shown.rows.length;
          shown = { ...shown, rows: [...shown.rows, ...rows], total: total ?? shown.total, capped: total != null ? capped : shown.capped, nextCursor, extended: true };
          if (rows.length) focusTarget = `dir-member-${first}`;
        } else shown = { filters, rows, total, capped, nextCursor, extended: false };
        if (validTime(d.asOf)) lastAsOf = d.asOf;
      },
      render() {
        // Keep the keyboard where it was: the console rebuilds the page on every render.
        const key = focusTarget ?? activeFocusKey(); focusTarget = null;
        const active = globalThis.document?.activeElement;
        const selection = key === 'dir-query' && active?.getAttribute?.('data-focus') === 'dir-query' ? [active.selectionStart, active.selectionEnd] : null;
        if (key) void Promise.resolve().then(() => focusOn(key, selection));
        const moreLoading = ctx.busy() && (wantMore || loadingMore);
        const summary = shown ? describe(shown.filters) : [];
        const stale = shown && !ctx.busy() && !sameFilters(shown.filters, appliedFilters());
        return h('div', { class: 'dir' },
          searchForm(), filterBar(),
          h('div', { class: 'tools dir-tools' }, h('p', { class: 'count dir-result', role: 'status', 'aria-live': 'polite' }, resultText()), exportArea()),
          summary.length ? h('p', { class: 'muted dir-summary' }, `ตัวกรอง: ${summary.join(' · ')}`) : null,
          stale ? h('p', { class: 'notice dir-stale', role: 'status' }, 'รายการด้านล่างเป็นผลของตัวกรองก่อนหน้า เพราะโหลดตามตัวกรองใหม่ยังไม่สำเร็จ ข้อมูลอาจไม่เป็นปัจจุบัน') : null,
          exportError ? h('p', { class: 'error dir-export-error', role: 'alert' }, exportError) : null,
          confirming && shown ? confirmPanel() : null,
          listView(),
          shown?.nextCursor ? button(moreLoading ? 'กำลังโหลด…' : 'โหลดรายการถัดไป', loadMore, 'next', { disabled: ctx.busy() || locked(), 'data-focus': 'dir-more' }) : null,
          h('p', { class: 'notice dir-note' }, 'บันทึกการใช้งานวันละครั้ง สมาชิกที่ยังไม่มีบันทึกการใช้งานนับจากวันที่สมัคร · วันที่ในตัวกรองเป็นวันตามเวลา UTC · เวลาที่แสดงเป็นเวลาประเทศไทย'));
      },
      asOf: () => lastAsOf,
      paused: () => confirming || exporting || !!shown?.extended
    };
  }

  (globalThis.PostDeeAdminPages ??= []).push({
    id: 'directory', name: 'ค้นหาสมาชิกขั้นสูง', after: 'members', ownerOnly: false, messages,
    // A magnifying glass with two filter lines.
    iconPath: 'M10.5 17a6.5 6.5 0 1 0 0-13 6.5 6.5 0 0 0 0 13M21 21l-5.5-5.5M7.5 9h6M8.5 12h4',
    create
  });
})();
