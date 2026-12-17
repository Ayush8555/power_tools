'use client';
import { useEffect, useState, type ReactNode } from 'react';
import { useLocale, useTranslations } from 'next-intl';
import { sb } from '@/lib/supabase/client';
import { useCatalog } from '@/lib/catalog';
import { pick } from '@/lib/format';
import { CustomerPicker, PickedChips, ProductPicker, type PickedCustomer } from './pickers';
import { Field, Input, Select, Textarea, cx } from './ui';

export const LANGS = ['en', 'hi', 'te', 'hil'] as const;
export type Lang = (typeof LANGS)[number];
type Rec = Record<string, unknown>;

/** The same text in 4 languages. English is required, the others fall back to English in the app. */
export function LangFields<T extends Rec>({ base, label, value, onChange, area, required, error, max }: {
  base: string; label: string; value: T; onChange: (patch: Partial<T>) => void; area?: boolean; required?: boolean; error?: string | null; max?: number;
}) {
  const t = useTranslations('compose');
  const [lang, setLang] = useState<Lang>('en');
  const k = `${base}_${lang}`;
  const v = (value[k] as string | null) ?? '';
  return (
    <Field label={label} required={required} error={lang === 'en' ? error : null}>
      <div className="flex gap-1 -mb-1">
        {LANGS.map((l) => {
          const filled = !!(value[`${base}_${l}`] as string | null)?.trim();
          return (
            <button key={l} type="button" onClick={() => setLang(l)}
              className={cx('h-9 px-3 rounded-t-icon text-[13px] font-semibold border border-b-0', lang === l ? 'bg-surface border-line' : 'bg-surface2 border-transparent text-muted')}>
              {t(`lang.${l}`)}{filled && <span className="ml-1 text-success">●</span>}{l === 'en' && required && <span className="text-danger"> *</span>}
            </button>);
        })}
      </div>
      {area
        ? <Textarea rows={3} maxLength={max} lang={lang === 'hil' ? 'en' : lang} value={v} onChange={(e) => onChange({ [k]: e.target.value } as Partial<T>)} placeholder={lang === 'en' ? '' : (value[`${base}_en`] as string) ?? ''} />
        : <Input maxLength={max} lang={lang === 'hil' ? 'en' : lang} value={v} onChange={(e) => onChange({ [k]: e.target.value } as Partial<T>)} placeholder={lang === 'en' ? '' : (value[`${base}_en`] as string) ?? ''} />}
      {lang !== 'en' && <span className="text-[12px] text-muted">{t('fallback')}</span>}
    </Field>
  );
}

/** Pick in-app text for a preview: chosen language, else English. */
export const textIn = (r: Rec, base: string, lang: Lang) => ((r[`${base}_${lang}`] as string | null)?.trim() || (r[`${base}_en`] as string | null) || '');

export type LinkType = 'none' | 'product' | 'subcategory' | 'url';
/** Where a tap goes in the app: nothing, a product, a sub-category or a web page. */
export function LinkPicker({ type, value, onChange }: { type: LinkType; value: string | null; onChange: (type: LinkType, value: string | null) => void }) {
  const t = useTranslations('compose');
  const locale = useLocale();
  const cat = useCatalog();
  const [prod, setProd] = useState<string | null>(null);
  useEffect(() => {
    if (type !== 'product' || !value) { setProd(null); return; }
    sb().from('products').select('code, name_en').eq('id', value).maybeSingle().then(({ data }) => setProd(data ? `#${data.code} ${data.name_en}` : null));
  }, [type, value]);
  return (
    <div className="grid sm:grid-cols-[180px_1fr] gap-3">
      <Field label={t('link')}>
        <Select value={type} onChange={(e) => onChange(e.target.value as LinkType, null)}>
          {(['none', 'product', 'subcategory', 'url'] as const).map((k) => <option key={k} value={k}>{t(`linkType.${k}`)}</option>)}
        </Select>
      </Field>
      {type === 'product' && (
        <Field label={t('linkType.product')}>
          {prod ? <div className="flex items-center gap-2 min-h-11"><span className="font-semibold flex-1">{prod}</span><button type="button" className="text-accent font-semibold" onClick={() => onChange('product', null)}>{t('change')}</button></div>
            : <ProductPicker onPick={(p) => onChange('product', p.id)} />}
        </Field>
      )}
      {type === 'subcategory' && (
        <Field label={t('linkType.subcategory')}>
          <Select value={value ?? ''} onChange={(e) => onChange('subcategory', e.target.value || null)}>
            <option value="">—</option>
            {cat.data?.cats.filter((c) => c.is_active).map((c) => (
              <optgroup key={c.id} label={pick(c, 'name', locale)}>
                {cat.data!.subs.filter((s) => s.category_id === c.id && s.is_active).map((s) => <option key={s.id} value={s.id}>{s.parent_id ? '— ' : ''}{pick(s, 'name', locale)}</option>)}
              </optgroup>))}
          </Select>
        </Field>
      )}
      {type === 'url' && <Field label={t('linkType.url')}><Input type="url" inputMode="url" placeholder="https://" value={value ?? ''} onChange={(e) => onChange('url', e.target.value)} /></Field>}
    </div>
  );
}
export const linkOk = (type: LinkType, value: string | null) => type === 'none' || (type === 'url' ? /^https?:\/\/\S+\.\S+/.test(value ?? '') : !!value);

export type Audience = 'all' | 'retail' | 'wholesale' | 'price_category' | 'customers';
/** Who gets it. Banners use only all / retail / wholesale. */
export function AudiencePicker({ value, ids, onChange, simple }: { value: Audience; ids: string[]; onChange: (a: Audience, ids: string[]) => void; simple?: boolean }) {
  const t = useTranslations('compose');
  const cat = useCatalog();
  const [names, setNames] = useState<Record<string, string>>({});
  useEffect(() => {
    if (value !== 'customers' || !ids.length) return;
    const miss = ids.filter((i) => !names[i]); if (!miss.length) return;
    sb().from('customers').select('id, firm_name, owner_name').in('id', miss).then(({ data }) =>
      setNames((n) => ({ ...n, ...Object.fromEntries((data ?? []).map((c) => [c.id, c.firm_name || c.owner_name])) })));
  }, [value, ids, names]);
  const opts: Audience[] = simple ? ['all', 'retail', 'wholesale'] : ['all', 'retail', 'wholesale', 'price_category', 'customers'];
  return (
    <div className="grid gap-2">
      <Field label={t('who')}>
        <div className="flex flex-wrap gap-2">
          {opts.map((o) => (
            <button key={o} type="button" onClick={() => onChange(o, [])}
              className={cx('h-11 px-4 rounded-chip border text-[14px] font-semibold', value === o ? 'bg-primary text-on-primary border-primary' : 'bg-surface border-line')}>{t(`aud.${o}`)}</button>))}
        </div>
      </Field>
      {value === 'price_category' && (
        <div className="flex flex-wrap gap-2">
          {cat.data?.pcs.map((p) => {
            const on = ids.includes(p.id);
            return <button key={p.id} type="button" onClick={() => onChange(value, on ? ids.filter((x) => x !== p.id) : [...ids, p.id])}
              className={cx('h-10 px-3 rounded-chip border text-[14px]', on ? 'bg-accent/15 border-accent text-text font-semibold' : 'bg-surface border-line')}>{on ? '✓ ' : ''}{p.name}</button>;
          })}
        </div>
      )}
      {value === 'customers' && (
        <div>
          <CustomerPicker onPick={(c: PickedCustomer) => { setNames({ ...names, [c.id]: c.firm_name || c.owner_name }); if (!ids.includes(c.id)) onChange(value, [...ids, c.id]); }} />
          <PickedChips items={ids.map((id) => ({ id }))} label={(x) => names[x.id] ?? '…'} onRemove={(id) => onChange(value, ids.filter((x) => x !== id))} />
        </div>
      )}
    </div>
  );
}
export const audienceOk = (a: Audience, ids: string[]) => !(a === 'price_category' || a === 'customers') || ids.length > 0;

/** A plain phone outline used for live previews of what customers will see. */
export function PhoneFrame({ children, lang, onLang }: { children: ReactNode; lang: Lang; onLang: (l: Lang) => void }) {
  const t = useTranslations('compose');
  return (
    <div className="sticky top-20">
      <div className="flex items-center justify-between mb-2">
        <span className="text-sm font-semibold text-text2">{t('preview')}</span>
        <Select value={lang} onChange={(e) => onLang(e.target.value as Lang)} className="!h-9 !w-auto text-[13px]" aria-label={t('previewLang')}>
          {LANGS.map((l) => <option key={l} value={l}>{t(`lang.${l}`)}</option>)}
        </Select>
      </div>
      <div className="mx-auto w-[300px] rounded-[34px] border-[10px] border-[#1d1d1f] bg-bg overflow-hidden shadow-lg">
        <div className="h-6 bg-primary flex items-center justify-center"><span className="w-16 h-3 rounded-full bg-black/60" /></div>
        <div className="relative h-[540px] overflow-hidden">{children}</div>
      </div>
    </div>
  );
}

/** <input type="datetime-local"> works in local time; the database stores UTC. */
export const toLocal = (iso: string | null | undefined) => {
  if (!iso) return '';
  const d = new Date(iso); const p = (n: number) => String(n).padStart(2, '0');
  return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())}T${p(d.getHours())}:${p(d.getMinutes())}`;
};
export const fromLocal = (v: string) => (v ? new Date(v).toISOString() : null);
