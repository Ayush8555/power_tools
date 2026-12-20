-- 0001 Foundation: extensions, shared helpers, admins, settings, audit log.
-- Every table: id uuid pk, created_at, updated_at. Money numeric(12,2) in ₹.
-- Text customers see has _en/_hi/_te/_hil columns; empty ones fall back to _en.

create extension if not exists pg_trgm;
create extension if not exists unaccent;

-- ---------------------------------------------------------------- helpers
create or replace function public.set_updated_at() returns trigger
language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;

-- Pick the text for a language, falling back to English (never an empty string).
create or replace function public.tr(en text, hi text, te text, hil text, lang text)
returns text language sql immutable as $$
  select coalesce(
    nullif(case lang when 'hi' then hi when 'te' then te when 'hi_Latn' then hil when 'hi-Latn' then hil else en end, ''),
    en, '')
$$;

-- Replace {name} style placeholders from a json object.
create or replace function public.fill(tpl text, params jsonb) returns text
language plpgsql immutable as $$
declare k text; v text; out text := tpl;
begin
  if tpl is null then return null; end if;
  for k, v in select key, value from jsonb_each_text(coalesce(params, '{}'::jsonb)) loop
    out := replace(out, '{' || k || '}', coalesce(v, ''));
  end loop;
  return out;
end $$;

-- Indian money grouping: 123456.5 -> 1,23,456.50 ; whole numbers stay whole.
create or replace function public.inr(n numeric) returns text
language plpgsql immutable as $$
declare
  neg boolean := n < 0;
  whole bigint := trunc(abs(coalesce(n, 0)));
  frac int := round((abs(coalesce(n, 0)) - trunc(abs(coalesce(n, 0)))) * 100);
  s text := whole::text; head text; tail text; res text;
begin
  if frac = 100 then whole := whole + 1; frac := 0; s := whole::text; end if;
  if length(s) > 3 then
    tail := right(s, 3); head := left(s, length(s) - 3);
    res := '';
    while length(head) > 2 loop
      res := ',' || right(head, 2) || res;
      head := left(head, length(head) - 2);
    end loop;
    s := head || res || ',' || tail;
  end if;
  if frac > 0 then s := s || '.' || lpad(frac::text, 2, '0'); end if;
  return (case when neg then '-' else '' end) || '₹' || s;
end $$;

-- ---------------------------------------------------------------- admins
create table public.admins (
  id uuid primary key default gen_random_uuid(),
  auth_user_id uuid not null unique references auth.users(id) on delete cascade,
  name text not null,
  email text,
  role text not null default 'manager' check (role in ('owner','manager','dispatch')),
  language text not null default 'en' check (language in ('en','hi','te','hi-Latn')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create trigger t_admins_upd before update on public.admins for each row execute function public.set_updated_at();

create or replace function public.admin_role() returns text
language sql stable security definer set search_path = public as $$
  select role from public.admins where auth_user_id = auth.uid() and is_active
$$;

create or replace function public.is_admin() returns boolean
language sql stable security definer set search_path = public as $$
  select exists(select 1 from public.admins where auth_user_id = auth.uid() and is_active)
$$;

-- Owner + Manager: full catalogue/customer access. Dispatch: orders, challans, stock add.
create or replace function public.is_manager() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.admin_role() in ('owner','manager'), false)
$$;

create or replace function public.is_owner() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(public.admin_role() = 'owner', false)
$$;

create or replace function public.current_admin_id() returns uuid
language sql stable security definer set search_path = public as $$
  select id from public.admins where auth_user_id = auth.uid() and is_active
$$;

create or replace function public.assert_admin(need text default 'any') returns uuid
language plpgsql stable security definer set search_path = public as $$
declare r text := public.admin_role(); aid uuid := public.current_admin_id();
begin
  if r is null then raise exception 'not_allowed' using errcode = '42501'; end if;
  if need = 'manager' and r not in ('owner','manager') then raise exception 'not_allowed' using errcode = '42501'; end if;
  if need = 'owner' and r <> 'owner' then raise exception 'not_allowed' using errcode = '42501'; end if;
  return aid;
end $$;

alter table public.admins enable row level security;
create policy admins_read on public.admins for select using (public.is_admin());
create policy admins_owner_write on public.admins for all using (public.is_owner()) with check (public.is_owner());
-- every admin may change their own language
create policy admins_self_update on public.admins for update using (auth_user_id = auth.uid()) with check (auth_user_id = auth.uid());

-- ---------------------------------------------------------------- settings
create table public.settings (
  key text primary key,
  value jsonb not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create trigger t_settings_upd before update on public.settings for each row execute function public.set_updated_at();
alter table public.settings enable row level security;
-- Customers read only the public keys through public_settings(); admins read all.
create policy settings_admin_read on public.settings for select using (public.is_admin());
create policy settings_owner_write on public.settings for all using (public.is_owner()) with check (public.is_owner());

create or replace function public.setting(k text) returns jsonb
language sql stable security definer set search_path = public as $$
  select value from public.settings where key = k
$$;
revoke execute on function public.setting(text) from public, anon, authenticated;

-- Keys safe to show in the app (no margins, no internal rules beyond what the app needs).
create or replace function public.public_settings() returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_object_agg(key, value), '{}'::jsonb) from public.settings
  where key in ('shop_name','logo_url','address','gstin','support_phone','support_whatsapp',
                'privacy_policy','terms','about_us','min_order_value','min_app_version',
                'maintenance_message','coupons_enabled','catalogue_margin_pct','show_mrp_to_retail')
$$;
grant execute on function public.public_settings() to anon, authenticated;

-- ---------------------------------------------------------------- audit log
create table public.audit_log (
  id uuid primary key default gen_random_uuid(),
  admin_id uuid references public.admins(id),
  action text not null,
  "table" text,
  row_id uuid,
  before jsonb,
  after jsonb,
  at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index audit_log_at on public.audit_log (at desc);
create index audit_log_row on public.audit_log (row_id);
alter table public.audit_log enable row level security;
create policy audit_admin_read on public.audit_log for select using (public.is_manager());

-- Generic trigger: logs every admin change on the tables it is attached to.
create or replace function public.audit_trigger() returns trigger
language plpgsql security definer set search_path = public as $$
declare aid uuid := public.current_admin_id(); rid uuid; b jsonb; a jsonb;
begin
  if aid is null then return coalesce(new, old); end if;   -- customer/system actions are not admin changes
  if coalesce(current_setting('ameen.skip_audit', true), '') = 'on' then return coalesce(new, old); end if;
  if tg_op = 'DELETE' then rid := old.id; b := to_jsonb(old);
  elsif tg_op = 'INSERT' then rid := new.id; a := to_jsonb(new);
  else
    rid := new.id; b := to_jsonb(old); a := to_jsonb(new);
    if (b - 'updated_at') = (a - 'updated_at') then return new; end if;
  end if;
  insert into public.audit_log(admin_id, action, "table", row_id, before, after)
  values (aid, lower(tg_op), tg_table_name, rid, b, a);
  return coalesce(new, old);
end $$;

create or replace function public.log_action(p_action text, p_table text, p_row uuid, p_after jsonb default null)
returns void language sql security definer set search_path = public as $$
  insert into public.audit_log(admin_id, action, "table", row_id, after)
  values (public.current_admin_id(), p_action, p_table, p_row, p_after);
$$;
revoke execute on function public.log_action(text, text, uuid, jsonb) from public, anon, authenticated;
