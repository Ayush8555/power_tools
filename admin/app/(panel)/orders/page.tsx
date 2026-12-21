'use client';
import { Suspense, useEffect, useState } from 'react';
import { useRouter, useSearchParams } from 'next/navigation';
import { useLocale, useTranslations } from 'next-intl';
import { sb } from '@/lib/supabase/client';
import { mustCount, useData, useDebounced, useThrottled } from '@/lib/use-data';
import { dateTime, inr, num } from '@/lib/format';
import { ErrorBox, Loading, PageHeader, SearchBox, Status, Tabs } from '@/components/ui';
import { DataTable, PAGE, Pager, type Col } from '@/components/data-table';

const TABS = ['pending', 'confirmed', 'packed', 'dispatched', 'completed', 'cancelled', 'all'] as const;
type Tab = (typeof TABS)[number];
type Row = { id: string; booking_no: number; status: string; total_amount: number; placed_at: string; customers: { firm_name: string | null; owner_name: string; city: string | null }; booking_items: { count: number }[] };

export default function Page() { return <Suspense fallback={<Loading />}><Orders /></Suspense>; }

function Orders() {
  const t = useTranslations('orders');
  const locale = useLocale();
  const router = useRouter();
  const sp = useSearchParams();
  const [tab, setTab] = useState<Tab>((sp.get('tab') as Tab) ?? 'pending');
  const [q, setQ] = useState(''); const dq = useDebounced(q.trim());
  const [page, setPage] = useState(0);
  useEffect(() => setPage(0), [tab, dq]);
  const counts = useData(async () => {
    const r = await Promise.all(TABS.slice(0, 6).map((s) => sb().from('bookings').select('id', { count: 'exact', head: true }).eq('status', s)));
    return Object.fromEntries(TABS.slice(0, 6).map((s, i) => [s, r[i].count ?? 0])) as Record<string, number>;
  }, []);
  // realtime: a new order shows up at once (a burst of changes reloads once every 2 s, not once per change)
  const refresh = useThrottled(() => { counts.reload(); list.reload(); });
  useEffect(() => {
    const ch = sb().channel('orders-list').on('postgres_changes', { event: '*', schema: 'public', table: 'bookings' }, refresh).subscribe();
    return () => { sb().removeChannel(ch); };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);
  const list = useData(async () => {
    let qb = sb().from('bookings').select('id, booking_no, status, total_amount, placed_at, customers!inner(firm_name, owner_name, city), booking_items(count)', { count: 'exact' })
      .order('placed_at', { ascending: tab === 'pending' }).range(page * PAGE, page * PAGE + PAGE - 1);
    if (tab !== 'all') qb = qb.eq('status', tab);
    if (dq) {
      const s = dq.replace(/^#/, '');
      if (/^\d+$/.test(s)) qb = qb.eq('booking_no', Number(s));
      else { const x = s.replace(/[%,()]/g, ' '); qb = qb.or(`firm_name.ilike.%${x}%,owner_name.ilike.%${x}%,phone.ilike.%${x}%`, { referencedTable: 'customers' }); }
    }
    return mustCount<Row[]>(qb);
  }, [tab, dq, page]);
  const cols: Col<Row>[] = [
    { id: 'no', header: t('bookingId'), main: true, cell: (r) => <span className="font-bold text-[16px]">#{r.booking_no}</span>, sort: (r) => r.booking_no },
    { id: 'c', header: t('customer'), cell: (r) => <span><span className="font-semibold block">{r.customers.firm_name ?? r.customers.owner_name}</span><span className="text-[13px] text-text2">{r.customers.city}</span></span> },
    { id: 'i', header: t('itemsCol'), cell: (r) => num(r.booking_items[0]?.count ?? 0), className: 'text-right' },
    { id: 'a', header: t('amount'), cell: (r) => <span className="num font-semibold text-accent">{inr(r.total_amount)}</span>, sort: (r) => Number(r.total_amount), className: 'text-right' },
    { id: 't', header: t('time'), cell: (r) => dateTime(r.placed_at, locale), sort: (r) => r.placed_at },
    { id: 's', header: t('status'), cell: (r) => <Status s={r.status} /> },
  ];
  return (
    <div>
      <PageHeader title={t('title')} />
      <ErrorBox error={list.error} retry={list.reload} />
      <Tabs value={tab} onChange={setTab} items={TABS.map((k) => ({ key: k, label: t(`tabs.${k}`), count: k === 'all' ? undefined : counts.data?.[k] }))} />
      <SearchBox value={q} onChange={setQ} placeholder={t('searchHint')} className="max-w-md mb-4" />
      <DataTable rows={list.data?.rows} cols={cols} loading={list.loading} rowKey={(r) => r.id} onRowClick={(r) => router.push(`/orders/${r.id}`)} empty={t('none')} />
      {list.data && <Pager page={page} setPage={setPage} count={list.data.count} />}
    </div>
  );
}
