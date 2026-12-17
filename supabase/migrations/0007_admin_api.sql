-- 0007 Admin RPCs. Every one checks the admin role first; changes are written to the audit log.

-- ---------------------------------------------------------------- approvals
create or replace function public.approve_customer(p_id uuid, p_type text, p_price_category uuid,
  p_discount numeric default 0, p_credit_limit numeric default 0, p_note text default null) returns void
language plpgsql security definer set search_path = public as $$
declare aid uuid := public.assert_admin('manager'); c public.customers;
begin
  select * into c from public.customers where id = p_id for update;
  if not found then raise exception 'not_found'; end if;
  if p_type not in ('retail','wholesale') then raise exception 'bad_type'; end if;
  if p_type = 'wholesale' and p_price_category is null then raise exception 'price_category_required'; end if;
  update public.customers set type = p_type, requested_type = p_type,
    price_category_id = case when p_type = 'wholesale' then p_price_category end,
    special_discount_pct = coalesce(p_discount, 0), credit_limit = coalesce(p_credit_limit, 0),
    status = 'active', reject_reason = null, approved_by = aid, approved_at = now()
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
    update public.customers set status = 'rejected', reject_reason = trim(p_reason) where id = p_id;
  else
    -- an active retail customer who applied as wholesaler stays retail
    update public.customers set requested_type = type, reject_reason = trim(p_reason) where id = p_id;
  end if;
  perform public.log_action('reject', 'customers', p_id, jsonb_build_object('reason', p_reason));
  perform public.notify_customer(p_id, 'push_account_rejected', jsonb_build_object('reason', trim(p_reason)), 'account', 'waiting', null);
end $$;

-- Change type / price category. Effective on the customer's next screen load (cart re-priced: prices are live).
create or replace function public.set_customer_pricing(p_id uuid, p_type text, p_price_category uuid) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.assert_admin('manager');
  if p_type = 'wholesale' and p_price_category is null then raise exception 'price_category_required'; end if;
  update public.customers set type = p_type, requested_type = p_type,
    price_category_id = case when p_type = 'wholesale' then p_price_category end
  where id = p_id;
end $$;

create or replace function public.set_customer_discount(p_id uuid, p_pct numeric) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.assert_admin('manager');
  if p_pct < 0 or p_pct > 50 then raise exception 'discount_0_to_50'; end if;
  update public.customers set special_discount_pct = p_pct where id = p_id;
end $$;

create or replace function public.set_customer_status(p_id uuid, p_status text) returns void
language plpgsql security definer set search_path = public as $$
begin
  perform public.assert_admin('manager');
  if p_status not in ('active','blocked') then raise exception 'bad_status'; end if;
  update public.customers set status = p_status where id = p_id and status in ('active','blocked');
  if p_status = 'blocked' then
    delete from public.device_tokens where auth_user_id in (select auth_user_id from public.customer_users where customer_id = p_id);
  end if;
end $$;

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
end $$;

-- ---------------------------------------------------------------- stock
-- The only way stock_qty changes. Writes a movement row, raises admin alerts, sends back-in-stock pushes.
create or replace function public._stock_move(p_product uuid, p_qty int, p_reason text, p_booking uuid default null,
  p_supplier text default null, p_bill text default null, p_note text default null) returns int
language plpgsql security definer set search_path = public as $$
declare p public.products; after_qty int; r record;
begin
  select * into p from public.products where id = p_product for update;
  if not found then raise exception 'not_found'; end if;
  after_qty := p.stock_qty + p_qty;
  if after_qty < 0 then raise exception 'stock_below_zero:%', p.code; end if;
  perform set_config('ameen.stock_write', 'on', true);
  update public.products set stock_qty = after_qty where id = p_product;
  perform set_config('ameen.stock_write', 'off', true);
  insert into public.stock_movements(product_id, qty, stock_before, stock_after, reason, bill_no, supplier, note, booking_id, by_admin_id)
  values (p_product, p_qty, p.stock_qty, after_qty, p_reason, p_bill, p_supplier, p_note, p_booking, public.current_admin_id());

  if after_qty = 0 and p.stock_qty > 0 then
    perform public.add_admin_alert('out_of_stock', format('Out of stock: %s %s', p.code, p.name_en), '/stock?filter=out');
  elsif after_qty <= p.low_stock_at and p.stock_qty > p.low_stock_at then
    perform public.add_admin_alert('low_stock', format('Running out: %s %s (%s left)', p.code, p.name_en, after_qty), '/stock?filter=low');
  end if;

  -- Back from 0: tell customers with a stock alert or a pending item (once per customer).
  if p.stock_qty = 0 and after_qty > 0 then
    for r in
      select distinct customer_id from (
        select a.customer_id from public.stock_alerts a where a.product_id = p_product and a.notified_at is null
        union select pi.customer_id from public.pending_items pi where pi.product_id = p_product and pi.pending_qty > 0) x
    loop
      perform public.notify_customer(r.customer_id, 'push_back_in_stock', jsonb_build_object('product', p.name_en), 'stock', 'product', p_product::text);
    end loop;
    update public.stock_alerts set notified_at = now() where product_id = p_product and notified_at is null;
  end if;
  return after_qty;
end $$;
revoke execute on function public._stock_move(uuid, int, text, uuid, text, text, text) from public, anon, authenticated;

-- Add Stock (Enter) and the "…" menu: remove stock for damage / return / correction.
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
  select coalesce(sum(pending_qty), 0), count(distinct customer_id) into demand, waiting
  from public.pending_items where product_id = p_product and pending_qty > 0;
  return jsonb_build_object('stock_qty', after_qty, 'pending_demand', demand, 'waiting_customers', waiting);
end $$;

-- One click from the Pending Items banner: "Notify 4 customers that it is back".
create or replace function public.notify_pending_back(p_product uuid) returns int
language plpgsql security definer set search_path = public as $$
declare r record; n int := 0; pname text;
begin
  perform public.assert_admin();
  select name_en into pname from public.products where id = p_product;
  for r in select distinct customer_id from public.pending_items where product_id = p_product and pending_qty > 0 loop
    perform public.notify_customer(r.customer_id, 'push_back_in_stock', jsonb_build_object('product', pname), 'stock', 'product', p_product::text);
    n := n + 1;
  end loop;
  return n;
end $$;

-- Save one row of Stock & Prices: retail + every price category.
create or replace function public.admin_save_prices(p_product uuid, p_retail numeric, p_prices jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare k text; v text;
begin
  perform public.assert_admin('manager');
  if p_retail is not null then
    if p_retail <= 0 then raise exception 'price_must_be_above_0'; end if;
    update public.products set retail_price = p_retail where id = p_product;
  end if;
  for k, v in select key, value from jsonb_each_text(coalesce(p_prices, '{}'::jsonb)) loop
    if v::numeric <= 0 then raise exception 'price_must_be_above_0'; end if;
    insert into public.product_prices(product_id, price_category_id, price) values (p_product, k::uuid, v::numeric)
    on conflict (product_id, price_category_id) do update set price = excluded.price;
  end loop;
end $$;

-- Bulk: set a price category from retail with % off (e.g. Category 1 = retail − 20%), optional product category filter.
create or replace function public.admin_bulk_category_price(p_price_category uuid, p_pct_off numeric, p_category uuid default null) returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  perform public.assert_admin('manager');
  insert into public.product_prices(product_id, price_category_id, price)
  select p.id, p_price_category, greatest(round(p.retail_price * (1 - p_pct_off / 100), 2), 0.01)
  from public.products p join public.subcategories s on s.id = p.subcategory_id
  where p_category is null or s.category_id = p_category
  on conflict (product_id, price_category_id) do update set price = excluded.price;
  get diagnostics n = row_count;
  return n;
end $$;

-- Bulk: increase all prices (retail + every price category) in a product category by %.
create or replace function public.admin_bulk_increase(p_category uuid, p_pct numeric) returns int
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  perform public.assert_admin('manager');
  update public.products p set retail_price = round(p.retail_price * (1 + p_pct / 100), 2)
  from public.subcategories s where s.id = p.subcategory_id and (p_category is null or s.category_id = p_category);
  get diagnostics n = row_count;
  update public.product_prices pp set price = round(pp.price * (1 + p_pct / 100), 2)
  from public.products p join public.subcategories s on s.id = p.subcategory_id
  where pp.product_id = p.id and (p_category is null or s.category_id = p_category);
  return n;
end $$;

-- Excel upload: [{code, add_stock?, retail?, prices?: {<price category name>: price}}]. Returns applied count.
create or replace function public.admin_import_stock_prices(p_rows jsonb) returns jsonb
language plpgsql security definer set search_path = public as $$
declare r jsonb; pid uuid; n int := 0; missing text[] := '{}'; k text; v text; pc uuid;
begin
  perform public.assert_admin('manager');
  for r in select * from jsonb_array_elements(p_rows) loop
    select id into pid from public.products where lower(code) = lower(trim(r->>'code'));
    if pid is null then missing := missing || (r->>'code'); continue; end if;
    if coalesce((r->>'add_stock')::int, 0) <> 0 then
      perform public._stock_move(pid, (r->>'add_stock')::int, case when (r->>'add_stock')::int > 0 then 'purchase' else 'correction' end,
                                 null, null, null, 'Excel upload');
    end if;
    if (r->>'retail') is not null and (r->>'retail')::numeric > 0 then
      update public.products set retail_price = (r->>'retail')::numeric where id = pid;
    end if;
    for k, v in select key, value from jsonb_each_text(coalesce(r->'prices', '{}'::jsonb)) loop
      select id into pc from public.price_categories where lower(name) = lower(k);
      if pc is not null and v::numeric > 0 then
        insert into public.product_prices(product_id, price_category_id, price) values (pid, pc, v::numeric)
        on conflict (product_id, price_category_id) do update set price = excluded.price;
      end if;
    end loop;
    n := n + 1;
  end loop;
  return jsonb_build_object('applied', n, 'missing_codes', to_jsonb(missing));
end $$;

-- Delete a price category: only when empty, or move its customers first.
create or replace function public.admin_delete_price_category(p_id uuid, p_move_to uuid default null) returns void
language plpgsql security definer set search_path = public as $$
declare n int;
begin
  perform public.assert_admin('manager');
  select count(*) into n from public.customers where price_category_id = p_id and status <> 'deleted';
  if n > 0 and p_move_to is null then raise exception 'has_customers:%', n; end if;
  if n > 0 then update public.customers set price_category_id = p_move_to where price_category_id = p_id; end if;
  update public.price_categories set is_active = false where id = p_id;
end $$;

-- ---------------------------------------------------------------- order flow
create or replace function public.admin_set_booking_status(p_id uuid, p_status text, p_remark text default null) returns void
language plpgsql security definer set search_path = public as $$
declare aid uuid := public.assert_admin(); b public.bookings; ok boolean;
begin
  select * into b from public.bookings where id = p_id for update;
  if not found then raise exception 'not_found'; end if;
  ok := (b.status, p_status) in (('pending','confirmed'),('confirmed','packed'),('dispatched','completed'),
                                 ('pending','cancelled'),('confirmed','cancelled'),('packed','cancelled'));
  if not ok then raise exception 'bad_status_change:%->%', b.status, p_status; end if;
  if p_status = 'cancelled' and coalesce(trim(p_remark), '') = '' then raise exception 'reason_required'; end if;
  update public.bookings set status = p_status,
    cancel_reason = case when p_status = 'cancelled' then trim(p_remark) else cancel_reason end,
    cancelled_by = case when p_status = 'cancelled' then 'admin' else cancelled_by end
  where id = p_id;
  insert into public.booking_status_log(booking_id, status, by_admin_id, remark) values (p_id, p_status, aid, p_remark);
  perform public.notify_customer(b.customer_id, 'push_booking_' || p_status,
    jsonb_build_object('no', b.booking_no, 'reason', coalesce(p_remark, '')), 'order', 'booking', p_id::text);
end $$;

-- Dispatch: qty per item (default ordered, max stock). Stock goes down; the rest becomes pending items.
-- p_items: [{"id": booking_item_id, "qty": n}]
create or replace function public.admin_dispatch_booking(p_id uuid, p_items jsonb, p_transport text, p_vehicle text,
  p_lr text, p_sales_person text default null, p_remarks text default null, p_document_url text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare aid uuid := public.assert_admin(); b public.bookings; it record; q int; short int := 0; given jsonb;
begin
  select * into b from public.bookings where id = p_id for update;
  if not found then raise exception 'not_found'; end if;
  if b.status not in ('confirmed','packed') then raise exception 'confirm_first'; end if;
  for it in select * from public.booking_items where booking_id = p_id loop
    select x into given from jsonb_array_elements(coalesce(p_items, '[]'::jsonb)) x where x->>'id' = it.id::text;
    q := coalesce((given->>'qty')::int, it.qty_ordered);
    if q < 0 or q > it.qty_ordered then raise exception 'bad_qty:%', it.code; end if;
    if q > 0 then perform public._stock_move(it.product_id, -q, 'sale', p_id, null, null, 'Booking #' || b.booking_no); end if;
    update public.booking_items set qty_dispatched = q where id = it.id;
    if q < it.qty_ordered then
      insert into public.pending_items(customer_id, product_id, pending_qty, source_booking_id)
      values (b.customer_id, it.product_id, it.qty_ordered - q, p_id);
      short := short + 1;
    end if;
  end loop;
  insert into public.dispatch_details(booking_id, transport, vehicle_no, lr_no, sales_person, remarks, document_url)
  values (p_id, p_transport, p_vehicle, p_lr, p_sales_person, p_remarks, p_document_url)
  on conflict (booking_id) do update set transport = excluded.transport, vehicle_no = excluded.vehicle_no, lr_no = excluded.lr_no,
    sales_person = excluded.sales_person, remarks = excluded.remarks, document_url = coalesce(excluded.document_url, public.dispatch_details.document_url),
    dispatched_at = now();
  update public.bookings set status = 'dispatched' where id = p_id;
  insert into public.booking_status_log(booking_id, status, by_admin_id, remark) values (p_id, 'dispatched', aid, p_remarks);
  perform public.notify_customer(b.customer_id, 'push_booking_dispatched',
    jsonb_build_object('no', b.booking_no, 'transport', coalesce(nullif(trim(p_transport), ''), '-')), 'order', 'booking', p_id::text);
  if short > 0 then
    perform public.notify_customer(b.customer_id, 'push_partly_dispatched',
      jsonb_build_object('no', b.booking_no, 'count', short), 'order', 'pending', null);
  end if;
  return jsonb_build_object('pending_items', short);
end $$;

-- One-time discount on a booking (₹ or %), while Pending / Confirmed / Packed. Reason required.
create or replace function public.admin_booking_discount(p_id uuid, p_amount numeric, p_pct numeric, p_reason text) returns numeric
language plpgsql security definer set search_path = public as $$
declare b public.bookings; amt numeric;
begin
  perform public.assert_admin('manager');
  if coalesce(trim(p_reason), '') = '' then raise exception 'reason_required'; end if;
  select * into b from public.bookings where id = p_id for update;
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

-- Admin edits items of a pending/confirmed booking (qty change). Totals recalculated at frozen unit prices.
create or replace function public.admin_update_booking_item(p_item uuid, p_qty int) returns void
language plpgsql security definer set search_path = public as $$
declare b public.bookings; bi public.booking_items;
begin
  perform public.assert_admin('manager');
  select * into bi from public.booking_items where id = p_item;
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

-- ---------------------------------------------------------------- challans
-- Number: CH-<FY start year>-<4 digits>, restarts every 1 April. Never reused.
create or replace function public._next_challan_no(p_date date) returns text
language plpgsql security definer set search_path = public as $$
declare v_fy int := case when extract(month from p_date) >= 4 then extract(year from p_date)::int else extract(year from p_date)::int - 1 end;
        n int;
begin
  insert into public.challan_counters as cc (fy, last_no) values (v_fy, 1)
  on conflict (fy) do update set last_no = cc.last_no + 1
  returning cc.last_no into n;
  return format('CH-%s-%s', v_fy, lpad(n::text, 4, '0'));
end $$;
revoke execute on function public._next_challan_no(date) from public, anon, authenticated;

-- p_items: [{product_id?, code, name, qty, rate}] ; when empty, items come from the bookings' dispatched qty.
create or replace function public.generate_challan(p_customer uuid, p_booking_ids uuid[], p_items jsonb, p_date date,
  p_transport text, p_vehicle text, p_lr text, p_notes text, p_visible boolean default true) returns jsonb
language plpgsql security definer set search_path = public as $$
declare aid uuid := public.assert_admin(); items jsonb; tq int; ta numeric; disc numeric := 0; no text; cid uuid; bno text;
begin
  if exists(select 1 from public.bookings where id = any(coalesce(p_booking_ids, '{}')) and customer_id <> p_customer) then
    raise exception 'bookings_of_one_customer_only';
  end if;
  if p_items is not null and jsonb_array_length(p_items) > 0 then
    select jsonb_agg(jsonb_build_object('code', x->>'code', 'name', x->>'name', 'qty', (x->>'qty')::int,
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
  no := public._next_challan_no(coalesce(p_date, current_date));
  insert into public.challans(challan_no, customer_id, booking_ids, date, items, total_qty, total_amount, discount_amt, net_amount,
                              transport, vehicle_no, lr_no, notes, visible_to_customer, by_admin_id)
  values (no, p_customer, coalesce(p_booking_ids, '{}'), coalesce(p_date, current_date), items, tq, ta, disc, ta - disc,
          p_transport, p_vehicle, p_lr, p_notes, p_visible, aid)
  returning id into cid;
  if p_visible and coalesce(array_length(p_booking_ids, 1), 0) > 0 then
    select string_agg('#' || booking_no, ', ') into bno from public.bookings where id = any(p_booking_ids);
    perform public.notify_customer(p_customer, 'push_challan_ready', jsonb_build_object('challan', no, 'no', ltrim(bno, '#')),
      'order', 'booking', p_booking_ids[1]::text);
  end if;
  return jsonb_build_object('id', cid, 'challan_no', no);
end $$;

-- ---------------------------------------------------------------- account deletion (data part; login removed by the server)
create or replace function public.complete_deletion(p_req uuid) returns uuid
language plpgsql security definer set search_path = public as $$
declare aid uuid := public.assert_admin('manager'); r public.deletion_requests; c public.customers;
begin
  select * into r from public.deletion_requests where id = p_req and processed_at is null for update;
  if not found then raise exception 'not_found'; end if;
  select * into c from public.customers where id = r.customer_id;
  if found then
    update public.customers set status = 'deleted', firm_name = 'Deleted customer #' || c.customer_code, owner_name = 'Deleted customer',
      email = null, phone = null, alt_phone = null, address = null, city = null, state = null, pincode = null, gstin = null,
      photo_url = null, shop_photo_url = null, price_category_id = null, special_discount_pct = 0,
      device_model = null where id = c.id;
    update public.customer_users set name = 'Deleted user', phone = null, email = null, is_active = false where customer_id = c.id;
    delete from public.cart_items where customer_user_id in (select id from public.customer_users where customer_id = c.id);
    delete from public.stock_alerts where customer_id = c.id;
    delete from public.device_tokens where auth_user_id in (select auth_user_id from public.customer_users where customer_id = c.id);
  end if;
  update public.deletion_requests set processed_at = now(), processed_by = aid where id = p_req;
  perform public.log_action('complete_deletion', 'customers', r.customer_id, null);
  return r.customer_id;
end $$;

-- ---------------------------------------------------------------- help
create or replace function public.reply_ticket(p_id uuid, p_message text, p_close boolean default false) returns void
language plpgsql security definer set search_path = public as $$
declare t public.support_tickets; aname text;
begin
  perform public.assert_admin();
  select name into aname from public.admins where id = public.current_admin_id();
  update public.support_tickets set replies = replies || jsonb_build_array(jsonb_build_object('by', aname, 'message', trim(p_message), 'at', now())),
    status = case when p_close then 'closed' else 'replied' end
  where id = p_id returning * into t;
  perform public.notify_customer(t.customer_id, 'push_help_reply', '{}'::jsonb, 'support', 'ticket', p_id::text);
end $$;

-- ---------------------------------------------------------------- dashboard
create or replace function public.admin_dashboard(p_from timestamptz, p_to timestamptz) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare res jsonb; by_month boolean := (p_to - p_from) > interval '62 days';
begin
  perform public.assert_admin();
  with sold as (
    select b.*, c.type ctype from public.bookings b join public.customers c on c.id = b.customer_id
    where b.status in ('dispatched','completed') and b.placed_at >= p_from and b.placed_at < p_to),
  qty as (
    select bi.product_id, sum(bi.qty_dispatched) q, sum(round(bi.unit_price * bi.qty_dispatched, 2)) v
    from public.booking_items bi join sold on sold.id = bi.booking_id group by bi.product_id)
  select jsonb_build_object(
    'total_sale', (select coalesce(sum(total_amount), 0) from sold),
    'orders', (select count(*) from public.bookings where placed_at >= p_from and placed_at < p_to and status <> 'cancelled'),
    'pending_orders', (select count(*) from public.bookings where status = 'pending'),
    'new_requests', (select count(*) from public.customers where status = 'pending_approval'
                       or (status = 'active' and requested_type = 'wholesale' and type = 'retail')),
    'running_out_count', (select count(*) from public.products where is_active and stock_qty > 0 and stock_qty <= low_stock_at),
    'out_of_stock_count', (select count(*) from public.products where is_active and stock_qty = 0),
    'trend', (select coalesce(jsonb_agg(jsonb_build_object('d', d, 'v', v) order by d), '[]'::jsonb) from (
               select to_char(date_trunc(case when by_month then 'month' else 'day' end, placed_at at time zone 'Asia/Kolkata'),
                              case when by_month then 'YYYY-MM' else 'YYYY-MM-DD' end) d, sum(total_amount) v
               from sold group by 1) t),
    'by_category', (select coalesce(jsonb_agg(jsonb_build_object('name', c.name_en, 'v', x.v) order by x.v desc), '[]'::jsonb) from (
               select bi.category_id, sum(round(bi.unit_price * bi.qty_dispatched, 2)) v
               from public.booking_items bi join sold on sold.id = bi.booking_id group by 1) x
               join public.categories c on c.id = x.category_id),
    'share', jsonb_build_object('retail', (select coalesce(sum(total_amount), 0) from sold where ctype = 'retail'),
                                'wholesale', (select coalesce(sum(total_amount), 0) from sold where ctype = 'wholesale')),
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
                   select c.id, coalesce(c.firm_name, c.owner_name) as name, c.customer_code, sum(sold.total_amount) value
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

-- Customer detail summary + purchases by category + products bought.
create or replace function public.admin_customer_summary(p_id uuid, p_from timestamptz default null, p_to timestamptz default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare res jsonb; f timestamptz := coalesce(p_from, '2000-01-01'); t timestamptz := coalesce(p_to, now() + interval '1 day');
begin
  perform public.assert_admin();
  with b as (select * from public.bookings where customer_id = p_id and status <> 'cancelled'),
       sold as (select bi.*, bb.placed_at from public.booking_items bi join b bb on bb.id = bi.booking_id
                where bb.placed_at >= f and bb.placed_at < t)
  select jsonb_build_object(
    'total_purchase', (select coalesce(sum(total_amount), 0) from b where status in ('dispatched','completed')),
    'this_month', (select coalesce(sum(total_amount), 0) from b where status in ('dispatched','completed')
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

-- ---------------------------------------------------------------- reports
create or replace function public.admin_report(p_kind text, p_from timestamptz, p_to timestamptz) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare res jsonb;
begin
  perform public.assert_admin('manager');
  if p_kind = 'sales_by_day' then
    select jsonb_agg(x order by x.day) into res from (
      select (placed_at at time zone 'Asia/Kolkata')::date as day, count(*) as orders, sum(total_amount) as sale
      from public.bookings where status in ('dispatched','completed') and placed_at >= p_from and placed_at < p_to group by 1) x;
  elsif p_kind = 'sales_by_month' then
    select jsonb_agg(x order by x.month) into res from (
      select to_char(placed_at at time zone 'Asia/Kolkata', 'YYYY-MM') as month, count(*) as orders, sum(total_amount) as sale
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
      select c.customer_code as code, coalesce(c.firm_name, c.owner_name) as customer, c.city, count(*) as orders, sum(b.total_amount) as sale
      from public.bookings b join public.customers c on c.id = b.customer_id
      where b.status in ('dispatched','completed') and b.placed_at >= p_from and b.placed_at < p_to group by 1, 2, 3) x;
  elsif p_kind = 'by_price_category' then
    select jsonb_agg(x order by x.sale desc) into res from (
      select coalesce(pc.name, 'Retail') as price_category, count(*) as orders, sum(b.total_amount) as sale
      from public.bookings b left join public.price_categories pc on pc.id::text = b.price_basis
      where b.status in ('dispatched','completed') and b.placed_at >= p_from and b.placed_at < p_to group by 1) x;
  elsif p_kind = 'retail_vs_wholesale' then
    select jsonb_agg(x) into res from (
      select case when b.price_basis = 'retail' then 'Retail' else 'Wholesale' end as type, count(*) as orders, sum(b.total_amount) as sale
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
      where ch.date >= p_from::date and ch.date < p_to::date + 1) x;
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

-- Daily 9 AM summary (used by the low-stock-alert Edge Function email).
create or replace function public.admin_daily_summary() returns jsonb
language sql stable security definer set search_path = public as $$
  select jsonb_build_object(
    'yesterday_sale', (select coalesce(sum(total_amount), 0) from public.bookings where status in ('dispatched','completed')
                         and (placed_at at time zone 'Asia/Kolkata')::date = (now() at time zone 'Asia/Kolkata')::date - 1),
    'yesterday_orders', (select count(*) from public.bookings where status <> 'cancelled'
                         and (placed_at at time zone 'Asia/Kolkata')::date = (now() at time zone 'Asia/Kolkata')::date - 1),
    'running_out', (select coalesce(jsonb_agg(jsonb_build_object('code', code, 'name', name_en, 'stock', stock_qty) order by stock_qty), '[]'::jsonb)
                    from public.products where is_active and stock_qty <= low_stock_at))
$$;
revoke execute on function public.admin_daily_summary() from public, anon, authenticated;

-- Global search in the top bar: code, name, phone, booking number.
create or replace function public.admin_search(q text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare t text := lower(trim(coalesce(q, ''))); res jsonb;
begin
  perform public.assert_admin();
  if length(t) < 2 then return '[]'::jsonb; end if;
  select coalesce(jsonb_agg(x), '[]'::jsonb) into res from (
    (select 'product' as kind, id, code as label, name_en as sub from public.products
     where lower(code) like ltrim(t, '#') || '%' or lower(name_en) like '%' || t || '%' order by length(code) limit 6)
    union all
    (select 'customer', id, coalesce(firm_name, owner_name), coalesce(phone, '') || ' · #' || customer_code from public.customers
     where lower(coalesce(firm_name, '') || ' ' || owner_name) like '%' || t || '%' or phone like '%' || t || '%'
        or customer_code::text = t or lower(coalesce(email, '')) like t || '%' limit 6)
    union all
    (select 'booking', id, '#' || booking_no, status from public.bookings where booking_no::text like ltrim(t, '#') || '%'
     order by booking_no desc limit 6)) x;
  return res;
end $$;

-- ---------------------------------------------------------------- grants
do $$ declare f text; begin
  foreach f in array array[
    'approve_customer(uuid,text,uuid,numeric,numeric,text)', 'reject_customer(uuid,text)', 'set_customer_pricing(uuid,text,uuid)',
    'set_customer_discount(uuid,numeric)', 'set_customer_status(uuid,text)', 'process_profile_change(uuid,boolean)',
    'admin_add_stock(uuid,int,text,text,text,text)', 'notify_pending_back(uuid)', 'admin_save_prices(uuid,numeric,jsonb)',
    'admin_bulk_category_price(uuid,numeric,uuid)', 'admin_bulk_increase(uuid,numeric)', 'admin_import_stock_prices(jsonb)',
    'admin_delete_price_category(uuid,uuid)', 'admin_set_booking_status(uuid,text,text)',
    'admin_dispatch_booking(uuid,jsonb,text,text,text,text,text,text)', 'admin_booking_discount(uuid,numeric,numeric,text)',
    'admin_update_booking_item(uuid,int)', 'generate_challan(uuid,uuid[],jsonb,date,text,text,text,text,boolean)',
    'complete_deletion(uuid)', 'reply_ticket(uuid,text,boolean)', 'admin_dashboard(timestamptz,timestamptz)',
    'admin_customer_summary(uuid,timestamptz,timestamptz)', 'admin_report(text,timestamptz,timestamptz)', 'admin_search(text)'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
