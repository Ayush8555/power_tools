-- 0013 Managers may change the two settings that live on their own screens:
-- catalogue margin (Home & Banners) and the coupons switch (Coupons). Everything else stays owner-only.
create policy settings_manager_keys on public.settings for update
  using (public.is_manager() and key in ('catalogue_margin_pct', 'coupons_enabled'))
  with check (public.is_manager() and key in ('catalogue_margin_pct', 'coupons_enabled'));

-- "Seen by N / Closed by N" on the Reminders list without loading every row.
create or replace view public.admin_reminder_stats with (security_invoker = on) as
select r.id as reminder_id,
       (select count(*) from public.reminder_views v where v.reminder_id = r.id)::int as seen,
       (select count(distinct d.customer_user_id) from public.reminder_dismissals d where d.reminder_id = r.id)::int as closed,
       (select count(distinct d.customer_user_id) from public.reminder_dismissals d where d.reminder_id = r.id and d.clicked)::int as clicked
from public.reminders r;
revoke all on public.admin_reminder_stats from anon;
grant select on public.admin_reminder_stats to authenticated;

-- An admin may edit their own name and language, but only an owner changes roles or turns admins off,
-- and the shop can never be left without an active owner.
create or replace function public.guard_admin_update() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if (new.role is distinct from old.role or new.is_active is distinct from old.is_active or new.auth_user_id is distinct from old.auth_user_id)
     and auth.uid() is not null and not public.is_owner() then   -- service-role / SQL editor calls have no auth.uid()
    raise exception 'not_allowed';
  end if;
  if old.role = 'owner' and old.is_active and (new.role <> 'owner' or not new.is_active)
     and not exists(select 1 from public.admins where role = 'owner' and is_active and id <> old.id) then
    raise exception 'last_owner';
  end if;
  return new;
end $$;
create trigger t_admins_guard before update on public.admins for each row execute function public.guard_admin_update();

-- Public web form (Play Store "delete account" link) for people who cannot sign in.
-- Always answers the same way, so it never tells whether an email has an account.
create or replace function public.web_deletion_request(p_email text) returns void
language plpgsql security definer set search_path = public as $$
declare em text := lower(trim(p_email)); cid uuid;
begin
  if em !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or length(em) > 200 then raise exception 'bad_email'; end if;
  if exists(select 1 from public.deletion_requests where lower(email) = em and processed_at is null) then return; end if;
  if (select count(*) from public.deletion_requests where source = 'web' and requested_at > now() - interval '1 hour') >= 20 then return; end if;
  select id into cid from public.customers where lower(email) = em and status <> 'deleted' limit 1;
  insert into public.deletion_requests(customer_id, email, source) values (cid, em, 'web');
  perform public.add_admin_alert('deletion_request', 'Account deletion request (web)', '/settings/deletion');
end $$;
revoke execute on function public.web_deletion_request(text) from public;
grant execute on function public.web_deletion_request(text) to anon, authenticated;

-- Audit: settings has no id column (key is the primary key), so read the id from the row as json.
create or replace function public.audit_trigger() returns trigger
language plpgsql security definer set search_path = public as $$
declare aid uuid := public.current_admin_id(); b jsonb; a jsonb;
begin
  if aid is null then return coalesce(new, old); end if;   -- customer/system actions are not admin changes
  if coalesce(current_setting('ameen.skip_audit', true), '') = 'on' then return coalesce(new, old); end if;
  if tg_op = 'DELETE' then b := to_jsonb(old);
  elsif tg_op = 'INSERT' then a := to_jsonb(new);
  else
    b := to_jsonb(old); a := to_jsonb(new);
    if (b - 'updated_at') = (a - 'updated_at') then return new; end if;
  end if;
  insert into public.audit_log(admin_id, action, "table", row_id, before, after)
  values (aid, lower(tg_op), tg_table_name, nullif(coalesce(a, b)->>'id', '')::uuid, b, a);
  return coalesce(new, old);
end $$;

-- Stock added/removed, and the catalogue/home tables, also show in the activity log.
create trigger t_stock_movements_audit after insert on public.stock_movements for each row execute function public.audit_trigger();
create trigger t_categories_audit after insert or update or delete on public.categories for each row execute function public.audit_trigger();
create trigger t_subcategories_audit after insert or update or delete on public.subcategories for each row execute function public.audit_trigger();
create trigger t_catalogues_audit after insert or update or delete on public.catalogues for each row execute function public.audit_trigger();
create trigger t_home_sections_audit after insert or update or delete on public.home_sections for each row execute function public.audit_trigger();
create trigger t_notifications_audit after insert on public.notifications for each row when (new.customer_id is null) execute function public.audit_trigger();
