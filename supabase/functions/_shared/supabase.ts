// Service-role client. The service key lives only in Edge Function secrets, never in the app or browser.
import { createClient } from 'npm:@supabase/supabase-js@2';

export const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!, {
  auth: { persistSession: false, autoRefreshToken: false },
});

export function json(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), { status, headers: { 'Content-Type': 'application/json', ...cors } });
}

export const cors = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-push-secret',
};

// Calls coming from the database (pg_net / cron) carry the shared secret.
export function fromDatabase(req: Request) {
  const s = Deno.env.get('PUSH_SECRET');
  const got = req.headers.get('x-push-secret') ?? '';
  if (!s || got.length !== s.length) return false;
  // compare in constant time, so the secret cannot be guessed from response times
  let diff = 0;
  for (let i = 0; i < s.length; i++) diff |= s.charCodeAt(i) ^ got.charCodeAt(i);
  return diff === 0;
}

export const lang = (l?: string | null) => (l === 'hi' || l === 'te' || l === 'hi-Latn' ? l : 'en');
export function pick(row: Record<string, unknown>, base: string, l: string) {
  const key = l === 'hi-Latn' ? `${base}_hil` : `${base}_${l}`;
  const v = (row[key] as string | null) ?? '';
  return v.trim() ? v : ((row[`${base}_en`] as string) ?? '');
}
