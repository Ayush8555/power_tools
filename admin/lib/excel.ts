'use client';
/** Excel download / upload in the browser (exceljs loaded only when needed). */
type ExcelJSModule = typeof import('exceljs');
// The prebuilt browser bundle of exceljs: its Node-only dependencies (unzipper, archiver) never reach any bundle.
async function excel(): Promise<ExcelJSModule> {
  const m = (await import('exceljs/dist/exceljs.min.js')) as { default?: unknown };
  return (m.default ?? m) as ExcelJSModule;
}
export async function downloadXlsx(name: string, sheets: { title: string; header: string[]; rows: (string | number | null)[][] }[]) {
  const ExcelJS = await excel();
  const wb = new ExcelJS.Workbook();
  for (const s of sheets) {
    const ws = wb.addWorksheet(s.title.slice(0, 31));
    ws.addRow(s.header);
    ws.getRow(1).font = { bold: true };
    s.rows.forEach((r) => ws.addRow(r));
    ws.columns.forEach((c, i) => { c.width = Math.min(48, Math.max(10, ...[s.header[i], ...s.rows.map((r) => r[i])].map((v) => String(v ?? '').length + 2))); });
    ws.views = [{ state: 'frozen', ySplit: 1 }];
  }
  const buf = await wb.xlsx.writeBuffer();
  saveBlob(new Blob([buf], { type: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' }), name.endsWith('.xlsx') ? name : name + '.xlsx');
}

/** First sheet as objects keyed by the header text (trimmed, lower-case). */
export async function readXlsx(file: File): Promise<Record<string, string>[]> {
  const ExcelJS = await excel();
  const wb = new ExcelJS.Workbook();
  if (file.name.toLowerCase().endsWith('.csv')) {
    return parseCsv(await file.text());
  }
  await wb.xlsx.load(await file.arrayBuffer());
  const ws = wb.worksheets[0];
  if (!ws) return [];
  const head: string[] = [];
  ws.getRow(1).eachCell((c, i) => { head[i] = String(c.text ?? '').trim().toLowerCase(); });
  const out: Record<string, string>[] = [];
  ws.eachRow((row, n) => {
    if (n === 1) return;
    const o: Record<string, string> = {};
    row.eachCell({ includeEmpty: false }, (c, i) => { if (head[i]) o[head[i]] = String(c.text ?? '').trim(); });
    if (Object.keys(o).length) out.push(o);
  });
  return out;
}

export function parseCsv(text: string): Record<string, string>[] {
  const rows: string[][] = []; let cur: string[] = []; let f = ''; let q = false;
  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    if (q) { if (ch === '"') { if (text[i + 1] === '"') { f += '"'; i++; } else q = false; } else f += ch; continue; }
    if (ch === '"') q = true; else if (ch === ',') { cur.push(f); f = ''; }
    else if (ch === '\n' || ch === '\r') { if (ch === '\r' && text[i + 1] === '\n') i++; cur.push(f); rows.push(cur); cur = []; f = ''; }
    else f += ch;
  }
  if (f || cur.length) { cur.push(f); rows.push(cur); }
  const head = (rows.shift() ?? []).map((h) => h.trim().toLowerCase());
  return rows.filter((r) => r.some((x) => x.trim())).map((r) => Object.fromEntries(head.map((h, i) => [h, (r[i] ?? '').trim()])));
}

export function downloadCsv(name: string, header: string[], rows: (string | number | null)[][]) {
  const text = '\ufeff' + [header, ...rows].map((r) => r.map(csvCell).join(',')).join('\n');
  saveBlob(new Blob([text], { type: 'text/csv;charset=utf-8' }), name.endsWith('.csv') ? name : name + '.csv');
}

export function saveBlob(b: Blob, name: string) {
  const a = document.createElement('a');
  a.href = URL.createObjectURL(b); a.download = name; a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 4000);
}

/** One CSV cell. Text that Excel / Sheets would run as a formula (=, +, -, @, tab, CR) gets a leading quote; numbers stay numbers. */
export function csvCell(v: unknown): string {
  let s = String(v ?? '');
  if (typeof v === 'string' && /^[=+\-@\t\r]/.test(s)) s = "'" + s;
  return /[",\n\r]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
}
