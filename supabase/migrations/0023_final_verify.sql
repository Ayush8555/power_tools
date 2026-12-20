-- 0023 final verification fix (bypass of the D1 fix in 0022)
--
-- 0022's on_auth_user_confirming trigger skipped users whose sign-up metadata said is_admin = true. That metadata is
-- set by whoever signs up first, so an attacker could pre-register someone's email with {"is_admin":"true"} and their
-- own password, and the victim's later email-code confirmation kept the attacker's password (the D1 takeover again,
-- reproduced end to end). Panel admins are made by the owner with the admin API (createUser with email_confirm), which
-- never sends a confirmation email (confirmation_sent_at is null), so the confirmation_sent_at test already exempts
-- them; the metadata test is dropped. Logins already in public.admins stay exempt.

create or replace function public._password_reset_on_confirm() returns trigger
language plpgsql security definer set search_path = public, auth as $$
begin
  -- only an email code / link confirmation: a confirmation email was sent (confirmation_sent_at). Logins the server
  -- makes already confirmed (admin API createUser with email_confirm, which GoTrue confirms in a second update) never had one.
  -- Sign-up metadata (is_admin etc.) is chosen by the person signing up and is never trusted here.
  if old.email_confirmed_at is null and new.email_confirmed_at is not null and old.invited_at is null
     and old.confirmation_sent_at is not null
     and not exists (select 1 from public.admins a where a.auth_user_id = new.id) then
    -- a well-formed bcrypt hash of a random secret nobody knows
    new.encrypted_password := '$2a$10$' || substr(md5(random()::text || clock_timestamp()::text) || md5(gen_random_uuid()::text), 1, 53);
    -- no session can exist before confirmation, but never keep one across it
    if to_regclass('auth.sessions') is not null then
      execute 'delete from auth.sessions where user_id = $1' using new.id;
    end if;
  end if;
  return new;
end $$;
revoke execute on function public._password_reset_on_confirm() from public, anon, authenticated;
