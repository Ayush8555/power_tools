'use client';
import { useEffect, useState } from 'react';
import { sb } from '@/lib/supabase/client';
import { passwordOk } from '@/lib/password';
import { Button, Card, Field, Input } from '@/components/ui';

type Info = { firm: string; name: string; email: string } | null;

/**
 * The invite email's link signs the invited person in here (tokens in the URL hash). Nothing is linked until they
 * set a password and tap "Join": accept_staff_invite() then makes them staff of the firm that invited them.
 * Someone who does not want to join just leaves; the invite expires after 7 days.
 */
export function StaffInviteForm({ l }: { l: Record<string, string> }) {
  const [step, setStep] = useState<'loading' | 'invalid' | 'form' | 'done' | 'declined'>('loading');
  const [info, setInfo] = useState<Info>(null);
  const [pw, setPw] = useState(''); const [pw2, setPw2] = useState('');
  const [err, setErr] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    (async () => {
      const h = new URLSearchParams(window.location.hash.replace(/^#/, ''));
      const at = h.get('access_token'); const rt = h.get('refresh_token');
      if (at && rt) {
        await sb().auth.signOut({ scope: 'local' }).catch(() => {});
        const { error } = await sb().auth.setSession({ access_token: at, refresh_token: rt });
        window.history.replaceState(null, '', window.location.pathname + window.location.search);
        if (error) return setStep('invalid');
      }
      const { data, error } = await sb().rpc('staff_invite_info');
      if (error || !data) return setStep('invalid');
      setInfo(data as Info); setStep('form');
    })().catch(() => setStep('invalid'));
  }, []);

  const join = async () => {
    setErr(null);
    if (!passwordOk(pw)) return setErr(l.pwRule);
    if (pw !== pw2) return setErr(l.pwMismatch);
    setBusy(true);
    const u = await sb().auth.updateUser({ password: pw });
    const a = u.error ? u : await sb().rpc('accept_staff_invite');
    await sb().auth.signOut({ scope: 'local' }).catch(() => {});
    setBusy(false);
    if (a.error) return setErr(l.failed);
    setStep('done');
  };
  const decline = async () => { await sb().auth.signOut({ scope: 'local' }).catch(() => {}); setStep('declined'); };

  if (step === 'loading') return <p className="text-muted">{l.loading}</p>;
  if (step === 'invalid') return <Card><p data-testid="invite-invalid">{l.invalid}</p></Card>;
  if (step === 'declined') return <Card><p>{l.declined}</p></Card>;
  if (step === 'done') return (
    <Card><h2 className="font-bold text-[18px] mb-2">{l.doneTitle}</h2>
      <p data-testid="invite-done">{l.doneText.replace('{firm}', info?.firm ?? '').replace('{email}', info?.email ?? '')}</p></Card>
  );
  return (
    <Card>
      <p className="mb-4" data-testid="invite-firm">{l.joinText.replace('{firm}', info?.firm ?? '').replace('{name}', info?.name ?? '')}</p>
      <div className="grid gap-3 max-w-sm">
        <Field label={l.password}><Input type="password" autoComplete="new-password" value={pw} onChange={(e) => setPw(e.target.value)} /></Field>
        <Field label={l.confirm}><Input type="password" autoComplete="new-password" value={pw2} onChange={(e) => setPw2(e.target.value)} /></Field>
        <p className="text-[13px] text-muted">{l.pwRule}</p>
        {err && <p className="text-danger text-[14px]" role="alert">{err}</p>}
        <div className="flex gap-2 flex-wrap">
          <Button onClick={join} disabled={busy}>{l.join}</Button>
          <Button variant="ghost" onClick={decline} disabled={busy}>{l.decline}</Button>
        </div>
      </div>
    </Card>
  );
}
