'use client';
import { useMemo, useState } from 'react';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { useTranslations } from 'next-intl';
import { Plus } from 'lucide-react';
import { sb } from '@/lib/supabase/client';
import { must, useData } from '@/lib/use-data';
import { dateTime, num } from '@/lib/format';
import { Button, ChipRow, Chip, Empty, ErrorBox, Loading, PageHeader, SearchBox, Thumb, cx } from '@/components/ui';
import { DataTable, type Col } from '@/components/data-table';
import { reminderState, type Reminder } from '@/lib/reminders';

type Row = Reminder & { seen: number; closed: number; clicked: number };

const color: Record<string, string> = { live: 'text-success border-success', scheduled: 'text-info border-info', draft: 'text-warning border-warning', stopped: 'text-muted border-line', ended: 'text-muted border-line' };

export default function RemindersPage() {
  const t = useTranslations('rem');
  const router = useRouter();
  const [q, setQ] = useState('');
  const [f, setF] = useState('all');
  const d = useData(async () => {
    const [rs, st] = await Promise.all([
      must<Reminder[]>(sb().from('reminders').select('*').eq('is_active', true).order('created_at', { ascending: false })),
      must<{ reminder_id: string; seen: number; closed: number; clicked: number }[]>(sb().from('admin_reminder_stats').select('*')),
    ]);
    const m = new Map(st.map((s) => [s.reminder_id, s]));
    return rs.map((r) => ({ ...r, seen: m.get(r.id)?.seen ?? 0, closed: m.get(r.id)?.closed ?? 0, clicked: m.get(r.id)?.clicked ?? 0 }));
  }, []);
  const rows = useMemo(() => (d.data ?? []).filter((r) => (f === 'all' || reminderState(r) === f) && (!q.trim() || `${r.title_en} ${r.message_en}`.toLowerCase().includes(q.trim().toLowerCase()))), [d.data, f, q]);
  if (d.error) return <ErrorBox error={d.error} retry={d.reload} />;
  if (!d.data) return <Loading />;
  const count = (s: string) => d.data!.filter((r) => reminderState(r) === s).length;
  const cols: Col<Row>[] = [
    { id: 'title', header: t('col.title'), main: true, sort: (r) => r.title_en, cell: (r) => (
      <span className="flex items-center gap-3">{r.image_url && <Thumb path={r.image_url} size={40} />}<span><span className="font-semibold">{r.title_en}</span><span className="block text-[13px] text-text2 line-clamp-1 max-w-md">{r.message_en}</span></span></span>) },
    { id: 'aud', header: t('col.audience'), cell: (r) => t(`aud.${r.audience}`) + (r.audience_ids.length ? ` (${r.audience_ids.length})` : '') },
    { id: 'dates', header: t('col.dates'), sort: (r) => r.starts_at, cell: (r) => <span className="text-[14px]">{dateTime(r.starts_at)}<span className="block text-muted">{r.ends_at ? `→ ${dateTime(r.ends_at)}` : t('noEnd')}</span></span> },
    { id: 'mode', header: t('col.mode'), cell: (r) => <span className="text-[14px]">{t(`mode.${r.show_mode}`)}<span className="block text-muted">{t('prio', { n: r.priority })}</span></span> },
    { id: 'state', header: t('col.state'), cell: (r) => { const s = reminderState(r); return <span className={cx('inline-flex h-7 px-2.5 items-center rounded-chip border text-[13px] font-semibold', color[s])}>{t(`state.${s}`)}</span>; } },
    { id: 'seen', header: t('col.seen'), className: 'text-right', sort: (r) => r.seen, cell: (r) => <span className="num">{t('seenClosed', { seen: num(r.seen), closed: num(r.closed) })}</span> },
  ];
  return (
    <div>
      <PageHeader title={t('title')} sub={t('sub')} action={<Link href="/reminders/new"><Button icon={<Plus size={18} />}>{t('add')}</Button></Link>} />
      <div className="flex flex-wrap gap-3 items-center mb-4">
        <SearchBox value={q} onChange={setQ} className="w-full sm:w-80" />
        <ChipRow>{['all', 'live', 'scheduled', 'draft', 'stopped', 'ended'].map((s) => <Chip key={s} active={f === s} onClick={() => setF(s)} count={s === 'all' ? d.data!.length : count(s)}>{t(`state.${s}`)}</Chip>)}</ChipRow>
      </div>
      {rows.length === 0 ? <Empty text={t('none')} action={<Link href="/reminders/new"><Button variant="outline">{t('add')}</Button></Link>} /> : (
        <DataTable rows={rows} cols={cols} rowKey={(r) => r.id} onRowClick={(r) => router.push(`/reminders/${r.id}`)} />
      )}
    </div>
  );
}
