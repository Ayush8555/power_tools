-- Role-by-role regression and security checks. Runs after flow_test.sql on the same database.
-- Every check raises an exception on failure, so run.sh stops with a non-zero exit.
\set ON_ERROR_STOP 1
\set QUIET 1
set client_min_messages = notice;

-- ---------- helpers ----------
create or replace function pg_temp.as_user(u text) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u, false), set_config('role', 'authenticated', false) $$;
create or replace function pg_temp.as_anon() returns void language sql as $$
  select set_config('request.jwt.claim.sub', '', false), set_config('role', 'anon', false) $$;
create or replace function pg_temp.as_su() returns void language sql as $$
  select set_config('role', 'postgres', false), set_config('request.jwt.claim.sub', '', false) $$;

create or replace function pg_temp.ok(c boolean, label text) returns void language plpgsql as $$
begin
  if c is not true then raise exception 'FAIL: %', label; end if;
  raise notice 'ok    %', label;
end $$;

-- the statement must raise an error (any error: permission, RLS check, not_allowed ...)
create or replace function pg_temp.denied(q text, label text) returns void language plpgsql as $$
begin
  begin execute q;
  exception when others then raise notice 'ok    % -> %', label, sqlerrm; return; end;
  raise exception 'FAIL: % was allowed', label;
end $$;

-- the statement must be refused as "not an admin / wrong role", not fail for another reason
create or replace function pg_temp.not_allowed(q text, label text) returns void language plpgsql as $$
begin
  begin execute q;
  exception when others then
    if sqlerrm ~ 'not_allowed|permission denied|row-level security' then raise notice 'ok    % -> %', label, sqlerrm; return; end if;
    raise exception 'FAIL: % failed for another reason: %', label, sqlerrm;
  end;
  raise exception 'FAIL: % was allowed', label;
end $$;

-- a write must change no row (refused, or filtered away by row-level security)
create or replace function pg_temp.no_rows(q text, label text) returns void language plpgsql as $$
declare n int;
begin
  begin execute q; get diagnostics n = row_count;
  exception when others then raise notice 'ok    % -> %', label, sqlerrm; return; end;
  if n > 0 then raise exception 'FAIL: % changed % row(s)', label, n; end if;
  raise notice 'ok    % (0 rows)', label;
end $$;

-- the statement must run without error
create or replace function pg_temp.allowed(q text, label text) returns void language plpgsql as $$
begin
  begin execute q;
  exception when others then raise exception 'FAIL: % was refused: %', label, sqlerrm; end;
  raise notice 'ok    % (allowed)', label;
end $$;

-- rows of every public table/view the current role can see (errors count as nothing)
create or replace function pg_temp.visible() returns jsonb language plpgsql as $$
declare t text; n int; out jsonb := '{}';
begin
  for t in select c.relname from pg_class c join pg_namespace s on s.oid = c.relnamespace
           where s.nspname = 'public' and c.relkind in ('r','v') order by 1 loop
    begin execute format('select count(*) from public.%I', t) into n;
    exception when others then n := 0; end;
    if n > 0 then out := out || jsonb_build_object(t, n); end if;
  end loop;
  return out;
end $$;

-- ---------- extra people: manager, dispatch, second retail ----------
select pg_temp.as_su();
insert into auth.users(id, email, raw_user_meta_data) values
 ('a0000000-0000-0000-0000-000000000002', 'manager@ameen.test', '{"is_admin": true}'),
 ('a0000000-0000-0000-0000-000000000003', 'dispatch@ameen.test', '{"is_admin": true}'),
 ('a0000000-0000-0000-0000-000000000009', 'offadmin@ameen.test', '{"is_admin": true}'),
 ('b0000000-0000-0000-0000-000000000005', 'retail2@ameen.test', '{"kind":"retail","owner_name":"Anil Varma","phone":"9123456780","city":"Warangal"}');
insert into admins(auth_user_id, name, email, role, is_active) values
 ('a0000000-0000-0000-0000-000000000002', 'Shop Manager', 'manager@ameen.test', 'manager', true),
 ('a0000000-0000-0000-0000-000000000003', 'Dispatch Boy', 'dispatch@ameen.test', 'dispatch', true),
 ('a0000000-0000-0000-0000-000000000009', 'Old Staff', 'offadmin@ameen.test', 'manager', false);
select id as t1 from products where code = 'T0001' \gset
select id as t13 from products where code = 'T0013' \gset
select id as w2 from customers where email = 'w2@ameen.test' \gset
select id as pend from customers where email = 'pending@ameen.test' \gset
select id as pc1 from price_categories where name = 'Category 1' \gset
select id as ch from challans where not is_cancelled limit 1 \gset

-- retail2 books something, so other people have a booking to poke at
select pg_temp.as_user('b0000000-0000-0000-0000-000000000005');
select cart_set(:'t13', 1, null) \gset
select (place_booking('ring first', null))->>'id' as r2_booking \gset
select pg_temp.as_su();
select id as r2_booking from bookings where customer_id = (select id from customers where email = 'retail2@ameen.test') \gset

\echo '=== 1. Not signed in (anon key only)'
select pg_temp.as_anon();
select pg_temp.ok(pg_temp.visible() = '{}', 'anon sees no rows in any table or view');
select pg_temp.denied($$select search_products('drill', 5, 0)$$, 'anon cannot search the catalogue');
select pg_temp.denied($$select my_price('$$ || :'t1' || $$')$$, 'anon cannot read a price');
select pg_temp.denied($$select place_booking('x', null)$$, 'anon cannot book');
select pg_temp.denied($$insert into customers(owner_name, phone, type, status) values ('x','9876501234','wholesale','active')$$, 'anon cannot create a customer row');
select pg_temp.denied($$insert into admins(name, email, role) values ('x','x@x.in','owner')$$, 'anon cannot create an admin');
select pg_temp.denied($$select web_deletion_request('not-an-email')$$, 'deletion form checks the email');
select pg_temp.ok((public_settings() ? 'shop_name') and not (public_settings() ?| array['owner_email','alert_emails','admin_url','low_stock_default','block_orders_above_stock']),
  'public settings show shop details but not private keys');

\echo '=== 2. Signed in, but no customer account'
select pg_temp.as_user('c0000000-0000-0000-0000-00000000000f');
select pg_temp.ok((select count(*) from v_catalogue) = 0, 'no account: catalogue is empty');
select pg_temp.ok((select count(*) from search_products('drill', 20, 0)) = 0, 'no account: search finds nothing');
select pg_temp.ok(my_price(:'t1') is null, 'no account: no price');
select pg_temp.ok(not (pg_temp.visible() ?| array['products','product_prices','price_categories','customers','bookings','settings','admins','audit_log']), 'no account: no private tables');
select pg_temp.denied($$select cart_set('$$ || :'t1' || $$', 1, null)$$, 'no account: cannot use the cart');
select pg_temp.denied($$select place_booking(null, null)$$, 'no account: cannot book');

\echo '=== 3. Wholesale applicant still waiting for approval'
select pg_temp.as_user('b0000000-0000-0000-0000-000000000004');
select pg_temp.ok((select count(*) from v_catalogue) = 0, 'pending: no catalogue or prices');
select pg_temp.ok(my_price(:'t1') is null, 'pending: no price');
select pg_temp.denied($$select cart_set('$$ || :'t1' || $$', 1, null)$$, 'pending: cannot use the cart');
select pg_temp.denied($$select place_booking(null, null)$$, 'pending: cannot book');
select pg_temp.no_rows($$update customers set status = 'active' where email = 'pending@ameen.test'$$, 'pending: cannot approve itself');

\echo '=== 4. Retail customer'
select pg_temp.as_user('b0000000-0000-0000-0000-000000000001');
select pg_temp.ok(my_price(:'t1') = 500, 'retail sees the retail price 500');
select pg_temp.ok((select my_price from v_catalogue where code = 'T0001') = 500, 'retail catalogue shows 500');
select pg_temp.ok(not (pg_temp.visible() ?| array['products','product_prices','price_categories','settings','admins','audit_log','device_tokens','stock_movements','admin_alerts','challan_counters','admin_customers','admin_products']),
  'retail cannot read price tables, settings, admins, audit log, stock or admin views');
select pg_temp.ok((select count(*) from bookings) = 0 and (select count(*) from v_my_bookings) = 0, 'retail sees no booking of someone else');
select pg_temp.denied($$do $x$ begin if booking_detail('$$ || :'r2_booking' || $$') is null then raise exception 'empty'; end if; end $x$ $$, 'retail cannot open someone else''s booking');
select pg_temp.denied($$select cancel_my_booking('$$ || :'r2_booking' || $$', 'x')$$, 'retail cannot cancel someone else''s booking');
-- direct writes to things that decide money or access
select pg_temp.no_rows($$update customers set type = 'wholesale', price_category_id = '$$ || :'pc1' || $$'$$, 'retail cannot make itself wholesale');
select pg_temp.no_rows($$update customers set special_discount_pct = 90$$, 'retail cannot give itself a discount');
select pg_temp.no_rows($$update products set retail_price = 1$$, 'retail cannot change a product price');
select pg_temp.denied($$insert into product_prices(product_id, price_category_id, price) values ('$$ || :'t1' || $$', '$$ || :'pc1' || $$', 1)$$, 'retail cannot add a price');
select pg_temp.no_rows($$update settings set value = '"hacked"' where key = 'shop_name'$$, 'retail cannot change settings');
select pg_temp.denied($$insert into admins(auth_user_id, name, email, role) values (auth.uid(), 'me', 'me@x.in', 'owner')$$, 'retail cannot make itself an admin');
select pg_temp.denied($$insert into bookings(customer_id, total_amount) values (current_customer_id(), 1)$$, 'retail cannot write a booking row directly');
select pg_temp.no_rows($$update bookings set total_amount = 1, status = 'delivered'$$, 'retail cannot edit bookings');
select pg_temp.no_rows($$delete from bookings$$, 'retail cannot delete bookings');
select pg_temp.denied($$insert into notifications(type, title_en, body_en) values ('offer', 'spam', 'spam')$$, 'retail cannot send notifications');
select pg_temp.denied($$insert into stock_movements(product_id, qty, stock_before, stock_after, reason) values ('$$ || :'t1' || $$', 1000, 0, 1000, 'purchase')$$, 'retail cannot add stock');
select pg_temp.no_rows($$update v_catalogue set my_price = 1$$, 'retail cannot write prices through the catalogue view');
select pg_temp.no_rows($$update v_my_bookings set total_amount = 1$$, 'retail cannot edit bookings through its view');
select pg_temp.no_rows($$delete from v_my_bookings$$, 'retail cannot delete bookings through its view');
select pg_temp.denied($$insert into cart_items(customer_user_id, product_id, qty) values (current_customer_user_id(), '$$ || :'t1' || $$', -5)$$, 'cart table refuses a negative quantity');
select pg_temp.denied($$insert into cart_items(customer_user_id, product_id, qty) select '00000000-0000-0000-0000-000000000000'::uuid, '$$ || :'t1' || $$', 1$$, 'retail cannot put items in someone else''s cart');
-- every staff function says no
select pg_temp.not_allowed(q, 'retail: ' || split_part(q, '(', 1)) from unnest(array[
  $$select admin_add_stock('$$ || :'t1' || $$', 10, 'purchase', null, null, null)$$,
  $$select admin_save_prices('$$ || :'t1' || $$', 1, '{}')$$,
  $$select admin_bulk_increase(null, 50)$$,
  $$select admin_bulk_category_price(null, 50, null)$$,
  $$select admin_dashboard(now() - interval '1 day', now())$$,
  $$select admin_report('sales_by_day', now() - interval '1 day', now())$$,
  $$select admin_search('a')$$,
  $$select admin_set_booking_status('$$ || :'r2_booking' || $$', 'cancelled', null)$$,
  $$select admin_booking_discount('$$ || :'r2_booking' || $$', 100, null, null)$$,
  $$select approve_customer('$$ || :'pend' || $$', 'wholesale', null, 50, null, null)$$,
  $$select set_customer_discount('$$ || :'w2' || $$', 90)$$,
  $$select set_customer_pricing('$$ || :'w2' || $$', 'retail', null)$$,
  $$select set_customer_status('$$ || :'w2' || $$', 'blocked')$$,
  $$select reject_customer('$$ || :'pend' || $$', 'x')$$,
  $$select admin_import_stock_prices('[]')$$,
  $$select notify_pending_back('$$ || :'t1' || $$')$$,
  $$select generate_challan('$$ || :'w2' || $$', array[]::uuid[], '[]', current_date, null, null, null, null, true)$$
]) q;
-- booking total is worked out by the server from the customer's own price
select cart_set(:'t1', 2, 'two please') \gset
select (place_booking('retail check', null))->>'id' as r1_booking \gset
select pg_temp.as_su();
select pg_temp.ok((select total_amount from bookings where id = :'r1_booking') = 1000, 'retail booking total = 2 x 500 = 1000');
select pg_temp.ok((select customer_id from bookings where id = :'r1_booking') = (select id from customers where email = 'retail@ameen.test'), 'booking belongs to the person who placed it');
-- applying for wholesale only sends a request
select pg_temp.as_user('b0000000-0000-0000-0000-000000000001');
select apply_wholesale('Kumar Tools', null, 'Ameerpet, Hyderabad', null) \gset
select pg_temp.ok(my_profile()->>'type' = 'retail' and my_price(:'t1') = 500, 'applying for wholesale does not change prices before approval');

\echo '=== 5. Wholesale customers'
select pg_temp.as_user('b0000000-0000-0000-0000-000000000002');
select pg_temp.ok(my_price(:'t1') = 380, 'w1: Category 1 price 400 less own 5% = 380');
select pg_temp.ok((select count(*) from customers where email <> 'w1@ameen.test') = 0, 'w1 cannot read other customers');
select pg_temp.ok((select count(*) from v_my_bookings where id = :'r2_booking') = 0, 'w1 cannot see retail2''s booking');
select pg_temp.as_user('b0000000-0000-0000-0000-000000000003');
select pg_temp.ok(my_price(:'t1') = 420, 'w2: Category 2 price 420');

\echo '=== 6. Dispatch staff'
select pg_temp.as_user('a0000000-0000-0000-0000-000000000003');
select pg_temp.not_allowed($$select admin_dashboard(now() - interval '7 days', now())$$, 'dispatch cannot open the dashboard (README role table)');
select pg_temp.allowed($$select admin_add_stock('$$ || :'t13' || $$', 5, 'purchase', 'Supplier', 'B-1', null)$$, 'dispatch adds incoming stock');
select pg_temp.not_allowed($$select admin_add_stock('$$ || :'t13' || $$', -5, 'damage', null, null, null)$$, 'dispatch cannot remove stock');
select pg_temp.not_allowed($$select admin_save_prices('$$ || :'t1' || $$', 1, '{}')$$, 'dispatch cannot change prices');
select pg_temp.not_allowed($$select approve_customer('$$ || :'pend' || $$', 'wholesale', null, null, null, null)$$, 'dispatch cannot approve customers');
select pg_temp.not_allowed($$select admin_booking_discount('$$ || :'r2_booking' || $$', 100, null, 'x')$$, 'dispatch cannot give a discount');
select pg_temp.not_allowed($$select admin_report('sales_by_day', now() - interval '1 day', now())$$, 'dispatch cannot open reports');
select pg_temp.no_rows($$update products set retail_price = 1 where id = '$$ || :'t1' || $$'$$, 'dispatch cannot edit products directly');
select pg_temp.no_rows($$update customers set special_discount_pct = 50$$, 'dispatch cannot edit customers directly');
select pg_temp.no_rows($$update bookings set total_amount = 1, subtotal = 1 where id = '$$ || :'r2_booking' || $$'$$, 'dispatch cannot rewrite a booking amount directly');
select pg_temp.no_rows($$update booking_items set unit_price = 1, line_total = 1 where booking_id = '$$ || :'r2_booking' || $$'$$, 'dispatch cannot rewrite item prices directly');
select pg_temp.no_rows($$delete from bookings where id = '$$ || :'r2_booking' || $$'$$, 'dispatch cannot delete a booking');
select pg_temp.denied($$update challans set net_amount = 1, total_amount = 1 where id = '$$ || :'ch' || $$'$$, 'dispatch cannot change a challan amount');
select pg_temp.allowed($$update challans set visible_to_customer = false where id = '$$ || :'ch' || $$'$$, 'dispatch hides a challan from the customer');
select pg_temp.denied($$delete from challans where id = '$$ || :'ch' || $$'$$, 'dispatch cannot delete a challan');
select pg_temp.no_rows($$update settings set value = '"x"' where key = 'shop_name'$$, 'dispatch cannot change settings');
select pg_temp.denied($$update admins set role = 'owner' where auth_user_id = auth.uid()$$, 'dispatch cannot promote itself');
select pg_temp.allowed($$update admins set name = 'Dispatch Raju' where auth_user_id = auth.uid()$$, 'dispatch can rename itself');
select pg_temp.allowed($$select admin_set_booking_status('$$ || :'r2_booking' || $$', 'confirmed', 'checked')$$, 'dispatch confirms a booking');

\echo '=== 7. Manager'
select pg_temp.as_user('a0000000-0000-0000-0000-000000000002');
select pg_temp.allowed($$select admin_report('sales_by_day', now() - interval '30 days', now())$$, 'manager opens reports');
select pg_temp.ok((select count(*) from settings) > 5, 'manager reads settings');
select pg_temp.allowed($$update settings set value = '12' where key = 'catalogue_margin_pct'$$, 'manager changes the catalogue margin');
select pg_temp.no_rows($$update settings set value = '"x"' where key = 'shop_name'$$, 'manager cannot change shop details (owner only)');
select pg_temp.denied($$insert into admins(auth_user_id, name, email, role) values (gen_random_uuid(), 'x', 'x@x.in', 'owner')$$, 'manager cannot add an admin');
select pg_temp.denied($$update admins set role = 'owner' where auth_user_id = auth.uid()$$, 'manager cannot promote itself');
select pg_temp.no_rows($$update admins set is_active = false where role = 'owner'$$, 'manager cannot switch off the owner');
select pg_temp.allowed($$select admin_booking_discount('$$ || :'r2_booking' || $$', 50, null, 'loyal customer')$$, 'manager gives a booking discount');

\echo '=== 8. Switched-off staff'
select pg_temp.as_user('a0000000-0000-0000-0000-000000000009');
select pg_temp.ok(not is_admin(), 'inactive admin is not an admin');
select pg_temp.not_allowed($$select admin_dashboard(now() - interval '1 day', now())$$, 'inactive admin cannot open the dashboard');
select pg_temp.ok((select count(*) from customers) = 0 and (select count(*) from bookings) = 0, 'inactive admin reads nothing');

\echo '=== 9. Owner'
select pg_temp.as_user('a0000000-0000-0000-0000-000000000001');
select pg_temp.allowed($$update settings set value = '"Madina Power Tools"' where key = 'shop_name'$$, 'owner changes shop details');
select pg_temp.denied($$update admins set role = 'manager' where auth_user_id = auth.uid()$$, 'the last owner cannot step down');
select pg_temp.denied($$update products set stock_qty = 999 where id = '$$ || :'t1' || $$'$$, 'even the owner cannot type stock in directly');
select pg_temp.no_rows($$update bookings set total_amount = 1$$, 'even the owner changes booking amounts only through the checked functions');
select pg_temp.allowed($$update challans set is_cancelled = true where id = '$$ || :'ch' || $$'$$, 'owner cancels a challan');
select pg_temp.denied($$update challans set is_cancelled = false where id = '$$ || :'ch' || $$'$$, 'a cancelled challan cannot be brought back');

\echo '=== 10. Attack round 1 regressions (0018)'
select pg_temp.as_su();
select id as w1 from customers where email = 'w1@ameen.test' \gset
select id as r1 from customers where email = 'retail@ameen.test' \gset

-- A1: nobody joins a firm through sign-up metadata; only a live invite token for that exact email works
insert into auth.users(id, email, raw_user_meta_data) values
 ('e0000000-0000-0000-0000-000000000001', 'evil1@attacker.test', jsonb_build_object('staff_of', :'w1', 'name', 'Evil', 'phone', '9123400011'));
select pg_temp.ok((select count(*) from customer_users where auth_user_id = 'e0000000-0000-0000-0000-000000000001' and customer_id = :'w1') = 0,
  'A1 staff_of in sign-up metadata does not attach the user to that firm');
select pg_temp.ok((select role from customer_users where auth_user_id = 'e0000000-0000-0000-0000-000000000001') = 'owner',
  'A1 such a sign-up only gets its own (new) customer account');
select pg_temp.denied($$insert into auth.users(email, raw_user_meta_data) values ('evil2@attacker.test', '{"staff_of":"$$ || :'w1' || $$","name":"x"}')$$,
  'A1 staff_of without a valid mobile is refused like any sign-up');
select pg_temp.denied($$insert into auth.users(email, raw_user_meta_data) values ('evil3@attacker.test', '{"staff_invite":"guessguessguessguessguessguessguess12"}')$$,
  'A1 a made-up invite token is refused');
insert into staff_invites(token, customer_id, email, name, phone) values (repeat('a', 40), :'w1', 'helper@ameen.test', 'Shop Helper', '9123400012');
select pg_temp.denied($$insert into auth.users(email, raw_user_meta_data) values ('other@attacker.test', jsonb_build_object('staff_invite', repeat('a', 40)))$$,
  'A1 an invite token only works for the invited email');
insert into auth.users(id, email, raw_user_meta_data, email_confirmed_at, invited_at) values
 ('e0000000-0000-0000-0000-000000000002', 'helper@ameen.test', jsonb_build_object('staff_invite', repeat('a', 40)), null, now());
select pg_temp.ok(not exists(select 1 from customer_users where auth_user_id = 'e0000000-0000-0000-0000-000000000002'),
  'D2 an invite alone links nobody to the firm');
update auth.users set email_confirmed_at = now() where id = 'e0000000-0000-0000-0000-000000000002';
select pg_temp.as_user('e0000000-0000-0000-0000-000000000002');
select (staff_invite_info())->>'firm' as inv_firm \gset
select accept_staff_invite();
select pg_temp.as_su();
select pg_temp.ok(:'inv_firm' <> '', 'D2 the invite page shows the inviting firm');
select pg_temp.ok((select role = 'staff' and customer_id = :'w1' and name = 'Shop Helper' from customer_users where auth_user_id = 'e0000000-0000-0000-0000-000000000002'),
  'A1 the invited email becomes staff of the inviting firm');
select pg_temp.denied($$insert into auth.users(email, raw_user_meta_data) values ('HELPER@ameen.test', jsonb_build_object('staff_invite', repeat('a', 40)))$$,
  'A1 an invite token works only once');
select pg_temp.as_anon();
select pg_temp.denied($$select * from staff_invites$$, 'A1 nobody reads the invite tokens through the API (anon)');
select pg_temp.as_user('b0000000-0000-0000-0000-000000000002');
select pg_temp.denied($$select * from staff_invites$$, 'A1 a dealer cannot read invite tokens either');
select pg_temp.denied($$insert into staff_invites(token, customer_id, email, name) values (repeat('b', 40), current_customer_id(), 'x@x.in', 'x')$$,
  'A1 a dealer cannot write invite tokens directly');

-- A5: an unconfirmed sign-up owns nothing; the customer row appears when the email code is entered
select pg_temp.as_su();
insert into auth.users(id, email, raw_user_meta_data, email_confirmed_at) values
 ('e0000000-0000-0000-0000-000000000003', 'squat@attacker.test', '{"kind":"wholesale","owner_name":"Squat","phone":"7013400021"}', null);
select pg_temp.ok(not exists(select 1 from customers where phone = '7013400021'), 'A5 an unconfirmed sign-up creates no customer row');
insert into auth.users(id, email, raw_user_meta_data) values
 ('e0000000-0000-0000-0000-000000000004', 'realowner@ameen.test', '{"kind":"retail","owner_name":"Real Owner","phone":"7013400021"}');
select pg_temp.ok((select status from customers where phone = '7013400021') = 'active', 'A5 the real owner can still register a number an unconfirmed sign-up typed');
update auth.users set email_confirmed_at = now() where id = 'e0000000-0000-0000-0000-000000000003';
select pg_temp.ok((select count(*) from customers where phone = '7013400021') = 1
                   and not exists (select 1 from customer_users where auth_user_id = 'e0000000-0000-0000-0000-000000000003'),
  'A5/C1 confirming later cannot take a number that is now registered (no customer row is made for it)');
insert into auth.users(id, email, raw_user_meta_data, email_confirmed_at) values
 ('e0000000-0000-0000-0000-000000000005', 'late@ameen.test', '{"kind":"wholesale","owner_name":"Late Dealer","firm_name":"Late Traders","phone":"7013400022"}', null);
update auth.users set email_confirmed_at = now() where id = 'e0000000-0000-0000-0000-000000000005';
select pg_temp.ok((select status from customers where phone = '7013400022') = 'pending_approval', 'A5 entering the email code creates the waiting dealer');
select pg_temp.denied($$insert into auth.users(email, raw_user_meta_data) values ('gst@ameen.test', '{"kind":"wholesale","owner_name":"G","phone":"7013400023","gstin":"FAKEGSTIN"}')$$,
  'A11 sign-up with a malformed GSTIN is refused');
select pg_temp.denied($$insert into auth.users(email, raw_user_meta_data) values ('long@ameen.test', jsonb_build_object('kind','retail','phone','7013400024','owner_name', repeat('A', 5000)))$$,
  'A11 sign-up with a 5000-letter name is refused');
insert into auth.users(id, email, raw_user_meta_data) values
 ('e0000000-0000-0000-0000-000000000006', 'photo@ameen.test', '{"kind":"wholesale","owner_name":"P","phone":"7013400025","shop_photo_url":"https://127.0.0.1:8025/track.png"}');
select pg_temp.ok((select shop_photo_url from customers where phone = '7013400025') is null, 'A18 a sign-up cannot set an outside image URL');

-- A6: a staff member can only ask to delete their own login
select pg_temp.as_user('e0000000-0000-0000-0000-000000000002');
select request_account_deletion();
select pg_temp.as_su();
select pg_temp.ok((select customer_user_id is not null and email = 'helper@ameen.test' from deletion_requests
                   where customer_id = :'w1' and processed_at is null), 'A6 a staff request is recorded for that staff login only');
select pg_temp.as_user('b0000000-0000-0000-0000-000000000002');
select pg_temp.ok(not (my_profile()->>'pending_deletion')::boolean, 'A6 the owner''s account is not marked for deletion by a staff request');
select pg_temp.as_user('a0000000-0000-0000-0000-000000000002');
select complete_deletion((select id from deletion_requests where customer_id = :'w1' and customer_user_id is not null and processed_at is null));
select pg_temp.as_su();
select pg_temp.ok((select status from customers where id = :'w1') = 'active'
                  and (select not is_active and email is null from customer_users where auth_user_id = 'e0000000-0000-0000-0000-000000000002'),
  'A6 completing it removes the staff login and leaves the dealer account active');

-- A3 A4: the web form (no sign-in) cannot delete anything by itself; floods are refused, not silently dropped
select pg_temp.as_anon();
select web_deletion_request('late@ameen.test');
select pg_temp.as_su();
select pg_temp.ok((select not verified from deletion_requests where email = 'late@ameen.test' and processed_at is null), 'A3 a web request is stored as not verified');
select pg_temp.as_user('e0000000-0000-0000-0000-000000000005');
select pg_temp.ok(not (my_profile()->>'pending_deletion')::boolean, 'A3 an unverified web request does not show as a pending deletion in the app');
select pg_temp.as_user('a0000000-0000-0000-0000-000000000002');
select pg_temp.denied($$select complete_deletion((select id from deletion_requests where email = 'late@ameen.test' and processed_at is null))$$,
  'A3 an unverified web request for an existing account cannot be completed');
select pg_temp.as_user('a0000000-0000-0000-0000-000000000003');
select pg_temp.not_allowed($$select verify_deletion_request((select id from deletion_requests where email = 'late@ameen.test' and processed_at is null))$$,
  'A3 dispatch cannot verify a deletion request');
select pg_temp.as_user('a0000000-0000-0000-0000-000000000002');
select verify_deletion_request((select id from deletion_requests where email = 'late@ameen.test' and processed_at is null));
select complete_deletion((select id from deletion_requests where email = 'late@ameen.test' and processed_at is null));
select pg_temp.as_su();
select pg_temp.ok((select status from customers where phone is null and firm_name like 'Deleted customer #%' and id in
                   (select customer_id from customer_users where auth_user_id = 'e0000000-0000-0000-0000-000000000005')) = 'deleted',
  'A3 after a manager verifies it, the request completes');
select pg_temp.as_anon();
select web_deletion_request('flood' || g || '@junk.test') from generate_series(1, 100) g;
select web_deletion_request('flood-extra@junk.test');
select web_deletion_request('retail2@ameen.test');
select pg_temp.as_su();
select pg_temp.ok((select count(*) from deletion_requests where email like 'flood%@junk.test') = 100
                  and (select count(*) from deletion_requests where email = 'retail2@ameen.test') = 1,
  'A4/B2 a flood of unknown emails is capped quietly and does not block a real account''s request');
delete from deletion_requests where email like 'flood%@junk.test';
select pg_temp.as_anon();
select web_deletion_request('retail2@ameen.test');
select pg_temp.as_su();
select pg_temp.ok((select count(*) from deletion_requests where email = 'retail2@ameen.test') = 1, 'A4 a repeat for the same email adds nothing');
delete from deletion_requests where email = 'retail2@ameen.test';

-- A7: applying for wholesale changes nothing on the account until approval
select pg_temp.as_user('b0000000-0000-0000-0000-000000000001');
select pg_temp.denied($$select apply_wholesale('X', 'FAKEGSTIN', 'Somewhere', null)$$, 'A7 a malformed GSTIN is refused');
select pg_temp.denied($$select apply_wholesale('X', null, 'Somewhere', 'https://127.0.0.1:8025/track.png')$$, 'A18 an outside shop photo URL is refused');
select apply_wholesale('=HYPERLINK("http://x","Click")', '36ABCDE1234F1Z5', 'changed without approval', 'b0000000-0000-0000-0000-000000000001/shop.jpg');
select pg_temp.as_su();
select pg_temp.ok((select firm_name is distinct from '=HYPERLINK("http://x","Click")' and coalesce(address, '') <> 'changed without approval'
                          and coalesce(gstin, '') <> '36ABCDE1234F1Z5' and wholesale_application->>'gstin' = '36ABCDE1234F1Z5'
                   from customers where id = :'r1'), 'A7 firm, GSTIN and address stay as they were until approval');
select pg_temp.as_user('a0000000-0000-0000-0000-000000000002');
select approve_customer(:'r1', 'wholesale', :'pc1', 0, 0, null);
select pg_temp.as_su();
select pg_temp.ok((select type = 'wholesale' and gstin = '36ABCDE1234F1Z5' and address = 'changed without approval' and wholesale_application is null
                   from customers where id = :'r1'), 'A7 approval copies the applied details');
update customers set type = 'retail', requested_type = 'retail', price_category_id = null, firm_name = null, gstin = null where id = :'r1';
select pg_temp.as_user('b0000000-0000-0000-0000-000000000002');
select pg_temp.denied($$select apply_wholesale('X', null, 'Y', null)$$, 'A7 a wholesaler cannot re-apply (and rewrite the firm)');

-- A8: an admin call on a row that does not exist sends nothing to anyone
select pg_temp.as_user('a0000000-0000-0000-0000-000000000003');
select pg_temp.denied($$select reply_ticket('00000000-0000-0000-0000-000000000000', 'x')$$, 'A8 reply to a missing help request fails');
select pg_temp.as_user('a0000000-0000-0000-0000-000000000002');
select pg_temp.denied($$select admin_booking_discount('00000000-0000-0000-0000-000000000000', 1, null, 'x')$$, 'A8 discount on a missing booking fails');
select pg_temp.denied($$select admin_update_booking_item('00000000-0000-0000-0000-000000000000', 1)$$, 'A8 edit of a missing booking item fails');
select pg_temp.as_su();
select pg_temp.ok(not exists(select 1 from notifications where customer_id is null and audience = 'customer'), 'A8 no personal notification without a customer exists');
select pg_temp.denied($$insert into notifications(audience, type, title_en, body_en) values ('customer', 'order', 'x', 'x')$$,
  'A8 the table refuses a personal notification without a customer');

-- A10: dispatch sees orders, stock, challans, pending items and help, not money reports, price lists or settings
select pg_temp.as_user('a0000000-0000-0000-0000-000000000003');
select pg_temp.not_allowed($$select admin_customer_summary('$$ || :'w2' || $$')$$, 'A10 dispatch cannot open a customer purchase summary');
select pg_temp.ok((select count(*) from product_prices) = 0 and (select count(*) from price_categories) = 0, 'A10 dispatch cannot read the wholesale price lists');
select pg_temp.ok(not exists(select 1 from settings where key not in ('shop_name','logo_url','address','gstin','support_phone','support_whatsapp')),
  'A10 dispatch reads only the shop details a challan prints');
select pg_temp.ok(not exists(select 1 from jsonb_array_elements(admin_search('98')) x where x->>'kind' = 'customer'), 'A10 dispatch top-bar search does not list customers');
select pg_temp.ok((select count(*) from products) > 0 and (select count(*) from bookings) > 0 and (select count(*) from challans) > 0,
  'A10 dispatch still reads products (stock), bookings and challans');
select pg_temp.as_user('a0000000-0000-0000-0000-000000000002');
select pg_temp.ok((select count(*) from product_prices) > 0 and (select count(*) from price_categories) > 0 and (select count(*) from settings where key = 'owner_email') = 1,
  'A10 the manager still reads prices and settings');
select pg_temp.allowed($$select admin_dashboard(now() - interval '7 days', now())$$, 'A10 the manager still opens the dashboard');
select pg_temp.ok(exists(select 1 from jsonb_array_elements(admin_search('98')) x where x->>'kind' = 'customer'), 'A10 manager search still finds customers');

-- A11: lengths and per-customer limits on what customers write
select pg_temp.as_user('b0000000-0000-0000-0000-000000000005');
select pg_temp.denied($$select create_ticket('big', repeat('A', 3000001))$$, 'A11 a 3 MB help message is refused');
select create_ticket('help ' || g, 'please call') from generate_series(1, 5) g;
select pg_temp.denied($$select create_ticket('help 6', 'please call')$$, 'A11 the 6th help request in an hour is refused');
select pg_temp.denied($$select cart_set('$$ || :'t1' || $$', 1, repeat('n', 1000))$$, 'A11 a 1000-letter cart note is refused');
select pg_temp.denied($$select request_profile_change(jsonb_build_object('address', repeat('a', 5000)))$$, 'A11 a 5000-letter profile change is refused');
select pg_temp.denied($$select register_device(repeat('t', 5000), 'android', '1.0', null)$$, 'A11 a 5000-letter device token is refused');
select pg_temp.denied($$insert into device_tokens(auth_user_id, fcm_token) values (auth.uid(), repeat('t', 5000))$$, 'A11 the token table refuses one written directly');

-- A14: challans keep sane rates and dates; dispatch can only print what was booked, at the booked price
select pg_temp.as_su();
select pg_temp.as_user('a0000000-0000-0000-0000-000000000003');
select pg_temp.denied($$select generate_challan('$$ || :'w2' || $$', array[]::uuid[], '[{"code":"X","name":"x","qty":1,"rate":-99999}]', current_date, null, null, null, null, false)$$,
  'A14 a negative rate is refused');
select pg_temp.denied($$select generate_challan('$$ || :'w2' || $$', array[]::uuid[], '[{"code":"X","name":"x","qty":1,"rate":1}]', current_date + 400, null, null, null, null, false)$$,
  'A14 a date far in the future is refused');
select pg_temp.denied($$select generate_challan('$$ || :'w2' || $$', array[]::uuid[], '[{"code":"X","name":"x","qty":1,"rate":1}]', current_date, null, null, null, null, false)$$,
  'A14 dispatch cannot make a challan of free items');
select customer_id as r2cust, code as r2code, unit_price as r2rate from booking_items i join bookings b on b.id = i.booking_id where b.id = :'r2_booking' limit 1 \gset
select pg_temp.denied($$select generate_challan('$$ || :'r2cust' || $$', array['$$ || :'r2_booking' || $$']::uuid[], '[{"code":"$$ || :'r2code' || $$","name":"x","qty":1,"rate":1}]', current_date, null, null, null, null, false)$$,
  'A14 dispatch cannot lower the booked rate on a challan');
select pg_temp.denied($$select generate_challan('$$ || :'r2cust' || $$', array['$$ || :'r2_booking' || $$']::uuid[], '[{"code":"$$ || :'r2code' || $$","name":"x","qty":99,"rate":$$ || :'r2rate' || $$}]', current_date, null, null, null, null, false)$$,
  'A14 dispatch cannot print more than was booked');
select pg_temp.allowed($$select generate_challan('$$ || :'r2cust' || $$', array['$$ || :'r2_booking' || $$']::uuid[], '[{"code":"$$ || :'r2code' || $$","name":"x","qty":1,"rate":$$ || :'r2rate' || $$}]', current_date, null, null, null, null, false)$$,
  'A14 dispatch can still make a challan from a booking (edited quantities, booked rate)');
select pg_temp.as_user('a0000000-0000-0000-0000-000000000002');
select pg_temp.denied($$select generate_challan('$$ || :'w2' || $$', array[]::uuid[], '[{"code":"X","name":"x","qty":1,"rate":-1}]', current_date, null, null, null, null, false)$$,
  'A14 nor can a manager use a negative rate');
select pg_temp.allowed($$select generate_challan('$$ || :'w2' || $$', array[]::uuid[], '[{"code":"X","name":"x","qty":1,"rate":10}]', current_date, null, null, null, null, false)$$,
  'A14 a manager can still make a challan of free items');

-- A15: my_price only for products the caller may see
select pg_temp.as_su();
update products set show_to_retail = false where id = :'t13';
select pg_temp.as_user('b0000000-0000-0000-0000-000000000005');
select pg_temp.ok(my_price(:'t13') is null, 'A15 my_price of a product hidden from retail is empty');
select pg_temp.ok(my_price(:'t1') = 500, 'A15 my_price of a visible product still works');
-- A22: product pictures follow the same rule
select pg_temp.as_su();
insert into product_images(product_id, url) values (:'t13', 'seed/x.webp');
select pg_temp.as_user('b0000000-0000-0000-0000-000000000005');
select pg_temp.ok((select count(*) from product_images where product_id = :'t13') = 0, 'A22 pictures of a hidden product are not readable');
select pg_temp.as_su();
update products set show_to_retail = true where id = :'t13';

-- A16: opening a notification counts once per person; dismissing only a reminder that was shown
select pg_temp.as_su();
select id as n_w2 from notifications where customer_id = :'w2' limit 1 \gset
select opened_count as n_before from notifications where id = :'n_w2' \gset
select pg_temp.as_user('b0000000-0000-0000-0000-000000000005');
select mark_notifications_read(array[:'n_w2']::uuid[]) from generate_series(1, 5);
select pg_temp.as_user('b0000000-0000-0000-0000-000000000003');
select mark_notifications_read(array[:'n_w2']::uuid[]) from generate_series(1, 5);
select pg_temp.denied($$update notification_reads set opened_at = null$$, 'A16 a customer cannot reset its own read marks');
select pg_temp.as_su();
select pg_temp.ok((select opened_count from notifications where id = :'n_w2') = :n_before + 1, 'A16 five opens by the owner and five by a stranger count as one');
insert into reminders(title_en, message_en, status) values ('never shown', 'x', 'draft') returning id as rem \gset
select pg_temp.as_user('b0000000-0000-0000-0000-000000000005');
select dismiss_reminder(:'rem', true);
select pg_temp.as_su();
select pg_temp.ok(not exists(select 1 from reminder_dismissals where reminder_id = :'rem'), 'A16 a reminder that was never shown cannot be closed or clicked');

-- A17: a challan PDF link is always our own file
select pg_temp.as_user('a0000000-0000-0000-0000-000000000003');
select challan_no as chno from challans where id = :'ch' \gset
select pg_temp.denied($$update challans set pdf_url = 'https://attacker.test/fake.pdf' where id = '$$ || :'ch' || $$'$$, 'A17 a challan cannot point at an outside PDF');
select pg_temp.allowed($$update challans set pdf_url = 'challans/$$ || :'chno' || $$.pdf' where id = '$$ || :'ch' || $$'$$, 'A17 the panel can still save the generated PDF path');

-- A18: profile photo only from the customer's own folder
select pg_temp.as_user('b0000000-0000-0000-0000-000000000005');
select pg_temp.denied($$select update_my_settings(null, 'https://127.0.0.1:8025/track.png', null)$$, 'A18 an outside profile photo URL is refused');
select pg_temp.denied($$select update_my_settings(null, 'b0000000-0000-0000-0000-000000000001/photo.jpg', null)$$, 'A18 another customer''s photo path is refused');
select pg_temp.allowed($$select update_my_settings(null, 'b0000000-0000-0000-0000-000000000005/photo_1.jpg', null)$$, 'A18 a photo in the own folder is saved');

-- A21: on Supabase (storage schema present) only managers write the public media bucket
select pg_temp.as_su();
select pg_temp.ok(not exists(select 1 from information_schema.schemata where schema_name = 'storage')
                  or exists(select 1 from pg_policies where schemaname = 'storage' and policyname = 'media_admin_write' and qual like '%is_manager%'),
  'A21 media bucket writes need a manager');


-- V1 (0019): managers read deletion requests; changes only through the checked functions
select pg_temp.as_anon();
select web_deletion_request('verify-bypass@ameen.test');
select pg_temp.as_user('a0000000-0000-0000-0000-000000000002');
select pg_temp.ok((select count(*) from deletion_requests where email = 'verify-bypass@ameen.test') = 1, 'V1 a manager still sees web deletion requests');
select pg_temp.denied($$update deletion_requests set verified = true where email = 'verify-bypass@ameen.test'$$, 'V1 a manager cannot update a deletion request directly');
select pg_temp.denied($$insert into deletion_requests(email, source, verified) values ('x@ameen.test', 'web', true)$$, 'V1 a manager cannot insert a deletion request directly');
select pg_temp.as_su();
select pg_temp.ok((select not verified from deletion_requests where email = 'verify-bypass@ameen.test'),
  'V1 a manager cannot mark a request verified without verify_deletion_request');
delete from deletion_requests where email = 'verify-bypass@ameen.test';

-- V2 (0019): every challan line has a quantity and a rate
select pg_temp.as_user('a0000000-0000-0000-0000-000000000002');
select pg_temp.denied($$select generate_challan('$$ || :'w2' || $$', '{}', '[{"code":"X","name":"x","qty":1}]'::jsonb, null, null, null, null, null, false)$$,
  'V2 a challan line without a rate is refused');
select pg_temp.denied($$select generate_challan('$$ || :'w2' || $$', '{}', '[{"code":"X","name":"x","qty":"1e3","rate":5}]'::jsonb, null, null, null, null, null, false)$$,
  'V2 a challan line with a malformed quantity is refused');

\echo '=== 11. Attack round 2 regressions (0020)'
-- B1: logins are linked to firms only by sign-up / invite; never to a staff (admin) login
select pg_temp.as_su();
select id as w2_cu from customer_users where customer_id = :'w2' and role = 'owner' limit 1 \gset
select pg_temp.as_user('a0000000-0000-0000-0000-000000000002');
select pg_temp.denied($$insert into customer_users(customer_id, auth_user_id, name, role, is_active) values ('$$ || :'w2' || $$', 'a0000000-0000-0000-0000-000000000001', 'x', 'staff', true)$$,
  'B1 a manager cannot link a login to a firm directly');
select pg_temp.denied($$update customer_users set auth_user_id = 'a0000000-0000-0000-0000-000000000001' where id = '$$ || :'w2_cu' || $$'$$,
  'B1 a manager cannot point a firm login at the owner''s login');
select pg_temp.denied($$update customer_users set customer_id = '$$ || :'w1' || $$' where id = '$$ || :'w2_cu' || $$'$$,
  'B1 a manager cannot move a login to another firm');
select pg_temp.allowed($$update customer_users set is_active = true where id = '$$ || :'w2_cu' || $$'$$,
  'B1 a manager can still switch a login on/off');
select pg_temp.not_allowed($$select * from deletion_logins('00000000-0000-0000-0000-000000000000')$$, 'B1 only the server lists the logins a deletion removes');
select pg_temp.as_su();
select pg_temp.denied($$insert into customer_users(customer_id, auth_user_id, name, role, is_active) values ('$$ || :'w2' || $$', 'a0000000-0000-0000-0000-000000000001', 'x', 'staff', true)$$,
  'B1 not even the server can attach a staff (admin) login to a firm');
select pg_temp.denied($$insert into admins(auth_user_id, name, email, role, is_active) values ('b0000000-0000-0000-0000-000000000003', 'x', 'w2@ameen.test', 'dispatch', true)$$,
  'B1 a customer login cannot be made a staff login');
select pg_temp.ok(not exists(select 1 from customer_users cu join admins a on a.auth_user_id = cu.auth_user_id),
  'B1 no staff login is linked to a firm');

-- B3 + B7: challans only for open bookings and only for what is still left; booking discounts carry over
select pg_temp.as_user('b0000000-0000-0000-0000-000000000003');
select cart_set(:'t13', 4, null) \gset
select (place_booking('b3 open', null))->>'id' as b3_open \gset
select cart_set(:'t13', 1, null) \gset
select (place_booking('b3 cancel', null))->>'id' as b3_cancel \gset
select cancel_my_booking(:'b3_cancel', 'changed mind');
select pg_temp.as_user('a0000000-0000-0000-0000-000000000001');
select admin_set_booking_status(:'b3_open', 'confirmed');
select admin_booking_discount(:'b3_open', 100, null, 'round 2 test');
select pg_temp.as_su();
select unit_price as b3_rate, (select subtotal from bookings where id = :'b3_open') as b3_sub from booking_items where booking_id = :'b3_open' and code = 'T0013' \gset
select pg_temp.as_user('a0000000-0000-0000-0000-000000000002');
select pg_temp.denied($$select generate_challan('$$ || :'w2' || $$', array['$$ || :'b3_cancel' || $$']::uuid[], null, current_date, null, null, null, null, false)$$,
  'B3 no challan for a cancelled booking');
select pg_temp.allowed($$select generate_challan('$$ || :'w2' || $$', array['$$ || :'b3_open' || $$']::uuid[], '[{"code":"T0013","name":"x","qty":2,"rate":$$ || :'b3_rate' || $$}]', current_date, null, null, null, null, false)$$,
  'B3 a part challan is fine');
select pg_temp.denied($$select generate_challan('$$ || :'w2' || $$', array['$$ || :'b3_open' || $$']::uuid[], '[{"code":"T0013","name":"x","qty":3,"rate":$$ || :'b3_rate' || $$}]', current_date, null, null, null, null, false)$$,
  'B3 a second challan cannot go over what is still left');
select pg_temp.as_su();
select pg_temp.ok((select discount_amt = round(100 * total_amount / :'b3_sub'::numeric, 2) and discount_amt > 0
                   from challans where :'b3_open'::uuid = any(booking_ids) and not is_cancelled),
  'B7 an item-line challan carries its share of the booking discount');
select pg_temp.as_user('a0000000-0000-0000-0000-000000000002');
select (generate_challan(:'w2', array[:'b3_open']::uuid[], null, current_date, null, null, null, null, false))->>'id' as b3_ch2 \gset
select pg_temp.as_su();
select pg_temp.ok((select sum(total_qty) from challans where :'b3_open'::uuid = any(booking_ids) and not is_cancelled) = 4,
  'B3 the booking challan picks up only the 2 still left');
select pg_temp.as_user('a0000000-0000-0000-0000-000000000002');
select pg_temp.denied($$select generate_challan('$$ || :'w2' || $$', array['$$ || :'b3_open' || $$']::uuid[], null, current_date, null, null, null, null, false)$$,
  'B3 a duplicate challan for the same booking is refused');
select pg_temp.as_user('a0000000-0000-0000-0000-000000000003');
select pg_temp.denied($$select generate_challan('$$ || :'w2' || $$', array['$$ || :'b3_open' || $$']::uuid[], '[{"code":"T0013","name":"x","qty":1,"rate":$$ || :'b3_rate' || $$}]', current_date, null, null, null, null, false)$$,
  'B3 dispatch cannot print the same goods twice either');

-- B4: the alert feed is written only by database functions; links stay inside the panel
select pg_temp.as_user('a0000000-0000-0000-0000-000000000003');
select pg_temp.denied($$insert into admin_alerts(kind, title, link) values ('new_booking', 'Pay here', '//evil.test/x')$$,
  'B4 dispatch cannot write an alert');
select pg_temp.no_rows($$delete from admin_alerts$$, 'B4 dispatch cannot delete alerts');
select pg_temp.no_rows($$update admin_alerts set title = 'changed'$$, 'B4 dispatch cannot change an alert''s text');
select pg_temp.denied($$update admin_alerts set read_at = now() where read_at is null$$, 'C7 dispatch cannot mark alerts read for everyone');
select pg_temp.allowed($$select mark_alerts_read()$$, 'C7 staff mark alerts read for themselves');
select pg_temp.ok((select count(*) from admin_alert_reads) > 0, 'C7 dispatch sees its own read marks');
select pg_temp.as_user('a0000000-0000-0000-0000-000000000002');
select pg_temp.ok((select count(*) from admin_alert_reads) = 0, 'C7 a manager does not see (or get) dispatch''s read marks');
select pg_temp.as_user('a0000000-0000-0000-0000-000000000003');
select pg_temp.as_user('a0000000-0000-0000-0000-000000000001');
select pg_temp.denied($$insert into admin_alerts(kind, title, link) values ('new_booking', 'x', '/orders/1')$$, 'B4 not even the owner writes alerts directly');
select pg_temp.as_su();
select pg_temp.denied($$insert into admin_alerts(kind, title, link) values ('help_request', 'x', '//evil.test/x')$$, 'B4 an alert link to another site is refused');
select pg_temp.denied($$insert into admin_alerts(kind, title, link) values ('help_request', 'x', '/\evil.test')$$, 'B4 a backslash link is refused');
select pg_temp.denied($$insert into admin_alerts(kind, title, link) values ('help_request', 'x', 'javascript:alert(1)')$$, 'B4 a script link is refused');
select pg_temp.allowed($$insert into admin_alerts(kind, title, link) values ('help_request', 'x', '/orders/abc?tab=1')$$, 'B4 a panel path is fine');
delete from admin_alerts where title = 'x';

-- B2: owner emails at most one per kind every 10 minutes; customers cannot cancel without limit
select add_admin_alert('help_request', 'one', '/help');
select add_admin_alert('help_request', 'two', '/help');
select add_admin_alert('help_request', 'three', '/help');
select pg_temp.ok((select count(*) from admin_alerts where kind = 'help_request' and title in ('one','two','three')) = 3
                  and (select count(*) from admin_alerts where kind = 'help_request' and title in ('one','two','three') and emailed_at is not null) <= 1,
  'B2 three alerts of one kind in a row send at most one email (the bell shows all three)');
select pg_temp.as_user('b0000000-0000-0000-0000-000000000003');
select cart_set(:'t13', 1, null) \gset
select (place_booking('b2 cancel', null))->>'id' as b2_bk \gset
select pg_temp.as_su();
insert into booking_status_log(booking_id, status, remark) select :'b3_cancel', 'cancelled', 'by customer' from generate_series(1, 10);
select pg_temp.as_user('b0000000-0000-0000-0000-000000000003');
select pg_temp.denied($$select cancel_my_booking('$$ || :'b2_bk' || $$', 'again')$$, 'B2 the 11th cancellation in a day is refused');
select pg_temp.as_su();
delete from booking_status_log where booking_id = :'b3_cancel' and remark = 'by customer'
  and id not in (select id from booking_status_log where booking_id = :'b3_cancel' order by at limit 1);

-- B5: device tokens only through register_device (which caps them)
select pg_temp.as_user('b0000000-0000-0000-0000-000000000003');
select pg_temp.denied($$insert into device_tokens(auth_user_id, fcm_token, platform) values (auth.uid(), 'tok-direct', 'android')$$,
  'B5 a device token cannot be written directly');
select pg_temp.allowed($$select register_device('tok-b5', 'android', '1.0', null)$$, 'B5 register_device still works');

-- B8: a switched-off staff login can still ask to have its own login deleted
select pg_temp.as_su();
insert into staff_invites(token, customer_id, email, name, phone) values (repeat('c', 40), :'w1', 'helper2@ameen.test', 'Helper Two', '9123400013');
insert into auth.users(id, email, raw_user_meta_data, invited_at) values
 ('e0000000-0000-0000-0000-000000000008', 'helper2@ameen.test', jsonb_build_object('staff_invite', repeat('c', 40)), now());
select pg_temp.as_user('e0000000-0000-0000-0000-000000000008');
select accept_staff_invite();
select pg_temp.as_su();
update customer_users set is_active = false where auth_user_id = 'e0000000-0000-0000-0000-000000000008';
select pg_temp.as_user('e0000000-0000-0000-0000-000000000008');
select pg_temp.allowed($$select request_account_deletion()$$, 'B8 a switched-off staff login can ask for deletion');
select pg_temp.as_su();
select pg_temp.ok((select count(*) from deletion_requests d join customer_users cu on cu.id = d.customer_user_id
                   where cu.auth_user_id = 'e0000000-0000-0000-0000-000000000008' and d.processed_at is null) = 1,
  'B8 the request is for that staff login only');
select pg_temp.ok((select count(*) from deletion_logins((select d.id from deletion_requests d join customer_users cu on cu.id = d.customer_user_id
                   where cu.auth_user_id = 'e0000000-0000-0000-0000-000000000008' and d.processed_at is null))) = 0,
  'B8 an unprocessed request lists no logins to delete');

-- B11: guessing coupon codes is limited
select pg_temp.as_user('b0000000-0000-0000-0000-000000000003');
select count(cart_summary('NOPE' || g)) as tries from generate_series(1, 20) g \gset
select pg_temp.ok((cart_summary('NOPE21'))->>'coupon_error' = 'too_many_tries', 'B11 the 21st wrong coupon in an hour is refused');
select pg_temp.denied($$select place_booking(null, 'NOPE22')$$, 'B11 booking with a coupon is refused too after that');
select pg_temp.as_su();
delete from coupon_tries;

-- B6: on Supabase the customer photo bucket is private (photos through signed links)
select pg_temp.ok(not exists(select 1 from information_schema.schemata where schema_name = 'storage')
                  or exists(select 1 from storage.buckets where id = 'customer' and not public),
  'B6 the customer bucket is private');

\echo '=== 12. Attack round 3 regressions (0021)'
-- C1: stale unconfirmed sign-ups are removed; the person who enters the code gets the account they typed
select pg_temp.as_su();
insert into auth.users(id, email, raw_user_meta_data, email_confirmed_at, created_at) values
 ('e0000000-0000-0000-0000-000000000011', 'stale@victim.test', '{"kind":"retail","owner_name":"Squatter","phone":"7012300001"}', null, now() - interval '30 minutes'),
 ('e0000000-0000-0000-0000-000000000012', 'fresh@victim.test', '{"kind":"retail","owner_name":"Fresh","phone":"7012300002"}', null, now() - interval '5 minutes');
insert into auth.users(id, email, raw_user_meta_data, email_confirmed_at, created_at, invited_at) values
 ('e0000000-0000-0000-0000-000000000013', 'invited@victim.test', '{"is_admin":"true"}', null, now() - interval '2 days', now() - interval '2 days');
select pg_temp.as_anon();
select release_stale_signup('stale@victim.test');
select pg_temp.as_su();
select pg_temp.ok(not exists(select 1 from auth.users where email = 'stale@victim.test'), 'C1 a sign-up whose code expired long ago is removed, so the real person can sign up');
select pg_temp.ok(exists(select 1 from auth.users where email = 'fresh@victim.test'), 'C1 a sign-up still within its time is kept');
select pg_temp.ok(exists(select 1 from auth.users where email = 'invited@victim.test'), 'C1 an invited login is never removed by the clean-up');
select pg_temp.as_user('b0000000-0000-0000-0000-000000000003');
select pg_temp.not_allowed($$select _purge_stale_signups(null, 10)$$, 'C1 customers cannot call the clean-up itself');
select pg_temp.as_su();
-- an attacker's data in a pre-registered sign-up is replaced by what the victim typed
insert into auth.users(id, email, raw_user_meta_data, email_confirmed_at) values
 ('e0000000-0000-0000-0000-000000000014', 'victimpre@victim.test', '{"kind":"wholesale","owner_name":"ATTACKER SET","firm_name":"EVIL","phone":"7012300003"}', null);
update auth.users set email_confirmed_at = now() where id = 'e0000000-0000-0000-0000-000000000014';
select pg_temp.as_user('e0000000-0000-0000-0000-000000000014');
select refresh_my_signup('{"kind":"retail","owner_name":"Real Victim","phone":"7012300004","city":"Hyderabad","is_admin":"true"}');
select pg_temp.as_su();
select pg_temp.ok((select c.type = 'retail' and c.status = 'active' and c.owner_name = 'Real Victim' and c.phone = '7012300004' and c.firm_name is null
                   from customers c join customer_users cu on cu.customer_id = c.id where cu.auth_user_id = 'e0000000-0000-0000-0000-000000000014'),
  'C1 refresh_my_signup rebuilds a fresh account from what the person typed');
select pg_temp.ok(not exists(select 1 from customers where phone = '7012300003'), 'C1 the number the attacker typed is free again');
-- is_admin in sign-up data leaves no customer row; the app's refresh creates the right one
insert into auth.users(id, email, raw_user_meta_data, email_confirmed_at) values
 ('e0000000-0000-0000-0000-000000000015', 'victimadm@victim.test', '{"is_admin":"true"}', null);
update auth.users set email_confirmed_at = now() where id = 'e0000000-0000-0000-0000-000000000015';
select pg_temp.as_user('e0000000-0000-0000-0000-000000000015');
select refresh_my_signup('{"kind":"retail","owner_name":"Second Victim","phone":"7012300005"}');
select pg_temp.as_su();
select pg_temp.ok((select status = 'active' and owner_name = 'Second Victim' from customers c join customer_users cu on cu.customer_id = c.id
                   where cu.auth_user_id = 'e0000000-0000-0000-0000-000000000015'), 'C1 an is_admin sign-up still gets its customer row from the typed data');
select pg_temp.ok(not exists(select 1 from admins where auth_user_id = 'e0000000-0000-0000-0000-000000000015'), 'C1 is_admin in sign-up data gives no panel access');
select pg_temp.as_user('b0000000-0000-0000-0000-000000000003');
select pg_temp.ok(not (refresh_my_signup('{"kind":"retail","owner_name":"Hijack","phone":"7012300006"}')->>'changed')::boolean, 'C1 an account in use cannot be rewritten');
select pg_temp.as_su();
select pg_temp.ok((select owner_name from customers where id = :'w2') <> 'Hijack', 'C1 (its name stays)');
select pg_temp.as_user('a0000000-0000-0000-0000-000000000002');
select pg_temp.ok(not (refresh_my_signup('{"kind":"retail","owner_name":"x","phone":"7012300007"}')->>'changed')::boolean
                  and not exists(select 1 from customer_users where auth_user_id = 'a0000000-0000-0000-0000-000000000002'),
  'C1 a panel login never gets a customer row');
select pg_temp.as_su();

-- C3: a challan cannot carry another booking's units, and discounts never exceed the booking's
select pg_temp.as_user('b0000000-0000-0000-0000-000000000003');
select cart_set(:'t13', 4, null) \gset
select (place_booking('c3 a', null))->>'id' as c3a \gset
select cart_set(:'t13', 4, null) \gset
select (place_booking('c3 b', null))->>'id' as c3b \gset
select pg_temp.as_user('a0000000-0000-0000-0000-000000000001');
select admin_set_booking_status(:'c3a', 'confirmed');
select admin_set_booking_status(:'c3b', 'confirmed');
select admin_booking_discount(:'c3a', 100, null, 'c3');
select pg_temp.as_su();
select unit_price as c3rate from booking_items where booking_id = :'c3a' limit 1 \gset
select pg_temp.as_user('a0000000-0000-0000-0000-000000000003');
select generate_challan(:'w2', array[:'c3a', :'c3b']::uuid[], ('[{"code":"T0013","name":"x","qty":1,"rate":' || :'c3rate' || '}]')::jsonb, current_date, null, null, null, null, false) \gset
select pg_temp.denied($$select generate_challan('$$ || :'w2' || $$', array['$$ || :'c3a' || $$']::uuid[], '[{"code":"T0013","name":"x","qty":7,"rate":$$ || :'c3rate' || $$}]', current_date, null, null, null, null, false)$$,
  'C3 a challan for one booking cannot carry another booking''s units');
select pg_temp.allowed($$select generate_challan('$$ || :'w2' || $$', array['$$ || :'c3a' || $$']::uuid[], '[{"code":"T0013","name":"x","qty":3,"rate":$$ || :'c3rate' || $$}]', current_date, null, null, null, null, false)$$,
  'C3 the rest of that booking can still be sent');
select pg_temp.as_su();
select pg_temp.ok((select sum(discount_amt) from challans where booking_ids && array[:'c3a']::uuid[] and not is_cancelled) <= 100,
  'C3 challans of a booking never give more discount than the booking has');

-- C4: coupon codes are not checked in read-only (GET) calls; wrong codes in place_booking count
select pg_temp.as_user('b0000000-0000-0000-0000-000000000003');
start transaction read only;
select pg_temp.ok((cart_summary('NOPE-GET'))->>'coupon_error' = 'use_post', 'C4 a read-only (GET) cart check does not test coupon codes');
select pg_temp.denied($$select place_booking(null, 'NOPE-GET')$$, 'C4 booking refuses a read-only (GET) call');
commit;
select pg_temp.as_su();
delete from coupon_tries;
select pg_temp.as_user('b0000000-0000-0000-0000-000000000003');
select cart_set(:'t13', 1, null) \gset
select pg_temp.ok((place_booking(null, 'NOPE-PB'))->>'error' = 'coupon_invalid', 'C4 booking with a wrong code returns coupon_invalid');
select pg_temp.as_su();
select pg_temp.ok((select count(*) from coupon_tries) = 1, 'C4 the wrong code in place_booking is counted');
delete from coupon_tries;
delete from cart_items where customer_user_id in (select id from customer_users where customer_id = :'w2');

-- C5: anonymous web-form alerts have their own email bucket
delete from admin_alerts where kind = 'deletion_request';
select pg_temp.as_anon();
select web_deletion_request('w2@ameen.test');
select pg_temp.as_user('b0000000-0000-0000-0000-000000000003');
select request_account_deletion();
select pg_temp.as_su();
select pg_temp.ok((select count(*) from admin_alerts where kind = 'deletion_request' and emailed_at is not null) = 2,
  'C5 an anonymous web request does not use up the owner''s email for a signed-in request');
delete from deletion_requests where customer_id = :'w2' and processed_at is null;

\echo '=== 13. Attack round 4 regressions (0022)'
select pg_temp.as_su();
-- D1: the password typed before the email code never works after it
insert into auth.users(id, email, raw_user_meta_data, email_confirmed_at, encrypted_password, confirmation_sent_at) values
 ('e0000000-0000-0000-0000-000000000021', 'd1@victim.test', '{"kind":"retail","owner_name":"First","phone":"7012300021"}', null, '$2a$10$attackerknownhashattackerknownhashattackerknownhash1', now());
update auth.users set email_confirmed_at = now() where id = 'e0000000-0000-0000-0000-000000000021';
select pg_temp.ok((select encrypted_password <> '$2a$10$attackerknownhashattackerknownhashattackerknownhash1' and encrypted_password like '$2a$10$%' and length(encrypted_password) = 60
                   from auth.users where id = 'e0000000-0000-0000-0000-000000000021'), 'D1 confirming an email replaces the earlier password with an unusable one');
update auth.users set encrypted_password = 'new-by-session', email_confirmed_at = now() where id = 'e0000000-0000-0000-0000-000000000021';
select pg_temp.ok((select encrypted_password = 'new-by-session' from auth.users where id = 'e0000000-0000-0000-0000-000000000021'),
  'D1 a confirmed login keeps the password it sets afterwards (password reset not affected)');
insert into auth.users(id, email, raw_user_meta_data, email_confirmed_at, encrypted_password, invited_at) values
 ('e0000000-0000-0000-0000-000000000022', 'd1inv@victim.test', '{"is_admin":"true"}', null, 'keep-invited', now());
update auth.users set email_confirmed_at = now() where id = 'e0000000-0000-0000-0000-000000000022';
select pg_temp.ok((select encrypted_password = 'keep-invited' from auth.users where id = 'e0000000-0000-0000-0000-000000000022'), 'D1 invited logins are not touched');
insert into auth.users(id, email, raw_user_meta_data, email_confirmed_at, encrypted_password) values
 ('e0000000-0000-0000-0000-000000000020', 'd1api@victim.test', '{"kind":"retail","owner_name":"Api Made","phone":"7012300020"}', null, 'server-made');
update auth.users set email_confirmed_at = now() where id = 'e0000000-0000-0000-0000-000000000020';
select pg_temp.ok((select encrypted_password = 'server-made' from auth.users where id = 'e0000000-0000-0000-0000-000000000020'),
  'D1 a login the server makes already confirmed (admin API, no email code sent) keeps its password');
-- 0023: is_admin in self-chosen sign-up metadata must not exempt a login from D1
insert into auth.users(id, email, raw_user_meta_data, email_confirmed_at, encrypted_password, confirmation_sent_at) values
 ('e0000000-0000-0000-0000-000000000027', 'd1adm@victim.test', '{"is_admin":"true","owner_name":"First","phone":"7012300028"}', null, '$2a$10$attackerknownhashattackerknownhashattackerknownhash2', now());
update auth.users set email_confirmed_at = now() where id = 'e0000000-0000-0000-0000-000000000027';
select pg_temp.ok((select encrypted_password <> '$2a$10$attackerknownhashattackerknownhashattackerknownhash2' from auth.users where id = 'e0000000-0000-0000-0000-000000000027'),
  'D1 an is_admin sign-up confirmed by email code also loses the earlier password (0023)');

-- D2: a normal sign-up on an invited (unaccepted) email gets its own account; the invite is dropped
insert into staff_invites(token, customer_id, email, name, phone) values (repeat('d', 40), :'w1', 'd2@victim.test', 'Squat Helper', null);
insert into auth.users(id, email, raw_user_meta_data, email_confirmed_at, invited_at) values
 ('e0000000-0000-0000-0000-000000000023', 'd2@victim.test', jsonb_build_object('staff_invite', repeat('d', 40)), null, now());
update auth.users set email_confirmed_at = now() where id = 'e0000000-0000-0000-0000-000000000023';   -- the sign-up code
select pg_temp.as_user('e0000000-0000-0000-0000-000000000023');
select refresh_my_signup('{"kind":"retail","owner_name":"Own Person","phone":"7012300023"}');
select pg_temp.as_su();
select pg_temp.ok((select cu.role = 'owner' and cu.customer_id <> :'w1' from customer_users cu where cu.auth_user_id = 'e0000000-0000-0000-0000-000000000023'),
  'D2 someone who signs up on an invited email gets their own account, not the dealer''s');
select pg_temp.ok(not exists(select 1 from staff_invites where email = 'd2@victim.test'), 'D2 the pending invite is dropped');
select pg_temp.as_user('e0000000-0000-0000-0000-000000000023');
select pg_temp.denied($$select accept_staff_invite()$$, 'D2 and it can no longer be accepted');
select pg_temp.as_su();
insert into auth.users(id, email, raw_user_meta_data, email_confirmed_at, invited_at) values
 ('e0000000-0000-0000-0000-000000000024', 'd2old@victim.test', '{"is_admin":"true"}', null, now() - interval '8 days');
select _purge_stale_signups('d2old@victim.test', 5);
select pg_temp.ok(not exists(select 1 from auth.users where email = 'd2old@victim.test'), 'D2 an invite nobody accepted for 7 days expires');

-- D5: the 20 minutes count from the last code sent
insert into auth.users(id, email, raw_user_meta_data, email_confirmed_at, created_at, confirmation_sent_at) values
 ('e0000000-0000-0000-0000-000000000025', 'd5@victim.test', '{"kind":"retail","owner_name":"D5","phone":"7012300025"}', null, now() - interval '30 minutes', now() - interval '5 minutes');
select _purge_stale_signups('d5@victim.test', 5);
select pg_temp.ok(exists(select 1 from auth.users where email = 'd5@victim.test'), 'D5 a sign-up whose code was just resent is kept');

-- D4: refresh_my_signup is no fast number oracle
select phone as w2phone from customers where id = :'w2' \gset
select pg_temp.as_user('e0000000-0000-0000-0000-000000000021');
select pg_temp.ok((refresh_my_signup(jsonb_build_object('kind','retail','owner_name','x','phone', :'w2phone')))->>'error' = 'mobile_in_use',
  'D4 a taken number is answered, not raised (so every call counts)');
select count(refresh_my_signup('{"kind":"retail","owner_name":"x","phone":"7012300026"}')) as n from generate_series(1, 9) \gset
select pg_temp.denied($$select refresh_my_signup('{"kind":"retail","owner_name":"x","phone":"7012300027"}')$$, 'D4 the 11th call in an hour is refused');
select pg_temp.as_su();

-- D3: units challaned at another rate still count as sent
select pg_temp.as_user('b0000000-0000-0000-0000-000000000003');
select cart_set(:'t13', 5, null) \gset
select (place_booking('d3', null))->>'id' as d3 \gset
select pg_temp.as_user('a0000000-0000-0000-0000-000000000001');
select admin_set_booking_status(:'d3', 'confirmed');
select pg_temp.as_su();
select unit_price as d3rate from booking_items where booking_id = :'d3' limit 1 \gset
select pg_temp.as_user('a0000000-0000-0000-0000-000000000002');
select generate_challan(:'w2', array[:'d3']::uuid[], ('[{"code":"T0013","name":"x","qty":5,"rate":' || (:'d3rate'::numeric - 1) || '}]')::jsonb, current_date, null, null, null, null, false) \gset
select pg_temp.denied($$select generate_challan('$$ || :'w2' || $$', array['$$ || :'d3' || $$']::uuid[], null, current_date, null, null, null, null, false)$$,
  'D3 after a re-rated challan the booking has nothing left');
select pg_temp.as_user('a0000000-0000-0000-0000-000000000003');
select pg_temp.denied($$select generate_challan('$$ || :'w2' || $$', array['$$ || :'d3' || $$']::uuid[], '[{"code":"T0013","name":"x","qty":1,"rate":$$ || :'d3rate' || $$}]', current_date, null, null, null, null, false)$$,
  'D3 dispatch cannot send the re-rated units again');
select pg_temp.as_su();
select pg_temp.as_su();
\echo 'ALL SECURITY CHECKS PASSED'
