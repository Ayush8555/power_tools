-- 0009 Reference data needed in production: price categories, home sections, message templates, settings.

insert into public.price_categories(name, note, sort, is_default) values
  ('Category 1', 'Best price — biggest dealers', 1, true),
  ('Category 2', 'Regular dealers', 2, false),
  ('Category 3', 'Small shops', 3, false);

insert into public.home_sections(key, title_en, title_hi, title_te, title_hil, mode, sort) values
  ('my_most_bought', 'Your Most Bought', 'आपके सबसे ज़्यादा खरीदे गए', 'మీరు ఎక్కువగా కొన్నవి', 'Aapke sabse zyada kharide', 'auto', 1),
  ('new_arrivals', 'New Arrivals', 'नए प्रोडक्ट', 'కొత్తగా వచ్చినవి', 'Naye products', 'auto', 2),
  ('trending', 'Trending', 'ट्रेंडिंग', 'ట్రెండింగ్', 'Trending', 'auto', 3),
  ('special_offers', 'Special Offers', 'खास ऑफ़र', 'ప్రత్యేక ఆఫర్లు', 'Special offers', 'manual', 4),
  ('best_sellers', 'Best Sellers', 'सबसे ज़्यादा बिकने वाले', 'ఎక్కువగా అమ్ముడైనవి', 'Best sellers', 'auto', 5),
  ('hot_selling', 'Hot Selling', 'खूब बिक रहे', 'బాగా అమ్ముడవుతున్నవి', 'Hot selling', 'manual', 6),
  ('drilling_tool', 'Drilling Tools', 'ड्रिलिंग टूल', 'డ్రిల్లింగ్ టూల్స్', 'Drilling tools', 'manual', 7),
  ('gardening_tool', 'Gardening Tools', 'बागवानी टूल', 'తోటపని టూల్స్', 'Gardening tools', 'manual', 8);

-- Push / in-app texts. {no} booking number, {amount} money, {transport}, {reason}, {count}, {challan}, {product}, {brand}.
insert into public.message_templates(key, title_en, title_hi, title_te, title_hil, body_en, body_hi, body_te, body_hil) values
 ('push_booking_placed', 'Booking received', 'बुकिंग मिल गई', 'బుకింగ్ అందింది', 'Booking mil gayi',
  'Your booking #{no} for {amount} is received.', 'आपकी बुकिंग #{no} ({amount}) मिल गई है।', 'మీ బుకింగ్ #{no} ({amount}) అందింది.', 'Aapki booking #{no} ({amount}) mil gayi hai.'),
 ('push_booking_confirmed', 'Booking confirmed', 'बुकिंग कन्फ़र्म', 'బుకింగ్ నిర్ధారించబడింది', 'Booking confirm ho gayi',
  'Booking #{no} is confirmed.', 'बुकिंग #{no} कन्फ़र्म हो गई है।', 'బుకింగ్ #{no} నిర్ధారించబడింది.', 'Booking #{no} confirm ho gayi.'),
 ('push_booking_packed', 'Booking packed', 'बुकिंग पैक हो गई', 'బుకింగ్ ప్యాక్ చేయబడింది', 'Booking pack ho gayi',
  'Booking #{no} is packed and ready.', 'बुकिंग #{no} पैक होकर तैयार है।', 'బుకింగ్ #{no} ప్యాక్ చేయబడి సిద్ధంగా ఉంది.', 'Booking #{no} pack ho kar ready hai.'),
 ('push_booking_dispatched', 'Booking dispatched', 'बुकिंग भेज दी गई', 'బుకింగ్ పంపబడింది', 'Booking dispatch ho gayi',
  'Booking #{no} is dispatched by {transport}.', 'बुकिंग #{no} {transport} से भेज दी गई है।', 'బుకింగ్ #{no} {transport} ద్వారా పంపబడింది.', 'Booking #{no} {transport} se dispatch ho gaya.'),
 ('push_partly_dispatched', 'Some items pending', 'कुछ सामान बाकी है', 'కొన్ని వస్తువులు పెండింగ్‌లో ఉన్నాయి', 'Kuch items baaki hain',
  '{count} items of booking #{no} will come later.', 'बुकिंग #{no} के {count} सामान बाद में आएँगे।', 'బుకింగ్ #{no}లోని {count} వస్తువులు తర్వాత వస్తాయి.', 'Booking #{no} ke {count} items baad mein aayenge.'),
 ('push_booking_completed', 'Booking completed', 'बुकिंग पूरी हुई', 'బుకింగ్ పూర్తయింది', 'Booking complete ho gayi',
  'Booking #{no} is completed. Thank you!', 'बुकिंग #{no} पूरी हो गई। धन्यवाद!', 'బుకింగ్ #{no} పూర్తయింది. ధన్యవాదాలు!', 'Booking #{no} complete ho gayi. Shukriya!'),
 ('push_booking_cancelled', 'Booking cancelled', 'बुकिंग रद्द', 'బుకింగ్ రద్దు చేయబడింది', 'Booking cancel ho gayi',
  'Booking #{no} was cancelled: {reason}.', 'बुकिंग #{no} रद्द हो गई: {reason}।', 'బుకింగ్ #{no} రద్దు చేయబడింది: {reason}.', 'Booking #{no} cancel ho gayi: {reason}.'),
 ('push_discount_added', 'Discount added', 'छूट जोड़ी गई', 'తగ్గింపు జోడించబడింది', 'Discount add ho gaya',
  '{amount} discount added to booking #{no}.', 'बुकिंग #{no} पर {amount} की छूट जोड़ी गई।', 'బుకింగ్ #{no}కు {amount} తగ్గింపు జోడించబడింది.', 'Booking #{no} par {amount} discount add ho gaya.'),
 ('push_challan_ready', 'Challan ready', 'चालान तैयार', 'చలాన్ సిద్ధం', 'Challan ready',
  'Challan {challan} for booking #{no} is ready.', 'बुकिंग #{no} का चालान {challan} तैयार है।', 'బుకింగ్ #{no} చలాన్ {challan} సిద్ధంగా ఉంది.', 'Booking #{no} ka challan {challan} ready hai.'),
 ('push_back_in_stock', 'Back in stock', 'स्टॉक में वापस', 'మళ్లీ స్టాక్‌లో ఉంది', 'Stock mein wapas',
  '{product} is available again.', '{product} फिर से मिल रहा है।', '{product} మళ్లీ అందుబాటులో ఉంది.', '{product} phir se available hai.'),
 ('push_account_approved', 'Account approved', 'खाता मंज़ूर', 'ఖాతా ఆమోదించబడింది', 'Account approve ho gaya',
  'Welcome! Your account is approved. Start ordering now.', 'स्वागत है! आपका खाता मंज़ूर हो गया है। अब ऑर्डर करें।',
  'స్వాగతం! మీ ఖాతా ఆమోదించబడింది. ఇప్పుడే ఆర్డర్ చేయండి.', 'Welcome! Aapka account approve ho gaya. Ab order karein.'),
 ('push_account_rejected', 'Account not approved', 'खाता मंज़ूर नहीं हुआ', 'ఖాతా ఆమోదించబడలేదు', 'Account approve nahi hua',
  '{reason}', '{reason}', '{reason}', '{reason}'),
 ('push_help_reply', 'Reply from Madina Power Tools', 'Madina Power Tools से जवाब', 'Madina Power Tools నుండి సమాధానం', 'Madina Power Tools se jawab',
  'We replied to your request.', 'हमने आपकी रिक्वेस्ट का जवाब दिया है।', 'మీ అభ్యర్థనకు మేము సమాధానం ఇచ్చాము.', 'Humne aapki request ka jawab diya hai.');

insert into public.settings(key, value) values
  ('shop_name', '"Madina Power Tools"'),
  ('logo_url', 'null'),
  ('address', '"Shop No. 12, Ranigunj, Secunderabad, Telangana 500003"'),
  ('gstin', '""'),
  ('support_phone', '"+910000000000"'),
  ('support_whatsapp', '"+910000000000"'),
  ('owner_email', '""'),
  ('privacy_policy', '{"en": "", "hi": "", "te": "", "hil": ""}'),
  ('terms', '{"en": "", "hi": "", "te": "", "hil": ""}'),
  ('about_us', '{"en": "", "hi": "", "te": "", "hil": ""}'),
  ('min_order_value', '0'),
  ('block_orders_above_stock', 'false'),
  ('low_stock_default', '5'),
  ('min_app_version', '"1.0.0"'),
  ('maintenance_message', '""'),
  ('coupons_enabled', 'false'),
  ('catalogue_margin_pct', '15'),
  ('show_mrp_to_retail', 'false');
