-- 0029 Home, search and notifications stay fast as the shop grows (load test, 50 000-customer target).
-- 1. Home ran the full catalogue row (price, first photo, photo count, spares) for every product, once per Home row
--    (8 rows = 8 times), then kept 10 of each. Now each row first picks its product ids from a light list
--    (_v_visible: which products this customer may see), and full rows are built only for the ids it keeps.
-- 2. Search did the same, and also worked out "similar name" for every product. Now a word index finds the few
--    candidates first; ranking, order and columns are unchanged.
-- 3. "My notifications" and the unread count read every notification of every customer on each app open. Now they
--    read the customer's own (by index) plus the broadcasts.
-- Same results as before. One fix: products with equal sales (or the same date) now keep a fixed order (by code),
-- so "View All" pages no longer show one twice or skip one at a page edge.

-- Which products the caller may see: the same rows as v_catalogue, without building prices and photos.
create or replace view public._v_visible as
select p.id, p.code, p.kind, p.created_at, p.name_en, p.name_hil, p.name_hi, p.name_te, p.brand
from public.products p
  cross join public._v_me me
  join public.subcategories s on s.id = p.subcategory_id
where p.is_active and (me.ctype = 'retail' and p.show_to_retail or me.ctype = 'wholesale' and p.show_to_wholesale);
revoke all on public._v_visible from public, anon, authenticated;

-- The product ids of one Home row / "View All" page, in display order.
create or replace function public._section_ids(p_key text, lim int, off int)
returns table(id uuid, pos bigint) language plpgsql stable security definer set search_path = public rows 20 as $$
declare cid uuid := public.current_customer_id();
begin
  if p_key = 'new_arrivals' then
    return query select x.id, x.pos from (
        select v.id, row_number() over (order by v.created_at desc, v.code) as pos from public._v_visible v
        where v.created_at > now() - interval '30 days') x
      order by x.pos limit least(lim, 20) offset off;
  elsif p_key = 'trending' then
    return query select x.id, x.pos from (
        select v.id, row_number() over (order by t.qty desc, v.code) as pos from public._v_visible v
        join public.trending_cache t on t.product_id = v.id) x
      order by x.pos limit least(lim, 20) offset off;
  elsif p_key = 'my_most_bought' then
    return query select x.id, x.pos from (
        select v.id, row_number() over (order by m.q desc, v.code) as pos from public._v_visible v join (
          select bi.product_id, sum(bi.qty_ordered) q from public.booking_items bi join public.bookings b on b.id = bi.booking_id
          where b.customer_id = cid and b.status <> 'cancelled' and b.placed_at > now() - interval '90 days'
          group by bi.product_id order by 2 desc, bi.product_id limit 10) m on m.product_id = v.id) x
      order by x.pos limit least(lim, 10) offset off;
  elsif p_key = 'best_sellers' then
    return query select x.id, x.pos from (
        select v.id, row_number() over (order by m.qty desc, v.code) as pos from public._v_visible v
        join public.best_sellers_cache m on m.product_id = v.id) x
      order by x.pos limit least(lim, 20) offset off;
  else
    return query select x.id, x.pos from (
        select v.id, row_number() over (order by i.sort, v.code) as pos from public._v_visible v
        join public.home_section_items i on i.product_id = v.id
        join public.home_sections s on s.id = i.section_id and s.key = p_key and s.is_active) x
      order by x.pos limit lim offset off;
  end if;
end $$;
revoke execute on function public._section_ids(text, int, int) from public, anon, authenticated;

-- Full rows only for the chosen ids. "id = any(array)" lets Postgres fetch just those products by key; a join here
-- made it build the whole catalogue first.
-- (plpgsql, not sql: a plpgsql function keeps its query plan for the session; an sql one plans again on every call.)
create or replace function public._catalogue_rows(ids uuid[])
returns setof public.v_catalogue language plpgsql stable security definer set search_path = public as $$
begin
  return query select v.* from public.v_catalogue v where v.id = any(ids) order by array_position(ids, v.id);
end $$;
revoke execute on function public._catalogue_rows(uuid[]) from public, anon, authenticated;

create or replace function public.section_products(p_key text, lim int default 20, off int default 0)
returns setof public.v_catalogue language plpgsql stable security definer set search_path = public as $$
declare ids uuid[];
begin
  select array_agg(x.id order by x.pos) into ids from public._section_ids(p_key, lim, off) x;
  if ids is null then return; end if;
  return query select * from public._catalogue_rows(ids);
end $$;

create or replace function public.home_feed(p_lang text DEFAULT 'en'::text, p_with_reminder boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $$
declare me record; banners jsonb; slides jsonb; sections jsonb := '[]'::jsonb; s record; prods jsonb;
  ids uuid[]; all_ids uuid[] := '{}'; row_ids jsonb := '[]'::jsonb; rows_by_id jsonb; r record;
begin
  select * into me from public._me();
  if not found then
    return jsonb_build_object('profile', public.my_profile(), 'settings', public.public_settings());
  end if;

  select coalesce(jsonb_agg(jsonb_build_object('id', b.id, 'image_url', b.image_url,
           'title', nullif(public.tr(b.title_en, b.title_hi, b.title_te, b.title_hil, p_lang), ''),
           'link_type', b.link_type, 'link_value', b.link_value) order by b.sort, b.created_at desc), '[]'::jsonb)
  into banners from public.banners b
  where b.is_active and (b.starts_at is null or b.starts_at <= now()) and (b.ends_at is null or b.ends_at > now())
    and (b.audience = 'all' or b.audience = me.ctype);

  -- No banner -> the newest products fill the slider, so the top of Home is never empty.
  if jsonb_array_length(banners) = 0 then
    select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc), '[]'::jsonb) into slides
    from public._catalogue_rows(array(select n.id from public._v_visible n order by n.created_at desc limit 5)) x;
  else slides := '[]'::jsonb;
  end if;

  -- Each row's ids first, then the full rows of all of them in one go.
  for s in select * from public.home_sections where is_active order by sort loop
    select array_agg(x.id order by x.pos) into ids from public._section_ids(s.key, 10, 0) x;
    if ids is not null then
      row_ids := row_ids || jsonb_build_array(jsonb_build_object('key', s.key, 'mode', s.mode,
        'title', public.tr(s.title_en, s.title_hi, s.title_te, s.title_hil, p_lang), 'ids', to_jsonb(ids)));
      all_ids := all_ids || ids;
    end if;
  end loop;
  select coalesce(jsonb_object_agg(x.id, to_jsonb(x)), '{}'::jsonb) into rows_by_id from public._catalogue_rows(all_ids) x;
  for r in select value from jsonb_array_elements(row_ids) loop
    select coalesce(jsonb_agg(rows_by_id -> e.value order by e.n), '[]'::jsonb) into prods
    from jsonb_array_elements_text(r.value -> 'ids') with ordinality e(value, n) where rows_by_id ? e.value;
    if jsonb_array_length(prods) > 0 then
      sections := sections || jsonb_build_array(jsonb_build_object('key', r.value ->> 'key', 'mode', r.value ->> 'mode',
        'title', r.value ->> 'title', 'products', prods));
    end if;
  end loop;

  return jsonb_build_object(
    'profile', public.my_profile(),
    'settings', public.public_settings(),
    'banners', banners,
    'slides', slides,
    'categories', (select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', public.tr(c.name_en, c.name_hi, c.name_te, c.name_hil, p_lang),
                     'icon_url', c.icon_url) order by c.sort), '[]'::jsonb) from public.categories c where c.is_active),
    'catalogues', (select coalesce(jsonb_agg(jsonb_build_object('id', k.id, 'title', public.tr(k.title_en, k.title_hi, k.title_te, k.title_hil, p_lang),
                     'pdf_url', k.pdf_url, 'cover_url', k.cover_url) order by k.sort), '[]'::jsonb) from public.catalogues k where k.is_active),
    'sections', sections,
    'reminder', case when p_with_reminder then public._pick_reminder(p_lang) end,
    'unread', public.my_unread_count(),
    'cart_count', (select count(*) from public.cart_items ci join public._v_visible v on v.id = ci.product_id
                   where ci.customer_user_id = me.customer_user_id),
    'pending_count', (select count(*) from public.pending_items pi where pi.customer_id = me.customer_id and pi.pending_qty > 0)
  );
end $$;

-- Search: one word index over code and all names (separated by a character nobody types), so "contains" finds its
-- candidates without reading every product; the code-without-leading-zeros and similar-name matches have their own.
create or replace function public.product_search_text(code text, name_en text, name_hil text, name_hi text, name_te text, brand text)
returns text language sql immutable parallel safe as $$
  select lower(coalesce(code, '')) || chr(1) || lower(coalesce(name_en, '')) || chr(1) || lower(coalesce(name_hil, '')) || chr(1)
         || coalesce(name_hi, '') || chr(1) || coalesce(name_te, '') || chr(1) || lower(coalesce(brand, ''))
$$;
create index if not exists products_search_trgm on public.products
  using gin (public.product_search_text(code, name_en, name_hil, name_hi, name_te, brand) gin_trgm_ops);
create index if not exists products_code_nz on public.products (ltrim(code, '0'));

-- Load pg_trgm in this session first: only then may the function below pin its similarity threshold.
select public.similarity('a', 'b');

create or replace function public.search_products(q text, lim int default 20, off int default 0)
returns setof public.v_catalogue language plpgsql stable security definer set search_path = public
  set pg_trgm.similarity_threshold = 0.3 as $$
declare
  t text := lower(trim(coalesce(q, '')));
  th text := ltrim(lower(trim(coalesce(q, ''))), '#');
  ids uuid[];
begin
  if length(t) < 2 then return; end if;
  with cand as (
    select v.id from public._v_visible v
    where public.product_search_text(v.code, v.name_en, v.name_hil, v.name_hi, v.name_te, v.brand) like '%' || t || '%'
    union
    select v.id from public._v_visible v
    where public.product_search_text(v.code, v.name_en, v.name_hil, v.name_hi, v.name_te, v.brand) like '%' || th || '%'
    union
    select v.id from public._v_visible v
    where th ~ '^[0-9]+$' and ltrim(v.code, '0') = ltrim(th, '0')
    union
    select v.id from public._v_visible v
    where similarity(lower(v.name_en), t) > 0.3 and lower(v.name_en) operator(public.%) t
  ),
  ranked as (
    select v.id, v.code, v.kind,
      case when lower(v.code) = t or lower(v.code) = th
             or (th ~ '^[0-9]+$' and ltrim(v.code, '0') = ltrim(th, '0')) then 0
           when lower(v.code) like th || '%' then 1
           when lower(v.code) like '%' || th || '%' then 2
           when lower(v.name_en) like t || '%' then 3
           when lower(v.name_en) like '%' || t || '%'
             or lower(coalesce(v.name_hil,'')) like '%' || t || '%'
             or coalesce(v.name_hi,'') like '%' || t || '%'
             or coalesce(v.name_te,'') like '%' || t || '%'
             or lower(coalesce(v.brand,'')) like '%' || t || '%' then 4
           when similarity(lower(v.name_en), t) > 0.3 then 5
           else 9 end as rnk
    from public._v_visible v join cand c on c.id = v.id
  ),
  page as (
    select r.id, row_number() over (order by r.rnk, case when r.rnk <= 2 then length(r.code) end, (r.kind = 'spare'), r.code) as pos
    from ranked r where r.rnk < 9
    order by pos
    limit least(greatest(lim, 1), 50) offset greatest(off, 0)
  )
  select array_agg(page.id order by page.pos) into ids from page;
  if ids is null then return; end if;
  return query select * from public._catalogue_rows(ids);
end $$;

-- Notifications: the customer's own (index on customer_id) plus broadcasts (index below), instead of a scan of all.
create index if not exists notifications_broadcast on public.notifications (created_at desc) where customer_id is null;

create or replace function public._my_notification_ids()
returns table(id uuid) language plpgsql stable security definer set search_path = public as $$
declare me record; since timestamptz;
begin
  select * into me from public._me();
  if not found then return; end if;
  select c.created_at - interval '1 day' into since from public.customers c where c.id = me.customer_id;
  return query
    select n.id from public.notifications n
    where n.customer_id = me.customer_id and n.send_at <= now() and n.created_at >= since
    union all
    select n.id from public.notifications n
    where n.customer_id is null and n.send_at <= now() and n.created_at >= since
      and (n.audience = 'all' or n.audience = me.ctype
           or (n.audience = 'price_category' and me.ctype = 'wholesale' and me.price_category_id = any(n.audience_ids))
           or (n.audience = 'customers' and me.customer_id = any(n.audience_ids)));
end $$;

create or replace function public.my_unread_count() returns int
language plpgsql stable security definer set search_path = public as $$
declare cu uuid := public.current_customer_user_id();
begin
  return (select count(*)::int from public._my_notification_ids() i
          where not exists(select 1 from public.notification_reads r where r.notification_id = i.id and r.customer_user_id = cu));
end $$;
