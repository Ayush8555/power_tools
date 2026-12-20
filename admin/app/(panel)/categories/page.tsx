'use client';
import { useMemo, useState } from 'react';
import Link from 'next/link';
import { useLocale, useTranslations } from 'next-intl';
import { ChevronRight, Pencil, Plus } from 'lucide-react';
import { sb } from '@/lib/supabase/client';
import { must, useData } from '@/lib/use-data';
import { useCatalog, type Category, type Sub } from '@/lib/catalog';
import { pick } from '@/lib/format';
import { useToast } from '@/components/toast';
import { Button, Card, Dialog, ErrorBox, Field, Input, Loading, PageHeader, Select, Switch, Thumb, cx } from '@/components/ui';
import { ImageInput } from '@/components/image-input';
import { SortableList } from '@/components/sortable';

type Edit = { table: 'categories' | 'subcategories'; row: Partial<Sub> & { id?: string } };

export default function CategoriesPage() {
  const t = useTranslations('cats');
  const locale = useLocale();
  const toast = useToast();
  const cat = useCatalog();
  const counts = useData(async () => {
    const rows = await must<{ subcategory_id: string }[]>(sb().from('products').select('subcategory_id').eq('is_active', true));
    const m = new Map<string, number>(); rows.forEach((r) => m.set(r.subcategory_id, (m.get(r.subcategory_id) ?? 0) + 1)); return m;
  }, []);
  const [sel, setSel] = useState<string | null>(null);
  const [edit, setEdit] = useState<Edit | null>(null);
  const [showHidden, setShowHidden] = useState(false);

  const cats = useMemo(() => (cat.data?.cats ?? []).filter((c) => showHidden || c.is_active), [cat.data, showHidden]);
  const current = cats.find((c) => c.id === sel) ?? cats[0];
  const subsOf = (parent: string | null) => (cat.data?.subs ?? []).filter((s) => s.category_id === current?.id && s.parent_id === parent && (showHidden || s.is_active));
  const countSub = (id: string): number => (counts.data?.get(id) ?? 0) + (cat.data?.subs ?? []).filter((s) => s.parent_id === id).reduce((a, s) => a + countSub(s.id), 0);
  const countCat = (id: string) => (cat.data?.subs ?? []).filter((s) => s.category_id === id && !s.parent_id).reduce((a, s) => a + countSub(s.id), 0);

  if (cat.error) return <ErrorBox error={cat.error} retry={cat.reload} />;
  if (!cat.data) return <Loading />;

  const reorder = async (table: Edit['table'], list: { id: string }[]) => {
    const prev = cat.data!;
    const sortOf = new Map(list.map((x, i) => [x.id, i]));
    const patch = <R extends Category>(rows: R[]) => rows.map((r) => (sortOf.has(r.id) ? { ...r, sort: sortOf.get(r.id)! } : r)).sort((a, b) => a.sort - b.sort);
    cat.setData({ ...prev, cats: table === 'categories' ? patch(prev.cats) : prev.cats, subs: table === 'subcategories' ? patch(prev.subs) : prev.subs });
    const res = await Promise.all(list.map((x, i) => sb().from(table).update({ sort: i }).eq('id', x.id)));
    const bad = res.find((r) => r.error);
    if (bad) { toast.error(bad.error); cat.setData(prev); } else toast.saved(t('orderSaved'));
  };

  const Row = ({ row, table, handle, depth, onOpen, active }: { row: Category | Sub; table: Edit['table']; handle: React.ReactNode; depth?: number; onOpen?: () => void; active?: boolean }) => {
    const n = table === 'categories' ? countCat(row.id) : countSub(row.id);
    const img = table === 'categories' ? row.icon_url : (row as Sub).image_url;
    return (
      <div className={cx('flex items-center gap-2 rounded-card border bg-surface pr-1 mb-2', active ? 'border-primary ring-1 ring-primary' : 'border-line', !row.is_active && 'opacity-60')} style={{ marginLeft: (depth ?? 0) * 28 }}>
        {handle}
        <Thumb path={img} size={36} />
        <button className="flex-1 text-left min-h-11 py-1" onClick={onOpen ?? (() => setEdit({ table, row }))}>
          <span className="font-semibold">{pick(row, 'name', locale)}</span>
          {!row.is_active && <span className="ml-2 text-[13px] text-danger">{t('hidden')}</span>}
          <span className="block text-[13px] text-muted">{t('nProducts', { n })}</span>
        </button>
        <Link href={table === 'categories' ? `/stock?cat=${row.id}` : `/stock?cat=${current?.id}&sub=${row.id}`} className="text-[13px] text-accent font-semibold px-2 hidden sm:inline">{t('seeProducts')}</Link>
        <button className="w-11 h-11 inline-flex items-center justify-center text-text2" aria-label={t('edit')} onClick={() => setEdit({ table, row })}><Pencil size={17} /></button>
        {onOpen && <ChevronRight size={18} className="text-muted md:hidden" />}
      </div>
    );
  };

  const tops = current ? subsOf(null) : [];
  return (
    <div>
      <PageHeader title={t('title')} sub={t('sub')} action={<Button icon={<Plus size={18} />} onClick={() => setEdit({ table: 'categories', row: { is_active: true } })}>{t('addCategory')}</Button>} />
      <div className="mb-4"><Switch checked={showHidden} onChange={setShowHidden} label={t('showHidden')} /></div>
      <div className="grid md:grid-cols-[minmax(260px,340px)_1fr] gap-5 items-start">
        <Card bare title={t('categories')} className="pb-2">
          <div className="p-3 pt-3">
            <SortableList items={cats} handleLabel={t('drag')} onReorder={(l) => reorder('categories', l)}
              render={(c, h) => <Row row={c} table="categories" handle={h} active={c.id === current?.id} onOpen={() => setSel(c.id)} />} />
          </div>
        </Card>
        {current && (
          <Card bare title={pick(current, 'name', locale)} action={<Button size="sm" variant="outline" icon={<Plus size={16} />} onClick={() => setEdit({ table: 'subcategories', row: { category_id: current.id, parent_id: null, is_active: true } })}>{t('addSub')}</Button>}>
            <div className="p-3">
              {tops.length === 0 && <p className="text-muted p-3">{t('noSubs')}</p>}
              <SortableList items={tops} handleLabel={t('drag')} onReorder={(l) => reorder('subcategories', l)}
                render={(s, h) => (
                  <div>
                    <Row row={s} table="subcategories" handle={h} />
                    <div className="ml-7">
                      <SortableList items={subsOf(s.id)} handleLabel={t('drag')} onReorder={(l) => reorder('subcategories', l)}
                        render={(c, h2) => <Row row={c} table="subcategories" handle={h2} />} />
                      <button className="text-[14px] text-accent font-semibold min-h-10 mb-2 inline-flex items-center gap-1" onClick={() => setEdit({ table: 'subcategories', row: { category_id: current.id, parent_id: s.id, is_active: true } })}>
                        <Plus size={15} />{t('addChild', { name: pick(s, 'name', locale) })}
                      </button>
                    </div>
                  </div>
                )} />
              <p className="text-[13px] text-muted mt-2">{t('dragHint')}</p>
            </div>
          </Card>
        )}
      </div>
      {edit && <EditDialog edit={edit} cats={cat.data.cats} subs={cat.data.subs} count={edit.row.id ? (edit.table === 'categories' ? countCat(edit.row.id) : countSub(edit.row.id)) : 0}
        onClose={() => setEdit(null)} onSaved={(id) => { setEdit(null); cat.reload(); if (edit.table === 'categories' && id) setSel(id); }} />}
    </div>
  );
}

function EditDialog({ edit, cats, subs, count, onClose, onSaved }: { edit: Edit; cats: Category[]; subs: Sub[]; count: number; onClose: () => void; onSaved: (id?: string) => void }) {
  const t = useTranslations('cats');
  const te = useTranslations();
  const locale = useLocale();
  const toast = useToast();
  const isCat = edit.table === 'categories';
  const [r, setR] = useState(edit.row);
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState<string | null>(null);
  const set = (p: Partial<Sub>) => setR({ ...r, ...p });
  const parents = subs.filter((s) => s.category_id === r.category_id && !s.parent_id && s.id !== r.id);
  const hasChildren = !!r.id && subs.some((s) => s.parent_id === r.id);
  const save = async () => {
    if (!r.name_en?.trim()) return setErr(t('nameRequired'));
    setBusy(true);
    const row: Record<string, unknown> = { name_en: r.name_en.trim(), name_hi: r.name_hi?.trim() || null, name_te: r.name_te?.trim() || null, name_hil: r.name_hil?.trim() || null, is_active: r.is_active ?? true };
    if (isCat) row.icon_url = r.icon_url ?? null;
    else Object.assign(row, { image_url: r.image_url ?? null, category_id: r.category_id, parent_id: r.parent_id || null });
    if (!r.id) {
      const list = isCat ? cats : subs.filter((s) => s.category_id === r.category_id && (s.parent_id ?? null) === (r.parent_id ?? null));
      row.sort = list.length ? Math.max(...list.map((x) => x.sort)) + 1 : 0;
    }
    const q = r.id ? sb().from(edit.table).update(row).eq('id', r.id).select('id').single() : sb().from(edit.table).insert(row).select('id').single();
    const { data, error } = await q;
    setBusy(false);
    if (error) return toast.error(error);
    toast.saved(); onSaved(data.id);
  };
  return (
    <Dialog open onClose={onClose} title={r.id ? t('editTitle') : isCat ? t('addCategory') : r.parent_id ? t('addChildTitle') : t('addSub')}
      footer={<><Button variant="outline" onClick={onClose}>{t('cancel')}</Button><Button busy={busy} onClick={save}>{t('save')}</Button></>}>
      <div className="grid gap-3">
        {(['en', 'hi', 'te', 'hil'] as const).map((l) => (
          <Field key={l} label={`${t('name')} — ${te(`prod.lang.${l}`)}`} required={l === 'en'} error={l === 'en' ? err : null}>
            <Input value={(r[`name_${l}`] as string | null) ?? ''} onChange={(e) => set({ [`name_${l}`]: e.target.value })} lang={l === 'hil' ? 'en' : l} />
          </Field>))}
        {!isCat && (
          <div className="grid sm:grid-cols-2 gap-3">
            <Field label={t('inCategory')}>
              <Select value={r.category_id} onChange={(e) => set({ category_id: e.target.value, parent_id: null })} disabled={hasChildren}>
                {cats.map((c) => <option key={c.id} value={c.id}>{pick(c, 'name', locale)}</option>)}
              </Select>
            </Field>
            <Field label={t('inside')} hint={hasChildren ? t('hasChildren') : undefined}>
              <Select value={r.parent_id ?? ''} onChange={(e) => set({ parent_id: e.target.value || null })} disabled={hasChildren}>
                <option value="">{t('topLevel')}</option>
                {parents.map((s) => <option key={s.id} value={s.id}>{pick(s, 'name', locale)}</option>)}
              </Select>
            </Field>
          </div>
        )}
        <Field label={t('image')}>
          <ImageInput value={(isCat ? r.icon_url : r.image_url) ?? null} folder={isCat ? 'categories' : 'subcategories'} aspect={1} max={600}
            onChange={(p) => set(isCat ? { icon_url: p } : { image_url: p })} />
        </Field>
        <Switch checked={r.is_active ?? true} onChange={(v) => set({ is_active: v })} label={t('active')} />
        {r.id && r.is_active === false && count > 0 && <p className="text-[14px] text-warning">{t('hideWarn', { n: count })}</p>}
      </div>
    </Dialog>
  );
}
