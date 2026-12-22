'use client';
import { use, useEffect, useState } from 'react';
import Link from 'next/link';
import { useRouter } from 'next/navigation';
import { useTranslations } from 'next-intl';
import { X } from 'lucide-react';
import { sb, mediaUrl } from '@/lib/supabase/client';
import { dateTime } from '@/lib/format';
import { useToast } from '@/components/toast';
import { useConfirm } from '@/components/confirm';
import { Button, Card, Field, Input, Loading, PageHeader, Select, Switch, cx } from '@/components/ui';
import { ImageInput } from '@/components/image-input';
import { AudiencePicker, LangFields, LinkPicker, PhoneFrame, audienceOk, fromLocal, linkOk, textIn, toLocal, type Lang } from '@/components/compose';
import { reminderState, type Reminder } from '@/lib/reminders';

const blank: Partial<Reminder> = { link_type: 'none', audience: 'all', audience_ids: [], show_mode: 'once', priority: 2, also_push: false, status: 'draft' };

export default function ReminderEdit({ params }: { params: Promise<{ id: string }> }) {
  const { id } = use(params);
  const isNew = id === 'new';
  const t = useTranslations('rem');
  const router = useRouter();
  const toast = useToast();
  const confirm = useConfirm();
  const [r, setR] = useState<Partial<Reminder> | null>(isNew ? { ...blank, starts_at: new Date().toISOString() } : null);
  const [lang, setLang] = useState<Lang>('en');
  const [busy, setBusy] = useState<string | null>(null);
  const [errs, setErrs] = useState<Record<string, string>>({});
  useEffect(() => {
    if (isNew) return;
    sb().from('reminders').select('*').eq('id', id).single().then(({ data, error }) => (error ? toast.error(error) : setR(data)));
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [id]);
  if (!r) return <Loading />;
  const set = (p: Partial<Reminder>) => setR((x) => ({ ...x, ...p }));
  const state = isNew ? 'draft' : reminderState(r as Reminder);

  const check = () => {
    const e: Record<string, string> = {};
    if (!r.title_en?.trim()) e.title = t('v.title');
    if (!r.message_en?.trim()) e.message = t('v.message');
    if (r.link_type !== 'none' && !linkOk(r.link_type!, r.link_value ?? null)) e.link = t('v.link');
    if (r.link_type !== 'none' && !r.button_text_en?.trim()) e.button = t('v.button');
    if (!audienceOk(r.audience!, r.audience_ids ?? [])) e.audience = t('v.audience');
    if (!r.starts_at) e.start = t('v.start');
    if (r.ends_at && r.starts_at && r.ends_at <= r.starts_at) e.end = t('v.end');
    setErrs(e); return Object.keys(e).length === 0;
  };
  const save = async (status: Reminder['status']) => {
    if (!check()) return toast.info(t('v.fix'));
    if (status === 'published' && !(await confirm({ title: t('publishTitle'), text: r.also_push ? t('publishTextPush') : t('publishText'), yes: t('publish') }))) return;
    setBusy(status);
    const n = (k: keyof Reminder) => ((r[k] as string | null | undefined)?.trim() || null);
    const v = {
      title_en: r.title_en!.trim(), title_hi: n('title_hi'), title_te: n('title_te'), title_hil: n('title_hil'),
      message_en: r.message_en!.trim(), message_hi: n('message_hi'), message_te: n('message_te'), message_hil: n('message_hil'),
      button_text_en: r.link_type === 'none' ? null : n('button_text_en'), button_text_hi: r.link_type === 'none' ? null : n('button_text_hi'),
      button_text_te: r.link_type === 'none' ? null : n('button_text_te'), button_text_hil: r.link_type === 'none' ? null : n('button_text_hil'),
      image_url: r.image_url ?? null, link_type: r.link_type, link_value: r.link_type === 'none' ? null : r.link_value?.trim() ?? null,
      audience: r.audience, audience_ids: r.audience === 'price_category' || r.audience === 'customers' ? r.audience_ids : [],
      show_mode: r.show_mode, starts_at: r.starts_at, ends_at: r.ends_at ?? null, priority: r.priority, also_push: r.also_push, status,
    };
    const res = isNew ? await sb().from('reminders').insert(v).select('id').single() : await sb().from('reminders').update(v).eq('id', id).select('id').single();
    setBusy(null);
    if (res.error) return toast.error(res.error);
    (status === 'published' ? toast.party : toast.saved)(status === 'published' ? t('published') : status === 'draft' ? t('draftSaved') : t('stopped'));
    if (isNew) router.replace(`/reminders/${res.data.id}`); else setR({ ...r, ...v } as Reminder);
  };
  const stop = async () => {
    if (!(await confirm({ title: t('stopTitle'), text: t('stopText'), danger: true, yes: t('stop') }))) return;
    setBusy('stopped');
    const { error } = await sb().from('reminders').update({ status: 'stopped' }).eq('id', id);
    setBusy(null); if (error) return toast.error(error); set({ status: 'stopped' }); toast.saved(t('stopped'));
  };
  const remove = async () => {
    if (!(await confirm({ title: t('deleteTitle'), text: t('deleteText'), danger: true, yes: t('delete') }))) return;
    const { error } = await sb().from('reminders').update({ is_active: false, status: 'stopped' }).eq('id', id);
    if (error) return toast.error(error); toast.saved(); router.push('/reminders');
  };

  const btn = textIn(r, 'button_text', lang);
  return (
    <div className="pb-44 md:pb-24">
      <Link href="/reminders" className="text-accent font-semibold text-sm">← {t('title')}</Link>
      <PageHeader title={isNew ? t('add') : r.title_en} sub={!isNew && <span>{t(`state.${state}`)}{r.pushed_at && ` · ${t('pushedAt', { at: dateTime(r.pushed_at) })}`}</span>}
        action={!isNew && <Button variant="ghost" className="text-danger" onClick={remove}>{t('delete')}</Button>} />
      <div className="grid xl:grid-cols-[1fr_340px] gap-6 items-start">
        <div className="grid gap-4">
          <Card bare title={t('sec.message')}><div className="grid gap-4 p-4 pt-2">
            <LangFields base="title" label={t('f.title')} required error={errs.title} value={r as Record<string, unknown>} onChange={(p) => set(p as Partial<Reminder>)} max={80} />
            <LangFields base="message" label={t('f.message')} required area error={errs.message} value={r as Record<string, unknown>} onChange={(p) => set(p as Partial<Reminder>)} max={1000} />
            <Field label={t('f.image')} hint={t('f.imageHint')}><ImageInput value={r.image_url ?? null} onChange={(p) => set({ image_url: p })} folder="reminders" aspect={16 / 9} max={1280} /></Field>
          </div></Card>
          <Card bare title={t('sec.button')}><div className="grid gap-4 p-4 pt-2">
            <LinkPicker type={r.link_type ?? 'none'} value={r.link_value ?? null} onChange={(lt, lv) => set({ link_type: lt, link_value: lv })} />
            {errs.link && <p className="text-danger text-[14px] -mt-2">{errs.link}</p>}
            {r.link_type !== 'none' && <LangFields base="button_text" label={t('f.button')} required error={errs.button} value={r as Record<string, unknown>} onChange={(p) => set(p as Partial<Reminder>)} max={24} />}
          </div></Card>
          <Card bare title={t('sec.who')}><div className="grid gap-4 p-4 pt-2">
            <AudiencePicker value={r.audience!} ids={r.audience_ids ?? []} onChange={(a, ids) => set({ audience: a, audience_ids: ids })} />
            {errs.audience && <p className="text-danger text-[14px]">{errs.audience}</p>}
            <div className="grid sm:grid-cols-2 gap-3">
              <Field label={t('f.start')} required error={errs.start}><Input type="datetime-local" value={toLocal(r.starts_at)} onChange={(e) => set({ starts_at: fromLocal(e.target.value) ?? undefined })} /></Field>
              <Field label={t('f.end')} error={errs.end} hint={t('f.endHint')}><Input type="datetime-local" value={toLocal(r.ends_at)} onChange={(e) => set({ ends_at: fromLocal(e.target.value) })} /></Field>
            </div>
            <Field label={t('f.mode')}>
              <div className="grid sm:grid-cols-3 gap-2">
                {(['once', 'every_open', 'daily'] as const).map((m) => (
                  <button key={m} type="button" onClick={() => set({ show_mode: m })}
                    className={cx('text-left rounded-card border p-3 min-h-11', r.show_mode === m ? 'border-primary ring-1 ring-primary bg-surface' : 'border-line bg-surface')}>
                    <span className="font-semibold block">{t(`mode.${m}`)}</span><span className="text-[13px] text-text2">{t(`modeHint.${m}`)}</span>
                  </button>))}
              </div>
            </Field>
            <div className="grid sm:grid-cols-2 gap-3 items-end">
              <Field label={t('f.priority')} hint={t('f.priorityHint')}>
                <Select value={r.priority} onChange={(e) => set({ priority: Number(e.target.value) })}>{[1, 2, 3].map((p) => <option key={p} value={p}>{t(`prioName.${p}`)}</option>)}</Select>
              </Field>
              <Switch checked={!!r.also_push} onChange={(v) => set({ also_push: v })} label={t('f.push')} disabled={!!r.pushed_at} />
            </div>
            {r.pushed_at && <p className="text-[13px] text-muted">{t('pushedAt', { at: dateTime(r.pushed_at) })}</p>}
          </div></Card>
        </div>
        <PhoneFrame lang={lang} onLang={setLang}>
          <div className="absolute inset-0 bg-bg"><div className="h-12 bg-primary" /><div className="p-3 grid gap-2">{[0, 1, 2].map((i) => <div key={i} className="h-24 rounded-card bg-surface border border-line" />)}</div></div>
          <div className="absolute inset-0 bg-black/55 flex items-center justify-center p-5">
            <div className="relative w-full bg-surface rounded-card overflow-hidden shadow-xl max-h-[480px] flex flex-col">
              <span className="absolute top-2 right-2 w-8 h-8 rounded-full bg-surface/90 border border-line flex items-center justify-center z-10"><X size={16} /></span>
              {r.image_url && <img src={mediaUrl(r.image_url)!} alt="" className="w-full aspect-video object-cover" />}
              <div className="p-4 overflow-auto">
                <div className="font-bold text-[16px] pr-8">{textIn(r, 'title', lang) || <span className="text-muted">{t('f.title')}</span>}</div>
                <p className="text-[13px] text-text2 mt-1 whitespace-pre-line">{textIn(r, 'message', lang) || '…'}</p>
              </div>
              {r.link_type !== 'none' && btn && <div className="p-3 pt-0"><div className="h-10 rounded-input bg-primary text-on-primary flex items-center justify-center font-semibold text-[14px]">{btn}</div></div>}
            </div>
          </div>
        </PhoneFrame>
      </div>
      <div className="fixed bottom-20 md:bottom-0 left-0 md:left-[248px] right-0 z-20 bg-surface/95 border-t border-line px-4 md:px-8 py-3 flex flex-wrap items-center gap-2 no-print">
        <span className="text-[14px] text-text2 mr-auto">{t('nowState', { s: t(`state.${state}`) })}</span>
        {(state === 'live' || state === 'scheduled') && <Button variant="danger" busy={busy === 'stopped'} onClick={stop}>{t('stop')}</Button>}
        {r.status !== 'published' && <Button variant="outline" busy={busy === 'draft'} onClick={() => save('draft')}>{t('saveDraft')}</Button>}
        <Button busy={busy === 'published'} onClick={() => save('published')}>{r.status === 'published' ? t('saveChanges') : t('publish')}</Button>
      </div>
    </div>
  );
}
