'use client';
import { Suspense, useEffect, useMemo, useState } from 'react';
import { useSearchParams } from 'next/navigation';
import { useLocale, useTranslations } from 'next-intl';
import { Check, MoreHorizontal, History, Minus, Plus, AlertTriangle, ChevronDown } from 'lucide-react';
import { sb } from '@/lib/supabase/client';
import { must, mustCount, useData, useDebounced } from '@/lib/use-data';
import { subIds, useCatalog } from '@/lib/catalog';
import { dateTime, inr, pick } from '@/lib/format';
import { downloadXlsx, readXlsx } from '@/lib/excel';
import { useMe, can } from '@/components/admin-context';
import { useToast } from '@/components/toast';
import { Button, Chip, ChipRow, Dialog, Empty, ErrorBox, Field, Input, Loading, PageHeader, SearchBox, Select, Tabs, Thumb, cx } from '@/components/ui';
import { PAGE, Pager } from '@/components/data-table';
import { BackInStockBanner, StockDialog, type StockResult } from '@/components/add-stock';

type P = { id: string; code: string; name_en: string; stock_qty: number; low_stock_at: number; retail_price: number; thumb: string | null; stock_state: string; is_active: boolean };
type Edit = Record<string, string>; // key 'retail' or price category id → typed value

export default function StockPage() { return <Suspense fallback={<Loading />}><Stock /></Suspense>; }

function Stock() {
  const t = useTranslations('stock');
  const locale = useLocale();
  const me = useMe();
  const toast = useToast();
  const sp = useSearchParams();
  const canPrice = can(me.role, 'manager');
  const cat = useCatalog();
  const [catId, setCatId] = useState<string>(sp.get('cat') ?? 'all');
  const [subId, setSubId] = useState<string | null>(sp.get('sub'));
  const [q, setQ] = useState(sp.get('q') ?? '');
  const dq = useDebounced(q.trim(), 300);
  const [filter, setFilter] = useState<'all' | 'low' | 'out'>((sp.get('filter') as 'low' | 'out') ?? 'all');
  const [page, setPage] = useState(0);
  const [edits, setEdits] = useState<Record<string, Edit>>({});
  const [adds, setAdds] = useState<Record<string, string>>({});
  const [busyRow, setBusyRow] = useState<string | null>(null);
  const [savingAll, setSavingAll] = useState(false);
  const [dlg, setDlg] = useState<{ p: P; mode: 'add' | 'remove' } | null>(null);
  const [hist, setHist] = useState<P | null>(null);
  const [menu, setMenu] = useState<string | null>(null);
  const [bulk, setBulk] = useState<'pct' | 'inc' | 'upload' | null>(null);
  const [back, setBack] = useState<{ id: string; name: string; n: number } | null>(null);
  useEffect(() => setPage(0), [catId, subId, dq, filter]);

  const pcs = cat.data?.pcs ?? [];
  const subs = cat.data?.subs ?? [];
  const list = useData(async () => {
    const needCat = catId !== 'all' || !!subId; // only a category filter needs the category tree first
    if (needCat && !cat.data) return undefined;
    // prices come in the same request (one trip to the server instead of two)
    const cols = 'id, code, name_en, stock_qty, low_stock_at, retail_price, thumb, stock_state, is_active' + (canPrice ? ', product_prices(price_category_id, price)' : '');
    let qb = sb().from('admin_products').select(cols, { count: 'exact' })
      .eq('is_active', true).order('code').range(page * PAGE, page * PAGE + PAGE - 1);
    const ids = subIds(subs, catId === 'all' ? null : catId, subId);
    if (ids) qb = qb.in('subcategory_id', ids.length ? ids : ['00000000-0000-0000-0000-000000000000']);
    if (filter !== 'all') qb = qb.eq('stock_state', filter);
    if (dq) { const s = dq.replace(/^#/, '').replace(/[%,()]/g, ' '); qb = qb.or(`code.ilike.${s}%,name_en.ilike.%${s}%`); }
    const res = await mustCount<(P & { product_prices?: { price_category_id: string; price: number }[] })[]>(qb);
    const pm: Record<string, Record<string, number>> = {};
    const rows: P[] = res.rows.map(({ product_prices, ...r }) => {
      (product_prices ?? []).forEach((x) => { (pm[r.id] ??= {})[x.price_category_id] = Number(x.price); });
      return r as P;
    });
    return { rows, count: res.count, pm };
  }, [catId !== 'all' || subId ? cat.data : null, catId, subId, dq, filter, page]);

  const rows = list.data?.rows;
  const val = (p: P, k: string) => edits[p.id]?.[k] ?? String(k === 'retail' ? Number(p.retail_price) : list.data?.pm[p.id]?.[k] ?? '');
  const setVal = (id: string, k: string, v: string) => setEdits((e) => ({ ...e, [id]: { ...e[id], [k]: v } }));
  const changed = (p: P, k: string) => edits[p.id]?.[k] != null && edits[p.id][k] !== String(k === 'retail' ? Number(p.retail_price) : list.data?.pm[p.id]?.[k] ?? '');
  const dirtyIds = Object.keys(edits).filter((id) => { const p = rows?.find((r) => r.id === id); return p && Object.keys(edits[id]).some((k) => changed(p, k)); });

  useEffect(() => {
    const h = (e: BeforeUnloadEvent) => { if (dirtyIds.length) { e.preventDefault(); } };
    window.addEventListener('beforeunload', h); return () => window.removeEventListener('beforeunload', h);
  }, [dirtyIds.length]);

  const saveRow = async (p: P, quiet = false) => {
    const e = edits[p.id]; if (!e) return true;
    const retail = e.retail != null && changed(p, 'retail') ? Number(e.retail) : null;
    const prices: Record<string, number> = {};
    for (const k of Object.keys(e)) if (k !== 'retail' && changed(p, k)) prices[k] = Number(e[k]);
    if ((retail != null && !(retail > 0)) || Object.values(prices).some((v) => !(v > 0))) { toast.error({ message: 'price_must_be_above_0' }); return false; }
    setBusyRow(p.id);
    const { error } = await sb().rpc('admin_save_prices', { p_product: p.id, p_retail: retail, p_prices: prices });
    setBusyRow(null);
    if (error) { toast.error(error); return false; }
    setEdits((x) => { const n = { ...x }; delete n[p.id]; return n; });
    if (!quiet) { toast.saved(); list.reload(); }
    return true;
  };
  const saveAll = async () => {
    setSavingAll(true);
    for (const id of dirtyIds) { const p = rows!.find((r) => r.id === id)!; if (!(await saveRow(p, true))) break; }
    setSavingAll(false); toast.saved(); list.reload();
  };
  const quickAdd = async (p: P) => {
    const n = parseInt(adds[p.id] ?? '', 10);
    if (!n || n <= 0) return;
    setBusyRow(p.id);
    const { data, error } = await sb().rpc('admin_add_stock', { p_product: p.id, p_qty: n, p_reason: 'purchase' });
    setBusyRow(null);
    if (error) return toast.error(error);
    setAdds((a) => ({ ...a, [p.id]: '' }));
    toast.saved(t('stockNow', { code: p.code, n: (data as StockResult).stock_qty }));
    afterStock(data as StockResult, p.id, p.name_en);
  };
  const afterStock = (r: StockResult, id: string, name?: string) => {
    if (r.waiting_customers > 0) setBack({ id, name: name ?? rows?.find((x) => x.id === id)?.name_en ?? '', n: r.waiting_customers });
    list.setData((d) => d && { ...d, rows: d.rows.map((x) => x.id === id ? { ...x, stock_qty: r.stock_qty } : x) });
  };

  const exportView = async () => {
    // whole view, not only this page
    let qb = sb().from('admin_products').select('id, code, name_en, stock_qty, retail_price').eq('is_active', true).order('code').limit(5000);
    const ids = subIds(subs, catId === 'all' ? null : catId, subId);
    if (ids) qb = qb.in('subcategory_id', ids.length ? ids : ['00000000-0000-0000-0000-000000000000']);
    if (filter !== 'all') qb = qb.eq('stock_state', filter);
    if (dq) { const s = dq.replace(/^#/, '').replace(/[%,()]/g, ' '); qb = qb.or(`code.ilike.${s}%,name_en.ilike.%${s}%`); }
    const all = await must<{ id: string; code: string; name_en: string; stock_qty: number; retail_price: number }[]>(qb);
    // in batches: one URL with all ~500 product ids is longer than the API gateway accepts (and replies are capped at 1000 rows)
    const pr: { product_id: string; price_category_id: string; price: number }[] = [];
    for (let i = 0; i < all.length; i += 100) {
      pr.push(...await must<{ product_id: string; price_category_id: string; price: number }[]>(
        sb().from('product_prices').select('product_id, price_category_id, price').in('product_id', all.slice(i, i + 100).map((x) => x.id))));
    }
    const m: Record<string, Record<string, number>> = {};
    pr.forEach((x) => { (m[x.product_id] ??= {})[x.price_category_id] = Number(x.price); });
    await downloadXlsx(`stock-prices-${new Date().toISOString().slice(0, 10)}`, [{
      title: 'Stock & Prices',
      header: ['Code', 'Name', 'Current Stock', 'Add Stock', 'Retail Price', ...pcs.map((c) => c.name)],
      rows: all.map((p) => [p.code, p.name_en, p.stock_qty, null, Number(p.retail_price), ...pcs.map((c) => m[p.id]?.[c.id] ?? null)]),
    }]);
  };

  const catTabs = [{ key: 'all', label: t('all') }, ...(cat.data?.cats.filter((c) => c.is_active).map((c) => ({ key: c.id, label: pick(c, 'name', locale) })) ?? [])];
  const subChips = catId === 'all' ? [] : subs.filter((s) => s.category_id === catId && !s.parent_id && s.is_active);

  return (
    <div>
      <PageHeader title={t('title')} action={<>
        {canPrice && dirtyIds.length > 0 && <Button busy={savingAll} onClick={saveAll} icon={<Check size={18} />}>{t('saveAll', { n: dirtyIds.length })}</Button>}
        {canPrice && <BulkMenu onPick={setBulk} onExport={() => exportView().catch(toast.error)} />}
      </>} />
      <ErrorBox error={cat.error || list.error} retry={list.reload} />
      {back && <BackInStockBanner productId={back.id} name={back.name} waiting={back.n} onDone={() => setBack(null)} />}
      <Tabs value={catId} onChange={(v) => { setCatId(v); setSubId(null); }} items={catTabs} />
      {subChips.length > 0 && (
        <div className="mb-3"><ChipRow>
          <Chip active={!subId} onClick={() => setSubId(null)}>{t('all')}</Chip>
          {subChips.map((s) => <Chip key={s.id} active={subId === s.id} onClick={() => setSubId(s.id)}>{pick(s, 'name', locale)}</Chip>)}
        </ChipRow></div>
      )}
      <div className="flex flex-wrap gap-2 items-center mb-4">
        <SearchBox value={q} onChange={setQ} placeholder={t('searchHint')} className="flex-1 min-w-[220px] max-w-md" />
        <ChipRow>
          <Chip active={filter === 'low'} onClick={() => setFilter('low')}>{t('runningOut')}</Chip>
          <Chip active={filter === 'out'} onClick={() => setFilter('out')}>{t('outOfStock')}</Chip>
          <Chip active={filter === 'all'} onClick={() => setFilter('all')}>{t('all')}</Chip>
        </ChipRow>
      </div>

      {!rows ? <Loading /> : rows.length === 0 ? <Empty text={t('empty')} /> : (
        <div className={cx('bg-surface border border-line rounded-card overflow-x-auto', list.loading && 'opacity-60')}>
          <table className="w-full text-[15px] border-collapse min-w-[760px]">
            <thead className="sticky top-0 bg-surface z-10">
              <tr className="border-b border-line text-[13px] text-muted text-left">
                <th className="px-3 py-3 font-semibold" colSpan={2}>{t('product')}</th>
                <th className="px-2 py-3 font-semibold text-right">{t('currentStock')}</th>
                <th className="px-2 py-3 font-semibold">{t('addStock')}</th>
                <th className="px-2 py-3 font-semibold">{t('retail')} ₹</th>
                {pcs.map((c) => <th key={c.id} className="px-2 py-3 font-semibold whitespace-nowrap">{c.name} ₹</th>)}
                <th className="px-2 py-3" />
              </tr>
            </thead>
            <tbody>
              {rows.map((p) => {
                const retail = Number(val(p, 'retail'));
                const dirty = dirtyIds.includes(p.id);
                return (
                  <tr key={p.id} className="border-b border-line last:border-0 align-middle">
                    <td className="pl-3 py-2 w-[56px]"><Thumb path={p.thumb} size={44} /></td>
                    <td className="px-2 py-2 min-w-[180px]">
                      <a href={`/products/${p.id}`} className="code text-accent">#{p.code}</a>
                      <div className="font-semibold uppercase text-[13px] leading-tight line-clamp-2">{p.name_en}</div>
                    </td>
                    <td className="px-2 py-2 text-right">
                      <span className={cx('text-[22px] font-bold num', p.stock_qty === 0 ? 'text-danger' : p.stock_qty <= p.low_stock_at ? 'text-warning' : 'text-text')}>{p.stock_qty}</span>
                    </td>
                    <td className="px-2 py-2">
                      <div className="flex items-center gap-1">
                        <Input type="number" inputMode="numeric" min={1} placeholder="+ qty" aria-label={t('addStock')} value={adds[p.id] ?? ''}
                          onChange={(e) => setAdds((a) => ({ ...a, [p.id]: e.target.value }))}
                          onKeyDown={(e) => { if (e.key === 'Enter') quickAdd(p); }} className="w-24 text-right num" />
                        {adds[p.id] && <Button size="sm" busy={busyRow === p.id} onClick={() => quickAdd(p)} aria-label={t('addStock')}><Plus size={16} /></Button>}
                      </div>
                    </td>
                    <td className="px-2 py-2"><PriceCell value={val(p, 'retail')} edited={changed(p, 'retail')} readOnly={!canPrice} onChange={(v) => setVal(p.id, 'retail', v)} label={t('retail')} /></td>
                    {pcs.map((c) => {
                      const v = val(p, c.id);
                      return (
                        <td key={c.id} className="px-2 py-2">
                          <PriceCell value={v} edited={changed(p, c.id)} readOnly={!canPrice} onChange={(x) => setVal(p.id, c.id, x)} label={c.name}
                            warn={v !== '' && Number(v) > retail ? t('aboveRetail') : undefined} missing={v === ''} />
                        </td>
                      );
                    })}
                    <td className="px-2 py-2 whitespace-nowrap">
                      <div className="flex items-center gap-1 justify-end relative">
                        {canPrice && <Button size="sm" variant={dirty ? 'primary' : 'ghost'} disabled={!dirty} busy={busyRow === p.id && dirty} onClick={() => saveRow(p)} aria-label={t('save')}><Check size={18} /></Button>}
                        <Button size="sm" variant="ghost" aria-label={t('more')} onClick={() => setMenu(menu === p.id ? null : p.id)}><MoreHorizontal size={18} /></Button>
                        {menu === p.id && (
                          <div className="absolute right-0 top-10 z-20 bg-surface border border-line rounded-card py-1 w-56 shadow-[0_8px_24px_rgba(0,0,0,.12)]" onMouseLeave={() => setMenu(null)}>
                            <MenuItem icon={<Plus size={16} />} onClick={() => { setDlg({ p, mode: 'add' }); setMenu(null); }}>{t('addWithDetails')}</MenuItem>
                            {canPrice && <MenuItem icon={<Minus size={16} />} onClick={() => { setDlg({ p, mode: 'remove' }); setMenu(null); }}>{t('removeStock')}</MenuItem>}
                            <MenuItem icon={<History size={16} />} onClick={() => { setHist(p); setMenu(null); }}>{t('history')}</MenuItem>
                          </div>
                        )}
                      </div>
                    </td>
                  </tr>
                );
              })}
            </tbody>
          </table>
        </div>
      )}
      {list.data && <Pager page={page} setPage={setPage} count={list.data.count} />}
      {dlg && <StockDialog product={dlg.p} mode={dlg.mode} onClose={() => setDlg(null)} onDone={(r, id) => afterStock(r, id, dlg.p.name_en)} />}
      {hist && <HistoryDialog p={hist} onClose={() => setHist(null)} locale={locale} />}
      {bulk === 'pct' && <BulkPct pcs={pcs} cats={cat.data?.cats ?? []} defCat={catId} onClose={() => setBulk(null)} onDone={list.reload} locale={locale} />}
      {bulk === 'inc' && <BulkInc cats={cat.data?.cats ?? []} defCat={catId} onClose={() => setBulk(null)} onDone={list.reload} locale={locale} />}
      {bulk === 'upload' && <UploadDialog pcs={pcs} onClose={() => setBulk(null)} onDone={list.reload} />}
    </div>
  );
}

function PriceCell({ value, edited, onChange, readOnly, warn, missing, label }: { value: string; edited: boolean; onChange: (v: string) => void; readOnly?: boolean; warn?: string; missing?: boolean; label: string }) {
  const bad = value !== '' && !(Number(value) > 0);
  return (
    <div className="relative">
      <input type="number" inputMode="decimal" step="0.01" min="0.01" readOnly={readOnly} aria-label={label} value={value}
        onChange={(e) => onChange(e.target.value)} title={warn}
        className={cx('w-[104px] h-11 px-2 rounded-input border text-right num outline-none focus:border-accent',
          edited ? 'bg-edited border-warning' : 'bg-bg border-line', (bad || missing) && 'border-danger', readOnly && 'opacity-80')} />
      {warn && <AlertTriangle size={14} className="absolute -top-1.5 -right-1.5 text-warning bg-surface rounded-full" aria-label={warn} />}
    </div>
  );
}
function MenuItem({ icon, children, onClick }: { icon: React.ReactNode; children: React.ReactNode; onClick: () => void }) {
  return <button onClick={onClick} className="w-full flex items-center gap-3 px-3 h-11 text-left hover:bg-surface2">{icon}{children}</button>;
}

function BulkMenu({ onPick, onExport }: { onPick: (k: 'pct' | 'inc' | 'upload') => void; onExport: () => void }) {
  const t = useTranslations('stock');
  const [open, setOpen] = useState(false);
  return (
    <div className="relative">
      <Button variant="outline" onClick={() => setOpen(!open)}>{t('moreTools')}<ChevronDown size={16} /></Button>
      {open && (
        <div className="absolute right-0 top-12 z-30 bg-surface border border-line rounded-card py-1 w-72 shadow-[0_8px_24px_rgba(0,0,0,.12)]" onMouseLeave={() => setOpen(false)}>
          {(['pct', 'inc'] as const).map((k) => <MenuItem key={k} icon={null} onClick={() => { onPick(k); setOpen(false); }}>{t(`bulk.${k}`)}</MenuItem>)}
          <MenuItem icon={null} onClick={() => { onExport(); setOpen(false); }}>{t('bulk.download')}</MenuItem>
          <MenuItem icon={null} onClick={() => { onPick('upload'); setOpen(false); }}>{t('bulk.upload')}</MenuItem>
        </div>
      )}
    </div>
  );
}

function HistoryDialog({ p, onClose, locale }: { p: P; onClose: () => void; locale: string }) {
  const t = useTranslations('stock');
  const { data } = useData(() => must<{ id: string; created_at: string; qty: number; stock_before: number; stock_after: number; reason: string; supplier: string | null; bill_no: string | null; note: string | null; admins: { name: string } | null }[]>(
    sb().from('stock_movements').select('id, created_at, qty, stock_before, stock_after, reason, supplier, bill_no, note, admins(name)').eq('product_id', p.id).order('created_at', { ascending: false }).limit(200)), [p.id]);
  return (
    <Dialog open onClose={onClose} title={t('history')} wide>
      <p className="mb-3"><span className="code">#{p.code}</span> · <b>{p.name_en}</b></p>
      {!data ? <Loading /> : data.length === 0 ? <Empty text={t('noHistory')} /> : (
        <table className="rtable w-full text-[15px]">
          <thead><tr className="text-[13px] text-muted text-left border-b border-line">
            <th className="py-2 pr-2">{t('date')}</th><th className="py-2 px-2 text-right">{t('change')}</th><th className="py-2 px-2">{t('beforeAfterCol')}</th><th className="py-2 px-2">{t('reason')}</th><th className="py-2 pl-2">{t('by')}</th>
          </tr></thead>
          <tbody>{data.map((m) => (
            <tr key={m.id} className="border-b border-line last:border-0">
              <td data-label={t('date')} className="py-2 pr-2 whitespace-nowrap">{dateTime(m.created_at, locale)}</td>
              <td data-label={t('change')} className={cx('py-2 px-2 text-right font-bold num', m.qty > 0 ? 'text-success' : 'text-danger')}>{m.qty > 0 ? '+' : ''}{m.qty}</td>
              <td data-label={t('beforeAfterCol')} className="py-2 px-2 num">{m.stock_before} → {m.stock_after}</td>
              <td data-label={t('reason')} className="py-2 px-2">{t(`reasons.${m.reason}`)}{[m.supplier, m.bill_no, m.note].filter(Boolean).length > 0 && <div className="text-[13px] text-text2">{[m.supplier, m.bill_no, m.note].filter(Boolean).join(' · ')}</div>}</td>
              <td data-label={t('by')} className="py-2 pl-2">{m.admins?.name ?? '—'}</td>
            </tr>))}</tbody>
        </table>
      )}
    </Dialog>
  );
}

function CatSelect({ cats, value, onChange, locale }: { cats: { id: string; name_en: string }[]; value: string; onChange: (v: string) => void; locale: string }) {
  const t = useTranslations('stock');
  return (
    <Select value={value} onChange={(e) => onChange(e.target.value)}>
      <option value="all">{t('allCategories')}</option>
      {cats.map((c) => <option key={c.id} value={c.id}>{pick(c, 'name', locale)}</option>)}
    </Select>
  );
}

function BulkPct({ pcs, cats, defCat, onClose, onDone, locale }: { pcs: { id: string; name: string }[]; cats: { id: string; name_en: string }[]; defCat: string; onClose: () => void; onDone: () => void; locale: string }) {
  const t = useTranslations('stock');
  const toast = useToast();
  const [pc, setPc] = useState(pcs[0]?.id ?? ''); const [pct, setPct] = useState('20'); const [c, setC] = useState(defCat); const [busy, setBusy] = useState(false);
  const go = async () => {
    setBusy(true);
    const { data, error } = await sb().rpc('admin_bulk_category_price', { p_price_category: pc, p_pct_off: Number(pct), p_category: c === 'all' ? null : c });
    setBusy(false);
    if (error) return toast.error(error);
    toast.saved(t('bulk.updatedN', { n: data as number })); onDone(); onClose();
  };
  const name = pcs.find((x) => x.id === pc)?.name ?? '';
  return (
    <Dialog open onClose={onClose} title={t('bulk.pct')} footer={<><Button variant="outline" onClick={onClose}>{t('cancel')}</Button><Button busy={busy} disabled={!pc || !(Number(pct) >= 0 && Number(pct) < 100)} onClick={go}>{t('bulk.apply')}</Button></>}>
      <div className="grid gap-3">
        <Field label={t('priceCategory')} required><Select value={pc} onChange={(e) => setPc(e.target.value)}>{pcs.map((x) => <option key={x.id} value={x.id}>{x.name}</option>)}</Select></Field>
        <Field label={t('bulk.pctOff')} required><Input type="number" min={0} max={99} value={pct} onChange={(e) => setPct(e.target.value)} /></Field>
        <Field label={t('productCategory')}><CatSelect cats={cats} value={c} onChange={setC} locale={locale} /></Field>
        <p className="rounded-card bg-surface2 p-3 font-medium">{t('bulk.pctExample', { name, pct, price: inr(500 * (1 - Number(pct || 0) / 100)) })}</p>
      </div>
    </Dialog>
  );
}

function BulkInc({ cats, defCat, onClose, onDone, locale }: { cats: { id: string; name_en: string }[]; defCat: string; onClose: () => void; onDone: () => void; locale: string }) {
  const t = useTranslations('stock');
  const toast = useToast();
  const [pct, setPct] = useState('5'); const [c, setC] = useState(defCat); const [busy, setBusy] = useState(false);
  const go = async () => {
    setBusy(true);
    const { data, error } = await sb().rpc('admin_bulk_increase', { p_category: c === 'all' ? null : c, p_pct: Number(pct) });
    setBusy(false);
    if (error) return toast.error(error);
    toast.saved(t('bulk.updatedN', { n: data as number })); onDone(); onClose();
  };
  return (
    <Dialog open onClose={onClose} title={t('bulk.inc')} footer={<><Button variant="outline" onClick={onClose}>{t('cancel')}</Button><Button busy={busy} disabled={!(Number(pct) > -50 && Number(pct) !== 0)} onClick={go}>{t('bulk.apply')}</Button></>}>
      <div className="grid gap-3">
        <Field label={t('productCategory')}><CatSelect cats={cats} value={c} onChange={setC} locale={locale} /></Field>
        <Field label={t('bulk.incPct')} required hint={t('bulk.incHint')}><Input type="number" value={pct} onChange={(e) => setPct(e.target.value)} /></Field>
        <p className="rounded-card bg-surface2 p-3 font-medium">{t('bulk.incExample', { pct, price: inr(500 * (1 + Number(pct || 0) / 100)) })}</p>
      </div>
    </Dialog>
  );
}

type ImportRow = { code: string; add_stock?: number; retail?: number; prices: Record<string, number>; cur?: { name: string; stock: number; retail: number } | null };
function UploadDialog({ pcs, onClose, onDone }: { pcs: { id: string; name: string }[]; onClose: () => void; onDone: () => void }) {
  const t = useTranslations('stock');
  const toast = useToast();
  const [rows, setRows] = useState<ImportRow[] | null>(null);
  const [busy, setBusy] = useState(false);
  const read = async (f: File) => {
    setBusy(true);
    try {
      const raw = await readXlsx(f);
      const parsed: ImportRow[] = raw.map((r) => {
        const n = (v?: string) => (v == null || v === '' ? undefined : Number(String(v).replace(/[₹,\s]/g, '')));
        const prices: Record<string, number> = {};
        pcs.forEach((c) => { const v = n(r[c.name.toLowerCase()]); if (v && v > 0) prices[c.name] = v; });
        return { code: (r['code'] ?? '').replace(/^#/, ''), add_stock: n(r['add stock']), retail: n(r['retail price'] ?? r['retail']), prices };
      }).filter((r) => r.code);
      const cur = parsed.length ? await must<{ code: string; name_en: string; stock_qty: number; retail_price: number }[]>(
        sb().from('products').select('code, name_en, stock_qty, retail_price').in('code', parsed.map((r) => r.code))) : [];
      const m = new Map(cur.map((c) => [c.code.toLowerCase(), c]));
      setRows(parsed.map((r) => { const c = m.get(r.code.toLowerCase()); return { ...r, cur: c ? { name: c.name_en, stock: c.stock_qty, retail: Number(c.retail_price) } : null }; }));
    } catch (e) { toast.error(e); }
    setBusy(false);
  };
  const apply = async () => {
    setBusy(true);
    const payload = rows!.filter((r) => r.cur).map((r) => ({ code: r.code, add_stock: r.add_stock ?? null, retail: r.retail ?? null, prices: r.prices }));
    const { data, error } = await sb().rpc('admin_import_stock_prices', { p_rows: payload });
    setBusy(false);
    if (error) return toast.error(error);
    toast.saved(t('bulk.updatedN', { n: (data as { applied: number }).applied })); onDone(); onClose();
  };
  const unknown = rows?.filter((r) => !r.cur).length ?? 0;
  return (
    <Dialog open onClose={onClose} title={t('bulk.upload')} wide
      footer={<><Button variant="outline" onClick={onClose}>{t('cancel')}</Button>{rows && <Button busy={busy} disabled={!rows.some((r) => r.cur)} onClick={apply}>{t('bulk.applyN', { n: rows.filter((r) => r.cur).length })}</Button>}</>}>
      {!rows ? (
        <div className="grid gap-3">
          <p className="text-text2">{t('bulk.uploadHelp')}</p>
          <label className="flex flex-col items-center justify-center gap-2 border-2 border-dashed border-line rounded-card p-8 cursor-pointer hover:bg-surface2">
            <span className="font-semibold">{busy ? t('bulk.reading') : t('bulk.pickFile')}</span>
            <span className="text-sm text-muted">.xlsx / .csv</span>
            <input type="file" accept=".xlsx,.csv" className="hidden" onChange={(e) => e.target.files?.[0] && read(e.target.files[0])} />
          </label>
        </div>
      ) : (
        <div>
          <p className="mb-3 font-medium">{t('bulk.preview', { n: rows.length })}{unknown > 0 && <span className="text-danger"> · {t('bulk.unknownCodes', { n: unknown })}</span>}</p>
          <div className="overflow-x-auto max-h-[50dvh]">
            <table className="w-full text-[14px]">
              <thead className="sticky top-0 bg-surface"><tr className="text-left text-muted border-b border-line">
                <th className="py-2 pr-2">{t('code')}</th><th className="py-2 px-2">{t('product')}</th><th className="py-2 px-2 text-right">{t('addStock')}</th><th className="py-2 px-2 text-right">{t('retail')}</th><th className="py-2 pl-2">{t('priceCategories')}</th>
              </tr></thead>
              <tbody>{rows.map((r, i) => (
                <tr key={i} className={cx('border-b border-line', !r.cur && 'text-danger')}>
                  <td className="py-1.5 pr-2 code">#{r.code}</td>
                  <td className="py-1.5 px-2">{r.cur?.name ?? t('bulk.notFound')}</td>
                  <td className="py-1.5 px-2 text-right num">{r.add_stock ? `${r.cur?.stock ?? 0} → ${(r.cur?.stock ?? 0) + r.add_stock}` : '—'}</td>
                  <td className={cx('py-1.5 px-2 text-right num', r.retail && r.cur && r.retail !== r.cur.retail && 'bg-edited')}>{r.retail ? `${inr(r.cur?.retail ?? 0)} → ${inr(r.retail)}` : '—'}</td>
                  <td className="py-1.5 pl-2 num">{Object.entries(r.prices).map(([k, v]) => `${k}: ${inr(v)}`).join(' · ') || '—'}</td>
                </tr>))}</tbody>
            </table>
          </div>
        </div>
      )}
    </Dialog>
  );
}
