'use client';
import { useState } from 'react';
import { sb } from '@/lib/supabase/client';
import { Button, Card, Field, Input } from '@/components/ui';

export function DeleteAccountForm({ l }: { l: Record<string, string> }) {
  const [email, setEmail] = useState(''); const [pw, setPw] = useState('');
  const [step, setStep] = useState<'login' | 'confirm' | 'done' | 'sent'>('login');
  const [err, setErr] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [email2, setEmail2] = useState('');
  const signIn = async () => {
    setBusy(true); setErr(null);
    const { error } = await sb().auth.signInWithPassword({ email: email.trim().toLowerCase(), password: pw });
    setBusy(false);
    if (error) return setErr(l.badLogin);
    setStep('confirm');
  };
  const confirmDelete = async () => {
    setBusy(true); setErr(null);
    const { error } = await sb().rpc('request_account_deletion');
    await sb().auth.signOut();
    setBusy(false);
    if (error) { setStep('login'); return setErr(l.failed); }
    setStep('done');
  };
  const cancel = async () => { await sb().auth.signOut(); setStep('login'); setPw(''); };
  const webRequest = async () => {
    setBusy(true); setErr(null);
    const { error } = await sb().rpc('web_deletion_request', { p_email: email2 });
    setBusy(false);
    if (error) return setErr(l.failed);
    setStep('sent');
  };
  if (step === 'done' || step === 'sent') return <Card bare><div className="p-5"><h2 className="font-bold text-[18px] mb-1">{l.doneTitle}</h2><p className="text-text2">{step === 'done' ? l.doneText : l.sentText}</p></div></Card>;
  if (step === 'confirm') return (
    <Card bare><div className="p-5 grid gap-3">
      <h2 className="font-bold text-[18px]">{l.confirmTitle}</h2><p className="text-text2">{l.confirmText}</p>
      {err && <p className="text-danger">{err}</p>}
      <div className="flex gap-2"><Button variant="outline" onClick={cancel}>{l.cancel}</Button><Button variant="danger" busy={busy} onClick={confirmDelete}>{l.confirmBtn}</Button></div>
    </div></Card>
  );
  return (
    <div className="grid gap-5">
      <Card bare><form className="p-5 grid gap-3" onSubmit={(e) => { e.preventDefault(); signIn(); }}>
        <h2 className="font-bold text-[18px]">{l.signInTitle}</h2><p className="text-text2 text-[15px]">{l.signInText}</p>
        <Field label={l.email} required><Input type="email" autoComplete="email" value={email} onChange={(e) => setEmail(e.target.value)} /></Field>
        <Field label={l.password} required><Input type="password" autoComplete="current-password" value={pw} onChange={(e) => setPw(e.target.value)} /></Field>
        {err && <p className="text-danger">{err}</p>}
        <div><Button type="submit" busy={busy} disabled={!email || !pw}>{l.signIn}</Button></div>
      </form></Card>
      <Card bare><form className="p-5 grid gap-3" onSubmit={(e) => { e.preventDefault(); webRequest(); }}>
        <h2 className="font-bold text-[18px]">{l.noLoginTitle}</h2><p className="text-text2 text-[15px]">{l.noLoginText}</p>
        <Field label={l.email} required><Input type="email" value={email2} onChange={(e) => setEmail2(e.target.value)} /></Field>
        <div><Button type="submit" variant="outline" busy={busy} disabled={!/^\S+@\S+\.\S+$/.test(email2)}>{l.send}</Button></div>
      </form></Card>
    </div>
  );
}
