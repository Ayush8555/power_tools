'use client';
import { useState } from 'react';
import Link from 'next/link';
import { useTranslations } from 'next-intl';
import { Info, Pencil, Plus, Trash2 } from 'lucide-react';
import { sb } from '@/lib/supabase/client';
import { must, useData } from '@/lib/use-data';
import type { PriceCat } from '@/lib/catalog';
import { useToast } from '@/components/toast';
import { useConfirm } from '@/components/confirm';
import { Button, Dialog, ErrorBox, Field, Input, Loading, PageHeader, Select, Switch, Textarea } from '@/components/ui';
import { SortableList } from '@/components/sortable';

type Row = PriceCat & { color: string | null; customers: number };

export default function PriceCategoriesPage() {
  const t = useTranslations('pcat');
  const toast = useToast();
  const confirm = useConfirm();
  const [showHidden, setShowHidden] = useState(false);
  const [edit, setEdit] = useState<Partial<Row> | null>(null);
  const [del, setDel] = useState<Row | null>(null);
  const d = useData(async () => {
    const [pcs, cs] = await Promise.all([
      must<Row[]>(sb().from('price_categories').select('*').order('sort').order('name')),
      must<{ price_category_id: string | null }[]>(sb().from('customers').select('price_category_id').neq('status', 'deleted')),
    ]);
    const n = new Map<string, number>(); cs.forEach((c) => c.price_category_id && n.set(c.price_category_id, (n.get(c.price_category_id) ?? 0) + 1));
    return pcs.map((p) => ({ ...p, customers: n.get(p.id) ?? 0 }));
  }, []);
  if (d.error) return <ErrorBox error={d.error} retry={d.reload} />;
  if (!d.data) return <Loading />;
  const list = d.data.filter((p) => showHidden || p.is_active);

  const reorder = async (next: Row[]) => {
    const prev = d.data!;
    d.setData([...next.map((x, i) => ({ ...x, sort: i })), ...prev.filter((p) => !next.some((n) => n.id === p.id))]);
    const res = await Promise.all(next.map((x, i) => sb().from('price_categories').update({ sort: i }).eq('id', x.id)));
    const bad = res.find((r) => r.error); if (bad) { toast.error(bad.error); d.setData(prev); } else toast.saved(t('orderSaved'));
  };
  const restore = async (p: Row) => {
    const { error } = await sb().from('price_categories').update({ is_active: true }).eq('id', p.id);
    if (error) return toast.error(error); toast.saved(); d.reload();
  };
  const makeDefault = async (p: Row) => {
    if (!(await confirm({ title: t('defaultTitle', { name: p.name }), text: t('defaultText'), yes: t('makeDefault') }))) return;
    const a = await sb().from('price_categories').update({ is_default: false }).eq('is_default', true);
    const b = await sb().from('price_categories').update({ is_default: true }).eq('id', p.id);
    if (a.error || b.error) return toast.error(a.error ?? b.error); toast.saved(); d.reload();
  };

  return (
    <div>
      <PageHeader title={t('title')} action={<Button icon={<Plus size={18} />} onClick={() => setEdit({ is_active: true })}>{t('add')}</Button>} />
      <div className="flex items-start gap-3 rounded-card bg-surface2 border border-line p-3 mb-4 text-[15px]">
        <Info size={20} className="text-accent shrink-0 mt-0.5" /><p>{t('note')}</p>
      </div>
      <div className="mb-3"><Switch checked={showHidden} onChange={setShowHidden} label={t('showHidden')} /></div>
      <SortableList items={list} handleLabel={t('drag')} onReorder={reorder} render={(p, h) => (
        <div className={`flex items-center gap-2 rounded-card border border-line bg-surface mb-2 pr-1 ${p.is_active ? '' : 'opacity-60'}`}>
          {h}
          <span className="w-3 h-8 rounded-sm shrink-0" style={{ background: p.color ?? 'var(--color-line)' }} />
          <button className="flex-1 text-left py-2 min-h-11" onClick={() => setEdit(p)}>
            <span className="font-semibold">{p.name}</span>
            {p.is_default && <span className="ml-2 text-[12px] font-semibold rounded-chip px-2 py-0.5 bg-accent/15 text-accent">{t('default')}</span>}
            {!p.is_active && <span className="ml-2 text-[13px] text-danger">{t('hidden')}</span>}
            {p.note && <span className="block text-[13px] text-text2">{p.note}</span>}
          </button>
          <Link href={`/customers?pc=${p.id}`} className="text-[14px] font-semibold text-accent px-2 whitespace-nowrap">{t('nCustomers', { n: p.customers })}</Link>
          {p.is_active && !p.is_default && <Button size="sm" variant="ghost" className="hidden sm:inline-flex" onClick={() => makeDefault(p)}>{t('makeDefault')}</Button>}
          <button className="w-11 h-11 inline-flex items-center justify-center text-text2" aria-label={t('edit')} onClick={() => setEdit(p)}><Pencil size={17} /></button>
          {p.is_active ? (!p.is_default && <button className="w-11 h-11 inline-flex items-center justify-center text-danger" aria-label={t('delete')} onClick={() => setDel(p)}><Trash2 size={17} /></button>)
            : <Button size="sm" variant="outline" onClick={() => restore(p)}>{t('restore')}</Button>}
        </div>
      )} />
      <p className="text-[13px] text-muted mt-2">{t('dragHint')}</p>
      {edit && <EditDialog row={edit} count={d.data.length} onClose={() => setEdit(null)} onSaved={() => { setEdit(null); d.reload(); }} />}
      {del && <DeleteDialog row={del} others={d.data.filter((p) => p.is_active && p.id !== del.id)} onClose={() => setDel(null)} onDone={() => { setDel(null); d.reload(); }} />}
    </div>
  );
}

const COLORS = ['#1F4E79', '#C8102E', '#2E7D32', '#E0A100', '#6A1B9A', '#00838F', '#5D4037', '#546E7A'];

function EditDialog({ row, count, onClose, onSaved }: { row: Partial<Row>; count: number; onClose: () => void; onSaved: () => void }) {
  const t = useTranslations('pcat');
  const toast = useToast();
  const [r, setR] = useState(row);
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState<string | null>(null);
  const save = async () => {
    if (!r.name?.trim()) return setErr(t('nameRequired'));
    setBusy(true);
    const v = { name: r.name.trim(), note: r.note?.trim() || null, color: r.color ?? null };
    const { error } = r.id ? await sb().from('price_categories').update(v).eq('id', r.id) : await sb().from('price_categories').insert({ ...v, sort: count });
    setBusy(false);
    if (error) return toast.error(error);
    toast.saved(r.id ? undefined : t('addedNote')); onSaved();
  };
  return (
    <Dialog open onClose={onClose} title={r.id ? t('editTitle') : t('add')} footer={<><Button variant="outline" onClick={onClose}>{t('cancel')}</Button><Button busy={busy} onClick={save}>{t('save')}</Button></>}>
      <div className="grid gap-3">
        <Field label={t('name')} required error={err} hint={t('nameHint')}><Input value={r.name ?? ''} onChange={(e) => setR({ ...r, name: e.target.value })} autoFocus /></Field>
        <Field label={t('noteLabel')}><Textarea rows={2} value={r.note ?? ''} onChange={(e) => setR({ ...r, note: e.target.value })} /></Field>
        <Field label={t('color')}>
          <div className="flex flex-wrap gap-2">
            {COLORS.map((c) => <button key={c} type="button" aria-label={c} onClick={() => setR({ ...r, color: c })}
              className={`w-11 h-11 rounded-icon border-2 ${r.color === c ? 'border-text' : 'border-transparent'}`} style={{ background: c }} />)}
          </div>
        </Field>
        {!r.id && <p className="text-[14px] text-text2">{t('prefillNote')}</p>}
      </div>
    </Dialog>
  );
}

function DeleteDialog({ row, others, onClose, onDone }: { row: Row; others: Row[]; onClose: () => void; onDone: () => void }) {
  const t = useTranslations('pcat');
  const toast = useToast();
  const [to, setTo] = useState(others.find((o) => o.is_default)?.id ?? others[0]?.id ?? '');
  const [busy, setBusy] = useState(false);
  const go = async () => {
    setBusy(true);
    const { error } = await sb().rpc('admin_delete_price_category', { p_id: row.id, p_move_to: row.customers ? to : null });
    setBusy(false);
    if (error) return toast.error(error);
    toast.saved(t('deleted')); onDone();
  };
  return (
    <Dialog open onClose={onClose} title={t('deleteTitle', { name: row.name })}
      footer={<><Button variant="outline" onClick={onClose}>{t('cancel')}</Button><Button variant="danger" busy={busy} disabled={row.customers > 0 && !to} onClick={go}>{t('delete')}</Button></>}>
      <div className="grid gap-3">
        {row.customers > 0 ? (<>
          <p>{t('moveText', { n: row.customers })}</p>
          <Field label={t('moveTo')} required>
            <Select value={to} onChange={(e) => setTo(e.target.value)}>{others.map((o) => <option key={o.id} value={o.id}>{o.name}</option>)}</Select>
          </Field>
        </>) : <p>{t('noCustomers')}</p>}
        <p className="text-[14px] text-text2">{t('deleteNote')}</p>
      </div>
    </Dialog>
  );
}
