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

  const { data: me } = await admin.from('customer_users').select('id, customer_id, role, is_active, customers(status, type)')
    .eq('auth_user_id', user.id).maybeSingle();
  // deno-lint-ignore no-explicit-any
  const c = (me as any)?.customers;
  if (!me || me.role !== 'owner' || !me.is_active || c?.status !== 'active' || c?.type !== 'wholesale') {
    return json({ error: 'not_allowed' }, 403);
  }
  const body = await req.json().catch(() => ({}));
  const name = String(body?.name ?? '').trim();
  const email = String(body?.email ?? '').trim().toLowerCase();
  const phone = String(body?.phone ?? '').replace(/[^\d+]/g, '').slice(0, 15) || null;
  if (!name || !email) return json({ error: 'name_and_email_required' }, 400);
  if (name.length > 120 || email.length > 254 || !/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(email)) return json({ error: 'invite_failed' }, 400);
  const { count } = await admin.from('customer_users').select('id', { count: 'exact', head: true }).eq('customer_id', me.customer_id);
  const { count: open } = await admin.from('staff_invites').select('id', { count: 'exact', head: true })
    .eq('customer_id', me.customer_id).is('used_at', null).gt('expires_at', new Date().toISOString());
  if ((count ?? 0) + (open ?? 0) >= 20) return json({ error: 'too_many_users' }, 400);

  // C8: GoTrue "invites" an address that has an unconfirmed sign-up without changing it (no staff link would be made).
  // A stale sign-up (code expired long ago, linked to nothing) is removed first; one still in progress, or an existing
  // login, means the email is in use.
  const { data: state } = await admin.rpc('signup_state', { p_email: email });
  if (state === 'stale') {
    const { data: stale } = await admin.rpc('stale_signup', { p_email: email });
    if (typeof stale === 'string' && stale) await admin.auth.admin.deleteUser(stale);
  } else if (state === 'pending' || state === 'taken') {
    // D6: the same answer as any other failure, so the form does not say whether an email has an account
    return json({ error: 'invite_failed' }, 400);
  }

  // The database links the new login to this firm only through this one-time token, for this email.
  // Sign-up metadata such as "staff_of" is ignored (0018), so nobody can attach themselves to a firm.
  const bytes = new Uint8Array(32);
  crypto.getRandomValues(bytes);
  const token = Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('');
  const { error: e1 } = await admin.from('staff_invites').insert({ token, customer_id: me.customer_id, email, name, phone, invited_by: me.id });
  if (e1) return json({ error: 'invite_failed' }, 400);

  // The link lands on the panel's public /staff-invite page: set a password, see the firm, and join (D2: nothing is
  // linked until the person accepts there).
  const { data: st } = await admin.from('settings').select('value').eq('key', 'admin_url').maybeSingle();
  const base = typeof st?.value === 'string' ? st.value.replace(/\/+$/, '') : '';
  const opts = { data: { staff_invite: token, name }, ...(base ? { redirectTo: `${base}/staff-invite` } : {}) };
  let { error } = await admin.auth.admin.inviteUserByEmail(email, opts);
  if (error && /registered|exists/i.test(error.message)) {
    // B9: an old sign-up that never entered its email code (and owns nothing) does not block the email for ever.
    const { data: stale } = await admin.rpc('stale_signup', { p_email: email });
    if (typeof stale === 'string' && stale) {
      await admin.auth.admin.deleteUser(stale);
      ({ error } = await admin.auth.admin.inviteUserByEmail(email, opts));
    }
  }
  if (error) {
    await admin.from('staff_invites').delete().eq('token', token);
    return json({ error: 'invite_failed' }, 400);
  }
  return json({ ok: true });
});
