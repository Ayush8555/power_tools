-- 0008 Grants, storage buckets, realtime, scheduled jobs, push hook.

-- ---------------------------------------------------------------- grants
-- Nothing is callable by signed-out users except the public settings (Sign in page links).
revoke execute on all functions in schema public from public, anon;
grant execute on function public.public_settings() to anon, authenticated;
-- helpers used inside RLS policies run with the caller's rights
grant execute on function public.is_admin(), public.is_manager(), public.is_owner(), public.admin_role(),
  public.current_admin_id(), public.current_customer_id(), public.current_customer_user_id(),
  public.tr(text,text,text,text,text), public.inr(numeric), public.guess_greeting(text) to authenticated;
-- customer API (0006) and admin API (0007) were granted to authenticated where they were created;
-- re-grant here because the blanket revoke above also removed PUBLIC's default.
grant execute on function
  public.my_profile(), public.my_price(uuid), public.search_products(text,int,int), public.subcategory_products(uuid,text,int,int),
  public.spares_of(uuid), public.product_detail(uuid), public.product_by_code(text), public.section_products(text,int,int),
  public.dismiss_reminder(uuid,boolean), public.home_feed(text,boolean), public.category_tree(text),
  public.cart_set(uuid,int,text), public.cart_set_note(uuid,text), public.cart_summary(text), public.place_booking(text,text),
  public.booking_detail(uuid), public.cancel_my_booking(uuid,text), public.remove_my_pending(uuid), public.notify_me(uuid),
  public.my_notifications(text,int,int), public.my_unread_count(), public.mark_notifications_read(uuid[]),
  public.update_my_settings(text,text,boolean), public.request_profile_change(jsonb), public.apply_wholesale(text,text,text,text),
  public.request_account_deletion(), public.register_device(text,text,text,text), public.unregister_device(text),
  public.touch_login(text,text), public.create_ticket(text,text), public.my_staff(), public.set_staff_active(uuid,boolean)
to authenticated;

-- ---------------------------------------------------------------- reminder pushes & queue
-- Reminders with "also send as push" become a broadcast notification at their start time.
create or replace function public.queue_reminder_pushes() returns int
language plpgsql security definer set search_path = public as $$
declare r public.reminders; n int := 0;
begin
  for r in select * from public.reminders where status = 'published' and is_active and also_push and pushed_at is null
             and starts_at <= now() and (ends_at is null or ends_at > now()) for update skip locked loop
    insert into public.notifications(customer_id, audience, audience_ids, type, title_en, title_hi, title_te, title_hil,
      body_en, body_hi, body_te, body_hil, image_url, link_type, link_value, by_admin_id)
    values (null, r.audience, r.audience_ids, 'reminder', r.title_en, r.title_hi, r.title_te, r.title_hil,
      r.message_en, r.message_hi, r.message_te, r.message_hil, r.image_url, 'reminder', r.id::text, r.by_admin_id);
    update public.reminders set pushed_at = now() where id = r.id;
    n := n + 1;
  end loop;
  return n;
end $$;
revoke execute on function public.queue_reminder_pushes() from public, anon, authenticated;

-- Private config for calling Edge Functions from the database (filled once after deploy, see README).
create schema if not exists private;
create table if not exists private.app_config (key text primary key, value text not null);
revoke all on schema private from public, anon, authenticated;

create or replace function public.kick_push() returns trigger
language plpgsql security definer set search_path = public, private as $$
declare url text; secret text;
begin
  if new.send_at > now() + interval '1 minute' then return new; end if;   -- scheduled: the cron job sends it
  select value into url from private.app_config where key = 'functions_url';
  select value into secret from private.app_config where key = 'push_secret';
  if url is not null and exists(select 1 from pg_extension where extname = 'pg_net') then
    execute 'select net.http_post(url := $1, headers := $2, body := $3)'
    using url || '/send-push', jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', coalesce(secret, '')),
          jsonb_build_object('notification_id', new.id);
  end if;
  return new;
end $$;
create trigger t_notifications_push after insert on public.notifications
for each row execute function public.kick_push();

-- Called by cron: sends scheduled/failed-to-start pushes and runs named Edge Functions.
create or replace function public.call_function(p_name text, p_body jsonb default '{}'::jsonb) returns void
language plpgsql security definer set search_path = public, private as $$
declare url text; secret text;
begin
  select value into url from private.app_config where key = 'functions_url';
  select value into secret from private.app_config where key = 'push_secret';
  if url is null or not exists(select 1 from pg_extension where extname = 'pg_net') then return; end if;
  execute 'select net.http_post(url := $1, headers := $2, body := $3)'
  using url || '/' || p_name, jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', coalesce(secret, '')), p_body;
end $$;
revoke execute on function public.call_function(text, jsonb) from public, anon, authenticated;

-- ---------------------------------------------------------------- storage (Supabase only)
do $$ begin
  if exists(select 1 from information_schema.schemata where schema_name = 'storage') then
    insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
      ('media', 'media', true, 5242880, array['image/jpeg','image/png','image/webp','application/pdf']),
      ('customer', 'customer', true, 5242880, array['image/jpeg','image/png','image/webp']),
      ('documents', 'documents', false, 10485760, array['application/pdf','image/jpeg','image/png','image/webp'])
    on conflict (id) do nothing;

    -- media: product photos, banners, catalogues, reminders — admins write, everyone reads (public bucket)
    execute $p$create policy media_admin_write on storage.objects for all to authenticated
      using (bucket_id = 'media' and public.is_admin()) with check (bucket_id = 'media' and public.is_admin())$p$;
    -- customer: profile and shop photos. Path starts with the auth user id. Max 5 MB, images only (bucket limits).
    execute $p$create policy customer_own_write on storage.objects for insert to authenticated
      with check (bucket_id = 'customer' and (storage.foldername(name))[1] = auth.uid()::text)$p$;
    execute $p$create policy customer_own_update on storage.objects for update to authenticated
      using (bucket_id = 'customer' and (storage.foldername(name))[1] = auth.uid()::text)$p$;
    -- documents: dispatch documents and challan PDFs. Admin writes; customers read their own through signed URLs from the server.
    execute $p$create policy documents_admin on storage.objects for all to authenticated
      using (bucket_id = 'documents' and public.is_admin()) with check (bucket_id = 'documents' and public.is_admin())$p$;
  end if;
end $$;

-- ---------------------------------------------------------------- realtime (admin: new booking sound + toast)
do $$ begin
  if exists(select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.admin_alerts;
    alter publication supabase_realtime add table public.bookings;
  end if;
end $$;

-- ---------------------------------------------------------------- scheduled jobs (pg_cron on Supabase)
do $$ begin
  if exists(select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron;
    perform cron.schedule('refresh-trending', '7 * * * *', 'select public.refresh_trending()');
    perform cron.schedule('reminder-pushes', '*/2 * * * *', 'select public.queue_reminder_pushes()');
    perform cron.schedule('push-queue', '*/2 * * * *', $c$select public.call_function('send-push', '{}'::jsonb)$c$);
    -- 9:00 AM India = 03:30 UTC: running-out list + yesterday's summary to the owner
    perform cron.schedule('daily-summary', '30 3 * * *', $c$select public.call_function('low-stock-alert', '{}'::jsonb)$c$);
  end if;
exception when others then
  raise notice 'pg_cron not set up here (%). Schedule the jobs from the dashboard, see README.', sqlerrm;
end $$;
