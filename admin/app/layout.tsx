import type { Metadata, Viewport } from 'next';
import { cookies } from 'next/headers';
import { NextIntlClientProvider } from 'next-intl';
import { getLocale, getMessages } from 'next-intl/server';
import { publicSettings } from '@/lib/public';
import { DEFAULT_SHOP } from '@/lib/shop-name';
import { PwaSetup } from '@/components/pwa/install';
import './globals.css';

export async function generateMetadata(): Promise<Metadata> {
  const shop = String((await publicSettings().catch(() => ({} as Record<string, unknown>))).shop_name ?? '').trim() || DEFAULT_SHOP;
  return {
    title: { default: `${shop} — Admin`, template: `%s · ${shop}` },
    robots: { index: false, follow: false },
    icons: { icon: '/icon.png', apple: '/apple-touch-icon.png' },
    appleWebApp: { capable: true, title: 'Madina Admin', statusBarStyle: 'black-translucent' },
  };
}
export const viewport: Viewport = { width: 'device-width', initialScale: 1, themeColor: '#1B1712' };

export default async function RootLayout({ children }: { children: React.ReactNode }) {
  const locale = await getLocale();
  const theme = (await cookies()).get('theme')?.value === 'dark' ? 'dark' : 'light';
  return (
    <html lang={locale} data-theme={theme}>
      <body>
        <NextIntlClientProvider locale={locale} messages={await getMessages()} timeZone="Asia/Kolkata">
          <PwaSetup />
          {children}
        </NextIntlClientProvider>
      </body>
    </html>
  );
}
