// Admin page "การเติบโต" (owners and viewers): are people coming, staying, posting and
// paying. Counts only, no money. Daily bars are plain DOM (one hue, height = value /
// peak) with the full numbers in a table for screen readers. Read only: the only
// request is the report itself. Registered through the PostDeeAdminPages registry
// (see admin.js); it must stay valid as a classic script, so no import/export.
(() => {
  const messages = {
    ADMIN_GROWTH_UNAVAILABLE: 'ยังโหลดข้อมูลการเติบโตไม่ได้ กรุณาลองใหม่'
  };
  // The core text for this code talks about filters and dates, so the page uses its own.
  const ownMessages = {
    ADMIN_FILTER_INVALID: 'เลือกช่วงเวลานี้ไม่ได้ เลือกจากรายการแล้วลองอีกครั้ง'
  };
  const coreMessageKept = new Set(['ADMIN_ACCESS_DENIED']);
  const SERIES = [
    { key: 'signups', label: 'สมัครใหม่', unit: 'คน' },
    { key: 'posts', label: 'โพสต์ที่สร้าง', unit: 'โพสต์' },
    { key: 'deliveries', label: 'โพสต์ที่ส่งถึงช่องทาง', unit: 'โพสต์' },
    { key: 'captions', label: 'เครดิต AI แคปชันที่ใช้', unit: 'เครดิต' }
  ];
  const STEP_LABELS = { signedUp: 'สมัครสมาชิก', ageConfirmed: 'ยืนยันอายุ', connected: 'เชื่อมช่องทางอย่างน้อย 1 ช่อง', posted: 'สร้างโพสต์แล้ว',
    delivered: 'มีโพสต์ส่งถึงช่องทาง', paying: 'จ่ายเงินอยู่ตอนนี้' };
  const PLAN_ROWS = [['BASIC', 'ฟรี'], ['STARTER', 'Starter'], ['PRO', 'Pro'], ['BUSINESS', 'Business']];
  const PLATFORM_LABELS = { TIKTOK: 'TikTok', YOUTUBE_SHORTS: 'YouTube Shorts', INSTAGRAM_REELS: 'Instagram Reels', FACEBOOK_REELS: 'Facebook Reels', THREADS: 'Threads',
    INSTAGRAM_PERSONAL: 'IG ส่วนตัว (แจ้งเตือน)', FACEBOOK_PROFILE: 'FB โปรไฟล์ส่วนตัว (แจ้งเตือน)', FACEBOOK_GROUP: 'FB กลุ่ม (แจ้งเตือน)' };
  const DEVICE_LABELS = { android: 'Android', ios: 'iPhone / iPad', web: 'เว็บ' };
  const LANGUAGE_LABELS = { th: 'ไทย', en: 'อังกฤษ', vi: 'เวียดนาม', tl: 'ฟิลิปปินส์', fil: 'ฟิลิปปินส์', ja: 'ญี่ปุ่น' };
  const DAY = /^\d{4}-\d{2}-\d{2}$/;

  const fmtCount = new Intl.NumberFormat('th-TH');
  const fmtPercent = new Intl.NumberFormat('th-TH', { maximumFractionDigits: 1 });
  const fmtShortDay = new Intl.DateTimeFormat('th-TH', { day: 'numeric', month: 'short', timeZone: 'UTC' });
  const fmtDay = new Intl.DateTimeFormat('th-TH', { day: 'numeric', month: 'short', year: 'numeric', timeZone: 'UTC' });

  const num = value => typeof value === 'number' && Number.isFinite(value) ? value : null;
  const obj = value => value && typeof value === 'object' && !Array.isArray(value) ? value : {};
  const list = value => Array.isArray(value) ? value : [];
  const count = value => { const n = num(value); return n == null ? '—' : fmtCount.format(n); };
  const percent = value => { const n = num(value); return n == null ? '—' : `${fmtPercent.format(n)}%`; };
  const signedPercent = value => { const n = num(value); return n == null ? '' : `${n > 0 ? '+' : n < 0 ? '-' : ''}${fmtPercent.format(Math.abs(n))}%`; };
  const countWithPercent = (value, share) => num(share) == null ? count(value) : `${count(value)} (${percent(share)})`;
  const validDay = value => typeof value === 'string' && DAY.test(value) && Number.isFinite(Date.parse(`${value}T00:00:00Z`));
  const shortDay = value => validDay(value) ? fmtShortDay.format(new Date(`${value}T00:00:00Z`)) : '—';
  const longDay = value => validDay(value) ? fmtDay.format(new Date(`${value}T00:00:00Z`)) : '—';
  const validTime = value => typeof value === 'string' && Number.isFinite(Date.parse(value));
  const platformLabel = value => PLATFORM_LABELS[value] ?? 'ช่องทางอื่น';
  const deviceLabel = value => typeof value !== 'string' || !value.trim() ? 'ไม่ระบุ' : DEVICE_LABELS[value.trim().toLowerCase()] ?? 'อุปกรณ์อื่น';
  const languageLabel = value => typeof value !== 'string' || !value.trim() ? 'ไม่ระบุ' : LANGUAGE_LABELS[value.trim().toLowerCase()] ?? 'ภาษาอื่น';
  const pageError = failure => { const code = typeof failure?.code === 'string' ? failure.code : '';
    if (!code || coreMessageKept.has(code)) return failure;
    const mapped = new Error(messages[code] ?? ownMessages[code] ?? messages.ADMIN_GROWTH_UNAVAILABLE); mapped.status = failure.status; mapped.code = code; return mapped; };
  // Moves focus after a rerender; a test DOM without focus support must not break the page.
  const focusOn = key => { try { globalThis.document?.querySelector?.(`[data-focus=${key}]`)?.focus?.(); } catch { /* focus is best effort */ } };
  // Bar heights go through the CSS object model: the console's style policy blocks style attributes.
  const setHeight = (element, ratio) => { const value = `${Math.round(ratio * 1000) / 10}%`;
    element.setAttribute('data-height', value);
    try { element.style?.setProperty?.('height', value); } catch { /* a test DOM has no style object */ } };

  function create(ctx) {
    const { h, fieldSelect } = ctx;
    let data = null; let days = 30;

    const table = (caption, className, head, rows) => h('div', { class: 'table-wrap', tabindex: 0, 'aria-label': `ตาราง${caption} เลื่อนแนวนอนได้` },
      h('table', { class: `rp-table ${className}` }, h('thead', {}, head), h('tbody', {}, rows)));
    const headRow = columns => h('tr', {}, columns.map(([label, numeric]) => h('th', { scope: 'col', class: numeric ? 'num' : null }, label)));
    const numCell = text => h('td', { class: 'num' }, text);
    const card = (label, value, sub) => h('div', { class: 'summary-item' },
      h('div', { class: 'muted' }, label), h('div', { class: 'summary-value' }, value), sub == null ? null : h('div', { class: 'muted rp-sub' }, sub));
    const section = (title, ...children) => h('section', { class: 'rp-section' }, h('h2', {}, title), children);
    const empty = text => h('p', { class: 'notice' }, text);
    const seriesRows = d => list(d.series).map(obj).filter(row => validDay(row.day));

    function controls() {
      const period = fieldSelect('ช่วงเวลา', [['30', '30 วันล่าสุด'], ['90', '90 วันล่าสุด']], String(days), value => {
        days = value === '90' ? 90 : 30;
        const loading = ctx.reload(); focusOn('growth-days');
        void Promise.resolve(loading).then(() => {
          const active = globalThis.document?.activeElement;
          if (!active || active === globalThis.document?.body || active.getAttribute?.('data-focus') === 'growth-days') focusOn('growth-days');
        });
      });
      period.querySelector('select').setAttribute('data-focus', 'growth-days');
      return h('div', { class: 'filters rp-controls' }, period);
    }
    function comparison(change, share, before) {
      const n = num(change); if (n == null) return '—';
      const shown = signedPercent(share);
      if (n === 0) return `เท่ากับ ${before}`;
      return `${n > 0 ? 'มากกว่า' : 'น้อยกว่า'} ${before} ${count(Math.abs(n))} คน${shown ? ` (${shown})` : ''}`;
    }
    function summary(d) {
      const totals = obj(d.totals); const signups = obj(d.signups); const active = obj(d.active);
      return h('div', { class: 'summary rp-summary' },
        card('สมาชิกทั้งหมด', count(totals.signedUp)),
        card('สมัครใหม่ 7 วันล่าสุด', count(signups.last7), comparison(signups.change7, signups.change7Percent, '7 วันก่อนหน้า')),
        card('สมัครใหม่ 30 วันล่าสุด', count(signups.last30), comparison(signups.change30, signups.change30Percent, '30 วันก่อนหน้า')),
        card('ใช้งานใน 7 วันล่าสุด', count(active.last7Days), `${percent(active.last7DaysPercent)} ของสมาชิกทั้งหมด · ใน 24 ชั่วโมงล่าสุด ${count(active.last24Hours)} คน`),
        card('ใช้งานใน 30 วันล่าสุด', count(active.last30Days), `${percent(active.last30DaysPercent)} ของสมาชิกทั้งหมด · นับได้จากสมาชิก ${count(active.tracked)} คนที่ระบบเคยจด`),
        card('สมาชิกที่จ่ายเงินอยู่', count(totals.paying), `ใช้สิทธิ์ทดลองอยู่อีก ${count(totals.onTrial)} คน`));
    }
    // One strip per series: bars share the width, height = value / peak, a zero day keeps its slot.
    function strip(series, rows, totalValue, peakValue) {
      const values = rows.map(row => Math.max(0, num(row[series.key]) ?? 0));
      const peak = num(peakValue) != null && peakValue > 0 ? peakValue : Math.max(0, ...values);
      const totalText = count(totalValue); const peakText = count(num(peakValue) ?? (values.length ? peak : null));
      const lastIndex = rows.length - 1;
      const slots = rows.map((row, index) => {
        const value = values[index]; const partial = index === lastIndex;
        const title = `${longDay(row.day)}: ${count(num(row[series.key]))} ${series.unit}${partial ? ' (วันล่าสุด ยังไม่ครบวัน)' : ''}`;
        let bar = null;
        if (value > 0 && peak > 0) { bar = h('div', { class: partial ? 'rp-bar rp-bar-partial' : 'rp-bar', title }); setHeight(bar, Math.min(1, value / peak)); }
        return h('div', { class: 'rp-slot', title }, bar);
      });
      return h('div', { class: 'rp-trend' },
        h('h3', {}, series.label),
        h('p', { class: 'rp-trend-figures' }, `รวม ${totalText} ${series.unit} · วันที่มากที่สุด ${peakText} ${series.unit}`),
        rows.length ? [
          h('div', { class: rows.length > 45 ? 'rp-strip rp-strip-dense' : 'rp-strip', role: 'img',
            'aria-label': `${series.label} ${count(rows.length)} วัน รวม ${totalText} ${series.unit} วันที่มากที่สุด ${peakText} ${series.unit} ตัวเลขรายวันอยู่ในตารางด้านล่าง` }, slots),
          h('div', { class: 'rp-strip-axis', 'aria-hidden': 'true' }, h('span', {}, shortDay(rows[0].day)), h('span', {}, shortDay(rows[lastIndex].day)))
        ] : empty('ยังไม่มีข้อมูลรายวัน'));
    }
    function trendSection(d) {
      const rows = seriesRows(d); const totals = obj(d.seriesTotals); const peaks = obj(d.seriesPeaks);
      const daily = rows.map((row, index) => ({ row, partial: index === rows.length - 1 })).reverse();
      return section('แนวโน้มรายวัน',
        h('div', { class: 'rp-trends' }, SERIES.map(series => strip(series, rows, totals[series.key], peaks[series.key]))),
        rows.length ? h('details', { class: 'rp-daily' }, h('summary', {}, 'ดูตัวเลขรายวัน'),
          table('ตัวเลขรายวัน', 'rp-days', headRow([['วันที่ (UTC)'], ...SERIES.map(series => [series.label, true])]),
            daily.map(({ row, partial }) => h('tr', {}, h('td', { class: 'rp-nowrap' }, longDay(row.day), partial ? h('div', { class: 'muted' }, 'ยังไม่ครบวัน') : null),
              SERIES.map(series => numCell(count(row[series.key]))))))) : null);
    }
    function funnelSection(d) {
      const steps = list(d.funnel).map(obj).filter(row => typeof row.step === 'string');
      const head = [
        h('tr', {}, h('th', { scope: 'col', rowspan: 2 }, 'ขั้นตอน'), h('th', { scope: 'colgroup', colspan: 2, class: 'rp-group' }, 'สมัครในช่วงที่เลือก'),
          h('th', { scope: 'colgroup', colspan: 2, class: 'rp-group' }, 'สมาชิกทั้งหมด')),
        h('tr', {}, h('th', { scope: 'col', class: 'num' }, 'คน'), h('th', { scope: 'col', class: 'num' }, 'สัดส่วน'),
          h('th', { scope: 'col', class: 'num' }, 'คน'), h('th', { scope: 'col', class: 'num' }, 'สัดส่วน'))
      ];
      return section('การเริ่มใช้งาน',
        steps.length ? table('การเริ่มใช้งาน', 'rp-funnel', head, steps.map(row => h('tr', {}, h('td', {}, STEP_LABELS[row.step] ?? 'ขั้นตอนอื่น'),
          numCell(count(row.cohort)), numCell(percent(row.cohortPercent)), numCell(count(row.all)), numCell(percent(row.allPercent)))))
          : empty('ยังไม่มีข้อมูลการเริ่มใช้งาน'));
    }
    function weeksSection(d) {
      const weeks = list(d.weeks).map(obj);
      return section('สมาชิกตามสัปดาห์ที่สมัคร',
        weeks.length ? table('สมาชิกตามสัปดาห์ที่สมัคร', 'rp-weeks', headRow([['สัปดาห์ที่เริ่มวันจันทร์ (UTC)'], ['สมัคร', true], ['ยังใช้งานใน 7 วันล่าสุด', true], ['เคยโพสต์', true], ['จ่ายเงินอยู่', true]]),
          weeks.map(row => h('tr', {}, h('td', { class: 'rp-nowrap' }, longDay(row.weekStart)), numCell(count(row.signedUp)),
            numCell(countWithPercent(row.activeLast7Days, row.activePercent)), numCell(countWithPercent(row.posted, row.postedPercent)), numCell(countWithPercent(row.paying, row.payingPercent)))))
          : empty('ยังไม่มีข้อมูลรายสัปดาห์'));
    }
    const small = (title, columns, rows, emptyText) => h('div', { class: 'rp-mix-item' }, h('h3', {}, title),
      rows.length ? table(title, 'rp-small', headRow(columns), rows) : empty(emptyText));
    function mixSection(d) {
      const plans = obj(d.plans);
      const channels = list(d.channels).map(obj); const devices = list(d.devices).map(obj); const languages = list(d.languages).map(obj);
      return section('ส่วนผสม',
        h('div', { class: 'rp-mix' },
          small('แพ็กเกจ', [['แพ็กเกจ'], ['สมาชิก', true]], PLAN_ROWS.map(([id, label]) => h('tr', {}, h('td', {}, label), numCell(count(plans[id])))), ''),
          small('ช่องทางที่เชื่อม', [['ช่องทาง'], ['การเชื่อม', true], ['สมาชิก', true]],
            channels.map(row => h('tr', {}, h('td', {}, platformLabel(row.platform)), numCell(count(row.connections)), numCell(count(row.members)))), 'ยังไม่มีการเชื่อมช่องทาง'),
          small('อุปกรณ์', [['อุปกรณ์'], ['สมาชิก', true]],
            devices.map(row => h('tr', {}, h('td', {}, deviceLabel(row.platform)), numCell(count(row.members)))), 'ยังไม่มีสมาชิกที่เปิดรับการแจ้งเตือน'),
          small('ภาษาของแอป', [['ภาษา'], ['สมาชิก', true]],
            languages.map(row => h('tr', {}, h('td', {}, languageLabel(row.language)), numCell(count(row.members)))), 'ยังไม่มีสมาชิกที่เปิดรับการแจ้งเตือน')),
        h('p', { class: 'rp-text' }, `สมาชิกที่เปิดรับการแจ้งเตือนในแอป ${count(d.membersWithDevice)} คน`));
    }
    function reportView(d) {
      return [
        summary(d), trendSection(d), funnelSection(d), weeksSection(d), mixSection(d),
        h('div', { class: 'rp-notes' }, list(d.notes).filter(note => typeof note === 'string' && note).map(note => h('p', { class: 'notice' }, note)))
      ];
    }

    return {
      async load({ signal }) {
        let result;
        try { result = await ctx.api('growth/report', { days }, { signal }); } catch (failure) { throw pageError(failure); }
        if (signal?.aborted) return;
        data = obj(result);
      },
      render() {
        return h('div', { class: 'rp rp-growth' }, controls(),
          data ? reportView(data) : ctx.busy() ? h('div', { class: 'empty', role: 'status' }, 'กำลังโหลดข้อมูล…') : null);
      },
      asOf: () => validTime(data?.asOf) ? data.asOf : null
    };
  }

  (globalThis.PostDeeAdminPages ??= []).push({
    id: 'growth', name: 'การเติบโต', after: 'health', messages,
    // A line rising to the top right with an arrow head.
    iconPath: 'M3 17l6-6 4 4 8-8M15 7h6v6',
    create
  });
})();
