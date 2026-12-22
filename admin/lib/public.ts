import 'server-only';
import { createClient } from '@supabase/supabase-js';
import { cookies } from 'next/headers';
import { unstable_cache } from 'next/cache';
import { dbSuffix, locales, type Locale } from '@/i18n/config';

/** Settings anyone may read (shop name, policies…), through the public_settings() function.
 *  Kept for a minute, so page titles do not cost a trip to the server on every click. */
const cachedSettings = unstable_cache(async (): Promise<Record<string, unknown>> => {
  const s = createClient(process.env.NEXT_PUBLIC_SUPABASE_URL!, process.env.NEXT_PUBLIC_SUPABASE_ANON_KEY!, { auth: { persistSession: false } });
  const { data, error } = await s.rpc('public_settings');
  if (error) throw error; // a failed read is not cached
  return (data as Record<string, unknown>) ?? {};
}, ['public_settings'], { revalidate: 60 });
export async function publicSettings(): Promise<Record<string, unknown>> {
  try { return await cachedSettings(); } catch { return {}; }
}

/** ?lang=… first, then the locale cookie, then the browser default (English). */
export async function publicLocale(lang?: string): Promise<Locale> {
  if (lang && (locales as readonly string[]).includes(lang)) return lang as Locale;
  const c = (await cookies()).get('locale')?.value;
  return c && (locales as readonly string[]).includes(c) ? (c as Locale) : 'en';
}

export const textFor = (v: unknown, l: Locale) => {
  const m = (v as Record<string, string> | null) ?? {};
  return (m[dbSuffix[l]] ?? '').trim() || (m.en ?? '').trim();
};
