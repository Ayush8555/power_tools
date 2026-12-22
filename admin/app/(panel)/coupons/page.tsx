'use client';
import { useState } from 'react';
import { useTranslations } from 'next-intl';
import { Plus } from 'lucide-react';
import { sb } from '@/lib/supabase/client';
import { must, useData } from '@/lib/use-data';
import { date, inr, num } from '@/lib/format';
import { useToast } from '@/components/toast';
import { Button, Card, Dialog, Empty, ErrorBox, Field, Input, Loading, PageHeader, Select, Switch, cx } from '@/components/ui';
import { DataTable, type Col } from '@/components/data-table';
import { fromLocal, toLocal } from '@/components/compose';

type Coupon = { id: string; code: string; kind: 'flat' | 'pct'; value: number; min_order: number; audience: 'all' | 'retail' | 'wholesale';
  usage_limit: number | null; per_customer_limit: number; expires_at: string | null; is_active: boolean; created_at: string };
type Row = Coupon & { used: number };

export default function CouponsPage() {
  const t = useTranslations('coupon');
  const toast = useToast();
  const [edit, setEdit] = useState<Partial<Coupon> | null>(null);
  const d = useData(async () => {
    const [cs, bs, en] = await Promise.all([
      must<Coupon[]>(sb().from('coupons').select('*').order('created_at', { ascending: false })),
      must<{ coupon_code: string }[]>(sb().from('bookings').select('coupon_code').not('coupon_code', 'is', null).neq('status', 'cancelled')),
      sb().from('settings').select('value').eq('key', 'coupons_enabled').maybeSingle(),
    ]);
    const used = new Map<string, number>(); bs.forEach((b) => { const k = b.coupon_code.toUpperCase(); used.set(k, (used.get(k) ?? 0) + 1); });
    return { rows: cs.map((c) => ({ ...c, used: used.get(c.code.toUpperCase()) ?? 0 })), enabled: en.data?.value === true };
  }, []);
  if (d.error) return <ErrorBox error={d.error} retry={d.reload} />;
  if (!d.data) return <Loading />;
  const setEnabled = async (v: boolean) => {
    const { error } = await sb().from('settings').update({ value: v }).eq('key', 'coupons_enabled');
    if (error) return toast.error(error); d.setData({ ...d.data!, enabled: v }); toast.saved(v ? t('onNow') : t('offNow'));
  };
  const toggle = async (c: Row, v: boolean) => {
    const { error } = await sb().from('coupons').update({ is_active: v }).eq('id', c.id);
    if (error) return toast.error(error); d.setData({ ...d.data!, rows: d.data!.rows.map((x) => (x.id === c.id ? { ...x, is_active: v } : x)) }); toast.saved();
  };
  const expired = (c: Coupon) => !!c.expires_at && new Date(c.expires_at).getTime() < Date.now();
  const cols: Col<Row>[] = [
    { id: 'code', header: t('code'), main: true, sort: (c) => c.code, cell: (c) => <span className="code text-[16px] font-bold">{c.code}</span> },
    { id: 'value', header: t('discount'), sort: (c) => c.value, cell: (c) => <span className="font-semibold text-accent">{c.kind === 'pct' ? `${num(c.value)}%` : inr(c.value)}</span> },
    { id: 'min', header: t('minOrder'), cell: (c) => (c.min_order > 0 ? inr(c.min_order) : '—') },
    { id: 'aud', header: t('who'), cell: (c) => t(`aud.${c.audience}`) },
    { id: 'used', header: t('used'), sort: (c) => c.used, cell: (c) => <span className="num">{c.usage_limit ? `${num(c.used)} / ${num(c.usage_limit)}` : num(c.used)}</span> },
    { id: 'exp', header: t('expires'), sort: (c) => c.expires_at ?? '9', cell: (c) => <span className={cx(expired(c) && 'text-danger')}>{c.expires_at ? date(c.expires_at) : t('never')}</span> },
    { id: 'on', header: t('active'), cell: (c) => <Switch checked={c.is_active} onChange={(v) => toggle(c, v)} label={<span className="sr-only">{t('active')}</span>} /> },
  ];
  return (
    <div>
      <PageHeader title={t('title')} action={<Button icon={<Plus size={18} />} onClick={() => setEdit({ kind: 'pct', audience: 'all', per_customer_limit: 1, min_order: 0, is_active: true })}>{t('add')}</Button>} />
      <Card bare className="mb-4"><div className="p-4 flex flex-wrap items-center gap-3">
        <Switch checked={d.data.enabled} onChange={setEnabled} label={<span className="font-semibold">{t('enabled')}</span>} />
        <span className="text-[14px] text-text2">{d.data.enabled ? t('enabledHint') : t('disabledHint')}</span>
      </div></Card>
      {d.data.rows.length === 0 ? <Empty text={t('none')} /> : <DataTable rows={d.data.rows} cols={cols} rowKey={(c) => c.id} onRowClick={(c) => setEdit(c)} rowClass={(c) => (!c.is_active || expired(c) ? 'opacity-60' : undefined)} />}
      {edit && <CouponDialog row={edit} onClose={() => setEdit(null)} onSaved={() => { setEdit(null); d.reload(); }} />}
    </div>
  );
}

function CouponDialog({ row, onClose, onSaved }: { row: Partial<Coupon>; onClose: () => void; onSaved: () => void }) {
  const t = useTranslations('coupon');
  const toast = useToast();
  const [r, setR] = useState<Partial<Coupon>>(row);
  const [v, setV] = useState({ value: row.value?.toString() ?? '', min: row.min_order?.toString() ?? '0', limit: row.usage_limit?.toString() ?? '', per: String(row.per_customer_limit ?? 1) });
  const [errs, setErrs] = useState<Record<string, string>>({});
  const [busy, setBusy] = useState(false);
  const save = async () => {
    const e: Record<string, string> = {};
    const code = (r.code ?? '').trim().toUpperCase();
    if (!/^[A-Z0-9]{3,20}$/.test(code)) e.code = t('v.code');
    const val = Number(v.value);
    if (!(val > 0) || (r.kind === 'pct' && val > 90)) e.value = r.kind === 'pct' ? t('v.pct') : t('v.flat');
    if (!(Number(v.min) >= 0)) e.min = t('v.min');
    if (v.limit && !(Number.isInteger(Number(v.limit)) && Number(v.limit) >= 1)) e.limit = t('v.whole');
    if (!(Number.isInteger(Number(v.per)) && Number(v.per) >= 1)) e.per = t('v.whole');
    setErrs(e); if (Object.keys(e).length) return;
    setBusy(true);
    const rec = { code, kind: r.kind, value: val, min_order: Number(v.min), audience: r.audience, usage_limit: v.limit ? Number(v.limit) : null, per_customer_limit: Number(v.per), expires_at: r.expires_at ?? null, is_active: r.is_active ?? true };
    const { error } = r.id ? await sb().from('coupons').update(rec).eq('id', r.id) : await sb().from('coupons').insert(rec);
    setBusy(false);
    if (error) return error.code === '23505' ? setErrs({ code: t('v.taken') }) : toast.error(error);
    (r.id ? toast.saved : toast.party)(); onSaved();
  };
  return (
    <Dialog open onClose={onClose} title={r.id ? t('edit') : t('add')} footer={<><Button variant="outline" onClick={onClose}>{t('cancel')}</Button><Button busy={busy} onClick={save}>{t('save')}</Button></>}>
      <div className="grid gap-3">
        <Field label={t('code')} required error={errs.code} hint={t('codeHint')}><Input className="code uppercase" value={r.code ?? ''} onChange={(e) => setR({ ...r, code: e.target.value.toUpperCase().replace(/\s/g, '') })} autoFocus /></Field>
        <div className="grid grid-cols-2 gap-3">
          <Field label={t('kind')}><Select value={r.kind} onChange={(e) => setR({ ...r, kind: e.target.value as Coupon['kind'] })}><option value="pct">{t('pct')}</option><option value="flat">{t('flat')}</option></Select></Field>
          <Field label={r.kind === 'pct' ? t('valuePct') : t('valueFlat')} required error={errs.value}><Input type="number" inputMode="decimal" min={0} value={v.value} onChange={(e) => setV({ ...v, value: e.target.value })} /></Field>
        </div>
        <div className="grid grid-cols-2 gap-3">
          <Field label={t('minOrder')} error={errs.min}><Input type="number" inputMode="decimal" min={0} value={v.min} onChange={(e) => setV({ ...v, min: e.target.value })} /></Field>
          <Field label={t('who')}><Select value={r.audience} onChange={(e) => setR({ ...r, audience: e.target.value as Coupon['audience'] })}>{(['all', 'retail', 'wholesale'] as const).map((a) => <option key={a} value={a}>{t(`aud.${a}`)}</option>)}</Select></Field>
        </div>
        <div className="grid grid-cols-2 gap-3">
          <Field label={t('limit')} error={errs.limit} hint={t('limitHint')}><Input type="number" inputMode="numeric" min={1} value={v.limit} onChange={(e) => setV({ ...v, limit: e.target.value })} /></Field>
          <Field label={t('perCustomer')} error={errs.per}><Input type="number" inputMode="numeric" min={1} value={v.per} onChange={(e) => setV({ ...v, per: e.target.value })} /></Field>
        </div>
        <Field label={t('expires')} hint={t('expiresHint')}><Input type="datetime-local" value={toLocal(r.expires_at)} onChange={(e) => setR({ ...r, expires_at: fromLocal(e.target.value) })} /></Field>
        <Switch checked={r.is_active ?? true} onChange={(x) => setR({ ...r, is_active: x })} label={t('active')} />
      </div>
    </Dialog>
  );
}
