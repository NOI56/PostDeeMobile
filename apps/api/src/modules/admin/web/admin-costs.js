// Owner-only admin page "ต้นทุนและกำไร": estimated monthly cost, revenue and profit,
// cost per member and per plan, the members who cost the most, the break-even
// point, and an editor for the monthly bills the owner types in. Everything is an
// estimate, never an invoice. Registered through the PostDeeAdminPages registry
// (see admin.js); it must stay valid as a classic script, so no import/export.
(() => {
  const messages = {
    ADMIN_COSTS_INVALID: 'ตัวเลขหรือชื่อรายการไม่ถูกต้อง ตรวจช่องที่กรอกแล้วลองอีกครั้ง',
    ADMIN_COSTS_CHANGED: 'มีการบันทึกค่าใหม่จากหน้าต่างอื่นแล้ว โหลดข้อมูลล่าสุดก่อนแก้ไขอีกครั้ง',
    ADMIN_COSTS_UNAVAILABLE: 'ยังโหลดหรือบันทึกข้อมูลต้นทุนไม่ได้ กรุณาลองใหม่'
  };
  // The core texts for these codes talk about trials, so the page uses its own.
  const ownMessages = {
    ADMIN_OWNER_REQUIRED: 'เฉพาะเจ้าของระบบดูหรือแก้ไขต้นทุนและกำไรได้',
    ADMIN_FILTER_INVALID: 'เลือกเดือนนี้ไม่ได้ เลือกเดือนจากรายการแล้วลองอีกครั้ง',
    ADMIN_REAUTH_REQUIRED: 'กรุณาออกจากระบบแล้วเข้าสู่ระบบใหม่ เพื่อยืนยันตัวตนก่อนบันทึกค่าต้นทุน'
  };
  const coreMessageKept = new Set(['ADMIN_ACCESS_DENIED']);
  const PROVIDER_LABEL = 'ผู้ให้บริการโพสต์ของลูกค้าเสียเงิน';
  const PLANS = ['BASIC', 'STARTER', 'PRO', 'BUSINESS'];
  const PAID_PLANS = ['STARTER', 'PRO', 'BUSINESS'];
  const BASES = ['FIXED', 'CAPTION_CREDITS', 'FREE_DELIVERIES', 'UPLOAD_BYTES', 'BOT_REPLIES'];
  const BASIS_LABELS = { FIXED: 'ค่าคงที่ ไม่ขึ้นกับการใช้', CAPTION_CREDITS: 'ตามเครดิต AI แคปชันที่ใช้', FREE_DELIVERIES: 'ตามจำนวนโพสต์ของสมาชิกฟรี',
    UPLOAD_BYTES: 'ตามขนาดไฟล์ที่อัปโหลด (GB)', BOT_REPLIES: 'ตามจำนวนคำตอบของผู้ช่วย AI' };
  const UNIT_WORDS = { CAPTION_CREDITS: 'เครดิต', FREE_DELIVERIES: 'โพสต์', UPLOAD_BYTES: 'GB', BOT_REPLIES: 'คำตอบ' };
  const MAX_LINES = 20;
  const FIRST_MONTH = '2026-01';

  const fmtMoney = new Intl.NumberFormat('th-TH', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
  const fmtCount = new Intl.NumberFormat('th-TH');
  const fmtPerUnit = new Intl.NumberFormat('th-TH', { minimumFractionDigits: 2, maximumFractionDigits: 4 });
  const fmtGb = new Intl.NumberFormat('th-TH', { maximumFractionDigits: 3 });
  const fmtTyped = new Intl.NumberFormat('th-TH', { maximumFractionDigits: 6 });
  const fmtTypedMoney = new Intl.NumberFormat('th-TH', { minimumFractionDigits: 2, maximumFractionDigits: 6 });

  const num = value => typeof value === 'number' && Number.isFinite(value) ? value : null;
  const obj = value => value && typeof value === 'object' && !Array.isArray(value) ? value : {};
  const list = value => Array.isArray(value) ? value : [];
  const str = value => typeof value === 'string' ? value : '';
  const signed = (value, symbol, format) => { const n = num(value); if (n == null) return '—';
    const shown = format.format(Math.abs(n)); return `${n < 0 && shown !== format.format(0) ? '-' : ''}${symbol}${shown}`; };
  const baht = value => signed(value, '฿', fmtMoney);
  const usd = value => signed(value, '$', fmtMoney);
  const count = value => { const n = num(value); return n == null ? '—' : fmtCount.format(n); };
  const bahtWithUsd = (thb, dollars) => num(dollars) == null ? baht(thb) : `${baht(thb)} (≈ ${usd(dollars)})`;
  const monthKey = date => date.toISOString().slice(0, 7);
  // The current UTC month first, then the previous five, never before the first reportable month.
  const monthChoices = () => { const now = new Date(); const months = [];
    for (let back = 0; back < 6; back++) { const key = monthKey(new Date(Date.UTC(now.getUTCFullYear(), now.getUTCMonth() - back, 1))); if (key >= FIRST_MONTH) months.push(key); }
    return months; };
  const pageError = failure => { const code = typeof failure?.code === 'string' ? failure.code : '';
    if (!code || coreMessageKept.has(code)) return failure;
    const mapped = new Error(messages[code] ?? ownMessages[code] ?? messages.ADMIN_COSTS_UNAVAILABLE); mapped.status = failure.status; mapped.code = code; return mapped; };
  // Moves focus after a rerender; a test DOM without focus support must not break the page.
  const focusOn = key => { try { globalThis.document?.querySelector?.(`[data-focus=${key}]`)?.focus?.(); } catch { /* focus is best effort */ } };

  // Editor fields: the client-side copy of the server rules (spec A.1).
  const GENERAL_FIELDS = [
    { key: 'thbPerUsd', label: 'อัตราแลกเปลี่ยน (บาทต่อ 1 USD)', min: 0, max: 1000, aboveMin: true },
    { key: 'storeFeePercent', label: 'ค่าธรรมเนียมร้านค้า (%)', min: 0, max: 100 },
    { key: 'vatPercent', label: 'VAT (%)', min: 0, max: 100 }
  ];
  const PRICE_LEGEND = 'ราคาแพ็กเกจต่อเดือน (บาท)';
  const priceField = plan => ({ key: `price-${plan}`, plan, min: 0, max: 1_000_000 });
  const PROVIDER_FIELDS = [
    { key: 'baseMonthlyUsd', label: 'ค่าเหมาต่อเดือน (USD)', min: 0, max: 10_000_000, nullable: true },
    { key: 'includedGroups', label: 'จำนวนชุดบัญชีที่รวมในค่าเหมา', min: 0, max: 100_000, nullable: true, integer: true },
    { key: 'extraGroupUsd', label: 'ค่าชุดที่เกิน ต่อชุดต่อเดือน (USD)', min: 0, max: 10_000_000, nullable: true }
  ];
  const AMOUNT_FIELD = { min: 0, max: 10_000_000, nullable: true };
  const rangeText = field => {
    const text = field.integer ? `กรอกจำนวนเต็มตั้งแต่ ${fmtCount.format(field.min)} ถึง ${fmtCount.format(field.max)}`
      : field.aboveMin ? `กรอกตัวเลขมากกว่า ${fmtCount.format(field.min)} และไม่เกิน ${fmtCount.format(field.max)}`
        : `กรอกตัวเลขตั้งแต่ ${fmtCount.format(field.min)} ถึง ${fmtCount.format(field.max)}`;
    return field.nullable ? `${text} หรือเว้นว่างไว้` : text; };
  // Accepts what an owner copies from a bill ("1,234.50", "$49"); empty is null only for nullable fields.
  const parseAmount = (raw, field) => {
    const text = String(raw ?? '').replace(/[\s,฿$]/g, '');
    if (!text) return field.nullable ? { value: null } : { error: rangeText(field) };
    if (!/^(\d+(\.\d*)?|\.\d+)$/.test(text)) return { error: rangeText(field) };
    const value = Number(text);
    if (!Number.isFinite(value) || (field.aboveMin ? value <= field.min : value < field.min) || value > field.max || (field.integer && !Number.isInteger(value))) return { error: rangeText(field) };
    return { value }; };
  const LABEL_RULE = 'ใส่ชื่อรายการ 1–60 ตัวอักษร ในบรรทัดเดียว';
  const CONTROL = new RegExp('[\\u0000-\\u001f\\u007f-\\u009f\\u2028\\u2029]');
  const nextLineId = lines => { for (let n = 1; ; n++) { const id = `line-${n}`; if (!lines.some(line => line.id === id)) return id; } };

  function create(ctx) {
    const { h, button, fieldSelect, translate } = ctx;
    let data = null; let selectedMonth = null; let editor = null;

    const asText = value => num(value) == null ? '' : String(value);
    function openEditor() {
      if (!data || editor || ctx.busy()) return;
      const settings = obj(data.settings); const prices = obj(settings.planPriceThb); const provider = obj(settings.postingProvider);
      const lines = [];
      for (const raw of list(settings.lines)) { const line = obj(raw); let id = str(line.id);
        if (!/^[a-z0-9-]{1,40}$/.test(id) || lines.some(item => item.id === id)) id = nextLineId(lines);
        lines.push({ id, label: str(line.label), amount: asText(line.amount), currency: line.currency === 'THB' ? 'THB' : 'USD', basis: BASES.includes(line.basis) ? line.basis : 'FIXED' }); }
      editor = { step: 'EDIT', errors: {}, message: '', saving: false, conflict: false, pending: null,
        expectedVersion: num(data.settingsVersion) ?? 0,
        draft: { thbPerUsd: asText(settings.thbPerUsd), storeFeePercent: asText(settings.storeFeePercent), vatPercent: asText(settings.vatPercent),
          ...Object.fromEntries(PAID_PLANS.map(plan => [`price-${plan}`, asText(prices[plan])])),
          baseMonthlyUsd: asText(provider.baseMonthlyUsd), includedGroups: asText(provider.includedGroups), extraGroupUsd: asText(provider.extraGroupUsd),
          lines } };
      ctx.rerender(); focusOn('costs-thbPerUsd');
    }
    function closeEditor() {
      if (!editor || editor.saving) return; const reloadAfter = editor.conflict;
      editor = null; ctx.rerender(); focusOn('costs-settings');
      if (reloadAfter) void ctx.reload();
    }
    function validate() {
      const { draft } = editor; const errors = {}; const read = (field, raw, key = field.key) => { const parsed = parseAmount(raw, field); if (parsed.error) errors[key] = parsed.error; return parsed.value ?? null; };
      const settings = {
        thbPerUsd: read(GENERAL_FIELDS[0], draft.thbPerUsd), storeFeePercent: read(GENERAL_FIELDS[1], draft.storeFeePercent), vatPercent: read(GENERAL_FIELDS[2], draft.vatPercent),
        planPriceThb: Object.fromEntries(PAID_PLANS.map(plan => [plan, read(priceField(plan), draft[`price-${plan}`])])),
        postingProvider: Object.fromEntries(PROVIDER_FIELDS.map(field => [field.key, read(field, draft[field.key])])),
        lines: draft.lines.map((line, index) => {
          const label = line.label.trim();
          if (!label || label.length > 60 || CONTROL.test(label)) errors[`line-${index}-label`] = LABEL_RULE;
          return { id: line.id, label, amount: read(AMOUNT_FIELD, line.amount, `line-${index}-amount`), currency: line.currency, basis: line.basis }; })
      };
      if (draft.lines.length > MAX_LINES) errors.lines = `ใส่รายการได้ไม่เกิน ${MAX_LINES} รายการ`;
      return { settings, errors };
    }
    function review() {
      if (!editor || editor.saving) return;
      const { settings, errors } = validate(); editor.errors = errors;
      const firstBad = Object.keys(errors)[0];
      if (firstBad) { editor.message = 'ยังตรวจสอบไม่ผ่าน แก้ช่องที่มีข้อความแจ้งก่อน'; ctx.rerender(); focusOn(firstBad === 'lines' ? 'costs-add' : `costs-${firstBad}`); return; }
      editor.pending = settings; editor.message = ''; editor.step = 'REVIEW'; ctx.rerender(); focusOn('costs-save');
    }
    function backToEdit() { if (!editor || editor.saving) return; editor.step = 'EDIT'; editor.message = ''; ctx.rerender(); focusOn('costs-thbPerUsd'); }
    async function save() {
      const current = editor; if (!current || current.saving || !current.pending) return;
      current.saving = true; current.message = ''; ctx.rerender();
      try {
        const result = obj(await ctx.api('costs/settings', { expectedVersion: current.expectedVersion, settings: current.pending }));
        if (editor !== current) return;
        editor = null;
        // Keep the next edit on the saved version even if the report reload below fails.
        if (data) data = { ...data, settings: result.settings ?? current.pending, settingsVersion: num(result.settingsVersion) ?? data.settingsVersion };
        ctx.notify('บันทึกค่าต้นทุนแล้ว');
        await ctx.reload(); focusOn('costs-settings');
      } catch (failure) {
        if (editor !== current) return;
        current.saving = false; current.step = 'EDIT'; current.message = pageError(failure).message;
        if (failure?.code === 'ADMIN_COSTS_CHANGED') current.conflict = true;
        ctx.rerender(); focusOn('costs-review');
      }
    }
    function addLine() {
      if (!editor || editor.saving || editor.draft.lines.length >= MAX_LINES) return;
      const { lines } = editor.draft; lines.push({ id: nextLineId(lines), label: '', amount: '', currency: 'USD', basis: 'FIXED' });
      ctx.rerender(); focusOn(`costs-line-${lines.length - 1}-label`);
    }
    function removeLine(index) {
      if (!editor || editor.saving) return;
      editor.draft.lines.splice(index, 1); editor.errors = {}; editor.message = ''; ctx.rerender(); focusOn('costs-add');
    }

    function numberInput(key, label, value, onInput, ariaLabel, integer = false) {
      const error = editor.errors[key]; const errorId = `costs-error-${key}`;
      const input = h('input', { type: 'text', inputmode: integer ? 'numeric' : 'decimal', autocomplete: 'off', value, maxlength: 20, 'data-focus': `costs-${key}`,
        'aria-label': ariaLabel ?? null, 'aria-invalid': error ? 'true' : null, 'aria-describedby': error ? errorId : null, disabled: editor.saving,
        oninput: event => { onInput(event.target.value); } });
      return h('label', { class: 'costs-field' }, h('span', {}, label), input, error ? h('span', { class: 'costs-field-error', id: errorId }, error) : null);
    }
    function editorForm() {
      const { draft } = editor; const full = draft.lines.length >= MAX_LINES;
      const lineRows = draft.lines.map((line, index) => {
        const labelKey = `line-${index}-label`; const labelError = editor.errors[labelKey]; const labelErrorId = `costs-error-${labelKey}`;
        const labelField = h('label', { class: 'costs-field costs-line-label' }, h('span', {}, 'ชื่อรายการ'),
          h('input', { type: 'text', autocomplete: 'off', value: line.label, maxlength: 60, 'data-focus': `costs-${labelKey}`, disabled: editor.saving,
            'aria-invalid': labelError ? 'true' : null, 'aria-describedby': labelError ? labelErrorId : null, oninput: event => { line.label = event.target.value; } }),
          labelError ? h('span', { class: 'costs-field-error', id: labelErrorId }, labelError) : null);
        const amountField = numberInput(`line-${index}-amount`, 'ยอดต่อเดือน', line.amount, value => { line.amount = value; });
        const currency = fieldSelect('สกุลเงิน', [['USD', 'USD'], ['THB', 'บาท']], line.currency, value => { line.currency = value === 'THB' ? 'THB' : 'USD'; });
        const basis = fieldSelect('วิธีแบ่งให้สมาชิก', BASES.map(id => [id, BASIS_LABELS[id]]), line.basis, value => { line.basis = BASES.includes(value) ? value : 'FIXED'; });
        currency.classList.add('costs-field'); basis.classList.add('costs-field'); basis.classList.add('costs-line-basis');
        currency.querySelector('select').setAttribute('data-focus', `costs-line-${index}-currency`); basis.querySelector('select').setAttribute('data-focus', `costs-line-${index}-basis`);
        if (editor.saving) { currency.querySelector('select').disabled = true; basis.querySelector('select').disabled = true; }
        return h('div', { class: 'costs-line' }, labelField, amountField, currency, basis,
          button('ลบ', () => removeLine(index), 'danger costs-remove', { 'aria-label': `ลบรายการที่ ${index + 1}`, disabled: editor.saving }));
      });
      return [
        h('fieldset', {}, h('legend', {}, 'ค่าทั่วไป'), h('div', { class: 'costs-fields' },
          GENERAL_FIELDS.map(field => numberInput(field.key, field.label, draft[field.key], value => { draft[field.key] = value; })))),
        h('fieldset', {}, h('legend', {}, PRICE_LEGEND), h('div', { class: 'costs-fields' },
          PAID_PLANS.map(plan => numberInput(`price-${plan}`, translate(plan), draft[`price-${plan}`], value => { draft[`price-${plan}`] = value; }, `${PRICE_LEGEND} ${translate(plan)}`)))),
        h('fieldset', {}, h('legend', {}, PROVIDER_LABEL), h('div', { class: 'costs-fields' },
          PROVIDER_FIELDS.map(field => numberInput(field.key, field.label, draft[field.key], value => { draft[field.key] = value; }, null, field.integer)))),
        h('fieldset', {}, h('legend', {}, 'รายการต้นทุนต่อเดือน'),
          lineRows.length ? lineRows : h('p', { class: 'notice' }, 'ยังไม่มีรายการ กด “เพิ่มรายการ” เพื่อเพิ่ม'),
          editor.errors.lines ? h('p', { class: 'costs-field-error' }, editor.errors.lines) : null,
          h('div', { class: 'costs-actions' }, button('เพิ่มรายการ', addLine, '', { disabled: full || editor.saving, 'data-focus': 'costs-add' })),
          full ? h('p', { class: 'notice' }, `เพิ่มได้สูงสุด ${MAX_LINES} รายการ`) : null),
        editor.message ? h('p', { class: 'error', role: 'alert' }, editor.message) : null,
        h('div', { class: 'costs-actions' }, button('ยกเลิก', closeEditor, '', { disabled: editor.saving, 'data-focus': 'costs-cancel' }),
          button('ตรวจสอบก่อนบันทึก', review, 'primary', { disabled: editor.saving, 'data-focus': 'costs-review' }))
      ];
    }
    const typedMoney = (value, currency) => value == null ? 'ยังไม่ได้กรอก' : `${currency === 'THB' ? '฿' : '$'}${fmtTypedMoney.format(value)}`;
    function editorReview() {
      const settings = editor.pending; const prices = settings.planPriceThb; const provider = settings.postingProvider;
      return [
        h('div', { class: 'review' },
          h('p', {}, `${GENERAL_FIELDS[0].label}: ${fmtTyped.format(settings.thbPerUsd)}`),
          h('p', {}, `${GENERAL_FIELDS[1].label}: ${fmtTyped.format(settings.storeFeePercent)}`),
          h('p', {}, `${GENERAL_FIELDS[2].label}: ${fmtTyped.format(settings.vatPercent)}`),
          h('p', {}, `${PRICE_LEGEND}: ${PAID_PLANS.map(plan => `${translate(plan)} ${typedMoney(prices[plan], 'THB')}`).join(' · ')}`),
          h('p', {}, `${PROVIDER_LABEL}: ${PROVIDER_FIELDS[0].label} ${typedMoney(provider.baseMonthlyUsd, 'USD')} · ${PROVIDER_FIELDS[1].label} ${provider.includedGroups == null ? 'ยังไม่ได้กรอก' : fmtCount.format(provider.includedGroups)} · ${PROVIDER_FIELDS[2].label} ${typedMoney(provider.extraGroupUsd, 'USD')}`),
          h('p', {}, 'รายการต้นทุนต่อเดือน:'),
          settings.lines.length ? h('ul', { class: 'costs-review-lines' }, settings.lines.map(line => h('li', {}, `${line.label}: ${typedMoney(line.amount, line.currency)} · ${BASIS_LABELS[line.basis]}`)))
            : h('p', {}, 'ไม่มีรายการ')),
        h('p', { class: 'notice' }, 'ค่าที่บันทึกใช้คำนวณทุกเดือนที่เลือกดู รวมเดือนก่อนหน้า'),
        editor.message ? h('p', { class: 'error', role: 'alert' }, editor.message) : null,
        h('div', { class: 'costs-actions' }, button('กลับไปแก้ไข', backToEdit, '', { disabled: editor.saving, 'data-focus': 'costs-back' }),
          button(editor.saving ? 'กำลังบันทึก…' : 'บันทึก', save, 'primary', { disabled: editor.saving, 'data-focus': 'costs-save' }))
      ];
    }
    function editorView() {
      const reviewing = editor.step === 'REVIEW';
      return h('section', { class: 'costs-editor', 'aria-label': 'ตั้งค่าต้นทุน' },
        h('h2', {}, reviewing ? 'ตรวจสอบก่อนบันทึก' : 'ตั้งค่าต้นทุน'),
        reviewing ? null : h('p', { class: 'notice' }, 'คัดลอกยอดจากใบแจ้งหนี้ของเดือนล่าสุดมาใส่ได้เลย ช่องที่เว้นว่างจะไม่ถูกนับ และหน้าหลักจะบอกว่ายังไม่ได้กรอก'),
        reviewing ? editorReview() : editorForm());
    }

    function controls() {
      const months = monthChoices(); const current = months[0];
      const month = fieldSelect('เดือน (UTC)', months.map((key, index) => [key, index === 0 ? 'เดือนนี้ (ถึงตอนนี้)' : key]), selectedMonth ?? current, value => {
        selectedMonth = value === current || !months.includes(value) ? null : value;
        const loading = ctx.reload(); focusOn('costs-month');
        void Promise.resolve(loading).then(() => {
          const active = globalThis.document?.activeElement;
          if (!active || active === globalThis.document?.body || active.getAttribute?.('data-focus') === 'costs-month') focusOn('costs-month');
        });
      });
      month.querySelector('select').setAttribute('data-focus', 'costs-month');
      return h('div', { class: 'filters costs-controls' }, month,
        button('ตั้งค่าต้นทุน', openEditor, 'primary', { disabled: !data || ctx.busy(), 'data-focus': 'costs-settings' }));
    }
    const table = (caption, className, columns, rows) => h('div', { class: 'table-wrap', tabindex: 0, 'aria-label': `ตาราง${caption} เลื่อนแนวนอนได้` },
      h('table', { class: `costs-table ${className}` }, h('thead', {}, h('tr', {}, columns.map(([label, numeric]) => h('th', { scope: 'col', class: numeric ? 'num' : null }, label)))),
        h('tbody', {}, rows)));
    const numCell = text => h('td', { class: 'num' }, text);
    // Only a paying member is flagged: a free member has no revenue, so any use would count as a loss.
    const marginCell = (value, paying) => { const n = num(value); const loss = paying && n != null && n < 0 && baht(n).startsWith('-');
      return h('td', { class: loss ? 'num costs-loss' : 'num' }, baht(n), loss ? h('span', { class: 'costs-flag' }, 'ขาดทุน') : null); };
    const card = (label, value, sub, className = '') => h('div', { class: `summary-item ${className}`.trim() },
      h('div', { class: 'muted' }, label), h('div', { class: 'summary-value' }, value), sub == null ? null : h('div', { class: 'muted costs-sub' }, sub));

    function headline(d) {
      const totals = obj(d.totals); const members = obj(d.members); const breakEven = obj(d.breakEven);
      const profit = num(totals.profitThb); const loss = profit != null && profit < 0 && baht(profit).startsWith('-');
      const needed = num(breakEven.payingNeeded);
      const breakEvenText = breakEven.reason === 'NO_PAYING_MEMBERS' ? 'ยังไม่มีลูกค้าจ่ายเงิน จึงยังคำนวณไม่ได้'
        : breakEven.reason === 'NEGATIVE_CONTRIBUTION' ? 'ลูกค้าจ่ายเงินแต่ละคนยังมีต้นทุนสูงกว่ารายได้ จึงยังไม่มีจุดคุ้มทุน'
          : needed != null ? `ต้องมีลูกค้าจ่ายเงินประมาณ ${count(needed)} คน (ตอนนี้ ${count(breakEven.payingNow)} คน)` : '—';
      return h('div', { class: 'summary costs-summary' },
        card('ต้นทุนรวมต่อเดือน', baht(totals.costThb), num(totals.costUsd) == null ? null : `≈ ${usd(totals.costUsd)}`),
        card('รายได้สุทธิประมาณการต่อเดือน', baht(totals.revenueThb)),
        card(loss ? 'ขาดทุนประมาณการ' : 'กำไรประมาณการ', baht(loss ? Math.abs(profit) : profit), null, loss ? 'costs-loss-card' : ''),
        card('ต้นทุนต่อสมาชิกทั้งหมด', baht(totals.costPerMemberThb), `${count(members.total)} คน`),
        card('ต้นทุนต่อคนที่ใช้งาน', baht(totals.costPerActiveThb), `${count(members.active)} คน`),
        card('ต้นทุนต่อคนที่จ่ายเงิน', baht(totals.costPerPayingThb), `${count(members.paying)} คน`),
        h('div', { class: 'summary-item costs-breakeven' }, h('div', { class: 'muted' }, 'จุดคุ้มทุน'), h('div', { class: 'summary-value costs-text' }, breakEvenText)));
    }
    function providerSection(d) {
      const provider = obj(d.provider); const used = num(provider.groupsUsed); const included = num(provider.includedGroups); const extra = num(provider.extraGroups);
      const average = num(provider.averagePerGroupThb); const over = extra != null && extra > 0;
      const near = !over && included != null && included > 0 && used != null && used >= 0.8 * included;
      const usedText = included == null ? `ใช้ไป ${count(used)} ชุดบัญชี` : `ใช้ไป ${count(used)} จาก ${count(included)} ชุดบัญชีที่รวมในค่าเหมา`;
      return h('section', { class: 'costs-section costs-provider' }, h('h2', {}, PROVIDER_LABEL),
        h('p', { class: 'costs-line-text' }, usedText),
        included != null && included > 0 && used != null ? h('progress', { max: included, value: Math.min(used, included), 'aria-label': usedText }) : null,
        average == null ? null : h('p', { class: 'costs-line-text' }, `เฉลี่ย ${baht(average)} ต่อชุดต่อเดือน`),
        over ? h('p', { class: 'notice costs-warning', role: 'status' }, `เกินมา ${count(extra)} ชุด คิดเพิ่ม ${baht(provider.extraThb)} ต่อเดือน`) : null,
        near ? h('p', { class: 'notice costs-warning', role: 'status' }, num(provider.extraGroupThb) == null ? 'ใกล้เต็มจำนวนที่รวมในค่าเหมา และยังไม่ได้กรอกค่าชุดที่เกิน'
          : `ใกล้เต็มจำนวนที่รวมในค่าเหมา ชุดที่เกินคิดเพิ่มชุดละ ${baht(provider.extraGroupThb)} ต่อเดือน`) : null,
        h('p', { class: 'costs-line-text' }, `โพสต์ของสมาชิกฟรีที่ส่งสำเร็จเดือนนี้: ${count(provider.freeDeliveries)}`),
        num(provider.paidDeliveries) == null ? null : h('p', { class: 'costs-line-text' }, `โพสต์ของลูกค้าเสียเงินที่ส่งสำเร็จเดือนนี้: ${count(provider.paidDeliveries)}`));
    }
    function plansSection(d) {
      const plans = list(d.plans).map(obj).filter(row => PLANS.includes(row.plan));
      return h('section', { class: 'costs-section' }, h('h2', {}, 'แยกตามแพ็กเกจ'),
        plans.length ? table('แยกตามแพ็กเกจ', 'costs-plans', [['แพ็กเกจ'], ['สมาชิก', true], ['ใช้งานในเดือน', true], ['ต้นทุนตามการใช้ต่อคน', true], ['รายได้สุทธิต่อคน', true], ['กำไรก่อนค่าคงที่ต่อคน', true], ['กำไรก่อนค่าคงที่รวม', true]],
          plans.map(row => h('tr', {}, h('td', {}, translate(row.plan)), numCell(count(row.members)), numCell(count(row.active)), numCell(baht(row.usageCostPerMemberThb)),
            numCell(baht(row.revenuePerMemberThb)), numCell(baht(row.contributionPerMemberThb)), numCell(baht(row.contributionThb)))))
          : h('p', { class: 'notice' }, 'ยังไม่มีข้อมูลแยกตามแพ็กเกจ'));
    }
    function linesSection(d) {
      const settings = obj(d.settings); const provider = obj(d.provider); const providerSettings = obj(settings.postingProvider);
      const rate = num(settings.thbPerUsd); const baseUsd = num(providerSettings.baseMonthlyUsd); const extra = num(provider.extraGroups);
      const rows = [h('tr', {}, h('td', {}, 'ค่าเหมาผู้ให้บริการโพสต์ของลูกค้าเสียเงิน'), numCell(baseUsd == null ? 'ยังไม่ได้กรอก' : bahtWithUsd(provider.baseThb, baseUsd)),
        h('td', {}, 'ค่าคงที่'), numCell(`${count(provider.groupsUsed)} ชุดบัญชี`), numCell('—'))];
      if (extra != null && extra > 0) rows.push(h('tr', {}, h('td', {}, 'ชุดบัญชีที่เกินค่าเหมา'),
        numCell(bahtWithUsd(provider.extraThb, rate && num(provider.extraThb) != null ? provider.extraThb / rate : null)), h('td', {}, 'ตามจำนวนชุดบัญชีที่เชื่อม'),
        numCell(`${count(extra)} ชุดบัญชี`), numCell(num(provider.extraGroupThb) == null ? '—' : `${baht(provider.extraGroupThb)} ต่อชุด`)));
      for (const raw of list(d.lines)) { const line = obj(raw); const basis = BASES.includes(line.basis) ? line.basis : null; const word = UNIT_WORDS[basis];
        const units = num(line.units); const perUnit = num(line.perUnitThb);
        rows.push(h('tr', {}, h('td', {}, str(line.label) || str(line.id) || '—'),
          numCell(num(line.amountThb) == null ? 'ยังไม่ได้กรอก' : bahtWithUsd(line.amountThb, line.amountUsd)),
          h('td', {}, basis ? BASIS_LABELS[basis] : '—', basis && basis !== 'FIXED' && line.allocated === 'FIXED' ? h('div', { class: 'muted' }, 'เดือนนี้ยังไม่มีการใช้ จึงนับเป็นค่าคงที่') : null),
          numCell(!word || units == null ? '—' : `${basis === 'UPLOAD_BYTES' ? fmtGb.format(units) : fmtCount.format(units)} ${word}`),
          numCell(!word || perUnit == null ? '—' : `฿${fmtPerUnit.format(perUnit)} ต่อ${basis === 'UPLOAD_BYTES' ? ' ' : ''}${word}`))); }
      return h('section', { class: 'costs-section' }, h('h2', {}, 'รายการต้นทุนต่อเดือน'),
        table('รายการต้นทุนต่อเดือน', 'costs-lines', [['รายการ'], ['ยอดต่อเดือน', true], ['วิธีแบ่งให้สมาชิก'], ['ใช้ไปในเดือน', true], ['เฉลี่ยต่อหน่วย', true]], rows));
    }
    function topSection(d) {
      const top = list(d.top).map(obj).filter(row => str(row.userId));
      const deliveries = row => num(row.freeDeliveries) == null && num(row.paidDeliveries) == null ? null : (num(row.freeDeliveries) ?? 0) + (num(row.paidDeliveries) ?? 0);
      return h('section', { class: 'costs-section' }, h('h2', {}, 'สมาชิกที่ต้นทุนสูงสุด 20 อันดับ'),
        h('p', { class: 'costs-line-text' }, `ลูกค้าจ่ายเงินที่ต้นทุนสูงกว่ารายได้: ${count(d.lossMakingPaying)} คน`),
        top.length ? table('สมาชิกที่ต้นทุนสูงสุด', 'costs-top', [['สมาชิก'], ['แพ็กเกจที่ซื้อ'], ['ชุดบัญชี', true], ['AI (เครดิต)', true], ['โพสต์ที่ส่งสำเร็จ', true], ['อัปโหลด (GB)', true], ['ต้นทุนตามการใช้', true], ['รายได้สุทธิ', true], ['ส่วนต่าง', true]],
          top.map(row => { const email = str(row.email); const name = str(row.displayName);
            return h('tr', {}, h('td', {}, button(h('span', {}, h('span', { class: 'member-name' }, name || email || str(row.userId)), email && name ? h('div', { class: 'member-email' }, email) : null),
              () => ctx.openMember({ id: row.userId, email, displayName: name || null }), 'text costs-member')),
            h('td', {}, PLANS.includes(row.plan) ? translate(row.plan) : '—'), numCell(count(row.groups)), numCell(count(row.captionCredits)), numCell(count(deliveries(row))),
            numCell(num(row.uploadGb) == null ? '—' : fmtGb.format(row.uploadGb)), numCell(baht(row.usageCostThb)), numCell(baht(row.revenueThb)), marginCell(row.contributionThb, PLANS.includes(row.plan) && row.plan !== 'BASIC')); }))
          : h('p', { class: 'notice' }, 'ยังไม่มีสมาชิกที่มีต้นทุนตามการใช้ในเดือนนี้'));
    }
    function reportView(d) {
      const span = obj(d.window); const fromOk = Number.isFinite(Date.parse(span.from)); const untilOk = Number.isFinite(Date.parse(span.until));
      const missing = list(d.missing).filter(id => typeof id === 'string');
      const lineLabels = new Map([...list(obj(d.settings).lines), ...list(d.lines)].map(obj).filter(line => str(line.id) && str(line.label)).map(line => [line.id, line.label]));
      const missingText = missing.map(id => id === 'posting-provider' ? PROVIDER_LABEL : lineLabels.get(id) ?? id).join(', ');
      return [
        fromOk && untilOk ? h('p', { class: 'notice' }, `ข้อมูลเดือน ${str(d.month) || '—'} · ช่วงเวลา (UTC) ${ctx.whenUtc(span.from)} ถึง ${ctx.whenUtc(span.until)}`) : null,
        d.settingsSaved === false ? h('p', { class: 'notice costs-warning' }, 'ตัวเลขนี้ใช้ค่าเริ่มต้นที่ระบบใส่ไว้ให้ ยังไม่ได้ยืนยันจากเจ้าของระบบ กด “ตั้งค่าต้นทุน” เพื่อใส่ยอดจริง') : null,
        missing.length ? h('p', { class: 'notice costs-warning' }, `ยังไม่รวมในยอด เพราะยังไม่ได้กรอก: ${missingText}`) : null,
        headline(d), providerSection(d), plansSection(d), linesSection(d), topSection(d),
        h('div', { class: 'costs-notes' }, list(d.notes).filter(note => typeof note === 'string' && note).map(note => h('p', { class: 'notice' }, note)))
      ];
    }

    return {
      async load({ signal }) {
        const month = selectedMonth ?? monthChoices()[0];
        let result;
        try { result = await ctx.api('costs/report', { month }, { signal }); } catch (failure) { throw pageError(failure); }
        if (signal?.aborted) return;
        data = result && typeof result === 'object' && !Array.isArray(result) ? result : {};
      },
      render() {
        if (editor) return h('div', { class: 'costs' }, editorView());
        return h('div', { class: 'costs' }, controls(),
          data ? reportView(data) : ctx.busy() ? h('div', { class: 'empty', role: 'status' }, 'กำลังโหลดข้อมูล…') : null);
      },
      asOf: () => str(data?.asOf) || null,
      paused: () => !!editor
    };
  }

  (globalThis.PostDeeAdminPages ??= []).push({
    id: 'costs', name: 'ต้นทุนและกำไร', after: 'reports', ownerOnly: true, messages,
    // A coin with a baht/dollar-style S stroke.
    iconPath: 'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18M15 9.5c-.5-1-1.6-1.5-3-1.5-1.7 0-3 .8-3 2s1.3 1.7 3 2 3 .8 3 2-1.3 2-3 2c-1.4 0-2.5-.5-3-1.5M12 6v2M12 16v2',
    create
  });
})();
