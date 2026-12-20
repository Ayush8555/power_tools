'use client';
import { useState } from 'react';
import { useTranslations } from 'next-intl';
import { sb } from '@/lib/supabase/client';
import { useMe, can } from './admin-context';
import { useToast } from './toast';
import { Button, Dialog, Field, Input, Select, Textarea } from './ui';

export type StockResult = { stock_qty: number; pending_demand: number; waiting_customers: number };

/** Add or remove stock with reason, supplier, bill number and note. Remove / correction: managers only. */
export function StockDialog({ product, mode, onClose, onDone }: {
  product: { id: string; code: string; name_en: string; stock_qty: number } | null;
  mode: 'add' | 'remove'; onClose: () => void; onDone: (r: StockResult, productId: string) => void;
}) {
  const t = useTranslations('stock');
  const me = useMe();
  const toast = useToast();
  const [qty, setQty] = useState('');
  const [reason, setReason] = useState(mode === 'add' ? 'purchase' : 'damage');
  const [supplier, setSupplier] = useState(''); const [bill, setBill] = useState(''); const [note, setNote] = useState('');
  const [busy, setBusy] = useState(false);
  if (!product) return null;
  const n = parseInt(qty || '0', 10);
  const signed = mode === 'add' ? n : -n;
  const after = product.stock_qty + signed;
  const save = async () => {
    setBusy(true);
    const { data, error } = await sb().rpc('admin_add_stock', { p_product: product.id, p_qty: signed, p_reason: reason,
      p_supplier: supplier || null, p_bill: bill || null, p_note: note || null });
    setBusy(false);
    if (error) return toast.error(error);
    toast.saved(); onDone(data as StockResult, product.id); onClose();
  };
  const reasons = mode === 'add' ? ['purchase', 'return', ...(can(me.role, 'manager') ? ['correction'] : [])] : ['damage', 'return', 'correction'];
  return (
    <Dialog open onClose={onClose} title={mode === 'add' ? t('addStock') : t('removeStock')}
      footer={<><Button variant="outline" onClick={onClose}>{t('cancel')}</Button>
        <Button busy={busy} variant={mode === 'remove' ? 'danger' : 'primary'} disabled={!n || n < 0 || after < 0} onClick={save}>{t('save')}</Button></>}>
      <p className="mb-3"><span className="code">#{product.code}</span> · <b>{product.name_en}</b></p>
      <div className="grid gap-3 sm:grid-cols-2">
        <Field label={t('qty')} required error={after < 0 ? t('belowZero') : null}>
          <Input type="number" inputMode="numeric" min={1} autoFocus value={qty} onChange={(e) => setQty(e.target.value)} />
        </Field>
        <Field label={t('reason')}>
          <Select value={reason} onChange={(e) => setReason(e.target.value)}>
            {reasons.map((r) => <option key={r} value={r}>{t(`reasons.${r}`)}</option>)}
          </Select>
        </Field>
        <Field label={t('supplier')}><Input value={supplier} onChange={(e) => setSupplier(e.target.value)} /></Field>
        <Field label={t('billNo')}><Input value={bill} onChange={(e) => setBill(e.target.value)} /></Field>
        <Field label={t('note')} className="sm:col-span-2"><Textarea value={note} onChange={(e) => setNote(e.target.value)} /></Field>
      </div>
      <p className="mt-3 text-text2 num">{t('beforeAfter', { before: product.stock_qty, after: Math.max(after, 0) })}</p>
    </Dialog>
  );
}

/** "Notify 4 customers that it is back" (PRD 7.10). Shown after stock arrives for a product with pending demand. */
export function BackInStockBanner({ productId, name, waiting, onDone }: { productId: string; name: string; waiting: number; onDone: () => void }) {
  const t = useTranslations('pending');
  const toast = useToast();
  const [busy, setBusy] = useState(false);
  const go = async () => {
    setBusy(true);
    const { data, error } = await sb().rpc('notify_pending_back', { p_product: productId });
    setBusy(false);
    if (error) return toast.error(error);
    toast.saved(t('notified', { n: data as number })); onDone();
  };
  return (
    <div className="flex flex-wrap items-center gap-3 justify-between rounded-card border border-warning bg-surface p-3 mb-4">
      <span className="font-medium">{t('backBanner', { name, n: waiting })}</span>
      <div className="flex gap-2">
        <Button variant="ghost" size="sm" onClick={onDone}>{t('later')}</Button>
        <Button size="sm" busy={busy} onClick={go}>{t('notifyN', { n: waiting })}</Button>
      </div>
    </div>
  );
}
