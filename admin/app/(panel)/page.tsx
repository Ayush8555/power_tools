'use client';
import { useState } from 'react';
import Link from 'next/link';
import { useLocale, useTranslations } from 'next-intl';
import { Bar, BarChart, CartesianGrid, Line, LineChart, ResponsiveContainer, Tooltip, XAxis, YAxis } from 'recharts';
import { sb } from '@/lib/supabase/client';
import { must, useData } from '@/lib/use-data';
import { dateTime, inr, isoDay, num, rangeFor, type Period } from '@/lib/format';
import { Button, Card, Code, ErrorBox, Loading, PageHeader, Stat, Status, cx } from '@/components/ui';
import { PeriodPicker } from '@/components/period';
import { HandWrite } from '@/components/motion/hand';
import { WorkshopBand } from '@/components/motion/workshop';
import { AlertTriangle, CheckCircle2, ClipboardList, IndianRupee, Moon, PackageX, ShoppingBag, Sun, Sunrise, Sunset, UserPlus } from 'lucide-react';
import { useMe } from '@/components/admin-context';
import { BackInStockBanner, StockDialog, type StockResult } from '@/components/add-stock';

type Row = { id: string; code: string; name: string };
type Dash = {
  total_sale: number; orders: number; pending_orders: number; new_requests: number; running_out_count: number; out_of_stock_count: number;
  trend: { d: string; v: number }[]; by_category: { name: string; v: number }[]; share: { retail: number; wholesale: number };
  most_sold: (Row & { qty: number; value: number })[]; least_sold: (Row & { qty: number })[];
  running_out: (Row & { stock_qty: number; low_stock_at: number })[]; out_of_stock: (Row & { demand: number })[];
  top_customers: { id: string; name: string; customer_code: number; value: number }[];
  latest_orders: { id: string; booking_no: number; status: string; total_amount: number; placed_at: string; customer: string }[];
  missing_price: (Row & { price_category: string })[];
};

const axis = { stroke: 'var(--muted)', fontSize: 12 };
const tip = { contentStyle: { background: 'var(--surface)', border: '1px solid var(--line)', borderRadius: 10, color: 'var(--text)' } };

export default function Dashboard() {
  const t = useTranslations('dash');
  const locale = useLocale();
  const [period, setPeriod] = useState<Period>('month');
  const [from, setFrom] = useState(isoDay(new Date(Date.now() - 30 * 864e5)));
  const [to, setTo] = useState(isoDay());
  const [stockFor, setStockFor] = useState<{ id: string; code: string; name_en: string; stock_qty: number } | null>(null);
  const [back, setBack] = useState<{ id: string; name: string; n: number } | null>(null);
  const me = useMe();
  const { data: d, error, reload, loading } = useData(async () => {
    const [f, tt] = rangeFor(period, from, to);
    return must<Dash>(sb().rpc('admin_dashboard', { p_from: f.toISOString(), p_to: tt.toISOString() }));
  }, [period, from, to]);

  const afterStock = (r: StockResult, id: string) => {
    const p = d?.running_out.find((x) => x.id === id) ?? d?.out_of_stock.find((x) => x.id === id);
    if (r.waiting_customers > 0) setBack({ id, name: p?.name ?? '', n: r.waiting_customers });
    reload();
  };
  const share = d ? [{ name: t('retail'), v: Number(d.share.retail) }, { name: t('wholesale'), v: Number(d.share.wholesale) }] : [];

  return (
    <div>
      <WorkshopBand className="mb-6 px-5 py-5 md:px-7 md:py-6">
        <div className="flex items-center gap-2 text-[13px] font-semibold tracking-wide text-[#F5C27A]">
          <DayIcon /> {new Date().toLocaleDateString(locale === 'te' ? 'te-IN' : locale === 'hi' ? 'hi-IN' : 'en-IN', { weekday: 'long', day: 'numeric', month: 'long' })}
        </div>
        <HandWrite once="dash" text={t('welcome', { name: me.name.trim().split(/\s+/)[0] })} className="text-[32px] md:text-[40px] text-[#F5C27A] mt-1" />
        <p className="text-[15px] opacity-85 page-in max-w-[60%] md:max-w-none" style={{ animationDelay: '700ms' }}>{t('welcomeSub')}</p>
        {/* what needs doing now, straight from the numbers below */}
        {d && (
          <div className="stagger flex flex-wrap gap-2 mt-4 max-w-[66%] md:max-w-[62%]">
            {d.pending_orders > 0 && <Todo href="/orders" icon={<ClipboardList size={16} />} text={t('todoOrders', { n: d.pending_orders })} />}
            {d.new_requests > 0 && <Todo href="/requests" icon={<UserPlus size={16} />} text={t('todoRequests', { n: d.new_requests })} />}
            {d.running_out_count > 0 && <Todo href="/stock?filter=low" icon={<AlertTriangle size={16} />} text={t('todoStock', { n: d.running_out_count })} />}
            {!d.pending_orders && !d.new_requests && !d.running_out_count && (
              <span className="inline-flex items-center gap-2 h-9 px-3 rounded-chip bg-[#2F7D4F]/30 text-[14px] font-semibold"><CheckCircle2 size={16} /> {t('allClear')}</span>
            )}
          </div>
        )}
      </WorkshopBand>
      <PageHeader title={t('title')} action={<PeriodPicker value={period} onChange={setPeriod} from={from} to={to} setFrom={setFrom} setTo={setTo} />} />
      <ErrorBox error={error} retry={reload} />
      {back && <BackInStockBanner productId={back.id} name={back.name} waiting={back.n} onDone={() => setBack(null)} />}
      {!d ? <Loading /> : (
        <div className={cx('grid gap-5', loading && 'opacity-60')}>
          <div className="stagger grid grid-cols-2 md:grid-cols-3 xl:grid-cols-6 gap-3">
            <Stat icon={<IndianRupee size={18} />} label={t('totalSale')} value={inr(d.total_sale, false)} tone="accent" href="/reports?kind=sales_by_day" />
            <Stat icon={<ShoppingBag size={18} />} label={t('orders')} value={num(d.orders)} href="/orders?tab=all" />
            <Stat icon={<ClipboardList size={18} />} label={t('pendingOrders')} value={num(d.pending_orders)} tone={d.pending_orders ? 'warning' : undefined} href="/orders" />
            <Stat icon={<UserPlus size={18} />} label={t('newRequests')} value={num(d.new_requests)} tone={d.new_requests ? 'danger' : undefined} href="/requests" />
            <Stat icon={<AlertTriangle size={18} />} label={t('runningOut')} value={num(d.running_out_count)} tone={d.running_out_count ? 'warning' : undefined} href="/stock?filter=low" />
            <Stat icon={<PackageX size={18} />} label={t('outOfStock')} value={num(d.out_of_stock_count)} tone={d.out_of_stock_count ? 'danger' : undefined} href="/stock?filter=out" />
          </div>

          {d.missing_price.length > 0 && (
            <div className="rounded-card border border-warning bg-surface p-3 text-[15px]">
              <b>{t('missingPrice')}</b>{' '}
              {d.missing_price.slice(0, 6).map((m) => <Link key={m.id + m.price_category} href={`/stock?q=${m.code}`} className="mr-3 underline">#{m.code} ({m.price_category})</Link>)}
            </div>
          )}

          <div className="grid lg:grid-cols-3 gap-4">
            <Card title={t('salesTrend')} className="lg:col-span-2">
              <div className="h-64">
                <ResponsiveContainer>
                  <LineChart data={d.trend.map((x) => ({ ...x, v: Number(x.v) }))} margin={{ left: 8, right: 8, top: 8 }}>
                    <CartesianGrid stroke="var(--line)" vertical={false} />
                    <XAxis dataKey="d" tick={axis} tickLine={false} axisLine={{ stroke: 'var(--line)' }} tickFormatter={(v: string) => v.slice(5)} />
                    <YAxis tick={axis} tickLine={false} axisLine={false} width={64} tickFormatter={(v: number) => inr(v, false)} />
                    <Tooltip {...tip} formatter={(v) => [inr(Number(v)), t('sale')]} />
                    <Line type="monotone" dataKey="v" stroke="var(--accent)" strokeWidth={2.5} dot={false} />
                  </LineChart>
                </ResponsiveContainer>
              </div>
            </Card>
            <Card title={t('retailVsWholesale')}>
              <div className="h-64">
                <ResponsiveContainer>
                  <BarChart data={share} margin={{ left: 8, right: 8, top: 8 }}>
                    <CartesianGrid stroke="var(--line)" vertical={false} />
                    <XAxis dataKey="name" tick={axis} tickLine={false} axisLine={{ stroke: 'var(--line)' }} />
                    <YAxis tick={axis} tickLine={false} axisLine={false} width={64} tickFormatter={(v: number) => inr(v, false)} />
                    <Tooltip {...tip} cursor={{ fill: 'var(--surface2)' }} formatter={(v) => [inr(Number(v)), t('sale')]} />
                    <Bar dataKey="v" fill="var(--primary2)" radius={[6, 6, 0, 0]} maxBarSize={64} />
                  </BarChart>
                </ResponsiveContainer>
              </div>
            </Card>
          </div>
          <Card title={t('byCategory')}>
            <div style={{ height: Math.max(160, d.by_category.length * 40) }}>
              <ResponsiveContainer>
                <BarChart data={d.by_category.map((x) => ({ ...x, v: Number(x.v) }))} layout="vertical" margin={{ left: 8, right: 24 }}>
                  <CartesianGrid stroke="var(--line)" horizontal={false} />
                  <XAxis type="number" tick={axis} tickLine={false} axisLine={false} tickFormatter={(v: number) => inr(v, false)} />
                  <YAxis type="category" dataKey="name" tick={axis} tickLine={false} axisLine={false} width={140} />
                  <Tooltip {...tip} cursor={{ fill: 'var(--surface2)' }} formatter={(v) => [inr(Number(v)), t('sale')]} />
                  <Bar dataKey="v" fill="var(--accent)" radius={[0, 6, 6, 0]} maxBarSize={26} />
                </BarChart>
              </ResponsiveContainer>
            </div>
          </Card>

          <div className="grid md:grid-cols-2 xl:grid-cols-3 gap-4">
            <List title={t('mostSold')} rows={d.most_sold} render={(r) => <span className="num font-semibold">{t('sold', { n: r.qty })}</span>} />
            <List title={t('leastSold')} rows={d.least_sold} render={(r) => <span className={cx('num font-semibold', !r.qty && 'text-danger')}>{t('sold', { n: r.qty })}</span>} />
            <List title={t('runningOutList')} rows={d.running_out} render={(r) => (
              <span className="flex items-center gap-2">
                <span className="num font-bold text-warning">{r.stock_qty}</span>
                <Button size="sm" variant="outline" onClick={() => setStockFor({ id: r.id, code: r.code, name_en: r.name, stock_qty: r.stock_qty })}>{t('addStock')}</Button>
              </span>)} />
            <List title={t('outOfStockList')} rows={d.out_of_stock} render={(r) => (
              <span className="flex items-center gap-2">
                {r.demand > 0 && <span className="text-[13px] text-warning font-semibold">{t('waiting', { n: r.demand })}</span>}
                <Button size="sm" variant="outline" onClick={() => setStockFor({ id: r.id, code: r.code, name_en: r.name, stock_qty: 0 })}>{t('addStock')}</Button>
              </span>)} />
            <Card title={t('topCustomers')}>
              {d.top_customers.length === 0 ? <p className="text-muted">{t('noneYet')}</p> : (
                <ol className="grid gap-1">
                  {d.top_customers.map((c, i) => (
                    <li key={c.id}><Link href={`/customers/${c.id}`} className="flex items-center gap-3 min-h-11 hover:bg-surface2 rounded-sm px-2">
                      <span className="text-muted w-5 num">{i + 1}</span><span className="flex-1 truncate font-medium">{c.name}</span>
                      <span className="num font-semibold text-accent">{inr(c.value, false)}</span></Link></li>
                  ))}
                </ol>)}
            </Card>
            <Card title={t('latestOrders')}>
              {d.latest_orders.length === 0 ? <p className="text-muted">{t('noneYet')}</p> : (
                <ul className="grid gap-1">
                  {d.latest_orders.map((o) => (
                    <li key={o.id}><Link href={`/orders/${o.id}`} className="flex items-center gap-3 min-h-11 hover:bg-surface2 rounded-sm px-2">
                      <span className="font-bold num">#{o.booking_no}</span>
                      <span className="flex-1 min-w-0"><span className="block truncate">{o.customer}</span><span className="block text-[12px] text-muted">{dateTime(o.placed_at, locale)}</span></span>
                      <span className="num font-semibold">{inr(o.total_amount, false)}</span><Status s={o.status} /></Link></li>
                  ))}
                </ul>)}
            </Card>
          </div>
        </div>
      )}
      <StockDialog product={stockFor} mode="add" onClose={() => setStockFor(null)} onDone={afterStock} />
    </div>
  );
}

function List<T extends Row>({ title, rows, render }: { title: string; rows: T[]; render: (r: T) => React.ReactNode }) {
  const t = useTranslations('dash');
  return (
    <Card title={title}>
      {rows.length === 0 ? <p className="text-muted">{t('noneYet')}</p> : (
        <ul className="grid gap-1">
          {rows.map((r) => (
            <li key={r.id} className="flex items-center gap-3 min-h-11 px-2 hover:bg-surface2 rounded-sm">
              <Link href={`/products/${r.id}`} className="flex-1 min-w-0 flex items-center gap-2"><Code>{r.code}</Code><span className="truncate">{r.name}</span></Link>
              {render(r)}
            </li>
          ))}
        </ul>)}
    </Card>
  );
}

function DayIcon() {
  const h = new Date().getHours();
  const I = h >= 5 && h < 12 ? Sunrise : h < 17 && h >= 12 ? Sun : h >= 17 && h < 20 ? Sunset : Moon;
  return <I size={16} />;
}

function Todo({ href, icon, text }: { href: string; icon: React.ReactNode; text: string }) {
  return (
    <Link href={href} prefetch className="press inline-flex items-center gap-2 h-9 px-3 rounded-chip bg-[#F2E2C8]/12 hover:bg-[#F2E2C8]/20 border border-[#F2E2C8]/20 text-[14px] font-semibold">
      {icon}{text}
    </Link>
  );
}
