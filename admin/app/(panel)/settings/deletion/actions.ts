'use server';
import { currentAdmin, serverClient, serviceClient } from '@/lib/supabase/server';

/**
 * Completes a deletion request: the database anonymises the customer (orders and challans stay),
 * then the customer's sign-ins are removed with the service role so the email can never sign in again.
 */
export async function completeDeletion(requestId: string): Promise<{ ok: true; removed: number } | { ok: false; error: string }> {
  const me = await currentAdmin();
  if (!me || !['owner', 'manager'].includes(me.role)) return { ok: false, error: 'not_allowed' };
  const s = await serverClient();
  const { data: customerId, error } = await s.rpc('complete_deletion', { p_req: requestId });
  if (error) return { ok: false, error: error.message };
  if (!customerId) return { ok: true, removed: 0 };
  try {
    const svc = serviceClient();
    // The database lists the sign-ins of this (now processed) request: only that staff login for a staff
    // request, the whole firm otherwise, and never a login that belongs to a panel user.
    const { data: ids, error: e2 } = await svc.rpc('deletion_logins', { p_req: requestId });
    if (e2) return { ok: false, error: e2.message };
    const users = ((ids ?? []) as unknown[]).map((v) => ({ auth_user_id: typeof v === 'string' ? v : String((v as Record<string, unknown>).deletion_logins ?? '') }));
    let removed = 0;
    for (const u of users ?? []) {
      if (!u.auth_user_id) continue;
      // Profile and shop photos live under customer/<auth user id>/; the privacy policy promises to delete them.
      const { data: files } = await svc.storage.from('customer').list(u.auth_user_id, { limit: 1000 });
      if (files?.length) await svc.storage.from('customer').remove(files.map((f) => `${u.auth_user_id}/${f.name}`));
      const r = await svc.auth.admin.deleteUser(u.auth_user_id, true);   // soft delete keeps the foreign keys of old orders valid
      if (!r.error) removed++;
    }
    return { ok: true, removed };
  } catch (e) {
    // The customer is already anonymised and blocked; only the sign-in removal needs the service key.
    return { ok: false, error: (e as Error).message };
  }
}
