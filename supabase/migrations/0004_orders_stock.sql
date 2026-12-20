-- 0004 Cart, bookings, dispatch, challans, pending items, stock movements, stock alerts.

create table public.cart_items (
  id uuid primary key default gen_random_uuid(),
  customer_user_id uuid not null references public.customer_users(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete cascade,
  qty int not null check (qty > 0),
  item_note text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (customer_user_id, product_id)
);

create sequence public.booking_no_seq start 5001;

create table public.bookings (
  id uuid primary key default gen_random_uuid(),
  booking_no int not null unique default nextval('public.booking_no_seq'),
  customer_id uuid not null references public.customers(id),
  placed_by uuid references public.customer_users(id),
  status text not null default 'pending'
    check (status in ('pending','confirmed','packed','dispatched','completed','cancelled')),
  cart_note text,
  subtotal numeric(12,2) not null default 0,             -- at the customer's (already reduced) prices
  special_discount_pct numeric(5,2) not null default 0,
  special_discount_amt numeric(12,2) not null default 0, -- saving already inside subtotal (information only)
  extra_discount_amt numeric(12,2) not null default 0,   -- one-time discount by admin
  extra_discount_note text,
  coupon_code text,
  coupon_discount_amt numeric(12,2) not null default 0,
  total_amount numeric(12,2) not null default 0,
  price_basis text,                                      -- 'retail' or price category id. Admin only.
  cancel_reason text,
  cancelled_by text check (cancelled_by in ('customer','admin')),
  placed_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (total_amount >= 0)
);
create index bookings_customer on public.bookings (customer_id, placed_at desc);
create index bookings_status on public.bookings (status, placed_at desc);
create index bookings_placed on public.bookings (placed_at desc);

create table public.booking_items (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null references public.bookings(id) on delete cascade,
  product_id uuid not null references public.products(id),
  code text not null,
  name text not null,
  category_id uuid references public.categories(id),
  unit_price numeric(12,2) not null,
  base_price numeric(12,2) not null,           -- before special discount (admin reports)
  qty_ordered int not null check (qty_ordered > 0),
  qty_dispatched int not null default 0,
  item_note text,
  line_total numeric(12,2) not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index booking_items_b on public.booking_items (booking_id);
create index booking_items_p on public.booking_items (product_id, created_at);

create table public.booking_status_log (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null references public.bookings(id) on delete cascade,
  status text not null,
  by_admin_id uuid references public.admins(id),
  at timestamptz not null default now(),
  remark text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index booking_status_log_b on public.booking_status_log (booking_id, at);

create table public.dispatch_details (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null unique references public.bookings(id) on delete cascade,
  transport text, vehicle_no text, lr_no text, sales_person text, remarks text,
  document_url text,
  dispatched_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.challan_counters (
  fy int primary key,           -- 2026 means FY 2026-27 (1 April 2026 – 31 March 2027)
  last_no int not null default 0
);

create table public.challans (
  id uuid primary key default gen_random_uuid(),
  challan_no text not null unique,
  customer_id uuid not null references public.customers(id),
  booking_ids uuid[] not null default '{}',
  date date not null default current_date,
  items jsonb not null,          -- [{code,name,qty,rate,amount}]
  total_qty int not null default 0,
  total_amount numeric(12,2) not null default 0,
  discount_amt numeric(12,2) not null default 0,
  net_amount numeric(12,2) not null default 0,
  transport text, vehicle_no text, lr_no text, notes text,
  pdf_url text,
  visible_to_customer boolean not null default false,
  is_cancelled boolean not null default false,
  by_admin_id uuid references public.admins(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index challans_customer on public.challans (customer_id, date desc);

create table public.pending_items (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.customers(id),
  product_id uuid not null references public.products(id),
  pending_qty int not null check (pending_qty >= 0),
  source_booking_id uuid references public.bookings(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index pending_items_c on public.pending_items (customer_id) where pending_qty > 0;
create index pending_items_p on public.pending_items (product_id) where pending_qty > 0;

create table public.stock_movements (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id),
  qty int not null check (qty <> 0),
  stock_before int not null,
  stock_after int not null check (stock_after >= 0),
  reason text not null check (reason in ('purchase','sale','return','damage','correction')),
  bill_no text, supplier text, note text,
  booking_id uuid references public.bookings(id),
  by_admin_id uuid references public.admins(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index stock_movements_p on public.stock_movements (product_id, created_at desc);

create table public.stock_alerts (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.customers(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete cascade,
  notified_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index stock_alerts_open on public.stock_alerts (customer_id, product_id) where notified_at is null;

do $$ declare t text; begin
  foreach t in array array['cart_items','bookings','booking_items','booking_status_log','dispatch_details',
                           'challans','pending_items','stock_movements','stock_alerts'] loop
    execute format('create trigger t_%1$s_upd before update on public.%1$s for each row execute function public.set_updated_at()', t);
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;
alter table public.challan_counters enable row level security;
create trigger t_bookings_audit after update on public.bookings for each row execute function public.audit_trigger();
create trigger t_challans_audit after insert or update on public.challans for each row execute function public.audit_trigger();

-- ---------------------------------------------------------------- RLS
-- Cart: each app user manages their own rows. Prices never live here.
create policy cart_own on public.cart_items for all
  using (customer_user_id = public.current_customer_user_id())
  with check (customer_user_id = public.current_customer_user_id());
create policy cart_admin_read on public.cart_items for select using (public.is_admin());

-- Orders & stock tables: admins only. Customers read through the v_my_* views (0006),
-- which leave out admin-only columns such as price_basis.
create policy bookings_admin on public.bookings for all using (public.is_admin()) with check (public.is_admin());
create policy booking_items_admin on public.booking_items for all using (public.is_admin()) with check (public.is_admin());
create policy booking_status_log_admin on public.booking_status_log for all using (public.is_admin()) with check (public.is_admin());
create policy dispatch_details_admin on public.dispatch_details for all using (public.is_admin()) with check (public.is_admin());
create policy challans_admin on public.challans for all using (public.is_admin()) with check (public.is_admin());
create policy pending_items_admin on public.pending_items for all using (public.is_admin()) with check (public.is_admin());
create policy stock_movements_admin_read on public.stock_movements for select using (public.is_admin());
create policy stock_alerts_admin on public.stock_alerts for select using (public.is_admin());
create policy stock_alerts_own on public.stock_alerts for select using (customer_id = public.current_customer_id());
