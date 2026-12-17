'use client';
import { useState } from 'react';
import Link from 'next/link';
import { useTranslations } from 'next-intl';
import { sb } from '@/lib/supabase/client';
import { must, useData } from '@/lib/use-data';
import { dateTime } from '@/lib/format';
import { useToast } from '@/components/toast';
import { useConfirm } from '@/components/confirm';
import { Button, Empty, ErrorBox, Loading, PageHeader, Tabs } from '@/components/ui';
import { completeDeletion } from './actions';

type Req = { id: string; email: string | null; source: 'app' | 'web'; requested_at: string; processed_at: string | null;
  customers: { id: string; customer_code: number; firm_name: string | null; owner_name: string; phone: string | null; city: string | null; status: string } | null;
  admins: { name: string } | null };

export default function DeletionPage() {
  const t = useTranslations('del');
  const toast = useToast();
  const confirm = useConfirm();
  const [tab, setTab] = useState<'open' | 'done'>('open');
  const [busy, setBusy] = useState<string | null>(null);
  const d = useData(() => must<Req[]>(sb().from('deletion_requests').select('*, customers(id, customer_code, firm_name, owner_name, phone, city, status), admins(name)').order('requested_at', { ascending: false })), []);
  if (d.error) return <ErrorBox error={d.error} retry={d.reload} />;
  if (!d.data) return <Loading />;
  const rows = d.data.filter((r) => (tab === 'open' ? !r.processed_at : !!r.processed_at));
  const go = async (r: Req) => {
    const who = r.customers ? (r.customers.firm_name || r.customers.owner_name) : r.email ?? '';
    if (!(await confirm({ title: t('confirmTitle', { who }), text: r.customers ? t('confirmText') : t('confirmNoAccount'), danger: true, yes: t('complete') }))) return;
    setBusy(r.id);
    const res = await completeDeletion(r.id);
    setBusy(null);
    if (!res.ok) { toast.error({ message: res.error }); d.reload(); return; }
    toast.saved(t('done')); d.reload();
  };
  return (
    <div>
      <PageHeader title={t('title')} sub={t('sub')} />
      <Tabs value={tab} onChange={setTab} items={[{ key: 'open', label: t('open'), count: d.data.filter((r) => !r.processed_at).length }, { key: 'done', label: t('finished') }]} />
      {rows.length === 0 ? <Empty text={tab === 'open' ? t('noneOpen') : t('noneDone')} /> : (
        <div className="grid gap-2">
          {rows.map((r) => (
            <div key={r.id} className="flex flex-wrap items-center gap-3 rounded-card border border-line bg-surface p-3">
              <div className="flex-1 min-w-[220px]">
                {r.customers ? <Link href={`/customers/${r.customers.id}`} className="font-semibold hover:underline">{r.customers.firm_name || r.customers.owner_name} <span className="text-muted font-normal">#{r.customers.customer_code}</span></Link>
                  : <span className="font-semibold">{r.email}</span>}
                <div className="text-[14px] text-text2">{[r.email, r.customers?.phone, r.customers?.city].filter(Boolean).join(' · ')}</div>
                <div className="text-[13px] text-muted">{t('asked', { at: dateTime(r.requested_at), from: t(`src.${r.source}`) })}{!r.customers && r.source === 'web' && ` · ${t('noAccount')}`}</div>
                {r.processed_at && <div className="text-[13px] text-success">{t('completed', { at: dateTime(r.processed_at), by: r.admins?.name ?? '—' })}</div>}
              </div>
              {!r.processed_at && <Button variant="danger" busy={busy === r.id} onClick={() => go(r)}>{t('complete')}</Button>}
            </div>))}
        </div>
      )}
      <p className="text-[13px] text-muted mt-4">{t('note')}</p>
    </div>
  );
}
