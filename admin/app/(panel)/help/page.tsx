'use client';
import { useMemo, useState } from 'react';
import Link from 'next/link';
import { useTranslations } from 'next-intl';
import { Send } from 'lucide-react';
import { sb } from '@/lib/supabase/client';
import { must, useData } from '@/lib/use-data';
import { dateTime } from '@/lib/format';
import { useToast } from '@/components/toast';
import { Button, CallButtons, Card, ChipRow, Chip, Empty, ErrorBox, Loading, PageHeader, SearchBox, Switch, Textarea, cx } from '@/components/ui';

type Reply = { by?: string; from?: string; message: string; at: string };
type Ticket = { id: string; subject: string; message: string; status: 'open' | 'replied' | 'closed'; replies: Reply[]; created_at: string; updated_at: string;
  customers: { id: string; firm_name: string | null; owner_name: string; phone: string | null; city: string | null } };

export default function HelpPage() {
  const t = useTranslations('help');
  const [f, setF] = useState<'open' | 'replied' | 'closed' | 'all'>('open');
  const [q, setQ] = useState('');
  const [sel, setSel] = useState<string | null>(null);
  const d = useData(() => must<Ticket[]>(sb().from('support_tickets').select('*, customers(id, firm_name, owner_name, phone, city)').order('updated_at', { ascending: false })), []);
  const rows = useMemo(() => (d.data ?? []).filter((x) => (f === 'all' || x.status === f) &&
    (!q.trim() || `${x.subject} ${x.message} ${x.customers.firm_name} ${x.customers.owner_name} ${x.customers.phone}`.toLowerCase().includes(q.trim().toLowerCase()))), [d.data, f, q]);
  if (d.error) return <ErrorBox error={d.error} retry={d.reload} />;
  if (!d.data) return <Loading />;
  const cur = d.data.find((x) => x.id === sel) ?? null;
  const n = (s: string) => d.data!.filter((x) => x.status === s).length;
  return (
    <div>
      <PageHeader title={t('title')} />
      <div className="flex flex-wrap gap-3 items-center mb-4">
        <SearchBox value={q} onChange={setQ} className="w-full sm:w-80" />
        <ChipRow>{(['open', 'replied', 'closed', 'all'] as const).map((s) => <Chip key={s} active={f === s} onClick={() => setF(s)} count={s === 'all' ? d.data!.length : n(s)}>{t(`status.${s}`)}</Chip>)}</ChipRow>
      </div>
      <div className="grid lg:grid-cols-[minmax(300px,420px)_1fr] gap-4 items-start">
        <div className={cx('grid gap-2', cur && 'hidden lg:grid')}>
          {rows.length === 0 ? <Empty text={t('none')} /> : rows.map((x) => (
            <button key={x.id} onClick={() => setSel(x.id)} className={cx('text-left rounded-card border bg-surface p-3', sel === x.id ? 'border-primary ring-1 ring-primary' : 'border-line hover:bg-surface2')}>
              <div className="flex items-center gap-2"><span className="font-semibold flex-1 line-clamp-1">{x.subject}</span><StatusPill s={x.status} /></div>
              <div className="text-[14px] text-text2 line-clamp-1">{x.message}</div>
              <div className="text-[13px] text-muted mt-1">{x.customers.firm_name || x.customers.owner_name} · {dateTime(x.updated_at)}</div>
            </button>))}
        </div>
        {cur ? <TicketView key={cur.id} tk={cur} onBack={() => setSel(null)} onChanged={(nt) => d.setData(d.data!.map((x) => (x.id === nt.id ? nt : x)))} />
          : <div className="hidden lg:flex items-center justify-center text-muted min-h-[300px] border border-dashed border-line rounded-card">{t('pick')}</div>}
      </div>
    </div>
  );
}

function StatusPill({ s }: { s: Ticket['status'] }) {
  const t = useTranslations('help');
  const c = { open: 'text-warning border-warning', replied: 'text-info border-info', closed: 'text-muted border-line' }[s];
  return <span className={cx('h-6 px-2 rounded-chip border text-[12px] font-semibold inline-flex items-center', c)}>{t(`status.${s}`)}</span>;
}

function TicketView({ tk, onBack, onChanged }: { tk: Ticket; onBack: () => void; onChanged: (t: Ticket) => void }) {
  const t = useTranslations('help');
  const toast = useToast();
  const [msg, setMsg] = useState('');
  const [close, setClose] = useState(false);
  const [busy, setBusy] = useState(false);
  const send = async () => {
    if (!msg.trim()) return;
    setBusy(true);
    const { error } = await sb().rpc('reply_ticket', { p_id: tk.id, p_message: msg.trim(), p_close: close });
    setBusy(false);
    if (error) return toast.error(error);
    const { data } = await sb().from('support_tickets').select('*, customers(id, firm_name, owner_name, phone, city)').eq('id', tk.id).single();
    if (data) onChanged(data as Ticket);
    setMsg(''); toast.saved(t('replied'));
  };
  const reopen = async () => {
    const { error } = await sb().from('support_tickets').update({ status: 'open' }).eq('id', tk.id);
    if (error) return toast.error(error); onChanged({ ...tk, status: 'open' });
  };
  const c = tk.customers;
  return (
    <Card bare>
      <div className="p-4 border-b border-line">
        <button className="lg:hidden text-accent font-semibold text-sm mb-2" onClick={onBack}>← {t('back')}</button>
        <div className="flex flex-wrap items-center gap-2"><h2 className="font-bold text-[18px] flex-1">{tk.subject}</h2><StatusPill s={tk.status} /></div>
        <div className="flex flex-wrap items-center gap-2 mt-2 text-[14px]">
          <Link href={`/customers/${c.id}`} className="font-semibold text-accent">{c.firm_name || c.owner_name}</Link>
          {c.city && <span className="text-text2">· {c.city}</span>}
          <CallButtons phone={c.phone} text={t('waText', { subject: tk.subject })} />
        </div>
      </div>
      <div className="p-4 grid gap-3 max-h-[55dvh] overflow-auto">
        <Bubble who={c.firm_name || c.owner_name} at={tk.created_at} text={tk.message} />
        {tk.replies.map((r, i) => <Bubble key={i} mine={!!r.by} who={r.by ?? r.from ?? c.owner_name} at={r.at} text={r.message} />)}
      </div>
      <div className="p-4 border-t border-line grid gap-2">
        {tk.status === 'closed' && <div className="flex items-center gap-2 text-[14px] text-text2">{t('closedNote')}<Button size="sm" variant="outline" onClick={reopen}>{t('reopen')}</Button></div>}
        <Textarea rows={3} value={msg} onChange={(e) => setMsg(e.target.value)} placeholder={t('replyHint')} maxLength={2000} />
        <div className="flex flex-wrap items-center gap-3">
          <Switch checked={close} onChange={setClose} label={t('closeAfter')} />
          <Button className="ml-auto" busy={busy} disabled={!msg.trim()} icon={<Send size={18} />} onClick={send}>{t('send')}</Button>
        </div>
        <p className="text-[13px] text-muted">{t('notifyNote')}</p>
      </div>
    </Card>
  );
}

function Bubble({ who, at, text, mine }: { who: string; at: string; text: string; mine?: boolean }) {
  return (
    <div className={cx('max-w-[85%] rounded-card p-3', mine ? 'ml-auto bg-primary text-on-primary' : 'bg-surface2')}>
      <div className={cx('text-[12px] font-semibold mb-1', mine ? 'opacity-80' : 'text-text2')}>{who} · {dateTime(at)}</div>
      <div className="whitespace-pre-line text-[15px]">{text}</div>
    </div>
  );
}
