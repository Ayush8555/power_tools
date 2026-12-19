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
select pg_temp.allowed($$select admin_dashboard(now() - interval '7 days', now())$$, 'dispatch opens the dashboard');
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

select pg_temp.as_su();
\echo 'ALL SECURITY CHECKS PASSED'
