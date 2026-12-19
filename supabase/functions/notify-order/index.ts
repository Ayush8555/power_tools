// Optional email to the owner for admin alerts (new booking, new request, cancelled, deletion, help).
// The panel bell and sound come from Realtime; this is the email copy.
import { admin, cors, fromDatabase, json } from '../_shared/supabase.ts';
import { kraftMail, sendMail } from '../_shared/mail.ts';

const EMAIL_KINDS = ['new_booking', 'new_request', 'booking_cancelled', 'deletion_request', 'help_request', 'out_of_stock'];

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (!fromDatabase(req)) return json({ error: 'forbidden' }, 403);
  const { alert_id } = await req.json().catch(() => ({}));
  const { data: a } = await admin.from('admin_alerts').select('*').eq('id', alert_id).maybeSingle();
  if (!a || !EMAIL_KINDS.includes(a.kind)) return json({ skipped: true });
  const { data: settings } = await admin.from('settings').select('key, value').in('key', ['shop_name', 'owner_email', 'admin_url', 'alert_emails']);
  const get = (k: string) => settings?.find((r) => r.key === k)?.value as any;
  if (get('alert_emails') === false || !get('owner_email')) return json({ skipped: 'off' });
  const link = get('admin_url') ? `${get('admin_url')}${a.link ?? ''}` : '';
  const ok = await sendMail(get('owner_email'), a.title, kraftMail(get('shop_name') || 'Madina Power Tools', a.title, [link ? `Open: ${link}` : '']));
  return json({ sent: ok });
});
