-- 0031 Offers and broadcasts reach every customer, also at 50 000.
-- send-push read the audience through the data API, which returns at most 1000 rows: an offer "to all" reached only
-- the first 1000 customers. It then put every customer id into one request address (too long past a few hundred),
-- and sent the pushes one by one, which at 50 000 runs far past the function's time limit.
-- Now the database picks the devices (no row cap), the function sends them in pages of 500, 20 at a time, and keeps
-- its place (push_after) so the next run (every 2 minutes) carries on where the last one stopped.

alter table public.notifications
  add column if not exists push_after text,                 -- last device token sent to (tokens go in order)
  add column if not exists push_tried int not null default 0, -- devices tried so far
  add column if not exists push_lock_until timestamptz;     -- a run is sending this row until then

-- Same audience rules as before: a personal row goes to its customer; "all", "retail"/"wholesale", a price
-- category or a list of customers go to active customers; offers and reminders skip customers who turned them off.
create or replace function public._push_customers(p_id uuid)
returns table(customer_id uuid, language text)
language sql stable security definer set search_path = public as $$
  select c.id, c.language
  from public.notifications n
  join public.customers c on
       (n.customer_id is not null and c.id = n.customer_id)
    or (n.customer_id is null and c.status = 'active' and (
          n.audience = 'all'
       or (n.audience in ('retail', 'wholesale') and c.type = n.audience)
       or (n.audience = 'price_category' and c.price_category_id = any(n.audience_ids))
       or (n.audience = 'customers' and c.id = any(n.audience_ids))))
  where n.id = p_id
    and not (n.type in ('offer', 'reminder') and c.offers_push = false)
$$;

-- Does the row reach anyone at all? (No: it is marked skipped, as before.)
create or replace function public.push_has_audience(p_id uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from public._push_customers(p_id))
$$;

-- The next page of devices for a row, in token order, after p_after.
create or replace function public.push_targets(p_id uuid, p_after text default null, p_lim int default 500)
returns table(fcm_token text, language text)
language sql stable security definer set search_path = public as $$
  select t.fcm_token, min(pc.language)
  from public._push_customers(p_id) pc
  join public.customer_users u on u.customer_id = pc.customer_id and u.is_active
  join public.device_tokens t on t.auth_user_id = u.auth_user_id
  where p_after is null or t.fcm_token > p_after
  group by t.fcm_token
  order by t.fcm_token
  limit least(greatest(p_lim, 1), 1000)
$$;

revoke execute on function public._push_customers(uuid) from public, anon, authenticated;
revoke execute on function public.push_has_audience(uuid) from public, anon, authenticated;
revoke execute on function public.push_targets(uuid, text, int) from public, anon, authenticated;
grant execute on function public.push_has_audience(uuid) to service_role;
grant execute on function public.push_targets(uuid, text, int) to service_role;

-- Customers' devices by login: the page query above joins through it.
create index if not exists device_tokens_user on public.device_tokens (auth_user_id);
