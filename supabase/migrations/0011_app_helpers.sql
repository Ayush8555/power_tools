-- Small helpers the app needs after sign-up.

-- Shop photo picked on the wholesale sign-up form: uploaded after the email is verified
-- (storage needs a session), then saved here. Only the caller's own customer row, only their own folder.
create or replace function public.set_my_shop_photo(p_path text) returns void
language plpgsql security definer set search_path = public as $$
declare cid uuid := public.current_customer_id();
begin
  if cid is null then raise exception 'not_found'; end if;
  if p_path is null or split_part(p_path, '/', 1) <> auth.uid()::text then raise exception 'bad_path'; end if;
  update public.customers set shop_photo_url = p_path where id = cid;
end $$;
revoke all on function public.set_my_shop_photo(text) from public, anon;
grant execute on function public.set_my_shop_photo(text) to authenticated;
