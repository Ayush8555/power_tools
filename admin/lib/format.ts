import type { Locale } from '@/i18n/config';

const intlLocale = (l: string) => (l === 'hi' ? 'hi-IN-u-nu-latn' : l === 'te' ? 'te-IN-u-nu-latn' : 'en-IN');

/** ₹1,23,456 — Indian grouping, digits 0-9 in every language. */
export function inr(v: number | string | null | undefined, decimals = true) {
  const n = Number(v ?? 0);
  const whole = Number.isInteger(n) || !decimals;
  return '₹' + n.toLocaleString('en-IN', { minimumFractionDigits: whole ? 0 : 2, maximumFractionDigits: whole ? 0 : 2 });
}
export const num = (v: number | string | null | undefined) => Number(v ?? 0).toLocaleString('en-IN');

export function dateTime(v: string | Date | null | undefined, l: Locale | string = 'en') {
  if (!v) return '—';
  const d = new Date(v);
  return d.toLocaleString(intlLocale(l), { day: 'numeric', month: 'short', year: 'numeric', hour: 'numeric', minute: '2-digit', hour12: true, timeZone: 'Asia/Kolkata' });
}
export function date(v: string | Date | null | undefined, l: Locale | string = 'en') {
  if (!v) return '—';
  return new Date(v).toLocaleDateString(intlLocale(l), { day: 'numeric', month: 'short', year: 'numeric', timeZone: 'Asia/Kolkata' });
}
/** yyyy-mm-dd in India time, for <input type=date>. */
export function isoDay(d = new Date()) {
  return new Date(d.getTime() + 5.5 * 3600e3).toISOString().slice(0, 10);
}

const ones = ['', 'One', 'Two', 'Three', 'Four', 'Five', 'Six', 'Seven', 'Eight', 'Nine', 'Ten', 'Eleven', 'Twelve', 'Thirteen',
  'Fourteen', 'Fifteen', 'Sixteen', 'Seventeen', 'Eighteen', 'Nineteen'];
const tens = ['', '', 'Twenty', 'Thirty', 'Forty', 'Fifty', 'Sixty', 'Seventy', 'Eighty', 'Ninety'];
function two(n: number) { return n < 20 ? ones[n] : tens[Math.floor(n / 10)] + (n % 10 ? ' ' + ones[n % 10] : ''); }
function three(n: number) { return (n >= 100 ? ones[Math.floor(n / 100)] + ' Hundred' + (n % 100 ? ' ' : '') : '') + (n % 100 ? two(n % 100) : ''); }
function indian(n: number): string {
  if (n === 0) return 'Zero';
  const parts: string[] = [];
  const crore = Math.floor(n / 1e7); n %= 1e7;
  const lakh = Math.floor(n / 1e5); n %= 1e5;
  const thousand = Math.floor(n / 1e3); n %= 1e3;
  if (crore) parts.push(indian(crore) + ' Crore');
  if (lakh) parts.push(two(lakh) + ' Lakh');
  if (thousand) parts.push(two(thousand) + ' Thousand');
  if (n) parts.push(three(n));
  return parts.join(' ');
}
/** "Rupees Twelve Thousand Five Hundred and Fifty Paise Only" (challan). */
export function amountInWords(v: number) {
  const r = Math.floor(v); const p = Math.round((v - r) * 100);
  return 'Rupees ' + indian(r) + (p ? ' and ' + two(p) + ' Paise' : '') + ' Only';
}

/** Name in the chosen language, English when empty (PRD 4.1). */
export function pick(row: Record<string, unknown> | null | undefined, base: string, l: Locale | string) {
  if (!row) return '';
  const suf = l === 'hi-Latn' ? 'hil' : l;
  return (row[`${base}_${suf}`] as string) || (row[`${base}_en`] as string) || '';
}

export const telLink = (p?: string | null) => (p ? `tel:${p.replace(/[^\d+]/g, '')}` : undefined);
export function waLink(p?: string | null, text?: string) {
  if (!p) return undefined;
  let d = p.replace(/\D/g, '');
  if (d.length === 10) d = '91' + d;
  return `https://wa.me/${d}${text ? '?text=' + encodeURIComponent(text) : ''}`;
}

/** Date range for the dashboard / report filters. */
export type Period = 'today' | 'week' | 'month' | 'year' | 'custom';
export function rangeFor(p: Period, from?: string, to?: string): [Date, Date] {
  const now = new Date();
  const ist = new Date(now.getTime() + 5.5 * 3600e3);
  const startOfDay = (y: number, m: number, d: number) => new Date(Date.UTC(y, m, d) - 5.5 * 3600e3);
  const y = ist.getUTCFullYear(), m = ist.getUTCMonth(), d = ist.getUTCDate();
  const end = startOfDay(y, m, d + 1);
  if (p === 'today') return [startOfDay(y, m, d), end];
  if (p === 'week') { const dow = (ist.getUTCDay() + 6) % 7; return [startOfDay(y, m, d - dow), end]; }
  if (p === 'month') return [startOfDay(y, m, 1), end];
  if (p === 'year') return [startOfDay(y, 0, 1), end];
  const f = from ? new Date(from + 'T00:00:00+05:30') : startOfDay(y, m, 1);
  const t = to ? new Date(new Date(to + 'T00:00:00+05:30').getTime() + 864e5) : end;
  return [f, t];
}
