'use client';
import { useState } from 'react';
import { sb } from '@/lib/supabase/client';
import { Button, Card, Field, Input } from '@/components/ui';

/**
 * Account deletion from the website (Play Store "delete account" link).
 * 1. Sign in with the password, or 2. prove the email with a 6-digit code: both send a verified request.
 * 3. Only if the person cannot open the email either, an unverified request is sent: the shop calls the
 *    account's mobile number before deleting anything (the database refuses to complete it until then).
 */
export function DeleteAccountForm({ l }: { l: Record<string, string> }) {
  const [email, setEmail] = useState(''); const [pw, setPw] = useState('');
  const [step, setStep] = useState<'login' | 'confirm' | 'done' | 'sent'>('login');
  const [err, setErr] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [email2, setEmail2] = useState('');
  const [codeSent, setCodeSent] = useState(false);
  const [code, setCode] = useState('');
  const [err2, setErr2] = useState<string | null>(null);
  const em2 = email2.trim().toLowerCase();
  const emailOk = /^\S+@\S+\.\S+$/.test(em2);
  const tooMany = (e: { message?: string; status?: number } | null) => !!e && (e.status === 429 || /too_many_requests|rate limit/i.test(e.message ?? ''));
  const signIn = async () => {
    setBusy(true); setErr(null);
    const { error } = await sb().auth.signInWithPassword({ email: email.trim().toLowerCase(), password: pw });
    setBusy(false);
    if (error) return setErr(tooMany(error) ? l.tooMany : l.badLogin);
    setStep('confirm');
  };
  const sendCode = async () => {
    setBusy(true); setErr2(null);
    // The recovery email carries a 6-digit code; the answer is the same whether or not the email has an account.
    const { error } = await sb().auth.resetPasswordForEmail(em2);
    setBusy(false);
    if (error) return setErr2(tooMany(error) ? l.tooMany : l.failed);
    setCodeSent(true);
  };
  const verifyCode = async () => {
    setBusy(true); setErr2(null);
    const { error } = await sb().auth.verifyOtp({ email: em2, token: code.trim(), type: 'recovery' });
    setBusy(false);
    if (error) return setErr2(tooMany(error) ? l.tooMany : l.badCode);
    setStep('confirm');
  };
  const confirmDelete = async () => {
    setBusy(true); setErr(null);
    const { error } = await sb().rpc('request_account_deletion', { p_source: 'web' });
    await sb().auth.signOut();
    setBusy(false);
    if (error) { setStep('login'); return setErr(l.failed); }
    setStep('done');
  };
  const cancel = async () => { await sb().auth.signOut(); setStep('login'); setPw(''); setCode(''); };
  const webRequest = async () => {
    setBusy(true); setErr2(null);
    const { error } = await sb().rpc('web_deletion_request', { p_email: em2 });
    setBusy(false);
    if (error) return setErr2(tooMany(error) ? l.tooMany : l.failed);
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
      <Card bare><div className="p-5 grid gap-3">
        <form className="grid gap-3" onSubmit={(e) => { e.preventDefault(); if (codeSent) verifyCode(); else sendCode(); }}>
          <h2 className="font-bold text-[18px]">{l.noLoginTitle}</h2><p className="text-text2 text-[15px]">{l.noLoginText}</p>
          <Field label={l.email} required><Input type="email" autoComplete="email" value={email2} onChange={(e) => { setEmail2(e.target.value); setCodeSent(false); setCode(''); }} /></Field>
          {codeSent && <>
            <p className="text-text2 text-[15px]" role="status">{l.codeSent}</p>
            <Field label={l.code} required><Input inputMode="numeric" autoComplete="one-time-code" maxLength={6} value={code} onChange={(e) => setCode(e.target.value.replace(/\D/g, ''))} /></Field>
          </>}
          {err2 && <p className="text-danger">{err2}</p>}
          <div>{codeSent
            ? <Button type="submit" busy={busy} disabled={code.length !== 6}>{l.signIn}</Button>
            : <Button type="submit" variant="outline" busy={busy} disabled={!emailOk}>{l.sendCode}</Button>}</div>
        </form>
        {codeSent && (
          <div className="border-t border-line pt-3 grid gap-2">
            <h3 className="font-semibold">{l.noEmailTitle}</h3><p className="text-text2 text-[14px]">{l.noEmailText}</p>
            <div><Button variant="outline" busy={busy} disabled={!emailOk} onClick={webRequest}>{l.send}</Button></div>
          </div>)}
      </div></Card>
    </div>
  );
}
