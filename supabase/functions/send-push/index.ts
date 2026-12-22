// Sends queued notifications as push (FCM) in each customer's language, and emails account decisions.
// Called by the database: right after a notification row is inserted (pg_net) and every 2 minutes (cron).
import { admin, cors, fromDatabase, json, lang, pick } from '../_shared/supabase.ts';
import { sendPush } from '../_shared/fcm.ts';
import { kraftMail, sendMail } from '../_shared/mail.ts';

const OFFER_TYPES = ['offer', 'reminder'];
// One run sends at most this many pushes and stops after this long; the next run (cron, every 2 minutes) carries on
// from the saved place. Keeps a run inside the function's time and CPU limits.
const PAGE = 500, AT_ONCE = 20, MAX_PER_RUN = 10_000, RUN_MS = 90_000, LOCK_MS = 5 * 60_000;

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: cors });
  if (!fromDatabase(req)) return json({ error: 'forbidden' }, 403);
  const body = await req.json().catch(() => ({}));
  const startedAt = Date.now();

  let q = admin.from('notifications').select('*').eq('push_status', 'queued').lte('send_at', new Date().toISOString());
  if (body.notification_id) q = q.eq('id', body.notification_id);
  const { data: rows, error } = await q.order('created_at').limit(50);
  if (error) return json({ error: error.message }, 500);

  const { data: brandRow } = await admin.from('settings').select('value').eq('key', 'shop_name').maybeSingle();
  const brand = ((brandRow?.value as string) ?? '').trim() || 'Madina Power Tools';
  let total = 0, tried = 0;

  for (const n of rows ?? []) {
    if (tried >= MAX_PER_RUN || Date.now() - startedAt > RUN_MS) break;
    // Claim the row for a few minutes, so two runs never send it at the same time. A run that dies lets go when the
    // time is up, and the next run carries on from the last saved page.
    const now = new Date();
    const { data: claimed } = await admin.from('notifications')
      .update({ push_lock_until: new Date(now.getTime() + LOCK_MS).toISOString() })
      .eq('id', n.id).eq('push_status', 'queued').or(`push_lock_until.is.null,push_lock_until.lt.${now.toISOString()}`)
      .select('push_after, push_tried, sent_count');
    if (!claimed?.length) continue;
    let after: string | null = claimed[0].push_after;
    let rowTried: number = claimed[0].push_tried ?? 0;
    let rowSent: number = claimed[0].sent_count ?? 0;

    if (after === null && rowTried === 0) {
      // First run for this row. Every audience is explicit: one that reaches no customer is skipped.
      const { data: has } = await admin.rpc('push_has_audience', { p_id: n.id });
      if (!has) {
        await admin.from('notifications').update({ push_status: 'skipped', push_lock_until: null }).eq('id', n.id);
        continue;
      }
      // "Your account is approved" (or not) also goes by email, in the customer's language.
      if (n.type === 'account' && n.customer_id) {
        const { data: c } = await admin.from('customers').select('email, language').eq('id', n.customer_id).maybeSingle();
        const l = lang(c?.language);
        if (c?.email) await sendMail(c.email, pick(n, 'title', l), kraftMail(brand, pick(n, 'title', l), [pick(n, 'body', l)], brand));
      }
    }

    let done = false;
    while (true) {
      const { data: page, error: pageError } = await admin.rpc('push_targets', { p_id: n.id, p_after: after, p_lim: PAGE });
      if (pageError) break; // the lock runs out and a later run tries again
      const list = (page ?? []) as { fcm_token: string; language: string | null }[];
      const gone: string[] = [];
      let sent = 0;
      for (let i = 0; i < list.length; i += AT_ONCE) {
        const results = await Promise.all(list.slice(i, i + AT_ONCE).map((t) => {
          const l = lang(t.language);
          return sendPush({
            token: t.fcm_token, title: pick(n, 'title', l), body: pick(n, 'body', l), image: n.image_url,
            channel: OFFER_TYPES.includes(n.type) ? 'offers' : 'orders',
            data: { notification_id: n.id, type: n.type, link_type: n.link_type ?? 'none', link_value: n.link_value ?? '' },
          }).catch(() => 'error' as const);
        }));
        results.forEach((r, k) => {
          if (r === 'ok') sent++;
          if (r === 'gone') gone.push(list[i + k].fcm_token);
        });
      }
      for (let i = 0; i < gone.length; i += 20) await admin.from('device_tokens').delete().in('fcm_token', gone.slice(i, i + 20));

      if (list.length) after = list[list.length - 1].fcm_token;
      rowTried += list.length; rowSent += sent; tried += list.length; total += sent;
      done = list.length < PAGE;
      if (done) {
        await admin.from('notifications').update({
          sent_count: rowSent, push_tried: rowTried, push_after: after, push_lock_until: null,
          push_status: rowTried && !rowSent ? 'failed' : 'sent',
        }).eq('id', n.id).eq('push_status', 'queued');
        break;
      }
      const more = tried < MAX_PER_RUN && Date.now() - startedAt < RUN_MS;
      // Save the place after every page, so a run that is stopped repeats at most one page.
      const { data: still } = await admin.from('notifications').update({
        sent_count: rowSent, push_tried: rowTried, push_after: after,
        push_lock_until: more ? new Date(Date.now() + LOCK_MS).toISOString() : null,
      }).eq('id', n.id).eq('push_status', 'queued').select('id');
      if (!still?.length) { done = true; break; } // stopped from the panel ("Don't send")
      if (!more) break;
    }
    if (!done) break;
  }
  return json({ processed: rows?.length ?? 0, tried, sent: total });
});
