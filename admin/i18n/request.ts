import { getRequestConfig } from 'next-intl/server';
import { cookies } from 'next/headers';
import { locales, type Locale } from './config';

export default getRequestConfig(async () => {
  const c = (await cookies()).get('locale')?.value as Locale | undefined;
  const locale: Locale = c && (locales as readonly string[]).includes(c) ? c : 'en';
  return {
    locale,
    messages: (await import(`../messages/${locale}.json`)).default,
    timeZone: 'Asia/Kolkata',
  };
});
