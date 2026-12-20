-- 0002 Catalogue: product categories (everyone sees) and price categories (admin only).
-- "product category" = categories / subcategories ; "price category" = price_categories.

create table public.categories (
  id uuid primary key default gen_random_uuid(),
  name_en text not null, name_hi text, name_te text, name_hil text,
  icon_url text,
  sort int not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.subcategories (
  id uuid primary key default gen_random_uuid(),
  category_id uuid not null references public.categories(id),
  parent_id uuid references public.subcategories(id),
  name_en text not null, name_hi text, name_te text, name_hil text,
  image_url text,
  sort int not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index subcategories_cat on public.subcategories (category_id, sort);
create index subcategories_parent on public.subcategories (parent_id);

create table public.price_categories (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  note text,
  color text,
  sort int not null default 0,
  is_default boolean not null default false,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.products (
  id uuid primary key default gen_random_uuid(),
  code text not null,
  name_en text not null, name_hi text, name_te text, name_hil text,
  subcategory_id uuid not null references public.subcategories(id),
  kind text not null default 'machine' check (kind in ('machine','spare','accessory')),
  brand text,
  pcs_per_ctn int check (pcs_per_ctn is null or pcs_per_ctn > 0),
  retail_price numeric(12,2) not null check (retail_price > 0),
  mrp numeric(12,2),
  specs_en text, specs_hi text, specs_te text, specs_hil text,
  warranty_months int,
  stock_qty int not null default 0 check (stock_qty >= 0),
  low_stock_at int not null default 5,
  show_to_retail boolean not null default true,
  show_to_wholesale boolean not null default true,
  min_wholesale_qty int not null default 1 check (min_wholesale_qty >= 1),
  is_active boolean not null default true,
  search_tsv tsvector generated always as (
    to_tsvector('simple', coalesce(code,'') || ' ' || coalesce(name_en,'') || ' ' || coalesce(brand,'') || ' ' ||
                coalesce(name_hil,'') || ' ' || coalesce(name_hi,'') || ' ' || coalesce(name_te,''))
  ) stored,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index products_code_uq on public.products (lower(code));
create index products_code_trgm on public.products using gin (lower(code) gin_trgm_ops);
create index products_name_trgm on public.products using gin (lower(name_en) gin_trgm_ops);
create index products_tsv on public.products using gin (search_tsv);
create index products_sub on public.products (subcategory_id) where is_active;
create index products_created on public.products (created_at desc) where is_active;

create table public.product_prices (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  price_category_id uuid not null references public.price_categories(id) on delete cascade,
  price numeric(12,2) not null check (price > 0),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (product_id, price_category_id)
);

create table public.product_images (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  url text not null,
  thumb_url text,
  sort int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index product_images_p on public.product_images (product_id, sort);

create table public.product_spares (
  id uuid primary key default gen_random_uuid(),
  machine_id uuid not null references public.products(id) on delete cascade,
  spare_id uuid not null references public.products(id) on delete cascade,
  sort int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (machine_id, spare_id),
  check (machine_id <> spare_id)
);
create index product_spares_spare on public.product_spares (spare_id);

create table public.catalogues (
  id uuid primary key default gen_random_uuid(),
  title_en text not null, title_hi text, title_te text, title_hil text,
  pdf_url text not null,
  cover_url text,
  sort int not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

do $$ declare t text; begin
  foreach t in array array['categories','subcategories','price_categories','products','product_prices',
                           'product_images','product_spares','catalogues'] loop
    execute format('create trigger t_%1$s_upd before update on public.%1$s for each row execute function public.set_updated_at()', t);
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;

-- Audit every admin change to prices and products.
create trigger t_products_audit after insert or update or delete on public.products for each row execute function public.audit_trigger();
create trigger t_product_prices_audit after insert or update or delete on public.product_prices for each row execute function public.audit_trigger();
create trigger t_price_categories_audit after insert or update or delete on public.price_categories for each row execute function public.audit_trigger();

-- New price category -> a price row for every product, pre-filled from retail price (nothing is empty).
create or replace function public.prefill_new_price_category() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  -- one audit row for the new price category is enough; skip the hundreds of pre-filled price rows
  perform set_config('ameen.skip_audit', 'on', true);
  insert into public.product_prices(product_id, price_category_id, price)
  select p.id, new.id, p.retail_price from public.products p
  on conflict do nothing;
  perform set_config('ameen.skip_audit', 'off', true);
  return new;
end $$;
create trigger t_price_categories_prefill after insert on public.price_categories
for each row execute function public.prefill_new_price_category();

-- New product -> price rows for every price category, pre-filled from retail (admin form overwrites them).
create or replace function public.prefill_new_product_prices() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  insert into public.product_prices(product_id, price_category_id, price)
  select new.id, pc.id, new.retail_price from public.price_categories pc
  on conflict do nothing;
  return new;
end $$;
create trigger t_products_prefill after insert on public.products
for each row execute function public.prefill_new_product_prices();

-- Stock may only change through stock_movements (see 0004). Block direct edits.
create or replace function public.guard_stock_qty() returns trigger
language plpgsql as $$
begin
  if new.stock_qty is distinct from old.stock_qty and coalesce(current_setting('ameen.stock_write', true), '') <> 'on' then
    raise exception 'stock_qty_changes_only_through_stock_movements';
  end if;
  return new;
end $$;
create trigger t_products_stock_guard before update of stock_qty on public.products
for each row execute function public.guard_stock_qty();

-- ---------------------------------------------------------------- RLS
-- Product categories, images, spares links, catalogues: readable by signed-in users (no prices in them).
create policy categories_read on public.categories for select to authenticated using (is_active or public.is_admin());
create policy subcategories_read on public.subcategories for select to authenticated using (is_active or public.is_admin());
create policy catalogues_read on public.catalogues for select to authenticated using (is_active or public.is_admin());
create policy product_images_read on public.product_images for select to authenticated using (true);
create policy product_spares_read on public.product_spares for select to authenticated using (true);

create policy categories_write on public.categories for all using (public.is_manager()) with check (public.is_manager());
create policy subcategories_write on public.subcategories for all using (public.is_manager()) with check (public.is_manager());
create policy catalogues_write on public.catalogues for all using (public.is_manager()) with check (public.is_manager());
create policy product_images_write on public.product_images for all using (public.is_manager()) with check (public.is_manager());
create policy product_spares_write on public.product_spares for all using (public.is_manager()) with check (public.is_manager());

-- products, product_prices, price_categories: admins only. Customers use v_catalogue / RPCs (0005).
create policy products_admin_read on public.products for select using (public.is_admin());
create policy products_admin_write on public.products for all using (public.is_manager()) with check (public.is_manager());
create policy product_prices_admin_read on public.product_prices for select using (public.is_admin());
create policy product_prices_admin_write on public.product_prices for all using (public.is_manager()) with check (public.is_manager());
create policy price_categories_admin_read on public.price_categories for select using (public.is_admin());
create policy price_categories_admin_write on public.price_categories for all using (public.is_manager()) with check (public.is_manager());

-- Belt and braces: the app's roles never get table privileges on the price tables.
revoke all on public.product_prices, public.price_categories from anon;
revoke all on public.products from anon;
