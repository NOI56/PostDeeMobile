// Owner-only admin page "รายได้": estimated monthly revenue from the plans in force,
// revenue by plan, extra account sets, renewals due soon, plans that ended without
// coming back, and how admin trials turn into purchases. Read only: the only request
// is the report itself. Registered through the PostDeeAdminPages registry (see
// admin.js); it must stay valid as a classic script, so no import/export.
(() => {
  const messages = {
    ADMIN_REVENUE_UNAVAILABLE: 'ยังโหลดข้อมูลรายได้ไม่ได้ กรุณาลองใหม่'
  };
  // The core texts for these codes talk about trials or filters, so the page uses its own.
  const ownMessages = {
    ADMIN_OWNER_REQUIRED: 'เฉพาะเจ้าของระบบดูรายได้ได้',
    ADMIN_FILTER_INVALID: 'คำขอรายงานรายได้ไม่ถูกต้อง กรุณาโหลดหน้านี้ใหม่'
  };
  const coreMessageKept = new Set(['ADMIN_ACCESS_DENIED']);
  const PLANS = ['STARTER', 'PRO', 'BUSINESS'];
  const PLAN_LABELS = { STARTER: 'Starter', PRO: 'Pro', BUSINESS: 'Business' };
  const OTHER_PLAN = 'แพ็กเกจอื่น';

  const fmtMoney = new Intl.NumberFormat('th-TH', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
  const fmtCount = new Intl.NumberFormat('th-TH');
  const fmtPercent = new Intl.NumberFormat('th-TH', { maximumFractionDigits: 1 });

  const num = value => typeof value === 'number' && Number.isFinite(value) ? value : null;
  const obj = value => value && typeof value === 'object' && !Array.isArray(value) ? value : {};
  const list = value => Array.isArray(value) ? value : [];
  const str = value => typeof value === 'string' ? value : '';
  const signed = (value, symbol, format) => { const n = num(value); if (n == null) return '—';
    const shown = format.format(Math.abs(n)); return `${n < 0 && shown !== format.format(0) ? '-' : ''}${symbol}${shown}`; };
  const baht = value => signed(value, '฿', fmtMoney);
  const usd = value => signed(value, '$', fmtMoney);
  const count = value => { const n = num(value); return n == null ? '—' : fmtCount.format(n); };
  const percent = value => { const n = num(value); return n == null ? '—' : `${fmtPercent.format(n)}%`; };
  const planLabel = plan => PLAN_LABELS[plan] ?? OTHER_PLAN;
  const validTime = value => typeof value === 'string' && Number.isFinite(Date.parse(value));
  const pageError = failure => { const code = typeof failure?.code === 'string' ? failure.code : '';
    if (!code || coreMessageKept.has(code)) return failure;
    const mapped = new Error(messages[code] ?? ownMessages[code] ?? messages.ADMIN_REVENUE_UNAVAILABLE); mapped.status = failure.status; mapped.code = code; return mapped; };

  function create(ctx) {
    const { h, button } = ctx;
    let data = null;

    const time = value => validTime(value) ? ctx.when(value) : '—';
    const table = (caption, className, columns, rows, footer = null) => h('div', { class: 'table-wrap', tabindex: 0, 'aria-label': `ตาราง${caption} เลื่อนแนวนอนได้` },
      h('table', { class: `rp-table ${className}` }, h('thead', {}, h('tr', {}, columns.map(([label, numeric]) => h('th', { scope: 'col', class: numeric ? 'num' : null }, label)))),
        h('tbody', {}, rows), footer ? h('tfoot', {}, footer) : null));
    const numCell = text => h('td', { class: 'num' }, text);
    const card = (label, value, sub) => h('div', { class: 'summary-item' },
      h('div', { class: 'muted' }, label), h('div', { class: 'summary-value' }, value), sub == null ? null : h('div', { class: 'muted rp-sub' }, sub));
    const section = (title, ...children) => h('section', { class: 'rp-section' }, h('h2', {}, title), children);
    const line = text => h('p', { class: 'rp-text' }, text);
    const empty = text => h('p', { class: 'notice' }, text);
    // Email first with the display name under it; opens the member drawer.
    const memberCell = row => { const email = str(row.email); const name = str(row.displayName);
      return h('td', {}, button(h('span', {}, h('span', { class: 'member-name' }, email || name || str(row.userId)), email && name ? h('div', { class: 'member-email' }, name) : null),
        () => ctx.openMember({ id: row.userId, email }), 'text rp-member')); };
    const memberRows = value => list(value).map(obj).filter(row => str(row.userId));

    function summary(d) {
      const members = obj(d.members); const monthly = obj(d.monthly);
      const net = h('span', {}, baht(monthly.netThb), num(monthly.netUsd) == null ? null : h('span', { class: 'rp-usd' }, `≈ ${usd(monthly.netUsd)}`));
      return h('div', { class: 'summary rp-summary' },
        card('รายได้ต่อเดือนโดยประมาณ (หลังหัก VAT และค่าธรรมเนียมร้านค้า)', net, `ก่อนหัก ${baht(monthly.grossThb)}`),
        card('สมาชิกที่จ่ายเงินอยู่', `${count(members.paying)} คน`, `${percent(members.payingPercent)} ของสมาชิกทั้งหมด ${count(members.total)} คน`),
        card('รายได้เฉลี่ยต่อสมาชิกที่จ่ายเงิน', baht(monthly.netPerPayingThb), 'ต่อคนต่อเดือน หลังหัก VAT และค่าธรรมเนียมร้านค้า'),
        card('ถ้าคงที่แบบนี้ทั้งปี', baht(monthly.yearlyNetThb), 'ประมาณการ ไม่ใช่การคาดการณ์ยอดขาย'));
    }
    function plansSection(d) {
      const monthly = obj(d.monthly); const plans = list(d.plans).map(obj).filter(row => typeof row.plan === 'string');
      if (!plans.length) return section('รายได้ตามแพ็กเกจ', empty('ยังไม่มีข้อมูลรายได้ตามแพ็กเกจ'));
      const members = plans.every(row => num(row.members) != null) ? plans.reduce((sum, row) => sum + row.members, 0) : null;
      const plansNet = num(monthly.plansNetThb);
      const total = h('tr', { class: 'rp-total' }, h('td', {}, 'รวม'), numCell(count(members)), numCell('—'), numCell(baht(monthly.plansGrossThb)),
        numCell(baht(monthly.plansNetThb)), numCell(plansNet != null && plansNet > 0 ? '100%' : '—'));
      return section('รายได้ตามแพ็กเกจ',
        table('รายได้ตามแพ็กเกจ', 'rp-plans', [['แพ็กเกจ'], ['สมาชิกที่จ่าย', true], ['ราคาอ้างอิง', true], ['ก่อนหัก', true], ['หลังหัก', true], ['สัดส่วน', true]],
          plans.map(row => h('tr', {}, h('td', {}, planLabel(row.plan)), numCell(count(row.members)), numCell(baht(row.priceThb)), numCell(baht(row.grossThb)),
            numCell(baht(row.netThb)), numCell(percent(row.sharePercent)))), total),
        line('ราคาอ้างอิงเป็นราคาต่อเดือนของประเทศไทยรวม VAT · ก่อนหัก คือก่อนหัก VAT และค่าธรรมเนียมร้านค้า'));
    }
    function extraSetsSection(d) {
      const sets = obj(d.extraSets);
      return section('ชุดบัญชีเสริม',
        line(`สมาชิกที่ซื้อ ${count(sets.members)} คน · รวม ${count(sets.sets)} ชุด`),
        line(`รายได้ต่อเดือน ${baht(sets.grossThb)} ก่อนหัก · ${baht(sets.netThb)} หลังหัก`),
        line(`มีปัญหาการชำระเงิน (ยังไม่นับเป็นรายได้): ${count(sets.billingIssue)} คน`),
        line(`ปิดการต่ออายุไว้: ${count(sets.notRenewing)} คน`),
        line(`หมดอายุใน 30 วันที่ผ่านมา: ${count(sets.expired30Days)} คน`));
    }
    function dueSection(d) {
      const due = obj(d.dueSoon); const rows = memberRows(due.list);
      return section('รอบบิลที่จะถึง',
        line(`ใน 7 วัน ${count(due.members7Days)} คน รวม ${baht(due.grossThb7Days)} (ก่อนหัก)`),
        line(`ใน 30 วัน ${count(due.members30Days)} คน รวม ${baht(due.grossThb30Days)} (ก่อนหัก)`),
        rows.length ? table('รอบบิลที่จะถึงใน 7 วัน', 'rp-due', [['สมาชิก'], ['แพ็กเกจ'], ['วันที่สิทธิ์รอบนี้สิ้นสุด']],
          rows.map(row => h('tr', {}, memberCell(row), h('td', {}, planLabel(row.plan)), h('td', { class: 'rp-nowrap' }, time(row.at)))))
          : empty('ไม่มีรอบบิลที่จะถึงใน 7 วัน'));
    }
    function lapsedSection(d) {
      const lapsed = obj(d.lapsed); const rows = memberRows(lapsed.list);
      return section('แพ็กเกจที่สิ้นสุดใน 30 วันที่ผ่านมา และยังไม่กลับมาจ่าย',
        line(`${count(lapsed.members30Days)} คน · รายได้ที่หายไปประมาณ ${baht(lapsed.grossThb30Days)} ต่อเดือน (ก่อนหัก)`),
        rows.length ? table('แพ็กเกจที่สิ้นสุดและยังไม่กลับมาจ่าย', 'rp-lapsed', [['สมาชิก'], ['แพ็กเกจ'], ['วันที่สิ้นสุด']],
          rows.map(row => h('tr', {}, memberCell(row), h('td', {}, planLabel(row.plan)), h('td', { class: 'rp-nowrap' }, time(row.at)))))
          : empty('ไม่มีแพ็กเกจที่สิ้นสุดใน 30 วันที่ผ่านมาโดยยังไม่กลับมาจ่าย'));
    }
    function trialsSection(d) {
      const trials = obj(d.trials); const byPlan = obj(trials.activeByPlan);
      return section('สิทธิ์ทดลอง',
        line(`ใช้สิทธิ์ทดลองอยู่ตอนนี้ ${count(trials.activeNow)} คน (${PLANS.map(plan => `${PLAN_LABELS[plan]} ${count(byPlan[plan])}`).join(' · ')})`),
        line(`ในจำนวนนี้มีแพ็กเกจที่ซื้อเองอยู่แล้ว ${count(trials.activeNowPaying)} คน`),
        line(`สิทธิ์ทดลองสิ้นสุดใน 30 วันที่ผ่านมา ${count(trials.ended30Days)} คน · ตอนนี้จ่ายเงินอยู่ ${count(trials.ended30DaysPaying)} คน (${percent(trials.conversion30DaysPercent)})`),
        line(`สิทธิ์ทดลองที่สิ้นสุดแล้วทั้งหมด ${count(trials.endedEver)} คน · ตอนนี้จ่ายเงินอยู่ ${count(trials.endedEverPaying)} คน (${percent(trials.conversionEverPercent)})`));
    }
    function reportView(d) {
      return [
        d.settingsSaved === false ? h('p', { class: 'notice rp-warning' }, 'ยังใช้ราคาและอัตราเริ่มต้น ตั้งค่าจริงได้ที่หน้า "ต้นทุนและกำไร"') : null,
        summary(d), plansSection(d), extraSetsSection(d), dueSection(d), lapsedSection(d), trialsSection(d),
        h('div', { class: 'rp-notes' }, list(d.notes).filter(note => typeof note === 'string' && note).map(note => h('p', { class: 'notice' }, note)))
      ];
    }

    return {
      async load({ signal }) {
        let result;
        try { result = await ctx.api('revenue/report', {}, { signal }); } catch (failure) { throw pageError(failure); }
        if (signal?.aborted) return;
        data = obj(result);
      },
      render() {
        return h('div', { class: 'rp rp-revenue' },
          data ? reportView(data) : ctx.busy() ? h('div', { class: 'empty', role: 'status' }, 'กำลังโหลดข้อมูล…') : null);
      },
      asOf: () => validTime(data?.asOf) ? data.asOf : null
    };
  }

  (globalThis.PostDeeAdminPages ??= []).push({
    id: 'revenue', name: 'รายได้', after: 'costs', ownerOnly: true, messages,
    // A banknote with a coin in the middle.
    iconPath: 'M3 6h18v12H3zM12 9.5a2.5 2.5 0 1 0 0 5 2.5 2.5 0 0 0 0-5M6 9v.01M18 15v.01',
    create
  });
})();
