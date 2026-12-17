-- 0012 Read-only views for admin lists (filters that compare two columns, totals per customer).
-- security_invoker = on: the caller's own RLS applies, so only admins see rows (customers have no select on these tables).

create or replace view public.admin_products with (security_invoker = on) as
select p.*, s.category_id, s.parent_id as sub_parent_id,
       case when p.stock_qty = 0 then 'out' when p.stock_qty <= p.low_stock_at then 'low' else 'ok' end as stock_state,
       (select pi.thumb_url from public.product_images pi where pi.product_id = p.id order by pi.sort, pi.created_at limit 1) as thumb,
       coalesce((select sum(x.pending_qty) from public.pending_items x where x.product_id = p.id), 0)::int as pending_demand
from public.products p join public.subcategories s on s.id = p.subcategory_id;

create or replace view public.admin_customers with (security_invoker = on) as
select c.*, pc.name as price_category_name,
       coalesce(b.total, 0) as total_purchase, b.last_order_at,
       lower(coalesce(c.firm_name, '') || ' ' || c.owner_name || ' ' || coalesce(c.phone, '') || ' ' || coalesce(c.email, '') || ' ' ||
             c.customer_code::text || ' ' || coalesce(c.city, '')) as search_text
from public.customers c
left join public.price_categories pc on pc.id = c.price_category_id
left join lateral (
  select sum(total_amount) filter (where status in ('dispatched','completed')) as total, max(placed_at) as last_order_at
  from public.bookings where customer_id = c.id and status <> 'cancelled') b on true;

-- Back orders, one row per product with how many customers wait (Pending Items screen).
create or replace view public.admin_pending_by_product with (security_invoker = on) as
select p.id as product_id, p.code, p.name_en, p.stock_qty, sum(x.pending_qty)::int as qty, count(distinct x.customer_id)::int as customers
from public.pending_items x join public.products p on p.id = x.product_id
where x.pending_qty > 0 group by p.id;

revoke all on public.admin_products, public.admin_customers, public.admin_pending_by_product from anon;
grant select on public.admin_products, public.admin_customers, public.admin_pending_by_product to authenticated;

-- Rows an admin writes directly remember who wrote them.
alter table public.customer_notes alter column by_admin_id set default public.current_admin_id();
alter table public.notifications alter column by_admin_id set default public.current_admin_id();
alter table public.reminders alter column by_admin_id set default public.current_admin_id();
