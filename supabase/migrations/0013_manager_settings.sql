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
     and not public.is_owner() and current_user not in ('postgres', 'service_role', 'supabase_admin') then
    raise exception 'not_allowed';
  end if;
  if old.role = 'owner' and old.is_active and (new.role <> 'owner' or not new.is_active)
     and not exists(select 1 from public.admins where role = 'owner' and is_active and id <> old.id) then
    raise exception 'last_owner';
  end if;
  return new;
end $$;
create trigger t_admins_guard before update on public.admins for each row execute function public.guard_admin_update();
