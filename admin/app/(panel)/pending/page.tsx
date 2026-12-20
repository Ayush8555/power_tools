'use client';
import { useMemo, useState } from 'react';
import Link from 'next/link';
import { useTranslations } from 'next-intl';
import { Bell, ChevronDown, ChevronRight, X } from 'lucide-react';
import { sb } from '@/lib/supabase/client';
import { must, useData } from '@/lib/use-data';
import { date, num } from '@/lib/format';
import { useMe, can } from '@/components/admin-context';
import { useToast } from '@/components/toast';
import { useConfirm } from '@/components/confirm';
import { Button, CallButtons, Card, Empty, ErrorBox, Loading, PageHeader, SearchBox, Tabs, cx } from '@/components/ui';

type Item = { id: string; pending_qty: number; created_at: string; source_booking_id: string | null;
  products: { id: string; code: string; name_en: string; stock_qty: number };
  customers: { id: string; firm_name: string | null; owner_name: string; phone: string | null; city: string | null };
  bookings: { booking_no: number } | null };

export default function PendingPage() {
  const t = useTranslations('pend');
  const me = useMe();
  const toast = useToast();
  const confirm = useConfirm();
  const [tab, setTab] = useState<'product' | 'customer'>('product');
  const [q, setQ] = useState('');
  const [open, setOpen] = useState<Set<string>>(new Set());
  const d = useData(() => must<Item[]>(sb().from('pending_items')
    .select('id, pending_qty, created_at, source_booking_id, products(id, code, name_en, stock_qty), customers(id, firm_name, owner_name, phone, city), bookings(booking_no)')
    .gt('pending_qty', 0).order('created_at')), []);

  const groups = useMemo(() => {
    const s = q.trim().toLowerCase();
    const items = (d.data ?? []).filter((i) => !s || [i.products.code, i.products.name_en, i.customers.firm_name, i.customers.owner_name, i.customers.phone, i.customers.city].some((x) => x?.toLowerCase().includes(s)));
    const m = new Map<string, { key: string; items: Item[] }>();
    items.forEach((i) => { const k = tab === 'product' ? i.products.id : i.customers.id; if (!m.has(k)) m.set(k, { key: k, items: [] }); m.get(k)!.items.push(i); });
    return [...m.values()].sort((a, b) => sum(b.items) - sum(a.items));
  }, [d.data, q, tab]);

  if (d.error) return <ErrorBox error={d.error} retry={d.reload} />;
  if (!d.data) return <Loading />;
  const toggle = (k: string) => { const n = new Set(open); if (n.has(k)) n.delete(k); else n.add(k); setOpen(n); };
  const notify = async (p: Item['products'], n: number) => {
    const { data, error } = await sb().rpc('notify_pending_back', { p_product: p.id });
    if (error) return toast.error(error);
    toast.saved(t('notified', { n: data ?? n }));
  };
  const clear = async (i: Item) => {
    const r = await confirm({ title: t('clearTitle'), text: t('clearText', { qty: i.pending_qty, code: i.products.code, shop: i.customers.firm_name || i.customers.owner_name }), danger: true, yes: t('clear') });
    if (!r) return;
    const { error } = await sb().from('pending_items').update({ pending_qty: 0 }).eq('id', i.id);
    if (error) return toast.error(error);
    toast.saved(); d.setData(d.data!.filter((x) => x.id !== i.id));
  };
  const totalQty = sum(d.data);

  return (
    <div>
      <PageHeader title={t('title')} sub={t('sub', { qty: num(totalQty), n: new Set(d.data.map((i) => i.customers.id)).size })} />
      <Tabs value={tab} onChange={(v) => { setTab(v); setOpen(new Set()); }} items={[{ key: 'product', label: t('byProduct') }, { key: 'customer', label: t('byCustomer') }]} />
      <SearchBox value={q} onChange={setQ} placeholder={t('search')} className="mb-4 max-w-md" />
      {groups.length === 0 ? <Empty text={t('none')} /> : (
        <div className="grid gap-2">
          {groups.map((g) => {
            const first = g.items[0]; const isOpen = open.has(g.key); const qty = sum(g.items);
            const p = first.products; const c = first.customers;
            return (
              <Card bare key={g.key}>
                <div className="flex flex-wrap items-center gap-3 p-3">
                  <button className="flex items-center gap-2 flex-1 min-w-[220px] text-left min-h-11" onClick={() => toggle(g.key)} aria-expanded={isOpen}>
                    {isOpen ? <ChevronDown size={18} /> : <ChevronRight size={18} />}
                    {tab === 'product'
                      ? <span><span className="code text-accent">#{p.code}</span> <span className="font-semibold">{p.name_en}</span></span>
                      : <span><span className="font-semibold">{c.firm_name || c.owner_name}</span>{c.city && <span className="text-text2"> · {c.city}</span>}</span>}
                  </button>
                  <span className="text-[14px] text-text2">{tab === 'product' ? t('nCustomers', { n: g.items.length }) : t('nProducts', { n: g.items.length })}</span>
                  <span className="font-bold num text-[17px]">{t('qty', { n: num(qty) })}</span>
                  {tab === 'product' && <span className={cx('text-[14px] font-semibold', p.stock_qty > 0 ? 'text-success' : 'text-danger')}>{t('inStock', { n: num(p.stock_qty) })}</span>}
                  {tab === 'product' && p.stock_qty > 0 && <Button size="sm" variant="accent" icon={<Bell size={16} />} onClick={() => notify(p, g.items.length)}>{t('notify', { n: g.items.length })}</Button>}
                  {tab === 'customer' && <><CallButtons phone={c.phone} />{can(me.role, 'manager') && <Link href={`/challans/new?customer=${c.id}`}><Button size="sm" variant="outline">{t('makeChallan')}</Button></Link>}</>}
                </div>
                {isOpen && (
                  <ul className="border-t border-line">
                    {g.items.map((i) => (
                      <li key={i.id} className="flex flex-wrap items-center gap-3 px-4 py-2 border-b border-line last:border-0">
                        <span className="flex-1 min-w-[200px]">
                          {tab === 'product'
                            ? <Link href={`/customers/${i.customers.id}`} className="font-semibold hover:underline">{i.customers.firm_name || i.customers.owner_name}</Link>
                            : <Link href={`/products/${i.products.id}`} className="hover:underline"><span className="code text-accent">#{i.products.code}</span> {i.products.name_en}</Link>}
                          <span className="block text-[13px] text-muted">
                            {date(i.created_at)}{i.bookings && <> · <Link href={`/orders/${i.source_booking_id}`} className="text-accent">#{i.bookings.booking_no}</Link></>}
                            {tab === 'customer' && <> · {t('inStock', { n: num(i.products.stock_qty) })}</>}
                          </span>
                        </span>
                        <span className="num font-semibold">{t('qty', { n: num(i.pending_qty) })}</span>
                        {tab === 'product' && <CallButtons phone={i.customers.phone} />}
                        {can(me.role, 'manager') && <button className="w-11 h-11 inline-flex items-center justify-center text-danger" aria-label={t('clear')} onClick={() => clear(i)}><X size={17} /></button>}
                      </li>))}
                  </ul>
                )}
              </Card>);
          })}
        </div>
      )}
    </div>
  );
}
const sum = (l: { pending_qty: number }[]) => l.reduce((a, i) => a + i.pending_qty, 0);
