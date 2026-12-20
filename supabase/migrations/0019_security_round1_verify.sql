-- 0019 Follow-ups found while verifying the round-1 security fixes (0018).

-- ============================================================================================
-- V1 deletion requests change only through the checked functions
-- ============================================================================================
-- 0005 gave managers full write access to deletion_requests. With 0018's "verified" flag that let a manager
-- PATCH verified = true (or processed_at) directly, skipping verify_deletion_request (no verified_by, no audit
-- log). The panel only reads this table; every change goes through request_account_deletion,
-- web_deletion_request, verify_deletion_request and complete_deletion (security definer).
drop policy if exists deletion_admin on public.deletion_requests;
create policy deletion_admin on public.deletion_requests for select using (public.is_manager());
revoke insert, update, delete on public.deletion_requests from anon, authenticated;

-- ============================================================================================
-- V2 challan lines must carry a quantity and a rate (0018 let a missing value slip past the checks)
-- ============================================================================================
create or replace function public._challan_line_ok(ln jsonb) returns boolean
language sql immutable as $$
  select jsonb_typeof(ln) = 'object'
     and coalesce(ln->>'qty', '') ~ '^[0-9]{1,9}$' and (ln->>'qty')::int <= 100000
     and coalesce(ln->>'rate', '') ~ '^[0-9]{1,10}(\.[0-9]+)?$' and (ln->>'rate')::numeric <= 10000000
$$;
revoke execute on function public._challan_line_ok(jsonb) from public, anon, authenticated;

create or replace function public._challan_lines_guard() returns trigger
language plpgsql as $$
begin
  if new.items is null or jsonb_typeof(new.items) <> 'array'
     or exists (select 1 from jsonb_array_elements(new.items) x where not public._challan_line_ok(x)) then
    raise exception 'bad_items' using errcode = '23514';
  end if;
  return new;
end $$;
revoke execute on function public._challan_lines_guard() from public, anon, authenticated;

drop trigger if exists challans_lines_guard on public.challans;
create trigger challans_lines_guard before insert or update of items on public.challans
for each row execute function public._challan_lines_guard();
