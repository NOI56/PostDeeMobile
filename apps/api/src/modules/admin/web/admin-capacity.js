// Admin page "ความจุและการขาย" (owners and viewers): whether each paid plan and the extra
// account sets are open, closed or capped, paying members against each cap, the capacity
// checks against their alert levels, and an owner-only editor for the sales switches and
// alert levels. Viewers see the same page read-only. Levels are text badges (no icons).
// Registered through the PostDeeAdminPages registry (see admin.js); it must stay a classic script.
(() => {
  const messages = {
    ADMIN_CAPACITY_INVALID: 'ตัวเลขไม่ถูกต้อง ตรวจช่องที่กรอกแล้วลองอีกครั้ง',
    ADMIN_CAPACITY_CHANGED: 'มีการบันทึกค่าใหม่จากหน้าต่างอื่นแล้ว หน้านี้โหลดค่าล่าสุดให้แล้ว ตรวจแล้วแก้ไขอีกครั้งถ้ายังต้องการ',
    ADMIN_CAPACITY_UNAVAILABLE: 'ยังโหลดหรือบันทึกข้อมูลความจุและการขายไม่ได้ กรุณาลองใหม่'
  };
  // The core texts for these codes talk about trials and filters, so the page uses its own.
  const ownMessages = {
    ADMIN_OWNER_REQUIRED: 'เฉพาะเจ้าของระบบแก้ไขการขายและระดับแจ้งเตือนได้',
    ADMIN_FILTER_INVALID: 'คำขอข้อมูลความจุไม่ถูกต้อง กรุณาโหลดหน้านี้ใหม่'
  };
  const coreMessageKept = new Set(['ADMIN_ACCESS_DENIED']);
  const PLANS = ['STARTER', 'PRO', 'BUSINESS'];
  const PLAN_LABELS = { STARTER: 'Starter', PRO: 'Pro', BUSINESS: 'Business' };
  const EXTRA_SETS = 'ชุดบัญชีเสริม';
  const MODES = { OPEN: 'เปิดขาย', CLOSED: 'ปิดการขาย', CAPPED: 'จำกัดจำนวน' };
  const LEVELS = { PROBLEM: { label: 'มีปัญหา', css: 'problem' }, WATCH: { label: 'ควรดู', css: 'watch' }, OK: { label: 'ปกติ', css: 'ok' } };
  const PLATFORM_LABELS = { TIKTOK: 'TikTok', YOUTUBE_SHORTS: 'YouTube Shorts', INSTAGRAM_REELS: 'Instagram Reels', FACEBOOK_REELS: 'Facebook Reels', THREADS: 'Threads' };
  const PAID = 'ผู้ให้บริการโพสต์ของลูกค้าเสียเงิน';
  const FREE = 'ผู้ให้บริการโพสต์ของสมาชิกฟรี';
  const MAX_COUNT = 1_000_000;
  const NOTES = [
    'ปิดการขายหรือจำกัดจำนวนมีผลกับการซื้อใหม่เท่านั้น สมาชิกที่จ่ายอยู่แล้วต่ออายุ เปลี่ยนรอบบิล หรือกู้คืนการซื้อได้ตามเดิม และไม่มีการยกเลิกหรือคืนเงินการซื้อที่ร้านค้าตัดเงินไปแล้ว',
    'สิทธิ์ทดลองที่แอดมินให้ไม่นับเป็นสมาชิกที่จ่ายเงิน จำนวนสูงสุดเป็นเพดานแบบนุ่ม: ระบบตรวจก่อนเปิดหน้าชำระเงิน ถ้าหลายคนกดซื้อพร้อมกันอาจเกินได้เล็กน้อย',
    'แอปรุ่นที่ออกก่อนระบบนี้ทำตามสวิตช์ของ Business แต่สำหรับ Starter และ Pro จะหยุดขายได้เฉพาะเมื่อปิดหรือเต็มทั้งสองแพ็กเกจ ถ้าต้องหยุดขายด่วนในแอปรุ่นเก่า ให้ปิดแผนฐาน (deactivate base plan) ใน Google Play Console',
    'หลังบันทึก แอปของสมาชิกเห็นค่าใหม่ภายในประมาณ 1 นาที',
    'เมื่อเรื่องใดถึงระดับควรดูหรือมีปัญหา ระบบตรวจทุก 15 นาทีและส่งแจ้งเตือนถึงเจ้าของระบบและผู้ดูแลทุกคน ไม่เกินหนึ่งครั้งต่อเรื่องในทุก 12 ชั่วโมง หรือทันทีเมื่อระดับสูงขึ้น ตามที่เลือกไว้ในหัวข้อ "แจ้งเตือนเข้ามือถือทีมงาน" เรื่องเดียวกันแสดงในหน้า "ตรวจสุขภาพระบบ" ด้วย'
  ];
  // Which levels the team's phones get (POST capacity/alert-push). An answer without alertPush
  // (an older server) or with an unknown mode reads as every level, which is what the server does.
  const PUSH_MODES = ['ALL', 'PROBLEM_ONLY', 'OFF'];
  const PUSH_LABELS = { ALL: 'แจ้งทุกระดับ (ควรดู และ มีปัญหา)', PROBLEM_ONLY: 'แจ้งเฉพาะระดับ มีปัญหา', OFF: 'ไม่แจ้งเข้ามือถือ' };
  const PUSH_TITLE = 'แจ้งเตือนเข้ามือถือทีมงาน';
  const PUSH_HELP = 'มีผลกับการแจ้งเตือนที่ส่งเข้ามือถือของเจ้าของระบบและผู้ดูแลเท่านั้น ตัวเลขในหน้านี้และหน้าสุขภาพระบบยังแสดงตามปกติ มีผลตั้งแต่รอบตรวจถัดไป (ไม่เกิน 15 นาที)';

  const fmtCount = new Intl.NumberFormat('th-TH');
  const num = value => typeof value === 'number' && Number.isFinite(value) ? value : null;
  const obj = value => value && typeof value === 'object' && !Array.isArray(value) ? value : {};
  const list = value => Array.isArray(value) ? value : [];
  const str = value => typeof value === 'string' ? value : '';
  const count = value => { const n = num(value); return n == null ? '—' : fmtCount.format(n); };
  const validTime = value => typeof value === 'string' && Number.isFinite(Date.parse(value));
  const modeOf = (value, allowed = ['OPEN', 'CLOSED', 'CAPPED']) => allowed.includes(value) ? value : null;
  // An unknown or missing level is shown as "ควรดู", never as "ปกติ".
  const levelOf = value => value === 'OK' || value === 'PROBLEM' ? value : 'WATCH';
  const platformLabel = value => PLATFORM_LABELS[value] ?? 'ช่องทางอื่น';
  const pageError = failure => { const code = typeof failure?.code === 'string' ? failure.code : '';
    if (!code || coreMessageKept.has(code)) return failure;
    const mapped = new Error(messages[code] ?? ownMessages[code] ?? messages.ADMIN_CAPACITY_UNAVAILABLE); mapped.status = failure.status; mapped.code = code; return mapped; };
  // Bar widths and marker positions go through the CSS object model: the console's style policy blocks style attributes.
  const place = (element, property, ratio) => { const value = `${Math.round(Math.min(1, Math.max(0, ratio)) * 1000) / 10}%`;
    element.setAttribute(`data-${property}`, value);
    try { element.style?.setProperty?.(property, value); } catch { /* a test DOM has no style object */ } return element; };
  // Moves focus after a rerender; a test DOM without focus support must not break the page.
  const focusOn = key => { try { globalThis.document?.querySelector?.(`[data-focus=${key}]`)?.focus?.(); } catch { /* focus is best effort */ } };

  // The same names as capacityCheckTitle in adminCapacity.ts (used by the health page).
  function checkTitle(check) {
    const channel = platformLabel(check.platform);
    switch (check.kind) {
      case 'POSTS': return check.provider === 'PAID' ? `โพสต์ ${channel} ผ่าน${PAID} ใน 24 ชั่วโมง`
        : check.provider === 'FREE' ? `โพสต์ ${channel} ผ่าน${FREE} ใน 24 ชั่วโมง` : `โพสต์ ${channel} ใน 24 ชั่วโมง`;
      case 'FREE_CREDITS': return `เครดิตของ${FREE}ที่ใช้เดือนนี้ (UTC)`;
      case 'FAILURES': return `ส่งไม่สำเร็จบน ${channel} ใน 24 ชั่วโมง`;
      case 'LIMIT_FAILURE': return `ส่งไม่สำเร็จเพราะติดโควตาหรือจำกัดจำนวนบน ${channel}`;
      case 'PLAN_CAP': return `สมาชิกที่จ่ายเงินแพ็กเกจ ${PLAN_LABELS[check.plan] ?? 'อื่น'} เทียบกับจำนวนสูงสุดที่ตั้งไว้`;
      default: return 'ตัวเลขความจุ';
    }
  }
  const UNITS = { POSTS: 'โพสต์', FREE_CREDITS: 'เครดิต', FAILURES: 'ครั้ง', LIMIT_FAILURE: 'ครั้ง', PLAN_CAP: 'คน' };

  // Alert level fields: [path, label, kind]; kind 'count' is 1..1,000,000 and 'percent' 1..100 (same rules as the server).
  const ALERT_GROUPS = [
    { title: `YouTube Shorts ผ่าน${PAID} (โพสต์ใน 24 ชั่วโมง)`,
      help: 'ระดับควรดูเริ่มต้น 300 คือสัญญาณให้เริ่มยื่นขอเพิ่มโควตา YouTube กับ Google เพราะใช้เวลาหลายสัปดาห์ ผู้ให้บริการยืนยันว่ารับได้ราว 500–1,000 โพสต์ต่อวัน',
      fields: [['youtubePaid.watch', 'ควรดูเมื่อถึง (โพสต์)', 'count'], ['youtubePaid.problem', 'มีปัญหาเมื่อถึง (โพสต์)', 'count']] },
    { title: `YouTube Shorts ผ่าน${FREE} (ต่อวัน)`,
      help: `คัดลอกจำนวน YouTube Shorts ต่อวันจากแพ็กเกจที่ซื้อไว้กับ${FREE} โควตานี้ใช้ร่วมกันทุกคน เต็ม 100% คือมีปัญหา`,
      fields: [['youtubeFree.dailyCap', 'โควตาต่อวันตามแพ็กเกจ (โพสต์)', 'count'], ['youtubeFree.watchPercent', 'ควรดูเมื่อใช้ไป (%)', 'percent']] },
    { title: `เครดิตของ${FREE} (ต่อเดือน UTC)`,
      help: `คัดลอกจำนวนเครดิตต่อเดือนจากแพ็กเกจที่ซื้อไว้กับ${FREE} ทุกโพสต์ของสมาชิกฟรีใช้เครดิต เมื่อหมดสมาชิกฟรีจะโพสต์ไม่ได้ เต็ม 100% คือมีปัญหา`,
      fields: [['freeCredits.monthlyCredits', 'เครดิตต่อเดือนตามแพ็กเกจ', 'count'], ['freeCredits.watchPercent', 'ควรดูเมื่อใช้ไป (%)', 'percent']] },
    { title: 'TikTok, Instagram Reels, Facebook Reels และ Threads (โพสต์ใน 24 ชั่วโมง แยกแต่ละช่องทาง)',
      help: 'ใช้ดูการเติบโต แต่ละช่องทางมีขีดจำกัดต่อบัญชีของสมาชิกอยู่แล้ว',
      fields: [['otherChannels.watch', 'ควรดูเมื่อถึง (โพสต์)', 'count'], ['otherChannels.problem', 'มีปัญหาเมื่อถึง (โพสต์)', 'count']] },
    { title: 'ส่งไม่สำเร็จในแต่ละช่องทาง (24 ชั่วโมง)',
      help: 'ต้องถึงทั้งจำนวนครั้งและเปอร์เซ็นต์ของการส่งทั้งหมดจึงนับว่าถึงระดับนั้น ช่วยจับขีดจำกัดที่ยังไม่รู้',
      fields: [['failures.watchCount', 'ควรดู: อย่างน้อย (ครั้ง)', 'count'], ['failures.watchPercent', 'ควรดู: อย่างน้อย (%)', 'percent'],
        ['failures.problemCount', 'มีปัญหา: อย่างน้อย (ครั้ง)', 'count'], ['failures.problemPercent', 'มีปัญหา: อย่างน้อย (%)', 'percent']] },
    { title: 'แพ็กเกจที่จำกัดจำนวน',
      help: 'เต็มจำนวนสูงสุดคือมีปัญหา ถึงตอนนั้นสมาชิกใหม่จะซื้อแพ็กเกจนั้นไม่ได้',
      fields: [['planCapWatchPercent', 'ควรดูเมื่อถึง (% ของจำนวนสูงสุด)', 'percent']] }
  ];
  const ALERT_FIELDS = ALERT_GROUPS.flatMap(group => group.fields);
  const fieldKey = path => `alert-${path.replace(/\./g, '-')}`;
  const readPath = (root, path) => path.split('.').reduce((value, key) => obj(value)[key], root);
  const writePath = (root, path, value) => { const keys = path.split('.'); const last = keys.pop(); let node = root;
    for (const key of keys) node = node[key] ??= {}; node[last] = value; };
  const rangeText = kind => kind === 'percent' ? 'กรอกจำนวนเต็มตั้งแต่ 1 ถึง 100' : `กรอกจำนวนเต็มตั้งแต่ 1 ถึง ${fmtCount.format(MAX_COUNT)}`;
  const parseWhole = (raw, kind) => {
    const text = String(raw ?? '').replace(/[\s,]/g, '');
    if (!/^\d+$/.test(text)) return { error: rangeText(kind) };
    const value = Number(text);
    if (!Number.isSafeInteger(value) || value < 1 || value > (kind === 'percent' ? 100 : MAX_COUNT)) return { error: rangeText(kind) };
    return { value }; };

  function create(ctx) {
    const { h, button, fieldSelect } = ctx;
    let data = null; let editor = null; let notice = '';
    // The push choice saves on its own: pushSaving is the choice on its way, pushError the last failure.
    let pushSaving = null; let pushError = '';
    const owner = () => ctx.role() === 'OWNER';
    const time = value => validTime(value) ? ctx.when(value) : null;
    const section = (title, ...children) => h('section', { class: 'rp-section' }, h('h2', {}, title), children);
    const empty = text => h('p', { class: 'notice' }, text);
    const numCell = text => h('td', { class: 'num' }, text);
    const chip = level => h('span', { class: `rp-chip rp-level-${LEVELS[level].css}` }, LEVELS[level].label);
    const table = (caption, className, columns, rows) => h('div', { class: 'table-wrap', tabindex: 0, 'aria-label': `ตาราง${caption} เลื่อนแนวนอนได้` },
      h('table', { class: `rp-table ${className}` }, h('thead', {}, h('tr', {}, columns.map(([label, numeric]) => h('th', { scope: 'col', class: numeric ? 'num' : null }, label)))),
        h('tbody', {}, rows)));
    const settingsOf = () => obj(data?.settings);
    const payingOf = plan => num(list(data?.plans).map(obj).find(row => row.plan === plan)?.paying);

    // ---- Editor
    const asText = value => num(value) == null ? '' : String(value);
    function openEditor() {
      if (!data || editor || pushSaving || ctx.busy() || !owner()) return;
      const settings = settingsOf(); const sales = obj(settings.sales);
      const draft = { sales: {}, alerts: {} };
      for (const plan of PLANS) { const row = obj(sales[plan]); draft.sales[plan] = { mode: modeOf(row.mode) ?? 'OPEN', cap: asText(row.cap) }; }
      draft.sales.EXTRA_ACCOUNT_SETS = { mode: modeOf(obj(sales.EXTRA_ACCOUNT_SETS).mode, ['OPEN', 'CLOSED']) ?? 'OPEN' };
      for (const [path] of ALERT_FIELDS) draft.alerts[path] = asText(readPath(settings.alerts, path));
      editor = { step: 'EDIT', errors: {}, message: '', saving: false, pending: null, expectedVersion: num(data.settingsVersion) ?? 0, draft };
      notice = ''; ctx.rerender(); focusOn('capacity-mode-STARTER');
    }
    function closeEditor() { if (!editor || editor.saving) return; editor = null; ctx.rerender(); focusOn('capacity-edit'); }
    function validate() {
      const { draft } = editor; const errors = {};
      const sales = {};
      for (const plan of PLANS) {
        const { mode, cap } = draft.sales[plan];
        if (mode !== 'CAPPED') { sales[plan] = { mode, cap: null }; continue; }
        const parsed = parseWhole(cap, 'count'); if (parsed.error) errors[`cap-${plan}`] = parsed.error;
        sales[plan] = { mode, cap: parsed.value ?? null };
      }
      sales.EXTRA_ACCOUNT_SETS = { mode: draft.sales.EXTRA_ACCOUNT_SETS.mode };
      const alerts = {};
      for (const [path, , kind] of ALERT_FIELDS) { const parsed = parseWhole(draft.alerts[path], kind);
        if (parsed.error) errors[fieldKey(path)] = parsed.error; writePath(alerts, path, parsed.value ?? null); }
      const pairs = [['youtubePaid.watch', 'youtubePaid.problem', true], ['otherChannels.watch', 'otherChannels.problem', true],
        ['failures.watchCount', 'failures.problemCount', false], ['failures.watchPercent', 'failures.problemPercent', false]];
      for (const [low, high, strict] of pairs) { const a = readPath(alerts, low); const b = readPath(alerts, high);
        if (a != null && b != null && (strict ? a >= b : a > b) && !errors[fieldKey(high)]) {
          errors[fieldKey(high)] = strict ? 'ระดับมีปัญหาต้องมากกว่าระดับควรดู' : 'ระดับมีปัญหาต้องไม่น้อยกว่าระดับควรดู'; } }
      return { settings: { sales, alerts }, errors };
    }
    function changesOf(before, after) {
      const changes = [];
      const label = path => { const field = ALERT_FIELDS.find(([key]) => key === path); const group = ALERT_GROUPS.find(item => item.fields.includes(field));
        return field ? `${group.title}: ${field[1]}` : path; };
      for (const plan of [...PLANS, 'EXTRA_ACCOUNT_SETS']) {
        const was = obj(obj(before.sales)[plan]); const now = after.sales[plan]; const name = PLAN_LABELS[plan] ?? EXTRA_SETS;
        if (was.mode !== now.mode || (now.mode === 'CAPPED' && was.cap !== now.cap)) {
          changes.push(`${name}: ${MODES[was.mode] ?? '—'}${was.mode === 'CAPPED' ? ` ${count(was.cap)} คน` : ''} → ${MODES[now.mode]}${now.mode === 'CAPPED' ? ` ${count(now.cap)} คน` : ''}`);
        }
      }
      for (const [path] of ALERT_FIELDS) { const was = readPath(before.alerts, path); const now = readPath(after.alerts, path);
        if (was !== now) changes.push(`${label(path)}: ${count(was)} → ${count(now)}`); }
      return changes;
    }
    // Plain-Thai consequences of closing or capping something that was open.
    function warningsOf(before, after) {
      const warnings = [];
      for (const plan of PLANS) {
        const was = obj(obj(before.sales)[plan]).mode; const now = after.sales[plan];
        if (now.mode === 'CLOSED' && was !== 'CLOSED') warnings.push(`สมาชิกใหม่จะซื้อแพ็กเกจ ${PLAN_LABELS[plan]} ไม่ได้ สมาชิกเดิมไม่กระทบ`);
        if (now.mode === 'CAPPED' && was === 'OPEN') {
          const paying = payingOf(plan);
          warnings.push(paying != null && paying >= now.cap
            ? `ตอนนี้มีสมาชิกที่จ่ายเงินแพ็กเกจ ${PLAN_LABELS[plan]} ${count(paying)} คน ครบ ${count(now.cap)} คนแล้ว สมาชิกใหม่จะซื้อแพ็กเกจนี้ไม่ได้ทันที สมาชิกเดิมไม่กระทบ`
            : `เมื่อสมาชิกที่จ่ายเงินแพ็กเกจ ${PLAN_LABELS[plan]} ครบ ${count(now.cap)} คน สมาชิกใหม่จะซื้อแพ็กเกจนี้ไม่ได้ สมาชิกเดิมไม่กระทบ`);
        }
      }
      if (after.sales.EXTRA_ACCOUNT_SETS.mode === 'CLOSED' && obj(obj(before.sales).EXTRA_ACCOUNT_SETS).mode !== 'CLOSED') {
        warnings.push('สมาชิกจะซื้อชุดบัญชีเสริมเพิ่มไม่ได้ ชุดที่ซื้อไว้แล้วยังใช้ได้ตามเดิม');
      }
      return warnings;
    }
    function review() {
      if (!editor || editor.saving) return;
      const { settings, errors } = validate(); editor.errors = errors;
      const firstBad = Object.keys(errors)[0];
      if (firstBad) { editor.message = 'ยังตรวจสอบไม่ผ่าน แก้ช่องที่มีข้อความแจ้งก่อน'; ctx.rerender(); focusOn(`capacity-${firstBad}`); return; }
      editor.pending = settings; editor.message = ''; editor.step = 'REVIEW'; ctx.rerender(); focusOn('capacity-save');
    }
    function backToEdit() { if (!editor || editor.saving) return; editor.step = 'EDIT'; editor.message = ''; ctx.rerender(); focusOn('capacity-mode-STARTER'); }
    async function save() {
      const current = editor; if (!current || current.saving || !current.pending) return;
      current.saving = true; current.message = ''; ctx.rerender();
      try {
        const result = obj(await ctx.api('capacity/settings', { expectedVersion: current.expectedVersion, settings: current.pending }));
        if (editor !== current) return;
        editor = null;
        // Keep the next edit on the saved version even if the reload below fails.
        if (data) data = { ...data, settings: result.settings ?? current.pending, settingsVersion: num(result.settingsVersion) ?? data.settingsVersion };
        ctx.notify('บันทึกการขายและระดับแจ้งเตือนแล้ว');
        await ctx.reload(); focusOn('capacity-edit');
      } catch (failure) {
        if (editor !== current) return;
        if (failure?.code === 'ADMIN_CAPACITY_CHANGED') {
          // Someone saved first: drop this edit and show the latest values.
          editor = null; notice = messages.ADMIN_CAPACITY_CHANGED; await ctx.reload(); focusOn('capacity-edit'); return;
        }
        current.saving = false; current.step = 'EDIT'; current.message = pageError(failure).message;
        ctx.rerender(); focusOn('capacity-review');
      }
    }

    function wholeInput(key, label, value, onInput, hint) {
      const error = editor.errors[key]; const errorId = `capacity-error-${key}`;
      const input = h('input', { type: 'text', inputmode: 'numeric', autocomplete: 'off', value, maxlength: 9, 'data-focus': `capacity-${key}`,
        'aria-invalid': error ? 'true' : null, 'aria-describedby': error ? errorId : null, disabled: editor.saving,
        oninput: event => { onInput(event.target.value); } });
      return h('label', { class: 'cap-field' }, h('span', {}, label), input, hint ? h('span', { class: 'muted' }, hint) : null,
        error ? h('span', { class: 'cap-field-error', id: errorId }, error) : null);
    }
    function modeSelect(key, name, choices, value, onChange) {
      const field = fieldSelect('การขาย', choices.map(id => [id, MODES[id]]), value, onChange);
      field.classList.add('cap-field'); const select = field.querySelector('select');
      // Four selects share the caption, so each says which plan it is for.
      select.setAttribute('data-focus', `capacity-${key}`); select.setAttribute('aria-label', `การขาย ${name}`); if (editor.saving) select.disabled = true;
      return field;
    }
    function editorForm() {
      const { draft } = editor;
      const planRows = PLANS.map(plan => { const row = draft.sales[plan]; const paying = payingOf(plan);
        return h('div', { class: 'cap-plan' }, h('h3', {}, PLAN_LABELS[plan]),
          modeSelect(`mode-${plan}`, PLAN_LABELS[plan], ['OPEN', 'CLOSED', 'CAPPED'], row.mode, value => {
            row.mode = modeOf(value) ?? 'OPEN'; editor.errors = {}; ctx.rerender(); focusOn(`capacity-mode-${plan}`); }),
          row.mode === 'CAPPED' ? wholeInput(`cap-${plan}`, 'จำนวนสูงสุด (สมาชิกที่จ่ายเงิน)', row.cap, value => { row.cap = value; },
            paying == null ? null : `ตอนนี้จ่ายเงินอยู่ ${count(paying)} คน`) : null); });
      const extra = draft.sales.EXTRA_ACCOUNT_SETS;
      return [
        h('fieldset', {}, h('legend', {}, 'การขายแพ็กเกจ'),
          h('p', { class: 'notice' }, 'มีผลเฉพาะการซื้อใหม่ สมาชิกที่จ่ายอยู่แล้วไม่กระทบ'),
          h('div', { class: 'cap-plans' }, planRows,
            h('div', { class: 'cap-plan' }, h('h3', {}, EXTRA_SETS), modeSelect('mode-EXTRA_ACCOUNT_SETS', EXTRA_SETS, ['OPEN', 'CLOSED'], extra.mode, value => {
              extra.mode = value === 'CLOSED' ? 'CLOSED' : 'OPEN'; ctx.rerender(); focusOn('capacity-mode-EXTRA_ACCOUNT_SETS'); })))),
        h('fieldset', {}, h('legend', {}, 'ระดับแจ้งเตือน'),
          ALERT_GROUPS.map(group => h('div', { class: 'cap-alert-group' }, h('h3', {}, group.title), h('p', { class: 'notice' }, group.help),
            h('div', { class: 'cap-fields' }, group.fields.map(([path, label]) =>
              wholeInput(fieldKey(path), label, draft.alerts[path], value => { draft.alerts[path] = value; })))))),
        editor.message ? h('p', { class: 'error', role: 'alert' }, editor.message) : null,
        h('div', { class: 'cap-actions' }, button('ยกเลิก', closeEditor, '', { disabled: editor.saving, 'data-focus': 'capacity-cancel' }),
          button('ตรวจสอบก่อนบันทึก', review, 'primary', { disabled: editor.saving, 'data-focus': 'capacity-review' }))
      ];
    }
    function editorReview() {
      const before = settingsOf(); const changes = changesOf(before, editor.pending); const warnings = warningsOf(before, editor.pending);
      return [
        warnings.length ? h('div', { class: 'cap-confirm', role: 'alert' }, h('p', {}, 'โปรดยืนยันก่อนบันทึก:'),
          h('ul', {}, warnings.map(text => h('li', {}, text))),
          h('p', { class: 'muted' }, NOTES[2])) : null,
        h('div', { class: 'review' }, changes.length ? [h('p', {}, 'ค่าที่จะเปลี่ยน:'), h('ul', { class: 'cap-review-list' }, changes.map(text => h('li', {}, text)))]
          : h('p', {}, 'ยังไม่มีค่าที่เปลี่ยน')),
        editor.message ? h('p', { class: 'error', role: 'alert' }, editor.message) : null,
        h('div', { class: 'cap-actions' }, button('กลับไปแก้ไข', backToEdit, '', { disabled: editor.saving, 'data-focus': 'capacity-back' }),
          button(editor.saving ? 'กำลังบันทึก…' : warnings.length ? 'ยืนยันและบันทึก' : 'บันทึก', save, 'primary',
            { disabled: editor.saving || !changes.length, 'data-focus': 'capacity-save' }))
      ];
    }
    function editorView() {
      const reviewing = editor.step === 'REVIEW';
      return h('section', { class: 'cap-editor', 'aria-label': 'แก้ไขการขายและระดับแจ้งเตือน' },
        h('h2', {}, reviewing ? 'ตรวจสอบก่อนบันทึก' : 'แก้ไขการขายและระดับแจ้งเตือน'),
        reviewing ? editorReview() : editorForm());
    }

    // ---- Report
    function plansSection() {
      const settings = settingsOf();
      const rows = list(data.plans).map(obj).filter(row => PLANS.includes(row.plan)).map(row => {
        const mode = modeOf(row.mode); const over = num(row.overshoot) ?? 0;
        return h('tr', {}, h('td', {}, PLAN_LABELS[row.plan]), h('td', {}, MODES[mode] ?? '—'),
          numCell(mode === 'CAPPED' ? count(row.cap) : '—'), numCell(count(row.paying)), numCell(count(row.trials)),
          h('td', { class: over > 0 ? 'num cap-over' : 'num' }, over > 0 ? `เกิน ${count(over)} คน` : '—'));
      });
      const extraMode = modeOf(obj(data.extraAccountSets).mode ?? obj(obj(settings.sales).EXTRA_ACCOUNT_SETS).mode, ['OPEN', 'CLOSED']);
      rows.push(h('tr', {}, h('td', {}, EXTRA_SETS), h('td', {}, MODES[extraMode] ?? '—'), numCell('—'), numCell('—'), numCell('—'), numCell('—')));
      return section('การขายแพ็กเกจ',
        table('การขายแพ็กเกจ', 'cap-plans-table', [['แพ็กเกจ'], ['การขาย'], ['จำนวนสูงสุด', true], ['สมาชิกที่จ่ายเงิน', true], ['สิทธิ์ทดลองจากแอดมิน', true], ['เกินจำนวนสูงสุด', true]], rows));
    }
    // The value as a bar coloured by its level, with thin marks where watch and problem start.
    // The scale ends at the problem level, or at the value when it is higher.
    function bar(check, level) {
      const value = num(check.value); const watch = num(check.watchAt); const problem = num(check.problemAt);
      const top = Math.max(problem ?? watch ?? 0, value ?? 0);
      if (value == null || top <= 0) return null;
      const mark = (at, kind) => at == null ? null : place(h('span', { class: `cap-bar-mark cap-bar-mark-${kind}` }), 'left', at / top);
      return h('div', { class: 'cap-bar', 'aria-hidden': 'true' },
        place(h('span', { class: `cap-bar-fill cap-bar-${LEVELS[level].css}` }), 'width', value / top), mark(watch, 'watch'), mark(problem, 'problem'));
    }
    function checksSection() {
      const report = data.report && typeof data.report === 'object' ? obj(data.report) : null;
      if (!report) {
        return section('ตัวเลขความจุตอนนี้', empty(data.reportError === true
          ? 'อ่านตัวเลขความจุไม่ได้ในรอบนี้ กด "รีเฟรชข้อมูล" เพื่อลองอีกครั้ง'
          : 'ยังไม่มีตัวเลขความจุในระบบนี้ จึงแสดงได้เฉพาะการขายแพ็กเกจ'));
      }
      const checks = list(report.checks).map(obj).filter(check => str(check.id));
      const rows = checks.map(check => { const level = levelOf(check.level); const sentAt = time(check.lastSentAt);
        const unit = UNITS[check.kind] ?? '';
        const value = check.kind === 'FAILURES' && num(check.attempts) != null ? `${count(check.value)} จาก ${count(check.attempts)} ครั้ง` : `${count(check.value)} ${unit}`.trim();
        const levels = [num(check.watchAt) == null ? null : `ควรดู ${count(check.watchAt)}`, num(check.problemAt) == null ? null : `มีปัญหา ${count(check.problemAt)}`]
          .filter(Boolean).join(' · ') || '—';
        return h('tr', { class: `cap-row-${LEVELS[level].css}` }, h('td', {}, checkTitle(check)),
          h('td', { class: 'cap-value' }, h('div', {}, value), bar(check, level)), h('td', {}, levels), h('td', {}, chip(level)),
          h('td', {}, sentAt ? `${sentAt}${LEVELS[check.lastSentLevel] ? ` (${LEVELS[check.lastSentLevel].label})` : ''}` : 'ยังไม่เคยแจ้ง'));
      });
      return section('ตัวเลขความจุตอนนี้',
        validTime(report.checkedAt) ? h('p', { class: 'notice' }, `ตรวจล่าสุด ${ctx.when(report.checkedAt)} · นับย้อนหลัง 24 ชั่วโมง ยกเว้นเครดิตที่นับตั้งแต่ต้นเดือน (UTC)`) : null,
        rows.length ? table('ตัวเลขความจุ', 'cap-checks-table', [['เรื่อง'], ['ตอนนี้'], ['ระดับแจ้งเตือน'], ['สถานะ'], ['แจ้งทีมล่าสุด']], rows)
          : empty('ยังไม่มีเรื่องที่ต้องตรวจ'));
    }
    // ---- Team phone push (saved on its own route, not through the editor)
    const pushModeOf = () => { const mode = obj(data?.alertPush).mode; return PUSH_MODES.includes(mode) ? mode : 'ALL'; };
    async function savePush(mode) {
      if (!data || pushSaving || !owner() || !PUSH_MODES.includes(mode) || mode === pushModeOf()) return;
      pushSaving = mode; pushError = ''; ctx.rerender();
      try {
        const result = obj(await ctx.api('capacity/alert-push', { mode }));
        const saved = obj(result.alertPush);
        if (data) data = { ...data, alertPush: { mode: PUSH_MODES.includes(saved.mode) ? saved.mode : mode, updatedAt: saved.updatedAt ?? null } };
        pushSaving = null;
        ctx.notify('บันทึกการแจ้งเตือนเข้ามือถือแล้ว');
      } catch (failure) {
        // The radios are drawn from the stored choice again, so the control goes back to it.
        pushSaving = null; pushError = pageError(failure).message; ctx.rerender();
      }
      focusOn(`capacity-push-${pushModeOf()}`);
    }
    function pushSection() {
      const stored = pushModeOf();
      const help = h('p', { class: 'notice', id: 'capacity-push-help' }, PUSH_HELP);
      if (!owner()) {
        return section(PUSH_TITLE, h('p', {}, `ตอนนี้: ${PUSH_LABELS[stored]}`), help,
          h('p', { class: 'notice' }, 'บัญชีผู้ดูแลนี้ดูได้อย่างเดียว เฉพาะเจ้าของระบบเปลี่ยนได้'));
      }
      const shown = pushSaving ?? stored; const locked = !!pushSaving || ctx.busy();
      return section(PUSH_TITLE,
        h('fieldset', { class: 'cap-push', 'aria-describedby': 'capacity-push-help' }, h('legend', { class: 'sr-only' }, PUSH_TITLE),
          PUSH_MODES.map(mode => h('label', { class: 'cap-push-choice' },
            h('input', { type: 'radio', name: 'capacity-alert-push', value: mode, checked: mode === shown, disabled: locked, 'data-focus': `capacity-push-${mode}`,
              onchange: () => { void savePush(mode); } }), PUSH_LABELS[mode]))),
        help,
        pushSaving ? h('p', { class: 'notice', role: 'status' }, 'กำลังบันทึก…') : null,
        pushError ? h('p', { class: 'error', role: 'alert' }, pushError) : null);
    }

    function reportView() {
      return [
        notice ? h('p', { class: 'error', role: 'alert' }, notice) : null,
        data.settingsSaved === false ? h('p', { class: 'notice rp-warning' }, 'ยังใช้ค่าเริ่มต้น: ทุกแพ็กเกจเปิดขาย และระดับแจ้งเตือนตามที่ระบบตั้งไว้') : null,
        owner() ? h('div', { class: 'filters rp-controls' }, button('แก้ไขการขายและระดับแจ้งเตือน', openEditor, 'primary', { disabled: ctx.busy() || !!pushSaving, 'data-focus': 'capacity-edit' }))
          : h('p', { class: 'notice' }, 'บัญชีผู้ดูแลนี้ดูได้อย่างเดียว เฉพาะเจ้าของระบบแก้ไขการขายและระดับแจ้งเตือนได้'),
        plansSection(), checksSection(), pushSection(),
        h('div', { class: 'rp-notes' }, NOTES.map(note => h('p', { class: 'notice' }, note)))
      ];
    }

    return {
      async load({ signal }) {
        let result;
        try { result = await ctx.api('capacity/report', {}, { signal }); } catch (failure) { throw pageError(failure); }
        if (signal?.aborted) return;
        data = obj(result);
      },
      render() {
        if (editor) return h('div', { class: 'rp rp-capacity' }, editorView());
        return h('div', { class: 'rp rp-capacity' },
          data ? reportView() : ctx.busy() ? h('div', { class: 'empty', role: 'status' }, 'กำลังโหลดข้อมูล…') : null);
      },
      asOf: () => validTime(data?.checkedAt) ? data.checkedAt : null,
      paused: () => !!editor || !!pushSaving
    };
  }

  (globalThis.PostDeeAdminPages ??= []).push({
    id: 'capacity', name: 'ความจุและการขาย', after: 'growth', messages,
    // A gauge: a half dial with a needle.
    iconPath: 'M4 17a8 8 0 1 1 16 0M12 17l4-5M7 17h10',
    create
  });
})();
