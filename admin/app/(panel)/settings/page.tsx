'use client';
import { useEffect, useState } from 'react';
import Link from 'next/link';
import { useTranslations } from 'next-intl';
import { Check } from 'lucide-react';
import { sb } from '@/lib/supabase/client';
import { must, useData } from '@/lib/use-data';
import { useMe } from '@/components/admin-context';
import { useToast } from '@/components/toast';
import { Button, Card, ErrorBox, Field, Input, Loading, PageHeader, Switch, Textarea } from '@/components/ui';
import { ImageInput } from '@/components/image-input';
import { LANGS } from '@/components/compose';

type V = Record<string, unknown>;
const PAGES = ['privacy_policy', 'terms', 'about_us'] as const;

export default function SettingsPage() {
  const t = useTranslations('set');
  const tc = useTranslations('compose');
  const me = useMe();
  const toast = useToast();
  const d = useData(async () => Object.fromEntries((await must<{ key: string; value: unknown }[]>(sb().from('settings').select('key, value'))).map((r) => [r.key, r.value])) as V, []);
  const [v, setV] = useState<V | null>(null);
  const [errs, setErrs] = useState<Record<string, string>>({});
  const [busy, setBusy] = useState(false);
  const [page, setPage] = useState<(typeof PAGES)[number]>('privacy_policy');
  const [pl, setPl] = useState<(typeof LANGS)[number]>('en');
  useEffect(() => { if (d.data) setV({ alert_emails: true, ...d.data }); }, [d.data]);
  const dirty = !!v && !!d.data && Object.keys(v).some((k) => JSON.stringify(v[k]) !== JSON.stringify(d.data![k] ?? (k === 'alert_emails' ? true : undefined)));
  useEffect(() => {
    const h = (e: BeforeUnloadEvent) => { if (dirty) e.preventDefault(); };
    window.addEventListener('beforeunload', h); return () => window.removeEventListener('beforeunload', h);
  }, [dirty]);
  if (me.role !== 'owner') return <ErrorBox error={{ message: 'not_allowed' }} />;
  if (d.error) return <ErrorBox error={d.error} retry={d.reload} />;
  if (!v) return <Loading />;
  const s = (k: string) => (v[k] as string | null) ?? '';
  const n = (k: string) => (v[k] == null ? '' : String(v[k]));
  const b = (k: string) => v[k] === true;
  const set = (k: string, x: unknown) => setV({ ...v, [k]: x });
  const pageText = (k: string, l: string) => ((v[k] as Record<string, string> | null) ?? {})[l] ?? '';

  const save = async () => {
    const e: Record<string, string> = {};
    if (!s('shop_name').trim()) e.shop_name = t('v.required');
    if (s('owner_email') && !/^\S+@\S+\.\S+$/.test(s('owner_email'))) e.owner_email = t('v.email');
    if (s('support_email') && !/^\S+@\S+\.\S+$/.test(s('support_email'))) e.support_email = t('v.email');
    for (const k of ['support_phone', 'support_whatsapp']) if (s(k) && !/^\+?\d[\d ]{8,14}$/.test(s(k))) e[k] = t('v.phone');
    if (s('gstin') && !/^\d{2}[A-Z]{5}\d{4}[A-Z][A-Z\d]Z[A-Z\d]$/.test(s('gstin').toUpperCase())) e.gstin = t('v.gstin');
    if (!/^\d+\.\d+\.\d+$/.test(s('min_app_version'))) e.min_app_version = t('v.version');
    for (const k of ['min_order_value', 'low_stock_default', 'catalogue_margin_pct']) if (!(Number(v[k]) >= 0)) e[k] = t('v.number');
    setErrs(e); if (Object.keys(e).length) return toast.info(t('v.fix'));
    setBusy(true);
    const changed = Object.keys(v).filter((k) => JSON.stringify(v[k]) !== JSON.stringify(d.data![k]));
    const norm = (k: string) => (['min_order_value', 'low_stock_default', 'catalogue_margin_pct'].includes(k) ? Number(v[k]) : k === 'gstin' ? s(k).toUpperCase().trim() : typeof v[k] === 'string' ? (v[k] as string).trim() : v[k]);
    const { error } = await sb().from('settings').upsert(changed.map((k) => ({ key: k, value: norm(k) ?? null })), { onConflict: 'key' });
    setBusy(false);
    if (error) return toast.error(error);
    toast.saved(); d.reload();
  };
  const F = ({ k, label, hint, type = 'text', mode }: { k: string; label: string; hint?: string; type?: string; mode?: React.HTMLAttributes<HTMLInputElement>['inputMode'] }) => (
    <Field label={label} hint={hint} error={errs[k]}><Input type={type} inputMode={mode} value={type === 'number' ? n(k) : s(k)} onChange={(e) => set(k, e.target.value)} /></Field>
  );
  return (
    <div className="pb-44 md:pb-24">
      <PageHeader title={t('title')} />
      <div className="grid gap-5 max-w-4xl">
        <Card bare title={t('sec.shop')}><div className="grid sm:grid-cols-2 gap-4 p-4 pt-2">
          {F({ k: 'shop_name', label: t('f.shop_name') })}
          {F({ k: 'gstin', label: t('f.gstin') })}
          <div className="sm:col-span-2"><Field label={t('f.address')}><Textarea rows={2} value={s('address')} onChange={(e) => set('address', e.target.value)} /></Field></div>
          {F({ k: 'support_phone', label: t('f.support_phone'), type: 'tel', mode: 'tel' })}
          {F({ k: 'support_whatsapp', label: t('f.support_whatsapp'), type: 'tel', mode: 'tel' })}
          <div className="sm:col-span-2">{F({ k: 'support_email', label: t('f.support_email'), hint: t('f.supportEmailHint'), type: 'email', mode: 'email' })}</div>
          <div className="sm:col-span-2"><Field label={t('f.logo')} hint={t('f.logoHint')}><ImageInput value={(v.logo_url as string | null) ?? null} onChange={(p) => set('logo_url', p)} folder="brand" aspect={1} max={512} /></Field></div>
        </div></Card>

        <Card bare title={t('sec.orders')}><div className="grid sm:grid-cols-2 gap-4 p-4 pt-2">
          {F({ k: 'min_order_value', label: t('f.min_order_value'), hint: t('f.minOrderHint'), type: 'number', mode: 'decimal' })}
          {F({ k: 'low_stock_default', label: t('f.low_stock_default'), hint: t('f.lowStockHint'), type: 'number', mode: 'numeric' })}
          <div className="sm:col-span-2 grid gap-1">
            <Switch checked={b('block_orders_above_stock')} onChange={(x) => set('block_orders_above_stock', x)} label={<span>{t('f.block_orders_above_stock')}<span className="block text-[13px] text-text2">{t('f.blockHint')}</span></span>} />
            <Switch checked={b('show_mrp_to_retail')} onChange={(x) => set('show_mrp_to_retail', x)} label={<span>{t('f.show_mrp_to_retail')}<span className="block text-[13px] text-text2">{t('f.mrpHint')}</span></span>} />
            <Switch checked={b('coupons_enabled')} onChange={(x) => set('coupons_enabled', x)} label={<span>{t('f.coupons_enabled')} · <Link href="/coupons" className="text-accent">{t('manage')}</Link></span>} />
          </div>
          {F({ k: 'catalogue_margin_pct', label: t('f.catalogue_margin_pct'), type: 'number', mode: 'decimal' })}
        </div></Card>

        <Card bare title={t('sec.alerts')}><div className="grid sm:grid-cols-2 gap-4 p-4 pt-2">
          {F({ k: 'owner_email', label: t('f.owner_email'), hint: t('f.ownerEmailHint'), type: 'email', mode: 'email' })}
          {F({ k: 'admin_url', label: t('f.admin_url'), hint: t('f.adminUrlHint'), type: 'url', mode: 'url' })}
          <div className="sm:col-span-2"><Switch checked={v.alert_emails !== false} onChange={(x) => set('alert_emails', x)} label={<span>{t('f.alert_emails')}<span className="block text-[13px] text-text2">{t('f.alertHint')}</span></span>} /></div>
        </div></Card>

        <Card bare title={t('sec.app')}><div className="grid sm:grid-cols-2 gap-4 p-4 pt-2">
          {F({ k: 'min_app_version', label: t('f.min_app_version'), hint: t('f.versionHint') })}
          <div className="sm:col-span-2"><Field label={t('f.maintenance_message')} hint={t('f.maintenanceHint')}>
            <Textarea rows={2} value={s('maintenance_message')} onChange={(e) => set('maintenance_message', e.target.value)} />
          </Field>
          {s('maintenance_message').trim() && <p className="text-[14px] text-danger mt-1 font-semibold">{t('maintenanceOn')}</p>}</div>
        </div></Card>

        <Card bare title={t('sec.pages')}><div className="p-4 pt-2 grid gap-3">
          <div className="flex flex-wrap gap-2">{PAGES.map((p) => <button key={p} type="button" onClick={() => setPage(p)} className={`h-10 px-4 rounded-chip border text-[14px] font-semibold ${page === p ? 'bg-primary text-on-primary border-primary' : 'border-line'}`}>{t(`page.${p}`)}</button>)}</div>
          <div className="flex gap-1">{LANGS.map((l) => <button key={l} type="button" onClick={() => setPl(l)} className={`h-9 px-3 rounded-icon text-[13px] font-semibold ${pl === l ? 'bg-surface2' : 'text-muted'}`}>{tc(`lang.${l}`)}{pageText(page, l).trim() && <span className="text-success"> ●</span>}</button>)}</div>
          <Textarea rows={12} lang={pl === 'hil' ? 'en' : pl} value={pageText(page, pl)} onChange={(e) => set(page, { ...((v[page] as object) ?? {}), [pl]: e.target.value })} placeholder={pl === 'en' ? '' : pageText(page, 'en')} />
          <p className="text-[13px] text-muted">{t('pagesHint')} {page !== 'about_us' && <Link href={page === 'terms' ? '/terms' : '/privacy'} target="_blank" className="text-accent">{t('openPublic')}</Link>}</p>
        </div></Card>
      </div>
      <div className="fixed bottom-20 md:bottom-0 left-0 md:left-[248px] right-0 z-20 bg-surface/95 border-t border-line px-4 md:px-8 py-3 flex items-center gap-3 no-print">
        {dirty && <span className="text-[14px] text-warning">{t('unsaved')}</span>}
        <Button className="ml-auto" busy={busy} disabled={!dirty} icon={<Check size={18} />} onClick={save}>{t('save')}</Button>
      </div>
    </div>
  );
}
