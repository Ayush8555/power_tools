'use client';
import { useState } from 'react';
import Link from 'next/link';
import { useTranslations } from 'next-intl';
import { sb } from '@/lib/supabase/client';
import { must, useData, useDebounced } from '@/lib/use-data';
import { dateTime, isoDay } from '@/lib/format';
import { PAGE, Pager } from '@/components/data-table';
import { Empty, ErrorBox, Input, Loading, PageHeader, SearchBox, Select } from '@/components/ui';

type Log = { id: string; action: string; table: string | null; row_id: string | null; before: Record<string, unknown> | null; after: Record<string, unknown> | null; at: string; admins: { name: string } | null };
const TABLES = ['products', 'product_prices', 'stock_movements', 'customers', 'bookings', 'challans', 'price_categories', 'coupons', 'reminders', 'banners', 'settings', 'admins'];
const LINK: Record<string, string> = { products: '/products/', customers: '/customers/', bookings: '/orders/', challans: '/challans/' };
const SKIP = new Set(['updated_at', 'created_at', 'search_tsv', 'id']);

export default function ActivityPage() {
  const t = useTranslations('act');
  const [q, setQ] = useState(''); const dq = useDebounced(q.trim());
  const [table, setTable] = useState('');
  const [who, setWho] = useState('');
  const [day, setDay] = useState('');
  const [page, setPage] = useState(0);
  const admins = useData(() => must<{ id: string; name: string }[]>(sb().from('admins').select('id, name').order('name')), []);
  const d = useData(async () => {
    let qb = sb().from('audit_log').select('id, action, table, row_id, before, after, at, admins(name)', { count: 'exact' }).order('at', { ascending: false }).range(page * PAGE, page * PAGE + PAGE - 1);
    if (table) qb = qb.eq('table', table);
    if (who) qb = qb.eq('admin_id', who);
    if (day) { const s = new Date(`${day}T00:00:00+05:30`); qb = qb.gte('at', s.toISOString()).lt('at', new Date(s.getTime() + 864e5).toISOString()); }
    if (dq) qb = qb.or(`action.ilike.%${dq.replace(/[%,()]/g, '')}%,after::text.ilike.%${dq.replace(/[%,()]/g, '')}%,before::text.ilike.%${dq.replace(/[%,()]/g, '')}%`);
    const { data, error, count } = await qb; if (error) throw error;
    return { rows: data as unknown as Log[], count: count ?? 0 };
  }, [dq, table, who, day, page]);

  const what = (l: Log) => {
    const name = (l.after?.name_en ?? l.after?.firm_name ?? l.after?.owner_name ?? l.after?.code ?? l.after?.title_en ?? l.after?.name ?? l.after?.key ?? l.before?.name_en ?? l.before?.code ?? l.after?.booking_no ?? l.after?.challan_no) as string | number | undefined;
    if (!l.before || !l.after) return name != null ? String(name) : '';
    const keys = Object.keys(l.after).filter((k) => !SKIP.has(k) && JSON.stringify(l.after![k]) !== JSON.stringify(l.before![k]));
    const short = (v: unknown) => { const s = typeof v === 'string' ? v : JSON.stringify(v); return s && s.length > 40 ? `${s.slice(0, 40)}…` : s; };
    return `${name != null ? `${name}: ` : ''}${keys.slice(0, 4).map((k) => `${k} ${short(l.before![k])} → ${short(l.after![k])}`).join(' · ')}${keys.length > 4 ? ` · +${keys.length - 4}` : ''}`;
  };
  const reset = () => setPage(0);
  return (
    <div>
      <PageHeader title={t('title')} sub={t('sub')} />
      <div className="flex flex-wrap gap-3 mb-4">
        <SearchBox value={q} onChange={(v) => { setQ(v); reset(); }} placeholder={t('search')} className="w-full sm:w-80" />
        <Select value={table} onChange={(e) => { setTable(e.target.value); reset(); }} className="!w-auto" aria-label={t('what')}>
          <option value="">{t('allThings')}</option>{TABLES.map((x) => <option key={x} value={x}>{t(`table.${x}`)}</option>)}
        </Select>
        <Select value={who} onChange={(e) => { setWho(e.target.value); reset(); }} className="!w-auto" aria-label={t('who')}>
          <option value="">{t('everyone')}</option>{admins.data?.map((a) => <option key={a.id} value={a.id}>{a.name}</option>)}
        </Select>
        <Input type="date" value={day} max={isoDay()} onChange={(e) => { setDay(e.target.value); reset(); }} className="!w-auto" aria-label={t('day')} />
      </div>
      {d.error ? <ErrorBox error={d.error} retry={d.reload} /> : !d.data ? <Loading /> : d.data.rows.length === 0 ? <Empty text={t('none')} /> : (
        <div className="bg-surface border border-line rounded-card divide-y divide-line">
          {d.data.rows.map((l) => (
            <div key={l.id} className="flex flex-wrap gap-x-4 gap-y-1 p-3 text-[14px]">
              <span className="w-40 shrink-0 text-muted">{dateTime(l.at)}</span>
              <span className="w-32 shrink-0 font-semibold">{l.admins?.name ?? t('system')}</span>
              <span className="w-40 shrink-0">{t.has(`action.${l.action}`) ? t(`action.${l.action}`) : l.action}{l.table && <span className="text-muted"> · {t.has(`table.${l.table}`) ? t(`table.${l.table}`) : l.table}</span>}</span>
              <span className="flex-1 min-w-[220px] text-text2 break-words">
                {l.row_id && l.table && LINK[l.table] ? <Link href={`${LINK[l.table]}${l.row_id}`} className="hover:underline">{what(l) || t('open')}</Link> : what(l)}
              </span>
            </div>))}
        </div>
      )}
      {d.data && <Pager page={page} count={d.data.count} setPage={setPage} />}
    </div>
  );
}
