// A customer opens a dispatch document or challan PDF of their own booking.
// Files sit in the private "documents" bucket; this returns a 10-minute signed link
// only after booking_detail (which runs as the caller) proves the booking is theirs.
import { createClient } from 'npm:@supabase/supabase-js@2';
import { admin, cors, json } from '../_shared/supabase.ts';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  const caller = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_ANON_KEY')!, {
    global: { headers: { Authorization: req.headers.get('Authorization') ?? '' } }, auth: { persistSession: false },
  });
  const { booking_id, path } = await req.json().catch(() => ({}));
  if (!booking_id || !path) return json({ error: 'bad_request' }, 400);

  const { data: b, error } = await caller.rpc('booking_detail', { p_id: booking_id });
  if (error || !b) return json({ error: 'not_found' }, 404);
  // deno-lint-ignore no-explicit-any
  const allowed = [b.dispatch?.document_url, ...((b.challans ?? []) as any[]).map((c) => c.pdf_url)].filter(Boolean);
  if (!allowed.includes(path)) return json({ error: 'not_allowed' }, 403);
  // only our own files: never pass an outside link through (0018 also refuses them in the database)
  if (/^[a-z][a-z0-9+.-]*:/i.test(path) || path.includes('..')) return json({ error: 'not_allowed' }, 403);

  const { data, error: e2 } = await admin.storage.from('documents').createSignedUrl(path, 600);
  if (e2 || !data) return json({ error: 'not_found' }, 404);
  return json({ url: data.signedUrl });
});
