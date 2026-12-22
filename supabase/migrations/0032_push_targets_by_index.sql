-- 0032 Finding who gets a push no longer reads every customer.
-- The audience query of 0031 joined customers on "this customer, or everyone matching the audience". Postgres cannot
-- use an index for an "or" like that, so even a single customer's order update read all 50 000 customers, twice per
-- notification (in the load test 10% of all database time). Personal rows and broadcasts are now two separate parts:
-- a personal row finds its customer by key. Same customers as before.
create or replace function public._push_customers(p_id uuid)
returns table(customer_id uuid, language text)
language sql stable security definer set search_path = public as $$
  select c.id, c.language
  from public.notifications n join public.customers c on c.id = n.customer_id
  where n.id = p_id and n.customer_id is not null
    and not (n.type in ('offer', 'reminder') and c.offers_push = false)
  union all
  select c.id, c.language
  from public.notifications n join public.customers c on c.status = 'active' and (
          n.audience = 'all'
       or (n.audience in ('retail', 'wholesale') and c.type = n.audience)
       or (n.audience = 'price_category' and c.price_category_id = any(n.audience_ids))
       or (n.audience = 'customers' and c.id = any(n.audience_ids)))
  where n.id = p_id and n.customer_id is null
    and not (n.type in ('offer', 'reminder') and c.offers_push = false)
$$;
revoke execute on function public._push_customers(uuid) from public, anon, authenticated;

-- The device page: a personal row goes straight to its customer's logins and devices by key; a broadcast reads the
-- audience in one go. (In one query Postgres guessed "about 1000 customers" for both and read every login.)
create or replace function public.push_targets(p_id uuid, p_after text default null, p_lim int default 500)
returns table(fcm_token text, language text)
language plpgsql stable security definer set search_path = public as $$
declare n record;
begin
  select x.customer_id, x.type into n from public.notifications x where x.id = p_id;
  if not found then return; end if;
  if n.customer_id is not null then
    return query
      select t.fcm_token, min(c.language)
      from public.customers c
      join public.customer_users u on u.customer_id = c.id and u.is_active
      join public.device_tokens t on t.auth_user_id = u.auth_user_id
      where c.id = n.customer_id and not (n.type in ('offer', 'reminder') and c.offers_push = false)
        and (p_after is null or t.fcm_token > p_after)
      group by t.fcm_token order by t.fcm_token limit least(greatest(p_lim, 1), 1000);
  else
    return query
      select t.fcm_token, min(pc.language)
      from public._push_customers(p_id) pc
      join public.customer_users u on u.customer_id = pc.customer_id and u.is_active
      join public.device_tokens t on t.auth_user_id = u.auth_user_id
      where p_after is null or t.fcm_token > p_after
      group by t.fcm_token order by t.fcm_token limit least(greatest(p_lim, 1), 1000);
  end if;
end $$;
revoke execute on function public.push_targets(uuid, text, int) from public, anon, authenticated;
grant execute on function public.push_targets(uuid, text, int) to service_role;
