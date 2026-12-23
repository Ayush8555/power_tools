'use client';
import { Suspense, useState } from 'react';
import { useSearchParams } from 'next/navigation';
import { useLocale, useTranslations } from 'next-intl';
import { useRouter } from 'next/navigation';
import { Eye, EyeOff } from 'lucide-react';
import { sb } from '@/lib/supabase/client';
import { Button, Field, Input, cx } from '@/components/ui';
import { locales, localeChips, type Locale } from '@/i18n/config';
import { errKey } from '@/lib/errors';
import { useShopName, wordmark } from '@/lib/shop';
import { safeNext } from '@/lib/safe-next';
import { InstallButton } from '@/components/pwa/install';
import { HandWrite } from '@/components/motion/hand';
import { Sparks } from '@/components/motion/workshop';
import { Cog, Drill, Hammer, Wrench } from 'lucide-react';

export default function LoginPage() {
  return <Suspense><Login /></Suspense>;
}

function Login() {
  const t = useTranslations();
  const mark = wordmark(useShopName());
  const locale = useLocale() as Locale;
  const router = useRouter();
  const sp = useSearchParams();
  const [email, setEmail] = useState('');
  const [pw, setPw] = useState('');
  const [show, setShow] = useState(false);
  const [busy, setBusy] = useState(false);
  const [err, setErr] = useState<string | null>(sp.get('denied') ? t('login.notAdmin') : null);
  const [sent, setSent] = useState(false);

  const submit = async (e: React.FormEvent) => {
    e.preventDefault();
    setBusy(true); setErr(null);
    const s = sb();
    const { data, error } = await s.auth.signInWithPassword({ email: email.trim(), password: pw });
    if (error) { setBusy(false); setErr(t(`err.${errKey(error).key}`)); return; }
    const { data: admin } = await s.from('admins').select('language, is_active').eq('auth_user_id', data.user.id).maybeSingle();
    if (!admin || !admin.is_active) { await s.auth.signOut(); setBusy(false); setErr(t('login.notAdmin')); return; }
    document.cookie = `locale=${admin.language};path=/;max-age=31536000;samesite=lax`;
    window.location.href = safeNext(sp.get('next'));
  };
  const forgot = async () => {
    if (!email.trim()) { setErr(t('login.enterEmailFirst')); return; }
    setBusy(true);
    await sb().auth.resetPasswordForEmail(email.trim(), { redirectTo: `${window.location.origin}/login/reset` });
    setBusy(false); setSent(true); setErr(null);
  };
  const setLang = (l: Locale) => { document.cookie = `locale=${l};path=/;max-age=31536000;samesite=lax`; router.refresh(); };

  return (
    <div className="min-h-dvh grid md:grid-cols-2">
      <div className="workshop relative overflow-hidden hidden md:flex flex-col justify-between text-[#F2E2C8] p-12">
        {/* the workshop: a warm glow, a turning gear with a drill in front, tools hanging around, sparks */}
        <div aria-hidden className="absolute inset-0 pointer-events-none">
          <div className="absolute left-1/2 top-[46%] -translate-x-1/2 -translate-y-1/2 w-[560px] h-[560px] rounded-full bg-[radial-gradient(circle,rgb(194_65_12/.42),transparent_62%)]" />
          <div className="absolute left-1/2 top-[46%] -translate-x-1/2 -translate-y-1/2 w-[330px] h-[330px]">
            <Cog className="spin-slow absolute inset-0 text-[#E8773F]/35" size={330} strokeWidth={1} />
            <Drill className="float absolute left-[22%] top-[24%] -rotate-12 text-[#F2E2C8]" size={170} strokeWidth={1.15} />
            <Wrench className="absolute -left-16 top-4 rotate-[-35deg] text-[#F2E2C8]/40" size={64} strokeWidth={1.2} />
            <Hammer className="absolute -right-14 bottom-2 rotate-[20deg] text-[#F2E2C8]/40" size={60} strokeWidth={1.2} />
            <Sparks />
          </div>
        </div>
        <div className="relative">
          <div className="h-display text-[56px] leading-none">{mark[0]}</div>
          <div className="flex items-center gap-3 mt-2">
            <span className="h-1.5 w-10 bg-accent-strong rounded" />
            <span className="tracking-[.25em] font-semibold opacity-85">{mark[1]}</span>
          </div>
        </div>
        <div className="relative">
          <HandWrite text={t('login.welcome')} delay={250} className="text-[54px] text-[#F5C27A]" />
          <p className="text-[18px] max-w-sm opacity-85 mt-3">{t('login.tagline')}</p>
        </div>
      </div>
      <div className="flex flex-col p-6 md:p-12">
        <div className="flex justify-end gap-1">
          {locales.map((l) => (
            <button key={l} onClick={() => setLang(l)} className={cx('h-10 min-w-11 px-3 rounded-chip text-sm font-semibold', l === locale ? 'bg-primary text-on-primary' : 'bg-surface text-text2 border border-line')}>{localeChips[l]}</button>
          ))}
        </div>
        <div className="flex-1 flex items-center">
          <form onSubmit={submit} className="w-full max-w-sm mx-auto grid gap-4">
            <div className="md:hidden mb-2">
              <div className="h-display text-[40px] leading-none">{mark[0]}</div>
              <div className="text-[12px] tracking-[.25em] font-semibold text-muted mt-1">{mark[1]}</div>
              <HandWrite text={t('login.welcome')} delay={200} className="text-[34px] text-accent mt-3" />
            </div>
            <h1 className="h-display text-[30px]">{t('login.title')}</h1>
            <Field label={t('login.email')} required>
              <Input type="email" autoComplete="username" required value={email} onChange={(e) => setEmail(e.target.value)} autoFocus />
            </Field>
            <Field label={t('login.password')} required>
              <div className="relative">
                <Input type={show ? 'text' : 'password'} autoComplete="current-password" required value={pw} onChange={(e) => setPw(e.target.value)} className="pr-12" />
                <button type="button" onClick={() => setShow(!show)} aria-label={t('login.showPassword')} className="absolute right-0 top-0 w-11 h-11 inline-flex items-center justify-center text-muted">
                  {show ? <EyeOff size={18} /> : <Eye size={18} />}
                </button>
              </div>
            </Field>
            {err && <p className="text-danger font-medium">{err}</p>}
            {sent && <p className="text-success font-medium">{t('login.resetSent')}</p>}
            <Button type="submit" busy={busy} className="w-full">{t('login.signIn')}</Button>
            <button type="button" onClick={forgot} className="text-accent font-semibold h-11">{t('login.forgot')}</button>
            <InstallButton className="mt-2" />
          </form>
        </div>
      </div>
    </div>
  );
}
