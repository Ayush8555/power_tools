-- 0010 Service-role grants, admin alert emails, policy pages (Privacy / Terms / About) in 4 languages.

-- Edge Functions and the admin server use the service role.
grant usage on schema public to service_role;
grant all on all tables in schema public to service_role;
grant all on all sequences in schema public to service_role;
grant execute on all functions in schema public to service_role;

-- Every admin alert can also go to the owner by email (Edge Function notify-order).
create or replace function public.kick_alert_email() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  perform public.call_function('notify-order', jsonb_build_object('alert_id', new.id));
  return new;
end $$;
create trigger t_admin_alerts_email after insert on public.admin_alerts
for each row execute function public.kick_alert_email();

insert into public.settings(key, value) values
  ('admin_url', '""'),
  ('alert_emails', 'true'),
  ('privacy_updated', '"17 December 2026"')
on conflict (key) do nothing;

update public.settings set value = jsonb_build_object(
'en', $t$Madina Power Tools ("we") runs this app for buying power tools and spare parts. This policy explains what we collect and why.

What we collect
• Account details: name, firm name, mobile number, email, address, city, pincode and GSTIN (if you give it).
• Photos you choose to upload: profile photo and shop photo (optional).
• Your bookings, cart, pending items and help requests.
• A push token and app version, to send you order updates.
• Crash reports (Sentry), to fix problems. They do not contain your password.

Why we use it
• To create and check your account, show you the right prices and take your bookings.
• To send order, stock and account updates. Offer and reminder messages can be turned off in Profile.
• To answer your help requests.

Sharing
We do not sell or share your data with anyone for advertising. Our service providers store and process it for us only: Supabase (database and login), Google Firebase (push messages), Sentry (crash reports) and our email provider.

Keeping and deleting
Your data is kept while your account is open. You can delete your account in the app (Profile › Delete my account) or on our website page /delete-account. We delete your login, name, phone, email, address and photos within 7 days. Booking and challan records are kept for tax (GST) rules, with your name removed.

Security
All data travels over HTTPS. Only our staff can see your account details.

Contact
For any question about your data, call or WhatsApp us on the support number in the app, or write to us from Help & Support.$t$,
'hi', $t$Madina Power Tools ("हम") यह ऐप पावर टूल्स और स्पेयर पार्ट्स खरीदने के लिए चलाते हैं। यह पॉलिसी बताती है कि हम कौन-सी जानकारी लेते हैं और क्यों।

हम क्या लेते हैं
• खाते की जानकारी: नाम, फ़र्म का नाम, मोबाइल नंबर, ईमेल, पता, शहर, पिनकोड और GSTIN (अगर आप दें)।
• आपकी अपलोड की गई फ़ोटो: प्रोफ़ाइल फ़ोटो और दुकान की फ़ोटो (ज़रूरी नहीं)।
• आपकी बुकिंग, कार्ट, पेंडिंग सामान और मदद की रिक्वेस्ट।
• ऑर्डर की सूचना भेजने के लिए पुश टोकन और ऐप वर्ज़न।
• गड़बड़ी ठीक करने के लिए क्रैश रिपोर्ट (Sentry)। इनमें आपका पासवर्ड नहीं होता।

हम इसका इस्तेमाल क्यों करते हैं
• आपका खाता बनाने और जाँचने, सही दाम दिखाने और बुकिंग लेने के लिए।
• ऑर्डर, स्टॉक और खाते की सूचना भेजने के लिए। ऑफ़र और रिमाइंडर की सूचना प्रोफ़ाइल में बंद कर सकते हैं।
• आपकी मदद की रिक्वेस्ट का जवाब देने के लिए।

शेयर करना
हम आपकी जानकारी किसी को बेचते नहीं और विज्ञापन के लिए नहीं देते। हमारे सर्विस प्रोवाइडर सिर्फ़ हमारे लिए इसे रखते हैं: Supabase (डेटाबेस और लॉगिन), Google Firebase (पुश सूचना), Sentry (क्रैश रिपोर्ट) और ईमेल सेवा।

रखना और हटाना
खाता चालू रहने तक जानकारी रखी जाती है। आप ऐप में (प्रोफ़ाइल › मेरा खाता हटाएँ) या वेबसाइट के /delete-account पेज से खाता हटा सकते हैं। 7 दिन में लॉगिन, नाम, फ़ोन, ईमेल, पता और फ़ोटो हटा दिए जाते हैं। टैक्स (GST) नियमों के लिए बुकिंग और चालान के रिकॉर्ड आपका नाम हटाकर रखे जाते हैं।

सुरक्षा
सारी जानकारी HTTPS से जाती है। आपके खाते की जानकारी सिर्फ़ हमारा स्टाफ़ देख सकता है।

संपर्क
अपनी जानकारी के बारे में कोई भी सवाल हो तो ऐप में दिए सपोर्ट नंबर पर कॉल या WhatsApp करें, या मदद में लिखें।$t$,
'te', $t$Madina Power Tools ("మేము") పవర్ టూల్స్, స్పేర్ పార్ట్స్ కొనడానికి ఈ యాప్‌ను నడుపుతున్నాము. మేము ఏ సమాచారం తీసుకుంటామో, ఎందుకో ఈ పాలసీ చెబుతుంది.

మేము తీసుకునేవి
• ఖాతా వివరాలు: పేరు, ఫర్మ్ పేరు, మొబైల్ నంబర్, ఈమెయిల్, చిరునామా, నగరం, పిన్‌కోడ్, GSTIN (మీరు ఇస్తే).
• మీరు అప్‌లోడ్ చేసే ఫోటోలు: ప్రొఫైల్ ఫోటో, షాప్ ఫోటో (ఐచ్ఛికం).
• మీ బుకింగ్‌లు, కార్ట్, పెండింగ్ వస్తువులు, సహాయ అభ్యర్థనలు.
• ఆర్డర్ అప్‌డేట్‌లు పంపడానికి పుష్ టోకెన్, యాప్ వెర్షన్.
• సమస్యలు సరిచేయడానికి క్రాష్ రిపోర్టులు (Sentry). వాటిలో మీ పాస్‌వర్డ్ ఉండదు.

ఎందుకు వాడతాము
• మీ ఖాతా తెరవడానికి, సరైన ధరలు చూపడానికి, బుకింగ్‌లు తీసుకోవడానికి.
• ఆర్డర్, స్టాక్, ఖాతా అప్‌డేట్‌లు పంపడానికి. ఆఫర్ మరియు రిమైండర్ సందేశాలను ప్రొఫైల్‌లో ఆపవచ్చు.
• మీ సహాయ అభ్యర్థనలకు సమాధానం ఇవ్వడానికి.

పంచుకోవడం
మీ సమాచారాన్ని మేము అమ్మము, ప్రకటనల కోసం ఎవరికీ ఇవ్వము. మా సేవా సంస్థలు మా కోసం మాత్రమే దాన్ని నిల్వ చేస్తాయి: Supabase (డేటాబేస్, లాగిన్), Google Firebase (పుష్ సందేశాలు), Sentry (క్రాష్ రిపోర్టులు), ఈమెయిల్ సేవ.

నిల్వ మరియు తొలగింపు
మీ ఖాతా తెరిచి ఉన్నంత వరకు సమాచారం ఉంటుంది. యాప్‌లో (ప్రొఫైల్ › నా ఖాతాను తొలగించండి) లేదా వెబ్‌సైట్‌లోని /delete-account పేజీలో ఖాతాను తొలగించవచ్చు. 7 రోజుల్లో లాగిన్, పేరు, ఫోన్, ఈమెయిల్, చిరునామా, ఫోటోలు తొలగిస్తాము. పన్ను (GST) నియమాల కోసం బుకింగ్, చలాన్ రికార్డులు మీ పేరు లేకుండా ఉంచబడతాయి.

భద్రత
మొత్తం సమాచారం HTTPS ద్వారా వెళ్తుంది. మీ ఖాతా వివరాలను మా సిబ్బంది మాత్రమే చూడగలరు.

సంప్రదించండి
మీ సమాచారం గురించి ఏ ప్రశ్న ఉన్నా యాప్‌లోని సపోర్ట్ నంబర్‌కు కాల్ లేదా WhatsApp చేయండి, లేదా సహాయంలో రాయండి.$t$,
'hil', $t$Madina Power Tools ("hum") yeh app power tools aur spare parts kharidne ke liye chalate hain. Yeh policy batati hai ki hum kaun si jaankari lete hain aur kyun.

Hum kya lete hain
• Account details: naam, firm ka naam, mobile number, email, address, city, pincode aur GSTIN (agar aap dein).
• Aapki upload ki hui photo: profile photo aur shop photo (zaroori nahi).
• Aapki bookings, cart, pending items aur help requests.
• Order updates bhejne ke liye push token aur app version.
• Problem theek karne ke liye crash reports (Sentry). Inmein aapka password nahi hota.

Kyun use karte hain
• Aapka account banane aur check karne, sahi price dikhane aur booking lene ke liye.
• Order, stock aur account updates bhejne ke liye. Offer aur reminder messages Profile mein band kar sakte hain.
• Aapki help requests ka jawab dene ke liye.

Share karna
Hum aapka data kisi ko bechte nahi aur ads ke liye nahi dete. Hamare service providers sirf hamare liye ise rakhte hain: Supabase (database aur login), Google Firebase (push messages), Sentry (crash reports) aur email service.

Rakhna aur delete karna
Account chalu rehne tak data rakha jaata hai. App mein (Profile › Mera account delete karein) ya website ke /delete-account page se account delete kar sakte hain. 7 din mein login, naam, phone, email, address aur photos hata diye jaate hain. Tax (GST) rules ke liye booking aur challan records aapka naam hata kar rakhe jaate hain.

Security
Saara data HTTPS se jaata hai. Aapke account ki details sirf hamara staff dekh sakta hai.

Contact
Apne data ke baare mein koi bhi sawaal ho to app mein diye support number par call ya WhatsApp karein, ya Help mein likhein.$t$)
where key = 'privacy_policy';

update public.settings set value = jsonb_build_object(
'en', $t$These terms apply when you use the Madina Power Tools app.

1. Accounts. Give true details. Retail accounts open at once. Wholesale accounts open after Madina Power Tools checks your shop details. You are responsible for your password and for staff users you add.
2. Prices. The price you see is your own price. Prices can change; the price at the time you place a booking is the price of that booking.
3. Bookings. A booking is an order request. There is no payment inside the app; you pay offline as agreed with Madina Power Tools. Madina Power Tools may confirm, change quantities to match stock, or cancel a booking with a reason. You can cancel a booking while it is Pending.
4. Stock. If an item is short, the rest is sent later and shows under Pending.
5. Delivery. Goods are sent by the transport shown in Dispatcher Details. Check goods on delivery.
6. Warranty. Machine warranty follows the brand's warranty card and the months shown on the product.
7. Misuse. We may block an account that gives false details or misuses the app.
8. Contact. Call or WhatsApp the support number in the app for any question.$t$,
'hi', $t$Madina Power Tools ऐप इस्तेमाल करने पर ये शर्तें लागू होती हैं।

1. खाता: सही जानकारी दें। रिटेल खाता तुरंत खुलता है। थोक खाता दुकान की जानकारी जाँचने के बाद खुलता है। पासवर्ड और आपके जोड़े गए स्टाफ़ की ज़िम्मेदारी आपकी है।
2. दाम: आपको जो दाम दिखता है वही आपका दाम है। दाम बदल सकते हैं; बुकिंग के समय का दाम ही उस बुकिंग का दाम रहेगा।
3. बुकिंग: बुकिंग एक ऑर्डर रिक्वेस्ट है। ऐप में पेमेंट नहीं होता; पेमेंट Madina Power Tools से तय तरीके से बाहर होता है। Madina Power Tools बुकिंग कन्फ़र्म कर सकते हैं, स्टॉक के हिसाब से मात्रा बदल सकते हैं या कारण बताकर रद्द कर सकते हैं। पेंडिंग रहते आप बुकिंग रद्द कर सकते हैं।
4. स्टॉक: कोई सामान कम हो तो बाकी बाद में भेजा जाता है और पेंडिंग में दिखता है।
5. डिलीवरी: सामान डिस्पैच डिटेल में दिए ट्रांसपोर्ट से जाता है। डिलीवरी पर सामान जाँच लें।
6. वारंटी: मशीन की वारंटी ब्रांड के वारंटी कार्ड और प्रोडक्ट पर लिखे महीनों के अनुसार है।
7. गलत इस्तेमाल: गलत जानकारी या ऐप के गलत इस्तेमाल पर खाता बंद किया जा सकता है।
8. संपर्क: किसी भी सवाल के लिए ऐप में दिए सपोर्ट नंबर पर कॉल या WhatsApp करें।$t$,
'te', $t$Madina Power Tools యాప్ వాడినప్పుడు ఈ నిబంధనలు వర్తిస్తాయి.

1. ఖాతా: సరైన వివరాలు ఇవ్వండి. రిటైల్ ఖాతా వెంటనే తెరుచుకుంటుంది. హోల్‌సేల్ ఖాతా షాప్ వివరాలు పరిశీలించిన తర్వాత తెరుచుకుంటుంది. పాస్‌వర్డ్ మరియు మీరు జోడించిన సిబ్బంది బాధ్యత మీదే.
2. ధరలు: మీకు కనిపించే ధర మీ ధర. ధరలు మారవచ్చు; బుకింగ్ చేసిన సమయంలోని ధరే ఆ బుకింగ్ ధర.
3. బుకింగ్‌లు: బుకింగ్ ఒక ఆర్డర్ అభ్యర్థన. యాప్‌లో చెల్లింపు లేదు; Madina Power Toolsతో ఒప్పుకున్న విధంగా బయట చెల్లిస్తారు. Madina Power Tools బుకింగ్‌ను నిర్ధారించవచ్చు, స్టాక్‌కు తగ్గట్టు పరిమాణం మార్చవచ్చు లేదా కారణంతో రద్దు చేయవచ్చు. పెండింగ్‌లో ఉన్నప్పుడు మీరు రద్దు చేయవచ్చు.
4. స్టాక్: ఏదైనా వస్తువు తక్కువగా ఉంటే మిగిలినది తర్వాత పంపబడుతుంది, పెండింగ్‌లో కనిపిస్తుంది.
5. డెలివరీ: డిస్పాచ్ వివరాల్లో ఉన్న ట్రాన్స్‌పోర్ట్ ద్వారా సరుకు వస్తుంది. డెలివరీ సమయంలో సరుకు చూసుకోండి.
6. వారంటీ: మెషీన్ వారంటీ బ్రాండ్ వారంటీ కార్డ్ మరియు ఉత్పత్తిపై చూపిన నెలల ప్రకారం.
7. దుర్వినియోగం: తప్పు వివరాలు లేదా యాప్ దుర్వినియోగం చేస్తే ఖాతా ఆపవచ్చు.
8. సంప్రదించండి: ఏ ప్రశ్నకైనా యాప్‌లోని సపోర్ట్ నంబర్‌కు కాల్ లేదా WhatsApp చేయండి.$t$,
'hil', $t$Madina Power Tools app use karne par yeh terms laagu hoti hain.

1. Account: sahi details dein. Retail account turant khulta hai. Wholesale account shop details check hone ke baad khulta hai. Password aur aapke add kiye staff ki zimmedari aapki hai.
2. Price: aapko jo price dikhta hai wahi aapka price hai. Price badal sakte hain; booking ke time ka price hi us booking ka price rahega.
3. Booking: booking ek order request hai. App mein payment nahi hota; payment Madina Power Tools se tay tareeke se bahar hota hai. Madina Power Tools booking confirm kar sakte hain, stock ke hisaab se quantity badal sakte hain ya reason batakar cancel kar sakte hain. Pending rehte aap booking cancel kar sakte hain.
4. Stock: koi item kam ho to baaki baad mein bheja jaata hai aur Pending mein dikhta hai.
5. Delivery: maal Dispatcher Details mein diye transport se jaata hai. Delivery par maal check kar lein.
6. Warranty: machine warranty brand ke warranty card aur product par likhe months ke hisaab se hai.
7. Galat use: galat details ya app ke galat use par account block ho sakta hai.
8. Contact: kisi bhi sawaal ke liye app mein diye support number par call ya WhatsApp karein.$t$)
where key = 'terms';

update public.settings set value = jsonb_build_object(
'en', $t$Madina Power Tools is a wholesale and retail shop for power tools, cordless tools, welding machines, garden tools, accessories and spare parts. Dealers and shop owners book in cartons at their own price; retail buyers book single pieces. Every machine shows its spare parts one tap away. Bookings are packed and dispatched from our shop, with challans and dispatch details in the app.$t$,
'hi', $t$Madina Power Tools पावर टूल्स, कॉर्डलेस टूल्स, वेल्डिंग मशीन, गार्डन टूल्स, एक्सेसरीज़ और स्पेयर पार्ट्स की थोक और रिटेल दुकान है। डीलर और दुकानदार अपने दाम पर कार्टन में बुकिंग करते हैं; रिटेल ग्राहक एक-एक पीस बुक करते हैं। हर मशीन के स्पेयर पार्ट्स एक टैप पर दिखते हैं। बुकिंग हमारी दुकान से पैक और डिस्पैच होती है, चालान और डिस्पैच डिटेल ऐप में मिलती है।$t$,
'te', $t$Madina Power Tools పవర్ టూల్స్, కార్డ్‌లెస్ టూల్స్, వెల్డింగ్ మెషీన్లు, గార్డెన్ టూల్స్, యాక్సెసరీలు, స్పేర్ పార్ట్స్ కోసం హోల్‌సేల్ మరియు రిటైల్ షాప్. డీలర్లు, షాప్ యజమానులు తమ ధరకు కార్టన్లలో బుక్ చేస్తారు; రిటైల్ కొనుగోలుదారులు ఒక్కొక్కటి బుక్ చేస్తారు. ప్రతి మెషీన్ స్పేర్ పార్ట్స్ ఒక్క ట్యాప్‌లో కనిపిస్తాయి. బుకింగ్‌లు మా షాప్ నుండి ప్యాక్ చేసి పంపబడతాయి, చలాన్ మరియు డిస్పాచ్ వివరాలు యాప్‌లో ఉంటాయి.$t$,
'hil', $t$Madina Power Tools power tools, cordless tools, welding machines, garden tools, accessories aur spare parts ki wholesale aur retail dukaan hai. Dealer aur dukaandaar apne price par carton mein booking karte hain; retail customer ek-ek piece book karte hain. Har machine ke spare parts ek tap par dikhte hain. Bookings hamari dukaan se pack aur dispatch hoti hain, challan aur dispatch details app mein milti hain.$t$)
where key = 'about_us';
