'use client';
import { Suspense, useEffect, useState } from 'react';
import { useRouter, useSearchParams } from 'next/navigation';
import { useLocale, useTranslations } from 'next-intl';
import { Download } from 'lucide-react';
import { sb } from '@/lib/supabase/client';
import { must, mustCount, useData, useDebounced } from '@/lib/use-data';
import { useCatalog } from '@/lib/catalog';
import { date, inr } from '@/lib/format';
import { downloadXlsx } from '@/lib/excel';
import { useToast } from '@/components/toast';
import { Button, CallButtons, ErrorBox, Input, PageHeader, SearchBox, Select, Status, Switch, Loading } from '@/components/ui';
import { DataTable, PAGE, Pager, type Col } from '@/components/data-table';

export type CustRow = { id: string; customer_code: number; firm_name: string | null; owner_name: string; phone: string | null; email: string | null; city: string | null;
  type: string; price_category_name: string | null; total_purchase: number; last_order_at: string | null; status: string };

export default function CustomersPage() { return <Suspense fallback={<Loading />}><Customers /></Suspense>; }

function Customers() {
  const sp = useSearchParams();
  const t = useTranslations('cust');
  const locale = useLocale();
  const router = useRouter();
  const toast = useToast();
  const cat = useCatalog();
  const [q, setQ] = useState(''); const dq = useDebounced(q.trim().toLowerCase());
  const [type, setType] = useState(''); const [pc, setPc] = useState(sp.get('pc') ?? ''); const [city, setCity] = useState(''); const dcity = useDebounced(city.trim());
  const [status, setStatus] = useState('active'); const [idle, setIdle] = useState(false);
  const [page, setPage] = useState(0);
  useEffect(() => setPage(0), [dq, type, pc, dcity, status, idle]);
  const build = () => {
    let qb = sb().from('admin_customers').select('id, customer_code, firm_name, owner_name, phone, email, city, type, price_category_name, total_purchase, last_order_at, status', { count: 'exact' });
    if (dq) qb = qb.ilike('search_text', `%${dq.replace(/^#/, '').replace(/[%,()]/g, ' ')}%`);
    if (type) qb = qb.eq('type', type);
    if (pc) qb = qb.eq('price_category_id', pc);
    if (dcity) qb = qb.ilike('city', `%${dcity}%`);
    if (status) qb = qb.eq('status', status); else qb = qb.neq('status', 'deleted');
    if (idle) qb = qb.or(`last_order_at.is.null,last_order_at.lt.${new Date(Date.now() - 30 * 864e5).toISOString()}`);
    return qb;
  };
  const { data, error, loading, reload } = useData(() => mustCount<CustRow[]>(build().order('customer_code', { ascending: false }).range(page * PAGE, page * PAGE + PAGE - 1)), [dq, type, pc, dcity, status, idle, page]);
  const exportAll = async () => {
    try {
      const rows = await must<CustRow[]>(build().order('customer_code').limit(10000));
      await downloadXlsx('customers', [{ title: 'Customers', header: ['Code', 'Firm', 'Owner', 'Phone', 'Email', 'City', 'Type', 'Price Category', 'Total Purchase', 'Last Order', 'Status'],
        rows: rows.map((r) => [r.customer_code, r.firm_name, r.owner_name, r.phone, r.email, r.city, r.type, r.price_category_name, Number(r.total_purchase), r.last_order_at?.slice(0, 10) ?? null, r.status]) }]);
    } catch (e) { toast.error(e); }
  };
  const cols: Col<CustRow>[] = [
    { id: 'code', header: t('code'), cell: (r) => <span className="code">#{r.customer_code}</span>, sort: (r) => r.customer_code },
    { id: 'name', header: t('firm'), main: true, cell: (r) => <span><span className="font-semibold block">{r.firm_name ?? r.owner_name}</span>{r.firm_name && <span className="text-[13px] text-text2">{r.owner_name}</span>}</span>, sort: (r) => (r.firm_name ?? r.owner_name).toLowerCase() },
    { id: 'phone', header: t('phone'), cell: (r) => <span className="num">{r.phone ?? '—'}</span> },
    { id: 'email', header: t('email'), cell: (r) => <span className="text-[14px] break-all">{r.email ?? '—'}</span>, className: 'hidden xl:table-cell' },
    { id: 'city', header: t('city'), cell: (r) => r.city ?? '—', sort: (r) => r.city ?? '' },
    { id: 'type', header: t('customerType'), cell: (r) => <span>{t(`type.${r.type}`)}{r.price_category_name && <span className="block text-[13px] text-accent font-semibold">{r.price_category_name}</span>}</span> },
    { id: 'total', header: t('totalPurchase'), cell: (r) => <span className="num font-semibold">{inr(r.total_purchase, false)}</span>, sort: (r) => Number(r.total_purchase), className: 'text-right' },
    { id: 'last', header: t('lastOrder'), cell: (r) => date(r.last_order_at, locale), sort: (r) => r.last_order_at ?? '' },
    { id: 'status', header: t('status'), cell: (r) => <Status s={r.status} /> },
    { id: 'act', header: '', label: '', cell: (r) => <span className="flex gap-2 justify-end"><CallButtons phone={r.phone} /><Button size="sm" variant="outline" className="h-11" onClick={() => router.push(`/customers/${r.id}`)}>{t('open')}</Button></span> },
  ];
  return (
    <div>
      <PageHeader title={t('title')} action={<Button variant="outline" icon={<Download size={18} />} onClick={exportAll}>{t('excel')}</Button>} />
      <ErrorBox error={error} retry={reload} />
      <div className="grid gap-2 md:grid-cols-[2fr_1fr_1fr_1fr_1fr] mb-2">
        <SearchBox value={q} onChange={setQ} placeholder={t('searchHint')} />
        <Select value={type} onChange={(e) => setType(e.target.value)} aria-label={t('customerType')}>
          <option value="">{t('allTypes')}</option><option value="retail">{t('type.retail')}</option><option value="wholesale">{t('type.wholesale')}</option>
        </Select>
        <Select value={pc} onChange={(e) => setPc(e.target.value)} aria-label={t('priceCategory')}>
          <option value="">{t('allPriceCats')}</option>
          {cat.data?.pcs.map((p) => <option key={p.id} value={p.id}>{p.name}</option>)}
        </Select>
        <Input value={city} onChange={(e) => setCity(e.target.value)} placeholder={t('city')} aria-label={t('city')} />
        <Select value={status} onChange={(e) => setStatus(e.target.value)} aria-label={t('status')}>
          <option value="">{t('allStatus')}</option>
          {['active', 'pending_approval', 'blocked', 'rejected', 'deleted'].map((s) => <option key={s} value={s}>{t(`statusName.${s}`)}</option>)}
        </Select>
      </div>
      <div className="mb-3"><Switch checked={idle} onChange={setIdle} label={t('noOrder30')} /></div>
      <DataTable rows={data?.rows} cols={cols} loading={loading} onRowClick={(r) => router.push(`/customers/${r.id}`)} rowKey={(r) => r.id} empty={t('none')} />
      {data && <Pager page={page} setPage={setPage} count={data.count} />}
    </div>
  );
}
