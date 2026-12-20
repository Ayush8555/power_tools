import type { Metadata } from 'next';
import { getTranslations } from 'next-intl/server';
import { PublicShell } from '@/components/public/public-shell';
import { publicLocale, publicSettings } from '@/lib/public';
import { StaffInviteForm } from './form';
import { DEFAULT_SHOP } from '@/lib/shop-name';

export const metadata: Metadata = { title: 'Staff invite', robots: { index: false, follow: false } };
/** Where the staff invite email's link lands: set a password, see which firm invited you, and join it (0022, D2). */
export default async function StaffInvite({ searchParams }: { searchParams: Promise<{ lang?: string }> }) {
  const locale = await publicLocale((await searchParams).lang);
  const t = await getTranslations({ locale, namespace: 'pub' });
  const s = await publicSettings();
  const shop = (s.shop_name as string) || DEFAULT_SHOP;
  const labels = Object.fromEntries(['title', 'loading', 'invalid', 'joinText', 'password', 'confirm', 'pwRule', 'pwMismatch', 'join', 'decline',
    'doneTitle', 'doneText', 'declined', 'failed'].map((k) => [k, t(`inv.${k}`, { firm: '{firm}', name: '{name}', email: '{email}' })]));
  return (
    <PublicShell shop={shop} locale={locale} path="/staff-invite">
      <h1 className="h-display text-[30px] mb-3">{t('inv.title')}</h1>
      <StaffInviteForm l={labels} />
    </PublicShell>
  );
}
