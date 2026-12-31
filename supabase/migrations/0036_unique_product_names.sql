-- 0036 Every product name different
--
-- Six Vertigo Gold machines were loaded with the same name as the Super Steel machine next to them in the catalogue
-- (the catalogue shows VG-RH-20MM, VG-DH-5KG, ... beside SS-RH-20MM, SS-DH-5KG, ...: other power, other price), and
-- with brand Super Steel. They now say Vertigo Gold in the name and the brand.
-- The Super Steel catalogue gives trimmer lines M174 and M714 the same description (4.5mm x 1LB square, one photo for
-- both); M714 keeps its code in its name until the shop checks its size on the packet.
-- Only names still exactly as first loaded are changed, so a name the shop edited in the admin panel stays.
-- Past bookings, challans and bills keep the name they were made with.

update public.products p set name_en = x.new_name,
  name_hil = case when p.name_hil = x.old_name then x.new_name else p.name_hil end,
  brand = case when x.brand is not null and p.brand = 'Super Steel' then x.brand else p.brand end
from (values
  ('5103', 'ROTARY HAMMER 20MM', 'ROTARY HAMMER 20MM VERTIGO GOLD', 'Vertigo Gold'),
  ('5151', 'ROTARY HAMMER 4-26', 'ROTARY HAMMER 4-26 VERTIGO GOLD', 'Vertigo Gold'),
  ('5104', 'ROTARY HAMMER 26MM', 'ROTARY HAMMER 26MM VERTIGO GOLD', 'Vertigo Gold'),
  ('5129', 'DEMOLITION HAMMER 5KG', 'DEMOLITION HAMMER 5KG VERTIGO GOLD', 'Vertigo Gold'),
  ('5117', 'DEMOLITION HAMMER PH65', 'DEMOLITION HAMMER PH65 VERTIGO GOLD', 'Vertigo Gold'),
  ('5105', 'ELECTRIC CHAIN GRINDER', 'ELECTRIC CHAIN GRINDER VERTIGO GOLD', 'Vertigo Gold'),
  ('M714', 'TRIMMER LINE 4.5MM X 1LB SQUARE SUPER STEEL', 'TRIMMER LINE 4.5MM X 1LB SQUARE SUPER STEEL (M714)', null)
) as x(code, old_name, new_name, brand)
where p.code = x.code and p.name_en = x.old_name;
