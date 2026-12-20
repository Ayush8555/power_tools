// Optional email to the owner for admin alerts (new booking, new request, cancelled, deletion, help).
// The panel bell and sound come from Realtime; this is the email copy.
import { admin, cors, fromDatabase, json } from '../_shared/supabase.ts';
import { kraftMail, sendMail } from '../_shared/mail.ts';

const EMAIL_KINDS = ['new_booking', 'new_request', 'booking_cancelled', 'deletion_request', 'help_request', 'out_of_stock'];
const SUBJECTS: Record<string, string> = {
  new_booking: 'New order', new_request: 'New customer request', booking_cancelled: 'Order cancelled',
  deletion_request: 'Account deletion request', help_request: 'New help request', out_of_stock: 'Item out of stock',
};
// one line, no control characters, no clickable addresses ("evil.example" -> "evil[.]example", "https://" removed)
const plain = (t: string) => t.normalize('NFKC').replace(/[\u3002\uff61\ufe12\u2024\u2027\u00b7\u30fb]/g, '.')
  .replace(/[\u0000-\u001f\u007f\u200b-\u200f\u2028\u2029\u2060\ufeff]+/g, ' ')
  .replace(/[a-z][a-z0-9+.-]*:\/\//gi, '')
  .replace(/\bwww\./gi, 'www[.]')
  .replace(/([a-z0-9-])\.(?=[a-z0-9-])/gi, '$1[.]')   // also "1.2.3.4" and one-letter labels
  .replace(/@/g, '(at)')
  .slice(0, 200);

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (!fromDatabase(req)) return json({ error: 'forbidden' }, 403);
  const { alert_id } = await req.json().catch(() => ({}));
  const { data: a } = await admin.from('admin_alerts').select('*').eq('id', alert_id).maybeSingle();
  if (!a || !EMAIL_KINDS.includes(a.kind)) return json({ skipped: true });
  const { data: settings } = await admin.from('settings').select('key, value').in('key', ['shop_name', 'owner_email', 'admin_url', 'alert_emails']);
  const get = (k: string) => settings?.find((r) => r.key === k)?.value as any;
  if (get('alert_emails') === false || !get('owner_email')) return json({ skipped: 'off' });
  // Only a path inside the panel is appended ("/orders/…"); never "//host", "/\\host" or anything with spaces/control characters.
  const path = typeof a.link === 'string' && /^\/(?![\/\\])[^\s\\\u0000-\u001f\u007f]*$/.test(a.link) && a.link.length <= 300 ? a.link : '';
  const base = typeof get('admin_url') === 'string' ? String(get('admin_url')).replace(/\/+$/, '') : '';
  const link = base ? `${base}${path}` : '';
  // At most one email per kind every 10 minutes (see 0020); later alerts of the same kind are only in the panel bell.
  // C6: alert titles can hold a customer's firm name. The subject is a fixed text per kind, and in the body anything
  // that looks like a web address is broken up so mail apps do not turn it into a link (kraftMail escapes HTML).
  const subject = SUBJECTS[a.kind] ?? 'Shop alert';
  const title = plain(String(a.title ?? ''));
  const ok = await sendMail(get('owner_email'), subject, kraftMail(get('shop_name') || 'Madina Power Tools', title,
    [link ? `Open: ${link}` : '', 'More alerts of this kind may be waiting in the panel.'].filter(Boolean)));
  return json({ sent: ok });
});
