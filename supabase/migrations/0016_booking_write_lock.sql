-- 0016 Booking money can only change through the checked functions.
-- Before this, any staff member (dispatch included) could rewrite a booking's amounts, item prices
-- or dispatch record straight through the REST API, skipping the role checks and the audit log
-- in admin_update_booking_item / admin_booking_discount / admin_dispatch_booking.
-- The panel never writes these tables directly; every change goes through those functions,
-- which run with the owner's rights and are not affected by these policies.

drop policy if exists bookings_admin on public.bookings;
create policy bookings_admin_read on public.bookings for select using (public.is_admin());

drop policy if exists booking_items_admin on public.booking_items;
create policy booking_items_admin_read on public.booking_items for select using (public.is_admin());

drop policy if exists booking_status_log_admin on public.booking_status_log;
create policy booking_status_log_admin_read on public.booking_status_log for select using (public.is_admin());

drop policy if exists dispatch_details_admin on public.dispatch_details;
create policy dispatch_details_admin_read on public.dispatch_details for select using (public.is_admin());

revoke insert, update, delete on public.bookings, public.booking_items, public.booking_status_log,
  public.dispatch_details from anon, authenticated;

-- Challans are made by generate_challan(). From the panel, staff may only show/hide one,
-- cancel it, or save the link to its PDF; amounts, items and numbers stay as generated.
revoke insert, update, delete on public.challans from anon, authenticated;
grant update (visible_to_customer, is_cancelled, pdf_url, updated_at) on public.challans to authenticated;
drop policy if exists challans_admin on public.challans;
create policy challans_admin_read on public.challans for select using (public.is_admin());
create policy challans_admin_update on public.challans for update using (public.is_admin()) with check (public.is_admin());
-- a cancelled challan stays cancelled
create or replace function public.guard_challan_update() returns trigger
language plpgsql set search_path = public as $$
begin
  if old.is_cancelled and not new.is_cancelled then raise exception 'challan_cancelled'; end if;
  return new;
end $$;
drop trigger if exists t_challans_guard on public.challans;
create trigger t_challans_guard before update on public.challans for each row execute function public.guard_challan_update();
