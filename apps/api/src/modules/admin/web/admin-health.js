// Admin page "ตรวจสุขภาพระบบ" (owners and viewers): one place that says in plain Thai
// whether anything is stuck or failing right now, read only from PostDee's own
// records. The server decides each check's level and wording; this page only sorts
// and shows them (status is text and colour, no icons). Registered through the
// PostDeeAdminPages registry (see admin.js); it must stay a classic script.
(() => {
  const messages = {
    ADMIN_HEALTH_UNAVAILABLE: 'ยังโหลดข้อมูลสุขภาพระบบไม่ได้ กรุณาลองใหม่'
  };
  // The core text for this code talks about filters and dates, so the page uses its own.
  const ownMessages = {
    ADMIN_FILTER_INVALID: 'คำขอตรวจสุขภาพระบบไม่ถูกต้อง กรุณาโหลดหน้านี้ใหม่'
  };
  const coreMessageKept = new Set(['ADMIN_ACCESS_DENIED']);
  const LEVELS = { PROBLEM: { rank: 0, label: 'มีปัญหา', css: 'problem' }, WATCH: { rank: 1, label: 'ควรดู', css: 'watch' }, OK: { rank: 2, label: 'ปกติ', css: 'ok' } };
  const PLATFORM_LABELS = { ALL: 'ทุกช่องทาง', TIKTOK: 'TikTok', YOUTUBE_SHORTS: 'YouTube Shorts', INSTAGRAM_REELS: 'Instagram Reels', FACEBOOK_REELS: 'Facebook Reels', THREADS: 'Threads' };

  const fmtCount = new Intl.NumberFormat('th-TH');
  const fmtPercent = new Intl.NumberFormat('th-TH', { maximumFractionDigits: 1 });

  const num = value => typeof value === 'number' && Number.isFinite(value) ? value : null;
  const obj = value => value && typeof value === 'object' && !Array.isArray(value) ? value : {};
  const list = value => Array.isArray(value) ? value : [];
  const str = value => typeof value === 'string' ? value : '';
  const count = value => { const n = num(value); return n == null ? '—' : fmtCount.format(n); };
  const percent = value => { const n = num(value); return n == null ? '—' : `${fmtPercent.format(n)}%`; };
  // An unknown or missing level is shown as "ควรดู", never as "ปกติ".
  const levelOf = value => value === 'OK' || value === 'PROBLEM' ? value : 'WATCH';
  const platformLabel = value => PLATFORM_LABELS[value] ?? 'ช่องทางอื่น';
  const validTime = value => typeof value === 'string' && Number.isFinite(Date.parse(value));
  const pageError = failure => { const code = typeof failure?.code === 'string' ? failure.code : '';
    if (!code || coreMessageKept.has(code)) return failure;
    const mapped = new Error(messages[code] ?? ownMessages[code] ?? messages.ADMIN_HEALTH_UNAVAILABLE); mapped.status = failure.status; mapped.code = code; return mapped; };

  function create(ctx) {
    const { h, button } = ctx;
    let data = null;

    const time = value => validTime(value) ? ctx.when(value) : null;
    const section = (title, ...children) => h('section', { class: 'rp-section' }, h('h2', {}, title), children);
    const empty = text => h('p', { class: 'notice' }, text);
    const numCell = text => h('td', { class: 'num' }, text);
    const chip = level => h('span', { class: `rp-chip rp-level-${LEVELS[level].css}` }, LEVELS[level].label);

    function headline(d, checks) {
      const overall = obj(d.overall);
      let watch = num(overall.watch); let problem = num(overall.problem);
      if (watch == null || problem == null) {
        if (!checks.length) return h('p', { class: 'rp-headline rp-level-watch', role: 'status' }, 'ยังไม่มีผลการตรวจ');
        watch = checks.filter(check => check.level === 'WATCH').length; problem = checks.filter(check => check.level === 'PROBLEM').length;
      }
      const level = problem > 0 ? 'PROBLEM' : watch > 0 ? 'WATCH' : 'OK';
      const text = problem > 0 && watch > 0 ? `มีปัญหา ${count(problem)} เรื่อง และควรดูอีก ${count(watch)} เรื่อง`
        : problem > 0 ? `มีปัญหา ${count(problem)} เรื่อง` : watch > 0 ? `มี ${count(watch)} เรื่องที่ควรดู` : 'ทุกอย่างปกติ';
      return h('p', { class: `rp-headline rp-level-${LEVELS[level].css}`, role: 'status' }, text);
    }
    function item(raw) {
      const row = obj(raw); const userId = str(row.userId); const email = str(row.email); const at = time(row.at);
      return h('li', {}, h('span', {}, str(row.text) || '—'), at ? h('span', { class: 'muted' }, at) : null,
        userId ? button(email || 'ดูข้อมูลสมาชิก', () => ctx.openMember({ id: userId, email }), 'text rp-member') : null);
    }
    function checkView(check) {
      const items = list(check.items);
      return h('article', { class: `rp-check rp-check-${LEVELS[check.level].css}` },
        h('div', { class: 'rp-check-head' }, h('h3', {}, str(check.title) || '—'), chip(check.level)),
        h('p', { class: 'rp-check-value' }, str(check.value) || '—'),
        str(check.detail) ? h('p', { class: 'rp-text' }, check.detail) : null,
        items.length ? h('details', { open: check.level !== 'OK' }, h('summary', {}, `ดูรายการ (${count(items.length)})`), h('ul', { class: 'rp-items' }, items.map(item))) : null);
    }
    function deliveriesSection(d) {
      const rows = list(d.deliveries).map(obj).filter(row => typeof row.platform === 'string');
      const ordered = [...rows.filter(row => row.platform === 'ALL'), ...rows.filter(row => row.platform !== 'ALL')];
      const head = [
        h('tr', {}, h('th', { scope: 'col', rowspan: 2 }, 'ช่องทาง'), h('th', { scope: 'colgroup', colspan: 3, class: 'rp-group' }, '24 ชั่วโมง'),
          h('th', { scope: 'colgroup', colspan: 3, class: 'rp-group' }, '7 วัน')),
        h('tr', {}, ['สำเร็จ', 'ไม่สำเร็จ', '% สำเร็จ', 'สำเร็จ', 'ไม่สำเร็จ', '% สำเร็จ'].map(label => h('th', { scope: 'col', class: 'num' }, label)))
      ];
      return section('ผลการส่งตามช่องทาง',
        ordered.length ? h('div', { class: 'table-wrap', tabindex: 0, 'aria-label': 'ตารางผลการส่งตามช่องทาง เลื่อนแนวนอนได้' },
          h('table', { class: 'rp-table rp-deliveries' }, h('thead', {}, head), h('tbody', {}, ordered.map(row => h('tr', { class: row.platform === 'ALL' ? 'rp-total' : null },
            h('td', {}, platformLabel(row.platform)), numCell(count(row.published24h)), numCell(count(row.failed24h)), numCell(percent(row.successPercent24h)),
            numCell(count(row.published7d)), numCell(count(row.failed7d)), numCell(percent(row.successPercent7d)))))))
          : empty('ยังไม่มีผลการส่งใน 7 วันที่ผ่านมา'));
    }
    function reasonsSection(d) {
      const reasons = list(d.failureReasons).map(obj).filter(row => str(row.reason));
      return section('สาเหตุที่ส่งไม่สำเร็จบ่อยที่สุดใน 24 ชั่วโมง',
        reasons.length ? h('ol', { class: 'rp-reasons' }, reasons.map(row => h('li', {}, h('span', {}, row.reason), h('span', { class: 'rp-reason-count' }, `${count(row.count)} ครั้ง`))))
          : empty('ไม่มีการส่งไม่สำเร็จใน 24 ชั่วโมงที่ผ่านมา'),
        d.failureReasonsSampled === true ? empty('นับจาก 500 รายการล่าสุด') : null);
    }
    function infoSection(d) {
      const rows = list(d.info).map(obj).filter(row => str(row.title));
      return section('ข้อมูลอื่น',
        rows.length ? h('div', { class: 'rp-info' }, rows.map(row => { const at = time(row.at);
          return h('div', { class: 'rp-info-row' }, h('h3', {}, row.title), h('p', { class: 'rp-check-value' }, `${str(row.value) || '—'}${at ? ` ${at}` : ''}`),
            str(row.detail) ? h('p', { class: 'rp-text' }, row.detail) : null); }))
          : empty('ยังไม่มีข้อมูลอื่น'));
    }
    function reportView(d) {
      const checks = list(d.checks).map(obj).map((check, index) => ({ ...check, level: levelOf(check.level), index }))
        .sort((a, b) => LEVELS[a.level].rank - LEVELS[b.level].rank || a.index - b.index);
      return [
        headline(d, checks),
        section('รายการตรวจ', checks.length ? h('div', { class: 'rp-checks' }, checks.map(checkView)) : empty('ยังไม่มีผลการตรวจ')),
        deliveriesSection(d), reasonsSection(d), infoSection(d),
        h('div', { class: 'rp-notes' }, list(d.notes).filter(note => typeof note === 'string' && note).map(note => h('p', { class: 'notice' }, note)))
      ];
    }

    return {
      async load({ signal }) {
        let result;
        try { result = await ctx.api('health/report', {}, { signal }); } catch (failure) { throw pageError(failure); }
        if (signal?.aborted) return;
        data = obj(result);
      },
      render() {
        return h('div', { class: 'rp rp-health' },
          data ? reportView(data) : ctx.busy() ? h('div', { class: 'empty', role: 'status' }, 'กำลังโหลดข้อมูล…') : null);
      },
      asOf: () => validTime(data?.asOf) ? data.asOf : null
    };
  }

  (globalThis.PostDeeAdminPages ??= []).push({
    id: 'health', name: 'ตรวจสุขภาพระบบ', after: 'overview', messages,
    // A heartbeat line.
    iconPath: 'M3 12h4l2-5 4 10 2-5h6',
    create
  });
})();
