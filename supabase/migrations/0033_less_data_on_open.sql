-- 0033 Less data on every app open (slow internet).
-- Home and the app's start-up check carried the whole privacy policy, terms and "about us" texts in every language
-- (~45 KB of the ~50 KB settings) on every open, though only the policy pages show them. On a slow phone line that
-- was most of the wait. public_settings(false) leaves those three texts out; public_settings() with no argument still
-- returns everything, so the panel, the website pages and installed apps keep working unchanged.
-- The catalogue's category pictures move from 600 px PNG (~25 KB each) to 300 px WebP (~5 KB): the four on Home
-- alone were ~110 KB, about 4 seconds on a 2G line. Only pictures still pointing at the original files change.

drop function if exists public.public_settings();
create function public.public_settings(p_full boolean default true) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_object_agg(key, value), '{}'::jsonb) from public.settings
  where key in ('shop_name','logo_url','address','gstin','support_phone','support_whatsapp',
                'min_order_value','min_app_version','maintenance_message','coupons_enabled','catalogue_margin_pct',
                'show_mrp_to_retail')
     or (p_full and key in ('privacy_policy','terms','about_us'))
$$;
grant execute on function public.public_settings(boolean) to anon, authenticated, service_role;

-- Home: the same settings minus the long texts (the app reads only short keys from Home).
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
    'settings', public.public_settings(false),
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

update public.categories set icon_url = regexp_replace(icon_url, '\.png$', '.webp')
  where icon_url ~ '^seed/[a-z0-9-]+\.png$';
update public.subcategories set image_url = regexp_replace(image_url, '\.png$', '.webp')
  where image_url ~ '^seed/[a-z0-9-]+\.png$';
