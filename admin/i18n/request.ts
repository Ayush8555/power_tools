import { getRequestConfig } from 'next-intl/server';
import { cookies } from 'next/headers';
import { locales, type Locale } from './config';

const ok = (l?: string): l is Locale => !!l && (locales as readonly string[]).includes(l);

// The panel has no locale in the URL: the `locale` cookie decides. Public pages may ask for a
// language explicitly (getTranslations({ locale })), which arrives here as `locale`.
export default getRequestConfig(async ({ locale: asked }) => {
  const c = (await cookies()).get('locale')?.value;
  const locale: Locale = ok(asked) ? asked : ok(c) ? c : 'en';
  return {
    locale,
    messages: (await import(`../messages/${locale}.json`)).default,
    timeZone: 'Asia/Kolkata',
  };
});
