'use server';
import { randomBytes } from 'node:crypto';
import { currentAdmin, serviceClient } from '@/lib/supabase/server';

type Result<T = object> = ({ ok: true } & T) | { ok: false; error: string };

function tempPassword() {
  // 10 easy-to-read characters (no 0/O, 1/l/I) – shown once, the admin changes it after signing in.
  // Always has a capital, a small letter and a number, so it passes the sign-in password rules.
  const sets = ['ABCDEFGHJKMNPQRSTUVWXYZ', 'abcdefghjkmnpqrstuvwxyz', '23456789'];
  const abc = sets.join('');
  for (;;) {
    const pw = Array.from(randomBytes(10), (b) => abc[b % abc.length]).join('');
    if (sets.every((set) => [...pw].some((ch) => set.includes(ch)))) return pw;
  }
}

async function requireOwner() {
  const me = await currentAdmin();
  if (!me || me.role !== 'owner') throw new Error('not_allowed');
  return me;
}

/** Owner adds an admin: creates the sign-in with a temporary password and the admins row. */
export async function createAdmin(input: { name: string; email: string; role: string; language: string }): Promise<Result<{ password: string }>> {
  try {
    const me = await requireOwner();
    const name = input.name.trim(); const email = input.email.trim().toLowerCase();
    if (!name || !/^\S+@\S+\.\S+$/.test(email)) return { ok: false, error: 'name_and_email_required' };
    if (!['owner', 'manager', 'dispatch'].includes(input.role) || !['en', 'hi', 'te', 'hi-Latn'].includes(input.language)) return { ok: false, error: 'not_allowed' };
    const svc = serviceClient();
    const password = tempPassword();
    let { data, error } = await svc.auth.admin.createUser({ email, password, email_confirm: true, user_metadata: { is_admin: true, name } });
    if (error && /already|registered|exists/i.test(error.message)) {
      // B9: an old sign-up that never entered its email code (and owns nothing) does not block the email for ever.
      const { data: stale } = await svc.rpc('stale_signup', { p_email: email });
      if (typeof stale === 'string' && stale) {
        await svc.auth.admin.deleteUser(stale);
        ({ data, error } = await svc.auth.admin.createUser({ email, password, email_confirm: true, user_metadata: { is_admin: true, name } }));
      }
    }
    if (error || !data.user) return { ok: false, error: error && /already|registered|exists/i.test(error.message) ? 'email_in_use' : error?.message ?? 'not_found' };
    const ins = await svc.from('admins').insert({ auth_user_id: data.user.id, name, email, role: input.role, language: input.language }).select('id').single();
    if (ins.error) { await svc.auth.admin.deleteUser(data.user.id); return { ok: false, error: ins.error.message }; }
    await svc.from('audit_log').insert({ admin_id: me.id, action: 'admin_created', table: 'admins', row_id: ins.data?.id ?? null, after: { name, email, role: input.role } });
    return { ok: true, password };
  } catch (e) { return { ok: false, error: (e as Error).message }; }
}

/** Owner gives an admin a new temporary password (for a forgotten password without email access). */
export async function resetAdminPassword(adminId: string): Promise<Result<{ password: string }>> {
  try {
    const me = await requireOwner();
    const svc = serviceClient();
    const { data: a } = await svc.from('admins').select('auth_user_id').eq('id', adminId).single();
    if (!a) return { ok: false, error: 'not_found' };
    const password = tempPassword();
    const { error } = await svc.auth.admin.updateUserById(a.auth_user_id, { password });
    if (error) return { ok: false, error: error.message };
    await svc.from('audit_log').insert({ admin_id: me.id, action: 'admin_password_reset', table: 'admins', row_id: adminId });
    return { ok: true, password };
  } catch (e) { return { ok: false, error: (e as Error).message }; }
}
