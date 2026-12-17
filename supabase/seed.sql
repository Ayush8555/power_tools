-- Demo catalogue (milestone M0). Users are created by scripts/seed-demo.mjs (needs the service key).
-- Images are paths inside the public "media" bucket; scripts/seed-demo.mjs uploads supabase/seed-media/*.

-- ---------------------------------------------------------------- product categories
insert into public.categories(id, name_en, name_hi, name_te, name_hil, icon_url, sort) values
 ('10000000-0000-0000-0000-000000000001', 'Power Tools', 'पावर टूल्स', 'పవర్ టూల్స్', 'Power Tools', 'seed/cat-power.png', 1),
 ('10000000-0000-0000-0000-000000000002', 'Cordless Tools', 'कॉर्डलेस टूल्स', 'కార్డ్‌లెస్ టూల్స్', 'Cordless Tools', 'seed/cat-cordless.png', 2),
 ('10000000-0000-0000-0000-000000000003', 'Welding Machines', 'वेल्डिंग मशीन', 'వెల్డింగ్ మెషీన్లు', 'Welding Machines', 'seed/cat-welding.png', 3),
 ('10000000-0000-0000-0000-000000000004', 'Garden Tools', 'गार्डन टूल्स', 'గార్డెన్ టూల్స్', 'Garden Tools', 'seed/cat-garden.png', 4);

-- ---------------------------------------------------------------- sub-categories (left rail) + 3rd level
create temp table sub_seed (k text, cat int, parent text, en text, hi text, te text, hil text, img text, sort int);
insert into sub_seed values
 ('drill', 1, null, 'Drill Machines', 'ड्रिल मशीन', 'డ్రిల్ మెషీన్లు', 'Drill Machines', 'drill', 1),
 ('grinder', 1, null, 'Angle Grinders', 'एंगल ग्राइंडर', 'యాంగిల్ గ్రైండర్లు', 'Angle Grinders', 'grinder', 2),
 ('marble', 1, null, 'Marble Cutters', 'मार्बल कटर', 'మార్బుల్ కట్టర్లు', 'Marble Cutters', 'marble', 3),
 ('saw', 1, null, 'Cutters & Saws', 'कटर और आरी', 'కట్టర్లు & రంపాలు', 'Cutters & Saws', 'saw', 4),
 ('hammer', 1, null, 'Rotary Hammers', 'रोटरी हैमर', 'రోటరీ హ్యామర్లు', 'Rotary Hammers', 'hammer', 5),
 ('heat', 1, null, 'Heat Guns & Blowers', 'हीट गन और ब्लोअर', 'హీట్ గన్‌లు & బ్లోయర్లు', 'Heat Guns & Blowers', 'heatgun', 6),
 ('acc', 1, null, 'Accessories', 'एक्सेसरीज़', 'యాక్సెసరీలు', 'Accessories', 'accessories', 7),
 ('spare', 1, null, 'Spare Parts', 'स्पेयर पार्ट्स', 'స్పేర్ పార్ట్స్', 'Spare Parts', 'gear', 8),
 ('cdrill', 2, null, 'Cordless Drills', 'कॉर्डलेस ड्रिल', 'కార్డ్‌లెస్ డ్రిల్స్', 'Cordless Drills', 'cdrill', 1),
 ('impact', 2, null, 'Impact Wrenches', 'इम्पैक्ट रिंच', 'ఇంపాక్ట్ రెంచ్‌లు', 'Impact Wrenches', 'impact', 2),
 ('battery', 2, null, 'Batteries', 'बैटरी', 'బ్యాటరీలు', 'Batteries', 'battery', 3),
 ('charger', 2, null, 'Chargers', 'चार्जर', 'ఛార్జర్లు', 'Chargers', 'charger', 4),
 ('arc', 3, null, 'ARC Welding', 'आर्क वेल्डिंग', 'ఆర్క్ వెల్డింగ్', 'ARC Welding', 'welder', 1),
 ('mig', 3, null, 'MIG Welding', 'मिग वेल्डिंग', 'మిగ్ వెల్డింగ్', 'MIG Welding', 'mig', 2),
 ('cable', 3, null, 'Welding Cables', 'वेल्डिंग केबल', 'వెల్డింగ్ కేబుల్స్', 'Welding Cables', 'cable', 3),
 ('wacc', 3, null, 'Welding Accessories', 'वेल्डिंग एक्सेसरीज़', 'వెల్డింగ్ యాక్సెసరీలు', 'Welding Accessories', 'helmet', 4),
 ('brush', 4, null, 'Brush Cutters', 'ब्रश कटर', 'బ్రష్ కట్టర్లు', 'Brush Cutters', 'brushcutter', 1),
 ('chainsaw', 4, null, 'Chainsaws', 'चेनसॉ', 'చైన్‌సాలు', 'Chainsaws', 'chainsaw', 2),
 ('auger', 4, null, 'Earth Augers', 'अर्थ ऑगर', 'ఎర్త్ ఆగర్లు', 'Earth Augers', 'auger', 3),
 ('gspare', 4, null, 'Garden Spares', 'गार्डन स्पेयर', 'గార్డెన్ స్పేర్లు', 'Garden Spares', 'sawchain', 4),
 ('chain', 4, 'gspare', 'Saw Chains', 'सॉ चेन', 'సా చైన్లు', 'Saw Chains', 'sawchain', 1),
 ('bar', 4, 'gspare', 'Guide Bars', 'गाइड बार', 'గైడ్ బార్లు', 'Guide Bars', 'guidebar', 2),
 ('line', 4, 'gspare', 'Trimmer Lines', 'ट्रिमर लाइन', 'ట్రిమ్మర్ లైన్లు', 'Trimmer Lines', 'trimmerline', 3);

insert into public.subcategories(id, category_id, parent_id, name_en, name_hi, name_te, name_hil, image_url, sort)
select ('20000000-0000-0000-0000-' || lpad(row_number() over (order by cat, sort)::text, 12, '0'))::uuid,
       ('10000000-0000-0000-0000-00000000000' || cat)::uuid, null, en, hi, te, hil, 'seed/' || img || '.png', sort
from sub_seed where parent is null;
-- 3rd level under Garden Spares
insert into public.subcategories(category_id, parent_id, name_en, name_hi, name_te, name_hil, image_url, sort)
select ('10000000-0000-0000-0000-00000000000' || s.cat)::uuid,
       (select id from public.subcategories where name_en = (select en from sub_seed where k = s.parent)),
       s.en, s.hi, s.te, s.hil, 'seed/' || s.img || '.png', s.sort
from sub_seed s where s.parent is not null;

-- ---------------------------------------------------------------- products
-- name, retail, mrp, pcs/ctn, kind, brand, sub key
create temp table prod_seed (n int generated always as identity, k text, name text, retail numeric, pcs int, kind text, brand text, warranty int);
insert into prod_seed(k, name, retail, pcs, kind, brand, warranty) values
 ('drill', 'Drill Machine 13mm', 500, 10, 'machine', 'Madina Pro', 6),
 ('drill', 'Electric Drill 6.5mm 450W', 865, 20, 'machine', 'Bosch', 6),
 ('drill', 'Electric Drill 10mm 550W', 1256, 10, 'machine', 'Makita', 6),
 ('drill', 'Impact Drill 13mm 650W', 1487, 10, 'machine', 'Bosch', 6),
 ('drill', 'Impact Drill 13mm 850W Metal Chuck', 1905, 10, 'machine', 'Makita', 12),
 ('drill', 'Drill Machine 10mm Reversible', 779, 10, 'machine', 'Madina Pro', 6),
 ('drill', 'Electric Screwdriver LED 800W', 1142, 10, 'machine', 'Dewalt', 6),
 ('drill', 'Magnetic Drill 32mm 1100W', 18450, 1, 'machine', 'Dewalt', 12),
 ('drill', 'Bench Drill 16mm 550W', 9890, 1, 'machine', 'Madina Pro', 12),
 ('drill', 'Mixer Drill 1200W Paint Mixer', 3120, 4, 'machine', 'Makita', 6),
 ('grinder', 'Angle Grinder 4" 750W', 1250, 10, 'machine', 'Bosch', 6),
 ('grinder', 'Angle Grinder 4" 850W Heavy', 1440, 10, 'machine', 'Makita', 6),
 ('grinder', 'Angle Grinder 4" 1100W Neo Series', 1826, 10, 'machine', 'Madina Pro', 6),
 ('grinder', 'Angle Grinder 5" 1300W', 2290, 8, 'machine', 'Dewalt', 12),
 ('grinder', 'Angle Grinder 7" 2000W', 3750, 4, 'machine', 'Bosch', 12),
 ('grinder', 'Angle Grinder 9" 2400W', 4380, 4, 'machine', 'Makita', 12),
 ('grinder', 'Die Grinder 6mm 400W', 2140, 10, 'machine', 'Madina Pro', 6),
 ('grinder', 'Straight Grinder 25mm 750W', 2680, 6, 'machine', 'Makita', 6),
 ('grinder', 'Bench Grinder 6" 250W', 3240, 2, 'machine', 'Madina Pro', 12),
 ('grinder', 'Polisher 7" 1200W Variable Speed', 4150, 4, 'machine', 'Bosch', 6),
 ('marble', 'Marble Cutter 4" 1200W', 2227, 6, 'machine', 'Makita', 6),
 ('marble', 'Marble Cutter 4" 1350W Prime Heavy', 2327, 6, 'machine', 'Madina Pro', 6),
 ('marble', 'Marble Cutter 5" 1500W', 2490, 6, 'machine', 'Bosch', 12),
 ('marble', 'Tile Cutter 5" Wet Type', 2919, 4, 'machine', 'Dewalt', 6),
 ('marble', 'Wall Chaser 125mm 1700W', 6890, 2, 'machine', 'Bosch', 12),
 ('marble', 'Marble Cutter 4" 1200W Ultra Fixed Plate', 2350, 6, 'machine', 'Madina Pro', 6),
 ('saw', 'Circular Saw 7" 1400W', 3890, 2, 'machine', 'Makita', 12),
 ('saw', 'Circular Saw 9" 2000W', 5490, 2, 'machine', 'Bosch', 12),
 ('saw', 'Jigsaw 65mm 500W', 2140, 6, 'machine', 'Bosch', 6),
 ('saw', 'Chop Saw 14" 2200W', 8290, 1, 'machine', 'Dewalt', 12),
 ('saw', 'Mitre Saw 10" 1650W', 11450, 1, 'machine', 'Makita', 12),
 ('saw', 'Reciprocating Saw 1050W', 4690, 4, 'machine', 'Dewalt', 6),
 ('saw', 'Wood Cutter 4" 900W', 1980, 6, 'machine', 'Madina Pro', 6),
 ('saw', 'Planer 82mm 650W', 3640, 4, 'machine', 'Makita', 6),
 ('hammer', 'Rotary Hammer 20mm 600W', 3290, 4, 'machine', 'Bosch', 6),
 ('hammer', 'Rotary Hammer 26mm 800W', 4590, 4, 'machine', 'Makita', 12),
 ('hammer', 'Rotary Hammer 28mm 900W 3 Mode', 5890, 2, 'machine', 'Dewalt', 12),
 ('hammer', 'Demolition Hammer 11kg 1500W', 9850, 1, 'machine', 'Bosch', 12),
 ('hammer', 'Demolition Hammer 16kg 1700W', 13900, 1, 'machine', 'Madina Pro', 12),
 ('hammer', 'Rotary Hammer 32mm 1250W SDS Max', 11200, 1, 'machine', 'Makita', 12),
 ('heat', 'Heat Gun 2000W 2 Speed', 1420, 10, 'machine', 'Bosch', 6),
 ('heat', 'Heat Gun 1800W Digital', 2380, 10, 'machine', 'Makita', 6),
 ('heat', 'Electric Blower 600W', 838, 10, 'machine', 'Madina Pro', 6),
 ('heat', 'Electric Blower 650W Variable Speed', 949, 10, 'machine', 'Bosch', 6),
 ('heat', 'Electric Blower 1000W Neo', 1218, 6, 'machine', 'Madina Pro', 6),
 ('heat', 'Vacuum Blower 1100W', 2452, 6, 'machine', 'Makita', 6),
 ('heat', 'Air Compressor Oil Free 30L', 8766, 1, 'machine', 'Madina Pro', 12),
 ('heat', 'Air Compressor Oil Free 50L', 11749, 1, 'machine', 'Madina Pro', 12),
 ('acc', 'HSS Drill Bit Set 13 pcs', 420, 20, 'accessory', 'Bosch', null),
 ('acc', 'Masonry Drill Bit Set 5 pcs', 260, 40, 'accessory', 'Madina Pro', null),
 ('acc', 'SDS Plus Bit 10x160mm', 145, 50, 'accessory', 'Bosch', null),
 ('acc', 'SDS Plus Chisel Flat 250mm', 310, 25, 'accessory', 'Makita', null),
 ('acc', 'Cutting Wheel 4" Metal (Box 25)', 450, 20, 'accessory', 'Madina Pro', null),
 ('acc', 'Grinding Wheel 4" Depressed Centre', 38, 100, 'accessory', 'Madina Pro', null),
 ('acc', 'Diamond Blade 4" Marble', 185, 50, 'accessory', 'Bosch', null),
 ('acc', 'Diamond Blade 4" Tile Turbo', 240, 50, 'accessory', 'Makita', null),
 ('acc', 'TCT Saw Blade 7" 40T', 520, 20, 'accessory', 'Bosch', null),
 ('acc', 'Jigsaw Blade Set Wood (5 pcs)', 230, 40, 'accessory', 'Bosch', null),
 ('acc', 'Flap Disc 4" 60 Grit', 52, 100, 'accessory', 'Madina Pro', null),
 ('acc', 'Wire Cup Brush 3"', 110, 50, 'accessory', 'Madina Pro', null),
 ('acc', 'Hole Saw Kit 11 pcs', 690, 10, 'accessory', 'Dewalt', null),
 ('acc', 'Chuck Key 13mm', 45, 100, 'accessory', 'Madina Pro', null),
 ('acc', 'Keyless Chuck 13mm', 340, 20, 'accessory', 'Bosch', null),
 ('acc', 'Side Handle Universal', 95, 50, 'accessory', 'Madina Pro', null),
 ('cdrill', 'Battery Screw Driver 12V Smart', 1244, 10, 'machine', 'Bosch', 6),
 ('cdrill', 'Battery Screw Driver 21V', 2079, 6, 'machine', 'Makita', 6),
 ('cdrill', 'Cordless Drill 18V Brushless Kit', 6490, 4, 'machine', 'Dewalt', 12),
 ('cdrill', 'Cordless Hammer Drill 21V', 4302, 6, 'machine', 'Madina Pro', 6),
 ('cdrill', 'Cordless Rotary Hammer 21V SDS', 7890, 2, 'machine', 'Makita', 12),
 ('cdrill', 'Cordless Angle Grinder 21V 4"', 4720, 4, 'machine', 'Bosch', 12),
 ('cdrill', 'Cordless Tile Machine 21V', 3671, 4, 'machine', 'Madina Pro', 6),
 ('cdrill', 'Cordless Blower 21V', 2190, 6, 'machine', 'Makita', 6),
 ('impact', 'Battery Impact Wrench 350Nm', 5080, 4, 'machine', 'Madina Pro', 6),
 ('impact', 'Battery Impact Wrench 500Nm', 6281, 4, 'machine', 'Makita', 12),
 ('impact', 'Battery Impact Wrench 1500Nm', 12338, 2, 'machine', 'Dewalt', 12),
 ('impact', 'Battery Impact Wrench 2400Nm', 19511, 1, 'machine', 'Dewalt', 12),
 ('impact', 'Battery Ratchet Wrench 3/8"', 4970, 4, 'machine', 'Makita', 6),
 ('impact', 'Electric Impact Wrench 1/2" 900W', 4250, 4, 'machine', 'Bosch', 6),
 ('battery', 'Battery Pack 21V 2.0Ah', 1290, 10, 'accessory', 'Madina Pro', 6),
 ('battery', 'Battery Pack 21V 4.0Ah', 2190, 10, 'accessory', 'Madina Pro', 6),
 ('battery', 'Battery Pack 18V 5.0Ah', 3890, 6, 'accessory', 'Makita', 6),
 ('battery', 'Battery Pack 12V 2.0Ah', 990, 10, 'accessory', 'Bosch', 6),
 ('charger', 'Charger 21V Fast 2.4A', 790, 10, 'accessory', 'Madina Pro', 6),
 ('charger', 'Charger 18V Rapid', 1690, 10, 'accessory', 'Makita', 6),
 ('charger', 'Charger 12V Standard', 544, 20, 'accessory', 'Bosch', 6),
 ('charger', 'Dual Port Charger 21V', 1490, 6, 'accessory', 'Madina Pro', 6),
 ('arc', 'Welding Machine ARC 200A Inverter', 6384, 1, 'machine', 'Madina Pro', 12),
 ('arc', 'Welding Machine ARC 250A IGBT', 7583, 1, 'machine', 'Madina Pro', 12),
 ('arc', 'Welding Machine ARC 300A Heavy', 10996, 1, 'machine', 'Dewalt', 12),
 ('arc', 'Welding Machine ARC 400A 3 Phase', 18920, 1, 'machine', 'Madina Pro', 12),
 ('arc', 'Welding Machine 250 Nano', 4738, 2, 'machine', 'Madina Pro', 12),
 ('arc', 'Welding Machine 200 Mini', 3990, 2, 'machine', 'Madina Pro', 12),
 ('mig', 'MIG Welding Machine 200A 3-in-1', 14890, 1, 'machine', 'Madina Pro', 12),
 ('mig', 'MIG Welding Machine 250A Gasless', 17450, 1, 'machine', 'Dewalt', 12),
 ('mig', 'TIG Welding Machine 200A', 15990, 1, 'machine', 'Madina Pro', 12),
 ('mig', 'Plasma Cutter 40A', 16890, 1, 'machine', 'Madina Pro', 12),
 ('cable', 'Welding Cable 16 sqmm (per m)', 123, 100, 'accessory', 'Madina Pro', null),
 ('cable', 'Welding Cable 25 sqmm (per m)', 172, 100, 'accessory', 'Madina Pro', null),
 ('cable', 'Welding Cable 35 sqmm (per m)', 231, 100, 'accessory', 'Madina Pro', null),
 ('cable', 'Earth Clamp 300A', 117, 50, 'accessory', 'Madina Pro', null),
 ('cable', 'Electrode Holder 400A', 311, 50, 'accessory', 'Madina Pro', null),
 ('cable', 'Cable Connector Set 35-50', 189, 50, 'accessory', 'Madina Pro', null),
 ('wacc', 'Auto Darkening Welding Helmet', 1290, 10, 'accessory', 'Madina Pro', null),
 ('wacc', 'Welding Gloves Leather (Pair)', 189, 50, 'accessory', 'Madina Pro', null),
 ('wacc', 'Welding Rod 2.5mm (5 kg)', 690, 10, 'accessory', 'Madina Pro', null),
 ('wacc', 'Welding Rod 3.15mm (5 kg)', 720, 10, 'accessory', 'Madina Pro', null),
 ('wacc', 'MIG Wire 0.8mm (5 kg)', 940, 10, 'accessory', 'Madina Pro', null),
 ('wacc', 'Welding Magnet 50 lbs', 145, 50, 'accessory', 'Madina Pro', null),
 ('brush', 'Brush Cutter 4 Stroke Side Pack GX35', 6593, 1, 'machine', 'Madina Pro', 6),
 ('brush', 'Brush Cutter 4 Stroke Back Pack GX35', 7902, 1, 'machine', 'Madina Pro', 6),
 ('brush', 'Brush Cutter 2 Stroke 52CC', 6355, 1, 'machine', 'Madina Pro', 6),
 ('brush', 'Brush Cutter 4 Stroke GX35 Golden Steel', 6893, 1, 'machine', 'Madina Pro', 6),
 ('brush', 'Battery Brush Cutter 21V', 5864, 2, 'machine', 'Makita', 6),
 ('brush', 'Hedge Trimmer 600mm 650W', 4190, 2, 'machine', 'Bosch', 6),
 ('chainsaw', 'Gasoline Chainsaw 52CC 22"', 7650, 1, 'machine', 'Madina Pro', 6),
 ('chainsaw', 'Gasoline Chainsaw 58CC 24"', 8890, 1, 'machine', 'Madina Pro', 6),
 ('chainsaw', 'Electric Chainsaw 16" 2000W', 5490, 2, 'machine', 'Makita', 6),
 ('chainsaw', 'Battery Chainsaw 8" 21V Prime', 4380, 2, 'machine', 'Madina Pro', 6),
 ('chainsaw', 'Mini Chainsaw 4" 21V', 2890, 4, 'machine', 'Madina Pro', 6),
 ('auger', 'Earth Auger 52CC with 8" Bit', 9890, 1, 'machine', 'Madina Pro', 6),
 ('auger', 'Earth Auger 63CC Heavy', 12450, 1, 'machine', 'Madina Pro', 6),
 ('auger', 'Auger Bit 6" x 800mm', 1290, 4, 'accessory', 'Madina Pro', null),
 ('auger', 'Auger Bit 10" x 800mm', 1690, 4, 'accessory', 'Madina Pro', null),
 ('gspare', 'Carburettor 52CC', 690, 10, 'spare', 'Madina Pro', null),
 ('gspare', 'Cylinder Piston Kit 52CC', 1190, 10, 'spare', 'Madina Pro', null),
 ('gspare', 'Recoil Starter Assembly', 340, 20, 'spare', 'Madina Pro', null),
 ('gspare', 'Trimmer Head Bump Feed', 290, 20, 'spare', 'Madina Pro', null),
 ('gspare', 'Brush Cutter Blade 3T 255mm', 180, 50, 'spare', 'Madina Pro', null),
 ('chain', 'Saw Chain 22" 3/8 Full Chisel', 690, 10, 'spare', 'Madina Pro', null),
 ('chain', 'Saw Chain 18" .325', 540, 10, 'spare', 'Madina Pro', null),
 ('chain', 'Saw Chain 8" Mini (Battery)', 320, 20, 'spare', 'Madina Pro', null),
 ('bar', 'Guide Bar 22" Sprocket Nose', 990, 10, 'spare', 'Madina Pro', null),
 ('bar', 'Guide Bar 18"', 790, 10, 'spare', 'Madina Pro', null),
 ('line', 'Trimmer Line 3mm Round (15 m)', 160, 50, 'spare', 'Madina Pro', null),
 ('line', 'Trimmer Line 3mm Square (1 kg)', 420, 20, 'spare', 'Madina Pro', null),
 ('line', 'Trimmer Line 2.4mm Twisted (15 m)', 140, 50, 'spare', 'Madina Pro', null);

-- spare parts for machines (codes start with C, like the reference)
insert into prod_seed(k, name, retail, pcs, kind, brand, warranty) values
 ('spare', 'Carbon Brush Set (Drill 13mm)', 38, 100, 'spare', 'Madina Pro', null),
 ('spare', 'Armature Drill 13mm 650W', 389, 20, 'spare', 'Madina Pro', null),
 ('spare', 'Field Coil Drill 13mm', 268, 20, 'spare', 'Madina Pro', null),
 ('spare', 'Switch Drill 13mm', 89, 50, 'spare', 'Madina Pro', null),
 ('spare', 'Gear Set Drill 13mm', 145, 50, 'spare', 'Madina Pro', null),
 ('spare', 'Carbon Brush Set (Grinder 4")', 42, 100, 'spare', 'Madina Pro', null),
 ('spare', 'Armature Grinder 4" 850W', 410, 20, 'spare', 'Madina Pro', null),
 ('spare', 'Field Coil Grinder 4"', 285, 20, 'spare', 'Madina Pro', null),
 ('spare', 'Bevel Gear Set Grinder 4"', 178, 50, 'spare', 'Madina Pro', null),
 ('spare', 'Wheel Guard Grinder 4"', 96, 50, 'spare', 'Madina Pro', null),
 ('spare', 'Armature Marble Cutter 1200W', 449, 20, 'spare', 'Madina Pro', null),
 ('spare', 'Base Plate Marble Cutter', 120, 50, 'spare', 'Madina Pro', null),
 ('spare', 'Armature Rotary Hammer 26mm', 684, 10, 'spare', 'Madina Pro', null),
 ('spare', 'Piston Rotary Hammer 26mm', 210, 20, 'spare', 'Madina Pro', null),
 ('spare', 'Bearing 6201 2RS', 38, 100, 'spare', 'Madina Pro', null),
 ('spare', 'Bearing 608 ZZ', 24, 100, 'spare', 'Madina Pro', null),
 ('spare', 'Heating Element Heat Gun 2000W', 165, 50, 'spare', 'Madina Pro', null),
 ('spare', 'Fan Blower 600W', 72, 50, 'spare', 'Madina Pro', null),
 ('spare', 'Upper Wheel Drive Shaft', 179, 20, 'spare', 'Madina Pro', null),
 ('spare', 'Gear Box 21V 600Nm', 1161, 10, 'spare', 'Madina Pro', null);

insert into public.products(code, name_en, subcategory_id, kind, brand, pcs_per_ctn, retail_price, mrp, specs_en, warranty_months,
                            low_stock_at, min_wholesale_qty, created_at)
select case when ps.kind = 'spare' and ps.k = 'spare' then 'C' || (200 + ps.n - (select min(n) from prod_seed where k = 'spare'))::text
            else lpad(ps.n::text, 5, '0') end,
       upper(ps.name),
       (select s.id from public.subcategories s where s.name_en = (select en from sub_seed where sub_seed.k = ps.k)),
       ps.kind, ps.brand, ps.pcs, ps.retail, round(ps.retail * 1.25, -1),
       case ps.kind when 'machine' then 'Brand: ' || ps.brand || E'\nBody: metal gear housing\nCable: 2 m' else null end,
       ps.warranty,
       case when ps.retail > 5000 then 2 else 5 end,
       case when ps.pcs is not null and ps.pcs > 1 and ps.retail < 3000 then least(ps.pcs, 5) else 1 end,
       -- spread created dates: the first 12 are "new arrivals" (last 30 days)
       now() - make_interval(days => case when ps.n % 13 = 0 then (ps.n % 20) else 40 + ps.n end)
from prod_seed ps order by ps.n;

-- seed product of the acceptance test: ₹500 retail, Category 1 ₹400, 2 ₹420, 3 ₹450, stock 24
update public.product_prices pp set price = case pc.sort when 1 then 400 when 2 then 420 else 450 end
from public.price_categories pc, public.products p
where pp.price_category_id = pc.id and pp.product_id = p.id and p.code = '00001';
-- every other product: Category 1 = retail − 20%, 2 = − 16%, 3 = − 10%
update public.product_prices pp set price = round(p.retail_price * case pc.sort when 1 then 0.80 when 2 then 0.84 else 0.90 end, 0)
from public.price_categories pc, public.products p
where pp.price_category_id = pc.id and pp.product_id = p.id and p.code <> '00001';

-- opening stock through stock movements (the only way stock changes)
select count(public._stock_move(p.id,
  case when p.code = '00001' then 24 when (hashtext(p.code) % 11) = 0 then 0 when (hashtext(p.code) % 7) = 0 then 3
       else 10 + abs(hashtext(p.code)) % 90 end, 'purchase', null, 'Opening stock', null, 'Opening stock')) as opening_stock_rows
from public.products p
where (case when p.code = '00001' then 24 when (hashtext(p.code) % 11) = 0 then 0 when (hashtext(p.code) % 7) = 0 then 3
       else 10 + abs(hashtext(p.code)) % 90 end) > 0;
delete from public.admin_alerts;

-- one photo per product: the illustration of its sub-category
insert into public.product_images(product_id, url, thumb_url, sort)
select p.id, s.image_url, s.image_url, 0 from public.products p join public.subcategories s on s.id = p.subcategory_id;

-- "Buy Spares" links
insert into public.product_spares(machine_id, spare_id, sort)
select m.id, sp.id, row_number() over (partition by m.id order by sp.code)
from public.products m join public.subcategories ms on ms.id = m.subcategory_id
join public.products sp on sp.kind = 'spare' and (
     (ms.name_en = 'Drill Machines' and (sp.name_en like '%DRILL 13MM%' or sp.name_en like 'BEARING%'))
  or (ms.name_en = 'Angle Grinders' and (sp.name_en like '%GRINDER 4"%' or sp.name_en like 'BEARING 608%'))
  or (ms.name_en = 'Marble Cutters' and sp.name_en like '%MARBLE CUTTER%')
  or (ms.name_en = 'Rotary Hammers' and sp.name_en like '%ROTARY HAMMER%')
  or (ms.name_en = 'Heat Guns & Blowers' and (sp.name_en like '%HEAT GUN%' or sp.name_en like '%BLOWER%'))
  or (ms.name_en = 'Brush Cutters' and (sp.name_en like '%BRUSH CUTTER%' or sp.name_en like 'TRIMMER%' or sp.name_en like 'CARBURETTOR%'))
  or (ms.name_en = 'Chainsaws' and (sp.name_en like 'SAW CHAIN%' or sp.name_en like 'GUIDE BAR%' or sp.name_en like 'CYLINDER%'))
  or (ms.name_en = 'Impact Wrenches' and sp.name_en like 'GEAR BOX%'))
where m.kind = 'machine';

-- manual home sections
insert into public.home_section_items(section_id, product_id, sort)
select s.id, p.id, row_number() over (partition by s.id order by p.code)
from public.home_sections s join public.products p on
  (s.key = 'special_offers' and p.code in ('00047','00048','00013','00110','00066'))
  or (s.key = 'hot_selling' and p.code in ('00111','00112','00004','00021','00086'))
  or (s.key = 'drilling_tool' and p.code in ('00001','00002','00003','00004','00005','00035'))
  or (s.key = 'gardening_tool' and p.code in ('00111','00117','00122','00113'));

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
