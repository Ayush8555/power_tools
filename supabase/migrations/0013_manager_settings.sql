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
