// "My User List": a dealer (owner role) adds a staff member. The staff member gets an invite email,
// sets a password and then shares the dealer's prices, cart rules, discount and pending items.
import { createClient } from 'npm:@supabase/supabase-js@2';
import { admin, cors, json } from '../_shared/supabase.ts';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  const auth = req.headers.get('Authorization') ?? '';
  const caller = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_ANON_KEY')!, {
    global: { headers: { Authorization: auth } }, auth: { persistSession: false },
  });
  const { data: { user } } = await caller.auth.getUser();
  if (!user) return json({ error: 'not_signed_in' }, 401);

  const { data: me } = await admin.from('customer_users').select('customer_id, role, is_active, customers(status, type)')
    .eq('auth_user_id', user.id).maybeSingle();
  // deno-lint-ignore no-explicit-any
  const c = (me as any)?.customers;
  if (!me || me.role !== 'owner' || !me.is_active || c?.status !== 'active' || c?.type !== 'wholesale') {
    return json({ error: 'not_allowed' }, 403);
  }
  const { name, phone, email } = await req.json();
  if (!name?.trim() || !email?.trim()) return json({ error: 'name_and_email_required' }, 400);
  const { count } = await admin.from('customer_users').select('id', { count: 'exact', head: true }).eq('customer_id', me.customer_id);
  if ((count ?? 0) >= 20) return json({ error: 'too_many_users' }, 400);

  const { error } = await admin.auth.admin.inviteUserByEmail(email.trim().toLowerCase(), {
    data: { staff_of: me.customer_id, name: name.trim(), phone: phone?.trim() ?? null },
  });
  if (error) return json({ error: /registered|exists/i.test(error.message) ? 'email_in_use' : 'invite_failed' }, 400);
  return json({ ok: true });
});
