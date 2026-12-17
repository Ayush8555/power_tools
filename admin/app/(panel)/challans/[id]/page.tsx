'use client';
import { use, useState } from 'react';
import Link from 'next/link';
import { useLocale, useTranslations } from 'next-intl';
import { Download, Printer, MessageCircle, Ban } from 'lucide-react';
import { sb } from '@/lib/supabase/client';
import { useData } from '@/lib/use-data';
import { loadChallan } from '@/lib/challan-data';
import { amountInWords, date, inr, num } from '@/lib/format';
import { openChallanPdf, shareChallanWhatsApp, storeChallanPdf } from '@/components/challan-pdf';
import { useToast } from '@/components/toast';
import { useConfirm } from '@/components/confirm';
import { Button, Card, ErrorBox, Loading, Status, Switch } from '@/components/ui';

export default function ChallanPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = use(params);
  const t = useTranslations('challan');
  const locale = useLocale();
  const toast = useToast();
  const confirm = useConfirm();
  const { data: d, error, reload, setData } = useData(() => loadChallan(id), [id]);
  const [busy, setBusy] = useState<string | null>(null);
  if (error) return <ErrorBox error={error} retry={reload} />;
  if (!d) return <Loading />;
  const run = (k: string, fn: () => Promise<unknown>) => async () => { setBusy(k); try { await fn(); } catch (e) { toast.error(e); } setBusy(null); };
  const setVisible = async (v: boolean) => {
    const { error } = await sb().from('challans').update({ visible_to_customer: v }).eq('id', id);
    if (error) return toast.error(error);
    if (v && !d.pdf_url) await storeChallanPdf(id).catch(toast.error);
    setData({ ...d, visible_to_customer: v }); toast.saved();
  };
  const cancel = async () => {
    if (!(await confirm({ title: t('cancelTitle', { no: d.challan_no }), text: t('cancelText'), danger: true, yes: t('cancelChallan') }))) return;
    const { error } = await sb().from('challans').update({ is_cancelled: true }).eq('id', id);
    if (error) return toast.error(error);
    await storeChallanPdf(id).catch(toast.error); // PDF now carries the CANCELLED stamp
    toast.saved(); reload();
  };
  const c = d.customers;
  return (
    <div>
      <Link href="/challans" className="text-accent font-semibold text-sm">← {t('title')}</Link>
      <div className="flex flex-wrap items-center justify-between gap-3 mt-2 mb-5">
        <div className="flex items-center gap-3"><h1 className="h-display text-[30px]">{d.challan_no}</h1>{d.is_cancelled && <Status s="cancelled" />}</div>
        <div className="flex flex-wrap gap-2">
          <Button variant="outline" icon={<Download size={18} />} busy={busy === 'dl'} onClick={run('dl', () => openChallanPdf(id))}>{t('download')}</Button>
          <Link href={`/print/challan/${id}`} target="_blank"><Button variant="outline" icon={<Printer size={18} />}>{t('print')}</Button></Link>
          <Link href={`/print/challan/${id}?lang=hi`} target="_blank"><Button variant="outline" icon={<Printer size={18} />}>{t('printHindi')}</Button></Link>
          {!d.is_cancelled && <Button variant="outline" className="text-success" icon={<MessageCircle size={18} />} busy={busy === 'wa'} onClick={run('wa', () => shareChallanWhatsApp(id))}>WhatsApp</Button>}
          {!d.is_cancelled && <Button variant="ghost" className="text-danger" icon={<Ban size={18} />} onClick={cancel}>{t('cancelChallan')}</Button>}
        </div>
      </div>
      <div className="grid xl:grid-cols-[1fr_340px] gap-4">
        <Card>
          <div className="grid sm:grid-cols-2 gap-4 mb-4">
            <div>
              <div className="text-[13px] text-muted">{t('to')}</div>
              <Link href={`/customers/${c.id}`} className="font-bold text-[17px] hover:underline">{c.firm_name ?? c.owner_name}</Link>
              <div className="text-[14px] text-text2">{[c.address, c.city, c.state, c.pincode].filter(Boolean).join(', ')}</div>
              {c.gstin && <div className="text-[14px]">GSTIN <span className="code">{c.gstin}</span></div>}
            </div>
            <div className="sm:text-right">
              <div><span className="text-muted">{t('date')}:</span> {date(d.date, locale)}</div>
              {d.bookingNos.length > 0 && <div><span className="text-muted">{t('bookings')}:</span> {d.bookingNos.map((n) => `#${n}`).join(', ')}</div>}
              {d.transport && <div><span className="text-muted">{t('transport')}:</span> {d.transport}</div>}
              {d.vehicle_no && <div><span className="text-muted">{t('vehicle')}:</span> {d.vehicle_no}</div>}
              {d.lr_no && <div><span className="text-muted">{t('lr')}:</span> {d.lr_no}</div>}
            </div>
          </div>
          <div className="overflow-x-auto -mx-4">
            <table className="w-full text-[15px] min-w-[520px]">
              <thead><tr className="text-[13px] text-muted text-left border-b border-line"><th className="px-4 py-2">SN</th><th className="px-2 py-2">{t('code')}</th><th className="px-2 py-2">{t('product')}</th><th className="px-2 py-2 text-right">{t('qty')}</th><th className="px-2 py-2 text-right">{t('rate')}</th><th className="px-4 py-2 text-right">{t('amount')}</th></tr></thead>
              <tbody>{d.items.map((it, i) => (
                <tr key={i} className="border-b border-line last:border-0"><td className="px-4 py-1.5">{i + 1}</td><td className="px-2 py-1.5 code">{it.code}</td><td className="px-2 py-1.5">{it.name}</td>
                  <td className="px-2 py-1.5 text-right num">{it.qty}</td><td className="px-2 py-1.5 text-right num">{inr(it.rate)}</td><td className="px-4 py-1.5 text-right num">{inr(it.amount)}</td></tr>))}</tbody>
            </table>
          </div>
          <dl className="grid gap-1 num mt-4 ml-auto max-w-xs">
            <div className="flex justify-between"><dt>{t('totalQty')}</dt><dd>{num(d.total_qty)}</dd></div>
            <div className="flex justify-between"><dt>{t('amount')}</dt><dd>{inr(d.total_amount)}</dd></div>
            {Number(d.discount_amt) > 0 && <div className="flex justify-between text-success"><dt>{t('discount')}</dt><dd>−{inr(d.discount_amt)}</dd></div>}
            <div className="flex justify-between font-bold text-[18px] border-t border-line pt-1"><dt>{t('net')}</dt><dd className="text-accent">{inr(d.net_amount)}</dd></div>
          </dl>
          <p className="mt-3 text-text2">{amountInWords(Number(d.net_amount))}</p>
          {d.notes && <p className="mt-2"><span className="text-muted">{t('notes')}:</span> {d.notes}</p>}
        </Card>
        <Card title={t('customerSees')}>
          <Switch checked={d.visible_to_customer} onChange={setVisible} disabled={d.is_cancelled} label={t('visibleSwitch')} />
          <p className="text-[14px] text-text2 mt-2">{t('visibleHelp')}</p>
        </Card>
      </div>
    </div>
  );
}
