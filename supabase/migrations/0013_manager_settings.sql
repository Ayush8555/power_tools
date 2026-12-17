-- 0013 Managers may change the two settings that live on their own screens:
-- catalogue margin (Home & Banners) and the coupons switch (Coupons). Everything else stays owner-only.
create policy settings_manager_keys on public.settings for update
  using (public.is_manager() and key in ('catalogue_margin_pct', 'coupons_enabled'))
  with check (public.is_manager() and key in ('catalogue_margin_pct', 'coupons_enabled'));
