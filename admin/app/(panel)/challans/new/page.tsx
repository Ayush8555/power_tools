'use client';
import { Suspense, useEffect, useState } from 'react';
import { useRouter, useSearchParams } from 'next/navigation';
import { useLocale, useTranslations } from 'next-intl';
import { Trash2 } from 'lucide-react';
import { sb } from '@/lib/supabase/client';
import { must } from '@/lib/use-data';
import { dateTime, inr, isoDay, num } from '@/lib/format';
import { storeChallanPdf } from '@/lib/challan-lazy';
import { useToast } from '@/components/toast';
import { Button, Card, Field, Input, Loading, PageHeader, Switch, Textarea, cx } from '@/components/ui';
import { CustomerPicker, ProductPicker, type PickedCustomer } from '@/components/pickers';
import { useMe } from '@/components/admin-context';

type Line = { key: string; code: string; name: string; qty: number; rate: number; product_id?: string };
type Bk = { id: string; booking_no: number; status: string; placed_at: string; total_amount: number;
  booking_items: { id: string; product_id: string; code: string; name: string; unit_price: number; qty_ordered: number; qty_dispatched: number }[] };

export default function Page() { return <Suspense fallback={<Loading />}><NewChallan /></Suspense>; }

function NewChallan() {
  const t = useTranslations('challan');
  const locale = useLocale();
  const router = useRouter();
  const sp = useSearchParams();
  const toast = useToast();
  // Dispatch sends what was booked at the booked rates (the database checks it too); managers may add lines and change rates.
  const staffOnly = useMe().role === 'dispatch';
  const [cust, setCust] = useState<PickedCustomer | null>(null);
  const [bookings, setBookings] = useState<Bk[]>([]);
  const [prior, setPrior] = useState<{ booking_ids: string[]; items: { code: string; rate: number; qty: number }[] }[]>([]);
  const [chosen, setChosen] = useState<string[]>([]);
  const [lines, setLines] = useState<Line[]>([]);
  const [edited, setEdited] = useState(false);
  const [f, setF] = useState({ date: isoDay(), transport: '', vehicle: '', lr: '', notes: '' });
  const [visible, setVisible] = useState(true);
  const [busy, setBusy] = useState(false);

  const custCols = 'id, customer_code, firm_name, owner_name, phone, city, type, price_category_id, special_discount_pct';
  useEffect(() => {
    const bid = sp.get('booking'); const cid = sp.get('customer');
    (async () => {
      if (bid) {
        const b = await must<{ customer_id: string }>(sb().from('bookings').select('customer_id').eq('id', bid).single());
        setCust(await must<PickedCustomer>(sb().from('admin_customers').select(custCols).eq('id', b.customer_id).single()));
        setChosen([bid]);
      } else if (cid) {
        setCust(await must<PickedCustomer>(sb().from('admin_customers').select(custCols).eq('id', cid).single()));
      }
    })().catch(toast.error);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);
  useEffect(() => {
    if (!cust) { setBookings([]); return; }
    sb().from('bookings').select('id, booking_no, status, placed_at, total_amount, booking_items(id, product_id, code, name, unit_price, qty_ordered, qty_dispatched)')
      // completed and cancelled bookings get no new challan (the database refuses them too)
      .eq('customer_id', cust.id).in('status', ['confirmed', 'packed', 'dispatched']).order('placed_at', { ascending: false }).limit(30)
      .then(({ data }) => setBookings((data as Bk[]) ?? []));
    sb().from('challans').select('booking_ids, items').eq('customer_id', cust.id).eq('is_cancelled', false).order('created_at', { ascending: false }).limit(200)
      .then(({ data }) => setPrior((data as { booking_ids: string[]; items: { code: string; rate: number; qty: number }[] }[]) ?? []));
  }, [cust]);
  // items pre-filled from the chosen bookings (dispatched qty once dispatched), less what earlier challans already sent
  useEffect(() => {
    const used = new Map<string, number>();
    for (const c of prior) {
      if (!c.booking_ids?.some((b) => chosen.includes(b))) continue;
      // counted per code, whatever rate it went at: the database does the same (a re-rated line still sent those units)
      for (const i of c.items ?? []) used.set(i.code, (used.get(i.code) ?? 0) + Number(i.qty));
    }
    // like the database, what was already sent comes off the highest booked rate of a code first
    const booked = bookings.filter((b) => chosen.includes(b.id)).flatMap((b) => b.booking_items.map((i) => ({ i, b })));
    const order = [...booked].sort((x, y) => Number(y.i.unit_price) - Number(x.i.unit_price));
    const left = new Map<string, number>();
    for (const { i, b } of order) {
      const full = ['dispatched', 'completed'].includes(b.status) ? i.qty_dispatched : i.qty_ordered;
      const take = Math.min(full, used.get(i.code) ?? 0);
      used.set(i.code, (used.get(i.code) ?? 0) - take);
      left.set(i.id, full - take);
    }
    const fromB: Line[] = booked.map(({ i }) => ({ key: i.id, code: i.code, name: i.name, qty: left.get(i.id) ?? 0, rate: Number(i.unit_price), product_id: i.product_id }))
      .filter((l) => l.qty > 0);
    setLines((cur) => [...fromB, ...cur.filter((l) => l.key.startsWith('m-'))]);
    setEdited(false);
  }, [chosen, bookings, prior]);

  const addManual = async (p: { id: string; code: string; name_en: string; retail_price: number }) => {
    if (!cust) return;
    let base = Number(p.retail_price);
    if (cust.type === 'wholesale' && cust.price_category_id) {
      const { data } = await sb().from('product_prices').select('price').eq('product_id', p.id).eq('price_category_id', cust.price_category_id).maybeSingle();
      if (data) base = Number(data.price);
    }
    const rate = Math.round(base * (1 - Number(cust.special_discount_pct || 0) / 100) * 100) / 100;
    setLines((l) => [...l, { key: `m-${p.id}-${Date.now()}`, code: p.code, name: p.name_en, qty: 1, rate, product_id: p.id }]);
    setEdited(true);
  };
  const setLine = (key: string, patch: Partial<Line>) => { setLines((l) => l.map((x) => (x.key === key ? { ...x, ...patch } : x))); setEdited(true); };
  const total = lines.reduce((s, l) => s + l.qty * l.rate, 0);
  const totalQty = lines.reduce((s, l) => s + l.qty, 0);

  const submit = async () => {
    if (!cust) return;
    setBusy(true);
    // unchanged booking items: let the server take them and the bookings' discounts; edited: send the lines
    const items = edited || chosen.length === 0 ? lines.filter((l) => l.qty > 0).map((l) => ({ product_id: l.product_id, code: l.code, name: l.name, qty: l.qty, rate: l.rate })) : [];
    const { data, error } = await sb().rpc('generate_challan', { p_customer: cust.id, p_booking_ids: chosen, p_items: items, p_date: f.date,
      p_transport: f.transport || null, p_vehicle: f.vehicle || null, p_lr: f.lr || null, p_notes: f.notes || null, p_visible: visible });
    if (error) { setBusy(false); return toast.error(error); }
    const id = (data as { id: string }).id;
    try { await storeChallanPdf(id); } catch (e) { toast.error(e); }
    setBusy(false);
    toast.saved(t('created', { no: (data as { challan_no: string }).challan_no }));
    router.replace(`/challans/${id}`);
  };

  return (
    <div>
      <PageHeader title={t('generate')} />
      <div className="grid xl:grid-cols-[1fr_360px] gap-4">
        <div className="grid gap-4 content-start">
          <Card title={t('step.customer')}>
            {cust ? (
              <div className="flex items-center justify-between gap-3">
                <div><div className="font-bold text-[17px]">{cust.firm_name ?? cust.owner_name} <span className="code text-muted">#{cust.customer_code}</span></div><div className="text-text2 text-[14px]">{[cust.phone, cust.city].filter(Boolean).join(' · ')}</div></div>
                <Button variant="ghost" size="sm" onClick={() => { setCust(null); setChosen([]); setLines([]); }}>{t('change')}</Button>
              </div>
            ) : <CustomerPicker onPick={setCust} />}
          </Card>
          {cust && (
            <Card title={t('step.bookings')}>
              {bookings.length === 0 ? <p className="text-muted">{t('noBookings')}</p> : (
                <div className="grid gap-2 sm:grid-cols-2">
                  {bookings.map((b) => {
                    const on = chosen.includes(b.id);
                    return (
                      <label key={b.id} className={cx('flex items-center gap-3 p-3 rounded-card border cursor-pointer min-h-12', on ? 'border-primary bg-surface2' : 'border-line')}>
                        <input type="checkbox" checked={on} onChange={() => setChosen((c) => (on ? c.filter((x) => x !== b.id) : [...c, b.id]))} className="w-5 h-5 accent-[var(--primary)]" />
                        <span className="flex-1"><b>#{b.booking_no}</b> <span className="text-[13px] text-text2">· {t(`st.${b.status}`)}</span><span className="block text-[13px] text-muted">{dateTime(b.placed_at, locale)}</span></span>
                        <span className="num font-semibold">{inr(b.total_amount)}</span>
                      </label>);
                  })}
                </div>
              )}
            </Card>
          )}
          {cust && (
            <Card title={t('step.items')}>
              {!staffOnly && <div className="mb-3 max-w-md"><ProductPicker onPick={addManual} placeholder={t('addByCode')} /></div>}
              {lines.length === 0 ? <p className="text-muted">{t('noItems')}</p> : (
                <div className="overflow-x-auto -mx-4">
                  <table className="w-full text-[15px] min-w-[560px]">
                    <thead><tr className="text-[13px] text-muted text-left border-b border-line"><th className="px-4 py-2">{t('code')}</th><th className="px-2 py-2">{t('product')}</th><th className="px-2 py-2 text-right">{t('qty')}</th><th className="px-2 py-2 text-right">{t('rate')}</th><th className="px-2 py-2 text-right">{t('amount')}</th><th /></tr></thead>
                    <tbody>{lines.map((l) => (
                      <tr key={l.key} className="border-b border-line last:border-0">
                        <td className="px-4 py-1.5 code">#{l.code}</td>
                        <td className="px-2 py-1.5">{l.name}</td>
                        <td className="px-2 py-1.5 text-right"><Input type="number" min={0} value={l.qty} onChange={(e) => setLine(l.key, { qty: Math.max(0, parseInt(e.target.value || '0', 10)) })} className="w-20 text-right num ml-auto" /></td>
                        <td className="px-2 py-1.5 text-right"><Input type="number" min={0} step="0.01" value={l.rate} readOnly={staffOnly} onChange={(e) => setLine(l.key, { rate: Number(e.target.value) })} className="w-28 text-right num ml-auto" /></td>
                        <td className="px-2 py-1.5 text-right num font-semibold">{inr(l.qty * l.rate)}</td>
                        <td className="pr-4"><button className="w-11 h-11 inline-flex items-center justify-center text-danger" aria-label={t('remove')} onClick={() => { setLines((x) => x.filter((y) => y.key !== l.key)); setEdited(true); }}><Trash2 size={16} /></button></td>
                      </tr>))}</tbody>
                  </table>
                </div>
              )}
              {edited && chosen.length > 0 && <p className="text-[13px] text-warning mt-2">{t('editedNote')}</p>}
            </Card>
          )}
        </div>
        <div className="grid gap-4 content-start">
          <Card title={t('step.details')}>
            <div className="grid gap-3">
              <Field label={t('date')} required><Input type="date" value={f.date} onChange={(e) => setF({ ...f, date: e.target.value })} /></Field>
              <Field label={t('transport')}><Input value={f.transport} onChange={(e) => setF({ ...f, transport: e.target.value })} /></Field>
              <Field label={t('vehicle')}><Input value={f.vehicle} onChange={(e) => setF({ ...f, vehicle: e.target.value.toUpperCase() })} /></Field>
              <Field label={t('lr')}><Input value={f.lr} onChange={(e) => setF({ ...f, lr: e.target.value })} /></Field>
              <Field label={t('notes')}><Textarea value={f.notes} onChange={(e) => setF({ ...f, notes: e.target.value })} rows={2} /></Field>
              <Switch checked={visible} onChange={setVisible} label={t('visibleSwitch')} />
            </div>
          </Card>
          <Card>
            <dl className="grid gap-1 num">
              <div className="flex justify-between"><dt>{t('totalQty')}</dt><dd>{num(totalQty)}</dd></div>
              <div className="flex justify-between text-[18px] font-bold"><dt>{t('amount')}</dt><dd className="text-accent">{inr(total)}</dd></div>
            </dl>
            <Button className="w-full mt-3 h-12" busy={busy} disabled={!cust || !lines.some((l) => l.qty > 0) || !f.date} onClick={submit}>{t('generate')}</Button>
          </Card>
        </div>
      </div>
    </div>
  );
}
