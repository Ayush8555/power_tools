'use client';
import { useEffect, useState } from 'react';
import { useLocale, useTranslations } from 'next-intl';
import { FileText, Pencil, Plus, Search, Trash2, X } from 'lucide-react';
import { sb, mediaUrl } from '@/lib/supabase/client';
import { must, useData } from '@/lib/use-data';
import { date } from '@/lib/format';
import { uploadPdf } from '@/lib/images';
import { useToast } from '@/components/toast';
import { useConfirm } from '@/components/confirm';
import { Button, Card, Dialog, Empty, ErrorBox, Field, Input, Loading, PageHeader, Spinner, Switch, Tabs, Thumb, cx } from '@/components/ui';
import { SortableList } from '@/components/sortable';
import { ImageInput } from '@/components/image-input';
import { ProductPicker, type PickedProduct } from '@/components/pickers';
import { LangFields, LinkPicker, PhoneFrame, AudiencePicker, fromLocal, linkOk, textIn, toLocal, type Audience, type Lang, type LinkType } from '@/components/compose';
import { useShopName } from '@/lib/shop';

type Banner = { id: string; image_url: string; title_en: string | null; title_hi: string | null; title_te: string | null; title_hil: string | null;
  link_type: LinkType; link_value: string | null; audience: 'all' | 'retail' | 'wholesale'; starts_at: string | null; ends_at: string | null; sort: number; is_active: boolean };
type Section = { id: string; key: string; title_en: string; title_hi: string | null; title_te: string | null; title_hil: string | null; mode: 'auto' | 'manual'; sort: number; is_active: boolean };
type Catalogue = { id: string; title_en: string; title_hi: string | null; title_te: string | null; title_hil: string | null; pdf_url: string; cover_url: string | null; sort: number; is_active: boolean };

export default function HomeBannersPage() {
  const t = useTranslations('home');
  const [tab, setTab] = useState<'banners' | 'sections' | 'catalogues'>('banners');
  return (
    <div>
      <PageHeader title={t('title')} />
      <Tabs value={tab} onChange={setTab} items={[{ key: 'banners', label: t('tabs.banners') }, { key: 'sections', label: t('tabs.sections') }, { key: 'catalogues', label: t('tabs.catalogues') }]} />
      {tab === 'banners' && <Banners />}
      {tab === 'sections' && <Sections />}
      {tab === 'catalogues' && <Catalogues />}
    </div>
  );
}

const stateOf = (b: { is_active: boolean; starts_at: string | null; ends_at: string | null }) => {
  const now = Date.now();
  if (!b.is_active) return 'off';
  if (b.starts_at && new Date(b.starts_at).getTime() > now) return 'scheduled';
  if (b.ends_at && new Date(b.ends_at).getTime() < now) return 'ended';
  return 'live';
};
const stateColor: Record<string, string> = { live: 'text-success', scheduled: 'text-accent', ended: 'text-muted', off: 'text-muted' };

async function saveOrder(table: string, list: { id: string }[]) {
  const res = await Promise.all(list.map((x, i) => sb().from(table).update({ sort: i }).eq('id', x.id)));
  return res.find((r) => r.error)?.error ?? null;
}

/* ------------------------------------------------------------------ banners */
function Banners() {
  const t = useTranslations('home');
  const toast = useToast();
  const confirm = useConfirm();
  const d = useData(() => must<Banner[]>(sb().from('banners').select('*').order('sort').order('created_at')), []);
  const [edit, setEdit] = useState<Partial<Banner> | null>(null);
  if (d.error) return <ErrorBox error={d.error} retry={d.reload} />;
  if (!d.data) return <Loading />;
  const reorder = async (l: Banner[]) => { const prev = d.data!; d.setData(l); const e = await saveOrder('banners', l); if (e) { toast.error(e); d.setData(prev); } else toast.saved(t('orderSaved')); };
  const toggle = async (b: Banner, v: boolean) => {
    const { error } = await sb().from('banners').update({ is_active: v }).eq('id', b.id);
    if (error) return toast.error(error); d.setData(d.data!.map((x) => (x.id === b.id ? { ...x, is_active: v } : x))); toast.saved();
  };
  const remove = async (b: Banner) => {
    if (!(await confirm({ title: t('deleteBanner'), text: t('deleteBannerText'), danger: true, yes: t('delete') }))) return;
    const { error } = await sb().from('banners').delete().eq('id', b.id);
    if (error) return toast.error(error); d.setData(d.data!.filter((x) => x.id !== b.id)); toast.saved();
  };
  const live = d.data.filter((b) => stateOf(b) === 'live').length;
  return (
    <div>
      <div className="flex flex-wrap items-center justify-between gap-3 mb-3">
        <p className="text-[14px] text-text2 max-w-2xl">{t('bannerNote')}</p>
        <Button icon={<Plus size={18} />} onClick={() => setEdit({ link_type: 'none', audience: 'all', is_active: true })}>{t('addBanner')}</Button>
      </div>
      {live === 0 && d.data.length > 0 && <p className="rounded-card bg-surface2 p-3 mb-3 text-[14px]">{t('noLive')}</p>}
      {d.data.length === 0 ? <Empty text={t('noBanners')} /> : (
        <SortableList items={d.data} handleLabel={t('drag')} onReorder={reorder} render={(b, h) => {
          const s = stateOf(b);
          return (
            <div className="flex flex-wrap items-center gap-3 rounded-card border border-line bg-surface mb-2 pr-2 py-1">
              {h}
              <button onClick={() => setEdit(b)} className="shrink-0"><img src={mediaUrl(b.image_url)!} alt="" className="w-[160px] aspect-[16/7] object-cover rounded-sm bg-tile" /></button>
              <div className="flex-1 min-w-[180px]">
                <div className="font-semibold">{b.title_en || <span className="text-muted">{t('noTitle')}</span>}</div>
                <div className="text-[13px] text-text2">{t(`aud.${b.audience}`)} · {b.starts_at || b.ends_at ? `${b.starts_at ? date(b.starts_at) : '…'} – ${b.ends_at ? date(b.ends_at) : '…'}` : t('always')}</div>
                <div className={cx('text-[13px] font-semibold', stateColor[s])}>{t(`state.${s}`)}</div>
              </div>
              <Switch checked={b.is_active} onChange={(v) => toggle(b, v)} label={<span className="sr-only">{t('on')}</span>} />
              <button className="w-11 h-11 inline-flex items-center justify-center" aria-label={t('edit')} onClick={() => setEdit(b)}><Pencil size={17} /></button>
              <button className="w-11 h-11 inline-flex items-center justify-center text-danger" aria-label={t('delete')} onClick={() => remove(b)}><Trash2 size={17} /></button>
            </div>);
        }} />
      )}
      {edit && <BannerDialog row={edit} count={d.data.length} onClose={() => setEdit(null)} onSaved={() => { setEdit(null); d.reload(); }} />}
    </div>
  );
}

function BannerDialog({ row, count, onClose, onSaved }: { row: Partial<Banner>; count: number; onClose: () => void; onSaved: () => void }) {
  const t = useTranslations('home');
  const toast = useToast();
  const [r, setR] = useState(row);
  const [lang, setLang] = useState<Lang>('en');
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState<string | null>(null);
  const set = (p: Partial<Banner>) => setR((x) => ({ ...x, ...p }));
  const save = async () => {
    if (!r.image_url) return setErr(t('needImage'));
    if (!linkOk(r.link_type ?? 'none', r.link_value ?? null)) return setErr(t('needLink'));
    if (r.starts_at && r.ends_at && r.ends_at <= r.starts_at) return setErr(t('endAfterStart'));
    setErr(null); setBusy(true);
    const v = { image_url: r.image_url, title_en: r.title_en?.trim() || null, title_hi: r.title_hi?.trim() || null, title_te: r.title_te?.trim() || null, title_hil: r.title_hil?.trim() || null,
      link_type: r.link_type ?? 'none', link_value: r.link_type === 'none' ? null : r.link_value?.trim() || null, audience: r.audience ?? 'all',
      starts_at: r.starts_at ?? null, ends_at: r.ends_at ?? null, is_active: r.is_active ?? true };
    const { error } = r.id ? await sb().from('banners').update(v).eq('id', r.id) : await sb().from('banners').insert({ ...v, sort: count });
    setBusy(false); if (error) return toast.error(error); toast.saved(); onSaved();
  };
  const title = textIn(r, 'title', lang);
  return (
    <Dialog open onClose={onClose} wide title={r.id ? t('editBanner') : t('addBanner')}
      footer={<>{err && <span className="text-danger text-[14px] mr-auto">{err}</span>}<Button variant="outline" onClick={onClose}>{t('cancel')}</Button><Button busy={busy} onClick={save}>{t('save')}</Button></>}>
      <div className="grid lg:grid-cols-[1fr_320px] gap-6">
        <div className="grid gap-4">
          <Field label={t('image')} required hint={t('imageHint')}><ImageInput value={r.image_url ?? null} onChange={(p) => set({ image_url: p ?? undefined })} folder="banners" aspect={16 / 7} max={1600} /></Field>
          <LangFields base="title" label={t('bannerTitle')} value={r as Record<string, unknown>} onChange={(p) => set(p as Partial<Banner>)} max={60} />
          <LinkPicker type={r.link_type ?? 'none'} value={r.link_value ?? null} onChange={(lt, lv) => set({ link_type: lt, link_value: lv })} />
          <AudiencePicker simple value={(r.audience ?? 'all') as Audience} ids={[]} onChange={(a) => set({ audience: a as Banner['audience'] })} />
          <div className="grid sm:grid-cols-2 gap-3">
            <Field label={t('start')} hint={t('emptyNow')}><Input type="datetime-local" value={toLocal(r.starts_at)} onChange={(e) => set({ starts_at: fromLocal(e.target.value) })} /></Field>
            <Field label={t('end')} hint={t('emptyNever')}><Input type="datetime-local" value={toLocal(r.ends_at)} onChange={(e) => set({ ends_at: fromLocal(e.target.value) })} /></Field>
          </div>
          <Switch checked={r.is_active ?? true} onChange={(v) => set({ is_active: v })} label={t('on')} />
        </div>
        <PhoneFrame lang={lang} onLang={setLang}><AppHome banner={r.image_url ? { img: r.image_url, title } : null} /></PhoneFrame>
      </div>
    </Dialog>
  );
}

/** Rough sketch of the app home so the banner is seen in place. */
function AppHome({ banner }: { banner: { img: string; title: string } | null }) {
  const t = useTranslations('home');
  const shop = useShopName().toUpperCase();
  return (
    <div className="h-full bg-bg">
      <div className="bg-primary text-on-primary px-3 pt-2 pb-3">
        <div className="h-display text-[17px] tracking-wide">{shop}</div>
        <div className="mt-2 h-9 rounded-input bg-surface text-muted text-[12px] flex items-center gap-2 px-3"><Search size={14} />{t('pv.search')}</div>
      </div>
      <div className="p-3">
        <div className="relative rounded-card overflow-hidden aspect-[16/7] bg-tile">
          {banner ? <img src={mediaUrl(banner.img)!} alt="" className="w-full h-full object-cover" /> : <div className="h-full flex items-center justify-center text-[12px] text-muted p-3 text-center">{t('pv.newest')}</div>}
          {banner?.title && <div className="absolute inset-x-0 bottom-0 bg-gradient-to-t from-black/70 to-transparent p-2 pt-6 text-white text-[13px] font-semibold">{banner.title}</div>}
        </div>
        <div className="flex justify-center gap-1 mt-2"><span className="w-4 h-1.5 rounded-full bg-accent" /><span className="w-1.5 h-1.5 rounded-full bg-line" /><span className="w-1.5 h-1.5 rounded-full bg-line" /></div>
        <div className="text-[12px] font-semibold mt-3 mb-2">{t('pv.categories')}</div>
        <div className="grid grid-cols-4 gap-2">{Array.from({ length: 8 }).map((_, i) => <div key={i} className="aspect-square rounded-icon bg-surface border border-line" />)}</div>
        <div className="text-[12px] font-semibold mt-3 mb-2">{t('pv.newArrivals')}</div>
        <div className="grid grid-cols-2 gap-2">{Array.from({ length: 2 }).map((_, i) => <div key={i} className="h-28 rounded-card bg-surface border border-line" />)}</div>
      </div>
    </div>
  );
}

/* ----------------------------------------------------------------- sections */
function Sections() {
  const t = useTranslations('home');
  const locale = useLocale();
  const toast = useToast();
  const confirm = useConfirm();
  const d = useData(() => must<Section[]>(sb().from('home_sections').select('*').order('sort')), []);
  const [edit, setEdit] = useState<Partial<Section> | null>(null);
  const [open, setOpen] = useState<string | null>(null);
  if (d.error) return <ErrorBox error={d.error} retry={d.reload} />;
  if (!d.data) return <Loading />;
  const reorder = async (l: Section[]) => { const prev = d.data!; d.setData(l); const e = await saveOrder('home_sections', l); if (e) { toast.error(e); d.setData(prev); } else toast.saved(t('orderSaved')); };
  const toggle = async (s: Section, v: boolean) => {
    const { error } = await sb().from('home_sections').update({ is_active: v }).eq('id', s.id);
    if (error) return toast.error(error); d.setData(d.data!.map((x) => (x.id === s.id ? { ...x, is_active: v } : x))); toast.saved();
  };
  const remove = async (s: Section) => {
    if (!(await confirm({ title: t('deleteSection', { name: s.title_en }), text: t('deleteSectionText'), danger: true, yes: t('delete') }))) return;
    const { error } = await sb().from('home_sections').delete().eq('id', s.id);
    if (error) return toast.error(error); d.setData(d.data!.filter((x) => x.id !== s.id)); toast.saved();
  };
  const name = (s: Section) => (locale === 'en' ? s.title_en : textIn(s, 'title', locale === 'hi-Latn' ? 'hil' : (locale as Lang)));
  return (
    <div>
      <div className="flex flex-wrap items-center justify-between gap-3 mb-3">
        <p className="text-[14px] text-text2 max-w-2xl">{t('sectionNote')}</p>
        <Button icon={<Plus size={18} />} onClick={() => setEdit({ mode: 'manual', is_active: true })}>{t('addSection')}</Button>
      </div>
      <SortableList items={d.data} handleLabel={t('drag')} onReorder={reorder} render={(s, h) => (
        <div className="rounded-card border border-line bg-surface mb-2">
          <div className="flex flex-wrap items-center gap-2 pr-2">
            {h}
            <div className="flex-1 min-w-[180px] py-2">
              <span className="font-semibold">{name(s)}</span>
              <span className={cx('ml-2 text-[12px] font-semibold rounded-chip px-2 py-0.5', s.mode === 'auto' ? 'bg-surface2 text-text2' : 'bg-accent/15 text-accent')}>{t(`mode.${s.mode}`)}</span>
              <span className="block text-[13px] text-muted">{t(`modeHint.${s.mode}`)}</span>
            </div>
            {s.mode === 'manual' && <Button size="sm" variant="outline" onClick={() => setOpen(open === s.id ? null : s.id)}>{open === s.id ? t('done') : t('manageProducts')}</Button>}
            <Switch checked={s.is_active} onChange={(v) => toggle(s, v)} label={<span className="sr-only">{t('on')}</span>} />
            <button className="w-11 h-11 inline-flex items-center justify-center" aria-label={t('rename')} onClick={() => setEdit(s)}><Pencil size={17} /></button>
            {s.mode === 'manual' && <button className="w-11 h-11 inline-flex items-center justify-center text-danger" aria-label={t('delete')} onClick={() => remove(s)}><Trash2 size={17} /></button>}
          </div>
          {open === s.id && <SectionItems section={s} />}
        </div>
      )} />
      {edit && <SectionDialog row={edit} count={d.data.length} onClose={() => setEdit(null)} onSaved={() => { setEdit(null); d.reload(); }} />}
    </div>
  );
}

function SectionDialog({ row, count, onClose, onSaved }: { row: Partial<Section>; count: number; onClose: () => void; onSaved: () => void }) {
  const t = useTranslations('home');
  const toast = useToast();
  const [r, setR] = useState(row);
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState<string | null>(null);
  const save = async () => {
    if (!r.title_en?.trim()) return setErr(t('nameRequired'));
    setBusy(true);
    const v = { title_en: r.title_en.trim(), title_hi: r.title_hi?.trim() || null, title_te: r.title_te?.trim() || null, title_hil: r.title_hil?.trim() || null };
    const { error } = r.id ? await sb().from('home_sections').update(v).eq('id', r.id)
      : await sb().from('home_sections').insert({ ...v, key: `manual_${Date.now().toString(36)}`, mode: 'manual', sort: count, is_active: true });
    setBusy(false); if (error) return toast.error(error); toast.saved(); onSaved();
  };
  return (
    <Dialog open onClose={onClose} title={r.id ? t('rename') : t('addSection')} footer={<><Button variant="outline" onClick={onClose}>{t('cancel')}</Button><Button busy={busy} onClick={save}>{t('save')}</Button></>}>
      <LangFields base="title" label={t('sectionName')} required error={err} value={r as Record<string, unknown>} onChange={(p) => setR({ ...r, ...p })} max={40} />
    </Dialog>
  );
}

type SecItem = { id: string; sort: number; products: PickedProduct & { product_images: { thumb_url: string | null }[]; is_active: boolean } };
function SectionItems({ section }: { section: Section }) {
  const t = useTranslations('home');
  const toast = useToast();
  const d = useData(() => must<SecItem[]>(sb().from('home_section_items').select('id, sort, products(id, code, name_en, retail_price, stock_qty, is_active, product_images(thumb_url))').eq('section_id', section.id).order('sort')), [section.id]);
  if (d.error) return <ErrorBox error={d.error} retry={d.reload} />;
  if (!d.data) return <div className="p-4"><Spinner /></div>;
  const add = async (p: PickedProduct) => {
    if (d.data!.some((x) => x.products.id === p.id)) return toast.info(t('already'));
    const { error } = await sb().from('home_section_items').insert({ section_id: section.id, product_id: p.id, sort: d.data!.length });
    if (error) return toast.error(error); toast.saved(); d.reload();
  };
  const remove = async (i: SecItem) => {
    const { error } = await sb().from('home_section_items').delete().eq('id', i.id);
    if (error) return toast.error(error); d.setData(d.data!.filter((x) => x.id !== i.id));
  };
  const reorder = async (l: SecItem[]) => { const prev = d.data!; d.setData(l); const e = await saveOrder('home_section_items', l); if (e) { toast.error(e); d.setData(prev); } else toast.saved(t('orderSaved')); };
  return (
    <div className="border-t border-line p-3 bg-bg rounded-b-card">
      <div className="max-w-md mb-3"><ProductPicker onPick={add} placeholder={t('addByCode')} /></div>
      {d.data.length === 0 ? <p className="text-muted text-[14px]">{t('noItems')}</p> : (
        <SortableList items={d.data} handleLabel={t('drag')} onReorder={reorder} render={(i, h) => (
          <div className={cx('flex items-center gap-2 rounded-card bg-surface border border-line mb-1.5 pr-1', !i.products.is_active && 'opacity-60')}>
            {h}<Thumb path={i.products.product_images?.[0]?.thumb_url} size={36} />
            <span className="flex-1"><span className="code text-accent">#{i.products.code}</span> {i.products.name_en}{!i.products.is_active && <span className="text-danger text-[13px]"> · {t('hiddenProduct')}</span>}</span>
            <button className="w-11 h-11 inline-flex items-center justify-center text-danger" aria-label={t('remove')} onClick={() => remove(i)}><X size={17} /></button>
          </div>)} />
      )}
    </div>
  );
}

/* --------------------------------------------------------------- catalogues */
function Catalogues() {
  const t = useTranslations('home');
  const toast = useToast();
  const confirm = useConfirm();
  const d = useData(() => must<Catalogue[]>(sb().from('catalogues').select('*').order('sort')), []);
  const margin = useData(async () => { const { data } = await sb().from('settings').select('value').eq('key', 'catalogue_margin_pct').maybeSingle(); return String(data?.value ?? 15); }, []);
  const [m, setM] = useState('');
  const [savingM, setSavingM] = useState(false);
  const [edit, setEdit] = useState<Partial<Catalogue> | null>(null);
  useEffect(() => { if (margin.data != null) setM(margin.data); }, [margin.data]);
  if (d.error) return <ErrorBox error={d.error} retry={d.reload} />;
  if (!d.data) return <Loading />;
  const saveMargin = async () => {
    const n = Number(m); if (!(n >= 0 && n <= 500)) return toast.error({ message: 'bad_margin' });
    setSavingM(true);
    const { error } = await sb().from('settings').update({ value: n }).eq('key', 'catalogue_margin_pct');
    setSavingM(false); if (error) return toast.error(error); toast.saved(); margin.setData(String(n));
  };
  const reorder = async (l: Catalogue[]) => { const prev = d.data!; d.setData(l); const e = await saveOrder('catalogues', l); if (e) { toast.error(e); d.setData(prev); } else toast.saved(t('orderSaved')); };
  const toggle = async (c: Catalogue, v: boolean) => {
    const { error } = await sb().from('catalogues').update({ is_active: v }).eq('id', c.id);
    if (error) return toast.error(error); d.setData(d.data!.map((x) => (x.id === c.id ? { ...x, is_active: v } : x))); toast.saved();
  };
  const remove = async (c: Catalogue) => {
    if (!(await confirm({ title: t('deleteCatalogue', { name: c.title_en }), text: t('deleteCatalogueText'), danger: true, yes: t('delete') }))) return;
    const { error } = await sb().from('catalogues').delete().eq('id', c.id);
    if (error) return toast.error(error); d.setData(d.data!.filter((x) => x.id !== c.id)); toast.saved();
  };
  return (
    <div className="grid gap-5">
      <Card bare title={t('marginTitle')}>
        <div className="p-4 pt-2 flex flex-wrap items-end gap-3">
          <Field label={t('marginLabel')} hint={t('marginHint', { pct: m || '0', ex: Math.round(1000 * (1 + (Number(m) || 0) / 100)) })} className="max-w-xs">
            <Input type="number" min={0} max={500} step="0.5" inputMode="decimal" value={m} onChange={(e) => setM(e.target.value)} />
          </Field>
          <Button busy={savingM} disabled={m === margin.data} onClick={saveMargin}>{t('save')}</Button>
        </div>
      </Card>
      <div>
        <div className="flex flex-wrap items-center justify-between gap-3 mb-3">
          <p className="text-[14px] text-text2">{t('catalogueNote')}</p>
          <Button icon={<Plus size={18} />} onClick={() => setEdit({ is_active: true })}>{t('addCatalogue')}</Button>
        </div>
        {d.data.length === 0 ? <Empty text={t('noCatalogues')} /> : (
          <SortableList items={d.data} handleLabel={t('drag')} onReorder={reorder} render={(c, h) => (
            <div className="flex flex-wrap items-center gap-3 rounded-card border border-line bg-surface mb-2 pr-2 py-1">
              {h}
              {c.cover_url ? <Thumb path={c.cover_url} size={48} /> : <span className="w-12 h-12 rounded-sm bg-tile inline-flex items-center justify-center"><FileText size={22} className="text-accent" /></span>}
              <div className="flex-1 min-w-[160px]"><div className="font-semibold">{c.title_en}</div>
                <a href={mediaUrl(c.pdf_url)!} target="_blank" rel="noreferrer" className="text-[13px] text-accent font-semibold">{t('openPdf')}</a></div>
              <Switch checked={c.is_active} onChange={(v) => toggle(c, v)} label={<span className="sr-only">{t('on')}</span>} />
              <button className="w-11 h-11 inline-flex items-center justify-center" aria-label={t('edit')} onClick={() => setEdit(c)}><Pencil size={17} /></button>
              <button className="w-11 h-11 inline-flex items-center justify-center text-danger" aria-label={t('delete')} onClick={() => remove(c)}><Trash2 size={17} /></button>
            </div>)} />
        )}
      </div>
      {edit && <CatalogueDialog row={edit} count={d.data.length} onClose={() => setEdit(null)} onSaved={() => { setEdit(null); d.reload(); }} />}
    </div>
  );
}

function CatalogueDialog({ row, count, onClose, onSaved }: { row: Partial<Catalogue>; count: number; onClose: () => void; onSaved: () => void }) {
  const t = useTranslations('home');
  const toast = useToast();
  const [r, setR] = useState(row);
  const [busy, setBusy] = useState(false); const [up, setUp] = useState(false);
  const [err, setErr] = useState<string | null>(null);
  const pdf = async (f: File) => {
    if (f.type !== 'application/pdf') return setErr(t('onlyPdf'));
    if (f.size > 50 * 1024 * 1024) return setErr(t('pdfTooBig'));
    setUp(true); setErr(null);
    try { const path = await uploadPdf(f, 'catalogues'); setR((x) => ({ ...x, pdf_url: path, title_en: x.title_en || f.name.replace(/\.pdf$/i, '') })); } catch (e) { toast.error(e); }
    setUp(false);
  };
  const save = async () => {
    if (!r.title_en?.trim()) return setErr(t('nameRequired'));
    if (!r.pdf_url) return setErr(t('needPdf'));
    setBusy(true);
    const v = { title_en: r.title_en.trim(), title_hi: r.title_hi?.trim() || null, title_te: r.title_te?.trim() || null, title_hil: r.title_hil?.trim() || null, pdf_url: r.pdf_url, cover_url: r.cover_url ?? null, is_active: r.is_active ?? true };
    const { error } = r.id ? await sb().from('catalogues').update(v).eq('id', r.id) : await sb().from('catalogues').insert({ ...v, sort: count });
    setBusy(false); if (error) return toast.error(error); toast.saved(); onSaved();
  };
  return (
    <Dialog open onClose={onClose} title={r.id ? t('editCatalogue') : t('addCatalogue')}
      footer={<>{err && <span className="text-danger text-[14px] mr-auto">{err}</span>}<Button variant="outline" onClick={onClose}>{t('cancel')}</Button><Button busy={busy} disabled={up} onClick={save}>{t('save')}</Button></>}>
      <div className="grid gap-4">
        <Field label={t('pdf')} required>
          <label className="flex items-center gap-3 border-2 border-dashed border-line rounded-card p-4 cursor-pointer hover:bg-surface2">
            {up ? <Spinner /> : <FileText size={22} className="text-accent" />}
            <span className="flex-1 font-semibold">{r.pdf_url ? r.pdf_url.split('/').pop() : t('choosePdf')}</span>
            {r.pdf_url && <span className="text-accent text-[14px] font-semibold">{t('change')}</span>}
            <input type="file" accept="application/pdf" className="hidden" onChange={(e) => e.target.files?.[0] && pdf(e.target.files[0])} />
          </label>
        </Field>
        <LangFields base="title" label={t('catalogueName')} required value={r as Record<string, unknown>} onChange={(p) => setR({ ...r, ...p })} max={60} />
        <Field label={t('cover')}><ImageInput value={r.cover_url ?? null} onChange={(p) => setR({ ...r, cover_url: p })} folder="catalogues" max={800} /></Field>
        <Switch checked={r.is_active ?? true} onChange={(v) => setR({ ...r, is_active: v })} label={t('on')} />
      </div>
    </Dialog>
  );
}
