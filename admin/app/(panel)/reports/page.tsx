'use client';
import { useEffect, useMemo, useState } from 'react';
import { useTranslations } from 'next-intl';
import { FileDown, FileSpreadsheet, FileText } from 'lucide-react';
import { sb } from '@/lib/supabase/client';
import { date, dateTime, inr, isoDay, num, rangeFor, type Period } from '@/lib/format';
import { downloadCsv, downloadXlsx, saveBlob } from '@/lib/excel';
import { useToast } from '@/components/toast';
import { PeriodPicker } from '@/components/period';
import { Button, Card, Empty, ErrorBox, Spinner, cx } from '@/components/ui';
import { DEFAULT_SHOP } from '@/lib/shop-name';

const KINDS = ['sales_by_day', 'sales_by_month', 'by_product', 'by_category', 'by_customer', 'by_price_category', 'retail_vs_wholesale',
  'discounts', 'stock_valuation', 'stock_movement', 'challan_register', 'low_stock'] as const;
type Kind = (typeof KINDS)[number];
/** Reports that show stock as it is now; the date range does not apply. */
const NOW_ONLY: Kind[] = ['stock_valuation', 'low_stock'];
const MONEY = new Set(['sale', 'value', 'retail', 'special', 'one_time', 'coupon', 'net_amount']);
const SUM = new Set(['sale', 'value', 'special', 'one_time', 'coupon', 'net_amount', 'orders', 'qty', 'total_qty']);
const DATE = new Set(['day', 'date']); const TIME = new Set(['placed_at', 'at']);
type Row = Record<string, string | number | null>;
/** Column order per report, as the SQL selects them (the database returns JSON objects, whose keys come back sorted). */
const ORDER: Record<Kind, string[]> = {
  sales_by_day: ['day', 'orders', 'sale'], sales_by_month: ['month', 'orders', 'sale'],
  by_product: ['code', 'name', 'qty', 'sale'], by_category: ['category', 'qty', 'sale'],
  by_customer: ['code', 'customer', 'city', 'orders', 'sale'], by_price_category: ['price_category', 'orders', 'sale'],
  retail_vs_wholesale: ['type', 'orders', 'sale'],
  discounts: ['booking_no', 'customer', 'placed_at', 'special', 'one_time', 'reason', 'coupon_code', 'coupon'],
  stock_valuation: ['code', 'name', 'qty', 'retail', 'value'],
  stock_movement: ['at', 'code', 'name', 'qty', 'stock_before', 'stock_after', 'reason', 'supplier', 'bill_no', 'admin'],
  challan_register: ['challan_no', 'date', 'customer', 'total_qty', 'net_amount', 'state'],
  low_stock: ['code', 'name', 'stock', 'alert_level', 'pending_demand'],
};
const CODES = new Set(['code', 'customer_code', 'bill_no', 'challan_no']);

export default function ReportsPage() {
  const t = useTranslations('rep');
  const ts = useTranslations('stock.reasons');
  const toast = useToast();
  const [kind, setKind] = useState<Kind>('sales_by_day');
  const [period, setPeriod] = useState<Period>('month');
  const [from, setFrom] = useState(isoDay(new Date(Date.now() - 30 * 864e5))); const [to, setTo] = useState(isoDay());
  const [rows, setRows] = useState<Row[] | null>(null);
  const [err, setErr] = useState<unknown>(null);
  const [busy, setBusy] = useState<string | null>(null);
  const [range, setRange] = useState<[Date, Date]>(() => rangeFor('month'));

  useEffect(() => {
    let live = true;
    const r = rangeFor(period, from, to); setRange(r); setRows(null); setErr(null);
    sb().rpc('admin_report', { p_kind: kind, p_from: r[0].toISOString(), p_to: r[1].toISOString() }).then(({ data, error }) => {
      if (!live) return; if (error) setErr(error); else setRows((data as Row[]) ?? []);
    });
    return () => { live = false; };
  }, [kind, period, from, to]);

  const cols = useMemo(() => {
    if (!rows?.length) return [];
    const keys = Object.keys(rows[0]); const known = ORDER[kind].filter((c) => keys.includes(c));
    return [...known, ...keys.filter((c) => !known.includes(c))];
  }, [rows, kind]);
  const label = (c: string) => (t.has(`col.${c}`) ? t(`col.${c}`) : c);
  const fmt = (c: string, v: unknown, forFile = false): string => {
    if (v == null || v === '') return '';
    if (c === 'booking_no') return `#${v}`;
    if (CODES.has(c)) return String(v);
    if (MONEY.has(c)) return forFile ? Number(v).toFixed(2) : inr(v as number);
    if (DATE.has(c)) return date(v as string);
    if (TIME.has(c)) return dateTime(v as string);
    if (c === 'reason') return kind === 'stock_movement' && ts.has(String(v)) ? ts(String(v)) : String(v);
    if (typeof v === 'number') return forFile ? String(v) : num(v);
    return String(v);
  };
  const totals = useMemo(() => {
    if (!rows?.length || !cols.some((c) => SUM.has(c))) return null;
    const at = cols.findIndex((c) => !SUM.has(c));
    return cols.map((c, i) => (SUM.has(c) ? rows.reduce((a, r) => a + Number(r[c] ?? 0), 0) : i === at ? 'total' : null));
  }, [rows, cols]);
  const rangeText = NOW_ONLY.includes(kind) ? t('asOfNow', { at: dateTime(new Date()) }) : `${date(range[0])} – ${date(new Date(range[1].getTime() - 1))}`;
  const fileName = `${t(`kind.${kind}`)} ${NOW_ONLY.includes(kind) ? isoDay() : `${isoDay(range[0])} to ${isoDay(new Date(range[1].getTime() - 1))}`}`.replace(/[^\w\- ]+/g, '');

  const out = async (type: 'csv' | 'xlsx' | 'pdf') => {
    if (!rows?.length) return;
    setBusy(type);
    try {
      const header = cols.map(label);
      if (type === 'csv' || type === 'xlsx') {
        const body = rows.map((r) => cols.map((c) => (MONEY.has(c) || (typeof r[c] === 'number' && c !== 'booking_no' && !CODES.has(c)) ? Number(r[c] ?? 0) : fmt(c, r[c], true))));
        if (totals) body.push(totals.map((v, i) => (v === 'total' ? t('total') : v == null ? '' : MONEY.has(cols[i]) ? Number((v as number).toFixed(2)) : v)));
        if (type === 'csv') downloadCsv(`${fileName}.csv`, header, body);
        else await downloadXlsx(`${fileName}.xlsx`, [{ title: t(`kind.${kind}`).slice(0, 30), header, rows: body }]);
      } else {
        const [{ reportPdf }, shop] = await Promise.all([import('@/components/report-pdf'), sb().from('settings').select('value').eq('key', 'shop_name').maybeSingle()]);
        // The PDF is always English (see DECISIONS.md): labels come from the English messages.
        const enMsgs = (await import('@/messages/en.json')).default as unknown as { rep: { col: Record<string, string>; kind: Record<string, string>; total: string }; stock: { reasons: Record<string, string> } };
        const lab = (c: string) => enMsgs.rep.col[c] ?? c;
        const pdfFmt = (c: string, v: unknown) => (c === 'reason' && v && kind === 'stock_movement' ? enMsgs.stock.reasons[v as string] ?? String(v) : MONEY.has(c) && v != null ? `Rs ${Number(v).toLocaleString('en-IN', { minimumFractionDigits: 2, maximumFractionDigits: 2 })}` : fmt(c, v));
        const blob = await reportPdf({
          shop: (shop.data?.value as string) || DEFAULT_SHOP, title: enMsgs.rep.kind[kind], sub: NOW_ONLY.includes(kind) ? `As of ${dateTime(new Date())}` : rangeText,
          header: cols.map(lab), rows: rows.map((r) => cols.map((c) => pdfFmt(c, r[c]))),
          total: totals ? totals.map((v, i) => (v === 'total' ? enMsgs.rep.total : v == null ? '' : pdfFmt(cols[i], v))) : undefined,
          right: cols.map((c) => SUM.has(c) || MONEY.has(c) || ['stock', 'alert_level', 'pending_demand', 'stock_before', 'stock_after'].includes(c)),
        });
        saveBlob(blob, `${fileName}.pdf`);
      }
    } catch (e) { toast.error(e); }
    setBusy(null);
  };

  return (
    <div>
      <h1 className="h-display text-[28px] md:text-[32px] mb-5">{t('title')}</h1>
      <div className="grid lg:grid-cols-[240px_1fr] gap-5 items-start">
        <nav className="flex lg:flex-col gap-1 overflow-x-auto pb-1 lg:sticky lg:top-20" aria-label={t('title')}>
          {KINDS.map((k) => (
            <button key={k} onClick={() => setKind(k)} className={cx('text-left whitespace-nowrap lg:whitespace-normal h-11 lg:h-auto lg:min-h-11 px-3 rounded-icon text-[15px] font-medium',
              kind === k ? 'bg-primary text-on-primary' : 'hover:bg-surface2 text-text2')}>{t(`kind.${k}`)}</button>))}
        </nav>
        <div className="min-w-0">
          <div className="flex flex-wrap items-center gap-3 mb-3">
            <div className="flex-1 min-w-0">
              <h2 className="font-bold text-[20px]">{t(`kind.${kind}`)}</h2>
              <p className="text-[14px] text-text2">{t(`about.${kind}`)} · {rangeText}</p>
            </div>
            <Button variant="outline" size="sm" icon={<FileDown size={16} />} busy={busy === 'csv'} disabled={!rows?.length} onClick={() => out('csv')}>CSV</Button>
            <Button variant="outline" size="sm" icon={<FileSpreadsheet size={16} />} busy={busy === 'xlsx'} disabled={!rows?.length} onClick={() => out('xlsx')}>Excel</Button>
            <Button variant="outline" size="sm" icon={<FileText size={16} />} busy={busy === 'pdf'} disabled={!rows?.length} onClick={() => out('pdf')}>PDF</Button>
          </div>
          {!NOW_ONLY.includes(kind) && <div className="mb-4"><PeriodPicker value={period} onChange={setPeriod} from={from} to={to} setFrom={setFrom} setTo={setTo} /></div>}
          <Card bare>
            {err ? <div className="p-4"><ErrorBox error={err} /></div> : !rows ? <div className="p-10 flex justify-center"><Spinner /></div> : rows.length === 0 ? <Empty text={t('empty')} /> : (
              <div className="overflow-auto max-h-[70dvh]">
                <table className="w-full text-[14px]">
                  <thead className="sticky top-0 bg-surface2 z-10"><tr>{cols.map((c) => <th key={c} className={cx('text-left px-3 py-2.5 font-semibold text-text2 whitespace-nowrap', (SUM.has(c) || MONEY.has(c)) && 'text-right')}>{label(c)}</th>)}</tr></thead>
                  <tbody>
                    {rows.map((r, i) => (
                      <tr key={i} className="border-t border-line hover:bg-bg">
                        {cols.map((c) => <td key={c} className={cx('px-3 py-2 whitespace-nowrap', (SUM.has(c) || MONEY.has(c)) && 'text-right num', c === 'code' && 'code text-accent', c === 'qty' && Number(r[c]) < 0 && 'text-danger')}>{fmt(c, r[c])}</td>)}
                      </tr>))}
                  </tbody>
                  {totals && <tfoot className="sticky bottom-0 bg-surface2 font-bold"><tr>{totals.map((v, i) => <td key={i} className={cx('px-3 py-2.5 whitespace-nowrap', v != null && v !== 'total' && 'text-right num')}>{v === 'total' ? t('total') : v == null ? '' : fmt(cols[i], v)}</td>)}</tr></tfoot>}
                </table>
              </div>
            )}
          </Card>
          {rows && rows.length > 0 && <p className="text-[13px] text-muted mt-2">{t('nRows', { n: rows.length })}</p>}
        </div>
      </div>
    </div>
  );
}
