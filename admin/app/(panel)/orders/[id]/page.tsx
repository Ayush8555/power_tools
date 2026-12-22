'use client';
import { use, useEffect, useState } from 'react';
import Link from 'next/link';
import { useLocale, useTranslations } from 'next-intl';
import { Check, FileText, Printer, Truck, PackageCheck, CircleCheckBig, X, Percent, Paperclip, Pencil } from 'lucide-react';
import { sb } from '@/lib/supabase/client';
import { must, useData } from '@/lib/use-data';
import { dateTime, inr, num } from '@/lib/format';
import { useMe, can } from '@/components/admin-context';
import { useToast } from '@/components/toast';
import { useConfirm } from '@/components/confirm';
import { Button, CallButtons, Card, Dialog, ErrorBox, Field, Input, Loading, Status, Textarea, Thumb, cx } from '@/components/ui';

type Item = { id: string; product_id: string; code: string; name: string; unit_price: number; base_price: number; qty_ordered: number; qty_dispatched: number; item_note: string | null; line_total: number;
  products: { stock_qty: number; product_images: { thumb_url: string | null; sort: number }[] } };
type Booking = { id: string; booking_no: number; status: string; cart_note: string | null; subtotal: number; special_discount_pct: number; special_discount_amt: number; extra_discount_amt: number;
  extra_discount_note: string | null; coupon_code: string | null; coupon_discount_amt: number; total_amount: number; price_basis: string | null; cancel_reason: string | null; cancelled_by: string | null; placed_at: string;
  customers: { id: string; customer_code: number; firm_name: string | null; owner_name: string; phone: string | null; city: string | null; address: string | null; type: string; price_categories: { name: string } | null };
  customer_users: { name: string } | null;
  booking_items: Item[]; booking_status_log: { id: string; status: string; at: string; remark: string | null; admins: { name: string } | null }[];
  dispatch_details: { transport: string | null; vehicle_no: string | null; lr_no: string | null; sales_person: string | null; remarks: string | null; document_url: string | null; dispatched_at: string } | null };

type Challan = { id: string; challan_no: string; is_cancelled: boolean; booking_ids: string[]; items: { code: string; qty: number }[] | null;
  transport: string | null; vehicle_no: string | null; lr_no: string | null };

export default function OrderPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = use(params);
  const t = useTranslations('orders');
  const locale = useLocale();
  const me = useMe();
  const toast = useToast();
  const confirm = useConfirm();
  const isMgr = can(me.role, 'manager');
  const { data: b, error, reload } = useData(() => must<Booking>(sb().from('bookings').select(`*, customers(id, customer_code, firm_name, owner_name, phone, city, address, type, price_categories(name)),
    customer_users(name), booking_items(*, products(stock_qty, product_images(thumb_url, sort))), booking_status_log(id, status, at, remark, admins(name)), dispatch_details(*)`).eq('id', id).single()), [id]);
  const challans = useData(() => must<Challan[]>(sb().from('challans').select('id, challan_no, is_cancelled, booking_ids, items, transport, vehicle_no, lr_no')
    .contains('booking_ids', [id]).order('created_at')), [id]);
  const [qty, setQty] = useState<Record<string, string>>({});
  const [dlg, setDlg] = useState<'dispatch' | 'discount' | 'item' | null>(null);
  const [editItem, setEditItem] = useState<Item | null>(null);
  const [busy, setBusy] = useState(false);
  // challans already made for this booking alone say what is going: dispatch those quantities (summed by product code)
  const made = (challans.data ?? []).filter((ch) => !ch.is_cancelled);
  const ownChallans = made.filter((ch) => ch.booking_ids.length === 1);
  const fromChallan = new Map<string, number>();
  for (const ch of ownChallans) for (const l of ch.items ?? []) fromChallan.set(l.code, (fromChallan.get(l.code) ?? 0) + Number(l.qty || 0));
  useEffect(() => {
    if (!b) return;
    setQty(Object.fromEntries(b.booking_items.map((i) => {
      const max = Math.min(i.qty_ordered, i.products.stock_qty);
      const q = i.qty_dispatched || (ownChallans.length ? Math.min(fromChallan.get(i.code) ?? 0, max) : max);
      return [i.id, String(q)];
    })));
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [b, challans.data]);
  if (error) return <ErrorBox error={error} retry={reload} />;
  if (!b) return <Loading />;
  const c = b.customers;
  const items = [...b.booking_items].sort((x, y) => x.code.localeCompare(y.code));
  const log = [...b.booking_status_log].sort((x, y) => x.at.localeCompare(y.at));
  const editable = ['pending', 'confirmed'].includes(b.status) && isMgr;
  const canDispatchQty = ['confirmed', 'packed'].includes(b.status);
  const canDiscount = ['pending', 'confirmed', 'packed'].includes(b.status) && isMgr;

  const step = async (to: string) => {
    setBusy(true);
    const { error } = await sb().rpc('admin_set_booking_status', { p_id: id, p_status: to, p_remark: null });
    setBusy(false);
    if (error) return toast.error(error);
    (to === 'confirmed' || to === 'completed' || to === 'dispatched' ? toast.party : toast.saved)(t('movedTo', { s: t(`tabs.${to}`) })); reload();
  };
  const cancel = async () => {
    const r = await confirm({ title: t('cancelTitle', { no: b.booking_no }), text: t('cancelText'), reason: t('cancelReason'), reasonRequired: true, danger: true, yes: t('cancelOrder') });
    if (!r) return;
    const { error } = await sb().rpc('admin_set_booking_status', { p_id: id, p_status: 'cancelled', p_remark: r.reason });
    if (error) return toast.error(error);
    toast.saved(); reload();
  };
  const next = { pending: { to: 'confirmed', icon: <Check size={20} /> }, confirmed: { to: 'packed', icon: <PackageCheck size={20} /> },
    packed: { to: 'dispatch', icon: <Truck size={20} /> }, dispatched: { to: 'completed', icon: <CircleCheckBig size={20} /> } }[b.status as 'pending'];
  const totalDispatch = items.reduce((s, i) => s + Number(qty[i.id] || 0), 0);
  const docUrl = async (path: string) => {
    const { data, error } = await sb().storage.from('documents').createSignedUrl(path, 600);
    if (error) return toast.error(error);
    window.open(data.signedUrl, '_blank');
  };

  return (
    <div className="print:text-[12px]">
      <Link href="/orders" className="text-accent font-semibold text-sm no-print">← {t('title')}</Link>
      <div className="flex flex-wrap items-center justify-between gap-3 mt-2 mb-5">
        <div>
          <div className="flex items-center gap-3"><h1 className="h-display text-[30px]">{t('bookingNo', { no: b.booking_no })}</h1><Status s={b.status} /></div>
          <p className="text-text2">{dateTime(b.placed_at, locale)}{b.customer_users && ` · ${t('placedBy', { name: b.customer_users.name })}`}</p>
        </div>
        <div className="flex flex-wrap gap-2 no-print">
          <Button variant="outline" icon={<Printer size={18} />} onClick={() => window.print()}>{t('printOrder')}</Button>
          {b.status !== 'cancelled' && <Link href={`/challans/new?booking=${id}`}><Button variant="outline" icon={<FileText size={18} />}>{t('generateChallan')}</Button></Link>}
          {['pending', 'confirmed', 'packed'].includes(b.status) && isMgr && <Button variant="ghost" className="text-danger" icon={<X size={18} />} onClick={cancel}>{t('cancelOrder')}</Button>}
          {next && (
            <Button size="md" className="h-12 px-6 text-[16px]" busy={busy} icon={next.icon}
              onClick={() => (next.to === 'dispatch' ? setDlg('dispatch') : step(next.to))}>{t(`next.${b.status}`)}</Button>
          )}
          {b.status === 'confirmed' && <Button variant="outline" icon={<Truck size={18} />} onClick={() => setDlg('dispatch')}>{t('next.packed')}</Button>}
        </div>
      </div>
      {b.status === 'cancelled' && <div className="rounded-card border border-danger bg-surface p-3 mb-4 text-danger font-medium">{t('cancelledBy', { who: t(`by.${b.cancelled_by ?? 'admin'}`) })}: {b.cancel_reason}</div>}

      <div className="grid xl:grid-cols-[1fr_340px] gap-4">
        <div className="grid gap-4 content-start">
          <Card title={t('items', { n: items.length })}>
            <div className="overflow-x-auto -mx-4">
              <table className="w-full text-[15px] min-w-[640px]">
                <thead><tr className="text-[13px] text-muted text-left border-b border-line">
                  <th className="px-4 py-2" colSpan={2}>{t('product')}</th><th className="px-2 py-2 text-right">{t('rate')}</th><th className="px-2 py-2 text-right">{t('ordered')}</th>
                  <th className="px-2 py-2 text-right">{t('inStock')}</th>
                  {(canDispatchQty || ['dispatched', 'completed'].includes(b.status)) && <th className="px-2 py-2 text-right">{t('dispatchQty')}</th>}
                  <th className="px-4 py-2 text-right">{t('amount')}</th>
                </tr></thead>
                <tbody>{items.map((i) => {
                  const q = Number(qty[i.id] || 0); const max = Math.min(i.qty_ordered, i.products.stock_qty);
                  return (
                    <tr key={i.id} className="border-b border-line last:border-0 align-middle">
                      <td className="pl-4 py-2 w-[52px]"><Thumb path={[...i.products.product_images].sort((a, b) => a.sort - b.sort)[0]?.thumb_url} size={40} /></td>
                      <td className="px-2 py-2"><Link href={`/products/${i.product_id}`} className="code text-accent">#{i.code}</Link><div className="font-semibold uppercase text-[13px]">{i.name}</div>
                        {i.item_note && <div className="text-[13px] text-warning">{t('itemNote')}: {i.item_note}</div>}</td>
                      <td className="px-2 py-2 text-right num">{inr(i.unit_price)}{Number(i.base_price) !== Number(i.unit_price) && <div className="text-[12px] text-muted line-through">{inr(i.base_price)}</div>}</td>
                      <td className="px-2 py-2 text-right num font-semibold">
                        {i.qty_ordered}
                        {editable && <button className="ml-1 text-muted hover:text-text align-middle no-print" aria-label={t('editQty')} onClick={() => { setEditItem(i); setDlg('item'); }}><Pencil size={14} /></button>}
                      </td>
                      <td className={cx('px-2 py-2 text-right num', i.products.stock_qty < i.qty_ordered && 'text-danger font-semibold')}>{i.products.stock_qty}</td>
                      {canDispatchQty && <td className="px-2 py-2 text-right">
                        <Input type="number" min={0} max={max} value={qty[i.id] ?? ''} onChange={(e) => setQty({ ...qty, [i.id]: e.target.value })}
                          className={cx('w-20 text-right num ml-auto', (q > max || q < 0) && 'border-danger', q < i.qty_ordered && 'bg-edited')} aria-label={t('dispatchQty')} />
                        {q < i.qty_ordered && q <= max && <div className="text-[12px] text-warning mt-0.5">{t('willBePending', { n: i.qty_ordered - q })}</div>}
                      </td>}
                      {['dispatched', 'completed'].includes(b.status) && <td className={cx('px-2 py-2 text-right num font-semibold', i.qty_dispatched < i.qty_ordered && 'text-warning')}>{i.qty_dispatched}</td>}
                      <td className="px-4 py-2 text-right num font-semibold">{inr(i.line_total)}</td>
                    </tr>);
                })}</tbody>
              </table>
            </div>
          </Card>
          {b.cart_note && <Card title={t('notes')}><p className="whitespace-pre-wrap">{b.cart_note}</p></Card>}
          {b.dispatch_details && (
            <Card title={t('dispatchDetails')}>
              <dl className="grid sm:grid-cols-2 gap-x-6 gap-y-1">
                {(['transport', 'vehicle_no', 'lr_no', 'sales_person', 'remarks'] as const).map((k) => b.dispatch_details![k] ? <div key={k} className="flex gap-2"><dt className="text-muted">{t(`d.${k}`)}:</dt><dd>{b.dispatch_details![k]}</dd></div> : null)}
                <div className="flex gap-2"><dt className="text-muted">{t('d.at')}:</dt><dd>{dateTime(b.dispatch_details.dispatched_at, locale)}</dd></div>
              </dl>
              {b.dispatch_details.document_url && <Button variant="outline" size="sm" className="mt-3" icon={<Paperclip size={16} />} onClick={() => docUrl(b.dispatch_details!.document_url!)}>{t('document')}</Button>}
            </Card>
          )}
        </div>

        <div className="grid gap-4 content-start">
          <Card title={t('customer')}>
            <Link href={`/customers/${c.id}`} className="font-bold text-[17px] hover:underline">{c.firm_name ?? c.owner_name}</Link>
            <div className="text-text2">{c.firm_name && c.owner_name} <span className="code">#{c.customer_code}</span></div>
            <div className="text-[14px] text-text2 mt-1">{c.phone}{c.city && ` · ${c.city}`}</div>
            {c.address && <div className="text-[14px] text-text2">{c.address}</div>}
            <div className="text-[13px] mt-1 font-semibold text-accent">{t(`ctype.${c.type}`)}{c.price_categories && ` · ${c.price_categories.name}`}</div>
            <div className="mt-3 no-print"><CallButtons phone={c.phone} text={t('waText', { no: b.booking_no })} /></div>
          </Card>
          <Card title={t('totals')}>
            <dl className="grid gap-1.5 num">
              <Row k={t('subtotal')} v={inr(b.subtotal)} />
              {Number(b.special_discount_amt) > 0 && <Row k={t('specialSaved', { pct: Number(b.special_discount_pct) })} v={inr(b.special_discount_amt)} muted />}
              {Number(b.coupon_discount_amt) > 0 && <Row k={t('coupon', { code: b.coupon_code ?? '' })} v={'−' + inr(b.coupon_discount_amt)} green />}
              {Number(b.extra_discount_amt) > 0 && <Row k={`${t('oneTime')}${b.extra_discount_note ? ` (${b.extra_discount_note})` : ''}`} v={'−' + inr(b.extra_discount_amt)} green />}
              <div className="flex justify-between border-t border-line pt-2 mt-1 text-[18px] font-bold"><dt>{t('total')}</dt><dd className="text-accent">{inr(b.total_amount)}</dd></div>
              {canDispatchQty && <div className="text-[13px] text-text2">{t('dispatchingQty', { n: totalDispatch })}</div>}
            </dl>
            {canDiscount && <Button variant="outline" size="sm" className="mt-3 no-print" icon={<Percent size={16} />} onClick={() => setDlg('discount')}>{t('addDiscount')}</Button>}
          </Card>
          <Card title={t('timeline')}>
            <ol className="relative border-l-2 border-line ml-2 grid gap-3">
              <li className="pl-4 relative"><span className="absolute -left-[7px] top-1.5 w-3 h-3 rounded-full bg-primary2" />
                <div className="font-semibold">{t('placed')}</div><div className="text-[13px] text-muted">{dateTime(b.placed_at, locale)}</div></li>
              {log.map((l) => (
                <li key={l.id} className="pl-4 relative">
                  <span className={cx('absolute -left-[7px] top-1.5 w-3 h-3 rounded-full', l.status === 'cancelled' ? 'bg-danger' : l.status === 'completed' ? 'bg-success' : 'bg-info')} />
                  <div className="font-semibold">{t(`tabs.${l.status}`)}</div>
                  <div className="text-[13px] text-muted">{dateTime(l.at, locale)}{l.admins && ` · ${l.admins.name}`}</div>
                  {l.remark && <div className="text-[14px] text-text2">{l.remark}</div>}
                </li>
              ))}
            </ol>
          </Card>
          {challans.data && challans.data.length > 0 && (
            <Card title={t('challans')}>
              {challans.data.map((ch) => <Link key={ch.id} href={`/challans/${ch.id}`} className={cx('block py-1 font-semibold text-info underline', ch.is_cancelled && 'line-through text-muted')}>{ch.challan_no}</Link>)}
            </Card>
          )}
        </div>
      </div>

      {dlg === 'dispatch' && <DispatchDialog b={b} qty={qty} challan={made[made.length - 1] ?? null} qtyFromChallan={ownChallans.length > 0} challanQty={ownChallans.length ? fromChallan : null} onClose={() => setDlg(null)} onDone={reload} />}
      {dlg === 'discount' && <OneTimeDiscount b={b} onClose={() => setDlg(null)} onDone={reload} />}
      {dlg === 'item' && editItem && <ItemQty item={editItem} onClose={() => { setDlg(null); setEditItem(null); }} onDone={reload} />}
    </div>
  );
}

function Row({ k, v, muted, green }: { k: string; v: string; muted?: boolean; green?: boolean }) {
  return <div className={cx('flex justify-between gap-3', muted && 'text-muted text-[14px]', green && 'text-success')}><dt>{k}</dt><dd>{v}</dd></div>;
}

function DispatchDialog({ b, qty, challan, qtyFromChallan, challanQty, onClose, onDone }: { b: Booking; qty: Record<string, string>; challan: Challan | null; qtyFromChallan: boolean;
  challanQty: Map<string, number> | null; onClose: () => void; onDone: () => void }) {
  const t = useTranslations('orders');
  const toast = useToast();
  // the latest challan for this booking already has the transport details: start from them
  const [f, setF] = useState({ transport: challan?.transport ?? '', vehicle: challan?.vehicle_no ?? '', lr: challan?.lr_no ?? '', sales: '', remarks: '' });
  const [file, setFile] = useState<File | null>(null);
  const [busy, setBusy] = useState(false);
  const bad = b.booking_items.find((i) => { const q = Number(qty[i.id] || 0); return q < 0 || q > Math.min(i.qty_ordered, i.products.stock_qty); });
  const short = b.booking_items.filter((i) => Number(qty[i.id] || 0) < i.qty_ordered);
  // the challan says more than is going (not enough stock, or edited): the challan should be corrected
  const differs = challanQty ? b.booking_items.filter((i) => (challanQty.get(i.code) ?? 0) !== Number(qty[i.id] || 0)) : [];
  const go = async () => {
    setBusy(true);
    let doc: string | null = null;
    if (file) {
      const path = `dispatch/${b.id}/${Date.now()}-${file.name.replace(/[^\w.-]+/g, '_')}`;
      const { error } = await sb().storage.from('documents').upload(path, file, { contentType: file.type });
      if (error) { setBusy(false); return toast.error(error); }
      doc = path;
    }
    const { error } = await sb().rpc('admin_dispatch_booking', { p_id: b.id, p_items: b.booking_items.map((i) => ({ id: i.id, qty: Number(qty[i.id] || 0) })),
      p_transport: f.transport, p_vehicle: f.vehicle, p_lr: f.lr, p_sales_person: f.sales || null, p_remarks: f.remarks || null, p_document_url: doc });
    setBusy(false);
    if (error) return toast.error(error);
    toast.party(t('dispatched')); onDone(); onClose();
  };
  return (
    <Dialog open onClose={onClose} title={t('dispatchTitle', { no: b.booking_no })} wide
      footer={<><Button variant="outline" onClick={onClose}>{t('cancel')}</Button><Button busy={busy} disabled={!!bad || !f.transport.trim()} icon={<Truck size={18} />} onClick={go}>{t('next.packed')}</Button></>}>
      {bad && <p className="text-danger font-medium mb-3">{t('qtyTooHigh', { code: bad.code })}</p>}
      {challan && <p className="rounded-card border border-info bg-surface p-3 mb-3">{t(qtyFromChallan ? 'fromChallan' : 'fromChallanDetails', { no: challan.challan_no })}</p>}
      {differs.length > 0 && (
        <p className="rounded-card border border-warning bg-surface p-3 mb-3 text-warning font-medium">
          {t('challanDiffers', { list: differs.map((i) => `#${i.code}: ${challanQty!.get(i.code) ?? 0} → ${Number(qty[i.id] || 0)}`).join(', ') })}
        </p>
      )}
      {short.length > 0 && !bad && <p className="rounded-card bg-surface2 p-3 mb-3">{t('pendingWarn', { n: short.length })}</p>}
      <div className="grid sm:grid-cols-2 gap-3">
        <Field label={t('d.transport')} required><Input autoFocus value={f.transport} onChange={(e) => setF({ ...f, transport: e.target.value })} /></Field>
        <Field label={t('d.vehicle_no')}><Input value={f.vehicle} onChange={(e) => setF({ ...f, vehicle: e.target.value.toUpperCase() })} /></Field>
        <Field label={t('d.lr_no')}><Input value={f.lr} onChange={(e) => setF({ ...f, lr: e.target.value })} /></Field>
        <Field label={t('d.sales_person')}><Input value={f.sales} onChange={(e) => setF({ ...f, sales: e.target.value })} /></Field>
        <Field label={t('d.remarks')} className="sm:col-span-2"><Textarea value={f.remarks} onChange={(e) => setF({ ...f, remarks: e.target.value })} rows={2} /></Field>
        <Field label={t('document')} hint={t('documentHint')} className="sm:col-span-2">
          <input type="file" accept="application/pdf,image/*" onChange={(e) => setFile(e.target.files?.[0] ?? null)} className="text-[15px]" />
        </Field>
      </div>
    </Dialog>
  );
}

function OneTimeDiscount({ b, onClose, onDone }: { b: Booking; onClose: () => void; onDone: () => void }) {
  const t = useTranslations('orders');
  const toast = useToast();
  const [kind, setKind] = useState<'amt' | 'pct'>('amt'); const [v, setV] = useState(''); const [reason, setReason] = useState(''); const [busy, setBusy] = useState(false);
  const amt = kind === 'amt' ? Number(v || 0) : Math.round((Number(b.subtotal) - Number(b.coupon_discount_amt)) * Number(v || 0)) / 100;
  const go = async () => {
    setBusy(true);
    const { error } = await sb().rpc('admin_booking_discount', { p_id: b.id, p_amount: kind === 'amt' ? Number(v) : null, p_pct: kind === 'pct' ? Number(v) : null, p_reason: reason });
    setBusy(false);
    if (error) return toast.error(error);
    toast.saved(); onDone(); onClose();
  };
  return (
    <Dialog open onClose={onClose} title={t('addDiscount')}
      footer={<><Button variant="outline" onClick={onClose}>{t('cancel')}</Button><Button busy={busy} disabled={!(amt > 0) || !reason.trim() || amt > Number(b.total_amount)} onClick={go}>{t('save')}</Button></>}>
      <div className="grid gap-3">
        <div className="grid grid-cols-[1fr_auto] gap-2 items-end">
          <Field label={kind === 'amt' ? t('discAmount') : t('discPct')} required><Input type="number" min={0} autoFocus value={v} onChange={(e) => setV(e.target.value)} /></Field>
          <div className="flex rounded-input border border-line overflow-hidden h-11">
            {(['amt', 'pct'] as const).map((k) => <button key={k} onClick={() => setKind(k)} className={cx('px-4 font-semibold', kind === k ? 'bg-primary text-on-primary' : 'bg-surface')}>{k === 'amt' ? '₹' : '%'}</button>)}
          </div>
        </div>
        <Field label={t('reason')} required><Input value={reason} onChange={(e) => setReason(e.target.value)} /></Field>
        <p className="rounded-card bg-surface2 p-3 num">{t('newTotal', { from: inr(b.total_amount), to: inr(Math.max(Number(b.total_amount) - amt, 0)) })}</p>
      </div>
    </Dialog>
  );
}

function ItemQty({ item, onClose, onDone }: { item: Item; onClose: () => void; onDone: () => void }) {
  const t = useTranslations('orders');
  const toast = useToast();
  const [q, setQ] = useState(String(item.qty_ordered)); const [busy, setBusy] = useState(false);
  const go = async () => {
    setBusy(true);
    const { error } = await sb().rpc('admin_update_booking_item', { p_item: item.id, p_qty: Number(q) });
    setBusy(false);
    if (error) return toast.error(error);
    toast.saved(); onDone(); onClose();
  };
  return (
    <Dialog open onClose={onClose} title={t('editQty')} footer={<><Button variant="outline" onClick={onClose}>{t('cancel')}</Button><Button busy={busy} disabled={!(Number(q) > 0)} onClick={go}>{t('save')}</Button></>}>
      <p className="mb-3"><span className="code">#{item.code}</span> · <b>{item.name}</b></p>
      <Field label={t('ordered')} required hint={t('rateStays', { rate: inr(item.unit_price) })}><Input type="number" min={1} autoFocus value={q} onChange={(e) => setQ(e.target.value)} /></Field>
      <p className="mt-2 num">{t('amount')}: <b>{inr(Number(q || 0) * Number(item.unit_price))}</b> · {t('inStock')}: {num(item.products.stock_qty)}</p>
    </Dialog>
  );
}
