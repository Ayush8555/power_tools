-- 0027 "Best sellers" from an hourly cache, like "Trending".
-- The Home screen asked for best sellers on every open, and that added up every booking line of the last 90 days for
-- every customer. The load test showed Home as the biggest share of the database's work, and this part grows with the
-- shop's orders. The hourly refresh-trending job now fills both lists; Home reads 20 rows.

create table public.best_sellers_cache (
  product_id uuid primary key references public.products(id) on delete cascade,
  qty int not null,
  refreshed_at timestamptz not null default now()
);
alter table public.best_sellers_cache enable row level security;
create policy best_sellers_admin on public.best_sellers_cache for select using (public.is_admin());

create or replace function public.refresh_trending() returns void
language plpgsql security definer set search_path = public as $$
begin
  delete from public.trending_cache;
  insert into public.trending_cache(product_id, qty)
  select bi.product_id, sum(bi.qty_ordered)::int
  from public.booking_items bi join public.bookings b on b.id = bi.booking_id
  where b.status in ('confirmed','packed','dispatched','completed') and b.placed_at > now() - interval '14 days'
  group by bi.product_id having sum(bi.qty_ordered) >= 1
  order by 2 desc limit 50;

  delete from public.best_sellers_cache;
  insert into public.best_sellers_cache(product_id, qty)
  select bi.product_id, sum(bi.qty_ordered)::int
  from public.booking_items bi join public.bookings b on b.id = bi.booking_id
  where b.status in ('confirmed','packed','dispatched','completed') and b.placed_at > now() - interval '90 days'
  group by bi.product_id
  order by 2 desc limit 20;
end $$;
revoke execute on function public.refresh_trending() from public, anon, authenticated;

create or replace function public.section_products(p_key text, lim int default 20, off int default 0)
returns setof public.v_catalogue language plpgsql stable security definer set search_path = public as $$
declare cid uuid := public.current_customer_id();
begin
  if p_key = 'new_arrivals' then
    return query select v.* from public.v_catalogue v where v.created_at > now() - interval '30 days'
      order by v.created_at desc limit least(lim, 20) offset off;
  elsif p_key = 'trending' then
    return query select v.* from public.v_catalogue v join public.trending_cache t on t.product_id = v.id
      order by t.qty desc limit least(lim, 20) offset off;
  elsif p_key = 'my_most_bought' then
    return query select v.* from public.v_catalogue v join (
        select bi.product_id, sum(bi.qty_ordered) q from public.booking_items bi join public.bookings b on b.id = bi.booking_id
        where b.customer_id = cid and b.status <> 'cancelled' and b.placed_at > now() - interval '90 days'
        group by bi.product_id order by 2 desc limit 10) m on m.product_id = v.id
      order by m.q desc limit least(lim, 10) offset off;
  elsif p_key = 'best_sellers' then
    return query select v.* from public.v_catalogue v join public.best_sellers_cache m on m.product_id = v.id
      order by m.qty desc limit least(lim, 20) offset off;
  else
    return query select v.* from public.v_catalogue v
      join public.home_section_items i on i.product_id = v.id
      join public.home_sections s on s.id = i.section_id and s.key = p_key and s.is_active
      order by i.sort, v.code limit lim offset off;
  end if;
end $$;

select public.refresh_trending();
