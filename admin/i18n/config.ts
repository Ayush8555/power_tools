export const locales = ['en', 'hi', 'te', 'hi-Latn'] as const;
export type Locale = (typeof locales)[number];
export const localeChips: Record<Locale, string> = { en: 'EN', hi: 'हिं', te: 'తె', 'hi-Latn': 'HING' };
/** Column suffix used in the database for each language. */
export const dbSuffix: Record<Locale, 'en' | 'hi' | 'te' | 'hil'> = { en: 'en', hi: 'hi', te: 'te', 'hi-Latn': 'hil' };
export const localeNames: Record<Locale, string> = { en: 'English', hi: 'हिंदी', te: 'తెలుగు', 'hi-Latn': 'Hinglish' };
