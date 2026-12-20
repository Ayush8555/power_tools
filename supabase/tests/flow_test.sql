-- End-to-end checks of business rules on plain Postgres (run after migrations + seed).
\set ON_ERROR_STOP 1
-- users: admin, retail, wholesale C1, wholesale C2, pending wholesale
insert into auth.users(id, email, raw_user_meta_data) values
 ('a0000000-0000-0000-0000-000000000001', 'owner@ameen.test', '{"is_admin": true}'),
 ('b0000000-0000-0000-0000-000000000001', 'retail@ameen.test', '{"kind":"retail","owner_name":"Rakesh Kumar","phone":"9849012345","city":"Hyderabad"}'),
 ('b0000000-0000-0000-0000-000000000002', 'w1@ameen.test', '{"kind":"wholesale","owner_name":"Faizan Ahmed","firm_name":"Madina Power Tools","phone":"9705123456","address":"Hafizpet","city":"Hyderabad"}'),
 ('b0000000-0000-0000-0000-000000000003', 'w2@ameen.test', '{"kind":"wholesale","owner_name":"Suresh Reddy","firm_name":"Sri Sai Hardware","phone":"8341234567","address":"Kukatpally","city":"Hyderabad"}'),
 ('b0000000-0000-0000-0000-000000000004', 'pending@ameen.test', '{"kind":"wholesale","owner_name":"Imran Khan","firm_name":"Khan Traders","phone":"7013456789","address":"Charminar","city":"Hyderabad"}');
-- two test products of our own (the real catalogue from 0015 is left untouched):
-- T0001 retail 500, Category 1 400, 2 420, 3 450, stock 24; T0013 retail 1826, stock 40
insert into products(code, name_en, subcategory_id, kind, pcs_per_ctn, retail_price, min_wholesale_qty)
select v.code, v.name, (select id from subcategories where name_en = 'Drill Machines'), 'machine', 10, v.price, 1
from (values ('T0001', 'TEST DRILL MACHINE 13MM', 500), ('T0013', 'TEST ANGLE GRINDER 4"', 1826)) v(code, name, price);
update product_prices pp set price = case pc.sort when 1 then 400 when 2 then 420 else 450 end
from price_categories pc, products p where pp.price_category_id = pc.id and pp.product_id = p.id and p.code = 'T0001';
select count(_stock_move(id, case code when 'T0001' then 24 else 40 end, 'purchase', null, 'Opening stock', null, 'Opening stock')) from products where code in ('T0001','T0013') \gset
delete from admin_alerts;
insert into admins(auth_user_id, name, email, role) values ('a0000000-0000-0000-0000-000000000001', 'Madina Power Tools', 'owner@ameen.test', 'owner');

create or replace function pg_temp.as_user(u text) returns void language sql as $$
  select set_config('request.jwt.claim.sub', u, false), set_config('role', 'authenticated', false) $$;
create or replace function pg_temp.as_su() returns void language sql as $$ select set_config('role', 'postgres', false) $$;

\echo '--- retail is active at once; wholesale waits'
select email, type, status from customers order by customer_code;

\echo '--- admin approves w1 -> Category 1, w2 -> Category 2'
select pg_temp.as_user('a0000000-0000-0000-0000-000000000001');
select approve_customer((select id from customers where email='w1@ameen.test'), 'wholesale', (select id from price_categories where name='Category 1'));
select approve_customer((select id from customers where email='w2@ameen.test'), 'wholesale', (select id from price_categories where name='Category 2'));
select pg_temp.as_su();

\echo '--- same product, own price: retail 500, C1 400, C2 420; pending sees nothing'
select pg_temp.as_user('b0000000-0000-0000-0000-000000000001'); select 'retail' who, my_price from v_catalogue where code='T0001'; select pg_temp.as_su();
select pg_temp.as_user('b0000000-0000-0000-0000-000000000002'); select 'w1' who, my_price from v_catalogue where code='T0001'; select pg_temp.as_su();
select pg_temp.as_user('b0000000-0000-0000-0000-000000000003'); select 'w2' who, my_price from v_catalogue where code='T0001'; select pg_temp.as_su();
select pg_temp.as_user('b0000000-0000-0000-0000-000000000004'); select 'pending' who, count(*) from v_catalogue; select my_profile()->>'status'; select pg_temp.as_su();

\echo '--- customers cannot read price tables or their own price category'
select pg_temp.as_user('b0000000-0000-0000-0000-000000000002');
select 'products visible' t, count(*) from products union all select 'product_prices', count(*) from product_prices
union all select 'price_categories', count(*) from price_categories union all select 'customers', count(*) from customers
union all select 'bookings', count(*) from bookings;
select my_profile() ? 'price_category_id' as profile_leaks_pc;
select pg_temp.as_su();

\echo '--- search order: exact code -> starts -> contains -> name'
select pg_temp.as_user('b0000000-0000-0000-0000-000000000002');
select code, name_en from search_products('0001', 5, 0);
select code from search_products('grinder', 3, 0);
select count(*) as home_sections, jsonb_array_length(home_feed('hi')->'slides') slides, home_feed('hi')->'reminder'->>'title' reminder
from jsonb_array_elements(home_feed('en')->'sections');

\echo '--- 5% special discount for w1; cart & booking'
select pg_temp.as_su(); select pg_temp.as_user('a0000000-0000-0000-0000-000000000001');
select set_customer_discount((select id from customers where email='w1@ameen.test'), 5); select pg_temp.as_su();
select pg_temp.as_user('b0000000-0000-0000-0000-000000000002');
select my_price from v_catalogue where code='T0001';
select cart_set((select id from v_catalogue where code='T0001'), 10, 'urgent');
select cart_set((select id from v_catalogue where code='T0013'), 5);
select cart_summary();
select place_booking('deliver by Friday', null) as booking;
select booking_no, status, subtotal, special_discount_amt, total_amount, customer_line, item_count from v_my_bookings;
select count(*) cart_after from cart_items;
select pg_temp.as_su();

\echo '--- admin: confirm, one-time discount, partial dispatch, stock and pending'
select pg_temp.as_user('a0000000-0000-0000-0000-000000000001');
select admin_set_booking_status((select id from bookings limit 1), 'confirmed');
select admin_booking_discount((select id from bookings limit 1), 500, null, 'Loyal customer');
select admin_dispatch_booking((select id from bookings limit 1),
  jsonb_build_array(jsonb_build_object('id', (select bi.id from booking_items bi where code='T0001'), 'qty', 6)), 'VRL Logistics', 'TS09AB1234', 'LR778', 'Nikhil', 'handle with care');
select code, stock_qty from products where code in ('T0001','T0013');
select pending_qty from pending_items;
select admin_add_stock((select id from products where code='T0001'), 50);
select generate_challan((select customer_id from bookings limit 1), array[(select id from bookings limit 1)], null, current_date, 'VRL', 'TS09', 'LR778', null, true);
do $$ begin  -- a second challan for the same goods is refused (round-2 B3)
  perform generate_challan((select customer_id from bookings limit 1), array[(select id from bookings limit 1)], null, current_date, 'VRL', 'TS09', 'LR779', null, false);
  raise exception 'duplicate challan was accepted';
exception when others then
  if sqlerrm <> 'already_challaned' then raise; end if; raise notice 'second challan refused: %', sqlerrm;
end $$;
select key, value from jsonb_each((select admin_dashboard(now() - interval '1 day', now() + interval '1 day'))) where key in ('total_sale','orders','running_out_count','out_of_stock_count');
insert into price_categories(name, sort) values ('Category 4', 4);
select count(*) as cat4_prices from product_prices pp join price_categories pc on pc.id = pp.price_category_id where pc.name='Category 4';
select pg_temp.as_su();

\echo '--- customer notifications (in their language)'
select pg_temp.as_user('b0000000-0000-0000-0000-000000000002');
select title, body from jsonb_to_recordset(my_notifications('hi-Latn')) as x(title text, body text);
select my_unread_count();
select jsonb_array_length(booking_detail((select id from v_my_bookings limit 1))->'challans') challans_visible;
select pg_temp.as_su();
\echo '--- audit log rows'
select action, "table", count(*) from audit_log group by 1,2 order by 2,1;
\echo '--- direct stock edit is blocked'
\set ON_ERROR_STOP 0
update products set stock_qty = 1 where code = 'T0001';

\echo '--- sign-up needs a real Indian mobile, one account per number'
select v as input, indian_mobile(v) as accepted from (values ('+91 98490 12346'), ('09849012346'), ('9999999999'), ('9876543210'), ('5849012345'), ('98490123'), ('')) t(v);
do $$
declare bad text[] := array['', '9999999999', '1234567890', '9849012345' /* already used by retail@ameen.test */]; p text;
begin
  foreach p in array bad loop
    begin
      insert into auth.users(email, raw_user_meta_data) values ('x' || md5(p) || '@ameen.test', jsonb_build_object('kind','retail','owner_name','Bot','phone',p));
      raise exception 'accepted bad phone %', p;
    exception when check_violation or unique_violation then raise notice 'refused %', coalesce(nullif(p,''),'(empty)');
    end;
  end loop;
end $$;
