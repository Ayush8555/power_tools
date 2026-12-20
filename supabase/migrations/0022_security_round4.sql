-- 0022 Security round 4 (findings D1–D7 of the fourth attack round).

-- ============================================================================================
-- D1 confirming an email makes the password typed before confirmation unusable.
-- GoTrue keeps the FIRST sign-up's password for an unconfirmed email. Whoever enters the code gets a session from
-- verify; only that session can now set a password (the app does it at once), so a password someone typed into an
-- earlier sign-up for this email never works. Not for invited logins (they set their password after the link), nor
-- for logins the server makes already confirmed (panel admins, seed / admin API). A password reset on a confirmed login is not affected.
-- ============================================================================================
create or replace function public._password_reset_on_confirm() returns trigger
language plpgsql security definer set search_path = public, auth as $$
begin
  -- only an email code / link confirmation: a confirmation email was sent (confirmation_sent_at). Logins the server
  -- makes already confirmed (admin API createUser with email_confirm, which GoTrue confirms in a second update) never had one.
  if old.email_confirmed_at is null and new.email_confirmed_at is not null and old.invited_at is null
     and old.confirmation_sent_at is not null
     and not coalesce(lower(new.raw_user_meta_data->>'is_admin') = 'true', false)
     and not exists (select 1 from public.admins a where a.auth_user_id = new.id) then
    -- a well-formed bcrypt hash of a random secret nobody knows
    new.encrypted_password := '$2a$10$' || substr(md5(random()::text || clock_timestamp()::text) || md5(gen_random_uuid()::text), 1, 53);
    -- no session can exist before confirmation, but never keep one across it
    if to_regclass('auth.sessions') is not null then
      execute 'delete from auth.sessions where user_id = $1' using new.id;
    end if;
  end if;
  return new;
end $$;
revoke execute on function public._password_reset_on_confirm() from public, anon, authenticated;
drop trigger if exists on_auth_user_confirming on auth.users;
create trigger on_auth_user_confirming before update of email_confirmed_at on auth.users
for each row execute function public._password_reset_on_confirm();

-- ============================================================================================
-- D5 the 20-minute clock starts at the last code sent; D2 unaccepted invites expire after 7 days
-- ============================================================================================
create or replace function public._purge_stale_signups(p_email text default null, p_limit int default 50) returns int
language plpgsql security definer set search_path = public, auth as $$
declare u uuid; n int := 0;
begin
  for u in
    select x.id from auth.users x
    where x.email_confirmed_at is null
      and ((x.invited_at is null and greatest(x.created_at, coalesce(x.confirmation_sent_at, x.created_at)) < now() - interval '20 minutes')
           or x.invited_at < now() - interval '7 days')
      and (p_email is null or lower(x.email) = lower(trim(p_email)))
      and not exists (select 1 from public.customer_users cu where cu.auth_user_id = x.id)
      and not exists (select 1 from public.admins a where a.auth_user_id = x.id)
    order by x.created_at limit greatest(p_limit, 1)
    for update skip locked
  loop
    begin
      delete from auth.users where id = u;
      n := n + 1;
    exception when others then null;
    end;
  end loop;
  return n;
end $$;
revoke execute on function public._purge_stale_signups(text, int) from public, anon, authenticated;

create or replace function public.stale_signup(p_email text) returns uuid
language sql stable security definer set search_path = public, auth as $$
  select u.id from auth.users u
  where lower(u.email) = lower(trim(p_email)) and u.email_confirmed_at is null
    and ((u.invited_at is null and greatest(u.created_at, coalesce(u.confirmation_sent_at, u.created_at)) < now() - interval '20 minutes')
         or u.invited_at < now() - interval '7 days')
    and not exists (select 1 from public.customer_users cu where cu.auth_user_id = u.id)
    and not exists (select 1 from public.admins a where a.auth_user_id = u.id)
  limit 1
$$;
revoke execute on function public.stale_signup(text) from public, anon, authenticated;
grant execute on function public.stale_signup(text) to service_role;

create or replace function public.signup_state(p_email text) returns text
language sql stable security definer set search_path = public, auth as $$
  select coalesce((
    select case
      when exists (select 1 from public.customer_users cu where cu.auth_user_id = u.id)
        or exists (select 1 from public.admins a where a.auth_user_id = u.id)
        or u.email_confirmed_at is not null then 'taken'
      when public.stale_signup(u.email) is not null then 'stale'
      else 'pending' end
    from auth.users u where lower(u.email) = lower(trim(p_email)) order by u.created_at desc limit 1), 'free')
$$;
revoke execute on function public.signup_state(text) from public, anon, authenticated;
grant execute on function public.signup_state(text) to service_role;

-- ============================================================================================
-- D2 staff are linked only when the invited person accepts (web page after the invite link)
-- ============================================================================================
create or replace function public.handle_new_auth_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb); inv public.staff_invites;
begin
  perform public._purge_stale_signups(null, 20);
  if coalesce(lower(m->>'is_admin') = 'true', false) then return new; end if;

  if m ? 'staff_invite' then
    -- the token must be live and for this email; the link to the firm is made only by accept_staff_invite()
    select * into inv from public.staff_invites
    where token = m->>'staff_invite' and lower(email) = lower(new.email) and used_at is null and expires_at > now();
    if not found then raise exception 'staff_invite_invalid' using errcode = '42501'; end if;
    return new;
  end if;

  if new.email_confirmed_at is not null then
    perform public._create_customer(new.id, new.email, m);
  else
    perform public._check_signup(m);
  end if;
  return new;
end $$;
revoke execute on function public.handle_new_auth_user() from public, anon, authenticated;

-- What the invite page shows: the firm that invited this login (or nothing).
create or replace function public.staff_invite_info() returns jsonb
language sql stable security definer set search_path = public, auth as $$
  select jsonb_build_object('firm', coalesce(c.firm_name, c.owner_name), 'name', i.name, 'email', i.email)
  from auth.users u
  join public.staff_invites i on i.token = u.raw_user_meta_data->>'staff_invite' and lower(i.email) = lower(u.email)
  join public.customers c on c.id = i.customer_id
  where u.id = auth.uid() and i.used_at is null and i.expires_at > now()
    and not exists (select 1 from public.customer_users cu where cu.auth_user_id = u.id)
$$;
revoke execute on function public.staff_invite_info() from public, anon;
grant execute on function public.staff_invite_info() to authenticated;

create or replace function public.accept_staff_invite() returns jsonb
language plpgsql security definer set search_path = public, auth as $$
declare uid uuid := auth.uid(); u auth.users; inv public.staff_invites; c public.customers;
begin
  if uid is null then raise exception 'not_signed_in'; end if;
  select * into u from auth.users where id = uid;
  if not found or u.email_confirmed_at is null then raise exception 'not_allowed'; end if;
  if exists (select 1 from public.customer_users where auth_user_id = uid) then raise exception 'already_has_account'; end if;
  if exists (select 1 from public.admins where auth_user_id = uid) then raise exception 'not_allowed'; end if;
  select * into inv from public.staff_invites
  where token = u.raw_user_meta_data->>'staff_invite' and lower(email) = lower(u.email) and used_at is null and expires_at > now()
  for update;
  if not found then raise exception 'invite_expired'; end if;
  select * into c from public.customers where id = inv.customer_id;
  if not found or c.status <> 'active' then raise exception 'invite_expired'; end if;
  if (select count(*) from public.customer_users where customer_id = inv.customer_id) >= 20 then
    raise exception 'too_many_users' using errcode = '23514';
  end if;
  insert into public.customer_users(customer_id, auth_user_id, name, phone, email, role)
  values (inv.customer_id, uid, inv.name, inv.phone, u.email, 'staff');
  update public.staff_invites set used_at = now() where id = inv.id;
  return jsonb_build_object('firm', coalesce(c.firm_name, c.owner_name));
end $$;
revoke execute on function public.accept_staff_invite() from public, anon;
grant execute on function public.accept_staff_invite() to authenticated;

-- ============================================================================================
-- D2 + D4 refresh_my_signup: someone who signs up normally on an invited email gets their own account and the
-- pending invite is dropped; at most 10 calls an hour, and a taken number is answered (not raised) so the
-- calls are always counted.
-- ============================================================================================
create table if not exists public.signup_refreshes (
  id bigint generated always as identity primary key,
  auth_user_id uuid not null,
  at timestamptz not null default now()
);
create index if not exists signup_refreshes_user_at on public.signup_refreshes (auth_user_id, at);
alter table public.signup_refreshes enable row level security;
revoke all on public.signup_refreshes from public, anon, authenticated;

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
  if (select count(*) from public.signup_refreshes where auth_user_id = uid and at > now() - interval '1 hour') >= 10 then
    raise exception 'too_many_requests';
  end if;
  insert into public.signup_refreshes(auth_user_id) values (uid);
  m := p_data - 'is_admin' - 'staff_invite' - 'staff_of';

  ph := public.indian_mobile(m->>'phone');
  if ph is null then return jsonb_build_object('changed', false, 'error', 'mobile_invalid'); end if;
  perform public._chk_len(m->>'owner_name', 120, 'owner_name');
  perform public._chk_len(m->>'firm_name', 160, 'firm_name');
  perform public._chk_len(m->>'address', 300, 'address');
  perform public._chk_len(m->>'city', 80, 'city');
  perform public._chk_len(m->>'state', 80, 'state');
  perform public._chk_len(m->>'pincode', 10, 'pincode');
  if not public._gstin_ok(m->>'gstin') then raise exception 'bad_gstin' using errcode = '23514'; end if;

  select * into cu from public.customer_users where auth_user_id = uid order by created_at limit 1;
  if not found then
    if exists (select 1 from public.customers where phone = ph and status <> 'deleted') then
      return jsonb_build_object('changed', false, 'error', 'mobile_in_use');
    end if;
    -- D2: a normal sign-up on an email that had an unaccepted staff invite: own account, invite dropped
    delete from public.staff_invites where lower(email) = lower(u.email) and used_at is null;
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
  if exists (select 1 from public.customers where phone = ph and status <> 'deleted' and id <> c.id) then
    return jsonb_build_object('changed', false, 'error', 'mobile_in_use');
  end if;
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

-- ============================================================================================
-- D3 challans: units already sent count per code, whatever rate they were sent at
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

  -- C3 + D3: what the chosen bookings still have to send. Their own items, less every unit of every earlier challan
  -- that lists any of them, counted per CODE (a challan at another rate still sent those units). What is left of a
  -- code is shared out over its booked rates, highest rate first.
  select coalesce(jsonb_agg(jsonb_build_object('code', z.code, 'rate', z.rate, 'name', z.name,
                                               'q', greatest(0, least(z.cap, z.rem - (z.cum - z.cap))))), '[]'::jsonb)
  into lft
  from (select c.code, c.rate, c.name, c.q cap,
               sum(c.q) over (partition by c.code) - coalesce(u.q, 0) rem,
               sum(c.q) over (partition by c.code order by c.rate desc rows between unbounded preceding and current row) cum
        from (select i.code, i.unit_price rate, min(i.name) name,
                     sum(case when b.status = 'cancelled' then 0
                              when b.status in ('dispatched', 'completed') then i.qty_dispatched else i.qty_ordered end)::int q
              from public.booking_items i join public.bookings b on b.id = i.booking_id
              where b.id = any(bids) group by 1, 2) c
        left join (select x->>'code' code, sum((x->>'qty')::int)::int q
                   from public.challans ch, jsonb_array_elements(ch.items) x
                   where not ch.is_cancelled and ch.booking_ids && bids and cardinality(bids) > 0 group by 1) u
          on u.code = c.code) z;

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
revoke execute on function public.generate_challan(uuid, uuid[], jsonb, date, text, text, text, text, boolean) from public, anon;
grant execute on function public.generate_challan(uuid, uuid[], jsonb, date, text, text, text, text, boolean) to authenticated;

-- D2: the dealer's user list also shows invites that are not accepted yet (they are no login of the firm until then)
create or replace function public.my_staff() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce((select jsonb_agg(x order by x->>'sort', x->>'at') from (
    select jsonb_build_object('id', cu.id, 'name', cu.name, 'phone', cu.phone, 'email', cu.email, 'role', cu.role, 'is_active', cu.is_active,
                              'sort', case cu.role when 'owner' then '0' else '1' end, 'at', cu.created_at) x
    from public.customer_users cu where cu.customer_id = public.current_customer_id()
    union all
    select jsonb_build_object('id', i.id, 'name', i.name, 'phone', i.phone, 'email', i.email, 'role', 'invited', 'is_active', false,
                              'sort', '2', 'at', i.created_at)
    from public.staff_invites i where i.customer_id = public.current_customer_id() and i.used_at is null and i.expires_at > now()) s), '[]'::jsonb)
$$;
revoke execute on function public.my_staff() from public, anon;
grant execute on function public.my_staff() to authenticated;
