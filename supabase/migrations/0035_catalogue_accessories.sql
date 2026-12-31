-- 0035 Accessories from the Super Steel catalogue (Sep edition): one new product category with
-- the sub-categories its accessory pages use (chains, guide bars, blades, bits ...), so the
-- new-products sheet (catalog/super_steel_new_products.csv) can be imported in Products > Import.
--
-- The category starts HIDDEN: the owner imports the products (with prices), then turns
-- "Accessories" on in Categories. Sub-categories are on, so they show as soon as it is.
-- Safe to run again and on a live database: a category or sub-category that already exists
-- (same id, or the same English name) is left alone.

do $$
declare
  cat uuid;
  r record;
begin
  select id into cat from public.categories where lower(name_en) = 'accessories' order by created_at limit 1;
  if cat is null then
    cat := '10000000-0000-0000-0000-000000000005';
    insert into public.categories(id, name_en, name_hi, name_te, name_hil, icon_url, sort, is_active)
    values (cat, 'Accessories', 'एक्सेसरीज़', 'యాక్సెసరీలు', 'Accessories', 'seed/accessories.webp', 5, false)
    on conflict (id) do nothing;
  end if;

  for r in select * from (values
    ('20000000-0000-0000-0000-000000000501'::uuid, 'Saw Chains', 'सॉ चेन', 'సా చైన్లు', 'seed/sawchain.webp', 1),
    ('20000000-0000-0000-0000-000000000502'::uuid, 'Guide Bars', 'गाइड बार', 'గైడ్ బార్లు', 'seed/guidebar.webp', 2),
    ('20000000-0000-0000-0000-000000000503'::uuid, 'Cylinder Piston Kits', 'सिलेंडर पिस्टन किट', 'సిలిండర్ పిస్టన్ కిట్లు', 'seed/accessories.webp', 3),
    ('20000000-0000-0000-0000-000000000504'::uuid, 'Carburettors', 'कार्बोरेटर', 'కార్బ్యురేటర్లు', 'seed/accessories.webp', 4),
    ('20000000-0000-0000-0000-000000000505'::uuid, 'Chainsaw Files & Wheels', 'चेनसॉ फाइल और व्हील', 'చైన్‌సా ఫైల్స్ & వీల్స్', 'seed/accessories.webp', 5),
    ('20000000-0000-0000-0000-000000000506'::uuid, 'Brush Cutter Accessories', 'ब्रश कटर एक्सेसरीज़', 'బ్రష్ కట్టర్ యాక్సెసరీలు', 'seed/trimmerline.webp', 6),
    ('20000000-0000-0000-0000-000000000507'::uuid, 'Earth Auger Bits', 'अर्थ ऑगर बिट', 'ఎర్త్ ఆగర్ బిట్లు', 'seed/auger.webp', 7),
    ('20000000-0000-0000-0000-000000000508'::uuid, 'Bearings', 'बेयरिंग', 'బేరింగ్‌లు', 'seed/accessories.webp', 8),
    ('20000000-0000-0000-0000-000000000509'::uuid, 'Hose Pipes', 'होज़ पाइप', 'హోస్ పైపులు', 'seed/accessories.webp', 9),
    ('20000000-0000-0000-0000-000000000510'::uuid, 'Cutting Wheels', 'कटिंग व्हील', 'కట్టింగ్ వీల్స్', 'seed/accessories.webp', 10),
    ('20000000-0000-0000-0000-000000000511'::uuid, 'Diamond Blades', 'डायमंड ब्लेड', 'డైమండ్ బ్లేడ్లు', 'seed/accessories.webp', 11),
    ('20000000-0000-0000-0000-000000000512'::uuid, 'TCT Blades', 'टीसीटी ब्लेड', 'టీసీటీ బ్లేడ్లు', 'seed/accessories.webp', 12),
    ('20000000-0000-0000-0000-000000000513'::uuid, 'Chisels', 'छेनी (चिज़ल)', 'ఉలులు (చిజెల్స్)', 'seed/accessories.webp', 13),
    ('20000000-0000-0000-0000-000000000514'::uuid, 'Fibre Discs', 'फाइबर डिस्क', 'ఫైబర్ డిస్కులు', 'seed/accessories.webp', 14),
    ('20000000-0000-0000-0000-000000000515'::uuid, 'Core Drill Bits', 'कोर ड्रिल बिट', 'కోర్ డ్రిల్ బిట్లు', 'seed/cdrill.webp', 15),
    ('20000000-0000-0000-0000-000000000516'::uuid, 'Core Cutter Accessories', 'कोर कटर एक्सेसरीज़', 'కోర్ కట్టర్ యాక్సెసరీలు', 'seed/accessories.webp', 16),
    ('20000000-0000-0000-0000-000000000517'::uuid, 'Moulding Bits', 'मोल्डिंग बिट', 'మౌల్డింగ్ బిట్లు', 'seed/accessories.webp', 17)
  ) v(id, name_en, name_hi, name_te, image_url, sort) loop
    if not exists (select 1 from public.subcategories s
                   where s.id = r.id or (s.category_id = cat and s.parent_id is null and lower(s.name_en) = lower(r.name_en))) then
      insert into public.subcategories(id, category_id, parent_id, name_en, name_hi, name_te, name_hil, image_url, sort)
      values (r.id, cat, null, r.name_en, r.name_hi, r.name_te, r.name_en, r.image_url, r.sort);
    end if;
  end loop;
end $$;
