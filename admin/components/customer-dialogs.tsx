'use client';
import { useState } from 'react';
import { useTranslations } from 'next-intl';
import { sb } from '@/lib/supabase/client';
import { inr } from '@/lib/format';
import type { PriceCat } from '@/lib/catalog';
import { useToast } from './toast';
import { Button, Dialog, Field, Input, Select, Textarea, cx } from './ui';

type C = { id: string; firm_name: string | null; owner_name: string; type: string; requested_type: string | null; price_category_id: string | null; special_discount_pct: number };

function TypePick({ value, onChange }: { value: string; onChange: (v: string) => void }) {
  const t = useTranslations('cust');
  return (
    <div className="grid grid-cols-2 gap-2">
      {['retail', 'wholesale'].map((k) => (
        <button key={k} type="button" onClick={() => onChange(k)}
          className={cx('h-12 rounded-input border font-semibold', value === k ? 'bg-primary text-on-primary border-primary' : 'bg-surface border-line')}>{t(`type.${k}`)}</button>
      ))}
    </div>
  );
}

/** Approve a sign-up: type, price category (wholesale), optional discount, credit limit, note (PRD 7.3). */
export function ApproveDialog({ c, pcs, onClose, onDone }: { c: C; pcs: PriceCat[]; onClose: () => void; onDone: () => void }) {
  const t = useTranslations('cust');
  const toast = useToast();
  const [type, setType] = useState(c.requested_type ?? c.type);
  const [pc, setPc] = useState(c.price_category_id ?? pcs.find((p) => p.is_default)?.id ?? '');
  const [disc, setDisc] = useState(''); const [credit, setCredit] = useState(''); const [note, setNote] = useState('');
  const [busy, setBusy] = useState(false); const [err, setErr] = useState(false);
  const go = async () => {
    if (type === 'wholesale' && !pc) { setErr(true); return; }
    setBusy(true);
    const { error } = await sb().rpc('approve_customer', { p_id: c.id, p_type: type, p_price_category: type === 'wholesale' ? pc : null,
      p_discount: Number(disc || 0), p_credit_limit: Number(credit || 0), p_note: note || null });
    setBusy(false);
    if (error) return toast.error(error);
    toast.party(t('approved')); onDone(); onClose();
  };
  return (
    <Dialog open onClose={onClose} title={t('approveTitle', { name: c.firm_name ?? c.owner_name })}
      footer={<><Button variant="outline" onClick={onClose}>{t('cancel')}</Button><Button busy={busy} onClick={go}>{t('approve')}</Button></>}>
      <div className="grid gap-4">
        <Field label={t('customerType')} required><TypePick value={type} onChange={setType} /></Field>
        {type === 'wholesale' && (
          <Field label={t('priceCategory')} required error={err && !pc ? t('pickPriceCat') : null} hint={t('neverShown')}>
            <Select value={pc} onChange={(e) => setPc(e.target.value)}>
              <option value="">—</option>
              {pcs.map((p) => <option key={p.id} value={p.id}>{p.name}{p.note ? ` — ${p.note}` : ''}</option>)}
            </Select>
          </Field>
        )}
        <div className="grid grid-cols-2 gap-3">
          <Field label={t('specialDiscount')}><Input type="number" min={0} max={50} value={disc} onChange={(e) => setDisc(e.target.value)} placeholder="0" /></Field>
          <Field label={t('creditLimit')}><Input type="number" min={0} value={credit} onChange={(e) => setCredit(e.target.value)} placeholder="0" /></Field>
        </div>
        <Field label={t('note')}><Textarea value={note} onChange={(e) => setNote(e.target.value)} /></Field>
      </div>
    </Dialog>
  );
}

export function PricingDialog({ c, pcs, onClose, onDone }: { c: C; pcs: PriceCat[]; onClose: () => void; onDone: () => void }) {
  const t = useTranslations('cust');
  const toast = useToast();
  const [type, setType] = useState(c.type);
  const [pc, setPc] = useState(c.price_category_id ?? '');
  const [busy, setBusy] = useState(false);
  const go = async () => {
    setBusy(true);
    const { error } = await sb().rpc('set_customer_pricing', { p_id: c.id, p_type: type, p_price_category: type === 'wholesale' ? pc : null });
    setBusy(false);
    if (error) return toast.error(error);
    toast.saved(); onDone(); onClose();
  };
  return (
    <Dialog open onClose={onClose} title={t('changePricing')}
      footer={<><Button variant="outline" onClick={onClose}>{t('cancel')}</Button><Button busy={busy} disabled={type === 'wholesale' && !pc} onClick={go}>{t('save')}</Button></>}>
      <div className="grid gap-4">
        <Field label={t('customerType')} required><TypePick value={type} onChange={setType} /></Field>
        {type === 'wholesale' && (
          <Field label={t('priceCategory')} required hint={t('neverShown')}>
            <Select value={pc} onChange={(e) => setPc(e.target.value)}>
              <option value="">—</option>
              {pcs.map((p) => <option key={p.id} value={p.id}>{p.name}</option>)}
            </Select>
          </Field>
        )}
        <p className="text-text2 text-sm">{t('pricingEffect')}</p>
      </div>
    </Dialog>
  );
}

/** Give Discount: permanent % for the customer, or one-time on a pending / confirmed order (PRD 7.4). */
export function DiscountDialog({ c, onClose, onDone }: { c: C; onClose: () => void; onDone: () => void }) {
  const t = useTranslations('cust');
  const toast = useToast();
  const [mode, setMode] = useState<'perm' | 'once'>('perm');
  const [pct, setPct] = useState(String(Number(c.special_discount_pct) || ''));
  const [orders, setOrders] = useState<{ id: string; booking_no: number; total_amount: number; status: string }[] | null>(null);
  const [bid, setBid] = useState(''); const [kind, setKind] = useState<'amt' | 'pct'>('amt'); const [val, setVal] = useState(''); const [reason, setReason] = useState('');
  const [busy, setBusy] = useState(false);
  const loadOrders = async () => {
    if (orders) return;
    const { data } = await sb().from('bookings').select('id, booking_no, total_amount, status').eq('customer_id', c.id).in('status', ['pending', 'confirmed', 'packed']).order('placed_at', { ascending: false });
    setOrders(data ?? []); if (data?.[0]) setBid(data[0].id);
  };
  const go = async () => {
    setBusy(true);
    const { error } = mode === 'perm'
      ? await sb().rpc('set_customer_discount', { p_id: c.id, p_pct: Number(pct || 0) })
      : await sb().rpc('admin_booking_discount', { p_id: bid, p_amount: kind === 'amt' ? Number(val) : null, p_pct: kind === 'pct' ? Number(val) : null, p_reason: reason });
    setBusy(false);
    if (error) return toast.error(error);
    toast.saved(); onDone(); onClose();
  };
  const pctN = Number(pct || 0);
  return (
    <Dialog open onClose={onClose} title={t('giveDiscount')}
      footer={<><Button variant="outline" onClick={onClose}>{t('cancel')}</Button>
        <Button busy={busy} disabled={mode === 'perm' ? !(pctN >= 0 && pctN <= 50) : !(bid && Number(val) > 0 && reason.trim())} onClick={go}>{t('save')}</Button></>}>
      <div className="grid grid-cols-2 gap-2 mb-4">
        {(['perm', 'once'] as const).map((k) => (
          <button key={k} onClick={() => { setMode(k); if (k === 'once') loadOrders(); }}
            className={cx('min-h-12 py-2 px-3 rounded-input border font-semibold text-left', mode === k ? 'bg-primary text-on-primary border-primary' : 'bg-surface border-line')}>
            {t(`disc.${k}`)}
          </button>
        ))}
      </div>
      {mode === 'perm' ? (
        <div className="grid gap-3">
          <Field label={t('specialDiscount')} required hint={t('disc.permHint')} error={pctN < 0 || pctN > 50 ? t('disc.range') : null}>
            <Input type="number" min={0} max={50} step="0.5" autoFocus value={pct} onChange={(e) => setPct(e.target.value)} />
          </Field>
          <p className="rounded-card bg-surface2 p-3">{t('disc.example', { price: inr(1000 * (1 - pctN / 100)), pct: pctN })}</p>
        </div>
      ) : (
        <div className="grid gap-3">
          {orders && orders.length === 0 ? <p className="text-text2">{t('disc.noOrders')}</p> : (
            <Field label={t('disc.order')} required>
              <Select value={bid} onChange={(e) => setBid(e.target.value)}>
                {orders?.map((o) => <option key={o.id} value={o.id}>#{o.booking_no} · {inr(o.total_amount)}</option>)}
              </Select>
            </Field>
          )}
          <div className="grid grid-cols-[1fr_auto] gap-2 items-end">
            <Field label={kind === 'amt' ? t('disc.amount') : t('disc.percent')} required><Input type="number" min={0} value={val} onChange={(e) => setVal(e.target.value)} /></Field>
            <div className="flex rounded-input border border-line overflow-hidden h-11">
              {(['amt', 'pct'] as const).map((k) => <button key={k} onClick={() => setKind(k)} className={cx('px-4 font-semibold', kind === k ? 'bg-primary text-on-primary' : 'bg-surface')}>{k === 'amt' ? '₹' : '%'}</button>)}
            </div>
          </div>
          <Field label={t('reason')} required><Input value={reason} onChange={(e) => setReason(e.target.value)} /></Field>
        </div>
      )}
    </Dialog>
  );
}
