// Sends queued notifications as push (FCM) in each customer's language, and emails account decisions.
// Called by the database: right after a notification row is inserted (pg_net) and every 2 minutes (cron).
import { admin, cors, fromDatabase, json, lang, pick } from '../_shared/supabase.ts';
import { sendPush } from '../_shared/fcm.ts';
import { kraftMail, sendMail } from '../_shared/mail.ts';

type Row = Record<string, any>;
const OFFER_TYPES = ['offer', 'reminder'];

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (!fromDatabase(req)) return json({ error: 'forbidden' }, 403);
  const body = await req.json().catch(() => ({}));

  let q = admin.from('notifications').select('*').eq('push_status', 'queued').lte('send_at', new Date().toISOString());
  if (body.notification_id) q = q.eq('id', body.notification_id);
  const { data: rows, error } = await q.order('created_at').limit(50);
  if (error) return json({ error: error.message }, 500);

  const { data: brandRow } = await admin.from('settings').select('value').eq('key', 'shop_name').maybeSingle();
  const brand = ((brandRow?.value as string) ?? '').trim() || 'Madina Power Tools';
  let total = 0;

  for (const n of rows ?? []) {
    // claim the row so two runs never send it twice
    const { data: claimed } = await admin.from('notifications').update({ push_status: 'sent' })
      .eq('id', n.id).eq('push_status', 'queued').select('id');
    if (!claimed?.length) continue;

    // Every audience is explicit: a row with an unknown audience, or a personal row without a customer, goes to nobody.
    const all = admin.from('customers').select('id, language, offers_push, email, type, price_category_id').eq('status', 'active');
    let customers = null;
    if (n.customer_id) customers = admin.from('customers').select('id, language, offers_push, email, type, price_category_id').eq('id', n.customer_id);
    else if (n.audience === 'all') customers = all;
    else if (n.audience === 'retail' || n.audience === 'wholesale') customers = all.eq('type', n.audience);
    else if (n.audience === 'price_category') customers = all.in('price_category_id', n.audience_ids ?? []);
    else if (n.audience === 'customers') customers = all.in('id', n.audience_ids ?? []);
    const { data: cs } = customers ? await customers : { data: [] };
    const targets = (cs ?? []).filter((c: Row) => !(OFFER_TYPES.includes(n.type) && c.offers_push === false));
    if (!targets.length) { await admin.from('notifications').update({ push_status: 'skipped' }).eq('id', n.id); continue; }

    const byCustomer = new Map(targets.map((c: Row) => [c.id, c]));
    const { data: users } = await admin.from('customer_users').select('customer_id, auth_user_id')
      .in('customer_id', [...byCustomer.keys()]).eq('is_active', true);
    const userLang = new Map((users ?? []).map((u: Row) => [u.auth_user_id, lang(byCustomer.get(u.customer_id)?.language)]));
    const { data: tokens } = await admin.from('device_tokens').select('fcm_token, auth_user_id').in('auth_user_id', [...userLang.keys()]);

    let sent = 0;
    for (const t of tokens ?? []) {
      const l = userLang.get(t.auth_user_id) ?? 'en';
      const r = await sendPush({
        token: t.fcm_token, title: pick(n, 'title', l), body: pick(n, 'body', l), image: n.image_url,
        channel: OFFER_TYPES.includes(n.type) ? 'offers' : 'orders',
        data: { notification_id: n.id, type: n.type, link_type: n.link_type ?? 'none', link_value: n.link_value ?? '' },
      });
      if (r === 'ok') sent++;
      if (r === 'gone') await admin.from('device_tokens').delete().eq('fcm_token', t.fcm_token);
    }

    // "Your account is approved" (or not) also goes by email, in the customer's language.
    if (n.type === 'account' && n.customer_id) {
      const c = byCustomer.get(n.customer_id);
      const l = lang(c?.language);
      if (c?.email) await sendMail(c.email, pick(n, 'title', l), kraftMail(brand, pick(n, 'title', l), [pick(n, 'body', l)], brand));
    }
    await admin.from('notifications').update({ sent_count: sent, push_status: tokens?.length && !sent ? 'failed' : 'sent' }).eq('id', n.id);
    total += sent;
  }
  return json({ processed: rows?.length ?? 0, sent: total });
});
