'use client';
import { Fragment, use, useState } from 'react';
import Link from 'next/link';
import { useLocale, useTranslations } from 'next-intl';
import { Bar, BarChart, ResponsiveContainer, Tooltip, XAxis, YAxis } from 'recharts';
import { ChevronDown, ChevronRight, Download, Printer, Pencil, Percent, Tags, FileText, KeyRound, Ban, CircleCheck } from 'lucide-react';
import { sb, mediaUrl } from '@/lib/supabase/client';
import { must, useData } from '@/lib/use-data';
import { useCatalog } from '@/lib/catalog';
import { date, dateTime, inr, isoDay, num, rangeFor, type Period } from '@/lib/format';
import { downloadCsv } from '@/lib/excel';
import { openChallanPdf } from '@/components/challan-pdf';
import { useToast } from '@/components/toast';
import { useConfirm } from '@/components/confirm';
import { Button, CallButtons, Card, Dialog, Empty, ErrorBox, Field, Input, Loading, Stat, Status, Switch, Tabs, Textarea, cx } from '@/components/ui';
import { DataTable, type Col } from '@/components/data-table';
import { PeriodPicker } from '@/components/period';
import { DiscountDialog, PricingDialog } from '@/components/customer-dialogs';

type Cust = { id: string; customer_code: number; type: string; requested_type: string | null; price_category_id: string | null; firm_name: string | null; owner_name: string;
  email: string | null; phone: string | null; alt_phone: string | null; gstin: string | null; address: string | null; city: string | null; state: string | null; pincode: string | null;
  photo_url: string | null; shop_photo_url: string | null; special_discount_pct: number; credit_limit: number; credit_used: number; status: string; reject_reason: string | null;
  approved_at: string | null; approved_by: string | null; language: string; last_login_at: string | null; last_app_version: string | null; device_model: string | null; created_at: string;
  price_categories: { name: string } | null; admins: { name: string } | null };
type Summary = { total_purchase: number; this_month: number; total_orders: number; last_order_at: string | null; pending_qty: number;
  by_category: { id: string; category: string; subcategory: string; code: string; product: string; qty: number; value: number }[];
  products_bought: { product_id: string; code: string; name: string; qty: number; last_price: number; last_date: string }[] };
type Tab = 'cat' | 'orders' | 'bought' | 'pending' | 'challans' | 'users' | 'notes' | 'activity';

export default function CustomerPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = use(params);
  const t = useTranslations('cust');
  const locale = useLocale();
  const toast = useToast();
  const confirm = useConfirm();
  const cat = useCatalog();
  const [tab, setTab] = useState<Tab>('cat');
  const [dlg, setDlg] = useState<'edit' | 'pricing' | 'discount' | null>(null);
  const c = useData(() => must<Cust>(sb().from('customers').select('*, price_categories(name), admins!customers_approved_by_fkey(name)').eq('id', id).single()), [id]);
  const sum = useData(() => must<Summary>(sb().rpc('admin_customer_summary', { p_id: id })), [id]);
  const reloadAll = () => { c.reload(); sum.reload(); };
  if (c.error) return <ErrorBox error={c.error} retry={c.reload} />;
  if (!c.data) return <Loading />;
  const x = c.data;
  const name = x.firm_name ?? x.owner_name;

  const resetPw = async () => {
    if (!x.email) return;
    if (!(await confirm({ title: t('resetPwTitle'), text: t('resetPwText', { email: x.email }) }))) return;
    const { error } = await sb().auth.resetPasswordForEmail(x.email);
    if (error) return toast.error(error);
    toast.saved(t('resetPwSent'));
  };
  const block = async () => {
    const to = x.status === 'blocked' ? 'active' : 'blocked';
    if (!(await confirm({ title: t(to === 'blocked' ? 'blockTitle' : 'unblockTitle', { name }), text: to === 'blocked' ? t('blockText') : undefined, danger: to === 'blocked', yes: t(to === 'blocked' ? 'block' : 'unblock') }))) return;
    const { error } = await sb().rpc('set_customer_status', { p_id: id, p_status: to });
    if (error) return toast.error(error);
    toast.saved(); c.reload();
  };

  return (
    <div>
      <Link href="/customers" className="text-accent font-semibold text-sm">← {t('title')}</Link>
      <div className="bg-surface border border-line rounded-card p-4 md:p-5 mt-2 mb-4">
        <div className="flex flex-col md:flex-row gap-4">
          <div className="flex gap-3 shrink-0">
            <Photo path={x.photo_url} label={t('photo')} />
            <Photo path={x.shop_photo_url} label={t('shopPhoto')} />
          </div>
          <div className="flex-1 min-w-0">
            <div className="flex flex-wrap items-center gap-2">
              <h1 className="h-display text-[28px]">{name}</h1>
              <Status s={x.status} />
              <span className="code bg-surface2 rounded-sm px-1.5 py-0.5">#{x.customer_code}</span>
              <span className="text-sm font-semibold rounded-chip px-2.5 py-0.5 bg-surface2">{t(`type.${x.type}`)}{x.price_categories && ` · ${x.price_categories.name}`}</span>
            </div>
            {x.firm_name && <div className="text-text2 font-medium">{x.owner_name}</div>}
            <dl className="grid sm:grid-cols-2 xl:grid-cols-3 gap-x-6 gap-y-1 mt-3 text-[14px]">
              <Info k={t('loginEmail')} v={x.email} />
              <Info k={t('loginPhone')} v={x.phone} />
              <Info k={t('altPhone')} v={x.alt_phone} />
              <Info k="GSTIN" v={x.gstin} mono />
              <Info k={t('address')} v={[x.address, x.city, x.state, x.pincode].filter(Boolean).join(', ')} />
              <Info k={t('joined')} v={date(x.created_at, locale)} />
              <Info k={t('approvedBy')} v={x.approved_at ? `${x.admins?.name ?? '—'} · ${date(x.approved_at, locale)}` : null} />
              <Info k={t('lastLogin')} v={x.last_login_at ? dateTime(x.last_login_at, locale) : null} />
              <Info k={t('appVersion')} v={x.last_app_version} />
              <Info k={t('device')} v={x.device_model} />
              <Info k={t('language')} v={t(`lang.${x.language}`)} />
              {x.reject_reason && <Info k={t('rejectReason')} v={x.reject_reason} />}
            </dl>
          </div>
        </div>
        <div className="flex flex-wrap gap-2 mt-4 pt-4 border-t border-line">
          <CallButtons phone={x.phone} />
          <Button variant="outline" icon={<Pencil size={18} />} onClick={() => setDlg('edit')}>{t('edit')}</Button>
          <Button variant="outline" icon={<Tags size={18} />} onClick={() => setDlg('pricing')}>{t('changePricing')}</Button>
          <Button variant="outline" icon={<Percent size={18} />} onClick={() => setDlg('discount')}>{t('giveDiscount')}</Button>
          <Link href={`/challans/new?customer=${id}`}><Button variant="outline" icon={<FileText size={18} />}>{t('generateChallan')}</Button></Link>
          {x.email && <Button variant="outline" icon={<KeyRound size={18} />} onClick={resetPw}>{t('resetPw')}</Button>}
          {['active', 'blocked'].includes(x.status) && (
            <Button variant={x.status === 'blocked' ? 'outline' : 'ghost'} className={x.status === 'blocked' ? '' : 'text-danger'} icon={x.status === 'blocked' ? <CircleCheck size={18} /> : <Ban size={18} />} onClick={block}>
              {t(x.status === 'blocked' ? 'unblock' : 'block')}
            </Button>
          )}
        </div>
      </div>

      <div className="grid grid-cols-2 md:grid-cols-3 xl:grid-cols-6 gap-3 mb-5">
        <Stat label={t('totalPurchase')} value={sum.data ? inr(sum.data.total_purchase, false) : '…'} tone="accent" />
        <Stat label={t('thisMonth')} value={sum.data ? inr(sum.data.this_month, false) : '…'} />
        <Stat label={t('totalOrders')} value={sum.data ? num(sum.data.total_orders) : '…'} sub={sum.data?.last_order_at ? t('lastOn', { d: date(sum.data.last_order_at, locale) }) : undefined} />
        <Stat label={t('pendingQty')} value={sum.data ? num(sum.data.pending_qty) : '…'} tone={sum.data?.pending_qty ? 'warning' : undefined} />
        <Stat label={t('currentDiscount')} value={`${Number(x.special_discount_pct)}%`} />
        <Stat label={t('credit')} value={`${inr(x.credit_used, false)} / ${inr(x.credit_limit, false)}`} />
      </div>

      <Tabs value={tab} onChange={setTab} items={(['cat', 'orders', 'bought', 'pending', 'challans', 'users', 'notes', 'activity'] as Tab[]).map((k) => ({ key: k, label: t(`tabs.${k}`) }))} />
      {tab === 'cat' && <ByCategory id={id} name={name} />}
      {tab === 'orders' && <Orders id={id} />}
      {tab === 'bought' && <Bought rows={sum.data?.products_bought} />}
      {tab === 'pending' && <Pending id={id} />}
      {tab === 'challans' && <Challans id={id} />}
      {tab === 'users' && <Users id={id} />}
      {tab === 'notes' && <Notes id={id} />}
      {tab === 'activity' && <Activity id={id} />}

      {dlg === 'edit' && <EditDialog c={x} onClose={() => setDlg(null)} onDone={reloadAll} />}
      {dlg === 'pricing' && cat.data && <PricingDialog c={x} pcs={cat.data.pcs} onClose={() => setDlg(null)} onDone={reloadAll} />}
      {dlg === 'discount' && <DiscountDialog c={x} onClose={() => setDlg(null)} onDone={reloadAll} />}
    </div>
  );
}

function Photo({ path, label }: { path: string | null; label: string }) {
  const url = mediaUrl(path, 'customer');
  return (
    <figure className="w-24 text-center">
      {url ? <a href={url} target="_blank" rel="noreferrer"><img src={url} alt={label} className="w-24 h-24 object-cover rounded-card bg-tile" /></a>
        : <div className="w-24 h-24 rounded-card bg-tile" />}
      <figcaption className="text-[12px] text-muted mt-1">{label}</figcaption>
    </figure>
  );
}
function Info({ k, v, mono }: { k: string; v: string | null | undefined; mono?: boolean }) {
  return <div className="flex gap-2 min-w-0"><dt className="text-muted shrink-0">{k}:</dt><dd className={cx('min-w-0 break-words', mono && 'code')}>{v || '—'}</dd></div>;
}

function ByCategory({ id, name }: { id: string; name: string }) {
  const t = useTranslations('cust');
  const [period, setPeriod] = useState<Period>('year');
  const [from, setFrom] = useState(isoDay(new Date(Date.now() - 365 * 864e5))); const [to, setTo] = useState(isoDay());
  const [open, setOpen] = useState<Record<string, boolean>>({});
  const { data } = useData(async () => {
    const [f, tt] = rangeFor(period, from, to);
    return must<Summary>(sb().rpc('admin_customer_summary', { p_id: id, p_from: f.toISOString(), p_to: tt.toISOString() }));
  }, [id, period, from, to]);
  const rows = data?.by_category ?? [];
  const tree = new Map<string, { qty: number; value: number; subs: Map<string, { qty: number; value: number; items: typeof rows }> }>();
  rows.forEach((r) => {
    const c = tree.get(r.category) ?? { qty: 0, value: 0, subs: new Map() };
    c.qty += Number(r.qty); c.value += Number(r.value);
    const s = c.subs.get(r.subcategory) ?? { qty: 0, value: 0, items: [] };
    s.qty += Number(r.qty); s.value += Number(r.value); s.items.push(r);
    c.subs.set(r.subcategory, s); tree.set(r.category, c);
  });
  const chart = [...tree.entries()].map(([k, v]) => ({ name: k, v: Math.round(v.value) })).sort((a, b) => b.v - a.v);
  const csv = () => downloadCsv(`purchases-${name}`, ['Product category', 'Sub-category', 'Code', 'Product', 'Qty', 'Value'], rows.map((r) => [r.category, r.subcategory, r.code, r.product, r.qty, Number(r.value)]));
  return (
    <div className="grid gap-4">
      <div className="flex flex-wrap justify-between gap-2 no-print">
        <PeriodPicker value={period} onChange={setPeriod} from={from} to={to} setFrom={setFrom} setTo={setTo} />
        <div className="flex gap-2">
          <Button variant="outline" icon={<Download size={18} />} onClick={csv} disabled={!rows.length}>CSV</Button>
          <Button variant="outline" icon={<Printer size={18} />} onClick={() => window.print()} disabled={!rows.length}>PDF</Button>
        </div>
      </div>
      {!data ? <Loading /> : rows.length === 0 ? <Empty text={t('noPurchases')} /> : (<>
        <Card title={t('categoryShare')}>
          <div style={{ height: Math.max(140, chart.length * 38) }}>
            <ResponsiveContainer>
              <BarChart data={chart} layout="vertical" margin={{ left: 8, right: 24 }}>
                <XAxis type="number" hide /><YAxis type="category" dataKey="name" width={140} tick={{ fill: 'var(--muted)', fontSize: 12 }} tickLine={false} axisLine={false} />
                <Tooltip contentStyle={{ background: 'var(--surface)', border: '1px solid var(--line)', borderRadius: 10 }} formatter={(v) => inr(Number(v))} cursor={{ fill: 'var(--surface2)' }} />
                <Bar dataKey="v" fill="var(--accent)" radius={[0, 6, 6, 0]} maxBarSize={24} />
              </BarChart>
            </ResponsiveContainer>
          </div>
        </Card>
        <div className="bg-surface border border-line rounded-card overflow-hidden">
          <table className="w-full text-[15px]">
            <thead><tr className="text-[13px] text-muted text-left border-b border-line"><th className="px-3 py-2.5">{t('productCategory')}</th><th className="px-3 py-2.5 text-right">{t('qty')}</th><th className="px-3 py-2.5 text-right">{t('value')}</th></tr></thead>
            <tbody>
              {[...tree.entries()].map(([cname, c]) => (
                <Fragment key={cname}>
                  <tr className="border-b border-line bg-surface2/50 cursor-pointer" onClick={() => setOpen((o) => ({ ...o, [cname]: !o[cname] }))}>
                    <td className="px-3 py-2.5 font-bold"><span className="inline-flex items-center gap-1">{open[cname] ? <ChevronDown size={16} /> : <ChevronRight size={16} />}{cname}</span></td>
                    <td className="px-3 py-2.5 text-right num font-semibold">{num(c.qty)}</td><td className="px-3 py-2.5 text-right num font-bold text-accent">{inr(c.value)}</td>
                  </tr>
                  {open[cname] && [...c.subs.entries()].map(([sname, s]) => (
                    <Fragment key={sname}>
                      <tr className="border-b border-line"><td className="pl-9 pr-3 py-2 font-semibold">{sname}</td><td className="px-3 py-2 text-right num">{num(s.qty)}</td><td className="px-3 py-2 text-right num">{inr(s.value)}</td></tr>
                      {s.items.map((p) => (
                        <tr key={p.code} className="border-b border-line text-text2"><td className="pl-14 pr-3 py-1.5"><span className="code">#{p.code}</span> {p.product}</td><td className="px-3 py-1.5 text-right num">{num(p.qty)}</td><td className="px-3 py-1.5 text-right num">{inr(p.value)}</td></tr>
                      ))}
                    </Fragment>
                  ))}
                </Fragment>
              ))}
            </tbody>
          </table>
        </div>
      </>)}
    </div>
  );
}

type Order = { id: string; booking_no: number; status: string; total_amount: number; extra_discount_amt: number; coupon_discount_amt: number; placed_at: string; booking_items: { count: number }[] };
function Orders({ id }: { id: string }) {
  const t = useTranslations('cust');
  const locale = useLocale();
  const { data, loading } = useData(async () => {
    const [b, ch] = await Promise.all([
      must<Order[]>(sb().from('bookings').select('id, booking_no, status, total_amount, extra_discount_amt, coupon_discount_amt, placed_at, booking_items(count)').eq('customer_id', id).order('placed_at', { ascending: false })),
      must<{ id: string; challan_no: string; booking_ids: string[]; is_cancelled: boolean }[]>(sb().from('challans').select('id, challan_no, booking_ids, is_cancelled').eq('customer_id', id)),
    ]);
    return b.map((o) => ({ ...o, challans: ch.filter((c) => c.booking_ids.includes(o.id) && !c.is_cancelled) }));
  }, [id]);
  const cols: Col<Order & { challans: { id: string; challan_no: string }[] }>[] = [
    { id: 'no', header: t('bookingId'), main: true, cell: (o) => <Link href={`/orders/${o.id}`} className="font-bold text-accent">#{o.booking_no}</Link>, sort: (o) => o.booking_no },
    { id: 'date', header: t('date'), cell: (o) => dateTime(o.placed_at, locale), sort: (o) => o.placed_at },
    { id: 'items', header: t('items'), cell: (o) => num(o.booking_items[0]?.count ?? 0) },
    { id: 'amt', header: t('amount'), className: 'text-right', cell: (o) => <span className="num font-semibold">{inr(o.total_amount)}</span>, sort: (o) => Number(o.total_amount) },
    { id: 'disc', header: t('discount'), className: 'text-right', cell: (o) => { const d = Number(o.extra_discount_amt) + Number(o.coupon_discount_amt); return d ? <span className="num text-success">−{inr(d)}</span> : '—'; } },
    { id: 'st', header: t('status'), cell: (o) => <Status s={o.status} /> },
    { id: 'ch', header: t('challan'), cell: (o) => o.challans.length ? o.challans.map((c) => <Link key={c.id} href={`/challans/${c.id}`} className="text-info underline mr-2">{c.challan_no}</Link>) : '—' },
  ];
  return <DataTable rows={data} cols={cols} loading={loading} empty={t('noOrders')} rowKey={(o) => o.id} />;
}

function Bought({ rows }: { rows: Summary['products_bought'] | undefined }) {
  const t = useTranslations('cust');
  const locale = useLocale();
  const cols: Col<Summary['products_bought'][number]>[] = [
    { id: 'p', header: t('product'), main: true, cell: (r) => <Link href={`/products/${r.product_id}`}><span className="code text-accent">#{r.code}</span> <span className="font-semibold">{r.name}</span></Link>, sort: (r) => r.code },
    { id: 'q', header: t('totalQty'), className: 'text-right', cell: (r) => <span className="num font-semibold">{num(r.qty)}</span>, sort: (r) => Number(r.qty) },
    { id: 'lp', header: t('lastPrice'), className: 'text-right', cell: (r) => <span className="num">{inr(r.last_price)}</span> },
    { id: 'ld', header: t('lastDate'), cell: (r) => date(r.last_date, locale), sort: (r) => r.last_date },
  ];
  return <DataTable rows={rows} cols={cols} loading={!rows} empty={t('noPurchases')} rowKey={(r) => r.product_id} />;
}

function Pending({ id }: { id: string }) {
  const t = useTranslations('cust');
  const locale = useLocale();
  const { data, loading } = useData(() => must<{ id: string; pending_qty: number; created_at: string; products: { id: string; code: string; name_en: string; stock_qty: number }; bookings: { id: string; booking_no: number } | null }[]>(
    sb().from('pending_items').select('id, pending_qty, created_at, products(id, code, name_en, stock_qty), bookings(id, booking_no)').eq('customer_id', id).gt('pending_qty', 0).order('created_at')), [id]);
  return <DataTable rows={data} loading={loading} empty={t('noPending')} rowKey={(r) => r.id} cols={[
    { id: 'p', header: t('product'), main: true, cell: (r) => <Link href={`/products/${r.products.id}`}><span className="code text-accent">#{r.products.code}</span> <span className="font-semibold">{r.products.name_en}</span></Link> },
    { id: 'q', header: t('pendingQty'), className: 'text-right', cell: (r) => <span className="num font-bold text-warning">{r.pending_qty}</span> },
    { id: 's', header: t('inStock'), className: 'text-right', cell: (r) => <span className={cx('num', r.products.stock_qty === 0 && 'text-danger')}>{r.products.stock_qty}</span> },
    { id: 'b', header: t('fromBooking'), cell: (r) => r.bookings ? <Link href={`/orders/${r.bookings.id}`} className="text-info underline">#{r.bookings.booking_no}</Link> : '—' },
    { id: 'd', header: t('date'), cell: (r) => date(r.created_at, locale) },
  ]} />;
}

function Challans({ id }: { id: string }) {
  const t = useTranslations('cust');
  const locale = useLocale();
  const toast = useToast();
  const { data, loading } = useData(() => must<{ id: string; challan_no: string; date: string; net_amount: number; total_qty: number; is_cancelled: boolean; visible_to_customer: boolean }[]>(
    sb().from('challans').select('id, challan_no, date, net_amount, total_qty, is_cancelled, visible_to_customer').eq('customer_id', id).order('created_at', { ascending: false })), [id]);
  return <DataTable rows={data} loading={loading} empty={t('noChallans')} rowKey={(r) => r.id} cols={[
    { id: 'n', header: t('challanNo'), main: true, cell: (r) => <Link href={`/challans/${r.id}`} className="font-bold text-accent">{r.challan_no}</Link> },
    { id: 'd', header: t('date'), cell: (r) => date(r.date, locale) },
    { id: 'q', header: t('qty'), className: 'text-right', cell: (r) => num(r.total_qty) },
    { id: 'a', header: t('amount'), className: 'text-right', cell: (r) => <span className="num font-semibold">{inr(r.net_amount)}</span> },
    { id: 's', header: t('status'), cell: (r) => r.is_cancelled ? <Status s="cancelled" /> : r.visible_to_customer ? t('visible') : t('notVisible') },
    { id: 'dl', header: '', label: '', cell: (r) => <Button size="sm" variant="outline" className="h-11" icon={<Download size={16} />} onClick={() => openChallanPdf(r.id).catch(toast.error)}>{t('download')}</Button> },
  ]} />;
}

function Users({ id }: { id: string }) {
  const t = useTranslations('cust');
  const toast = useToast();
  const { data, loading, reload } = useData(() => must<{ id: string; name: string; email: string | null; phone: string | null; role: string; is_active: boolean }[]>(
    sb().from('customer_users').select('id, name, email, phone, role, is_active').eq('customer_id', id).order('created_at')), [id]);
  const toggle = async (u: { id: string; is_active: boolean }) => {
    const { error } = await sb().from('customer_users').update({ is_active: !u.is_active }).eq('id', u.id);
    if (error) return toast.error(error);
    toast.saved(); reload();
  };
  return <DataTable rows={data} loading={loading} empty={t('noUsers')} rowKey={(r) => r.id} cols={[
    { id: 'n', header: t('name'), main: true, cell: (u) => <span className="font-semibold">{u.name}</span> },
    { id: 'r', header: t('role'), cell: (u) => t(`userRole.${u.role}`) },
    { id: 'e', header: t('email'), cell: (u) => u.email ?? '—' },
    { id: 'p', header: t('phone'), cell: (u) => u.phone ?? '—' },
    { id: 'a', header: t('active'), cell: (u) => <Switch checked={u.is_active} onChange={() => toggle(u)} disabled={u.role === 'owner'} /> },
  ]} />;
}

function Notes({ id }: { id: string }) {
  const t = useTranslations('cust');
  const locale = useLocale();
  const toast = useToast();
  const [text, setText] = useState(''); const [busy, setBusy] = useState(false);
  const { data, reload } = useData(() => must<{ id: string; note: string; created_at: string; admins: { name: string } | null }[]>(
    sb().from('customer_notes').select('id, note, created_at, admins(name)').eq('customer_id', id).order('created_at', { ascending: false })), [id]);
  const add = async () => {
    setBusy(true);
    const { error } = await sb().from('customer_notes').insert({ customer_id: id, note: text.trim() });
    setBusy(false);
    if (error) return toast.error(error);
    setText(''); toast.saved(); reload();
  };
  return (
    <div className="grid gap-3 max-w-3xl">
      <p className="text-sm text-muted">{t('notesPrivate')}</p>
      <div className="flex gap-2 items-start">
        <Textarea value={text} onChange={(e) => setText(e.target.value)} placeholder={t('addNote')} rows={2} />
        <Button busy={busy} disabled={!text.trim()} onClick={add}>{t('add')}</Button>
      </div>
      {!data ? <Loading /> : data.length === 0 ? <Empty text={t('noNotes')} /> : data.map((n) => (
        <div key={n.id} className="bg-surface border border-line rounded-card p-3">
          <div className="text-[13px] text-muted">{dateTime(n.created_at, locale)} · {n.admins?.name ?? '—'}</div>
          <div className="whitespace-pre-wrap mt-1">{n.note}</div>
        </div>
      ))}
    </div>
  );
}

type Audit = { id: string; action: string; at: string; before: Record<string, unknown> | null; after: Record<string, unknown> | null; admins: { name: string } | null };
const WATCH = ['status', 'type', 'price_category_id', 'special_discount_pct', 'credit_limit', 'reject_reason', 'firm_name', 'owner_name', 'phone', 'gstin', 'address', 'city'];
function Activity({ id }: { id: string }) {
  const t = useTranslations('cust');
  const locale = useLocale();
  const cat = useCatalog();
  const { data } = useData(() => must<Audit[]>(sb().from('audit_log').select('id, action, at, before, after, admins(name)').eq('row_id', id).order('at', { ascending: false }).limit(200)), [id]);
  const pcName = (v: unknown) => cat.data?.pcs.find((p) => p.id === v)?.name ?? (v ? '?' : '—');
  const show = (k: string, v: unknown) => (k === 'price_category_id' ? pcName(v) : v == null || v === '' ? '—' : String(v));
  if (!data) return <Loading />;
  const rows = data.map((a) => {
    const changes = a.before && a.after ? WATCH.filter((k) => JSON.stringify(a.before![k]) !== JSON.stringify(a.after![k])) : [];
    return { ...a, changes };
  }).filter((a) => a.changes.length || !['update', 'UPDATE'].includes(a.action));
  if (!rows.length) return <Empty text={t('noActivity')} />;
  return (
    <ol className="grid gap-2 max-w-3xl">
      {rows.map((a) => (
        <li key={a.id} className="bg-surface border border-line rounded-card p-3">
          <div className="text-[13px] text-muted">{dateTime(a.at, locale)} · {a.admins?.name ?? t('system')}</div>
          <div className="font-semibold">{t.has(`action.${a.action.toLowerCase()}`) ? t(`action.${a.action.toLowerCase()}`) : a.action}</div>
          {a.changes.map((k) => (
            <div key={k} className="text-[14px]"><span className="text-muted">{t.has(`field.${k}`) ? t(`field.${k}`) : k}:</span> <span className="line-through text-muted">{show(k, a.before![k])}</span> → <b>{show(k, a.after![k])}</b></div>
          ))}
          {!a.changes.length && a.after && <div className="text-[14px] text-text2">{Object.entries(a.after).filter(([k]) => ['reason', 'type', 'discount', 'amount'].includes(k)).map(([k, v]) => `${k}: ${k === 'price_category_id' ? pcName(v) : v}`).join(' · ')}</div>}
        </li>
      ))}
    </ol>
  );
}

function EditDialog({ c, onClose, onDone }: { c: Cust; onClose: () => void; onDone: () => void }) {
  const t = useTranslations('cust');
  const toast = useToast();
  const [f, setF] = useState({ firm_name: c.firm_name ?? '', owner_name: c.owner_name, phone: c.phone ?? '', alt_phone: c.alt_phone ?? '', gstin: c.gstin ?? '',
    address: c.address ?? '', city: c.city ?? '', state: c.state ?? '', pincode: c.pincode ?? '', credit_limit: String(c.credit_limit ?? 0) });
  const [busy, setBusy] = useState(false);
  const gstOk = !f.gstin || /^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$/.test(f.gstin.toUpperCase());
  const save = async () => {
    setBusy(true);
    const { error } = await sb().from('customers').update({ ...f, firm_name: f.firm_name || null, gstin: f.gstin ? f.gstin.toUpperCase() : null, credit_limit: Number(f.credit_limit || 0) }).eq('id', c.id);
    setBusy(false);
    if (error) return toast.error(error);
    toast.saved(); onDone(); onClose();
  };
  const fld = (k: keyof typeof f, label: string, req = false, extra: React.InputHTMLAttributes<HTMLInputElement> = {}) => (
    <Field label={label} required={req}><Input value={f[k]} onChange={(e) => setF({ ...f, [k]: e.target.value })} {...extra} /></Field>
  );
  return (
    <Dialog open onClose={onClose} title={t('edit')} wide footer={<><Button variant="outline" onClick={onClose}>{t('cancel')}</Button><Button busy={busy} disabled={!f.owner_name.trim() || !gstOk} onClick={save}>{t('save')}</Button></>}>
      <div className="grid sm:grid-cols-2 gap-3">
        {fld('firm_name', t('field.firm_name'))}{fld('owner_name', t('field.owner_name'), true)}
        {fld('phone', t('field.phone'), false, { inputMode: 'tel' })}{fld('alt_phone', t('altPhone'), false, { inputMode: 'tel' })}
        <Field label="GSTIN" error={gstOk ? null : t('badGstin')}><Input value={f.gstin} onChange={(e) => setF({ ...f, gstin: e.target.value.toUpperCase() })} maxLength={15} /></Field>
        {fld('credit_limit', t('creditLimit'), false, { type: 'number', min: 0 })}
        <Field label={t('field.address')} className="sm:col-span-2"><Textarea value={f.address} onChange={(e) => setF({ ...f, address: e.target.value })} rows={2} /></Field>
        {fld('city', t('field.city'))}{fld('state', t('field.state'))}{fld('pincode', t('field.pincode'), false, { inputMode: 'numeric', maxLength: 6 })}
      </div>
      <p className="text-sm text-muted mt-3">{t('emailNote')}</p>
    </Dialog>
  );
}
