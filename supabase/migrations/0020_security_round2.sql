-- 0020 Security round 2 (findings B1–B11 of the second attack round).
-- Every new function is revoked from public/anon (hosted Supabase grants EXECUTE to anon by default).

-- ============================================================================================
-- B1 customer logins and admin logins never mix
-- The panel only switches a customer login on/off; linking a login to a firm happens only in
-- the sign-up / invite triggers (security definer). A login that is an admin can never be
-- linked to a customer, and an admin can never be made from a customer login.
-- ============================================================================================
revoke insert, update, delete on public.customer_users from anon, authenticated;
grant update (is_active) on public.customer_users to authenticated;   -- the panel only switches logins on/off

create or replace function public._customer_user_not_admin() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.auth_user_id is not null and exists (select 1 from public.admins where auth_user_id = new.auth_user_id) then
    raise exception 'admin_login' using errcode = '42501';
  end if;
  return new;
end $$;
revoke execute on function public._customer_user_not_admin() from public, anon, authenticated;
drop trigger if exists customer_users_not_admin on public.customer_users;
create trigger customer_users_not_admin before insert or update of auth_user_id on public.customer_users
  for each row execute function public._customer_user_not_admin();

create or replace function public._admin_not_customer() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if new.auth_user_id is not null and exists (select 1 from public.customer_users where auth_user_id = new.auth_user_id) then
    raise exception 'customer_login' using errcode = '42501';
  end if;
  return new;
end $$;
revoke execute on function public._admin_not_customer() from public, anon, authenticated;
drop trigger if exists admins_not_customer on public.admins;
create trigger admins_not_customer before insert or update of auth_user_id on public.admins
  for each row execute function public._admin_not_customer();

-- Existing mix-ups (none expected) are unlinked so the panel can never delete an admin login through a customer.
update public.customer_users set is_active = false where auth_user_id in (select auth_user_id from public.admins where auth_user_id is not null);

-- The logins the panel may remove after a completed deletion: only customer logins of that request, never an admin.
create or replace function public.deletion_logins(p_req uuid) returns setof uuid
language sql stable security definer set search_path = public as $$
  select cu.auth_user_id from public.deletion_requests r
  join public.customer_users cu on (r.customer_user_id is not null and cu.id = r.customer_user_id)
                                or (r.customer_user_id is null and cu.customer_id = r.customer_id)
  where r.id = p_req and r.processed_at is not null and cu.auth_user_id is not null
    and not exists (select 1 from public.admins a where a.auth_user_id = cu.auth_user_id)
$$;
revoke execute on function public.deletion_logins(uuid) from public, anon, authenticated;
grant execute on function public.deletion_logins(uuid) to service_role;

-- complete_deletion (from 0018): device tokens of an admin login are never touched.
create or replace function public.complete_deletion(p_req uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare aid uuid := public.assert_admin('manager'); r public.deletion_requests; c public.customers; su uuid;
begin
  select * into r from public.deletion_requests where id = p_req and processed_at is null for update;
  if not found then raise exception 'not_found'; end if;
  if not r.verified and (r.customer_id is not null or r.customer_user_id is not null) then
    raise exception 'unverified_request';
  end if;
  if r.customer_user_id is not null then
    -- staff login only: the firm's account and its other users stay
    select auth_user_id into su from public.customer_users where id = r.customer_user_id;
    update public.customer_users set name = 'Deleted user', phone = null, email = null, is_active = false where id = r.customer_user_id;
    delete from public.cart_items where customer_user_id = r.customer_user_id;
    delete from public.notification_reads where customer_user_id = r.customer_user_id;
    delete from public.reminder_views where customer_user_id = r.customer_user_id;
    delete from public.reminder_dismissals where customer_user_id = r.customer_user_id;
    if su is not null and not exists (select 1 from public.admins where auth_user_id = su) then
      delete from public.device_tokens where auth_user_id = su;
    end if;
    update public.deletion_requests set email = null, processed_at = now(), processed_by = aid where id = p_req;
    perform public.log_action('complete_deletion_staff', 'customer_users', r.customer_user_id, null);
    return r.customer_id;
  end if;
  select * into c from public.customers where id = r.customer_id;
  if found then
    update public.customers set status = 'deleted', firm_name = 'Deleted customer #' || c.customer_code, owner_name = 'Deleted customer',
      email = null, phone = null, alt_phone = null, address = null, city = null, state = null, pincode = null, gstin = null,
      photo_url = null, shop_photo_url = null, price_category_id = null, special_discount_pct = 0,
      device_model = null, wholesale_application = null where id = c.id;
    update public.customer_users set name = 'Deleted user', phone = null, email = null, is_active = false where customer_id = c.id;
    delete from public.cart_items where customer_user_id in (select id from public.customer_users where customer_id = c.id);
    delete from public.notification_reads where customer_user_id in (select id from public.customer_users where customer_id = c.id);
    delete from public.reminder_views where customer_user_id in (select id from public.customer_users where customer_id = c.id);
    delete from public.reminder_dismissals where customer_user_id in (select id from public.customer_users where customer_id = c.id);
    delete from public.stock_alerts where customer_id = c.id;
    delete from public.support_tickets where customer_id = c.id;
    delete from public.profile_change_requests where customer_id = c.id;
    delete from public.customer_notes where customer_id = c.id;
    delete from public.notifications where customer_id = c.id;
    delete from public.staff_invites where customer_id = c.id;
    delete from public.device_tokens where auth_user_id in (select auth_user_id from public.customer_users where customer_id = c.id)
      and auth_user_id not in (select auth_user_id from public.admins where auth_user_id is not null);
    update public.deletion_requests set email = null, processed_at = now(), processed_by = aid
    where customer_id = c.id and processed_at is null and id <> p_req;
  end if;
  update public.deletion_requests set email = null where id = p_req;
  update public.deletion_requests set processed_at = now(), processed_by = aid where id = p_req;
  perform public.log_action('complete_deletion', 'customers', r.customer_id, null);
  return r.customer_id;
end $$;

-- ============================================================================================
-- B8 a staff login the owner switched off can still ask to delete itself (Play account-deletion rule)
-- ============================================================================================
create or replace function public.request_account_deletion(p_source text default 'app') returns void
language plpgsql security definer set search_path = public as $$
declare me public.customer_users; em text;
begin
  -- the active link first; a switched-off staff link is still the person's own login
  select * into me from public.customer_users where auth_user_id = auth.uid()
  order by is_active desc, created_at desc limit 1;
  if not found then raise exception 'not_found'; end if;
  if coalesce(p_source, 'app') not in ('app', 'web') then raise exception 'bad_source'; end if;
  if me.role = 'owner' then
    if not me.is_active then raise exception 'not_found'; end if;   -- firm already deleted
    select email into em from public.customers where id = me.customer_id;
    if not exists (select 1 from public.deletion_requests where customer_id = me.customer_id and customer_user_id is null
                   and verified and processed_at is null) then
      insert into public.deletion_requests(customer_id, email, source, verified) values (me.customer_id, em, coalesce(p_source, 'app'), true);
      perform public.add_admin_alert('deletion_request', 'Account deletion request', '/settings/deletion');
    end if;
  else
    -- already removed (anonymised) staff logins have nothing left to delete
    if exists (select 1 from public.deletion_requests where customer_user_id = me.id and processed_at is not null) then
      raise exception 'not_found';
    end if;
    if not exists (select 1 from public.deletion_requests where customer_user_id = me.id and processed_at is null) then
      insert into public.deletion_requests(customer_id, customer_user_id, email, source, verified)
      values (me.customer_id, me.id, me.email, coalesce(p_source, 'app'), true);
      perform public.add_admin_alert('deletion_request', 'Staff login deletion request', '/settings/deletion');
    end if;
  end if;
  delete from public.device_tokens where auth_user_id = auth.uid();
end $$;
revoke execute on function public.request_account_deletion(text) from public, anon;
grant execute on function public.request_account_deletion(text) to authenticated;

-- ============================================================================================
-- B4 the alert feed is written only by database functions; links are always panel paths
-- ============================================================================================
revoke insert, update, delete on public.admin_alerts from anon, authenticated;
grant update (read_at) on public.admin_alerts to authenticated;
drop policy if exists admin_alerts_admin on public.admin_alerts;
drop policy if exists admin_alerts_read on public.admin_alerts;
drop policy if exists admin_alerts_mark_read on public.admin_alerts;
create policy admin_alerts_read on public.admin_alerts for select using (public.is_admin());
create policy admin_alerts_mark_read on public.admin_alerts for update using (public.is_admin()) with check (public.is_admin());
alter table public.admin_alerts drop constraint if exists admin_alerts_link_path;
alter table public.admin_alerts add constraint admin_alerts_link_path
  check (link is null or (link ~ '^/([^/\\[:space:][:cntrl:]][^\\[:space:][:cntrl:]]*)?$' and length(link) <= 300)) not valid;

-- ============================================================================================
-- B2 owner emails: at most one per kind of alert every 10 minutes (the bell still shows every alert)
-- ============================================================================================
alter table public.admin_alerts add column if not exists emailed_at timestamptz;
create index if not exists admin_alerts_kind_emailed on public.admin_alerts (kind, emailed_at);
create or replace function public.kick_alert_email() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if exists (select 1 from public.admin_alerts where kind = new.kind and id <> new.id and emailed_at > now() - interval '10 minutes') then
    return new;
  end if;
  update public.admin_alerts set emailed_at = now() where id = new.id;
  perform public.call_function('notify-order', jsonb_build_object('alert_id', new.id));
  return new;
end $$;
revoke execute on function public.kick_alert_email() from public, anon, authenticated;

-- B2 per-customer limits on bookings (per day) and cancellations (per day)
create or replace function public.place_booking(p_note text default null, p_coupon text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me record; bid uuid; bno int; sub numeric := 0; saved numeric := 0; cpn numeric := 0; it record; n int := 0;
        min_val numeric := coalesce((public.setting('min_order_value'))::text::numeric, 0);
        block_stock boolean := coalesce((public.setting('block_orders_above_stock'))::text::boolean, false);
        firm text;
begin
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
grant execute on function public.place_booking(text, text) to authenticated;

create or replace function public.cancel_my_booking(p_id uuid, p_reason text default null) returns void
language plpgsql security definer set search_path = public as $$
declare b public.bookings; cid uuid := public.current_customer_id();
begin
  perform public._chk_len(trim(p_reason), 300, 'reason');
  select * into b from public.bookings where id = p_id and customer_id = cid for update;
  if not found then raise exception 'not_found'; end if;
  if b.status <> 'pending' then raise exception 'cannot_cancel'; end if;
  if (select count(*) from public.booking_status_log l join public.bookings bb on bb.id = l.booking_id
      where bb.customer_id = cid and l.status = 'cancelled' and l.by_admin_id is null and l.at > now() - interval '1 day') >= 10 then
    raise exception 'too_many_requests';
  end if;
  update public.bookings set status = 'cancelled', cancel_reason = coalesce(nullif(trim(p_reason), ''), 'Cancelled by customer'),
    cancelled_by = 'customer' where id = p_id;
  insert into public.booking_status_log(booking_id, status, remark) values (p_id, 'cancelled', 'by customer');
  perform public.notify_customer(b.customer_id, 'push_booking_cancelled',
    jsonb_build_object('no', b.booking_no, 'reason', coalesce(nullif(trim(p_reason), ''), '-')), 'order', 'booking', p_id::text);
  perform public.add_admin_alert('booking_cancelled', format('Booking #%s cancelled by customer', b.booking_no), '/orders/' || p_id);
end $$;
grant execute on function public.cancel_my_booking(uuid, text) to authenticated;

-- B2 web deletion without sign-in: requests for a real account are never blocked by a flood of made-up
-- emails; requests for emails without an account are capped (silently, same answer) and raise no alert.
create or replace function public.web_deletion_request(p_email text) returns void
language plpgsql security definer set search_path = public as $$
declare em text := lower(trim(p_email)); cid uuid;
begin
  if em is null or em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or length(em) > 200 then raise exception 'bad_email'; end if;
  -- same answer whether or not the email has an account, and whether or not it was already asked
  if exists (select 1 from public.deletion_requests where lower(email) = em and processed_at is null) then return; end if;
  if (select count(*) from public.deletion_requests where lower(email) = em and requested_at > now() - interval '1 day') >= 3 then return; end if;
  select id into cid from public.customers where lower(email) = em and status <> 'deleted' limit 1;
  if cid is null then
    if (select count(*) from public.deletion_requests where source = 'web' and not verified and customer_id is null
        and requested_at > now() - interval '1 hour') >= 100 then
      return;
    end if;
    insert into public.deletion_requests(customer_id, email, source, verified) values (null, em, 'web', false);
    return;
  end if;
  insert into public.deletion_requests(customer_id, email, source, verified) values (cid, em, 'web', false);
  perform public.add_admin_alert('deletion_request', 'Account deletion request (web, not verified)', '/settings/deletion');
end $$;
revoke execute on function public.web_deletion_request(text) from public;
grant execute on function public.web_deletion_request(text) to anon, authenticated;

-- ============================================================================================
-- B11 wrong coupon codes: 20 tries per customer per hour
-- ============================================================================================
create table if not exists public.coupon_tries (
  id bigint generated always as identity primary key,
  customer_id uuid not null references public.customers(id) on delete cascade,
  at timestamptz not null default now()
);
create index if not exists coupon_tries_customer_at on public.coupon_tries (customer_id, at);
alter table public.coupon_tries enable row level security;
revoke all on public.coupon_tries from public, anon, authenticated;

create or replace function public._coupon_tries(p_customer uuid) returns int
language sql stable security definer set search_path = public as $$
  select count(*)::int from public.coupon_tries where customer_id = p_customer and at > now() - interval '1 hour'
$$;
revoke execute on function public._coupon_tries(uuid) from public, anon, authenticated;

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
  if coalesce(trim(p_coupon), '') <> '' and public._coupon_tries(me.customer_id) >= 20 then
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
grant execute on function public.cart_summary(text) to authenticated;

-- ============================================================================================
-- B5 device tokens only through register_device / unregister_device (10 per login, lengths checked)
-- ============================================================================================
revoke insert, update on public.device_tokens from anon, authenticated;

-- ============================================================================================
-- B3 + B7 challans: never for cancelled or completed bookings, never more than is still to be sent,
-- and the bookings' coupon / extra discount is shared out over what each challan carries.
-- ============================================================================================
create or replace function public.generate_challan(p_customer uuid, p_booking_ids uuid[], p_items jsonb, p_date date,
  p_transport text, p_vehicle text, p_lr text, p_notes text, p_visible boolean default true) returns jsonb
language plpgsql security definer set search_path = public as $$
declare aid uuid := public.assert_admin(); mgr boolean := public.is_manager(); items jsonb; tq int; ta numeric; disc numeric := 0;
        no text; cid uuid; bno text; ln jsonb; today date := (now() at time zone 'Asia/Kolkata')::date;
        d date := coalesce(p_date, (now() at time zone 'Asia/Kolkata')::date);
        bids uuid[] := array(select distinct x from unnest(coalesce(p_booking_ids, '{}'::uuid[])) x where x is not null);
        allb uuid[]; bsub numeric; bdisc numeric; lft jsonb;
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
  -- lock the bookings so two challans for the same booking are made one after the other
  perform 1 from public.bookings where id = any(bids) order by id for update;
  if exists(select 1 from public.bookings where id = any(bids) and status in ('cancelled', 'completed')) then
    raise exception 'booking_closed';
  end if;
  if not mgr and exists(select 1 from public.bookings where id = any(bids) and status = 'pending') then
    raise exception 'confirm_first';
  end if;

  -- what the chosen bookings (and bookings sharing an earlier challan with them) still have to send, per code and rate
  allb := array(select distinct x from (select unnest(bids) x
                union all select unnest(ch.booking_ids) from public.challans ch where not ch.is_cancelled and ch.booking_ids && bids) s);
  select coalesce(jsonb_agg(jsonb_build_object('code', c.code, 'rate', c.rate, 'name', c.name, 'q', c.q - coalesce(u.q, 0))), '[]'::jsonb)
  into lft
  from (select i.code, i.unit_price rate, min(i.name) name,
               sum(case when b.status = 'cancelled' then 0
                        when b.status in ('dispatched', 'completed') then i.qty_dispatched else i.qty_ordered end)::int q
        from public.booking_items i join public.bookings b on b.id = i.booking_id
        where b.id = any(allb) group by 1, 2) c
  left join (select x->>'code' code, (x->>'rate')::numeric rate, sum((x->>'qty')::int)::int q
             from public.challans ch, jsonb_array_elements(ch.items) x
             where not ch.is_cancelled and ch.booking_ids && allb and cardinality(allb) > 0 group by 1, 2) u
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

-- ============================================================================================
-- B6 customer photos are private: only the person (own folder) and managers can read them;
-- the panel and the app show them through short-lived signed links.
-- ============================================================================================
do $$ begin
  if exists(select 1 from information_schema.schemata where schema_name = 'storage') then
    update storage.buckets set public = false where id = 'customer';
    execute 'drop policy if exists customer_own_read on storage.objects';
    execute $p$create policy customer_own_read on storage.objects for select to authenticated
      using (bucket_id = 'customer' and (storage.foldername(name))[1] = auth.uid()::text)$p$;
    execute 'drop policy if exists customer_manager_read on storage.objects';
    execute $p$create policy customer_manager_read on storage.objects for select to authenticated
      using (bucket_id = 'customer' and public.is_manager())$p$;
  end if;
end $$;

-- ============================================================================================
-- B9 an unconfirmed sign-up that squats an address can be cleared by the panel / invite function
-- (service role only): returns the login id when it was never confirmed and is linked to nothing.
-- ============================================================================================
create or replace function public.stale_signup(p_email text) returns uuid
language sql stable security definer set search_path = public, auth as $$
  select u.id from auth.users u
  where lower(u.email) = lower(trim(p_email)) and u.email_confirmed_at is null and u.created_at < now() - interval '1 hour'
    and not exists (select 1 from public.customer_users cu where cu.auth_user_id = u.id)
    and not exists (select 1 from public.admins a where a.auth_user_id = u.id)
  limit 1
$$;
revoke execute on function public.stale_signup(text) from public, anon, authenticated;
grant execute on function public.stale_signup(text) to service_role;
