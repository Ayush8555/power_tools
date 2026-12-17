'use client';
import { useState } from 'react';
import { useTranslations } from 'next-intl';
import { Download } from 'lucide-react';
import { sb } from '@/lib/supabase/client';
import { downloadXlsx, readXlsx } from '@/lib/excel';
import type { Category, PriceCat, Sub } from '@/lib/catalog';
import { useToast } from './toast';
import { Button, Dialog, cx } from './ui';

const BASE = ['Code', 'Name', 'Name Hindi', 'Name Telugu', 'Name Hinglish', 'Product category', 'Sub-category', 'Kind', 'Brand', 'Retail Price', 'MRP',
  'Pcs/CTN', 'Opening stock', 'Alert level', 'Min wholesale qty', 'Warranty months', 'Specs'];
type Parsed = { row: number; code: string; data: Record<string, unknown>; prices: Record<string, number>; stock: number; exists: string | null; error?: string };

/** Add or update many products from Excel, matched by code (PRD 7.8). Preview first. */
export function ProductImport({ cat, onClose, onDone }: { cat: { cats: Category[]; subs: Sub[]; pcs: PriceCat[] }; onClose: () => void; onDone: () => void }) {
  const t = useTranslations('prod');
  const toast = useToast();
  const [rows, setRows] = useState<Parsed[] | null>(null);
  const [busy, setBusy] = useState(false);
  const [progress, setProgress] = useState(0);
  const header = [...BASE.slice(0, 11), ...cat.pcs.map((p) => p.name), ...BASE.slice(11)];
  const template = () => downloadXlsx('products-template', [{ title: 'Products', header,
    rows: [['00001', 'DRILL MACHINE 13MM', 'ड्रिल मशीन 13MM', '', 'Drill machine 13MM', cat.cats[0]?.name_en ?? 'Power Tools', cat.subs[0]?.name_en ?? 'Drill Machines', 'machine', 'Madina', 500, 650,
      ...cat.pcs.map((_, i) => [400, 420, 450][i] ?? 450), 10, 24, 5, 1, 6, 'Power: 650 W\nChuck: 13 mm']] }]);
  const read = async (f: File) => {
    setBusy(true);
    try {
      const raw = await readXlsx(f);
      const codes = raw.map((r) => (r['code'] ?? '').replace(/^#/, '').trim()).filter(Boolean);
      const { data: ex } = codes.length ? await sb().from('products').select('id, code').in('code', codes) : { data: [] };
      const exists = new Map((ex ?? []).map((p) => [p.code.toLowerCase(), p.id]));
      const n = (v?: string) => (v == null || v === '' ? null : Number(String(v).replace(/[₹,\s]/g, '')));
      setRows(raw.map((r, i) => {
        const code = (r['code'] ?? '').replace(/^#/, '').trim();
        const c = cat.cats.find((x) => x.name_en.toLowerCase() === (r['product category'] ?? '').toLowerCase());
        const s = cat.subs.find((x) => x.name_en.toLowerCase() === (r['sub-category'] ?? '').toLowerCase() && (!c || x.category_id === c.id));
        const retail = n(r['retail price']);
        const kind = (r['kind'] || 'machine').toLowerCase();
        const prices: Record<string, number> = {};
        cat.pcs.forEach((p) => { const v = n(r[p.name.toLowerCase()]); if (v && v > 0) prices[p.id] = v; });
        let error: string | undefined;
        if (!code) error = t('imp.noCode');
        else if (!r['name']) error = t('imp.noName');
        else if (!s) error = t('imp.noSub', { sub: r['sub-category'] ?? '' });
        else if (!(retail && retail > 0)) error = t('imp.noRetail');
        else if (!['machine', 'spare', 'accessory'].includes(kind)) error = t('imp.badKind');
        return { row: i + 2, code, exists: exists.get(code.toLowerCase()) ?? null, prices, stock: n(r['opening stock']) ?? 0, error,
          data: { code, name_en: r['name'], name_hi: r['name hindi'] || null, name_te: r['name telugu'] || null, name_hil: r['name hinglish'] || null,
            subcategory_id: s?.id, kind, brand: r['brand'] || null, retail_price: retail, mrp: n(r['mrp']), pcs_per_ctn: n(r['pcs/ctn']),
            low_stock_at: n(r['alert level']) ?? 5, min_wholesale_qty: n(r['min wholesale qty']) ?? 1, warranty_months: n(r['warranty months']), specs_en: r['specs'] || null } };
      }));
    } catch (e) { toast.error(e); }
    setBusy(false);
  };
  const apply = async () => {
    setBusy(true);
    const ok = rows!.filter((r) => !r.error);
    let done = 0;
    for (const r of ok) {
      try {
        let id = r.exists;
        if (id) {
          const { error } = await sb().from('products').update(r.data).eq('id', id); if (error) throw error;
        } else {
          const { data, error } = await sb().from('products').insert(r.data).select('id').single(); if (error) throw error;
          id = data.id;
          if (r.stock > 0) { const s = await sb().rpc('admin_add_stock', { p_product: id, p_qty: r.stock, p_reason: 'purchase', p_note: 'Opening stock (Excel)' }); if (s.error) throw s.error; }
        }
        if (Object.keys(r.prices).length) { const p = await sb().rpc('admin_save_prices', { p_product: id, p_retail: null, p_prices: r.prices }); if (p.error) throw p.error; }
      } catch (e) { toast.error(e); r.error = t('imp.failed'); }
      done++; setProgress(Math.round((done / ok.length) * 100));
    }
    setBusy(false);
    toast.saved(t('imp.done', { n: ok.filter((r) => !r.error).length })); onDone();
    if (!rows!.some((r) => r.error)) onClose(); else setRows([...rows!]);
  };
  const good = rows?.filter((r) => !r.error) ?? [];
  return (
    <Dialog open onClose={onClose} title={t('import')} wide footer={<>
      <Button variant="outline" onClick={onClose}>{t('cancel')}</Button>
      {rows && <Button busy={busy} disabled={!good.length} onClick={apply}>{busy && progress ? `${progress}%` : t('imp.apply', { n: good.length })}</Button>}
    </>}>
      {!rows ? (
        <div className="grid gap-3">
          <p className="text-text2">{t('imp.help')}</p>
          <Button variant="outline" icon={<Download size={18} />} onClick={template} className="justify-self-start">{t('imp.template')}</Button>
          <label className="flex flex-col items-center justify-center gap-2 border-2 border-dashed border-line rounded-card p-8 cursor-pointer hover:bg-surface2">
            <span className="font-semibold">{busy ? t('imp.reading') : t('imp.pick')}</span><span className="text-sm text-muted">.xlsx / .csv</span>
            <input type="file" accept=".xlsx,.csv" className="hidden" onChange={(e) => e.target.files?.[0] && read(e.target.files[0])} />
          </label>
        </div>
      ) : (
        <div>
          <p className="mb-3 font-medium">{t('imp.summary', { add: good.filter((r) => !r.exists).length, update: good.filter((r) => r.exists).length, bad: rows.length - good.length })}</p>
          <div className="overflow-auto max-h-[50dvh]">
            <table className="w-full text-[14px]">
              <thead className="sticky top-0 bg-surface"><tr className="text-left text-muted border-b border-line"><th className="py-2 pr-2">{t('imp.row')}</th><th className="py-2 px-2">{t('code')}</th><th className="py-2 px-2">{t('name')}</th><th className="py-2 pl-2">{t('imp.result')}</th></tr></thead>
              <tbody>{rows.map((r) => (
                <tr key={r.row} className={cx('border-b border-line', r.error && 'text-danger')}>
                  <td className="py-1.5 pr-2 num">{r.row}</td><td className="py-1.5 px-2 code">#{r.code}</td><td className="py-1.5 px-2">{String(r.data.name_en ?? '')}</td>
                  <td className="py-1.5 pl-2">{r.error ?? (r.exists ? t('imp.update') : t('imp.add'))}</td>
                </tr>))}</tbody>
            </table>
          </div>
        </div>
      )}
    </Dialog>
  );
}
