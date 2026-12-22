'use client';
import { useState } from 'react';
import { useTranslations } from 'next-intl';
import { useShopName } from '@/lib/shop';
import { Bell, Send } from 'lucide-react';
import { sb, mediaUrl } from '@/lib/supabase/client';
import { must, useData } from '@/lib/use-data';
import { dateTime, num } from '@/lib/format';
import { useToast } from '@/components/toast';
import { useConfirm } from '@/components/confirm';
import { Button, Card, ErrorBox, Field, Input, Loading, PageHeader, Tabs, Thumb, cx } from '@/components/ui';
import { PAGE, Pager } from '@/components/data-table';
import { ImageInput } from '@/components/image-input';
import { AudiencePicker, LangFields, LinkPicker, PhoneFrame, audienceOk, fromLocal, linkOk, textIn, toLocal, type Audience, type Lang, type LinkType } from '@/components/compose';

type N = { id: string; customer_id: string | null; audience: string; audience_ids: string[]; type: string; title_en: string; body_en: string; image_url: string | null;
  link_type: string; send_at: string; push_status: 'queued' | 'sent' | 'failed' | 'skipped'; sent_count: number; opened_count: number; created_at: string;
  customers: { firm_name: string | null; owner_name: string } | null; admins: { name: string } | null };
type Draft = Record<string, unknown> & { audience: Audience; audience_ids: string[]; link_type: LinkType; link_value: string | null; image_url: string | null; type: 'offer' | 'account'; when: 'now' | 'later'; send_at: string | null };

export default function NotificationsPage() {
  const t = useTranslations('notif');
  const [tab, setTab] = useState<'send' | 'history' | 'auto'>('send');
  return (
    <div>
      <PageHeader title={t('title')} />
      <Tabs value={tab} onChange={setTab} items={[{ key: 'send', label: t('tabs.send') }, { key: 'history', label: t('tabs.history') }, { key: 'auto', label: t('tabs.auto') }]} />
      {tab === 'send' && <Compose onSent={() => setTab('history')} />}
      {tab === 'history' && <History auto={false} />}
      {tab === 'auto' && <History auto />}
    </div>
  );
}

function Compose({ onSent }: { onSent: () => void }) {
  const t = useTranslations('notif');
  const shop = useShopName().toUpperCase();
  const toast = useToast();
  const confirm = useConfirm();
  const blank: Draft = { audience: 'all', audience_ids: [], link_type: 'none', link_value: null, image_url: null, type: 'offer', when: 'now', send_at: null };
  const [d, setD] = useState<Draft>(blank);
  const [lang, setLang] = useState<Lang>('en');
  const [errs, setErrs] = useState<Record<string, string>>({});
  const [busy, setBusy] = useState(false);
  const set = (p: Partial<Draft>) => setD((x) => ({ ...x, ...p }));
  const send = async () => {
    const e: Record<string, string> = {};
    if (!(d.title_en as string)?.trim()) e.title = t('v.title');
    if (!(d.body_en as string)?.trim()) e.body = t('v.body');
    if (!linkOk(d.link_type, d.link_value)) e.link = t('v.link');
    if (!audienceOk(d.audience, d.audience_ids)) e.audience = t('v.audience');
    if (d.when === 'later' && (!d.send_at || new Date(d.send_at).getTime() < Date.now() + 60_000)) e.when = t('v.when');
    setErrs(e); if (Object.keys(e).length) return;
    const ok = await confirm({ title: d.when === 'now' ? t('confirmNow') : t('confirmLater', { at: dateTime(d.send_at!) }), text: t('confirmText', { who: t(`aud.${d.audience}`) }), yes: d.when === 'now' ? t('sendNow') : t('schedule') });
    if (!ok) return;
    setBusy(true);
    const s = (k: string) => ((d[k] as string | undefined)?.trim() || null);
    const { error } = await sb().from('notifications').insert({
      customer_id: null, audience: d.audience, audience_ids: d.audience === 'price_category' || d.audience === 'customers' ? d.audience_ids : [], type: d.type,
      title_en: s('title_en'), title_hi: s('title_hi'), title_te: s('title_te'), title_hil: s('title_hil'),
      body_en: s('body_en'), body_hi: s('body_hi'), body_te: s('body_te'), body_hil: s('body_hil'),
      image_url: d.image_url, link_type: d.link_type, link_value: d.link_type === 'none' ? null : d.link_value, send_at: d.when === 'now' ? new Date().toISOString() : d.send_at,
    });
    setBusy(false);
    if (error) return toast.error(error);
    (d.when === 'now' ? toast.party : toast.saved)(d.when === 'now' ? t('sent') : t('scheduled')); setD(blank); onSent();
  };
  const title = textIn(d, 'title', lang); const body = textIn(d, 'body', lang);
  return (
    <div className="grid xl:grid-cols-[1fr_340px] gap-6 items-start">
      <div className="grid gap-4">
        <Card bare><div className="grid gap-4 p-4">
          <LangFields base="title" label={t('f.title')} required error={errs.title} value={d} onChange={(p) => set(p as Partial<Draft>)} max={65} />
          <LangFields base="body" label={t('f.body')} required area error={errs.body} value={d} onChange={(p) => set(p as Partial<Draft>)} max={240} />
          <Field label={t('f.image')} hint={t('f.imageHint')}><ImageInput value={d.image_url} onChange={(p) => set({ image_url: p })} folder="notifications" aspect={2} max={1024} /></Field>
          <LinkPicker type={d.link_type} value={d.link_value} onChange={(lt, lv) => set({ link_type: lt, link_value: lv })} />
          {errs.link && <p className="text-danger text-[14px] -mt-2">{errs.link}</p>}
        </div></Card>
        <Card bare><div className="grid gap-4 p-4">
          <AudiencePicker value={d.audience} ids={d.audience_ids} onChange={(a, ids) => set({ audience: a, audience_ids: ids })} />
          {errs.audience && <p className="text-danger text-[14px]">{errs.audience}</p>}
          <Field label={t('f.kind')}>
            <div className="grid sm:grid-cols-2 gap-2">
              {(['offer', 'account'] as const).map((k) => (
                <button key={k} type="button" onClick={() => set({ type: k })} className={cx('text-left rounded-card border p-3', d.type === k ? 'border-primary ring-1 ring-primary' : 'border-line')}>
                  <span className="font-semibold block">{t(`kind.${k}`)}</span><span className="text-[13px] text-text2">{t(`kindHint.${k}`)}</span>
                </button>))}
            </div>
          </Field>
          <Field label={t('f.when')} error={errs.when}>
            <div className="flex flex-wrap gap-2 items-center">
              {(['now', 'later'] as const).map((w) => (
                <button key={w} type="button" onClick={() => set({ when: w })} className={cx('h-11 px-4 rounded-chip border font-semibold text-[14px]', d.when === w ? 'bg-primary text-on-primary border-primary' : 'border-line bg-surface')}>{t(`when.${w}`)}</button>))}
              {d.when === 'later' && <Input type="datetime-local" className="!w-auto" value={toLocal(d.send_at)} onChange={(e) => set({ send_at: fromLocal(e.target.value) })} />}
            </div>
          </Field>
          <div><Button busy={busy} icon={<Send size={18} />} onClick={send}>{d.when === 'now' ? t('sendNow') : t('schedule')}</Button></div>
        </div></Card>
      </div>
      <PhoneFrame lang={lang} onLang={setLang}>
        <div className="absolute inset-0 bg-gradient-to-b from-[#3b4a5a] to-[#1d2630] p-3 pt-8">
          <div className="text-center text-white/90 text-[40px] font-light leading-none mb-6">9:41</div>
          <div className="rounded-[14px] bg-white/90 text-[#111] p-3 shadow">
            <div className="flex items-center gap-2 text-[11px] text-[#555] mb-1"><span className="w-4 h-4 rounded bg-primary inline-flex items-center justify-center"><Bell size={10} className="text-on-primary" /></span>{shop} · {t('pv.now')}</div>
            <div className="flex gap-2">
              <div className="flex-1 min-w-0"><div className="font-semibold text-[13px] truncate">{title || t('f.title')}</div><div className="text-[12px] text-[#333] line-clamp-3">{body || '…'}</div></div>
              {d.image_url && <img src={mediaUrl(d.image_url)!} alt="" className="w-12 h-12 rounded object-cover" />}
            </div>
            {d.image_url && <img src={mediaUrl(d.image_url)!} alt="" className="mt-2 w-full aspect-[2/1] object-cover rounded" />}
          </div>
        </div>
      </PhoneFrame>
    </div>
  );
}

function History({ auto }: { auto: boolean }) {
  const t = useTranslations('notif');
  const toast = useToast();
  const confirm = useConfirm();
  const [page, setPage] = useState(0);
  const d = useData(async () => {
    let q = sb().from('notifications').select('*, customers(firm_name, owner_name), admins(name)', { count: 'exact' }).order('send_at', { ascending: false }).range(page * PAGE, page * PAGE + PAGE - 1);
    q = auto ? q.not('customer_id', 'is', null) : q.is('customer_id', null);
    const { data, error, count } = await q; if (error) throw error;
    return { rows: data as N[], count: count ?? 0 };
  }, [auto, page]);
  if (d.error) return <ErrorBox error={d.error} retry={d.reload} />;
  if (!d.data) return <Loading />;
  const cancel = async (n: N) => {
    if (!(await confirm({ title: t('cancelTitle'), text: n.title_en, danger: true, yes: t('cancelSend') }))) return;
    const { error } = await sb().from('notifications').update({ push_status: 'skipped' }).eq('id', n.id).eq('push_status', 'queued');
    if (error) return toast.error(error); toast.saved(); d.reload();
  };
  const status = (n: N) => (n.push_status === 'queued' && new Date(n.send_at).getTime() > Date.now() ? 'scheduled' : n.push_status);
  const tone: Record<string, string> = { sent: 'text-success', scheduled: 'text-info', queued: 'text-warning', failed: 'text-danger', skipped: 'text-muted' };
  return (
    <div>
      {auto && <p className="text-[14px] text-text2 mb-3">{t('autoNote')}</p>}
      {d.data.rows.length === 0 ? <p className="text-muted py-10 text-center">{t('noHistory')}</p> : (
        <div className="grid gap-2">
          {d.data.rows.map((n) => (
            <div key={n.id} className="flex flex-wrap items-center gap-3 rounded-card border border-line bg-surface p-3">
              {n.image_url ? <Thumb path={n.image_url} size={44} /> : <span className="w-11 h-11 rounded-sm bg-tile inline-flex items-center justify-center"><Bell size={18} className="text-muted" /></span>}
              <div className="flex-1 min-w-[220px]">
                <div className="font-semibold">{n.title_en}</div>
                <div className="text-[14px] text-text2 line-clamp-2">{n.body_en}</div>
                <div className="text-[13px] text-muted mt-0.5">
                  {dateTime(n.send_at)} · {n.customers ? (n.customers.firm_name || n.customers.owner_name) : t(`aud.${n.audience}`)}{n.audience_ids?.length ? ` (${n.audience_ids.length})` : ''} · {t(`type.${n.type}`)}{n.admins && ` · ${n.admins.name}`}
                </div>
              </div>
              <div className="text-right text-[14px]">
                <div className={cx('font-semibold', tone[status(n)])}>{t(`status.${status(n)}`)}</div>
                {n.push_status === 'sent' && <div className="text-text2 num">{t('sentOpened', { sent: num(n.sent_count), opened: num(n.opened_count) })}</div>}
              </div>
              {!auto && status(n) === 'scheduled' && <Button size="sm" variant="outline" onClick={() => cancel(n)}>{t('cancelSend')}</Button>}
            </div>))}
        </div>
      )}
      <Pager page={page} count={d.data.count} setPage={setPage} />
    </div>
  );
}
