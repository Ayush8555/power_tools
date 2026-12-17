-- 0006 Everything the customer app calls. Prices come only from here.
-- Rule 8.2: the app never receives retail_price (for wholesalers), product_prices,
-- price_category_id or price category names.

-- ---------------------------------------------------------------- internal helpers
create or replace function public.notify_customer(p_customer uuid, p_key text, p_params jsonb,
  p_type text, p_link_type text default 'none', p_link_value text default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare t public.message_templates; nid uuid;
begin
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
revoke execute on function public.notify_customer(uuid, text, jsonb, text, text, text) from public, anon, authenticated;

create or replace function public.add_admin_alert(p_kind text, p_title text, p_link text default null)
returns void language sql security definer set search_path = public as $$
  insert into public.admin_alerts(kind, title, link) values (p_kind, p_title, p_link);
$$;
revoke execute on function public.add_admin_alert(text, text, text) from public, anon, authenticated;

-- What the app may know about the signed-in customer. No price_category_id, no category names.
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
    'pending_deletion', exists(select 1 from public.deletion_requests d where d.customer_id = c.id and d.processed_at is null)
  )
  from public.customer_users cu join public.customers c on c.id = cu.customer_id
  where cu.auth_user_id = auth.uid() and cu.is_active
$$;
grant execute on function public.my_profile() to authenticated;

-- ---------------------------------------------------------------- price
-- Base price of a product for a pricing context (before the special discount).
create or replace function public._base_price(p_product uuid, p_type text, p_pc uuid)
returns numeric language sql stable security definer set search_path = public as $$
  select case when p_type = 'wholesale'
              then coalesce((select pp.price from public.product_prices pp
                             where pp.product_id = p.id and pp.price_category_id = p_pc), p.retail_price)
              else p.retail_price end
  from public.products p where p.id = p_product
$$;
revoke execute on function public._base_price(uuid, text, uuid) from public, anon, authenticated;

-- The price for the signed-in customer. Null when not active (pending/rejected/signed out see no price).
create or replace function public.my_price(p_product uuid) returns numeric
language sql stable security definer set search_path = public as $$
  select round(public._base_price(p_product, me.ctype, me.price_category_id) * (1 - me.disc / 100), 2)
  from public._me() me
$$;
grant execute on function public.my_price(uuid) to authenticated;

-- ---------------------------------------------------------------- catalogue view
-- Runs with the owner's rights (products is admin-only under RLS) and filters to the caller:
-- only active customers, only products visible to their type, only safe columns.
create or replace view public.v_catalogue with (security_barrier = true) as
select p.id, p.code,
       p.name_en, p.name_hi, p.name_te, p.name_hil,
       p.subcategory_id, s.category_id, p.kind, p.brand, p.pcs_per_ctn,
       case when me.ctype = 'wholesale' then p.min_wholesale_qty else 1 end as min_qty,
       case when me.ctype = 'wholesale' then coalesce(p.pcs_per_ctn, 1) else 1 end as qty_step,
       p.specs_en, p.specs_hi, p.specs_te, p.specs_hil, p.warranty_months,
       round(case when me.ctype = 'wholesale' then coalesce(pp.price, p.retail_price) else p.retail_price end
             * (1 - me.disc / 100), 2) as my_price,
       -- MRP struck through: retail buyers only, only when MRP > retail, only if the setting is on.
       case when me.ctype = 'retail' and p.mrp > p.retail_price
                 and coalesce((select (value)::text::boolean from public.settings where key = 'show_mrp_to_retail'), false)
            then p.mrp end as mrp,
       p.stock_qty > 0 as in_stock,
       img.url as image_url, img.thumb_url,
       (select count(*) from public.product_images i where i.product_id = p.id)::int as image_count,
       exists(select 1 from public.product_spares ps join public.products sp on sp.id = ps.spare_id and sp.is_active
              where ps.machine_id = p.id) as has_spares,
       p.created_at
from public.products p
cross join public._v_me me
join public.subcategories s on s.id = p.subcategory_id
left join public.product_prices pp on pp.product_id = p.id and pp.price_category_id = me.price_category_id
left join lateral (select i.url, coalesce(i.thumb_url, i.url) as thumb_url from public.product_images i
                   where i.product_id = p.id order by i.sort, i.created_at limit 1) img on true
where p.is_active
  and ((me.ctype = 'retail' and p.show_to_retail) or (me.ctype = 'wholesale' and p.show_to_wholesale));

revoke all on public.v_catalogue from anon;
grant select on public.v_catalogue to authenticated;

-- ---------------------------------------------------------------- search
-- Order: exact code -> code starts with -> code contains -> name match. From 2 characters.
create or replace function public.search_products(q text, lim int default 20, off int default 0)
returns setof public.v_catalogue language sql stable security definer set search_path = public as $$
  with term as (select lower(trim(coalesce(q,''))) t),
  ranked as (
    select v.*,
      case when lower(v.code) = term.t or lower(v.code) = ltrim(term.t, '#')
             or (ltrim(term.t, '#') ~ '^[0-9]+$' and ltrim(v.code, '0') = ltrim(ltrim(term.t, '#'), '0')) then 0
           when lower(v.code) like ltrim(term.t, '#') || '%' then 1
           when lower(v.code) like '%' || ltrim(term.t, '#') || '%' then 2
           when lower(v.name_en) like term.t || '%' then 3
           when lower(v.name_en) like '%' || term.t || '%'
             or lower(coalesce(v.name_hil,'')) like '%' || term.t || '%'
             or coalesce(v.name_hi,'') like '%' || term.t || '%'
             or coalesce(v.name_te,'') like '%' || term.t || '%'
             or lower(coalesce(v.brand,'')) like '%' || term.t || '%' then 4
           when similarity(lower(v.name_en), term.t) > 0.3 then 5
           else 9 end as rnk
    from public.v_catalogue v, term
    where length(term.t) >= 2
  )
  select id, code, name_en, name_hi, name_te, name_hil, subcategory_id, category_id, kind, brand, pcs_per_ctn,
         min_qty, qty_step, specs_en, specs_hi, specs_te, specs_hil, warranty_months, my_price, mrp, in_stock,
         image_url, thumb_url, image_count, has_spares, created_at
  from ranked where rnk < 9
  order by rnk, case when rnk <= 2 then length(code) end, (kind = 'spare'), code
  limit least(greatest(lim, 1), 50) offset greatest(off, 0)
$$;
grant execute on function public.search_products(text, int, int) to authenticated;

-- Products of a sub-category including its children (3rd level).
create or replace function public.subcategory_products(p_sub uuid, q text default null, lim int default 20, off int default 0)
returns setof public.v_catalogue language sql stable security definer set search_path = public as $$
  select v.* from public.v_catalogue v
  where v.subcategory_id in (select id from public.subcategories where (id = p_sub or parent_id = p_sub) and is_active)
    and (coalesce(trim(q),'') = '' or lower(v.code) like '%' || lower(trim(q)) || '%'
         or lower(v.name_en) like '%' || lower(trim(q)) || '%' or lower(coalesce(v.name_hil,'')) like '%' || lower(trim(q)) || '%')
  order by v.code
  limit least(greatest(lim, 1), 50) offset greatest(off, 0)
$$;
grant execute on function public.subcategory_products(uuid, text, int, int) to authenticated;

create or replace function public.spares_of(p_machine uuid)
returns setof public.v_catalogue language sql stable security definer set search_path = public as $$
  select v.* from public.v_catalogue v join public.product_spares ps on ps.spare_id = v.id
  where ps.machine_id = p_machine order by ps.sort, v.code
$$;
grant execute on function public.spares_of(uuid) to authenticated;

create or replace function public.product_detail(p_id uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select to_jsonb(v) || jsonb_build_object(
    'images', coalesce((select jsonb_agg(jsonb_build_object('url', i.url, 'thumb_url', coalesce(i.thumb_url, i.url)) order by i.sort, i.created_at)
                        from public.product_images i where i.product_id = v.id), '[]'::jsonb),
    'alert_set', exists(select 1 from public.stock_alerts a where a.product_id = v.id
                        and a.customer_id = public.current_customer_id() and a.notified_at is null))
  from public.v_catalogue v where v.id = p_id
$$;
grant execute on function public.product_detail(uuid) to authenticated;

create or replace function public.product_by_code(p_code text) returns jsonb
language sql stable security definer set search_path = public as $$
  select public.product_detail(v.id) from public.v_catalogue v where lower(v.code) = lower(trim(ltrim(p_code, '#')))
$$;
grant execute on function public.product_by_code(text) to authenticated;

-- ---------------------------------------------------------------- trending (refreshed hourly)
create table public.trending_cache (
  product_id uuid primary key references public.products(id) on delete cascade,
  qty int not null,
  refreshed_at timestamptz not null default now()
);
alter table public.trending_cache enable row level security;
create policy trending_admin on public.trending_cache for select using (public.is_admin());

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
end $$;
revoke execute on function public.refresh_trending() from public, anon, authenticated;

-- Products of a home section for the caller (auto or manual). Used by Home rows and "View All".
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
    return query select v.* from public.v_catalogue v join (
        select bi.product_id, sum(bi.qty_ordered) q from public.booking_items bi join public.bookings b on b.id = bi.booking_id
        where b.status in ('confirmed','packed','dispatched','completed') and b.placed_at > now() - interval '90 days'
        group by bi.product_id order by 2 desc limit 20) m on m.product_id = v.id
      order by m.q desc limit least(lim, 20) offset off;
  else
    return query select v.* from public.v_catalogue v
      join public.home_section_items i on i.product_id = v.id
      join public.home_sections s on s.id = i.section_id and s.key = p_key and s.is_active
      order by i.sort, v.code limit lim offset off;
  end if;
end $$;
grant execute on function public.section_products(text, int, int) to authenticated;

-- ---------------------------------------------------------------- reminder pick
create or replace function public._pick_reminder(p_lang text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me record; r public.reminders; today date := (now() at time zone 'Asia/Kolkata')::date;
begin
  select * into me from public._me();
  if not found then return null; end if;
  select rm.* into r from public.reminders rm
  where rm.status = 'published' and rm.is_active
    and rm.starts_at <= now() and (rm.ends_at is null or rm.ends_at > now())
    and (rm.audience = 'all'
         or (rm.audience = 'retail' and me.ctype = 'retail')
         or (rm.audience = 'wholesale' and me.ctype = 'wholesale')
         or (rm.audience = 'price_category' and me.ctype = 'wholesale' and me.price_category_id = any(rm.audience_ids))
         or (rm.audience = 'customers' and me.customer_id = any(rm.audience_ids)))
    and case rm.show_mode
          when 'every_open' then true
          when 'once' then not exists(select 1 from public.reminder_dismissals d where d.reminder_id = rm.id and d.customer_user_id = me.customer_user_id)
          when 'daily' then not exists(select 1 from public.reminder_dismissals d where d.reminder_id = rm.id and d.customer_user_id = me.customer_user_id
                                         and (d.dismissed_at at time zone 'Asia/Kolkata')::date = today)
        end
  order by rm.priority, rm.created_at desc limit 1;
  if not found then return null; end if;
  insert into public.reminder_views(reminder_id, customer_user_id) values (r.id, me.customer_user_id) on conflict do nothing;
  return jsonb_build_object('id', r.id,
    'title', public.tr(r.title_en, r.title_hi, r.title_te, r.title_hil, p_lang),
    'message', public.tr(r.message_en, r.message_hi, r.message_te, r.message_hil, p_lang),
    'button_text', nullif(public.tr(r.button_text_en, r.button_text_hi, r.button_text_te, r.button_text_hil, p_lang), ''),
    'image_url', r.image_url, 'link_type', r.link_type, 'link_value', r.link_value);
end $$;
revoke execute on function public._pick_reminder(text) from public, anon, authenticated;

create or replace function public.dismiss_reminder(p_id uuid, p_clicked boolean default false) returns void
language sql security definer set search_path = public as $$
  insert into public.reminder_dismissals(reminder_id, customer_user_id, clicked)
  select p_id, public.current_customer_user_id(), p_clicked where public.current_customer_user_id() is not null;
$$;
grant execute on function public.dismiss_reminder(uuid, boolean) to authenticated;

-- ---------------------------------------------------------------- home feed (one call)
create or replace function public.home_feed(p_lang text default 'en', p_with_reminder boolean default true) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me record; banners jsonb; slides jsonb; sections jsonb := '[]'::jsonb; s record; prods jsonb;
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
    from (select * from public.v_catalogue order by created_at desc limit 5) x;
  else slides := '[]'::jsonb;
  end if;

  for s in select * from public.home_sections where is_active order by sort loop
    select coalesce(jsonb_agg(to_jsonb(x)), '[]'::jsonb) into prods from public.section_products(s.key, 10, 0) x;
    if jsonb_array_length(prods) > 0 then
      sections := sections || jsonb_build_array(jsonb_build_object('key', s.key, 'mode', s.mode,
        'title', public.tr(s.title_en, s.title_hi, s.title_te, s.title_hil, p_lang), 'products', prods));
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
    'cart_count', (select count(*) from public.cart_items ci join public.v_catalogue v on v.id = ci.product_id
                   where ci.customer_user_id = me.customer_user_id),
    'pending_count', (select count(*) from public.pending_items pi where pi.customer_id = me.customer_id and pi.pending_qty > 0)
  );
end $$;

-- ---------------------------------------------------------------- categories for the app
create or replace function public.category_tree(p_lang text default 'en') returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', c.id, 'name', public.tr(c.name_en, c.name_hi, c.name_te, c.name_hil, p_lang), 'icon_url', c.icon_url,
    'subcategories', (select coalesce(jsonb_agg(jsonb_build_object(
        'id', s.id, 'name', public.tr(s.name_en, s.name_hi, s.name_te, s.name_hil, p_lang), 'image_url', s.image_url,
        'children', (select coalesce(jsonb_agg(jsonb_build_object('id', ch.id,
              'name', public.tr(ch.name_en, ch.name_hi, ch.name_te, ch.name_hil, p_lang), 'image_url', ch.image_url) order by ch.sort), '[]'::jsonb)
            from public.subcategories ch where ch.parent_id = s.id and ch.is_active)) order by s.sort), '[]'::jsonb)
      from public.subcategories s where s.category_id = c.id and s.parent_id is null and s.is_active)
  ) order by c.sort), '[]'::jsonb)
  from public.categories c where c.is_active
$$;
grant execute on function public.category_tree(text) to authenticated;

-- ---------------------------------------------------------------- cart
create or replace view public.v_cart with (security_barrier = true) as
select ci.id, ci.product_id, ci.qty, ci.item_note, ci.created_at,
       v.code, v.name_en, v.name_hi, v.name_te, v.name_hil, v.pcs_per_ctn, v.min_qty, v.qty_step,
       v.my_price, v.in_stock, v.thumb_url,
       round(v.my_price * ci.qty, 2) as line_total
from public.cart_items ci
join public.v_catalogue v on v.id = ci.product_id
where ci.customer_user_id = public.current_customer_user_id();
revoke all on public.v_cart from anon;
grant select on public.v_cart to authenticated;

create or replace function public.cart_set(p_product uuid, p_qty int, p_note text default null) returns int
language plpgsql security definer set search_path = public as $$
declare cu uuid := public.current_customer_user_id(); n int;
begin
  if cu is null or not exists(select 1 from public._me()) then raise exception 'account_not_active'; end if;
  if not exists(select 1 from public.v_catalogue where id = p_product) then raise exception 'item_unavailable'; end if;
  if p_qty <= 0 then
    delete from public.cart_items where customer_user_id = cu and product_id = p_product;
  else
    insert into public.cart_items(customer_user_id, product_id, qty, item_note) values (cu, p_product, p_qty, p_note)
    on conflict (customer_user_id, product_id) do update set qty = excluded.qty,
      item_note = coalesce(excluded.item_note, public.cart_items.item_note);
  end if;
  select count(*) into n from public.cart_items where customer_user_id = cu;
  return n;
end $$;
grant execute on function public.cart_set(uuid, int, text) to authenticated;

create or replace function public.cart_set_note(p_product uuid, p_note text) returns void
language sql security definer set search_path = public as $$
  update public.cart_items set item_note = nullif(trim(p_note), '')
  where customer_user_id = public.current_customer_user_id() and product_id = p_product;
$$;
grant execute on function public.cart_set_note(uuid, text) to authenticated;

-- Coupon check (used by cart summary and place_booking).
create or replace function public._coupon_discount(p_code text, p_subtotal numeric, p_customer uuid, p_type text)
returns numeric language plpgsql stable security definer set search_path = public as $$
declare c public.coupons; used int; total_used int;
begin
  if coalesce(trim(p_code), '') = '' then return 0; end if;
  if not coalesce((public.setting('coupons_enabled'))::text::boolean, false) then raise exception 'coupon_invalid'; end if;
  select * into c from public.coupons where upper(code) = upper(trim(p_code)) and is_active;
  if not found or (c.expires_at is not null and c.expires_at < now()) or (c.audience <> 'all' and c.audience <> p_type) then
    raise exception 'coupon_invalid';
  end if;
  if p_subtotal < c.min_order then raise exception 'coupon_min_order'; end if;
  select count(*) into used from public.bookings where customer_id = p_customer and upper(coupon_code) = upper(c.code) and status <> 'cancelled';
  select count(*) into total_used from public.bookings where upper(coupon_code) = upper(c.code) and status <> 'cancelled';
  if used >= c.per_customer_limit or (c.usage_limit is not null and total_used >= c.usage_limit) then raise exception 'coupon_used'; end if;
  return least(p_subtotal, round(case c.kind when 'flat' then c.value else p_subtotal * c.value / 100 end, 2));
end $$;
revoke execute on function public._coupon_discount(text, numeric, uuid, text) from public, anon, authenticated;

create or replace function public.cart_summary(p_coupon text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me record; sub numeric; saved numeric; items int; qty int; cpn numeric := 0; cpn_err text;
begin
  select * into me from public._me();
  if not found then raise exception 'account_not_active'; end if;
  select coalesce(sum(round(round(public._base_price(ci.product_id, me.ctype, me.price_category_id) * (1 - me.disc/100), 2) * ci.qty, 2)), 0),
         coalesce(sum(round((public._base_price(ci.product_id, me.ctype, me.price_category_id)
                       - round(public._base_price(ci.product_id, me.ctype, me.price_category_id) * (1 - me.disc/100), 2)) * ci.qty, 2)), 0),
         count(*), coalesce(sum(ci.qty), 0)
  into sub, saved, items, qty
  from public.cart_items ci join public.v_catalogue v on v.id = ci.product_id
  where ci.customer_user_id = me.customer_user_id;
  begin
    cpn := public._coupon_discount(p_coupon, sub, me.customer_id, me.ctype);
  exception when others then cpn := 0; cpn_err := sqlerrm;
  end;
  return jsonb_build_object('items', items, 'qty', qty, 'subtotal', sub, 'saved', saved,
    'coupon_discount', cpn, 'coupon_error', cpn_err, 'total', sub - cpn,
    'min_order_value', coalesce((public.setting('min_order_value'))::text::numeric, 0));
end $$;
grant execute on function public.cart_summary(text) to authenticated;

-- ---------------------------------------------------------------- place booking
create or replace function public.place_booking(p_note text default null, p_coupon text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
declare me record; bid uuid; bno int; sub numeric := 0; saved numeric := 0; cpn numeric := 0; it record; n int := 0;
        min_val numeric := coalesce((public.setting('min_order_value'))::text::numeric, 0);
        block_stock boolean := coalesce((public.setting('block_orders_above_stock'))::text::boolean, false);
        firm text;
begin
  select * into me from public._me();
  if not found then raise exception 'account_not_active'; end if;
  if (select count(*) from public.bookings where customer_id = me.customer_id and placed_at > now() - interval '1 minute') >= 10 then
    raise exception 'too_many_requests';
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
grant execute on function public.place_booking(text, text) to authenticated;

-- ---------------------------------------------------------------- bookings (customer view)
create or replace view public.v_my_bookings with (security_barrier = true) as
select b.id, b.booking_no, b.status, b.cart_note, b.subtotal, b.special_discount_amt, b.extra_discount_amt,
       b.extra_discount_note, b.coupon_code, b.coupon_discount_amt, b.total_amount, b.cancel_reason, b.placed_at,
       'L-CR-' || upper(coalesce(c.firm_name, c.owner_name)) || '(' || c.customer_code || ')' as customer_line,
       (select count(*) from public.booking_items i where i.booking_id = b.id)::int as item_count,
       (select i.name from public.booking_items i where i.booking_id = b.id order by i.created_at, i.code limit 1) as first_item,
       (select coalesce(pi.thumb_url, pi.url) from public.booking_items i join public.product_images pi on pi.product_id = i.product_id
         where i.booking_id = b.id order by i.created_at, pi.sort limit 1) as first_thumb
from public.bookings b join public.customers c on c.id = b.customer_id
where b.customer_id = public.current_customer_id();
revoke all on public.v_my_bookings from anon;
grant select on public.v_my_bookings to authenticated;

create or replace function public.booking_detail(p_id uuid) returns jsonb
language sql stable security definer set search_path = public as $$
  select to_jsonb(b) || jsonb_build_object(
    'items', (select coalesce(jsonb_agg(jsonb_build_object('id', i.id, 'product_id', i.product_id, 'code', i.code, 'name', i.name,
               'unit_price', i.unit_price, 'qty', i.qty_ordered, 'qty_dispatched', i.qty_dispatched, 'item_note', i.item_note,
               'line_total', i.line_total,
               'thumb_url', (select coalesce(pi.thumb_url, pi.url) from public.product_images pi where pi.product_id = i.product_id order by pi.sort limit 1))
             order by i.created_at, i.code), '[]'::jsonb) from public.booking_items i where i.booking_id = b.id),
    'timeline', (select coalesce(jsonb_agg(jsonb_build_object('status', l.status, 'at', l.at) order by l.at), '[]'::jsonb)
                 from public.booking_status_log l where l.booking_id = b.id),
    'dispatch', (select jsonb_build_object('transport', d.transport, 'vehicle_no', d.vehicle_no, 'lr_no', d.lr_no,
                   'sales_person', d.sales_person, 'remarks', d.remarks, 'document_url', d.document_url, 'dispatched_at', d.dispatched_at)
                 from public.dispatch_details d where d.booking_id = b.id),
    'challans', (select coalesce(jsonb_agg(jsonb_build_object('id', ch.id, 'challan_no', ch.challan_no, 'date', ch.date,
                   'pdf_url', ch.pdf_url, 'items', ch.items, 'total_qty', ch.total_qty, 'total_amount', ch.total_amount,
                   'discount_amt', ch.discount_amt, 'net_amount', ch.net_amount, 'transport', ch.transport,
                   'vehicle_no', ch.vehicle_no, 'lr_no', ch.lr_no, 'is_cancelled', ch.is_cancelled)), '[]'::jsonb)
                 from public.challans ch where b.id = any(ch.booking_ids) and ch.visible_to_customer),
    'customer', (select jsonb_build_object('firm_name', c.firm_name, 'owner_name', c.owner_name, 'phone', c.phone,
                   'address', c.address, 'city', c.city, 'gstin', c.gstin, 'customer_code', c.customer_code)
                 from public.customers c join public.bookings bb on bb.customer_id = c.id where bb.id = b.id))
  from public.v_my_bookings b where b.id = p_id
$$;
grant execute on function public.booking_detail(uuid) to authenticated;

create or replace function public.cancel_my_booking(p_id uuid, p_reason text default null) returns void
language plpgsql security definer set search_path = public as $$
declare b public.bookings;
begin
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
grant execute on function public.cancel_my_booking(uuid, text) to authenticated;

-- ---------------------------------------------------------------- pending items (customer view)
create or replace view public.v_my_pending with (security_barrier = true) as
select pi.id, pi.product_id, pi.pending_qty, pi.source_booking_id, pi.created_at,
       v.code, v.name_en, v.name_hi, v.name_te, v.name_hil, v.pcs_per_ctn, v.my_price, v.in_stock, v.thumb_url,
       v.min_qty, v.qty_step,
       (select b.booking_no from public.bookings b where b.id = pi.source_booking_id) as booking_no
from public.pending_items pi join public.v_catalogue v on v.id = pi.product_id
where pi.customer_id = public.current_customer_id() and pi.pending_qty > 0;
revoke all on public.v_my_pending from anon;
grant select on public.v_my_pending to authenticated;

create or replace function public.remove_my_pending(p_id uuid) returns void
language sql security definer set search_path = public as $$
  update public.pending_items set pending_qty = 0 where id = p_id and customer_id = public.current_customer_id();
$$;
grant execute on function public.remove_my_pending(uuid) to authenticated;

-- ---------------------------------------------------------------- stock alert ("Notify me")
create or replace function public.notify_me(p_product uuid) returns void
language plpgsql security definer set search_path = public as $$
declare cid uuid := public.current_customer_id();
begin
  if cid is null or not exists(select 1 from public.v_catalogue where id = p_product) then raise exception 'item_unavailable'; end if;
  insert into public.stock_alerts(customer_id, product_id) values (cid, p_product) on conflict do nothing;
end $$;
grant execute on function public.notify_me(uuid) to authenticated;

-- ---------------------------------------------------------------- notifications (customer view)
create or replace function public._my_notification_ids() returns table (id uuid)
language sql stable security definer set search_path = public as $$
  select n.id from public.notifications n, public._me() me
  where n.send_at <= now() and n.created_at >= (select c.created_at from public.customers c where c.id = me.customer_id) - interval '1 day'
    and (n.customer_id = me.customer_id
         or (n.customer_id is null and (n.audience = 'all' or n.audience = me.ctype
             or (n.audience = 'price_category' and me.ctype = 'wholesale' and me.price_category_id = any(n.audience_ids))
             or (n.audience = 'customers' and me.customer_id = any(n.audience_ids)))))
$$;
revoke execute on function public._my_notification_ids() from public, anon, authenticated;

create or replace function public.my_notifications(p_lang text default 'en', lim int default 30, off int default 0) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(x order by x.created_at desc), '[]'::jsonb) from (
    select n.id, n.type, n.created_at, n.image_url, n.link_type, n.link_value,
           public.tr(n.title_en, n.title_hi, n.title_te, n.title_hil, p_lang) as title,
           public.tr(n.body_en, n.body_hi, n.body_te, n.body_hil, p_lang) as body,
           exists(select 1 from public.notification_reads r where r.notification_id = n.id
                  and r.customer_user_id = public.current_customer_user_id()) as is_read
    from public.notifications n where n.id in (select id from public._my_notification_ids())
    order by n.created_at desc limit lim offset off) x
$$;
grant execute on function public.my_notifications(text, int, int) to authenticated;

create or replace function public.my_unread_count() returns int
language sql stable security definer set search_path = public as $$
  select count(*)::int from public._my_notification_ids() i
  where not exists(select 1 from public.notification_reads r where r.notification_id = i.id
                   and r.customer_user_id = public.current_customer_user_id())
$$;
grant execute on function public.my_unread_count() to authenticated;

create or replace function public.mark_notifications_read(p_ids uuid[] default null) returns void
language sql security definer set search_path = public as $$
  insert into public.notification_reads(notification_id, customer_user_id)
  select i.id, public.current_customer_user_id() from public._my_notification_ids() i
  where p_ids is null or i.id = any(p_ids)
  on conflict do nothing;
  update public.notifications set opened_count = opened_count + 1 where p_ids is not null and id = any(p_ids);
$$;
grant execute on function public.mark_notifications_read(uuid[]) to authenticated;

-- grant home_feed after my_unread_count exists
grant execute on function public.home_feed(text, boolean) to authenticated;

-- ---------------------------------------------------------------- profile & account
create or replace function public.update_my_settings(p_language text default null, p_photo_url text default null,
  p_offers_push boolean default null) returns void
language plpgsql security definer set search_path = public as $$
declare cid uuid := public.current_customer_id();
begin
  if cid is null then raise exception 'not_found'; end if;
  update public.customers set
    language = coalesce(p_language, language),
    photo_url = coalesce(p_photo_url, photo_url),
    offers_push = coalesce(p_offers_push, offers_push)
  where id = cid;
end $$;
grant execute on function public.update_my_settings(text, text, boolean) to authenticated;

create or replace function public.request_profile_change(p_changes jsonb) returns void
language plpgsql security definer set search_path = public as $$
declare cid uuid := public.current_customer_id(); clean jsonb;
begin
  if cid is null then raise exception 'not_found'; end if;
  select coalesce(jsonb_object_agg(key, value), '{}'::jsonb) into clean from jsonb_each(p_changes)
  where key in ('firm_name','owner_name','phone','alt_phone','gstin','address','city','state','pincode','email');
  if clean = '{}'::jsonb then return; end if;
  update public.profile_change_requests set status = 'rejected', processed_at = now() where customer_id = cid and status = 'pending';
  insert into public.profile_change_requests(customer_id, changes) values (cid, clean);
  perform public.add_admin_alert('profile_change', 'Profile change request', '/requests?tab=changes');
end $$;
grant execute on function public.request_profile_change(jsonb) to authenticated;

-- A retail customer asks to become a wholesaler: stays retail until approved.
create or replace function public.apply_wholesale(p_firm text, p_gstin text, p_address text, p_shop_photo text default null) returns void
language plpgsql security definer set search_path = public as $$
declare cid uuid := public.current_customer_id();
begin
  if cid is null then raise exception 'not_found'; end if;
  if coalesce(trim(p_firm), '') = '' or coalesce(trim(p_address), '') = '' then raise exception 'firm_and_address_required'; end if;
  update public.customers set requested_type = 'wholesale', firm_name = trim(p_firm), gstin = nullif(upper(trim(p_gstin)), ''),
    address = trim(p_address), shop_photo_url = coalesce(p_shop_photo, shop_photo_url)
  where id = cid and type = 'retail';
  perform public.add_admin_alert('new_request', 'Retail customer applied as wholesaler', '/requests');
end $$;
grant execute on function public.apply_wholesale(text, text, text, text) to authenticated;

create or replace function public.request_account_deletion() returns void
language plpgsql security definer set search_path = public as $$
declare cid uuid := public.current_customer_id(); em text;
begin
  if cid is null then raise exception 'not_found'; end if;
  select email into em from public.customers where id = cid;
  if not exists(select 1 from public.deletion_requests where customer_id = cid and processed_at is null) then
    insert into public.deletion_requests(customer_id, email, source) values (cid, em, 'app');
    perform public.add_admin_alert('deletion_request', 'Account deletion request', '/settings/deletion');
  end if;
  delete from public.device_tokens where auth_user_id = auth.uid();
end $$;
grant execute on function public.request_account_deletion() to authenticated;

create or replace function public.register_device(p_token text, p_platform text, p_app_version text, p_device_model text default null) returns void
language plpgsql security definer set search_path = public as $$
begin
  insert into public.device_tokens(auth_user_id, fcm_token, platform, app_version)
  values (auth.uid(), p_token, p_platform, p_app_version)
  on conflict (fcm_token) do update set auth_user_id = excluded.auth_user_id, platform = excluded.platform,
    app_version = excluded.app_version, updated_at = now();
  update public.customers set last_app_version = p_app_version, device_model = coalesce(p_device_model, device_model)
  where id = public.current_customer_id();
end $$;
grant execute on function public.register_device(text, text, text, text) to authenticated;

create or replace function public.unregister_device(p_token text) returns void
language sql security definer set search_path = public as $$
  delete from public.device_tokens where fcm_token = p_token and auth_user_id = auth.uid();
$$;
grant execute on function public.unregister_device(text) to authenticated;

create or replace function public.touch_login(p_app_version text default null, p_device_model text default null) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  update public.customers set last_login_at = now(),
    last_app_version = coalesce(p_app_version, last_app_version), device_model = coalesce(p_device_model, device_model)
  where id = public.current_customer_id();
  return public.my_profile();
end $$;
grant execute on function public.touch_login(text, text) to authenticated;

-- ---------------------------------------------------------------- help
create or replace function public.create_ticket(p_subject text, p_message text) returns uuid
language plpgsql security definer set search_path = public as $$
declare cid uuid := public.current_customer_id(); tid uuid;
begin
  if cid is null then raise exception 'not_found'; end if;
  insert into public.support_tickets(customer_id, subject, message) values (cid, trim(p_subject), trim(p_message)) returning id into tid;
  perform public.add_admin_alert('help_request', 'New help request: ' || left(trim(p_subject), 60), '/help');
  return tid;
end $$;
grant execute on function public.create_ticket(text, text) to authenticated;

-- ---------------------------------------------------------------- my user list (dealer staff)
create or replace function public.my_staff() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', cu.id, 'name', cu.name, 'phone', cu.phone, 'email', cu.email,
    'role', cu.role, 'is_active', cu.is_active) order by cu.role, cu.created_at), '[]'::jsonb)
  from public.customer_users cu where cu.customer_id = public.current_customer_id()
$$;
grant execute on function public.my_staff() to authenticated;

create or replace function public.set_staff_active(p_id uuid, p_active boolean) returns void
language plpgsql security definer set search_path = public as $$
begin
  if not exists(select 1 from public.customer_users where auth_user_id = auth.uid() and role = 'owner' and is_active) then
    raise exception 'not_allowed';
  end if;
  update public.customer_users set is_active = p_active
  where id = p_id and role = 'staff' and customer_id = public.current_customer_id();
end $$;
grant execute on function public.set_staff_active(uuid, boolean) to authenticated;
