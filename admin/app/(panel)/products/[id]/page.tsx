'use client';
import { use, useEffect, useState } from 'react';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { useLocale, useTranslations } from 'next-intl';
import { z } from 'zod';
import { ArrowDown, ArrowUp, ImagePlus, Trash2, Check, ChevronLeft, ChevronRight, History, X } from 'lucide-react';
import { sb, mediaUrl } from '@/lib/supabase/client';
import { must, useData } from '@/lib/use-data';
import { useCatalog } from '@/lib/catalog';
import { inr, pick } from '@/lib/format';
import { uploadProductImage } from '@/lib/images';
import { useToast } from '@/components/toast';
import { useConfirm } from '@/components/confirm';
import { Button, Card, ErrorBox, Field, Input, Loading, PageHeader, Select, Spinner, Switch, Textarea, Thumb, cx } from '@/components/ui';
import { ProductPicker, type PickedProduct } from '@/components/pickers';

type Img = { id?: string; url: string; thumb_url: string | null; sort: number };
type Form = {
  code: string; name_en: string; name_hi: string; name_te: string; name_hil: string; category_id: string; sub_id: string; child_id: string;
  kind: 'machine' | 'spare' | 'accessory'; brand: string; retail_price: string; mrp: string; prices: Record<string, string>;
  opening: string; low_stock_at: string; pcs_per_ctn: string; min_wholesale_qty: string; show_to_retail: boolean; show_to_wholesale: boolean;
  specs_en: string; specs_hi: string; specs_te: string; specs_hil: string; warranty_months: string; is_active: boolean;
};
const STEPS = ['basic', 'photos', 'prices', 'stock', 'more'] as const;
type Step = (typeof STEPS)[number];

const schema = z.object({
  code: z.string().trim().min(1, 'required').max(20).regex(/^[A-Za-z0-9-]+$/, 'codeChars'),
  name_en: z.string().trim().min(2, 'required'),
  sub_id: z.string().min(1, 'pickSub'),
  retail_price: z.string().refine((v) => Number(v) > 0, 'priceAbove0'),
  mrp: z.string().refine((v) => v === '' || Number(v) > 0, 'priceAbove0'),
  low_stock_at: z.string().refine((v) => Number.isInteger(Number(v)) && Number(v) >= 0, 'wholeNumber'),
  min_wholesale_qty: z.string().refine((v) => Number.isInteger(Number(v)) && Number(v) >= 1, 'atLeast1'),
  pcs_per_ctn: z.string().refine((v) => v === '' || (Number.isInteger(Number(v)) && Number(v) >= 1), 'atLeast1'),
  opening: z.string().refine((v) => v === '' || (Number.isInteger(Number(v)) && Number(v) >= 0), 'wholeNumber'),
});
const stepOf: Record<string, Step> = { code: 'basic', name_en: 'basic', sub_id: 'basic', retail_price: 'prices', mrp: 'prices', low_stock_at: 'stock', min_wholesale_qty: 'stock', pcs_per_ctn: 'stock', opening: 'stock' };

export default function ProductPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = use(params);
  const isNew = id === 'new';
  const t = useTranslations('prod');
  const locale = useLocale();
  const router = useRouter();
  const toast = useToast();
  const confirm = useConfirm();
  const cat = useCatalog();
  const [step, setStep] = useState<Step>('basic');
  const [f, setF] = useState<Form | null>(null);
  const [imgs, setImgs] = useState<Img[]>([]);
  const [removedImgs, setRemovedImgs] = useState<string[]>([]);
  const [spares, setSpares] = useState<PickedProduct[]>([]);
  const [sections, setSections] = useState<string[]>([]);
  const [stock, setStock] = useState(0);
  const [errs, setErrs] = useState<Record<string, string>>({});
  const [busy, setBusy] = useState(false); const [uploading, setUploading] = useState(0);
  const [dirty, setDirty] = useState(false);
  const manual = useData(() => must<{ id: string; key: string; title_en: string; title_hi: string | null; title_te: string | null; title_hil: string | null }[]>(
    sb().from('home_sections').select('id, key, title_en, title_hi, title_te, title_hil').eq('mode', 'manual').order('sort')), []);

  useEffect(() => {
    if (!cat.data || f) return;
    (async () => {
      if (isNew) {
        const { data } = await sb().from('products').select('code').order('code', { ascending: false }).limit(500);
        const nums = (data ?? []).map((x) => x.code).filter((c) => /^\d+$/.test(c)).map(Number);
        const width = Math.max(5, ...(data ?? []).filter((x) => /^\d+$/.test(x.code)).map((x) => x.code.length));
        const next = String((nums.length ? Math.max(...nums) : 0) + 1).padStart(width, '0');
        setF({ code: next, name_en: '', name_hi: '', name_te: '', name_hil: '', category_id: '', sub_id: '', child_id: '', kind: 'machine', brand: '', retail_price: '', mrp: '',
          prices: {}, opening: '', low_stock_at: '5', pcs_per_ctn: '', min_wholesale_qty: '1', show_to_retail: true, show_to_wholesale: true,
          specs_en: '', specs_hi: '', specs_te: '', specs_hil: '', warranty_months: '', is_active: true });
        const low = await sb().from('settings').select('value').eq('key', 'low_stock_default').maybeSingle();
        if (low.data) setF((x) => x && { ...x, low_stock_at: String(low.data!.value) });
        return;
      }
      const p = await must<Record<string, unknown> & { subcategory_id: string; stock_qty: number }>(sb().from('products').select('*').eq('id', id).single());
      const [pr, im, sp, hs] = await Promise.all([
        must<{ price_category_id: string; price: number }[]>(sb().from('product_prices').select('price_category_id, price').eq('product_id', id)),
        must<Img[]>(sb().from('product_images').select('id, url, thumb_url, sort').eq('product_id', id).order('sort')),
        must<{ products: PickedProduct & { product_images: { thumb_url: string | null }[] } }[]>(sb().from('product_spares').select('products!product_spares_spare_id_fkey(id, code, name_en, retail_price, stock_qty, product_images(thumb_url))').eq('machine_id', id).order('sort')),
        must<{ section_id: string }[]>(sb().from('home_section_items').select('section_id').eq('product_id', id)),
      ]);
      const sub = cat.data!.subs.find((s) => s.id === p.subcategory_id);
      const top = sub?.parent_id ? cat.data!.subs.find((s) => s.id === sub.parent_id) : sub;
      const s = (k: string) => (p[k] == null ? '' : String(p[k]));
      setF({ code: s('code'), name_en: s('name_en'), name_hi: s('name_hi'), name_te: s('name_te'), name_hil: s('name_hil'), category_id: sub?.category_id ?? '',
        sub_id: top?.id ?? '', child_id: sub?.parent_id ? sub.id : '', kind: p.kind as Form['kind'], brand: s('brand'), retail_price: s('retail_price'), mrp: s('mrp'),
        prices: Object.fromEntries(pr.map((x) => [x.price_category_id, String(Number(x.price))])), opening: '', low_stock_at: s('low_stock_at'), pcs_per_ctn: s('pcs_per_ctn'),
        min_wholesale_qty: s('min_wholesale_qty'), show_to_retail: !!p.show_to_retail, show_to_wholesale: !!p.show_to_wholesale,
        specs_en: s('specs_en'), specs_hi: s('specs_hi'), specs_te: s('specs_te'), specs_hil: s('specs_hil'), warranty_months: s('warranty_months'), is_active: !!p.is_active });
      setStock(p.stock_qty); setImgs(im);
      setSpares(sp.map((x) => ({ ...x.products, thumb: x.products.product_images?.[0]?.thumb_url ?? null })));
      setSections(hs.map((x) => x.section_id));
    })().catch(toast.error);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [cat.data]);
  useEffect(() => {
    const h = (e: BeforeUnloadEvent) => { if (dirty) e.preventDefault(); };
    window.addEventListener('beforeunload', h); return () => window.removeEventListener('beforeunload', h);
  }, [dirty]);

  if (cat.error) return <ErrorBox error={cat.error} retry={cat.reload} />;
  if (!f || !cat.data) return <Loading />;
  const set = (patch: Partial<Form>) => { setF({ ...f, ...patch }); setDirty(true); };
  const subs = cat.data.subs.filter((s) => s.category_id === f.category_id && !s.parent_id && (s.is_active || s.id === f.sub_id));
  const children = cat.data.subs.filter((s) => s.parent_id === f.sub_id && (s.is_active || s.id === f.child_id));
  const pcs = cat.data.pcs;
  const E = (k: string) => (errs[k] ? t(`v.${errs[k]}`) : null);

  const validate = () => {
    const r = schema.safeParse(f);
    const e: Record<string, string> = {};
    if (!r.success) r.error.issues.forEach((i) => { e[String(i.path[0])] ??= i.message; });
    pcs.forEach((p) => { const v = f.prices[p.id]; if (v !== undefined && v !== '' && !(Number(v) > 0)) e[`pc_${p.id}`] = 'priceAbove0'; });
    setErrs(e);
    const first = Object.keys(e)[0];
    if (first) setStep(stepOf[first] ?? (first.startsWith('pc_') ? 'prices' : 'basic'));
    return !first;
  };
  const onFiles = async (files: FileList | File[]) => {
    const list = [...files].filter((x) => x.type.startsWith('image/'));
    setUploading((n) => n + list.length);
    for (const file of list) {
      try {
        const up = await uploadProductImage(file, `products/${f.code || 'new'}`, f.name_en || f.code);
        setImgs((cur) => [...cur, { ...up, sort: cur.length }]); setDirty(true);
      } catch (e) { toast.error(e); }
      setUploading((n) => n - 1);
    }
  };
  const moveImg = (i: number, d: -1 | 1) => { const a = [...imgs]; const j = i + d; if (j < 0 || j >= a.length) return; [a[i], a[j]] = [a[j], a[i]]; setImgs(a.map((x, k) => ({ ...x, sort: k }))); setDirty(true); };

  const save = async () => {
    if (!validate()) return;
    setBusy(true);
    try {
      const row = {
        code: f.code.trim(), name_en: f.name_en.trim(), name_hi: f.name_hi.trim() || null, name_te: f.name_te.trim() || null, name_hil: f.name_hil.trim() || null,
        subcategory_id: f.child_id || f.sub_id, kind: f.kind, brand: f.brand.trim() || null, retail_price: Number(f.retail_price), mrp: f.mrp ? Number(f.mrp) : null,
        low_stock_at: Number(f.low_stock_at), pcs_per_ctn: f.pcs_per_ctn ? Number(f.pcs_per_ctn) : null, min_wholesale_qty: Number(f.min_wholesale_qty),
        show_to_retail: f.show_to_retail, show_to_wholesale: f.show_to_wholesale, specs_en: f.specs_en.trim() || null, specs_hi: f.specs_hi.trim() || null,
        specs_te: f.specs_te.trim() || null, specs_hil: f.specs_hil.trim() || null, warranty_months: f.warranty_months ? Number(f.warranty_months) : null, is_active: f.is_active,
      };
      let pid = id;
      if (isNew) {
        const { data, error } = await sb().from('products').insert(row).select('id').single(); if (error) throw error;
        pid = data.id;
        if (Number(f.opening) > 0) { const r = await sb().rpc('admin_add_stock', { p_product: pid, p_qty: Number(f.opening), p_reason: 'purchase', p_note: 'Opening stock' }); if (r.error) throw r.error; }
      } else {
        const { error } = await sb().from('products').update(row).eq('id', id); if (error) throw error;
      }
      const prices = Object.fromEntries(Object.entries(f.prices).filter(([, v]) => v !== '' && Number(v) > 0).map(([k, v]) => [k, Number(v)]));
      if (Object.keys(prices).length) { const r = await sb().rpc('admin_save_prices', { p_product: pid, p_retail: null, p_prices: prices }); if (r.error) throw r.error; }
      // photos
      if (removedImgs.length) await sb().from('product_images').delete().in('id', removedImgs);
      for (const im of imgs) {
        if (im.id) await sb().from('product_images').update({ sort: im.sort }).eq('id', im.id);
        else { const r = await sb().from('product_images').insert({ product_id: pid, url: im.url, thumb_url: im.thumb_url, sort: im.sort }); if (r.error) throw r.error; }
      }
      // spare parts and home sections
      await sb().from('product_spares').delete().eq('machine_id', pid);
      if (spares.length) { const r = await sb().from('product_spares').insert(spares.map((s, i) => ({ machine_id: pid, spare_id: s.id, sort: i }))); if (r.error) throw r.error; }
      const mids = (manual.data ?? []).map((m) => m.id);
      if (mids.length) await sb().from('home_section_items').delete().eq('product_id', pid).in('section_id', mids.filter((m) => !sections.includes(m)));
      for (const s of sections) await sb().from('home_section_items').upsert({ section_id: s, product_id: pid }, { onConflict: 'section_id,product_id', ignoreDuplicates: true });
      setDirty(false);
      (isNew ? toast.party : toast.saved)();
      if (isNew) router.replace(`/products/${pid}`); else { setRemovedImgs([]); const im = await must<Img[]>(sb().from('product_images').select('id, url, thumb_url, sort').eq('product_id', pid).order('sort')); setImgs(im); }
    } catch (e) { toast.error(e); }
    setBusy(false);
  };
  const hide = async () => {
    if (!(await confirm({ title: t('hideTitle', { code: f.code }), text: t('hideText'), danger: true, yes: t('hide') }))) return;
    const { error } = await sb().from('products').update({ is_active: false }).eq('id', id);
    if (error) return toast.error(error);
    toast.saved(t('hiddenNow')); setF({ ...f, is_active: false });
  };
  const si = STEPS.indexOf(step);
  // a plain function, not a component: a component made inside render remounts the inputs on every key press
  const langBoxes = ({ base, area }: { base: 'name' | 'specs'; area?: boolean }) => (
    <div className="grid sm:grid-cols-2 gap-3">
      {(['en', 'hi', 'te', 'hil'] as const).map((l) => {
        const k = `${base}_${l}` as keyof Form;
        const C = area ? Textarea : Input;
        return (
          <Field key={l} label={`${t(`f.${base}`)} — ${t(`lang.${l}`)}`} required={l === 'en' && base === 'name'} error={l === 'en' ? E(k) : null}>
            <C value={f[k] as string} onChange={(e: React.ChangeEvent<HTMLInputElement & HTMLTextAreaElement>) => set({ [k]: e.target.value } as Partial<Form>)} rows={area ? 4 : undefined}
              lang={l === 'hil' ? 'en' : l} className={l === 'en' && base === 'name' ? 'uppercase' : ''} />
          </Field>);
      })}
    </div>
  );

  return (
    <div className="pb-44 md:pb-24">
      <Link href="/products" className="text-accent font-semibold text-sm">← {t('title')}</Link>
      <PageHeader title={isNew ? t('add') : <span className="flex items-center gap-3 flex-wrap">{f.name_en || f.code}<span className="code text-[14px] bg-surface2 rounded-sm px-1.5 py-0.5 normal-case">#{f.code}</span>{!f.is_active && <span className="text-[14px] text-danger normal-case">{t('hidden')}</span>}</span>}
        action={!isNew && <>
          <Link href={`/stock?q=${f.code}`}><Button variant="outline" icon={<History size={18} />}>{t('stockAndHistory')}</Button></Link>
          {f.is_active ? <Button variant="ghost" className="text-danger" icon={<Trash2 size={18} />} onClick={hide}>{t('hide')}</Button>
            : <Button variant="outline" onClick={() => set({ is_active: true })}>{t('restore')}</Button>}
        </>} />

      <ol className="flex gap-1 mb-5 overflow-x-auto">
        {STEPS.map((s, i) => {
          const bad = Object.keys(errs).some((k) => (stepOf[k] ?? (k.startsWith('pc_') ? 'prices' : '')) === s);
          return (
            <li key={s} className="flex-1 min-w-[120px]">
              <button onClick={() => setStep(s)} className={cx('w-full text-left px-3 py-2 rounded-icon border', step === s ? 'bg-primary text-on-primary border-primary' : 'bg-surface border-line', bad && 'border-danger')}>
                <span className="text-[12px] opacity-80">{t('stepN', { n: i + 1 })}</span>
                <span className="block font-semibold">{t(`step.${s}`)}</span>
              </button>
            </li>);
        })}
      </ol>

      {step === 'basic' && (
        <Card>
          <div className="grid gap-4">
            <div className="grid sm:grid-cols-3 gap-3">
              <Field label={t('code')} required error={E('code')} hint={isNew ? t('codeHint') : undefined}><Input value={f.code} onChange={(e) => set({ code: e.target.value.toUpperCase() })} className="code text-[15px]" /></Field>
              <Field label={t('kind')} required>
                <Select value={f.kind} onChange={(e) => set({ kind: e.target.value as Form['kind'] })}>{(['machine', 'spare', 'accessory'] as const).map((k) => <option key={k} value={k}>{t(`kinds.${k}`)}</option>)}</Select>
              </Field>
              <Field label={t('brand')}><Input value={f.brand} onChange={(e) => set({ brand: e.target.value })} /></Field>
            </div>
            {langBoxes({ base: 'name' })}
            <p className="text-[13px] text-muted -mt-2">{t('nameHint')}</p>
            <div className="grid sm:grid-cols-3 gap-3">
              <Field label={t('category')} required>
                <Select value={f.category_id} onChange={(e) => set({ category_id: e.target.value, sub_id: '', child_id: '' })}>
                  <option value="">—</option>{cat.data.cats.filter((c) => c.is_active || c.id === f.category_id).map((c) => <option key={c.id} value={c.id}>{pick(c, 'name', locale)}</option>)}
                </Select>
              </Field>
              <Field label={t('subcategory')} required error={E('sub_id')}>
                <Select value={f.sub_id} onChange={(e) => set({ sub_id: e.target.value, child_id: '' })} disabled={!f.category_id}>
                  <option value="">—</option>{subs.map((s) => <option key={s.id} value={s.id}>{pick(s, 'name', locale)}</option>)}
                </Select>
              </Field>
              {children.length > 0 && (
                <Field label={t('child')}>
                  <Select value={f.child_id} onChange={(e) => set({ child_id: e.target.value })}>
                    <option value="">{t('noChild')}</option>{children.map((s) => <option key={s.id} value={s.id}>{pick(s, 'name', locale)}</option>)}
                  </Select>
                </Field>
              )}
            </div>
          </div>
        </Card>
      )}

      {step === 'photos' && (
        <Card>
          <label onDragOver={(e) => e.preventDefault()} onDrop={(e) => { e.preventDefault(); onFiles(e.dataTransfer.files); }}
            className="flex flex-col items-center justify-center gap-2 border-2 border-dashed border-line rounded-card p-8 cursor-pointer hover:bg-surface2 mb-4">
            <ImagePlus size={30} className="text-muted" /><span className="font-semibold">{t('dropPhotos')}</span><span className="text-[13px] text-muted">{t('photoHint')}</span>
            <input type="file" accept="image/*" multiple className="hidden" onChange={(e) => e.target.files && onFiles(e.target.files)} />
          </label>
          {uploading > 0 && <p className="flex items-center gap-2 mb-3 text-text2"><Spinner />{t('uploading', { n: uploading })}</p>}
          {imgs.length === 0 ? <p className="text-muted">{t('noPhotos')}</p> : (
            <div className="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-5 gap-3">
              {imgs.map((im, i) => (
                <figure key={im.url} className="bg-tile rounded-card border border-line overflow-hidden">
                  <img src={mediaUrl(im.thumb_url ?? im.url)!} alt="" className="w-full aspect-square object-contain" />
                  <figcaption className="flex items-center justify-between p-1 bg-surface">
                    <span className="text-[12px] px-1 font-semibold">{i === 0 ? t('mainPhoto') : i + 1}</span>
                    <span className="flex">
                      <button className="w-9 h-9 inline-flex items-center justify-center" aria-label={t('moveUp')} onClick={() => moveImg(i, -1)} disabled={i === 0}><ArrowUp size={16} /></button>
                      <button className="w-9 h-9 inline-flex items-center justify-center" aria-label={t('moveDown')} onClick={() => moveImg(i, 1)} disabled={i === imgs.length - 1}><ArrowDown size={16} /></button>
                      <button className="w-9 h-9 inline-flex items-center justify-center text-danger" aria-label={t('removePhoto')}
                        onClick={() => { if (im.id) setRemovedImgs([...removedImgs, im.id]); setImgs(imgs.filter((_, k) => k !== i).map((x, k) => ({ ...x, sort: k }))); setDirty(true); }}><Trash2 size={16} /></button>
                    </span>
                  </figcaption>
                </figure>))}
            </div>
          )}
        </Card>
      )}

      {step === 'prices' && (
        <Card>
          <div className="grid gap-4 max-w-2xl">
            <div className="grid sm:grid-cols-2 gap-3">
              <Field label={t('retailPrice')} required error={E('retail_price')}><Input type="number" min="0.01" step="0.01" inputMode="decimal" value={f.retail_price} onChange={(e) => set({ retail_price: e.target.value })} /></Field>
              <Field label={t('mrp')} error={E('mrp')} hint={t('mrpHint')}><Input type="number" min="0.01" step="0.01" inputMode="decimal" value={f.mrp} onChange={(e) => set({ mrp: e.target.value })} /></Field>
            </div>
            <div className="rounded-card bg-surface2 p-3 text-[14px]">{t('priceCatNote')}</div>
            <div className="grid sm:grid-cols-2 gap-3">
              {pcs.map((p) => {
                const v = f.prices[p.id] ?? '';
                const above = v !== '' && Number(v) > Number(f.retail_price || 0) && Number(f.retail_price) > 0;
                return (
                  <Field key={p.id} label={`${p.name} ₹`} error={E(`pc_${p.id}`)} hint={above ? <span className="text-warning font-semibold">{t('aboveRetail')}</span> : (v === '' ? t('sameAsRetail', { price: f.retail_price ? inr(f.retail_price) : '—' }) : undefined)}>
                    <Input type="number" min="0.01" step="0.01" inputMode="decimal" placeholder={f.retail_price} value={v} onChange={(e) => set({ prices: { ...f.prices, [p.id]: e.target.value } })} />
                  </Field>);
              })}
            </div>
          </div>
        </Card>
      )}

      {step === 'stock' && (
        <Card>
          <div className="grid sm:grid-cols-2 gap-3 max-w-2xl">
            {isNew ? <Field label={t('opening')} error={E('opening')} hint={t('openingHint')}><Input type="number" min={0} inputMode="numeric" value={f.opening} onChange={(e) => set({ opening: e.target.value })} /></Field>
              : <Field label={t('currentStock')} hint={<Link href={`/stock?q=${f.code}`} className="text-accent underline">{t('changeStockThere')}</Link>}><Input value={stock} readOnly className="opacity-80" /></Field>}
            <Field label={t('alertLevel')} required error={E('low_stock_at')} hint={t('alertHint')}><Input type="number" min={0} inputMode="numeric" value={f.low_stock_at} onChange={(e) => set({ low_stock_at: e.target.value })} /></Field>
            <Field label={t('pcsCtn')} error={E('pcs_per_ctn')}><Input type="number" min={1} inputMode="numeric" value={f.pcs_per_ctn} onChange={(e) => set({ pcs_per_ctn: e.target.value })} /></Field>
            <Field label={t('minWholesale')} required error={E('min_wholesale_qty')} hint={t('minWholesaleHint')}><Input type="number" min={1} inputMode="numeric" value={f.min_wholesale_qty} onChange={(e) => set({ min_wholesale_qty: e.target.value })} /></Field>
            <div className="sm:col-span-2 grid gap-1">
              <Switch checked={f.show_to_retail} onChange={(v) => set({ show_to_retail: v })} label={t('showRetail')} />
              <Switch checked={f.show_to_wholesale} onChange={(v) => set({ show_to_wholesale: v })} label={t('showWholesale')} />
            </div>
          </div>
        </Card>
      )}

      {step === 'more' && (
        <div className="grid gap-4">
          <Card title={t('specs')}>
            <p className="text-[13px] text-muted mb-3">{t('specsHint')}</p>
            {langBoxes({ base: 'specs', area: true })}
            <Field label={t('warranty')} className="mt-3 max-w-xs"><Input type="number" min={0} inputMode="numeric" value={f.warranty_months} onChange={(e) => set({ warranty_months: e.target.value })} /></Field>
          </Card>
          {f.kind === 'machine' && (
            <Card title={t('spares')}>
              <p className="text-[13px] text-muted mb-3">{t('sparesHint')}</p>
              <div className="max-w-md"><ProductPicker onPick={(p) => { if (!spares.some((s) => s.id === p.id) && p.id !== id) { setSpares([...spares, p]); setDirty(true); } }} /></div>
              <ul className="grid gap-2 mt-3">
                {spares.map((s) => (
                  <li key={s.id} className="flex items-center gap-3 bg-bg rounded-card p-2">
                    <Thumb path={s.thumb} size={36} /><span className="flex-1"><span className="code text-accent">#{s.code}</span> {s.name_en}</span>
                    <button className="w-11 h-11 inline-flex items-center justify-center text-danger" aria-label={t('removePhoto')} onClick={() => { setSpares(spares.filter((x) => x.id !== s.id)); setDirty(true); }}><X size={16} /></button>
                  </li>))}
              </ul>
            </Card>
          )}
          <Card title={t('homeSections')}>
            <p className="text-[13px] text-muted mb-3">{t('homeSectionsHint')}</p>
            <div className="flex flex-wrap gap-2">
              {manual.data?.map((m) => {
                const on = sections.includes(m.id);
                return <button key={m.id} onClick={() => { setSections(on ? sections.filter((x) => x !== m.id) : [...sections, m.id]); setDirty(true); }}
                  className={cx('h-11 px-4 rounded-chip border font-semibold inline-flex items-center gap-2', on ? 'bg-primary text-on-primary border-primary' : 'bg-surface border-line')}>{on && <Check size={16} />}{pick(m, 'title', locale)}</button>;
              })}
            </div>
          </Card>
        </div>
      )}

      <div className="fixed bottom-20 md:bottom-0 left-0 md:left-[248px] right-0 z-20 bg-surface/95 border-t border-line px-4 md:px-8 py-3 flex items-center gap-2 no-print">
        <Button variant="outline" disabled={si === 0} onClick={() => setStep(STEPS[si - 1])} icon={<ChevronLeft size={18} />}>{t('back')}</Button>
        {si < STEPS.length - 1 && <Button variant="outline" onClick={() => setStep(STEPS[si + 1])}>{t('next')}<ChevronRight size={18} /></Button>}
        <div className="flex-1" />
        {dirty && <span className="text-[13px] text-warning hidden sm:inline">{t('unsaved')}</span>}
        <Button busy={busy} disabled={uploading > 0} onClick={save} icon={<Check size={18} />}>{isNew ? t('saveProduct') : t('save')}</Button>
      </div>
    </div>
  );
}
