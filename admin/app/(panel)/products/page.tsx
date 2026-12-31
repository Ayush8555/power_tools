'use client';
import { useEffect, useState } from 'react';
import Link from 'next/link';
import { useLocale, useTranslations } from 'next-intl';
import { Plus, QrCode, Upload, Pencil, Images } from 'lucide-react';
import { sb } from '@/lib/supabase/client';
import { mustCount, useData, useDebounced } from '@/lib/use-data';
import { pick, inr } from '@/lib/format';
import { useCatalog } from '@/lib/catalog';
import { useToast } from '@/components/toast';
import { Button, ErrorBox, PageHeader, SearchBox, Select, Switch, Thumb, cx } from '@/components/ui';
import { DataTable, PAGE, Pager, type Col } from '@/components/data-table';
import { ProductImport } from '@/components/product-import';
import { ProductPhotosBulk } from '@/components/product-photos-bulk';

type Row = { id: string; code: string; name_en: string; stock_qty: number; low_stock_at: number; retail_price: number; is_active: boolean; thumb: string | null; subcategory_id: string; category_id: string };

export default function Products() {
  const t = useTranslations('prod');
  const locale = useLocale();
  const toast = useToast();
  const cat = useCatalog();
  const [q, setQ] = useState(''); const dq = useDebounced(q.trim());
  const [catId, setCatId] = useState(''); const [hidden, setHidden] = useState(false);
  const [page, setPage] = useState(0);
  const [sel, setSel] = useState<string[]>([]);
  const [imp, setImp] = useState(false);
  const [photos, setPhotos] = useState(false);
  useEffect(() => setPage(0), [dq, catId, hidden]);
  const { data, error, loading, reload, setData } = useData(async () => {
    let qb = sb().from('admin_products').select('id, code, name_en, stock_qty, low_stock_at, retail_price, is_active, thumb, subcategory_id, category_id', { count: 'exact' })
      .eq('is_active', !hidden).order('code').range(page * PAGE, page * PAGE + PAGE - 1);
    if (catId) qb = qb.eq('category_id', catId);
    if (dq) { const s = dq.replace(/^#/, '').replace(/[%,()]/g, ' '); qb = qb.or(`code.ilike.${s}%,name_en.ilike.%${s}%,brand.ilike.%${s}%`); }
    return mustCount<Row[]>(qb);
  }, [dq, catId, hidden, page]); // the list does not wait for the category names: they fill in when ready
  const subName = (id: string) => { const s = cat.data?.subs.find((x) => x.id === id); return s ? pick(s, 'name', locale) : ''; };
  const catName = (id: string) => { const c = cat.data?.cats.find((x) => x.id === id); return c ? pick(c, 'name', locale) : ''; };
  const toggle = async (r: Row) => {
    const { error } = await sb().from('products').update({ is_active: !r.is_active }).eq('id', r.id);
    if (error) return toast.error(error);
    toast.saved(r.is_active ? t('hiddenNow') : t('restored'));
    setData((d) => d && { ...d, rows: d.rows.filter((x) => x.id !== r.id), count: d.count - 1 });
  };
  const allOnPage = data?.rows.map((r) => r.id) ?? [];
  const cols: Col<Row>[] = [
    { id: 'sel', header: <input type="checkbox" aria-label={t('selectAll')} className="w-5 h-5" checked={allOnPage.length > 0 && allOnPage.every((x) => sel.includes(x))}
        onChange={(e) => setSel(e.target.checked ? [...new Set([...sel, ...allOnPage])] : sel.filter((x) => !allOnPage.includes(x)))} />, label: '',
      cell: (r) => <input type="checkbox" aria-label={r.code} className="w-5 h-5" checked={sel.includes(r.id)} onChange={(e) => setSel(e.target.checked ? [...sel, r.id] : sel.filter((x) => x !== r.id))} /> },
    { id: 'img', header: '', label: '', cell: (r) => <Thumb path={r.thumb} size={44} /> },
    { id: 'code', header: t('code'), cell: (r) => <span className="code">#{r.code}</span>, sort: (r) => r.code },
    { id: 'name', header: t('name'), main: true, cell: (r) => <span className="font-semibold uppercase text-[14px]">{r.name_en}</span>, sort: (r) => r.name_en },
    { id: 'cat', header: t('category'), cell: (r) => <span className="text-[14px]">{catName(r.category_id)}<span className="block text-text2 text-[13px]">{subName(r.subcategory_id)}</span></span> },
    { id: 'stock', header: t('stock'), className: 'text-right', cell: (r) => <span className={cx('num font-bold', r.stock_qty === 0 ? 'text-danger' : r.stock_qty <= r.low_stock_at && 'text-warning')}>{r.stock_qty}</span>, sort: (r) => r.stock_qty },
    { id: 'price', header: t('retailPrice'), className: 'text-right', cell: (r) => <span className="num font-semibold text-accent">{inr(r.retail_price)}</span>, sort: (r) => Number(r.retail_price) },
    { id: 'act', header: t('active'), cell: (r) => <Switch checked={r.is_active} onChange={() => toggle(r)} /> },
    { id: 'edit', header: '', label: '', cell: (r) => <Link href={`/products/${r.id}`}><Button size="sm" variant="outline" className="h-11" icon={<Pencil size={16} />}>{t('edit')}</Button></Link> },
  ];
  return (
    <div>
      <PageHeader title={t('title')} action={<>
        <Button variant="outline" icon={<Upload size={18} />} onClick={() => setImp(true)}>{t('import')}</Button>
        <Button variant="outline" icon={<Images size={18} />} onClick={() => setPhotos(true)}>{t('bulk.button')}</Button>
        <Button variant="outline" icon={<QrCode size={18} />} disabled={!sel.length} onClick={() => window.open(`/print/labels?ids=${sel.join(',')}`, '_blank')}>{t('qrLabels', { n: sel.length })}</Button>
        <Link href="/products/new"><Button icon={<Plus size={18} />}>{t('add')}</Button></Link>
      </>} />
      <ErrorBox error={error || cat.error} retry={reload} />
      <div className="flex flex-wrap gap-2 mb-4 items-center">
        <SearchBox value={q} onChange={setQ} placeholder={t('searchHint')} className="flex-1 min-w-[240px] max-w-md" />
        <Select value={catId} onChange={(e) => setCatId(e.target.value)} className="w-auto" aria-label={t('category')}>
          <option value="">{t('allCategories')}</option>
          {cat.data?.cats.map((c) => <option key={c.id} value={c.id}>{pick(c, 'name', locale)}</option>)}
        </Select>
        <Switch checked={hidden} onChange={setHidden} label={t('showHidden')} />
      </div>
      <DataTable rows={data?.rows} cols={cols} loading={loading} rowKey={(r) => r.id} rowHref={(r) => `/products/${r.id}`} empty={t('none')} />
      {data && <Pager page={page} setPage={setPage} count={data.count} />}
      {imp && cat.data && <ProductImport cat={cat.data} onClose={() => setImp(false)} onDone={reload} />}
      {photos && <ProductPhotosBulk onClose={() => setPhotos(false)} onDone={reload} />}
    </div>
  );
}
