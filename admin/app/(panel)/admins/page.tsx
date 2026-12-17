'use client';
import { useState } from 'react';
import { useTranslations } from 'next-intl';
import { KeyRound, Plus } from 'lucide-react';
import { sb } from '@/lib/supabase/client';
import { must, useData } from '@/lib/use-data';
import { dateTime } from '@/lib/format';
import { localeNames } from '@/i18n/config';
import { useMe } from '@/components/admin-context';
import { useToast } from '@/components/toast';
import { useConfirm } from '@/components/confirm';
import { Button, CopyText, Dialog, ErrorBox, Field, Input, Loading, PageHeader, Select, Switch, cx } from '@/components/ui';
import { createAdmin, resetAdminPassword } from './actions';

type Admin = { id: string; auth_user_id: string; name: string; email: string | null; role: 'owner' | 'manager' | 'dispatch'; language: string; is_active: boolean; created_at: string };
const ROLES = ['owner', 'manager', 'dispatch'] as const;

export default function AdminsPage() {
  const t = useTranslations('adm');
  const me = useMe();
  const toast = useToast();
  const confirm = useConfirm();
  const [add, setAdd] = useState(false);
  const [pw, setPw] = useState<{ email: string; password: string } | null>(null);
  const d = useData(() => must<Admin[]>(sb().from('admins').select('*').order('is_active', { ascending: false }).order('role').order('name')), []);
  if (me.role !== 'owner') return <ErrorBox error={{ message: 'not_allowed' }} />;
  if (d.error) return <ErrorBox error={d.error} retry={d.reload} />;
  if (!d.data) return <Loading />;
  const update = async (a: Admin, patch: Partial<Admin>, ask?: { title: string; text: string; danger?: boolean }) => {
    if (ask && !(await confirm({ ...ask, yes: t('yes') }))) return;
    const { error } = await sb().from('admins').update(patch).eq('id', a.id);
    if (error) return toast.error(error);
    d.setData(d.data!.map((x) => (x.id === a.id ? { ...x, ...patch } : x))); toast.saved();
  };
  const reset = async (a: Admin) => {
    if (!(await confirm({ title: t('resetTitle', { name: a.name }), text: t('resetText'), yes: t('reset') }))) return;
    const r = await resetAdminPassword(a.id);
    if (!r.ok) return toast.error({ message: r.error });
    setPw({ email: a.email ?? a.name, password: r.password });
  };
  return (
    <div>
      <PageHeader title={t('title')} sub={t('sub')} action={<Button icon={<Plus size={18} />} onClick={() => setAdd(true)}>{t('add')}</Button>} />
      <div className="grid md:grid-cols-3 gap-3 mb-5">
        {ROLES.map((r) => <div key={r} className="rounded-card bg-surface2 p-3"><div className="font-semibold">{t(`role.${r}`)}</div><div className="text-[14px] text-text2">{t(`roleHint.${r}`)}</div></div>)}
      </div>
      <div className="grid gap-2">
        {d.data.map((a) => {
          const self = a.id === me.id;
          return (
            <div key={a.id} className={cx('flex flex-wrap items-center gap-3 rounded-card border border-line bg-surface p-3', !a.is_active && 'opacity-60')}>
              <span className="w-11 h-11 rounded-full bg-primary text-on-primary font-bold inline-flex items-center justify-center shrink-0">{a.name.slice(0, 1).toUpperCase()}</span>
              <div className="flex-1 min-w-[200px]">
                <div className="font-semibold">{a.name}{self && <span className="text-[13px] text-accent"> · {t('you')}</span>}{!a.is_active && <span className="text-[13px] text-danger"> · {t('off')}</span>}</div>
                <div className="text-[14px] text-text2">{a.email}</div>
                <div className="text-[12px] text-muted">{t('added', { at: dateTime(a.created_at) })}</div>
              </div>
              <Field label={t('roleLabel')} className="w-40">
                <Select value={a.role} disabled={self} onChange={(e) => update(a, { role: e.target.value as Admin['role'] }, { title: t('roleTitle', { name: a.name, role: t(`role.${e.target.value}`) }), text: t(`roleHint.${e.target.value}`) })}>
                  {ROLES.map((r) => <option key={r} value={r}>{t(`role.${r}`)}</option>)}
                </Select>
              </Field>
              <Field label={t('language')} className="w-36">
                <Select value={a.language} onChange={(e) => update(a, { language: e.target.value })}>{Object.entries(localeNames).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</Select>
              </Field>
              <Button size="sm" variant="ghost" icon={<KeyRound size={16} />} onClick={() => reset(a)} disabled={self}>{t('reset')}</Button>
              <Switch checked={a.is_active} disabled={self} label={<span className="sr-only">{t('active')}</span>}
                onChange={(v) => update(a, { is_active: v }, v ? undefined : { title: t('offTitle', { name: a.name }), text: t('offText'), danger: true })} />
            </div>);
        })}
      </div>
      {add && <AddDialog onClose={() => setAdd(false)} onDone={(email, password) => { setAdd(false); setPw({ email, password }); d.reload(); }} />}
      {pw && (
        <Dialog open onClose={() => setPw(null)} title={t('pwTitle')} footer={<Button onClick={() => setPw(null)}>{t('done')}</Button>}>
          <div className="grid gap-3">
            <p>{t('pwText')}</p>
            <div className="rounded-card bg-surface2 p-3 grid gap-1">
              <div className="text-[13px] text-muted">{t('email')}</div><div className="font-semibold">{pw.email}</div>
              <div className="text-[13px] text-muted mt-2">{t('tempPassword')}</div>
              <div className="flex items-center gap-2"><span className="code text-[20px] font-bold tracking-wider">{pw.password}</span><CopyText text={pw.password} /></div>
            </div>
            <p className="text-[14px] text-warning">{t('pwOnce')}</p>
          </div>
        </Dialog>
      )}
    </div>
  );
}

function AddDialog({ onClose, onDone }: { onClose: () => void; onDone: (email: string, password: string) => void }) {
  const t = useTranslations('adm');
  const te = useTranslations('err');
  const [f, setF] = useState({ name: '', email: '', role: 'manager', language: 'en' });
  const [err, setErr] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const go = async () => {
    setBusy(true); setErr(null);
    const r = await createAdmin(f);
    setBusy(false);
    if (!r.ok) return setErr(te.has(r.error) ? te(r.error) : r.error);
    onDone(f.email.trim().toLowerCase(), r.password);
  };
  return (
    <Dialog open onClose={onClose} title={t('add')} footer={<>{err && <span className="text-danger text-[14px] mr-auto">{err}</span>}<Button variant="outline" onClick={onClose}>{t('cancel')}</Button><Button busy={busy} onClick={go}>{t('create')}</Button></>}>
      <div className="grid gap-3">
        <Field label={t('name')} required><Input value={f.name} onChange={(e) => setF({ ...f, name: e.target.value })} autoFocus /></Field>
        <Field label={t('email')} required><Input type="email" value={f.email} onChange={(e) => setF({ ...f, email: e.target.value })} /></Field>
        <div className="grid grid-cols-2 gap-3">
          <Field label={t('roleLabel')}><Select value={f.role} onChange={(e) => setF({ ...f, role: e.target.value })}>{ROLES.map((r) => <option key={r} value={r}>{t(`role.${r}`)}</option>)}</Select></Field>
          <Field label={t('language')}><Select value={f.language} onChange={(e) => setF({ ...f, language: e.target.value })}>{Object.entries(localeNames).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</Select></Field>
        </div>
        <p className="text-[14px] text-text2">{t(`roleHint.${f.role}`)}</p>
        <p className="text-[13px] text-muted">{t('addNote')}</p>
      </div>
    </Dialog>
  );
}
