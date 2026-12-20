'use client';
import { useEffect, useState } from 'react';
import { useTranslations } from 'next-intl';
import { sb } from '@/lib/supabase/client';
import { Button, Field, Input } from '@/components/ui';
import { passwordOk } from '@/lib/password';

/** Reset link from the email lands here: exchange the code, then set a new password. */
export default function ResetPage() {
  const t = useTranslations();
  const [ready, setReady] = useState(false);
  const [p1, setP1] = useState(''); const [p2, setP2] = useState('');
  const [busy, setBusy] = useState(false); const [err, setErr] = useState<string | null>(null);
  useEffect(() => {
    const code = new URLSearchParams(window.location.search).get('code');
    (code ? sb().auth.exchangeCodeForSession(code) : sb().auth.getSession())
      .then(({ error }) => { if (error) setErr(t('login.linkExpired')); else setReady(true); });
  }, [t]);
  const save = async () => {
    setBusy(true);
    const { error } = await sb().auth.updateUser({ password: p1 });
    setBusy(false);
    if (error) setErr(error.message); else window.location.href = '/';
  };
  return (
    <div className="min-h-dvh flex items-center justify-center p-6">
      <div className="w-full max-w-sm grid gap-4">
        <h1 className="h-display text-[30px]">{t('profile.changePassword')}</h1>
        {err && <p className="text-danger font-medium">{err}</p>}
        {ready && <>
          <Field label={t('profile.newPassword')} required hint={t('profile.pwHint')}><Input type="password" autoComplete="new-password" value={p1} onChange={(e) => setP1(e.target.value)} /></Field>
          <Field label={t('profile.repeatPassword')} required error={p2 && p1 !== p2 ? t('profile.pwMismatch') : null}><Input type="password" autoComplete="new-password" value={p2} onChange={(e) => setP2(e.target.value)} /></Field>
          <Button busy={busy} disabled={!passwordOk(p1) || p1 !== p2} onClick={save}>{t('common.save')}</Button>
        </>}
      </div>
    </div>
  );
}
