// Daily 9 AM (India) email to the owner: yesterday's sale and orders + the running-out list.
import { admin, cors, fromDatabase, json } from '../_shared/supabase.ts';
import { kraftMail, sendMail } from '../_shared/mail.ts';

const inr = (n: number) => '₹' + Number(n).toLocaleString('en-IN', { maximumFractionDigits: 2 });

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (!fromDatabase(req)) return json({ error: 'forbidden' }, 403);
  const { data: s, error } = await admin.rpc('admin_daily_summary');
  if (error) return json({ error: error.message }, 500);
  const { data: settings } = await admin.from('settings').select('key, value').in('key', ['shop_name', 'owner_email']);
  const get = (k: string) => settings?.find((r) => r.key === k)?.value as string | undefined;
  const to = get('owner_email');
  if (!to) return json({ skipped: 'owner_email not set' });
  const list = (s.running_out as { code: string; name: string; stock: number }[]);
  const lines = [
    `Yesterday's sale: ${inr(s.yesterday_sale)} · Orders: ${s.yesterday_orders}`,
    list.length ? `Running out of stock (${list.length}):` : 'No product is running out of stock.',
    ...list.slice(0, 60).map((p) => `#${p.code}  ${p.name} — ${p.stock} left`),
  ];
  const ok = await sendMail(to, `Daily summary · ${list.length} running out`, kraftMail(get('shop_name') || 'Madina Power Tools', 'Daily summary', lines));
  return json({ sent: ok });
});
