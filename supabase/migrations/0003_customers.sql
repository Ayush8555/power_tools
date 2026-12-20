-- 0003 Customers, sub-users, sign-up, approval helpers.

create sequence public.customer_code_seq start 1001;

create table public.customers (
  id uuid primary key default gen_random_uuid(),
  customer_code int not null unique default nextval('public.customer_code_seq'),
  type text not null default 'retail' check (type in ('retail','wholesale')),
  requested_type text check (requested_type in ('retail','wholesale')),
  price_category_id uuid references public.price_categories(id),
  firm_name text,
  owner_name text not null,
  email text,
  phone text,
  alt_phone text,
  gstin text,
  address text,
  city text,
  state text,
  pincode text,
  photo_url text,
  shop_photo_url text,
  greeting text not null default 'auto' check (greeting in ('auto','namaste','salam')),
  special_discount_pct numeric(5,2) not null default 0 check (special_discount_pct between 0 and 50),
  credit_limit numeric(12,2) not null default 0,
  credit_used numeric(12,2) not null default 0,
  status text not null default 'pending_approval'
    check (status in ('pending_approval','active','rejected','blocked','deleted')),
  reject_reason text,
  approved_by uuid references public.admins(id),
  approved_at timestamptz,
  language text not null default 'en' check (language in ('en','hi','te','hi-Latn')),
  offers_push boolean not null default true,
  last_login_at timestamptz,
  last_app_version text,
  device_model text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  -- a wholesaler who is active must have a price category
  constraint wholesale_needs_price_category check (not (type = 'wholesale' and status = 'active' and price_category_id is null))
);
create index customers_status on public.customers (status);
create index customers_pc on public.customers (price_category_id);
create index customers_phone on public.customers (phone);
create index customers_name_trgm on public.customers using gin (lower(coalesce(firm_name,'') || ' ' || owner_name) gin_trgm_ops);

create table public.customer_users (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.customers(id) on delete cascade,
  auth_user_id uuid unique references auth.users(id) on delete set null,
  name text not null,
  phone text,
  email text,
  role text not null default 'owner' check (role in ('owner','staff')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index customer_users_c on public.customer_users (customer_id);

create table public.customer_notes (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.customers(id) on delete cascade,
  note text not null,
  by_admin_id uuid references public.admins(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Profile edits from the app go to the admin as a request (except photo and language).
create table public.profile_change_requests (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.customers(id) on delete cascade,
  changes jsonb not null,
  status text not null default 'pending' check (status in ('pending','applied','rejected')),
  processed_by uuid references public.admins(id),
  processed_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

do $$ declare t text; begin
  foreach t in array array['customers','customer_users','customer_notes','profile_change_requests'] loop
    execute format('create trigger t_%1$s_upd before update on public.%1$s for each row execute function public.set_updated_at()', t);
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;
create trigger t_customers_audit after insert or update or delete on public.customers for each row execute function public.audit_trigger();

-- ---------------------------------------------------------------- who is calling
create or replace function public.current_customer_user_id() returns uuid
language sql stable security definer set search_path = public as $$
  select cu.id from public.customer_users cu
  where cu.auth_user_id = auth.uid() and cu.is_active
$$;

-- The customer the caller belongs to (any status).
create or replace function public.current_customer_id() returns uuid
language sql stable security definer set search_path = public as $$
  select cu.customer_id from public.customer_users cu
  where cu.auth_user_id = auth.uid() and cu.is_active
$$;

-- Pricing context of the caller, only when the account is active. Never exposed to the app.
create or replace function public._me()
returns table (customer_id uuid, customer_user_id uuid, ctype text, price_category_id uuid, disc numeric, lang text)
language sql stable security definer set search_path = public as $$
  select c.id, cu.id, c.type, c.price_category_id, c.special_discount_pct, c.language
  from public.customer_users cu join public.customers c on c.id = cu.customer_id
  where cu.auth_user_id = auth.uid() and cu.is_active and c.status = 'active'
$$;
revoke execute on function public._me() from public, anon, authenticated;

-- Same context as a view, for use inside other views (views read tables with the owner's rights,
-- but call functions with the caller's rights, so views must not call _me()). Not readable by the app.
create or replace view public._v_me with (security_barrier = true) as
  select c.id as customer_id, cu.id as customer_user_id, c.type as ctype, c.price_category_id,
         c.special_discount_pct as disc, c.language as lang
  from public.customer_users cu join public.customers c on c.id = cu.customer_id
  where cu.auth_user_id = auth.uid() and cu.is_active and c.status = 'active';
revoke all on public._v_me from public, anon, authenticated;

-- ---------------------------------------------------------------- RLS
-- Customers never read their row directly (it holds price_category_id); they use my_profile().
create policy customers_admin_read on public.customers for select using (public.is_admin());
create policy customers_admin_write on public.customers for all using (public.is_manager()) with check (public.is_manager());
create policy customer_users_self on public.customer_users for select
  using (auth_user_id = auth.uid() or customer_id = public.current_customer_id() or public.is_admin());
create policy customer_users_admin on public.customer_users for all using (public.is_manager()) with check (public.is_manager());
create policy customer_notes_admin on public.customer_notes for all using (public.is_manager()) with check (public.is_manager());
create policy pcr_admin on public.profile_change_requests for all using (public.is_manager()) with check (public.is_manager());
create policy pcr_self_read on public.profile_change_requests for select using (customer_id = public.current_customer_id());

-- ---------------------------------------------------------------- sign-up
-- The app signs up with supabase.auth.signUp(email, password, data: {...}); the email OTP confirms it.
-- metadata: kind (retail|wholesale), owner_name, phone, city, pincode, firm_name, gstin, address,
--           shop_photo_url, language. Admin invites carry {"is_admin": true}; staff invites {"staff_of": "<customer uuid>"}.
create or replace function public.handle_new_auth_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb); cid uuid; k text;
begin
  if coalesce((m->>'is_admin')::boolean, false) then
    return new;
  end if;
  if m ? 'staff_of' then
    insert into public.customer_users(customer_id, auth_user_id, name, phone, email, role)
    values ((m->>'staff_of')::uuid, new.id, coalesce(m->>'name', split_part(new.email,'@',1)), m->>'phone', new.email, 'staff');
    return new;
  end if;
  k := case when m->>'kind' = 'wholesale' then 'wholesale' else 'retail' end;
  insert into public.customers(type, requested_type, firm_name, owner_name, email, phone, city, state, pincode,
                               gstin, address, shop_photo_url, language, status)
  values (k, k, nullif(m->>'firm_name',''), coalesce(nullif(m->>'owner_name',''), split_part(new.email,'@',1)),
          new.email, m->>'phone', m->>'city', m->>'state', m->>'pincode', nullif(upper(m->>'gstin'),''),
          m->>'address', m->>'shop_photo_url', coalesce(nullif(m->>'language',''),'en'),
          -- Retail goes live at once (business rule 8.1). Wholesale always waits for the admin.
          case when k = 'retail' then 'active' else 'pending_approval' end)
  returning id into cid;
  insert into public.customer_users(customer_id, auth_user_id, name, phone, email, role)
  values (cid, new.id, coalesce(nullif(m->>'owner_name',''), split_part(new.email,'@',1)), m->>'phone', new.email, 'owner');
  return new;
end $$;

create trigger on_auth_user_created after insert on auth.users
for each row execute function public.handle_new_auth_user();

-- Which greeting to use when greeting = 'auto': a light guess from common Muslim names.
create or replace function public.guess_greeting(n text) returns text
language sql immutable as $$
  select case when lower(coalesce(n,'')) ~ '(^|\s)(mohammed|mohammad|muhammad|mohd|md|ahmed|ahmad|abdul|abdullah|syed|sayyed|shaikh|sheikh|khan|ali|hussain|husain|hasan|hassan|imran|irfan|faizan|faiz|farhan|rizwan|salman|sameer|shoaib|aamir|amir|arif|asif|azhar|bilal|danish|faisal|hamid|haris|ibrahim|ismail|javed|junaid|kareem|karim|mustafa|nadeem|naveed|owais|rashid|rehan|sadiq|saif|shahid|shakeel|tariq|usman|wasim|yusuf|zaheer|zubair|ameen|amin|fatima|ayesha|zainab|nasreen|qureshi|ansari|siddiqui|pathan|mirza|baig|sultan|nawaz|iqbal|anwar)(\s|$)'
              then 'salam' else 'namaste' end
$$;

