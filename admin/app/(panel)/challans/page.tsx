'use client';
import { useEffect, useState } from 'react';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { useLocale, useTranslations } from 'next-intl';
import { Plus, Download, MessageCircle } from 'lucide-react';
import { sb } from '@/lib/supabase/client';
import { mustCount, useData, useDebounced } from '@/lib/use-data';
import { date, inr, num } from '@/lib/format';
import { openChallanPdf, shareChallanWhatsApp } from '@/components/challan-pdf';
import { useToast } from '@/components/toast';
import { Button, ErrorBox, Input, PageHeader, SearchBox, Status } from '@/components/ui';
import { DataTable, PAGE, Pager, type Col } from '@/components/data-table';

type Row = { id: string; challan_no: string; date: string; total_qty: number; net_amount: number; visible_to_customer: boolean; is_cancelled: boolean; booking_ids: string[];
  customers: { id: string; firm_name: string | null; owner_name: string } };

export default function Challans() {
  const t = useTranslations('challan');
  const locale = useLocale();
  const router = useRouter();
  const toast = useToast();
  const [q, setQ] = useState(''); const dq = useDebounced(q.trim());
  const [from, setFrom] = useState(''); const [to, setTo] = useState('');
  const [page, setPage] = useState(0);
  useEffect(() => setPage(0), [dq, from, to]);
  const { data, error, loading, reload } = useData(() => {
    let qb = sb().from('challans').select('id, challan_no, date, total_qty, net_amount, visible_to_customer, is_cancelled, booking_ids, customers!inner(id, firm_name, owner_name)', { count: 'exact' })
      .order('created_at', { ascending: false }).range(page * PAGE, page * PAGE + PAGE - 1);
    if (dq) {
      const x = dq.replace(/[%,()]/g, ' ');
      if (/^ch-|^\d{4}-?\d*$/i.test(x)) qb = qb.ilike('challan_no', `%${x}%`);
      else qb = qb.or(`firm_name.ilike.%${x}%,owner_name.ilike.%${x}%,phone.ilike.%${x}%`, { referencedTable: 'customers' });
    }
    if (from) qb = qb.gte('date', from);
    if (to) qb = qb.lte('date', to);
    return mustCount<Row[]>(qb);
  }, [dq, from, to, page]);
  const cols: Col<Row>[] = [
    { id: 'no', header: t('no'), main: true, cell: (r) => <span className={r.is_cancelled ? 'line-through text-muted font-bold' : 'font-bold'}>{r.challan_no}</span>, sort: (r) => r.challan_no },
    { id: 'd', header: t('date'), cell: (r) => date(r.date, locale), sort: (r) => r.date },
    { id: 'c', header: t('customer'), cell: (r) => <Link href={`/customers/${r.customers.id}`} className="hover:underline">{r.customers.firm_name ?? r.customers.owner_name}</Link> },
    { id: 'q', header: t('qty'), className: 'text-right', cell: (r) => num(r.total_qty) },
    { id: 'a', header: t('net'), className: 'text-right', cell: (r) => <span className="num font-semibold">{inr(r.net_amount)}</span>, sort: (r) => Number(r.net_amount) },
    { id: 's', header: t('status'), cell: (r) => r.is_cancelled ? <Status s="cancelled" /> : <span className="text-[14px]">{r.visible_to_customer ? t('visible') : t('notVisible')}</span> },
    { id: 'x', header: '', label: '', cell: (r) => (
      <span className="flex gap-2 justify-end">
        <Button size="sm" variant="outline" className="h-11" aria-label={t('download')} onClick={() => openChallanPdf(r.id).catch(toast.error)}><Download size={16} /></Button>
        {!r.is_cancelled && <Button size="sm" variant="outline" className="h-11 text-success" aria-label="WhatsApp" onClick={() => shareChallanWhatsApp(r.id).catch(toast.error)}><MessageCircle size={16} /></Button>}
      </span>) },
  ];
  return (
    <div>
      <PageHeader title={t('title')} action={<Link href="/challans/new"><Button icon={<Plus size={18} />}>{t('generate')}</Button></Link>} />
      <ErrorBox error={error} retry={reload} />
      <div className="flex flex-wrap gap-2 mb-4 items-center">
        <SearchBox value={q} onChange={setQ} placeholder={t('searchHint')} className="flex-1 min-w-[240px] max-w-md" />
        <Input type="date" value={from} onChange={(e) => setFrom(e.target.value)} className="w-auto" aria-label={t('from')} />
        <span className="text-muted">–</span>
        <Input type="date" value={to} onChange={(e) => setTo(e.target.value)} className="w-auto" aria-label={t('to')} />
      </div>
      <DataTable rows={data?.rows} cols={cols} loading={loading} rowKey={(r) => r.id} onRowClick={(r) => router.push(`/challans/${r.id}`)} empty={t('none')} />
      {data && <Pager page={page} setPage={setPage} count={data.count} />}
    </div>
  );
}
