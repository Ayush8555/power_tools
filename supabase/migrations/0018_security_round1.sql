-- 0018 Security fixes from the first attack round (findings A1–A22, see DECISIONS.md › Security review).
-- Every function created here (not replaced) is revoked from anon/public explicitly, because the hosted
-- project's default privileges grant EXECUTE on new functions to anon.

-- ============================================================================================
-- Small helpers
-- ============================================================================================
create or replace function public._chk_len(p_val text, p_max int, p_field text) returns void
language plpgsql immutable as $$
begin
  if p_val is not null and length(p_val) > p_max then
    raise exception 'too_long:%', p_field using errcode = '22001';
  end if;
end $$;

-- GSTIN as the app checks it (auth_screens.dart gstinCheck). Empty is allowed (optional field).
create or replace function public._gstin_ok(p text) returns boolean
language sql immutable as $$
  select coalesce(trim(p), '') = '' or upper(trim(p)) ~ '^[0-9]{2}[A-Z]{5}[0-9]{4}[A-Z][1-9A-Z]Z[0-9A-Z]$'
$$;

-- A customer photo must be a file in the caller's own folder of the "customer" bucket (never a URL).
create or replace function public._own_photo_path(p text, p_uid uuid) returns boolean
language sql immutable as $$
  select p is not null and p_uid is not null and length(p) <= 300
     and p like p_uid::text || '/%' and p !~ '(\.\.|//|\\|[[:cntrl:]]|^[a-z]+:)'
$$;

revoke execute on function public._chk_len(text, int, text), public._gstin_ok(text), public._own_photo_path(text, uuid)
  from public, anon, authenticated;

-- ============================================================================================
-- A1 staff only through an owner's invite · A5 customer rows only after the email is confirmed
-- ============================================================================================
-- invite-staff (service role) writes a row here and passes only the random token in the invite's
-- metadata. Sign-up metadata such as "staff_of" is ignored: nobody can attach themselves to a firm.
create table if not exists public.staff_invites (
  id uuid primary key default gen_random_uuid(),
  token text not null unique check (length(token) >= 32),
  customer_id uuid not null references public.customers(id) on delete cascade,
  email text not null check (length(email) <= 254),
  name text not null check (length(name) between 1 and 120),
  phone text check (length(phone) <= 15),
  invited_by uuid references public.customer_users(id) on delete set null,
  expires_at timestamptz not null default now() + interval '7 days',
  used_at timestamptz,
  created_at timestamptz not null default now()
);
create index if not exists staff_invites_email on public.staff_invites (lower(email));
alter table public.staff_invites enable row level security;   -- no policies: service role only
revoke all on public.staff_invites from public, anon, authenticated;

-- Checks a customer sign-up (phone, lengths, GSTIN). Returns the clean 10-digit mobile.
create or replace function public._check_signup(m jsonb) returns text
language plpgsql stable security definer set search_path = public as $$
declare ph text := public.indian_mobile(m->>'phone');
begin
  if ph is null then
    raise exception 'mobile: a valid 10-digit Indian mobile number is required' using errcode = '23514';
  end if;
  -- only confirmed accounts own a number (customer rows exist only after the email code)
  if exists (select 1 from public.customers where phone = ph and status <> 'deleted') then
    raise exception 'mobile: this mobile number is already registered' using errcode = '23505';
  end if;
  perform public._chk_len(m->>'owner_name', 120, 'owner_name');
  perform public._chk_len(m->>'firm_name', 160, 'firm_name');
  perform public._chk_len(m->>'address', 300, 'address');
  perform public._chk_len(m->>'city', 80, 'city');
  perform public._chk_len(m->>'state', 80, 'state');
  perform public._chk_len(m->>'pincode', 10, 'pincode');
  if not public._gstin_ok(m->>'gstin') then raise exception 'bad_gstin' using errcode = '23514'; end if;
  return ph;
end $$;

create or replace function public._create_customer(p_uid uuid, p_email text, m jsonb) returns uuid
language plpgsql security definer set search_path = public as $$
declare cid uuid; k text; ph text := public._check_signup(m); photo text; lang text;
begin
  k := case when m->>'kind' = 'wholesale' then 'wholesale' else 'retail' end;
  photo := case when public._own_photo_path(m->>'shop_photo_url', p_uid) then m->>'shop_photo_url' end;
  lang := case when m->>'language' in ('en','hi','te','hi-Latn') then m->>'language' else 'en' end;
  insert into public.customers(type, requested_type, firm_name, owner_name, email, phone, city, state, pincode,
                               gstin, address, shop_photo_url, language, status)
  values (k, k, nullif(trim(m->>'firm_name'),''), coalesce(nullif(trim(m->>'owner_name'),''), split_part(p_email,'@',1)),
          p_email, ph, nullif(trim(m->>'city'),''), nullif(trim(m->>'state'),''), nullif(trim(m->>'pincode'),''),
          nullif(upper(trim(m->>'gstin')),''), nullif(trim(m->>'address'),''), photo, lang,
          -- Retail goes live at once (business rule 8.1). Wholesale always waits for the admin.
          case when k = 'retail' then 'active' else 'pending_approval' end)
  returning id into cid;
  insert into public.customer_users(customer_id, auth_user_id, name, phone, email, role)
  values (cid, p_uid, coalesce(nullif(trim(m->>'owner_name'),''), split_part(p_email,'@',1)), ph, p_email, 'owner');
  return cid;
end $$;

create or replace function public.handle_new_auth_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb); inv public.staff_invites;
begin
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

-- The customer row is created when the email code is entered (GoTrue sets email_confirmed_at).
create or replace function public.handle_auth_user_confirmed() returns trigger
language plpgsql security definer set search_path = public as $$
declare m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb);
begin
  if coalesce(lower(m->>'is_admin') = 'true', false) or m ? 'staff_invite' then return new; end if;
  if exists (select 1 from public.customer_users where auth_user_id = new.id) then return new; end if;
  perform public._create_customer(new.id, new.email, m);
  return new;
end $$;

drop trigger if exists on_auth_user_confirmed on auth.users;
create trigger on_auth_user_confirmed after update of email_confirmed_at on auth.users
for each row when (old.email_confirmed_at is null and new.email_confirmed_at is not null)
execute function public.handle_auth_user_confirmed();

revoke execute on function public._check_signup(jsonb), public._create_customer(uuid, text, jsonb),
  public.handle_new_auth_user(), public.handle_auth_user_confirmed() from public, anon, authenticated;

-- Sign-ups that were never confirmed no longer own a customer row (they squatted phone numbers and
-- showed up as "New requests"). Rows with no confirmed login, no booking and still waiting are removed.
do $$ begin
  if exists (select 1 from information_schema.columns where table_schema = 'auth' and table_name = 'users' and column_name = 'email_confirmed_at') then
    begin
    delete from public.customers c
    where c.status = 'pending_approval'
      and not exists (select 1 from public.bookings b where b.customer_id = c.id)
      and exists (select 1 from public.customer_users cu where cu.customer_id = c.id)
      and not exists (select 1 from public.customer_users cu join auth.users u on u.id = cu.auth_user_id
                      where cu.customer_id = c.id and u.email_confirmed_at is not null);
    exception when foreign_key_violation then
      raise notice 'unconfirmed sign-ups kept (other rows point at them): %', sqlerrm;
    end;
  end if;
end $$;

-- ============================================================================================
-- A2 coupon limits under parallel bookings · A11 note length
-- ============================================================================================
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
  if (select count(*) from public.bookings where customer_id = me.customer_id and placed_at > now() - interval '1 minute') >= 10 then
    raise exception 'too_many_requests';
  end if;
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

-- ============================================================================================
-- A3 A4 A6 account deletion: proof of email ownership, staff delete only their own login
-- ============================================================================================
alter table public.deletion_requests
  add column if not exists verified boolean not null default true,
  add column if not exists customer_user_id uuid references public.customer_users(id) on delete set null,
  add column if not exists verified_by uuid references public.admins(id),
  add column if not exists verified_at timestamptz;

-- Signed-in request (app, or the website after password or email-code sign-in): the person proved they own the login.
-- The owner asks for the whole firm account; a staff member only for their own login.
drop function if exists public.request_account_deletion();
create or replace function public.request_account_deletion(p_source text default 'app') returns void
language plpgsql security definer set search_path = public as $$
declare me public.customer_users; em text;
begin
  select * into me from public.customer_users where auth_user_id = auth.uid() and is_active;
  if not found then raise exception 'not_found'; end if;
  if coalesce(p_source, 'app') not in ('app', 'web') then raise exception 'bad_source'; end if;
  if me.role = 'owner' then
    select email into em from public.customers where id = me.customer_id;
    if not exists (select 1 from public.deletion_requests where customer_id = me.customer_id and customer_user_id is null
                   and verified and processed_at is null) then
      insert into public.deletion_requests(customer_id, email, source, verified) values (me.customer_id, em, coalesce(p_source, 'app'), true);
      perform public.add_admin_alert('deletion_request', 'Account deletion request', '/settings/deletion');
    end if;
  else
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

-- Web form without sign-in (Play Store link). It can never delete anything by itself: the request is
-- marked "not verified" and an admin must confirm it with the customer first (verify_deletion_request).
-- Limits are per email; a flood raises an error the form shows ("try again later") instead of dropping silently.
create or replace function public.web_deletion_request(p_email text) returns void
language plpgsql security definer set search_path = public as $$
declare em text := lower(trim(p_email)); cid uuid;
begin
  if em is null or em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or length(em) > 200 then raise exception 'bad_email'; end if;
  -- same answer whether or not the email has an account, and whether or not it was already asked
  if exists (select 1 from public.deletion_requests where lower(email) = em and processed_at is null) then return; end if;
  if (select count(*) from public.deletion_requests where lower(email) = em and requested_at > now() - interval '1 day') >= 3 then return; end if;
  if (select count(*) from public.deletion_requests where source = 'web' and not verified and requested_at > now() - interval '1 hour') >= 100 then
    raise exception 'too_many_requests';
  end if;
  select id into cid from public.customers where lower(email) = em and status <> 'deleted' limit 1;
  insert into public.deletion_requests(customer_id, email, source, verified) values (cid, em, 'web', false);
  perform public.add_admin_alert('deletion_request', 'Account deletion request (web, not verified)', '/settings/deletion');
end $$;

-- An admin confirms an unverified web request after speaking to the customer on their registered number.
create or replace function public.verify_deletion_request(p_req uuid) returns void
language plpgsql security definer set search_path = public as $$
declare aid uuid := public.assert_admin('manager');
begin
  update public.deletion_requests set verified = true, verified_by = aid, verified_at = now()
  where id = p_req and processed_at is null and not verified;
  if not found then raise exception 'not_found'; end if;
  perform public.log_action('verify_deletion', 'deletion_requests', p_req, null);
end $$;
revoke execute on function public.verify_deletion_request(uuid) from public, anon;
grant execute on function public.verify_deletion_request(uuid) to authenticated;

-- Based on 0017 (keeps its extra deletes). Refuses unverified requests that point at an account,
-- and a staff member's request removes only that staff login.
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
    if su is not null then delete from public.device_tokens where auth_user_id = su; end if;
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
    delete from public.device_tokens where auth_user_id in (select auth_user_id from public.customer_users where customer_id = c.id);
    -- any other open request for the same account is done too
    update public.deletion_requests set email = null, processed_at = now(), processed_by = aid
    where customer_id = c.id and processed_at is null and id <> p_req;
  end if;
  update public.deletion_requests set email = null where id = p_req;
  update public.deletion_requests set processed_at = now(), processed_by = aid where id = p_req;
  perform public.log_action('complete_deletion', 'customers', r.customer_id, null);
  return r.customer_id;
end $$;

-- ============================================================================================
-- A7 applying for wholesale is a request; the firm details change only when the admin approves
-- ============================================================================================
alter table public.customers add column if not exists wholesale_application jsonb;

create or replace function public.apply_wholesale(p_firm text, p_gstin text, p_address text, p_shop_photo text default null) returns void
language plpgsql security definer set search_path = public as $$
declare me public.customer_users; c public.customers; first boolean;
begin
  select * into me from public.customer_users where auth_user_id = auth.uid() and is_active;
  if not found then raise exception 'not_found'; end if;
  if me.role <> 'owner' then raise exception 'not_allowed'; end if;
  select * into c from public.customers where id = me.customer_id for update;
  if c.type <> 'retail' or c.status <> 'active' then raise exception 'not_allowed'; end if;
  if coalesce(trim(p_firm), '') = '' or coalesce(trim(p_address), '') = '' then raise exception 'firm_and_address_required'; end if;
  perform public._chk_len(trim(p_firm), 160, 'firm_name');
  perform public._chk_len(trim(p_address), 300, 'address');
  if not public._gstin_ok(p_gstin) then raise exception 'bad_gstin'; end if;
  if p_shop_photo is not null and not public._own_photo_path(p_shop_photo, auth.uid()) then raise exception 'bad_path'; end if;
  first := c.requested_type is distinct from 'wholesale' or c.wholesale_application is null;
  update public.customers set requested_type = 'wholesale',
    wholesale_application = jsonb_build_object('firm_name', trim(p_firm), 'gstin', nullif(upper(trim(p_gstin)), ''),
      'address', trim(p_address), 'shop_photo_url', coalesce(p_shop_photo, c.wholesale_application->>'shop_photo_url'), 'at', now())
  where id = c.id;
  if first then
    perform public.add_admin_alert('new_request', 'Retail customer applied as wholesaler', '/requests');
  end if;
end $$;

create or replace function public.approve_customer(p_id uuid, p_type text, p_price_category uuid,
  p_discount numeric default 0, p_credit_limit numeric default 0, p_note text default null) returns void
language plpgsql security definer set search_path = public as $$
declare aid uuid := public.assert_admin('manager'); c public.customers; a jsonb;
begin
  select * into c from public.customers where id = p_id for update;
  if not found then raise exception 'not_found'; end if;
  if p_type not in ('retail','wholesale') then raise exception 'bad_type'; end if;
  if p_type = 'wholesale' and p_price_category is null then raise exception 'price_category_required'; end if;
  a := c.wholesale_application;
  update public.customers set type = p_type, requested_type = p_type,
    price_category_id = case when p_type = 'wholesale' then p_price_category end,
    special_discount_pct = coalesce(p_discount, 0), credit_limit = coalesce(p_credit_limit, 0),
    status = 'active', reject_reason = null, approved_by = aid, approved_at = now(),
    firm_name = case when p_type = 'wholesale' and a is not null then coalesce(nullif(a->>'firm_name', ''), firm_name) else firm_name end,
    gstin = case when p_type = 'wholesale' and a is not null then coalesce(nullif(a->>'gstin', ''), gstin) else gstin end,
    address = case when p_type = 'wholesale' and a is not null then coalesce(nullif(a->>'address', ''), address) else address end,
    shop_photo_url = case when p_type = 'wholesale' and a is not null then coalesce(nullif(a->>'shop_photo_url', ''), shop_photo_url) else shop_photo_url end,
    wholesale_application = null
  where id = p_id;
  if coalesce(trim(p_note), '') <> '' then
    insert into public.customer_notes(customer_id, note, by_admin_id) values (p_id, trim(p_note), aid);
  end if;
  perform public.log_action('approve', 'customers', p_id, jsonb_build_object('type', p_type, 'price_category_id', p_price_category, 'discount', p_discount));
  perform public.notify_customer(p_id, 'push_account_approved', '{}'::jsonb, 'account', 'home', null);
end $$;

create or replace function public.reject_customer(p_id uuid, p_reason text) returns void
language plpgsql security definer set search_path = public as $$
declare aid uuid := public.assert_admin('manager'); c public.customers;
begin
  if coalesce(trim(p_reason), '') = '' then raise exception 'reason_required'; end if;
  select * into c from public.customers where id = p_id for update;
  if not found then raise exception 'not_found'; end if;
  if c.status = 'pending_approval' then
    update public.customers set status = 'rejected', reject_reason = trim(p_reason), wholesale_application = null where id = p_id;
  else
    -- an active retail customer who applied as wholesaler stays retail
    update public.customers set requested_type = type, reject_reason = trim(p_reason), wholesale_application = null where id = p_id;
  end if;
  perform public.log_action('reject', 'customers', p_id, jsonb_build_object('reason', p_reason));
  perform public.notify_customer(p_id, 'push_account_rejected', jsonb_build_object('reason', trim(p_reason)), 'account', 'waiting', null);
end $$;

-- What the app may know about the signed-in customer (0006), plus: a pending deletion counts only when it
-- is verified and is about this user (a staff request does not mark the owner's account).
create or replace function public.my_profile() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'customer_id', c.id, 'customer_user_id', cu.id, 'customer_code', c.customer_code,
    'type', c.type, 'requested_type', c.requested_type, 'status', c.status, 'reject_reason', c.reject_reason,
    'firm_name', c.firm_name, 'owner_name', c.owner_name, 'user_name', cu.name, 'role', cu.role,
    'email', c.email, 'phone', c.phone, 'alt_phone', c.alt_phone, 'gstin', c.gstin, 'address', c.address,
    'city', c.city, 'state', c.state, 'pincode', c.pincode, 'photo_url', c.photo_url, 'shop_photo_url', c.shop_photo_url,
    'greeting', case c.greeting when 'auto' then public.guess_greeting(c.owner_name) else c.greeting end,
    'has_special_discount', c.special_discount_pct > 0,
    'language', c.language, 'offers_push', c.offers_push, 'created_at', c.created_at,
    'pending_change', exists(select 1 from public.profile_change_requests r where r.customer_id = c.id and r.status = 'pending'),
    'pending_deletion', exists(select 1 from public.deletion_requests d where d.customer_id = c.id and d.processed_at is null
                               and d.verified and (d.customer_user_id is null or d.customer_user_id = cu.id))
  )
  from public.customer_users cu join public.customers c on c.id = cu.customer_id
  where cu.auth_user_id = auth.uid() and cu.is_active
$$;

-- ============================================================================================
-- A8 nothing is broadcast by a call on a missing row
-- ============================================================================================
create or replace function public.notify_customer(p_customer uuid, p_key text, p_params jsonb,
  p_type text, p_link_type text default 'none', p_link_value text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare t public.message_templates; nid uuid;
begin
  -- a personal message always has a customer; broadcasts are written by admins with an explicit audience
  if p_customer is null then raise exception 'not_found'; end if;
  select * into t from public.message_templates where key = p_key;
  if not found then raise exception 'missing template %', p_key; end if;
  insert into public.notifications(customer_id, audience, type, title_en, title_hi, title_te, title_hil,
    body_en, body_hi, body_te, body_hil, link_type, link_value)
  values (p_customer, 'customer', p_type,
    public.fill(t.title_en, p_params), public.fill(t.title_hi, p_params), public.fill(t.title_te, p_params), public.fill(t.title_hil, p_params),
    public.fill(t.body_en, p_params), public.fill(t.body_hi, p_params), public.fill(t.body_te, p_params), public.fill(t.body_hil, p_params),
    p_link_type, p_link_value)
  returning id into nid;
  return nid;
end $$;

-- a notification meant for one customer must name that customer
alter table public.notifications drop constraint if exists notifications_customer_audience;
alter table public.notifications add constraint notifications_customer_audience
  check (audience <> 'customer' or customer_id is not null) not valid;

create or replace function public.reply_ticket(p_id uuid, p_message text, p_close boolean default false) returns void
language plpgsql security definer set search_path = public as $$
declare t public.support_tickets; aname text;
begin
  perform public.assert_admin();
  if coalesce(trim(p_message), '') = '' and not coalesce(p_close, false) then raise exception 'message_required'; end if;
  perform public._chk_len(trim(p_message), 4000, 'message');
  select name into aname from public.admins where id = public.current_admin_id();
  update public.support_tickets set replies = replies || jsonb_build_array(jsonb_build_object('by', aname, 'message', trim(p_message), 'at', now())),
    status = case when p_close then 'closed' else 'replied' end
  where id = p_id returning * into t;
  if not found then raise exception 'not_found'; end if;
  perform public.notify_customer(t.customer_id, 'push_help_reply', '{}'::jsonb, 'support', 'ticket', p_id::text);
end $$;

create or replace function public.admin_booking_discount(p_id uuid, p_amount numeric, p_pct numeric, p_reason text) returns numeric
language plpgsql security definer set search_path = public as $$
declare b public.bookings; amt numeric;
begin
  perform public.assert_admin('manager');
  if coalesce(trim(p_reason), '') = '' then raise exception 'reason_required'; end if;
  select * into b from public.bookings where id = p_id for update;
  if not found then raise exception 'not_found'; end if;
  if b.status not in ('pending','confirmed','packed') then raise exception 'too_late_for_discount'; end if;
  amt := round(coalesce(p_amount, (b.subtotal - b.coupon_discount_amt) * coalesce(p_pct, 0) / 100), 2);
  if amt <= 0 then raise exception 'amount_required'; end if;
  if b.subtotal - b.coupon_discount_amt - b.extra_discount_amt - amt < 0 then raise exception 'total_below_zero'; end if;
  update public.bookings set extra_discount_amt = extra_discount_amt + amt,
    extra_discount_note = trim(p_reason), total_amount = subtotal - coupon_discount_amt - (extra_discount_amt + amt)
  where id = p_id;
  perform public.log_action('booking_discount', 'bookings', p_id, jsonb_build_object('amount', amt, 'reason', p_reason));
  perform public.notify_customer(b.customer_id, 'push_discount_added',
    jsonb_build_object('no', b.booking_no, 'amount', public.inr(amt)), 'order', 'booking', p_id::text);
  return amt;
end $$;

create or replace function public.admin_update_booking_item(p_item uuid, p_qty int) returns void
language plpgsql security definer set search_path = public as $$
declare b public.bookings; bi public.booking_items;
begin
  perform public.assert_admin('manager');
  select * into bi from public.booking_items where id = p_item;
  if not found then raise exception 'not_found'; end if;
  select * into b from public.bookings where id = bi.booking_id for update;
  if b.status not in ('pending','confirmed') then raise exception 'too_late'; end if;
  if p_qty <= 0 then raise exception 'bad_qty'; end if;
  update public.booking_items set qty_ordered = p_qty, line_total = round(unit_price * p_qty, 2) where id = p_item;
  update public.bookings set subtotal = s.sub, special_discount_amt = s.saved,
    total_amount = greatest(s.sub - coupon_discount_amt - extra_discount_amt, 0)
  from (select sum(line_total) sub, sum(round((base_price - unit_price) * qty_ordered, 2)) saved
        from public.booking_items where booking_id = b.id) s
  where id = b.id;
end $$;

-- ============================================================================================
-- A10 dispatch sees what its pages need (orders, stock, challans, pending, help), not money or settings
-- ============================================================================================
alter function public.admin_dashboard(timestamptz, timestamptz) rename to _admin_dashboard_all;
revoke execute on function public._admin_dashboard_all(timestamptz, timestamptz) from public, anon, authenticated;
create function public.admin_dashboard(p_from timestamptz, p_to timestamptz) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.assert_admin('manager');
  return public._admin_dashboard_all(p_from, p_to);
end $$;
revoke execute on function public.admin_dashboard(timestamptz, timestamptz) from public, anon;
grant execute on function public.admin_dashboard(timestamptz, timestamptz) to authenticated;

alter function public.admin_customer_summary(uuid, timestamptz, timestamptz) rename to _admin_customer_summary_all;
revoke execute on function public._admin_customer_summary_all(uuid, timestamptz, timestamptz) from public, anon, authenticated;
create function public.admin_customer_summary(p_id uuid, p_from timestamptz default null, p_to timestamptz default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
begin
  perform public.assert_admin('manager');
  return public._admin_customer_summary_all(p_id, p_from, p_to);
end $$;
revoke execute on function public.admin_customer_summary(uuid, timestamptz, timestamptz) from public, anon;
grant execute on function public.admin_customer_summary(uuid, timestamptz, timestamptz) to authenticated;

-- Top bar search: dispatch finds products and bookings; customers only for managers and the owner.
create or replace function public.admin_search(q text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare t text := lower(trim(coalesce(q, ''))); res jsonb; mgr boolean;
begin
  perform public.assert_admin();
  mgr := public.is_manager();
  if length(t) < 2 then return '[]'::jsonb; end if;
  t := left(t, 100);
  select coalesce(jsonb_agg(x), '[]'::jsonb) into res from (
    (select 'product' as kind, id, code as label, name_en as sub from public.products
     where lower(code) like ltrim(t, '#') || '%' or lower(name_en) like '%' || t || '%' order by length(code) limit 6)
    union all
    (select 'customer', id, coalesce(firm_name, owner_name), coalesce(phone, '') || ' · #' || customer_code from public.customers
     where mgr and (lower(coalesce(firm_name, '') || ' ' || owner_name) like '%' || t || '%' or phone like '%' || t || '%'
        or customer_code::text = t or lower(coalesce(email, '')) like t || '%') limit 6)
    union all
    (select 'booking', id, '#' || booking_no, status from public.bookings where booking_no::text like ltrim(t, '#') || '%'
     order by booking_no desc limit 6)) x;
  return res;
end $$;

drop policy if exists product_prices_admin_read on public.product_prices;
create policy product_prices_admin_read on public.product_prices for select using (public.is_manager());
drop policy if exists price_categories_admin_read on public.price_categories;
create policy price_categories_admin_read on public.price_categories for select using (public.is_manager());

-- settings: owner/manager read everything; dispatch only what a challan or the shell prints
drop policy if exists settings_admin_read on public.settings;
create policy settings_admin_read on public.settings for select using (
  public.is_manager()
  or (public.is_admin() and key in ('shop_name','logo_url','address','gstin','support_phone','support_whatsapp')));

-- ============================================================================================
-- A11 length limits and per-customer rate limits on what customers write
-- (NOT VALID: checked for every new or changed row, existing rows are left alone)
-- ============================================================================================
alter table public.support_tickets drop constraint if exists support_tickets_len;
alter table public.support_tickets add constraint support_tickets_len
  check (length(subject) between 1 and 150 and length(message) between 1 and 3000) not valid;
alter table public.profile_change_requests drop constraint if exists pcr_len;
alter table public.profile_change_requests add constraint pcr_len check (length(changes::text) <= 3000) not valid;
alter table public.cart_items drop constraint if exists cart_items_note_len;
alter table public.cart_items add constraint cart_items_note_len check (length(item_note) <= 300 and qty <= 100000) not valid;
alter table public.bookings drop constraint if exists bookings_text_len;
alter table public.bookings add constraint bookings_text_len
  check (length(cart_note) <= 500 and length(cancel_reason) <= 500 and length(extra_discount_note) <= 500) not valid;
alter table public.booking_items drop constraint if exists booking_items_note_len;
alter table public.booking_items add constraint booking_items_note_len check (length(item_note) <= 300) not valid;
alter table public.device_tokens drop constraint if exists device_tokens_len;
alter table public.device_tokens add constraint device_tokens_len
  check (length(fcm_token) <= 512 and length(platform) <= 20 and length(app_version) <= 40) not valid;
alter table public.customer_users drop constraint if exists customer_users_len;
alter table public.customer_users add constraint customer_users_len
  check (length(name) <= 120 and length(phone) <= 15 and length(email) <= 254) not valid;
alter table public.customers drop constraint if exists customers_len;
alter table public.customers add constraint customers_len check (
  length(owner_name) <= 120 and length(firm_name) <= 160 and length(address) <= 300 and length(city) <= 80
  and length(state) <= 80 and length(pincode) <= 10 and length(gstin) <= 15 and length(phone) <= 15 and length(alt_phone) <= 15
  and length(email) <= 254 and length(photo_url) <= 300 and length(shop_photo_url) <= 300
  and length(last_app_version) <= 40 and length(device_model) <= 120 and length(reject_reason) <= 500
  and length(wholesale_application::text) <= 1200) not valid;

create or replace function public.create_ticket(p_subject text, p_message text) returns uuid
language plpgsql security definer set search_path = public as $$
declare cid uuid := public.current_customer_id(); tid uuid;
begin
  if cid is null then raise exception 'not_found'; end if;
  if coalesce(trim(p_subject), '') = '' or coalesce(trim(p_message), '') = '' then raise exception 'subject_and_message_required'; end if;
  perform public._chk_len(trim(p_subject), 150, 'subject');
  perform public._chk_len(trim(p_message), 3000, 'message');
  perform pg_advisory_xact_lock(hashtext('create_ticket'), hashtext(cid::text));
  if (select count(*) from public.support_tickets where customer_id = cid and created_at > now() - interval '1 hour') >= 5
     or (select count(*) from public.support_tickets where customer_id = cid and status = 'open') >= 10 then
    raise exception 'too_many_requests';
  end if;
  insert into public.support_tickets(customer_id, subject, message) values (cid, trim(p_subject), trim(p_message)) returning id into tid;
  perform public.add_admin_alert('help_request', 'New help request: ' || left(trim(p_subject), 60), '/help');
  return tid;
end $$;

create or replace function public.request_profile_change(p_changes jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare cid uuid := public.current_customer_id(); clean jsonb; k text; v jsonb;
begin
  if cid is null then raise exception 'not_found'; end if;
  if jsonb_typeof(p_changes) is distinct from 'object' then raise exception 'bad_changes'; end if;
  select coalesce(jsonb_object_agg(key, value), '{}'::jsonb) into clean from jsonb_each(p_changes)
  where key in ('firm_name','owner_name','phone','alt_phone','gstin','address','city','state','pincode','email');
  if clean = '{}'::jsonb then return; end if;
  for k, v in select key, value from jsonb_each(clean) loop
    if jsonb_typeof(v) not in ('string', 'null') then raise exception 'bad_changes'; end if;
    perform public._chk_len(v #>> '{}', case k when 'address' then 300 when 'firm_name' then 160 when 'email' then 254 else 120 end, k);
  end loop;
  if not public._gstin_ok(clean->>'gstin') then raise exception 'bad_gstin'; end if;
  if (select count(*) from public.profile_change_requests where customer_id = cid and created_at > now() - interval '1 day') >= 10 then
    raise exception 'too_many_requests';
  end if;
  update public.profile_change_requests set status = 'rejected', processed_at = now() where customer_id = cid and status = 'pending';
  insert into public.profile_change_requests(customer_id, changes) values (cid, clean);
  perform public.add_admin_alert('profile_change', 'Profile change request', '/requests?tab=changes');
end $$;

create or replace function public.cart_set(p_product uuid, p_qty int, p_note text default null) returns int
language plpgsql security definer set search_path = public as $$
declare cu uuid := public.current_customer_user_id(); n int;
begin
  if cu is null or not exists(select 1 from public._me()) then raise exception 'account_not_active'; end if;
  if not exists(select 1 from public.v_catalogue where id = p_product) then raise exception 'item_unavailable'; end if;
  if p_qty > 100000 then raise exception 'bad_qty'; end if;
  perform public._chk_len(p_note, 300, 'note');
  if p_qty <= 0 then
    delete from public.cart_items where customer_user_id = cu and product_id = p_product;
  else
    if (select count(*) from public.cart_items where customer_user_id = cu) >= 300 then raise exception 'cart_full'; end if;
    insert into public.cart_items(customer_user_id, product_id, qty, item_note) values (cu, p_product, p_qty, p_note)
    on conflict (customer_user_id, product_id) do update set qty = excluded.qty,
      item_note = coalesce(excluded.item_note, public.cart_items.item_note);
  end if;
  select count(*) into n from public.cart_items where customer_user_id = cu;
  return n;
end $$;

create or replace function public.cart_set_note(p_product uuid, p_note text) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public._chk_len(trim(p_note), 300, 'note');
  update public.cart_items set item_note = nullif(trim(p_note), '')
  where customer_user_id = public.current_customer_user_id() and product_id = p_product;
end $$;

create or replace function public.cancel_my_booking(p_id uuid, p_reason text default null) returns void
language plpgsql security definer set search_path = public as $$
declare b public.bookings;
begin
  perform public._chk_len(trim(p_reason), 300, 'reason');
  select * into b from public.bookings where id = p_id and customer_id = public.current_customer_id() for update;
  if not found then raise exception 'not_found'; end if;
  if b.status <> 'pending' then raise exception 'cannot_cancel'; end if;
  update public.bookings set status = 'cancelled', cancel_reason = coalesce(nullif(trim(p_reason), ''), 'Cancelled by customer'),
    cancelled_by = 'customer' where id = p_id;
  insert into public.booking_status_log(booking_id, status, remark) values (p_id, 'cancelled', 'by customer');
  perform public.notify_customer(b.customer_id, 'push_booking_cancelled',
    jsonb_build_object('no', b.booking_no, 'reason', coalesce(nullif(trim(p_reason), ''), '-')), 'order', 'booking', p_id::text);
  perform public.add_admin_alert('booking_cancelled', format('Booking #%s cancelled by customer', b.booking_no), '/orders/' || p_id);
end $$;

create or replace function public.notify_me(p_product uuid) returns void
language plpgsql security definer set search_path = public as $$
declare cid uuid := public.current_customer_id();
begin
  if cid is null or not exists(select 1 from public.v_catalogue where id = p_product) then raise exception 'item_unavailable'; end if;
  if (select count(*) from public.stock_alerts where customer_id = cid and notified_at is null) >= 200 then raise exception 'too_many_requests'; end if;
  insert into public.stock_alerts(customer_id, product_id) values (cid, p_product) on conflict do nothing;
end $$;

-- A18 too: the profile photo must be a file in the caller's own folder
create or replace function public.update_my_settings(p_language text default null, p_photo_url text default null,
  p_offers_push boolean default null) returns void
language plpgsql security definer set search_path = public as $$
declare cid uuid := public.current_customer_id();
begin
  if cid is null then raise exception 'not_found'; end if;
  if p_photo_url is not null and not public._own_photo_path(p_photo_url, auth.uid()) then raise exception 'bad_path'; end if;
  update public.customers set
    language = coalesce(p_language, language),
    photo_url = coalesce(p_photo_url, photo_url),
    offers_push = coalesce(p_offers_push, offers_push)
  where id = cid;
end $$;

create or replace function public.set_my_shop_photo(p_path text) returns void
language plpgsql security definer set search_path = public as $$
declare cid uuid := public.current_customer_id();
begin
  if cid is null then raise exception 'not_found'; end if;
  if not public._own_photo_path(p_path, auth.uid()) then raise exception 'bad_path'; end if;
  update public.customers set shop_photo_url = p_path where id = cid;
end $$;

create or replace function public.register_device(p_token text, p_platform text, p_app_version text, p_device_model text default null) returns void
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then raise exception 'not_found'; end if;
  if coalesce(p_token, '') = '' then raise exception 'bad_token'; end if;
  perform public._chk_len(p_token, 512, 'token');
  perform public._chk_len(p_platform, 20, 'platform');
  perform public._chk_len(p_app_version, 40, 'app_version');
  perform public._chk_len(p_device_model, 120, 'device_model');
  insert into public.device_tokens(auth_user_id, fcm_token, platform, app_version)
  values (auth.uid(), p_token, p_platform, p_app_version)
  on conflict (fcm_token) do update set auth_user_id = excluded.auth_user_id, platform = excluded.platform,
    app_version = excluded.app_version, updated_at = now();
  -- at most 10 phones per login (the oldest go)
  delete from public.device_tokens where auth_user_id = auth.uid() and id not in (
    select id from public.device_tokens where auth_user_id = auth.uid() order by updated_at desc limit 10);
  update public.customers set last_app_version = p_app_version, device_model = coalesce(p_device_model, device_model)
  where id = public.current_customer_id();
end $$;

create or replace function public.touch_login(p_app_version text default null, p_device_model text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform public._chk_len(p_app_version, 40, 'app_version');
  perform public._chk_len(p_device_model, 120, 'device_model');
  update public.customers set last_login_at = now(),
    last_app_version = coalesce(p_app_version, last_app_version), device_model = coalesce(p_device_model, device_model)
  where id = public.current_customer_id();
  return public.my_profile();
end $$;

-- ============================================================================================
-- A14 challans: no negative rates, no far past / future dates; dispatch only from its bookings
-- ============================================================================================
create or replace function public.generate_challan(p_customer uuid, p_booking_ids uuid[], p_items jsonb, p_date date,
  p_transport text, p_vehicle text, p_lr text, p_notes text, p_visible boolean default true) returns jsonb
language plpgsql security definer set search_path = public as $$
declare aid uuid := public.assert_admin(); mgr boolean := public.is_manager(); items jsonb; tq int; ta numeric; disc numeric := 0;
        no text; cid uuid; bno text; ln jsonb; today date := (now() at time zone 'Asia/Kolkata')::date;
        d date := coalesce(p_date, (now() at time zone 'Asia/Kolkata')::date);
begin
  if not exists(select 1 from public.customers where id = p_customer) then raise exception 'not_found'; end if;
  if d > today + 1 or d < today - 45 then raise exception 'bad_date'; end if;
  perform public._chk_len(p_transport, 120, 'transport');
  perform public._chk_len(p_vehicle, 40, 'vehicle');
  perform public._chk_len(p_lr, 60, 'lr');
  perform public._chk_len(p_notes, 1000, 'notes');
  if exists(select 1 from public.bookings where id = any(coalesce(p_booking_ids, '{}')) and customer_id <> p_customer) then
    raise exception 'bookings_of_one_customer_only';
  end if;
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
      -- dispatch: only lines of the chosen bookings, at their booked price, up to the booked (or dispatched) quantity
      if coalesce(array_length(p_booking_ids, 1), 0) = 0 then raise exception 'not_allowed'; end if;
      if exists (
        with req as (select x->>'code' code, (x->>'rate')::numeric rate, sum((x->>'qty')::int) q
                     from jsonb_array_elements(p_items) x where (x->>'qty')::int > 0 group by 1, 2),
             av as (select i.code, i.unit_price rate,
                           sum(case when b.status in ('dispatched','completed') then i.qty_dispatched else i.qty_ordered end) q
                    from public.booking_items i join public.bookings b on b.id = i.booking_id
                    where b.id = any(p_booking_ids) group by 1, 2)
        select 1 from req left join av on av.code = req.code and av.rate = req.rate where av.q is null or req.q > av.q)
      then raise exception 'not_allowed'; end if;
    end if;
    select jsonb_agg(jsonb_build_object('code', x->>'code',
                     'name', case when mgr then x->>'name' else coalesce((select i.name from public.booking_items i
                                where i.booking_id = any(p_booking_ids) and i.code = x->>'code' limit 1), x->>'name') end,
                     'qty', (x->>'qty')::int,
                     'rate', (x->>'rate')::numeric, 'amount', round((x->>'qty')::int * (x->>'rate')::numeric, 2)))
    into items from jsonb_array_elements(p_items) x where (x->>'qty')::int > 0;
  else
    select jsonb_agg(jsonb_build_object('code', i.code, 'name', i.name,
                     'qty', case when b.status in ('dispatched','completed') then i.qty_dispatched else i.qty_ordered end,
                     'rate', i.unit_price,
                     'amount', round(i.unit_price * case when b.status in ('dispatched','completed') then i.qty_dispatched else i.qty_ordered end, 2))
                     order by b.booking_no, i.code)
    into items from public.booking_items i join public.bookings b on b.id = i.booking_id
    where b.id = any(p_booking_ids)
      and (case when b.status in ('dispatched','completed') then i.qty_dispatched else i.qty_ordered end) > 0;
    select coalesce(sum(extra_discount_amt + coupon_discount_amt), 0) into disc from public.bookings where id = any(p_booking_ids);
  end if;
  if items is null then raise exception 'no_items'; end if;
  select sum((x->>'qty')::int), sum((x->>'amount')::numeric) into tq, ta from jsonb_array_elements(items) x;
  disc := least(disc, ta);
  no := public._next_challan_no(d);
  insert into public.challans(challan_no, customer_id, booking_ids, date, items, total_qty, total_amount, discount_amt, net_amount,
                              transport, vehicle_no, lr_no, notes, visible_to_customer, by_admin_id)
  values (no, p_customer, coalesce(p_booking_ids, '{}'), d, items, tq, ta, disc, ta - disc,
          p_transport, p_vehicle, p_lr, p_notes, p_visible, aid)
  returning id into cid;
  if p_visible and coalesce(array_length(p_booking_ids, 1), 0) > 0 then
    select string_agg('#' || booking_no, ', ') into bno from public.bookings where id = any(p_booking_ids);
    perform public.notify_customer(p_customer, 'push_challan_ready', jsonb_build_object('challan', no, 'no', ltrim(bno, '#')),
      'order', 'booking', p_booking_ids[1]::text);
  end if;
  return jsonb_build_object('id', cid, 'challan_no', no);
end $$;

-- ============================================================================================
-- A15 my_price only for products the caller may see
-- ============================================================================================
create or replace function public.my_price(p_product uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select v.my_price from public.v_catalogue v where v.id = p_product
$$;

-- ============================================================================================
-- A16 analytics: one "opened" per person per notification; dismiss only a reminder that was shown
-- ============================================================================================
alter table public.notification_reads add column if not exists opened_at timestamptz;
-- reads are written only through mark_notifications_read (else a user could reset opened_at and count again)
revoke insert, update, delete on public.notification_reads from anon, authenticated;

create or replace function public.mark_notifications_read(p_ids uuid[] default null) returns void
language plpgsql security definer set search_path = public as $$
declare cu uuid := public.current_customer_user_id();
begin
  if cu is null then return; end if;
  if coalesce(array_length(p_ids, 1), 0) > 200 then raise exception 'too_many'; end if;
  insert into public.notification_reads(notification_id, customer_user_id)
  select i.id, cu from public._my_notification_ids() i where p_ids is null or i.id = any(p_ids)
  on conflict do nothing;
  if p_ids is not null then
    with o as (
      update public.notification_reads set opened_at = now()
      where customer_user_id = cu and opened_at is null and notification_id = any(p_ids)
        and notification_id in (select id from public._my_notification_ids())
      returning notification_id)
    update public.notifications set opened_count = opened_count + 1 where id in (select notification_id from o);
  end if;
end $$;

create or replace function public.dismiss_reminder(p_id uuid, p_clicked boolean default false) returns void
language sql security definer set search_path = public as $$
  insert into public.reminder_dismissals(reminder_id, customer_user_id, clicked)
  select p_id, cu.id, coalesce(p_clicked, false)
  from public.customer_users cu
  where cu.auth_user_id = auth.uid() and cu.is_active
    and exists (select 1 from public.reminder_views v where v.reminder_id = p_id and v.customer_user_id = cu.id)
    and (select count(*) from public.reminder_dismissals d where d.reminder_id = p_id and d.customer_user_id = cu.id
         and d.dismissed_at > now() - interval '1 hour') < 5;
$$;

-- ============================================================================================
-- A17 a challan PDF / dispatch document is always our own file in the documents bucket
-- ============================================================================================
alter table public.challans drop constraint if exists challans_pdf_path;
alter table public.challans add constraint challans_pdf_path
  check (pdf_url is null or pdf_url = 'challans/' || challan_no || '.pdf') not valid;
alter table public.dispatch_details drop constraint if exists dispatch_document_path;
alter table public.dispatch_details add constraint dispatch_document_path
  check (document_url is null or (document_url like 'dispatch/' || booking_id::text || '/%'
         and length(document_url) <= 300 and document_url !~ '(\.\.|//|\\|[[:cntrl:]])')) not valid;

-- ============================================================================================
-- A21 public media bucket (banners, product photos, catalogues): managers and the owner only
-- ============================================================================================
do $$ begin
  if exists(select 1 from information_schema.schemata where schema_name = 'storage') then
    execute 'drop policy if exists media_admin_write on storage.objects';
    execute $p$create policy media_admin_write on storage.objects for all to authenticated
      using (bucket_id = 'media' and public.is_manager()) with check (bucket_id = 'media' and public.is_manager())$p$;
  end if;
end $$;

-- ============================================================================================
-- A22 picture and spare lists only for products the caller may see. (catalogue_margin_pct stays public:
-- the app prints it into the dealer's own catalogue PDF, features/products/catalogue.dart.)
-- ============================================================================================
drop policy if exists product_images_read on public.product_images;
create policy product_images_read on public.product_images for select to authenticated
  using (public.is_admin() or exists (select 1 from public.v_catalogue v where v.id = product_id));
drop policy if exists product_spares_read on public.product_spares;
create policy product_spares_read on public.product_spares for select to authenticated
  using (public.is_admin() or exists (select 1 from public.v_catalogue v where v.id = machine_id));
