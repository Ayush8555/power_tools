-- 0026 Clean names
--
-- 1. Spelling in the catalogue (ELCTRIC, VACCUM, PRUNNER, AUGUR, ...) and spare names cut short in the catalogue video
--    (BRUSH HOL, SPRING WASHE, ...). Only names still exactly as first loaded are changed, so a name the shop edited in
--    the admin panel stays. Past bookings, challans and bills keep the name they were made with.
-- 2. The customer line on bookings and their PDFs read "L-CR-SRI SAI HARDWARE(1002)"; it is now
--    "SRI SAI HARDWARE · Code 1002".

update public.products p set name_en = x.new_name,
  name_hil = case when p.name_hil = x.old_name then x.new_name else p.name_hil end
from (values
  ('6468', 'ELCTRIC DRILL 6.5RE 850W D', 'ELECTRIC DRILL 6.5RE 850W D'),
  ('5163', 'ELCTRIC DRILL 6.5RE 900W', 'ELECTRIC DRILL 6.5RE 900W'),
  ('5165', 'ELCTRIC DRILL 10RE 950W MTL CHCK', 'ELECTRIC DRILL 10RE 950W MTL CHCK'),
  ('5092', 'ELCTRIC DRILL 13RE 1050W IMPACT', 'ELECTRIC DRILL 13RE 1050W IMPACT'),
  ('P005', 'VACCUM BLOWER 1050W PRIME SERIES', 'VACUUM BLOWER 1050W PRIME SERIES'),
  ('6422', 'VACCUM BLOWER 1100W', 'VACUUM BLOWER 1100W'),
  ('5171', '12" BRIC CUTTING CHAINSAW', '12" BRICK CUTTING CHAINSAW'),
  ('6594', 'PLANNER 1100W PRIME SERIES', 'PLANER 1100W PRIME SERIES'),
  ('5170', 'PLANNER 82MM', 'PLANER 82MM'),
  ('6460', 'ELECTRIC SHEEP PRUNNER 1500W', 'ELECTRIC SHEEP PRUNER 1500W'),
  ('7620', 'OPS 03/04-1290W SELFLOCK SPRIN', 'OPS 03/04-1290W SELFLOCK SPRING'),
  ('7751', 'OPS CM4SA HD WAVE SPRING WASHE', 'OPS CM4SA HD WAVE SPRING WASHER'),
  ('9567', 'OPS CM4SA NEO CARBON BRUSH HOL', 'OPS CM4SA NEO CARBON BRUSH HOLDER'),
  ('7452', 'OPS CM5 2310G GUAGE ATTACHMENT', 'OPS CM5 2310G GAUGE ATTACHMENT'),
  ('7437', 'OPS CM5 2310G RIGHT ASSIST HAN', 'OPS CM5 2310G RIGHT ASSIST HANDLE'),
  ('C183', 'OPS CM5 2400G OUTER&INNER FLAN', 'OPS CM5 2400G OUTER&INNER FLANGE'),
  ('6459', 'BATTERY PRUNNER NEO', 'BATTERY PRUNER NEO'),
  ('6414', 'BATTERY CON VIBRATOR 21V NO SHAFT', 'BATTERY CONCRETE VIBRATOR 21V NO SHAFT'),
  ('5200', 'BATTERY GLAUKING GUN 21V', 'BATTERY CAULKING GUN 21V'),
  ('5651', 'CHAINSAW/PRUNNER ROD', 'CHAINSAW/PRUNER ROD'),
  ('P026', 'IRON POWER BATTERY SCCREW DRIVER 12V', 'IRON POWER BATTERY SCREW DRIVER 12V'),
  ('1061', 'EARTH AUGUR WOOD CUTTER 61CC NO BITS', 'EARTH AUGER WOOD CUTTER 61CC NO BITS'),
  ('1062', 'EARTH AUGUR WOOD CUTTER 71CC NO BITS', 'EARTH AUGER WOOD CUTTER 71CC NO BITS'),
  ('1063', 'EARTH AUGUR SUPER STEEL 4 STROKE 90CC NO BITS', 'EARTH AUGER SUPER STEEL 4 STROKE 90CC NO BITS'),
  ('1064', 'EARTH AUGUR SUPER STEEL 93CC NO BITS', 'EARTH AUGER SUPER STEEL 93CC NO BITS'),
  ('1059', 'EARTH AUGUR SUPER STEEL 81CC NO BITS', 'EARTH AUGER SUPER STEEL 81CC NO BITS'),
  ('1051', 'EARTH AUGUR SUPER STEEL 95CC TROLLEY TYPE NO BITS', 'EARTH AUGER SUPER STEEL 95CC TROLLEY TYPE NO BITS'),
  ('1058', 'EARTH AUGUR SUPER STEEL 95CC 2 IN 1 NO BITS', 'EARTH AUGER SUPER STEEL 95CC 2 IN 1 NO BITS')
) as x(code, old_name, new_name)
where p.code = x.code and p.name_en = x.old_name;

update public.subcategories set name_en = 'Vacuum Cleaners', name_hil = case when name_hil = 'Vaccuum Cleaners' then 'Vacuum Cleaners' else name_hil end
where name_en = 'Vaccuum Cleaners';
update public.subcategories set name_en = 'Earth Auger', name_hil = case when name_hil = 'Earth Augur' then 'Earth Auger' else name_hil end
where name_en = 'Earth Augur';

create or replace view public.v_my_bookings with (security_barrier = true) as
select b.id, b.booking_no, b.status, b.cart_note, b.subtotal, b.special_discount_amt, b.extra_discount_amt,
       b.extra_discount_note, b.coupon_code, b.coupon_discount_amt, b.total_amount, b.cancel_reason, b.placed_at,
       upper(coalesce(c.firm_name, c.owner_name)) || ' · Code ' || c.customer_code as customer_line,
       (select count(*) from public.booking_items i where i.booking_id = b.id)::int as item_count,
       (select i.name from public.booking_items i where i.booking_id = b.id order by i.created_at, i.code limit 1) as first_item,
       (select coalesce(pi.thumb_url, pi.url) from public.booking_items i join public.product_images pi on pi.product_id = i.product_id
         where i.booking_id = b.id order by i.created_at, pi.sort limit 1) as first_thumb
from public.bookings b join public.customers c on c.id = b.customer_id
where b.customer_id = public.current_customer_id();
revoke all on public.v_my_bookings from anon;
grant select on public.v_my_bookings to authenticated;

update public.subcategories set name_en = 'Vacuum Blower VBL', name_hil = case when name_hil = 'Vaccum Blower VBL' then 'Vacuum Blower VBL' else name_hil end
where name_en = 'Vaccum Blower VBL';
