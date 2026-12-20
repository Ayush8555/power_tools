/** Same rule as the app and supabase/config.toml (minimum_password_length = 8, password_requirements = letters_digits). */
export const passwordOk = (p: string) => p.length >= 8 && /[A-Za-z]/.test(p) && /\d/.test(p);
