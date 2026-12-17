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
    const { data: users } = await svc.from('customer_users').select('auth_user_id').eq('customer_id', customerId);
    let removed = 0;
    for (const u of users ?? []) {
      if (!u.auth_user_id) continue;
      const r = await svc.auth.admin.deleteUser(u.auth_user_id, true);   // soft delete keeps the foreign keys of old orders valid
      if (!r.error) removed++;
    }
    return { ok: true, removed };
  } catch (e) {
    // The customer is already anonymised and blocked; only the sign-in removal needs the service key.
    return { ok: false, error: (e as Error).message };
  }
}
