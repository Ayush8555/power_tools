import type { Metadata } from 'next';
import { getTranslations } from 'next-intl/server';
import { PublicShell } from '@/components/public/public-shell';
import { publicLocale, publicSettings } from '@/lib/public';
import { DeleteAccountForm } from './form';
import { DEFAULT_SHOP } from '@/lib/shop-name';

export const metadata: Metadata = { title: 'Delete account', robots: { index: true, follow: true } };
export default async function DeleteAccount({ searchParams }: { searchParams: Promise<{ lang?: string }> }) {
  const locale = await publicLocale((await searchParams).lang);
  const t = await getTranslations({ locale, namespace: 'pub' });
  const s = await publicSettings();
  const shop = (s.shop_name as string) || DEFAULT_SHOP;
  const labels = Object.fromEntries(['signInTitle', 'signInText', 'email', 'password', 'signIn', 'confirmTitle', 'confirmText', 'confirmBtn', 'doneTitle', 'doneText',
    'noLoginTitle', 'noLoginText', 'send', 'sentText', 'badLogin', 'failed', 'cancel',
    'sendCode', 'codeSent', 'code', 'badCode', 'noEmailTitle', 'noEmailText', 'tooMany'].map((k) => [k, t(`del.${k}`)]));
  return (
    <PublicShell shop={shop} locale={locale} path="/delete-account">
      <h1 className="h-display text-[30px] mb-3">{t('del.title')}</h1>
      <p className="text-text2 mb-2">{t('del.intro', { shop })}</p>
      <ul className="list-disc pl-5 text-[15px] text-text2 mb-6 grid gap-1">
        <li>{t('del.removed')}</li><li>{t('del.kept')}</li><li>{t('del.time')}</li>
      </ul>
      <DeleteAccountForm l={labels} />
    </PublicShell>
  );
}
