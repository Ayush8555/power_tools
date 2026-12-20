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
  verified: boolean; customer_user_id: string | null; customer_users: { name: string | null } | null;
  customers: { id: string; customer_code: number; firm_name: string | null; owner_name: string; phone: string | null; city: string | null; status: string } | null;
  admins: { name: string } | null };

export default function DeletionPage() {
  const t = useTranslations('del');
  const toast = useToast();
  const confirm = useConfirm();
  const [tab, setTab] = useState<'open' | 'done'>('open');
  const [busy, setBusy] = useState<string | null>(null);
  const d = useData(() => must<Req[]>(sb().from('deletion_requests').select('*, customers(id, customer_code, firm_name, owner_name, phone, city, status), customer_users(name), admins!deletion_requests_processed_by_fkey(name)').order('requested_at', { ascending: false })), []);
  if (d.error) return <ErrorBox error={d.error} retry={d.reload} />;
  if (!d.data) return <Loading />;
  const rows = d.data.filter((r) => (tab === 'open' ? !r.processed_at : !!r.processed_at));
  // A web request without sign-in proves nothing about who sent it: the admin calls the customer first.
  const needsCheck = (r: Req) => !r.verified && !!(r.customers || r.customer_user_id);
  const verify = async (r: Req) => {
    if (!(await confirm({ title: t('verifyTitle'), text: t('verifyText'), yes: t('verify') }))) return;
    setBusy(r.id);
    const { error } = await sb().rpc('verify_deletion_request', { p_req: r.id });
    setBusy(null);
    if (error) { toast.error(error); d.reload(); return; }
    toast.saved(t('verified')); d.reload();
  };
  const go = async (r: Req) => {
    const who = r.customer_user_id ? (r.customer_users?.name ?? '') : r.customers ? (r.customers.firm_name || r.customers.owner_name) : r.email ?? '';
    const text = r.customer_user_id ? t('confirmStaffText') : r.customers ? t('confirmText') : t('confirmNoAccount');
    if (!(await confirm({ title: t('confirmTitle', { who }), text, danger: true, yes: t('complete') }))) return;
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
                {r.customer_user_id && <div className="text-[13px] font-semibold text-text2">{t('staffOnly', { name: r.customer_users?.name ?? '—' })}</div>}
                {!r.processed_at && needsCheck(r) && (
                  <div className="mt-1 rounded border border-warning/40 bg-warning/10 p-2 text-[13px]">
                    <span className="font-semibold text-warning">{t('unverified')}</span> · {t('unverifiedText')}
                  </div>)}
                {r.processed_at && <div className="text-[13px] text-success">{t('completed', { at: dateTime(r.processed_at), by: r.admins?.name ?? '—' })}</div>}
              </div>
              {!r.processed_at && needsCheck(r) && <Button busy={busy === r.id} onClick={() => verify(r)}>{t('verify')}</Button>}
              {!r.processed_at && <Button variant="danger" busy={busy === r.id} disabled={needsCheck(r)} onClick={() => go(r)}>{t('complete')}</Button>}
            </div>))}
        </div>
      )}
      <p className="text-[13px] text-muted mt-4">{t('note')}</p>
    </div>
  );
}
