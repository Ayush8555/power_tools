'use client';
import { Suspense, useState } from 'react';
import { useSearchParams } from 'next/navigation';
import { useLocale, useTranslations } from 'next-intl';
import { Check, X } from 'lucide-react';
import { sb, mediaUrl } from '@/lib/supabase/client';
import { must, useData } from '@/lib/use-data';
import { useCatalog } from '@/lib/catalog';
import { dateTime } from '@/lib/format';
import { useToast } from '@/components/toast';
import { useConfirm } from '@/components/confirm';
import { Button, CallButtons, Empty, ErrorBox, Loading, PageHeader, Tabs } from '@/components/ui';
import { ApproveDialog } from '@/components/customer-dialogs';

type Req = { id: string; created_at: string; type: string; requested_type: string | null; status: string; firm_name: string | null; owner_name: string;
  phone: string | null; email: string | null; city: string | null; state: string | null; pincode: string | null; gstin: string | null; address: string | null;
  shop_photo_url: string | null; price_category_id: string | null; special_discount_pct: number; customer_code: number };
type Change = { id: string; created_at: string; changes: Record<string, string>; customers: Req };

export default function Page() { return <Suspense fallback={<Loading />}><Requests /></Suspense>; }

function Requests() {
  const t = useTranslations('req');
  const sp = useSearchParams();
  const [tab, setTab] = useState<'signup' | 'upgrade' | 'changes'>((sp.get('tab') as 'changes') ?? 'signup');
  const cat = useCatalog();
  const toast = useToast();
  const confirm = useConfirm();
  const [approve, setApprove] = useState<Req | null>(null);
  const cols = 'id, created_at, type, requested_type, status, firm_name, owner_name, phone, email, city, state, pincode, gstin, address, shop_photo_url, price_category_id, special_discount_pct, customer_code';
  const { data, error, reload } = useData(async () => {
    const s = sb();
    const [a, b, c] = await Promise.all([
      must<Req[]>(s.from('customers').select(cols).eq('status', 'pending_approval').order('created_at')),
      must<Req[]>(s.from('customers').select(cols).eq('status', 'active').eq('type', 'retail').eq('requested_type', 'wholesale').order('updated_at')),
      must<Change[]>(s.from('profile_change_requests').select(`id, created_at, changes, customers(${cols})`).eq('status', 'pending').order('created_at')),
    ]);
    return { signup: a, upgrade: b, changes: c };
  }, []);
  const reject = async (r: Req) => {
    const ok = await confirm({ title: t('rejectTitle', { name: r.firm_name ?? r.owner_name }), reason: t('rejectReason'), reasonRequired: true, yes: t('reject'), danger: true });
    if (!ok) return;
    const { error } = await sb().rpc('reject_customer', { p_id: r.id, p_reason: ok.reason });
    if (error) return toast.error(error);
    toast.saved(); reload();
  };
  const change = async (c: Change, apply: boolean) => {
    const { error } = await sb().rpc('process_profile_change', { p_req: c.id, p_apply: apply });
    if (error) return toast.error(error);
    toast.saved(); reload();
  };
  const list = tab === 'changes' ? null : data?.[tab];
  return (
    <div>
      <PageHeader title={t('title')} sub={t('sub')} />
      <ErrorBox error={error} retry={reload} />
      <Tabs value={tab} onChange={setTab} items={[
        { key: 'signup', label: t('tabs.signup'), count: data?.signup.length },
        { key: 'upgrade', label: t('tabs.upgrade'), count: data?.upgrade.length },
        { key: 'changes', label: t('tabs.changes'), count: data?.changes.length },
      ]} />
      {!data ? <Loading /> : tab === 'changes' ? (
        data.changes.length === 0 ? <Empty text={t('noneChanges')} /> : (
          <div className="grid gap-3">
            {data.changes.map((c) => (
              <div key={c.id} className="bg-surface border border-line rounded-card p-4">
                <div className="flex flex-wrap justify-between gap-2 mb-3">
                  <a href={`/customers/${c.customers.id}`} className="font-bold text-[17px] hover:underline">{c.customers.firm_name ?? c.customers.owner_name} <span className="code text-muted">#{c.customers.customer_code}</span></a>
                  <ReqDate v={c.created_at} />
                </div>
                <table className="w-full text-[15px] mb-3"><tbody>
                  {Object.entries(c.changes).map(([k, v]) => (
                    <tr key={k} className="border-b border-line last:border-0">
                      <td className="py-1.5 pr-3 text-muted w-40">{t.has(`field.${k}`) ? t(`field.${k}`) : k}</td>
                      <td className="py-1.5 pr-3 line-through text-muted">{(c.customers as unknown as Record<string, string>)[k] || '—'}</td>
                      <td className="py-1.5 font-semibold">{v || '—'}</td>
                    </tr>))}
                </tbody></table>
                <div className="flex gap-2 justify-end">
                  <Button variant="outline" onClick={() => change(c, false)} icon={<X size={18} />}>{t('reject')}</Button>
                  <Button onClick={() => change(c, true)} icon={<Check size={18} />}>{t('applyChange')}</Button>
                </div>
              </div>))}
          </div>)
      ) : list!.length === 0 ? <Empty text={t('none')} /> : (
        <div className="grid gap-3 lg:grid-cols-2">
          {list!.map((r) => (
            <div key={r.id} className="bg-surface border border-line rounded-card p-4 flex gap-4">
              {r.shop_photo_url ? (
                <a href={mediaUrl(r.shop_photo_url, 'customer')!} target="_blank" rel="noreferrer" className="shrink-0">
                  <img src={mediaUrl(r.shop_photo_url, 'customer')!} alt={t('shopPhoto')} className="w-24 h-24 object-cover rounded-sm bg-tile" />
                </a>
              ) : <div className="w-24 h-24 rounded-sm bg-tile shrink-0 flex items-center justify-center text-muted text-xs text-center p-2">{t('noPhoto')}</div>}
              <div className="flex-1 min-w-0">
                <div className="flex flex-wrap items-center gap-2">
                  <span className="text-[13px] font-semibold rounded-chip px-2 py-0.5 bg-surface2">{t(`asked.${r.requested_type ?? r.type}`)}</span>
                  <ReqDate v={r.created_at} />
                </div>
                <div className="font-bold text-[17px] mt-1">{r.firm_name ?? r.owner_name}</div>
                {r.firm_name && <div className="text-text2">{r.owner_name}</div>}
                <dl className="text-[14px] text-text2 mt-1 grid gap-0.5">
                  {r.phone && <div>{r.phone}</div>}
                  {r.email && <div className="truncate">{r.email}</div>}
                  <div>{[r.city, r.state, r.pincode].filter(Boolean).join(', ')}</div>
                  {r.gstin && <div><span className="text-muted">GSTIN</span> <span className="code">{r.gstin}</span></div>}
                  {r.address && <div className="line-clamp-2">{r.address}</div>}
                </dl>
                <div className="flex flex-wrap gap-2 mt-3 items-center">
                  <CallButtons phone={r.phone} />
                  <div className="flex-1" />
                  <Button variant="outline" onClick={() => reject(r)} icon={<X size={18} />}>{t('reject')}</Button>
                  <Button onClick={() => setApprove(r)} icon={<Check size={18} />}>{t('approve')}</Button>
                </div>
              </div>
            </div>))}
        </div>
      )}
      {approve && cat.data && <ApproveDialog c={approve} pcs={cat.data.pcs} onClose={() => setApprove(null)} onDone={reload} />}
    </div>
  );
}
function ReqDate({ v }: { v: string }) { const l = useLocale(); return <span className="text-[13px] text-muted">{dateTime(v, l)}</span>; }
