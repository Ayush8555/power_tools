-- 0034 Privacy policy: name Google ML Kit (the QR scanner), and a support email the shop can fill in.
-- Play checks that the policy names every SDK that sends data. ML Kit reads QR codes on the phone and may send
-- anonymous performance and usage data to Google. The policy pages and the app also gain a contact email
-- (Settings › Shop › Support email, empty until the shop fills it in).
-- Text changes are replacements of exact sentences, so a policy the shop has already rewritten is left as it is.

insert into public.settings(key, value) values ('support_email', '""') on conflict (key) do nothing;

-- same as 0033, plus support_email
drop function if exists public.public_settings(boolean);
create function public.public_settings(p_full boolean default true) returns jsonb
language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_object_agg(key, value), '{}'::jsonb) from public.settings
  where key in ('shop_name','logo_url','address','gstin','support_phone','support_whatsapp','support_email',
                'min_order_value','min_app_version','maintenance_message','coupons_enabled','catalogue_margin_pct',
                'show_mrp_to_retail')
     or (p_full and key in ('privacy_policy','terms','about_us'))
$$;
grant execute on function public.public_settings(boolean) to anon, authenticated, service_role;

create or replace function pg_temp.swap(l text, a text, b text) returns void language sql as $$
  update public.settings set value = jsonb_set(value, array[l], to_jsonb(replace(value ->> l, a, b)))
  where key = 'privacy_policy' and value ? l and position(a in value ->> l) > 0
$$;

-- service providers: add ML Kit
select pg_temp.swap('en',
  $t$Sentry (crash reports) and our email provider Brevo$t$,
  $t$Sentry (crash reports), Google ML Kit (reads product QR codes on your phone; Google may receive anonymous performance and usage data from it) and our email provider Brevo$t$);
select pg_temp.swap('hi',
  $t$Sentry (क्रैश रिपोर्ट) और ईमेल सेवा Brevo$t$,
  $t$Sentry (क्रैश रिपोर्ट), Google ML Kit (फ़ोन पर ही प्रोडक्ट का QR कोड पढ़ता है; Google को इससे बिना नाम की परफ़ॉर्मेंस और इस्तेमाल की जानकारी मिल सकती है) और ईमेल सेवा Brevo$t$);
select pg_temp.swap('te',
  $t$Sentry (క్రాష్ రిపోర్టులు), ఈమెయిల్ సేవ Brevo$t$,
  $t$Sentry (క్రాష్ రిపోర్టులు), Google ML Kit (మీ ఫోన్‌లోనే ఉత్పత్తి QR కోడ్ చదువుతుంది; దీని నుండి Googleకు పేరు లేని పనితీరు, వినియోగ సమాచారం అందవచ్చు), ఈమెయిల్ సేవ Brevo$t$);
select pg_temp.swap('hil',
  $t$Sentry (crash reports) aur email service Brevo$t$,
  $t$Sentry (crash reports), Google ML Kit (phone par hi product ka QR code padhta hai; Google ko isse bina naam ki performance aur usage jaankari mil sakti hai) aur email service Brevo$t$);

-- contact: add the support email
select pg_temp.swap('en',
  $t$through Help & Support in the app, or by calling or WhatsApp on the support number shown in the app and at the bottom of this page.$t$,
  $t$through Help & Support in the app, by calling or WhatsApp on the support number, or by email to the support email address (both are shown in the app and at the bottom of this page).$t$);
select pg_temp.swap('hi',
  $t$ऐप में मदद और सपोर्ट के ज़रिए, या ऐप में और इस पेज के नीचे दिए सपोर्ट नंबर पर कॉल या WhatsApp करके संपर्क करें।$t$,
  $t$ऐप में मदद और सपोर्ट के ज़रिए, सपोर्ट नंबर पर कॉल या WhatsApp करके, या सपोर्ट ईमेल पर लिखकर संपर्क करें (दोनों ऐप में और इस पेज के नीचे दिए हैं)।$t$);
select pg_temp.swap('te',
  $t$యాప్‌లోని సహాయం & సపోర్ట్ ద్వారా, లేదా యాప్‌లో మరియు ఈ పేజీ కింద చూపిన సపోర్ట్ నంబర్‌కు కాల్ లేదా WhatsApp చేసి సంప్రదించండి.$t$,
  $t$యాప్‌లోని సహాయం & సపోర్ట్ ద్వారా, సపోర్ట్ నంబర్‌కు కాల్ లేదా WhatsApp చేసి, లేదా సపోర్ట్ ఈమెయిల్‌కు రాసి సంప్రదించండి (రెండూ యాప్‌లో మరియు ఈ పేజీ కింద చూపబడ్డాయి).$t$);
select pg_temp.swap('hil',
  $t$app mein Help & Support se, ya app mein aur is page ke neeche diye support number par call ya WhatsApp karke contact karein.$t$,
  $t$app mein Help & Support se, support number par call ya WhatsApp karke, ya support email par likhkar contact karein (dono app mein aur is page ke neeche diye hain).$t$);

-- the date at the top
select pg_temp.swap('en', 'Last updated: 20 December 2026', 'Last updated: 23 December 2026');
select pg_temp.swap('hi', 'आख़िरी बदलाव: 20 दिसंबर 2026', 'आख़िरी बदलाव: 23 दिसंबर 2026');
select pg_temp.swap('te', 'చివరి మార్పు: 20 డిసెంబర్ 2026', 'చివరి మార్పు: 23 డిసెంబర్ 2026');
select pg_temp.swap('hil', 'Last update: 20 December 2026', 'Last update: 23 December 2026');
update public.settings set value = '"23 December 2026"' where key = 'privacy_updated' and value = '"20 December 2026"';
