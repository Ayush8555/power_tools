-- 0030 Dashboard and sales reports stay fast with a year of orders.
-- They worked out each order's sale (what was dispatched, after discounts) with one separate call per order:
-- 30 days at 50 000 customers is ~13 000 calls (0.8 s), a year ~150 000 (5 s). Now one grouped query gives the sale
-- of every order in the period at once. Same numbers as before, worked out the same way as _booking_sale.

-- Sale of every dispatched or completed order placed in [p_from, p_to). An order with no items gets null, as before.
-- Plain sql (no security definer, no settings) on purpose: Postgres then folds it into the calling query and plans
-- it with the real dates. Only the definer functions below call it; table names are written in full.
create or replace function public._sales_between(p_from timestamptz, p_to timestamptz)
returns table(id uuid, customer_id uuid, placed_at timestamptz, price_basis text, total_amount numeric, sale numeric)
language sql stable as $$
  select b.id, b.customer_id, b.placed_at, b.price_basis, b.total_amount,
         case when count(bi.id) = 0 then null
              when coalesce(sum(bi.line_total), 0) = 0 then 0
              else round(b.total_amount * sum(round(bi.unit_price * bi.qty_dispatched, 2)) / sum(bi.line_total), 2) end
  from public.bookings b left join public.booking_items bi on bi.booking_id = b.id
  where b.status in ('dispatched','completed') and b.placed_at >= p_from and b.placed_at < p_to
  group by b.id
$$;
revoke execute on function public._sales_between(timestamptz, timestamptz) from public, anon, authenticated;

create or replace function public._admin_dashboard_all(p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $$
declare res jsonb; by_month boolean := (p_to - p_from) > interval '62 days';
begin
  perform public.assert_admin();
  -- The period's orders, then their items read once; sale per order, qty per product and value per category all
  -- come from that one read (each used to read every item of every order again).
  with bk as (
    select b.id, b.customer_id, b.placed_at, b.total_amount, c.type ctype from public.bookings b join public.customers c on c.id = b.customer_id
    where b.status in ('dispatched','completed') and b.placed_at >= p_from and b.placed_at < p_to),
  items as materialized (
    select bi.booking_id, bi.product_id, bi.category_id, bi.qty_dispatched, bi.line_total, round(bi.unit_price * bi.qty_dispatched, 2) v
    from public.booking_items bi join bk on bk.id = bi.booking_id),
  sold as (
    select bk.id, bk.customer_id, bk.placed_at, bk.ctype,
           case when count(i.booking_id) = 0 then null
                when coalesce(sum(i.line_total), 0) = 0 then 0
                else round(bk.total_amount * sum(i.v) / sum(i.line_total), 2) end as sale
    from bk left join items i on i.booking_id = bk.id
    group by bk.id, bk.customer_id, bk.placed_at, bk.total_amount, bk.ctype),
  qty as (
    select i.product_id, sum(i.qty_dispatched) q, sum(i.v) v from items i group by i.product_id)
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
               select i.category_id, sum(i.v) v from items i group by 1) x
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

create or replace function public.admin_report(p_kind text, p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $$
declare res jsonb;
begin
  perform public.assert_admin('manager');
  if p_kind = 'sales_by_day' then
    select jsonb_agg(x order by x.day) into res from (
      select (placed_at at time zone 'Asia/Kolkata')::date as day, count(*) as orders, sum(sale) as sale
      from public._sales_between(p_from, p_to) group by 1) x;
  elsif p_kind = 'sales_by_month' then
    select jsonb_agg(x order by x.month) into res from (
      select to_char(placed_at at time zone 'Asia/Kolkata', 'YYYY-MM') as month, count(*) as orders, sum(sale) as sale
      from public._sales_between(p_from, p_to) group by 1) x;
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
      select c.customer_code as code, coalesce(c.firm_name, c.owner_name) as customer, c.city, count(*) as orders, sum(b.sale) as sale
      from public._sales_between(p_from, p_to) b join public.customers c on c.id = b.customer_id group by 1, 2, 3) x;
  elsif p_kind = 'by_price_category' then
    select jsonb_agg(x order by x.sale desc) into res from (
      select coalesce(pc.name, 'Retail') as price_category, count(*) as orders, sum(b.sale) as sale
      from public._sales_between(p_from, p_to) b left join public.price_categories pc on pc.id::text = b.price_basis group by 1) x;
  elsif p_kind = 'retail_vs_wholesale' then
    select jsonb_agg(x) into res from (
      select case when b.price_basis = 'retail' then 'Retail' else 'Wholesale' end as type, count(*) as orders, sum(b.sale) as sale
      from public._sales_between(p_from, p_to) b group by 1) x;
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

-- The panel's side menu counts wholesale upgrade requests on every page and alert; that read all customers.
-- Only a handful ever ask, so a small index over just those rows answers it at once.
create index if not exists customers_upgrade_requests on public.customers (updated_at) where requested_type = 'wholesale';
