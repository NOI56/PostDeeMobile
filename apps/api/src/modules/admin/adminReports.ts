export const toCsv = (rows: Record<string, unknown>[]) => {
  const keys = [...new Set(rows.flatMap(row => Object.keys(row)))];
  const cell = (v: unknown) => {
    // Objects are serialized first; what is left is a primitive cell value.
    let s = v == null ? '' : typeof v === 'object' ? JSON.stringify(v) : String(v as string | number | boolean | bigint);
    // eslint-disable-next-line no-control-regex -- neutralizes spreadsheet formulas hidden behind control characters
    if (/^[\s\u0000-\u001f]*[=+\-@]/.test(s) || /^[\t\r\n]/.test(s)) s = `'${s}`;
    return `"${s.replaceAll('"', '""')}"`;
  };
  return '\ufeff' + [keys.map(cell).join(','), ...rows.map(row => keys.map(key => cell(row[key])).join(','))].join('\r\n');
};
