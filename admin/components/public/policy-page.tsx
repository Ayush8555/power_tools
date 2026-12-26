import { getTranslations } from 'next-intl/server';
import { PublicShell } from './public-shell';
import { publicLocale, publicSettings, textFor } from '@/lib/public';
import { DEFAULT_SHOP } from '@/lib/shop-name';
import { POLICY_FALLBACK } from '@/lib/policy-fallback';

export async function PolicyPage({ kind, path, lang }: { kind: 'privacy_policy' | 'terms'; path: string; lang?: string }) {
  const locale = await publicLocale(lang);
  const t = await getTranslations({ locale, namespace: 'pub' });
  const s = await publicSettings();
  const shop = (s.shop_name as string) || DEFAULT_SHOP;
  // the panel's text; the built-in copy if it is empty or the database is down, so the page is never blank
  const text = textFor(s[kind], locale) || textFor(POLICY_FALLBACK[kind], locale);
  return (
    <PublicShell shop={shop} locale={locale} path={path}>
      <h1 className="h-display text-[30px] mb-6" lang={locale === 'hi-Latn' ? 'en' : locale}>{t(kind)}</h1>
      {text ? <div className="grid gap-4 text-[16px] leading-relaxed" lang={locale === 'hi-Latn' ? 'en' : locale}>{text.split(/\n{2,}/).map((p, i) => <p key={i} className="whitespace-pre-line">{p}</p>)}</div>
        : <p className="text-text2">{t('notYet')}</p>}
      <footer className="mt-10 pt-5 border-t border-line text-[14px] text-text2 grid gap-1">
        <span>{shop}{s.address ? ` · ${s.address as string}` : ''}</span>
        {s.support_phone ? <span>{t('contact')}: <a href={`tel:${String(s.support_phone).replace(/[^\d+]/g, '')}`} className="text-accent">{s.support_phone as string}</a></span> : null}
        {s.support_email ? <span>{t('email')}: <a href={`mailto:${String(s.support_email)}`} className="text-accent">{s.support_email as string}</a></span> : null}
        <a href="/delete-account" className="text-accent">{t('deleteLink')}</a>
      </footer>
    </PublicShell>
  );
}
