-- Demo data for local development and the demo video. The real catalogue (486 products) comes
-- from migration 0015; this only adds demo wholesale prices, opening stock, home sections and a reminder.
-- Users are created by admin/scripts/seed-demo.mjs (needs the service key), which also uploads
-- supabase/seed-media/* to the public "media" bucket.

-- Demo wholesale prices: Category 1 = retail − 20%, 2 = − 16%, 3 = − 10% (the admin sets real ones).
update public.product_prices pp set price = round(p.retail_price * case pc.sort when 1 then 0.80 when 2 then 0.84 else 0.90 end, 2)
from public.price_categories pc, public.products p
where pp.price_category_id = pc.id and pp.product_id = p.id;

-- opening stock through stock movements (the only way stock changes)
select count(public._stock_move(p.id,
  case when p.code = '6468' then 24 when (hashtext(p.code) % 11) = 0 then 0 when (hashtext(p.code) % 7) = 0 then 3
       else 10 + abs(hashtext(p.code)) % 90 end, 'purchase', null, 'Opening stock', null, 'Opening stock')) as opening_stock_rows
from public.products p
where (case when p.code = '6468' then 24 when (hashtext(p.code) % 11) = 0 then 0 when (hashtext(p.code) % 7) = 0 then 3
       else 10 + abs(hashtext(p.code)) % 90 end) > 0;
delete from public.admin_alerts;

-- manual home sections (real product codes)
insert into public.home_section_items(section_id, product_id, sort)
select s.id, p.id, row_number() over (partition by s.id order by p.code)
from public.home_sections s join public.products p on
  (s.key = 'special_offers' and p.code in ('5098','6437','6430','6551','P021'))
  or (s.key = 'hot_selling' and p.code in ('6468','5163','6525','5169','6422'))
  or (s.key = 'drilling_tool' and p.code in ('6468','5163','5165','5092','6464','5121'))
  or (s.key = 'gardening_tool' and p.code in ('9027','1050','1058','1015'));

-- a reminder pop-up to check on first open
insert into public.reminders(title_en, title_hi, title_te, title_hil, message_en, message_hi, message_te, message_hil,
  button_text_en, button_text_hi, button_text_te, button_text_hil, link_type, link_value, audience, show_mode, status, priority)
values ('New stock arrived', 'नया स्टॉक आ गया', 'కొత్త స్టాక్ వచ్చింది', 'Naya stock aa gaya',
  'Fresh angle grinders and marble cutters are in the shop. Book early, stock is limited.',
  'नए एंगल ग्राइंडर और मार्बल कटर आ गए हैं। जल्दी बुकिंग करें, स्टॉक कम है।',
  'కొత్త యాంగిల్ గ్రైండర్లు, మార్బుల్ కట్టర్లు వచ్చాయి. త్వరగా బుక్ చేయండి, స్టాక్ తక్కువగా ఉంది.',
  'Naye angle grinder aur marble cutter aa gaye hain. Jaldi booking karein, stock kam hai.',
  'View', 'देखें', 'చూడండి', 'Dekhein', 'subcategory',
  (select id::text from public.subcategories where name_en = 'Angle Grinders'), 'all', 'once', 'published', 2);
