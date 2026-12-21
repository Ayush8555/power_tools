-- 0025 Fixes from the three-role real-user test (admin, retail, wholesaler)
--
-- 1. Sales figures count what was sent. A part-dispatched booking used to count its full total, so goods that went to
--    Pending Items were in Total Sale (and would count again when re-ordered). A booking's sale is now its total scaled
--    by dispatched value / ordered value: the full total once everything went, less when part of it is pending.
-- 2. "Back in stock" is sent once. Stock coming back from 0 already tells the customers with pending items; the
--    "Notify N customers" banner then told them again. Customers already told since their pending demand arose are skipped,
--    and admin_add_stock counts only customers still waiting to be told, so the banner doesn't appear for nothing.
-- 3. Challan register date range uses India dates (it took in the day before).
-- 4. The customer gets a message when their profile change is applied or rejected, and when staff change a quantity.
-- 5. Dashboard "New requests" counts pending profile changes too.

insert into public.message_templates(key, title_en, title_hi, title_te, title_hil, body_en, body_hi, body_te, body_hil) values
 ('push_profile_applied', 'Profile updated', 'प्रोफ़ाइल अपडेट हुई', 'ప్రొఫైల్ నవీకరించబడింది', 'Profile update ho gayi',
  'Your profile change request was approved and your details are updated.', 'आपका प्रोफ़ाइल बदलाव मंज़ूर हो गया है और जानकारी अपडेट हो गई है।',
  'మీ ప్రొఫైల్ మార్పు అభ్యర్థన ఆమోదించబడింది, మీ వివరాలు నవీకరించబడ్డాయి.', 'Aapki profile change request approve ho gayi aur details update ho gayi.'),
 ('push_profile_rejected', 'Profile change not approved', 'प्रोफ़ाइल बदलाव मंज़ूर नहीं हुआ', 'ప్రొఫైల్ మార్పు ఆమోదించబడలేదు', 'Profile change approve nahi hua',
  'Your profile change request was not approved. Please contact us for help.', 'आपका प्रोफ़ाइल बदलाव मंज़ूर नहीं हुआ। मदद के लिए हमसे संपर्क करें।',
  'మీ ప్రొఫైల్ మార్పు అభ్యర్థన ఆమోదించబడలేదు. సహాయం కోసం మమ్మల్ని సంప్రదించండి.', 'Aapki profile change request approve nahi hui. Madad ke liye humse contact karein.'),
 ('push_booking_changed', 'Booking updated', 'बुकिंग में बदलाव', 'బుకింగ్ మార్చబడింది', 'Booking mein badlav',
  'Booking #{no}: quantity of #{code} changed from {old} to {new}. New total {total}.',
  'बुकिंग #{no}: #{code} की मात्रा {old} से {new} की गई। नया कुल {total}।',
  'బుకింగ్ #{no}: #{code} పరిమాణం {old} నుండి {new}కి మార్చబడింది. కొత్త మొత్తం {total}.',
  'Booking #{no}: #{code} ki quantity {old} se {new} ki gayi. Naya total {total}.')
on conflict (key) do nothing;

-- ---------------------------------------------------------------- 1. sale of a booking = what was dispatched
create or replace function public._booking_sale(p_id uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select case when coalesce(sum(bi.line_total), 0) = 0 then 0
              else round(b.total_amount * sum(round(bi.unit_price * bi.qty_dispatched, 2)) / sum(bi.line_total), 2) end
  from public.bookings b join public.booking_items bi on bi.booking_id = b.id
  where b.id = p_id group by b.total_amount
$$;
revoke execute on function public._booking_sale(uuid) from public, anon, authenticated;


-- ---------------------------------------------------------------- 2. back in stock: once per arrival
-- Customers with pending demand for the product who have not been told it is available since that demand arose
-- (or last changed). Told once, they are not told again on every later stock arrival.
create or replace function public._pending_untold(p_product uuid) returns setof uuid
language sql stable security definer set search_path = public as $$
  select distinct pi.customer_id from public.pending_items pi
  where pi.product_id = p_product and pi.pending_qty > 0
    and not exists (select 1 from public.notifications n
                    where n.customer_id = pi.customer_id and n.type = 'stock' and n.link_value = p_product::text
                      and n.created_at >= greatest(pi.created_at, pi.updated_at))
$$;
revoke execute on function public._pending_untold(uuid) from public, anon, authenticated;

create or replace function public.admin_add_stock(p_product uuid, p_qty int, p_reason text default 'purchase',
  p_supplier text default null, p_bill text default null, p_note text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare after_qty int; demand int; waiting int;
begin
  -- dispatch staff may add stock; only managers may remove or correct it
  if p_qty < 0 or p_reason in ('damage','correction') then perform public.assert_admin('manager'); else perform public.assert_admin(); end if;
  if p_qty = 0 then raise exception 'qty_required'; end if;
  if p_reason not in ('purchase','return','damage','correction') then raise exception 'bad_reason'; end if;
  after_qty := public._stock_move(p_product, p_qty, p_reason, null, p_supplier, p_bill, p_note);
  select coalesce(sum(pending_qty), 0) into demand from public.pending_items where product_id = p_product and pending_qty > 0;
  -- only customers not told yet (stock back from 0 already told them all)
  select count(*) into waiting from public._pending_untold(p_product);
  if p_qty < 0 then waiting := 0; end if;
  return jsonb_build_object('stock_qty', after_qty, 'pending_demand', demand, 'waiting_customers', waiting);
end $$;

create or replace function public.notify_pending_back(p_product uuid) returns int
language plpgsql security definer set search_path = public as $$
declare r uuid; n int := 0; pname text;
begin
  perform public.assert_admin();
  select name_en into pname from public.products where id = p_product;
  for r in select * from public._pending_untold(p_product) loop
    perform public.notify_customer(r, 'push_back_in_stock', jsonb_build_object('product', pname), 'stock', 'product', p_product::text);
    n := n + 1;
  end loop;
  return n;
end $$;

-- ---------------------------------------------------------------- 4. messages for profile changes and quantity edits
create or replace function public.process_profile_change(p_req uuid, p_apply boolean) returns void
language plpgsql security definer set search_path = public as $$
declare aid uuid := public.assert_admin('manager'); r public.profile_change_requests; ch jsonb;
begin
  select * into r from public.profile_change_requests where id = p_req and status = 'pending' for update;
  if not found then raise exception 'not_found'; end if;
  ch := r.changes;
  if p_apply then
    update public.customers set
      firm_name = coalesce(ch->>'firm_name', firm_name), owner_name = coalesce(ch->>'owner_name', owner_name),
      phone = coalesce(ch->>'phone', phone), alt_phone = coalesce(ch->>'alt_phone', alt_phone),
      gstin = coalesce(upper(ch->>'gstin'), gstin), address = coalesce(ch->>'address', address),
      city = coalesce(ch->>'city', city), state = coalesce(ch->>'state', state), pincode = coalesce(ch->>'pincode', pincode)
    where id = r.customer_id;
  end if;
  update public.profile_change_requests set status = case when p_apply then 'applied' else 'rejected' end,
    processed_by = aid, processed_at = now() where id = p_req;
  perform public.notify_customer(r.customer_id, case when p_apply then 'push_profile_applied' else 'push_profile_rejected' end,
    '{}'::jsonb, 'account', 'none', null);
end $$;

create or replace function public.admin_update_booking_item(p_item uuid, p_qty int) returns void
language plpgsql security definer set search_path = public as $$
declare b public.bookings; bi public.booking_items; new_total numeric;
begin
  perform public.assert_admin('manager');
  select * into bi from public.booking_items where id = p_item;
  if not found then raise exception 'not_found'; end if;
  select * into b from public.bookings where id = bi.booking_id for update;
  if b.status not in ('pending','confirmed') then raise exception 'too_late'; end if;
  if p_qty <= 0 then raise exception 'bad_qty'; end if;
  if p_qty = bi.qty_ordered then return; end if;
  update public.booking_items set qty_ordered = p_qty, line_total = round(unit_price * p_qty, 2) where id = p_item;
  update public.bookings set subtotal = s.sub, special_discount_amt = s.saved,
    total_amount = greatest(s.sub - coupon_discount_amt - extra_discount_amt, 0)
  from (select sum(line_total) sub, sum(round((base_price - unit_price) * qty_ordered, 2)) saved
        from public.booking_items where booking_id = b.id) s
  where id = b.id
  returning total_amount into new_total;
  perform public.notify_customer(b.customer_id, 'push_booking_changed',
    jsonb_build_object('no', b.booking_no, 'code', bi.code, 'old', bi.qty_ordered, 'new', p_qty, 'total', public.inr(new_total)),
    'order', 'booking', b.id::text);
end $$;

-- ---------------------------------------------------------------- 1, 3, 5. dashboard, customer summary, reports
create or replace function public._admin_dashboard_all(p_from timestamptz, p_to timestamptz) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare res jsonb; by_month boolean := (p_to - p_from) > interval '62 days';
begin
  perform public.assert_admin();
  with sold as (
    select b.*, c.type ctype, public._booking_sale(b.id) sale from public.bookings b join public.customers c on c.id = b.customer_id
    where b.status in ('dispatched','completed') and b.placed_at >= p_from and b.placed_at < p_to),
  qty as (
    select bi.product_id, sum(bi.qty_dispatched) q, sum(round(bi.unit_price * bi.qty_dispatched, 2)) v
    from public.booking_items bi join sold on sold.id = bi.booking_id group by bi.product_id)
  select jsonb_build_object(
    'total_sale', (select coalesce(sum(sale), 0) from sold),
    'orders', (select count(*) from public.bookings where placed_at >= p_from and placed_at < p_to and status <> 'cancelled'),
    'pending_orders', (select count(*) from public.bookings where status = 'pending'),
    'new_requests', (select count(*) from public.customers where status = 'pending_approval'
                       or (status = 'active' and requested_type = 'wholesale' and type = 'retail'))
                   + (select count(*) from public.profile_change_requests where status = 'pending'),
    'running_out_count', (select count(*) from public.products where is_active and stock_qty > 0 and stock_qty <= low_stock_at),
    'out_of_stock_count', (select count(*) from public.products where is_active and stock_qty = 0),
    'trend', (select coalesce(jsonb_agg(jsonb_build_object('d', d, 'v', v) order by d), '[]'::jsonb) from (
               select to_char(date_trunc(case when by_month then 'month' else 'day' end, placed_at at time zone 'Asia/Kolkata'),
                              case when by_month then 'YYYY-MM' else 'YYYY-MM-DD' end) d, sum(sale) v
               from sold group by 1) t),
    'by_category', (select coalesce(jsonb_agg(jsonb_build_object('name', c.name_en, 'v', x.v) order by x.v desc), '[]'::jsonb) from (
               select bi.category_id, sum(round(bi.unit_price * bi.qty_dispatched, 2)) v
               from public.booking_items bi join sold on sold.id = bi.booking_id group by 1) x
               join public.categories c on c.id = x.category_id),
    'share', jsonb_build_object('retail', (select coalesce(sum(sale), 0) from sold where ctype = 'retail'),
                                'wholesale', (select coalesce(sum(sale), 0) from sold where ctype = 'wholesale')),
    'most_sold', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'code', p.code, 'name', p.name_en, 'qty', qty.q, 'value', qty.v)
                   order by qty.q desc), '[]'::jsonb)
                  from (select * from qty order by q desc limit 10) qty join public.products p on p.id = qty.product_id),
    'least_sold', (select coalesce(jsonb_agg(x order by x.qty, x.code), '[]'::jsonb) from (
                   select p.id, p.code, p.name_en as name, coalesce(qty.q, 0) qty from public.products p
                   left join qty on qty.product_id = p.id where p.is_active order by coalesce(qty.q, 0), p.code limit 10) x),
    'running_out', (select coalesce(jsonb_agg(x order by x.stock_qty, x.code), '[]'::jsonb) from (
                   select p.id, p.code, p.name_en as name, p.stock_qty, p.low_stock_at from public.products p
                   where p.is_active and p.stock_qty > 0 and p.stock_qty <= p.low_stock_at order by p.stock_qty, p.code limit 10) x),
    'out_of_stock', (select coalesce(jsonb_agg(x order by x.demand desc, x.code), '[]'::jsonb) from (
                   select p.id, p.code, p.name_en as name,
                          coalesce((select sum(pending_qty) from public.pending_items pi where pi.product_id = p.id), 0) demand
                   from public.products p where p.is_active and p.stock_qty = 0 order by 4 desc, p.code limit 10) x),
    'top_customers', (select coalesce(jsonb_agg(x order by x.value desc), '[]'::jsonb) from (
                   select c.id, coalesce(c.firm_name, c.owner_name) as name, c.customer_code, sum(sold.sale) value
                   from sold join public.customers c on c.id = sold.customer_id group by c.id order by 4 desc limit 10) x),
    'latest_orders', (select coalesce(jsonb_agg(x order by x.placed_at desc), '[]'::jsonb) from (
                   select b.id, b.booking_no, b.status, b.total_amount, b.placed_at, coalesce(c.firm_name, c.owner_name) as customer
                   from public.bookings b join public.customers c on c.id = b.customer_id order by b.placed_at desc limit 10) x),
    'missing_price', (select coalesce(jsonb_agg(x), '[]'::jsonb) from (
                   select p.id, p.code, p.name_en as name, pc.name as price_category from public.products p
                   cross join public.price_categories pc
                   where p.is_active and pc.is_active
                     and not exists(select 1 from public.product_prices pp where pp.product_id = p.id and pp.price_category_id = pc.id)
                   limit 20) x)
  ) into res;
  return res;
end $$;

create or replace function public._admin_customer_summary_all(p_id uuid, p_from timestamptz default null, p_to timestamptz default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare res jsonb; f timestamptz := coalesce(p_from, '2000-01-01'); t timestamptz := coalesce(p_to, now() + interval '1 day');
begin
  perform public.assert_admin();
  with b as (select * from public.bookings where customer_id = p_id and status <> 'cancelled'),
       sold as (select bi.*, bb.placed_at from public.booking_items bi join b bb on bb.id = bi.booking_id
                where bb.placed_at >= f and bb.placed_at < t)
  select jsonb_build_object(
    'total_purchase', (select coalesce(sum(public._booking_sale(id)), 0) from b where status in ('dispatched','completed')),
    'this_month', (select coalesce(sum(public._booking_sale(id)), 0) from b where status in ('dispatched','completed')
                     and placed_at >= date_trunc('month', now())),
    'total_orders', (select count(*) from b),
    'last_order_at', (select max(placed_at) from b),
    'pending_qty', (select coalesce(sum(pending_qty), 0) from public.pending_items where customer_id = p_id),
    'by_category', (select coalesce(jsonb_agg(x order by x.value desc), '[]'::jsonb) from (
        select c.id, c.name_en as category, s.name_en as subcategory, p.code, p.name_en as product,
               sum(sold.qty_ordered) qty, sum(sold.line_total) value
        from sold join public.products p on p.id = sold.product_id join public.subcategories s on s.id = p.subcategory_id
        join public.categories c on c.id = s.category_id group by c.id, c.name_en, s.name_en, p.code, p.name_en) x),
    'products_bought', (select coalesce(jsonb_agg(x order by x.last_date desc), '[]'::jsonb) from (
        select bi.product_id, bi.code, bi.name, sum(bi.qty_ordered) qty,
               (array_agg(bi.unit_price order by bb.placed_at desc))[1] last_price, max(bb.placed_at) last_date
        from public.booking_items bi join b bb on bb.id = bi.booking_id group by bi.product_id, bi.code, bi.name) x)
  ) into res;
  return res;
end $$;

create or replace function public.admin_report(p_kind text, p_from timestamptz, p_to timestamptz) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare res jsonb;
begin
  perform public.assert_admin('manager');
  if p_kind = 'sales_by_day' then
    select jsonb_agg(x order by x.day) into res from (
      select (placed_at at time zone 'Asia/Kolkata')::date as day, count(*) as orders, sum(public._booking_sale(id)) as sale
      from public.bookings where status in ('dispatched','completed') and placed_at >= p_from and placed_at < p_to group by 1) x;
  elsif p_kind = 'sales_by_month' then
    select jsonb_agg(x order by x.month) into res from (
      select to_char(placed_at at time zone 'Asia/Kolkata', 'YYYY-MM') as month, count(*) as orders, sum(public._booking_sale(id)) as sale
      from public.bookings where status in ('dispatched','completed') and placed_at >= p_from and placed_at < p_to group by 1) x;
  elsif p_kind = 'by_product' then
    select jsonb_agg(x order by x.sale desc) into res from (
      select bi.code, bi.name, sum(bi.qty_dispatched) as qty, sum(round(bi.unit_price * bi.qty_dispatched, 2)) as sale
      from public.booking_items bi join public.bookings b on b.id = bi.booking_id
      where b.status in ('dispatched','completed') and b.placed_at >= p_from and b.placed_at < p_to group by 1, 2) x;
  elsif p_kind = 'by_category' then
    select jsonb_agg(x order by x.sale desc) into res from (
      select c.name_en as category, sum(bi.qty_dispatched) as qty, sum(round(bi.unit_price * bi.qty_dispatched, 2)) as sale
      from public.booking_items bi join public.bookings b on b.id = bi.booking_id join public.categories c on c.id = bi.category_id
      where b.status in ('dispatched','completed') and b.placed_at >= p_from and b.placed_at < p_to group by 1) x;
  elsif p_kind = 'by_customer' then
    select jsonb_agg(x order by x.sale desc) into res from (
      select c.customer_code as code, coalesce(c.firm_name, c.owner_name) as customer, c.city, count(*) as orders, sum(public._booking_sale(b.id)) as sale
      from public.bookings b join public.customers c on c.id = b.customer_id
      where b.status in ('dispatched','completed') and b.placed_at >= p_from and b.placed_at < p_to group by 1, 2, 3) x;
  elsif p_kind = 'by_price_category' then
    select jsonb_agg(x order by x.sale desc) into res from (
      select coalesce(pc.name, 'Retail') as price_category, count(*) as orders, sum(public._booking_sale(b.id)) as sale
      from public.bookings b left join public.price_categories pc on pc.id::text = b.price_basis
      where b.status in ('dispatched','completed') and b.placed_at >= p_from and b.placed_at < p_to group by 1) x;
  elsif p_kind = 'retail_vs_wholesale' then
    select jsonb_agg(x) into res from (
      select case when b.price_basis = 'retail' then 'Retail' else 'Wholesale' end as type, count(*) as orders, sum(public._booking_sale(b.id)) as sale
      from public.bookings b where b.status in ('dispatched','completed') and b.placed_at >= p_from and b.placed_at < p_to group by 1) x;
  elsif p_kind = 'discounts' then
    select jsonb_agg(x order by x.placed_at) into res from (
      select b.booking_no, coalesce(c.firm_name, c.owner_name) as customer, b.placed_at, b.special_discount_amt as special,
             b.extra_discount_amt as one_time, b.extra_discount_note as reason, b.coupon_code, b.coupon_discount_amt as coupon
      from public.bookings b join public.customers c on c.id = b.customer_id
      where (b.special_discount_amt + b.extra_discount_amt + b.coupon_discount_amt) > 0 and b.placed_at >= p_from and b.placed_at < p_to) x;
  elsif p_kind = 'stock_valuation' then
    select jsonb_agg(x order by x.value desc) into res from (
      select p.code, p.name_en as name, p.stock_qty as qty, p.retail_price as retail, p.stock_qty * p.retail_price as value
      from public.products p where p.is_active and p.stock_qty > 0) x;
  elsif p_kind = 'stock_movement' then
    select jsonb_agg(x order by x.at desc) into res from (
      select m.created_at as at, p.code, p.name_en as name, m.qty, m.stock_before, m.stock_after, m.reason, m.supplier, m.bill_no,
             a.name as admin
      from public.stock_movements m join public.products p on p.id = m.product_id left join public.admins a on a.id = m.by_admin_id
      where m.created_at >= p_from and m.created_at < p_to) x;
  elsif p_kind = 'challan_register' then
    select jsonb_agg(x order by x.challan_no) into res from (
      select ch.challan_no, ch.date, coalesce(c.firm_name, c.owner_name) as customer, ch.total_qty, ch.net_amount,
             case when ch.is_cancelled then 'Cancelled' else 'OK' end as state
      from public.challans ch join public.customers c on c.id = ch.customer_id
      where ch.date >= (p_from at time zone 'Asia/Kolkata')::date and ch.date < (p_to at time zone 'Asia/Kolkata')::date) x;
  elsif p_kind = 'low_stock' then
    select jsonb_agg(x order by x.stock, x.code) into res from (
      select p.code, p.name_en as name, p.stock_qty as stock, p.low_stock_at as alert_level,
             coalesce((select sum(pending_qty) from public.pending_items pi where pi.product_id = p.id), 0) as pending_demand
      from public.products p where p.is_active and p.stock_qty <= p.low_stock_at) x;
  else
    raise exception 'unknown_report';
  end if;
  return coalesce(res, '[]'::jsonb);
end $$;

create or replace function public.admin_daily_summary() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'yesterday_sale', (select coalesce(sum(public._booking_sale(id)), 0) from public.bookings where status in ('dispatched','completed')
                         and (placed_at at time zone 'Asia/Kolkata')::date = (now() at time zone 'Asia/Kolkata')::date - 1),
    'yesterday_orders', (select count(*) from public.bookings where status <> 'cancelled'
                         and (placed_at at time zone 'Asia/Kolkata')::date = (now() at time zone 'Asia/Kolkata')::date - 1),
    'running_out', (select coalesce(jsonb_agg(jsonb_build_object('code', code, 'name', name_en, 'stock', stock_qty) order by stock_qty), '[]'::jsonb)
                    from public.products where is_active and stock_qty <= low_stock_at))
$$;

do $$ declare f text; begin
  foreach f in array array['admin_add_stock(uuid,int,text,text,text,text)', 'notify_pending_back(uuid)',
    'process_profile_change(uuid,boolean)', 'admin_update_booking_item(uuid,int)', 'admin_report(text,timestamptz,timestamptz)'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
revoke execute on function public._admin_dashboard_all(timestamptz, timestamptz) from public, anon, authenticated;
revoke execute on function public._admin_customer_summary_all(uuid, timestamptz, timestamptz) from public, anon, authenticated;
revoke execute on function public.admin_daily_summary() from public, anon, authenticated;

-- ---------------------------------------------------------------- 6. "Notify me" state on product lists
-- Lists (home, category, search) don't carry alert_set; the app reads the signed-in customer's open alerts once.
create or replace function public.my_stock_alerts() returns setof uuid
language sql stable security definer set search_path = public as $$
  select a.product_id from public.stock_alerts a where a.customer_id = public.current_customer_id() and a.notified_at is null
$$;
revoke execute on function public.my_stock_alerts() from public, anon;
grant execute on function public.my_stock_alerts() to authenticated;
