import Link from 'next/link';
import { localeNames, locales, type Locale } from '@/i18n/config';

/** Simple page frame for the public pages (privacy, terms, delete account): shop name, language links, content. */
export function PublicShell({ shop, locale, path, children }: { shop: string; locale: Locale; path: string; children: React.ReactNode }) {
  return (
    <div className="min-h-dvh bg-bg">
      <header className="bg-primary text-on-primary">
        <div className="max-w-3xl mx-auto px-5 py-4 flex flex-wrap items-center gap-3">
          <img src="/icon.png" alt="" width={36} height={36} className="rounded-icon" />
          <span className="h-display text-[22px] flex-1">{shop}</span>
          <nav className="flex gap-1 text-[14px]">
            {locales.map((l) => <Link key={l} href={`${path}?lang=${l}`} className={`px-2 py-1 rounded-sm ${l === locale ? 'bg-on-primary/20 font-semibold' : 'opacity-80 hover:opacity-100'}`} lang={l === 'hi-Latn' ? 'en' : l}>{localeNames[l]}</Link>)}
          </nav>
        </div>
      </header>
      <main className="max-w-3xl mx-auto px-5 py-8" lang={locale === 'hi-Latn' ? 'en' : locale}>{children}</main>
    </div>
  );
}
