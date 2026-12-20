-- 0014 Sign-up needs a real Indian mobile number, checked in the database as well as in the app.
-- The app already validates, but a bot calling the auth API directly skips the app, so the
-- auth trigger refuses a missing, malformed, dummy or already-registered number.

-- Returns the 10-digit number, or null when it is not a usable Indian mobile.
-- Accepts +91 / 91 / 0 in front, spaces and dashes. Refuses 9999999999, 9876543210 and the like.
create or replace function public.indian_mobile(p text) returns text
language plpgsql immutable as $$
declare d text := regexp_replace(coalesce(p, ''), '\D', '', 'g');
begin
  if length(d) = 12 and left(d, 2) = '91' then d := substr(d, 3); end if;
  if length(d) = 11 and left(d, 1) = '0' then d := substr(d, 2); end if;
  if d !~ '^[6-9][0-9]{9}$' then return null; end if;
  if d ~ '^(\d)\1{9}$' then return null; end if;                      -- 9999999999
  if position(d in '01234567890123456789') > 0
     or position(d in '98765432109876543210') > 0 then return null; end if; -- 6789012345, 9876543210
  if substr(d, 2) ~ '^(\d)\1{6}' or d ~ '^(\d\d)\1{4}$' then return null; end if; -- 9000000001, 9898989898
  return d;
end $$;

create or replace function public.handle_new_auth_user() returns trigger
language plpgsql security definer set search_path = public as $$
declare m jsonb := coalesce(new.raw_user_meta_data, '{}'::jsonb); cid uuid; k text; ph text;
begin
  if coalesce((m->>'is_admin')::boolean, false) then
    return new;
  end if;
  if m ? 'staff_of' then
    insert into public.customer_users(customer_id, auth_user_id, name, phone, email, role)
    values ((m->>'staff_of')::uuid, new.id, coalesce(m->>'name', split_part(new.email,'@',1)),
            coalesce(public.indian_mobile(m->>'phone'), nullif(m->>'phone','')), new.email, 'staff');
    return new;
  end if;
  -- Retail and wholesale owners: the mobile number is compulsory and must be real.
  ph := public.indian_mobile(m->>'phone');
  if ph is null then
    raise exception 'mobile: a valid 10-digit Indian mobile number is required' using errcode = '23514';
  end if;
  -- One account per mobile number (an account the admin deleted frees its number).
  if exists (select 1 from public.customers where phone = ph and status <> 'deleted') then
    raise exception 'mobile: this mobile number is already registered' using errcode = '23505';
  end if;
  k := case when m->>'kind' = 'wholesale' then 'wholesale' else 'retail' end;
  insert into public.customers(type, requested_type, firm_name, owner_name, email, phone, city, state, pincode,
                               gstin, address, shop_photo_url, language, status)
  values (k, k, nullif(m->>'firm_name',''), coalesce(nullif(m->>'owner_name',''), split_part(new.email,'@',1)),
          new.email, ph, m->>'city', m->>'state', m->>'pincode', nullif(upper(m->>'gstin'),''),
          m->>'address', m->>'shop_photo_url', coalesce(nullif(m->>'language',''),'en'),
          -- Retail goes live at once (business rule 8.1). Wholesale always waits for the admin.
          case when k = 'retail' then 'active' else 'pending_approval' end)
  returning id into cid;
  insert into public.customer_users(customer_id, auth_user_id, name, phone, email, role)
  values (cid, new.id, coalesce(nullif(m->>'owner_name',''), split_part(new.email,'@',1)), ph, new.email, 'owner');
  return new;
end $$;
