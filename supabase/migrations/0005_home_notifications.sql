-- 0005 Home (banners, sections), reminders, notifications, push tokens, coupons, help, deletion.

create table public.banners (
  id uuid primary key default gen_random_uuid(),
  image_url text not null,
  title_en text, title_hi text, title_te text, title_hil text,
  link_type text not null default 'none' check (link_type in ('none','product','subcategory','url')),
  link_value text,
  audience text not null default 'all' check (audience in ('all','retail','wholesale')),
  starts_at timestamptz, ends_at timestamptz,
  sort int not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.home_sections (
  id uuid primary key default gen_random_uuid(),
  key text not null unique,
  title_en text not null, title_hi text, title_te text, title_hil text,
  mode text not null check (mode in ('auto','manual')),
  sort int not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.home_section_items (
  id uuid primary key default gen_random_uuid(),
  section_id uuid not null references public.home_sections(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete cascade,
  sort int not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (section_id, product_id)
);

create table public.reminders (
  id uuid primary key default gen_random_uuid(),
  title_en text not null, title_hi text, title_te text, title_hil text,
  message_en text not null, message_hi text, message_te text, message_hil text,
  image_url text,
  button_text_en text, button_text_hi text, button_text_te text, button_text_hil text,
  link_type text not null default 'none' check (link_type in ('none','product','subcategory','url')),
  link_value text,
  audience text not null default 'all' check (audience in ('all','retail','wholesale','price_category','customers')),
  audience_ids uuid[] not null default '{}',
  show_mode text not null default 'once' check (show_mode in ('once','every_open','daily')),
  starts_at timestamptz not null default now(),
  ends_at timestamptz,
  priority int not null default 2 check (priority between 1 and 3),   -- 1 = highest
  also_push boolean not null default false,
  pushed_at timestamptz,
  status text not null default 'draft' check (status in ('draft','published','stopped')),
  is_active boolean not null default true,
  by_admin_id uuid references public.admins(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.reminder_dismissals (
  id uuid primary key default gen_random_uuid(),
  reminder_id uuid not null references public.reminders(id) on delete cascade,
  customer_user_id uuid not null references public.customer_users(id) on delete cascade,
  clicked boolean not null default false,
  dismissed_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index reminder_dismissals_r on public.reminder_dismissals (reminder_id, customer_user_id, dismissed_at desc);

create table public.reminder_views (
  reminder_id uuid not null references public.reminders(id) on delete cascade,
  customer_user_id uuid not null references public.customer_users(id) on delete cascade,
  first_seen_at timestamptz not null default now(),
  primary key (reminder_id, customer_user_id)
);

-- Push / in-app message templates in 4 languages (keys push_*).
create table public.message_templates (
  key text primary key,
  title_en text not null, title_hi text, title_te text, title_hil text,
  body_en text not null, body_hi text, body_te text, body_hil text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid references public.customers(id) on delete cascade,   -- null = everyone in audience
  audience text not null default 'customer' check (audience in ('customer','all','retail','wholesale','price_category','customers')),
  audience_ids uuid[] not null default '{}',
  type text not null check (type in ('order','stock','offer','reminder','account','support')),
  title_en text not null, title_hi text, title_te text, title_hil text,
  body_en text not null, body_hi text, body_te text, body_hil text,
  image_url text,
  link_type text not null default 'none',
  link_value text,
  send_at timestamptz not null default now(),
  push_status text not null default 'queued' check (push_status in ('queued','sent','failed','skipped')),
  sent_count int not null default 0,
  opened_count int not null default 0,
  by_admin_id uuid references public.admins(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index notifications_c on public.notifications (customer_id, created_at desc);
create index notifications_queue on public.notifications (send_at) where push_status = 'queued';

create table public.notification_reads (
  notification_id uuid not null references public.notifications(id) on delete cascade,
  customer_user_id uuid not null references public.customer_users(id) on delete cascade,
  read_at timestamptz not null default now(),
  primary key (notification_id, customer_user_id)
);

create table public.device_tokens (
  id uuid primary key default gen_random_uuid(),
  auth_user_id uuid not null references auth.users(id) on delete cascade,
  fcm_token text not null unique,
  platform text,
  app_version text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- Admin bell: new booking, new request, low stock, out of stock, cancelled by customer, deletion, help.
create table public.admin_alerts (
  id uuid primary key default gen_random_uuid(),
  kind text not null check (kind in ('new_booking','new_request','low_stock','out_of_stock','booking_cancelled','deletion_request','help_request','profile_change')),
  title text not null,
  link text,
  read_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index admin_alerts_at on public.admin_alerts (created_at desc);

create table public.coupons (
  id uuid primary key default gen_random_uuid(),
  code text not null,
  kind text not null check (kind in ('flat','pct')),
  value numeric(12,2) not null check (value > 0),
  min_order numeric(12,2) not null default 0,
  audience text not null default 'all' check (audience in ('all','retail','wholesale')),
  usage_limit int,          -- total uses; null = unlimited
  per_customer_limit int not null default 1,
  expires_at timestamptz,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create unique index coupons_code on public.coupons (upper(code));

create table public.support_tickets (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid not null references public.customers(id) on delete cascade,
  subject text not null,
  message text not null,
  status text not null default 'open' check (status in ('open','replied','closed')),
  replies jsonb not null default '[]',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.deletion_requests (
  id uuid primary key default gen_random_uuid(),
  customer_id uuid references public.customers(id),
  email text,
  source text not null default 'app' check (source in ('app','web')),
  requested_at timestamptz not null default now(),
  processed_at timestamptz,
  processed_by uuid references public.admins(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

do $$ declare t text; begin
  foreach t in array array['banners','home_sections','home_section_items','reminders','reminder_dismissals',
                           'message_templates','notifications','device_tokens','admin_alerts','coupons',
                           'support_tickets','deletion_requests'] loop
    execute format('create trigger t_%1$s_upd before update on public.%1$s for each row execute function public.set_updated_at()', t);
    execute format('alter table public.%I enable row level security', t);
  end loop;
end $$;
alter table public.reminder_views enable row level security;
alter table public.notification_reads enable row level security;
create trigger t_coupons_audit after insert or update or delete on public.coupons for each row execute function public.audit_trigger();
create trigger t_reminders_audit after insert or update on public.reminders for each row execute function public.audit_trigger();
create trigger t_banners_audit after insert or update or delete on public.banners for each row execute function public.audit_trigger();
create trigger t_settings_audit after insert or update on public.settings for each row execute function public.audit_trigger();

-- ---------------------------------------------------------------- RLS
create policy banners_admin on public.banners for all using (public.is_manager()) with check (public.is_manager());
create policy banners_admin_read on public.banners for select using (public.is_admin());
create policy home_sections_admin on public.home_sections for all using (public.is_manager()) with check (public.is_manager());
create policy home_sections_read on public.home_sections for select to authenticated using (true);
create policy hsi_admin on public.home_section_items for all using (public.is_manager()) with check (public.is_manager());
create policy reminders_admin on public.reminders for all using (public.is_manager()) with check (public.is_manager());
create policy reminder_dismissals_admin on public.reminder_dismissals for select using (public.is_admin());
create policy reminder_views_admin on public.reminder_views for select using (public.is_admin());
create policy templates_admin on public.message_templates for all using (public.is_manager()) with check (public.is_manager());
create policy notifications_admin on public.notifications for all using (public.is_manager()) with check (public.is_manager());
create policy notifications_admin_read on public.notifications for select using (public.is_admin());
create policy notification_reads_own on public.notification_reads for all
  using (customer_user_id = public.current_customer_user_id()) with check (customer_user_id = public.current_customer_user_id());
create policy device_tokens_own on public.device_tokens for all using (auth_user_id = auth.uid()) with check (auth_user_id = auth.uid());
create policy admin_alerts_admin on public.admin_alerts for all using (public.is_admin()) with check (public.is_admin());
create policy coupons_admin on public.coupons for all using (public.is_manager()) with check (public.is_manager());
create policy tickets_admin on public.support_tickets for all using (public.is_admin()) with check (public.is_admin());
create policy tickets_own_read on public.support_tickets for select using (customer_id = public.current_customer_id());
create policy deletion_admin on public.deletion_requests for all using (public.is_manager()) with check (public.is_manager());
