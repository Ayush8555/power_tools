-- 0021 Security round 3 (findings C1–C8 of the third attack round).
-- Every new function is revoked from public/anon unless the app calls it (hosted Supabase grants EXECUTE to anon by default).

-- ============================================================================================
-- C1 pre-registration takeover: an unconfirmed sign-up must not hold an email for ever
--  1. unconfirmed sign-ups (code expired, linked to nothing) are removed after 20 minutes:
--     by pg_cron where available, and on the way in every sign-up / confirmation / app sign-up attempt;
--  2. the app sets the typed password again right after the email code and signs out other sessions;
--  3. the app then calls refresh_my_signup() with what the person typed, which rebuilds the fresh customer row.
-- ============================================================================================
create or replace function public._purge_stale_signups(p_email text default null, p_limit int default 50) returns int
language plpgsql security definer set search_path = public, auth as $$
declare u uuid; n int := 0;
begin
  for u in
    select x.id from auth.users x
    where x.email_confirmed_at is null and x.invited_at is null and x.created_at < now() - interval '20 minutes'
      and (p_email is null or lower(x.email) = lower(trim(p_email)))
      and not exists (select 1 from public.customer_users cu where cu.auth_user_id = x.id)
      and not exists (select 1 from public.admins a where a.auth_user_id = x.id)
    order by x.created_at limit greatest(p_limit, 1)
    for update skip locked
  loop
    begin
      delete from auth.users where id = u;
      n := n + 1;
    exception when others then null;   -- something still points at it: leave it
    end;
  end loop;
  return n;
end $$;
revoke execute on function public._purge_stale_signups(text, int) from public, anon, authenticated;

-- Called by the app just before signUp: a stale sign-up for that email (code long expired) no longer blocks it.
-- Same empty answer whether or not anything was removed.
create or replace function public.release_stale_signup(p_email text) returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_email is null or length(p_email) > 254 then return; end if;
  perform public._purge_stale_signups(p_email, 1);
  perform public._purge_stale_signups(null, 20);
end $$;
revoke execute on function public.release_stale_signup(text) from public;
grant execute on function public.release_stale_signup(text) to anon, authenticated;

-- The panel / edge functions: is this email free, signing up right now, stale, or taken?
create or replace function public.signup_state(p_email text) returns text
language sql stable security definer set search_path = public, auth as $$
  select coalesce((
    select case
      when exists (select 1 from public.customer_users cu where cu.auth_user_id = u.id)
        or exists (select 1 from public.admins a where a.auth_user_id = u.id)
        or u.email_confirmed_at is not null or u.invited_at is not null then 'taken'
      when u.created_at < now() - interval '20 minutes' then 'stale'
      else 'pending' end
    from auth.users u where lower(u.email) = lower(trim(p_email)) order by u.created_at desc limit 1), 'free')
$$;
revoke execute on function public.signup_state(text) from public, anon, authenticated;
grant execute on function public.signup_state(text) to service_role;

-- B9's helper uses the same 20-minute window now (the email code is valid 10 minutes).
create or replace function public.stale_signup(p_email text) returns uuid
language sql stable security definer set search_path = public, auth as $$
  select u.id from auth.users u
  where lower(u.email) = lower(trim(p_email)) and u.email_confirmed_at is null and u.invited_at is null
    and u.created_at < now() - interval '20 minutes'
    and not exists (select 1 from public.customer_users cu where cu.auth_user_id = u.id)
    and not exists (select 1 from public.admins a where a.auth_user_id = u.id)
  limit 1
$$;
revoke execute on function public.stale_signup(text) from public, anon, authenticated;
grant execute on function public.stale_signup(text) to service_role;

-- Sign-up trigger (0018) plus the opportunistic clean-up.
create or replace function public.handle_new_auth_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb); inv public.staff_invites;
begin
  perform public._purge_stale_signups(null, 20);
  -- admin logins are made by the panel's server action (service role); they never get a customer row
  if coalesce(lower(m->>'is_admin') = 'true', false) then return new; end if;

  if m ? 'staff_invite' then
    select * into inv from public.staff_invites
    where token = m->>'staff_invite' and lower(email) = lower(new.email) and used_at is null and expires_at > now()
    for update;
    if not found then raise exception 'staff_invite_invalid' using errcode = '42501'; end if;
    if (select count(*) from public.customer_users where customer_id = inv.customer_id) >= 20 then
      raise exception 'too_many_users' using errcode = '23514';
    end if;
    insert into public.customer_users(customer_id, auth_user_id, name, phone, email, role)
    values (inv.customer_id, new.id, inv.name, inv.phone, new.email, 'staff');
    update public.staff_invites set used_at = now() where id = inv.id;
    return new;
  end if;

  if new.email_confirmed_at is not null then
    perform public._create_customer(new.id, new.email, m);   -- made already confirmed (seed / admin API)
  else
    perform public._check_signup(m);   -- tell the app at once about a bad or used mobile number
  end if;
  return new;
end $$;

-- Confirmation: build the customer from the sign-up data if it is usable. If it is not (number taken meanwhile,
-- or data that was not the person's own), the email code still works and refresh_my_signup() builds the row.
create or replace function public.handle_auth_user_confirmed() returns trigger
language plpgsql security definer set search_path = public as $$
declare m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
begin
  perform public._purge_stale_signups(null, 20);
  if coalesce(lower(m->>'is_admin') = 'true', false) or m ? 'staff_invite' then return new; end if;
  if exists (select 1 from public.customer_users where auth_user_id = new.id) then return new; end if;
  begin
    perform public._create_customer(new.id, new.email, m);
  exception when others then
    raise notice 'customer not created at confirmation: %', sqlerrm;
  end;
  return new;
end $$;
revoke execute on function public.handle_new_auth_user(), public.handle_auth_user_confirmed() from public, anon, authenticated;

-- The app calls this right after the email code with what the person typed on the sign-up form.
-- * no customer yet (sign-up data was refused, or carried is_admin / a dead invite): the customer is created now;
-- * a fresh own account (made in the last 30 minutes, nothing booked, no staff, not yet approved): it is rebuilt
--   from the typed data, so details someone else typed into an earlier sign-up for this email are replaced;
-- * anything older or already in use: nothing changes.
create or replace function public.refresh_my_signup(p_data jsonb) returns jsonb
language plpgsql security definer set search_path = public, auth as $$
declare uid uuid := auth.uid(); u auth.users; cu public.customer_users; c public.customers; m jsonb; ph text; k text; photo text; lang text;
begin
  if uid is null then raise exception 'not_signed_in'; end if;
  if current_setting('transaction_read_only') = 'on' then raise exception 'use_post'; end if;
  select * into u from auth.users where id = uid;
  if not found or u.email_confirmed_at is null then raise exception 'not_allowed'; end if;
  if exists (select 1 from public.admins where auth_user_id = uid) then return jsonb_build_object('changed', false); end if;
  if jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text) > 4000 then raise exception 'bad_data'; end if;
  m := p_data - 'is_admin' - 'staff_invite' - 'staff_of';

  select * into cu from public.customer_users where auth_user_id = uid order by created_at limit 1;
  if not found then
    if coalesce(u.raw_user_meta_data, '{}'::jsonb) ? 'staff_invite' then return jsonb_build_object('changed', false); end if;
    perform public._create_customer(uid, u.email, m);
    return jsonb_build_object('changed', true, 'created', true);
  end if;

  select * into c from public.customers where id = cu.customer_id for update;
  if cu.role <> 'owner' or c.created_at < now() - interval '30 minutes' or c.status not in ('active', 'pending_approval')
     or c.price_category_id is not null or c.approved_at is not null
     or exists (select 1 from public.bookings where customer_id = c.id)
     or (select count(*) from public.customer_users where customer_id = c.id) > 1 then
    return jsonb_build_object('changed', false);
  end if;

  ph := public.indian_mobile(m->>'phone');
  if ph is null then raise exception 'mobile: a valid 10-digit Indian mobile number is required' using errcode = '23514'; end if;
  if exists (select 1 from public.customers where phone = ph and status <> 'deleted' and id <> c.id) then
    raise exception 'mobile: this mobile number is already registered' using errcode = '23505';
  end if;
  perform public._chk_len(m->>'owner_name', 120, 'owner_name');
  perform public._chk_len(m->>'firm_name', 160, 'firm_name');
  perform public._chk_len(m->>'address', 300, 'address');
  perform public._chk_len(m->>'city', 80, 'city');
  perform public._chk_len(m->>'state', 80, 'state');
  perform public._chk_len(m->>'pincode', 10, 'pincode');
  if not public._gstin_ok(m->>'gstin') then raise exception 'bad_gstin' using errcode = '23514'; end if;
  k := case when m->>'kind' = 'wholesale' then 'wholesale' else 'retail' end;
  photo := case when public._own_photo_path(m->>'shop_photo_url', uid) then m->>'shop_photo_url' end;
  lang := case when m->>'language' in ('en','hi','te','hi-Latn') then m->>'language' else c.language end;
  update public.customers set type = k, requested_type = k,
    firm_name = nullif(trim(m->>'firm_name'), ''), owner_name = coalesce(nullif(trim(m->>'owner_name'), ''), split_part(u.email, '@', 1)),
    phone = ph, city = nullif(trim(m->>'city'), ''), state = nullif(trim(m->>'state'), ''), pincode = nullif(trim(m->>'pincode'), ''),
    gstin = nullif(upper(trim(m->>'gstin')), ''), address = nullif(trim(m->>'address'), ''), shop_photo_url = photo, language = lang,
    status = case when k = 'retail' then 'active' else 'pending_approval' end
  where id = c.id;
  update public.customer_users set name = coalesce(nullif(trim(m->>'owner_name'), ''), split_part(u.email, '@', 1)), phone = ph
  where id = cu.id;
  return jsonb_build_object('changed', true);
end $$;
revoke execute on function public.refresh_my_signup(jsonb) from public, anon;
grant execute on function public.refresh_my_signup(jsonb) to authenticated;

-- pg_cron (Supabase: Database → Extensions → pg_cron) removes stale sign-ups every 5 minutes.
do $$ begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron;
    perform cron.schedule('purge-stale-signups', '*/5 * * * *', 'select public._purge_stale_signups(null, 500)');
  end if;
exception when others then
  raise notice 'pg_cron not set up here (%); stale sign-ups are still removed on every sign-up.', sqlerrm;
end $$;

-- ============================================================================================
-- C5 the owner-email throttle: anonymous alerts (web deletion form) have their own bucket
-- ============================================================================================
alter table public.admin_alerts add column if not exists email_key text;
create or replace function public.kick_alert_email() returns trigger
language plpgsql security definer set search_path = public as $$
declare k text := new.kind || case when auth.uid() is null then ':anon' else '' end;
begin
  update public.admin_alerts set email_key = k where id = new.id;
  if exists (select 1 from public.admin_alerts where email_key = k and id <> new.id and emailed_at > now() - interval '10 minutes') then
    return new;
  end if;
  update public.admin_alerts set emailed_at = now() where id = new.id;
  perform public.call_function('notify-order', jsonb_build_object('alert_id', new.id));
  return new;
end $$;
revoke execute on function public.kick_alert_email() from public, anon, authenticated;
create index if not exists admin_alerts_email_key on public.admin_alerts (email_key, emailed_at);

-- ============================================================================================
-- C7 read state per panel user: marking an alert read no longer hides it from the others
-- ============================================================================================
create table if not exists public.admin_alert_reads (
  alert_id uuid not null references public.admin_alerts(id) on delete cascade,
  admin_id uuid not null references public.admins(id) on delete cascade,
  read_at timestamptz not null default now(),
  primary key (alert_id, admin_id)
);
alter table public.admin_alert_reads enable row level security;
revoke all on public.admin_alert_reads from public, anon, authenticated;
grant select on public.admin_alert_reads to authenticated;
drop policy if exists admin_alert_reads_own on public.admin_alert_reads;
create policy admin_alert_reads_own on public.admin_alert_reads for select using (admin_id = public.current_admin_id());

revoke update on public.admin_alerts from authenticated;
drop policy if exists admin_alerts_mark_read on public.admin_alerts;

-- p_id null: every alert of the last 90 days
create or replace function public.mark_alerts_read(p_id uuid default null) returns void
language plpgsql security definer set search_path = public as $$
declare aid uuid := public.assert_admin();
begin
  insert into public.admin_alert_reads(alert_id, admin_id)
  select a.id, aid from public.admin_alerts a
  where (p_id is null and a.created_at > now() - interval '90 days') or a.id = p_id
  on conflict do nothing;
end $$;
revoke execute on function public.mark_alerts_read(uuid) from public, anon;
grant execute on function public.mark_alerts_read(uuid) to authenticated;

-- ============================================================================================
-- C2 C3 challans one at a time per customer; remaining only of the chosen bookings; discount capped
-- C4 coupon checks refuse read-only (GET) calls; wrong codes count in place_booking too
-- ============================================================================================
create or replace function public.generate_challan(p_customer uuid, p_booking_ids uuid[], p_items jsonb, p_date date,
  p_transport text, p_vehicle text, p_lr text, p_notes text, p_visible boolean default true) returns jsonb
language plpgsql security definer set search_path = public as $$
declare aid uuid := public.assert_admin(); mgr boolean := public.is_manager(); items jsonb; tq int; ta numeric; disc numeric := 0;
        no text; cid uuid; bno text; ln jsonb; today date := (now() at time zone 'Asia/Kolkata')::date;
        d date := coalesce(p_date, (now() at time zone 'Asia/Kolkata')::date);
        bids uuid[] := array(select distinct x from unnest(coalesce(p_booking_ids, '{}'::uuid[])) x where x is not null);
        bsub numeric; bdisc numeric; lft jsonb; given numeric;
begin
  if not exists(select 1 from public.customers where id = p_customer) then raise exception 'not_found'; end if;
  if d > today + 1 or d < today - 45 then raise exception 'bad_date'; end if;
  perform public._chk_len(p_transport, 120, 'transport');
  perform public._chk_len(p_vehicle, 40, 'vehicle');
  perform public._chk_len(p_lr, 60, 'lr');
  perform public._chk_len(p_notes, 1000, 'notes');
  if cardinality(bids) > 50 then raise exception 'too_many_items'; end if;
  if (select count(*) from public.bookings where id = any(bids)) <> cardinality(bids) then raise exception 'not_found'; end if;
  if exists(select 1 from public.bookings where id = any(bids) and customer_id <> p_customer) then
    raise exception 'bookings_of_one_customer_only';
  end if;
  -- C2: all challans of one customer are made one after the other (bookings that share a challan are covered too)
  perform pg_advisory_xact_lock(hashtext('generate_challan'), hashtext(p_customer::text));
  perform 1 from public.bookings where id = any(bids) order by id for update;
  if exists(select 1 from public.bookings where id = any(bids) and status in ('cancelled', 'completed')) then
    raise exception 'booking_closed';
  end if;
  if not mgr and exists(select 1 from public.bookings where id = any(bids) and status = 'pending') then
    raise exception 'confirm_first';
  end if;

  -- C3: what the chosen bookings still have to send, per code and rate: their own items, less every unit of every
  -- earlier challan that lists any of them (a joint challan counts in full; never more than booked)
  select coalesce(jsonb_agg(jsonb_build_object('code', c.code, 'rate', c.rate, 'name', c.name, 'q', c.q - coalesce(u.q, 0))), '[]'::jsonb)
  into lft
  from (select i.code, i.unit_price rate, min(i.name) name,
               sum(case when b.status = 'cancelled' then 0
                        when b.status in ('dispatched', 'completed') then i.qty_dispatched else i.qty_ordered end)::int q
        from public.booking_items i join public.bookings b on b.id = i.booking_id
        where b.id = any(bids) group by 1, 2) c
  left join (select x->>'code' code, (x->>'rate')::numeric rate, sum((x->>'qty')::int)::int q
             from public.challans ch, jsonb_array_elements(ch.items) x
             where not ch.is_cancelled and ch.booking_ids && bids and cardinality(bids) > 0 group by 1, 2) u
    on u.code = c.code and u.rate = c.rate;

  if p_items is not null and jsonb_typeof(p_items) = 'array' and jsonb_array_length(p_items) > 0 then
    if jsonb_array_length(p_items) > 500 then raise exception 'too_many_items'; end if;
    for ln in select * from jsonb_array_elements(p_items) loop
      if (ln->>'qty') !~ '^-?[0-9]{1,9}$' or (ln->>'qty')::int < 0 or (ln->>'qty')::int > 100000 then raise exception 'bad_qty:%', coalesce(ln->>'code', '?'); end if;
      if (ln->>'rate') !~ '^-?[0-9]{1,10}(\.[0-9]+)?$' or (ln->>'rate')::numeric < 0 or (ln->>'rate')::numeric > 10000000 then
        raise exception 'bad_rate:%', coalesce(ln->>'code', '?');
      end if;
      perform public._chk_len(ln->>'code', 40, 'code');
      perform public._chk_len(ln->>'name', 200, 'name');
    end loop;
    if not mgr then
      -- dispatch: only lines of the chosen bookings, at their booked price, up to what is still to be sent
      if cardinality(bids) = 0 then raise exception 'not_allowed'; end if;
      if exists (
        with req as (select x->>'code' code, (x->>'rate')::numeric rate, sum((x->>'qty')::int) q
                     from jsonb_array_elements(p_items) x where (x->>'qty')::int > 0 group by 1, 2)
        select 1 from req left join jsonb_to_recordset(lft) l(code text, rate numeric, name text, q int) on l.code = req.code and l.rate = req.rate where l.q is null or req.q > l.q)
      then raise exception 'not_allowed'; end if;
    elsif cardinality(bids) > 0 then
      -- manager: codes of the chosen bookings may not go beyond what is still to be sent (any rate); extra lines are free
      if exists (
        with req as (select x->>'code' code, sum((x->>'qty')::int) q from jsonb_array_elements(p_items) x
                     where (x->>'qty')::int > 0 group by 1),
             lc as (select l.code, sum(l.q) q from jsonb_to_recordset(lft) l(code text, rate numeric, name text, q int) group by 1)
        select 1 from req join lc on lc.code = req.code where req.q > greatest(lc.q, 0))
      then raise exception 'more_than_booked'; end if;
    end if;
    select jsonb_agg(jsonb_build_object('code', x->>'code',
                     'name', case when mgr then x->>'name' else coalesce((select l.name from jsonb_to_recordset(lft) l(code text, rate numeric, name text, q int) where l.code = x->>'code' limit 1), x->>'name') end,
                     'qty', (x->>'qty')::int,
                     'rate', (x->>'rate')::numeric, 'amount', round((x->>'qty')::int * (x->>'rate')::numeric, 2)))
    into items from jsonb_array_elements(p_items) x where (x->>'qty')::int > 0;
  else
    if cardinality(bids) = 0 then raise exception 'no_items'; end if;
    select jsonb_agg(jsonb_build_object('code', l.code, 'name', l.name, 'qty', l.q, 'rate', l.rate, 'amount', round(l.rate * l.q, 2))
                     order by l.code)
    into items from jsonb_to_recordset(lft) l(code text, rate numeric, name text, q int)
    where l.q > 0 and exists (select 1 from public.booking_items i where i.booking_id = any(bids) and i.code = l.code and i.unit_price = l.rate);
    if items is null then raise exception 'already_challaned'; end if;
  end if;
  if items is null then raise exception 'no_items'; end if;
  select sum((x->>'qty')::int), sum((x->>'amount')::numeric) into tq, ta from jsonb_array_elements(items) x;
  -- B7: the bookings' coupon and extra discount, shared out by value
  if cardinality(bids) > 0 then
    select coalesce(sum(subtotal), 0), coalesce(sum(coalesce(extra_discount_amt, 0) + coalesce(coupon_discount_amt, 0)), 0)
    into bsub, bdisc from public.bookings where id = any(bids);
    if bsub > 0 and bdisc > 0 then disc := round(bdisc * ta / bsub, 2); end if;
    -- C3: all challans of these bookings together never give more than the bookings' coupon + extra discount
    select coalesce(sum(discount_amt), 0) into given from public.challans where not is_cancelled and booking_ids && bids;
    disc := least(disc, greatest(bdisc - given, 0));
  end if;
  disc := least(greatest(disc, 0), ta);
  no := public._next_challan_no(d);
  insert into public.challans(challan_no, customer_id, booking_ids, date, items, total_qty, total_amount, discount_amt, net_amount,
                              transport, vehicle_no, lr_no, notes, visible_to_customer, by_admin_id)
  values (no, p_customer, bids, d, items, tq, ta, disc, ta - disc,
          p_transport, p_vehicle, p_lr, p_notes, p_visible, aid)
  returning id into cid;
  if p_visible and cardinality(bids) > 0 then
    select string_agg('#' || booking_no, ', ') into bno from public.bookings where id = any(bids);
    perform public.notify_customer(p_customer, 'push_challan_ready', jsonb_build_object('challan', no, 'no', ltrim(bno, '#')),
      'order', 'booking', bids[1]::text);
  end if;
  return jsonb_build_object('id', cid, 'challan_no', no);
end $$;

create or replace function public.cart_summary(p_coupon text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me record; sub numeric; saved numeric; items int; qty int; cpn numeric := 0; cpn_err text;
begin
  select * into me from public._me();
  if not found then raise exception 'account_not_active'; end if;
  select coalesce(sum(round(round(public._base_price(ci.product_id, me.ctype, me.price_category_id) * (1 - me.disc/100), 2) * ci.qty, 2)), 0),
         coalesce(sum(round((public._base_price(ci.product_id, me.ctype, me.price_category_id)
                       - round(public._base_price(ci.product_id, me.ctype, me.price_category_id) * (1 - me.disc/100), 2)) * ci.qty, 2)), 0),
         count(*), coalesce(sum(ci.qty), 0)
  into sub, saved, items, qty
  from public.cart_items ci join public.v_catalogue v on v.id = ci.product_id
  where ci.customer_user_id = me.customer_user_id;
  if coalesce(trim(p_coupon), '') <> '' and current_setting('transaction_read_only') = 'on' then
    cpn_err := 'use_post';   -- C4: a GET call is read-only and could not count a wrong code, so it checks no code
  elsif coalesce(trim(p_coupon), '') <> '' and public._coupon_tries(me.customer_id) >= 20 then
    cpn_err := 'too_many_tries';
  else
    begin
      cpn := public._coupon_discount(p_coupon, sub, me.customer_id, me.ctype);
    exception when others then
      cpn := 0; cpn_err := sqlerrm;
      if cpn_err = 'coupon_invalid' then insert into public.coupon_tries(customer_id) values (me.customer_id); end if;
    end;
  end if;
  return jsonb_build_object('items', items, 'qty', qty, 'subtotal', sub, 'saved', saved,
    'coupon_discount', cpn, 'coupon_error', cpn_err, 'total', sub - cpn,
    'min_order_value', coalesce((public.setting('min_order_value'))::text::numeric, 0));
end $$;

create or replace function public.place_booking(p_note text default null, p_coupon text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me record; bid uuid; bno int; sub numeric := 0; saved numeric := 0; cpn numeric := 0; it record; n int := 0;
        min_val numeric := coalesce((public.setting('min_order_value'))::text::numeric, 0);
        block_stock boolean := coalesce((public.setting('block_orders_above_stock'))::text::boolean, false);
        firm text;
begin
  if current_setting('transaction_read_only') = 'on' then raise exception 'use_post'; end if;   -- C4
  select * into me from public._me();
  if not found then raise exception 'account_not_active'; end if;
  perform public._chk_len(p_note, 500, 'note');
  -- one booking at a time per customer (owner and staff share limits and coupons)
  perform pg_advisory_xact_lock(hashtext('place_booking'), hashtext(me.customer_id::text));
  if (select count(*) from public.bookings where customer_id = me.customer_id and placed_at > now() - interval '1 minute') >= 10
     or (select count(*) from public.bookings where customer_id = me.customer_id and placed_at > now() - interval '1 day') >= 50 then
    raise exception 'too_many_requests';
  end if;
  -- B11: a customer who keeps trying wrong coupon codes is stopped for an hour
  if coalesce(trim(p_coupon), '') <> '' and public._coupon_tries(me.customer_id) >= 20 then raise exception 'too_many_tries'; end if;
  -- the coupon row is locked until this booking commits, so its use limits are counted one booking at a time
  if coalesce(trim(p_coupon), '') <> '' then
    -- C4: a wrong code counts as a try here too; the answer is returned (not raised) so the count is kept
    begin
      perform public._coupon_discount(p_coupon, 1e12, me.customer_id, me.ctype);
    exception when others then
      if sqlerrm = 'coupon_invalid' then
        insert into public.coupon_tries(customer_id) values (me.customer_id);
        return jsonb_build_object('error', 'coupon_invalid');
      end if;
    end;
    perform 1 from public.coupons where upper(code) = upper(trim(p_coupon)) for update;
  end if;

  -- lock the cart rows so a double tap cannot place two bookings
  perform 1 from public.cart_items where customer_user_id = me.customer_user_id for update;

  for it in
    select ci.product_id, ci.qty, ci.item_note, p.code, p.name_en, p.is_active, p.stock_qty, p.min_wholesale_qty,
           s.category_id, (me.ctype = 'retail' and p.show_to_retail) or (me.ctype = 'wholesale' and p.show_to_wholesale) as visible,
           public._base_price(p.id, me.ctype, me.price_category_id) as base
    from public.cart_items ci join public.products p on p.id = ci.product_id join public.subcategories s on s.id = p.subcategory_id
    where ci.customer_user_id = me.customer_user_id
  loop
    if not it.is_active or not it.visible then raise exception 'item_unavailable:%', it.code; end if;
    if me.ctype = 'wholesale' and it.qty < it.min_wholesale_qty then raise exception 'min_qty:%:%', it.code, it.min_wholesale_qty; end if;
    if block_stock and it.qty > it.stock_qty then raise exception 'not_enough_stock:%', it.code; end if;
    sub := sub + round(round(it.base * (1 - me.disc/100), 2) * it.qty, 2);
    saved := saved + round((it.base - round(it.base * (1 - me.disc/100), 2)) * it.qty, 2);
    n := n + 1;
  end loop;
  if n = 0 then raise exception 'cart_empty'; end if;
  if sub < min_val then raise exception 'min_order_value:%', min_val; end if;
  cpn := public._coupon_discount(p_coupon, sub, me.customer_id, me.ctype);

  insert into public.bookings(customer_id, placed_by, cart_note, subtotal, special_discount_pct, special_discount_amt,
                              coupon_code, coupon_discount_amt, total_amount, price_basis)
  values (me.customer_id, me.customer_user_id, nullif(trim(p_note), ''), sub, me.disc, saved,
          nullif(upper(trim(p_coupon)), ''), cpn, sub - cpn,
          case when me.ctype = 'wholesale' then me.price_category_id::text else 'retail' end)
  returning id, booking_no into bid, bno;

  insert into public.booking_items(booking_id, product_id, code, name, category_id, unit_price, base_price, qty_ordered, item_note, line_total)
  select bid, p.id, p.code, p.name_en, s.category_id,
         round(public._base_price(p.id, me.ctype, me.price_category_id) * (1 - me.disc/100), 2),
         public._base_price(p.id, me.ctype, me.price_category_id),
         ci.qty, ci.item_note,
         round(round(public._base_price(p.id, me.ctype, me.price_category_id) * (1 - me.disc/100), 2) * ci.qty, 2)
  from public.cart_items ci join public.products p on p.id = ci.product_id join public.subcategories s on s.id = p.subcategory_id
  where ci.customer_user_id = me.customer_user_id;

  insert into public.booking_status_log(booking_id, status, remark) values (bid, 'pending', 'placed');
  delete from public.cart_items where customer_user_id = me.customer_user_id;

  perform public.notify_customer(me.customer_id, 'push_booking_placed',
    jsonb_build_object('no', bno, 'amount', public.inr(sub - cpn)), 'order', 'booking', bid::text);
  select coalesce(firm_name, owner_name) into firm from public.customers where id = me.customer_id;
  perform public.add_admin_alert('new_booking', format('New order #%s from %s', bno, upper(firm)), '/orders/' || bid);

  return jsonb_build_object('id', bid, 'booking_no', bno, 'total', sub - cpn);
end $$;
revoke execute on function public.generate_challan(uuid, uuid[], jsonb, date, text, text, text, text, boolean) from public, anon;
grant execute on function public.generate_challan(uuid, uuid[], jsonb, date, text, text, text, text, boolean) to authenticated;
revoke execute on function public.cart_summary(text), public.place_booking(text, text) from public, anon;
grant execute on function public.cart_summary(text), public.place_booking(text, text) to authenticated;
