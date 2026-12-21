-- 0024 Only owners and managers cancel orders
--
-- admin_set_booking_status let every panel login (dispatch staff included) cancel a booking. Cancelling is a sales
-- decision, so it now needs the manager role (owner or manager). Confirm, packed and completed stay open to dispatch,
-- who move orders along the warehouse flow.

create or replace function public.admin_set_booking_status(p_id uuid, p_status text, p_remark text default null) returns void
language plpgsql security definer set search_path = public as $$
declare aid uuid := public.assert_admin(); b public.bookings; ok boolean;
begin
  if p_status = 'cancelled' then perform public.assert_admin('manager'); end if;
  select * into b from public.bookings where id = p_id for update;
  if not found then raise exception 'not_found'; end if;
  ok := (b.status, p_status) in (('pending','confirmed'),('confirmed','packed'),('dispatched','completed'),
                                 ('pending','cancelled'),('confirmed','cancelled'),('packed','cancelled'));
  if not ok then raise exception 'bad_status_change:%->%', b.status, p_status; end if;
  if p_status = 'cancelled' and coalesce(trim(p_remark), '') = '' then raise exception 'reason_required'; end if;
  update public.bookings set status = p_status,
    cancel_reason = case when p_status = 'cancelled' then trim(p_remark) else cancel_reason end,
    cancelled_by = case when p_status = 'cancelled' then 'admin' else cancelled_by end
  where id = p_id;
  insert into public.booking_status_log(booking_id, status, by_admin_id, remark) values (p_id, p_status, aid, p_remark);
  perform public.notify_customer(b.customer_id, 'push_booking_' || p_status,
    jsonb_build_object('no', b.booking_no, 'reason', coalesce(p_remark, '')), 'order', 'booking', p_id::text);
end $$;

revoke execute on function public.admin_set_booking_status(uuid,text,text) from public, anon;
grant execute on function public.admin_set_booking_status(uuid,text,text) to authenticated;
