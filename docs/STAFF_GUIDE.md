# Madina Power Tools — Admin Panel Guide (staff ke liye)

Yeh guide shop ke staff ke liye hai: roz ka kaam admin panel mein kaise karna hai. Panel computer ke browser (Chrome) mein chalta hai, phone par bhi khulta hai.

> **Login:** panel ka link kholein → apna email aur password daalein → **Sign in**.
> Pehli baar owner ka diya hua temporary password daalein, phir upar profile button → **Change password** se apna naya password bana lein.
> Language upar se badlein: **EN / हिं / తె / HING**. Dark mode: chaand wala button.

---

## 1. Har subah ka kaam (5 minute)

1. **Dashboard** kholein: aaj ki sale, pending orders, nayi requests aur kam stock wale items dikhte hain.
2. **New Requests** mein naye dealers check karein (section 2).
3. **Orders** mein **Pending** tab kholein aur naye orders confirm karein (section 3).
4. **Help Requests** mein naye sawaalon ka jawab dein (section 9).
5. Upar ghanti (🔔) mein saari nayi khabar ek jagah milti hai.

---

## 2. Naye dealer ko approve karna (New Requests)

1. **New Requests** kholein. Har request mein firm ka naam, owner, phone, city, GSTIN aur shop photo dikhti hai.
2. Shop asli hai to **Approve** dabayein → **price category** chunein (Category 1, 2, 3…) → zaroorat ho to **special discount %** daalein → **Approve**.
3. Shop ki details theek na hon to **Reject** dabayein aur **reason** likhein (customer ko app mein dikhega).
4. Retail customers ko approve nahi karna padta, unka account turant khulta hai. Retail customer **wholesale ke liye apply** kare to woh bhi yahin aata hai.

---

## 3. Order ka poora safar (Orders)

Har order in steps se guzarta hai:

**Pending → Confirmed → Packed → Dispatched → Completed**

1. **Orders** kholein → order par click karein. Customer, items, quantity, price aur customer ka note dikhta hai.
2. **Confirm:** stock dekh kar quantity theek karein (kam ho to kam kar sakte hain) → **Confirm**. Customer ko turant notification jaata hai.
3. **Pack:** maal pack hone ke baad **Mark Packed**.
4. **Dispatch:** **Dispatch** dabayein → transport ka naam, LR/bilty number, gaadi number, kitne carton bhare → zaroorat ho to bilty ki photo/PDF upload karein → **Dispatch**.
   - Jitna maal gaya utna hi **dispatched qty** mein daalein. Jo kam pada, woh apne aap **Pending Items** mein chala jaata hai (section 5).
   - Agar is order ka challan pehle bana diya hai, to Dispatch form mein transport, gaadi number, LR aur quantity challan se apne aap bhar jaate hain. Bas ek baar check karke **Dispatch** dabayein.
5. **Challan:** dispatch ke baad **Generate Challan** → challan number apne aap banta hai (CH-2026-0001…). **Print** se print karein ya PDF share karein. Customer app mein bhi challan dekh sakta hai.
6. **Complete:** maal pahunch jaaye to **Mark Completed**.
7. **Cancel:** order cancel karna ho to **Cancel** → reason likhein. Dispatch hone ke baad cancel nahi hota. *Cancel sirf Owner aur Manager kar sakte hain, Dispatch staff nahi.*

**Tip:** upar search box mein booking number (jaise 5008), customer ka phone ya naam daal kar seedha order kholein.

---

## 4. Stock aur rate (Stock & Prices)

- **Stock badhana:** product ki line mein **quantity** daalein → **+ (Add Stock)** dabayein. Har badlav history mein likha jaata hai (kisne, kab, kitna).
- **Rate badalna:** retail price aur har price category ka rate badlein → **Save** (✓). *Dispatch staff rate nahi badal sakta.*
- **Low stock:** jo item apni minimum limit se neeche hai woh laal dikhta hai. Dashboard par bhi dikhta hai.
- Stock seedha edit nahi hota, sirf **Add / Remove with reason** se. Isse hisaab hamesha sahi rehta hai.

---

## 5. Baaki maal (Pending Items)

- Jab order ka kuch maal kam pada ho, woh item yahan customer ke naam se rehta hai.
- Stock aane par customer chunein → items tick karein → **Dispatch pending** → transport details → challan.
- Item ab nahi bhejna ho to **Cancel** karein (customer ko khabar jaati hai).

---

## 6. Products aur categories

- **Products** → **+ Add Product**: 4 steps hain:
  1. **Basic:** code (unique), naam (English, Hindi, Telugu, Hinglish), category, brand.
  2. **Photos:** photo upload karein (pehli photo cover banti hai).
  3. **Price:** MRP, retail price, har category ka rate, pcs per carton, minimum wholesale qty.
  4. **Stock:** shuru ka stock aur low-stock limit.
- **Excel se bahut saare products:** **Import from Excel** → **Download template** → bhar kar upload karein. Same code = update, naya code = naya product.
- **QR Labels:** products tick karein → **QR Labels** → print. Customer app se QR scan karke product khol sakta hai.
- **Active / inactive:** switch band karne se product app mein dikhna band ho jaata hai (delete nahi hota).
- **Product Categories:** main category aur sub-category banayein, photo lagayein, upar-neeche karein.
- **Price Categories:** Category 1, 2, 3… ka naam aur default margin. Customer ko category New Requests ya Customers se di jaati hai.

---

## 7. Customers

- Search karein naam, firm, phone ya customer code se.
- Customer kholne par: profile, orders, pending items, notes aur **price category / discount** badalne ka option.
- **Block** karne se customer login nahi kar paata (reason likhein).
- Customer profile badalna chahe to request **Customers › Profile changes** mein aati hai → Approve / Reject.

---

## 8. Customers tak khabar pahunchana

- **Home & Banners:** app ke home page ke banner (photo + link) aur sections. Banner ki tareekh (kab se kab tak) set kar sakte hain.
- **Notifications:** sabko, sirf retail, sirf wholesale, kisi category ya ek customer ko message bhejein. Abhi bhejein ya time set karein.
- **Reminders:** app kholne par dikhne wala popup (jaise "Naye rates aa gaye"). Kitni baar dikhe, woh chunein.
- **Coupons:** code (jaise WINTER10), % ya ₹ chhoot, minimum order, kis customer type ke liye, kitni baar use ho sakta hai, last date.

---

## 9. Help Requests

- Customer app se sawaal bhejta hai → yahan dikhta hai.
- Kholein → jawab likhein → **Reply**. Kaam ho gaya to **Reply & Close**.
- Customer ko jawab ka notification jaata hai.

---

## 10. Reports

- Tareekh chunein (aaj, is hafte, is mahine, ya apni tareekh).
- Sale, top products, top customers, category-wise sale, pending orders.
- **Export** se Excel mein download karein.

---

## 11. Sirf owner ke kaam

- **Admin Users:** naya staff jodein → naam, email, role (**Manager** ya **Dispatch**) → temporary password ek baar dikhega, staff ko de dein. Staff chhod de to **Switch off** karein.
  - *Manager:* sab kuch, sirf Admin Users aur Settings nahi.
  - *Dispatch:* sirf Orders (cancel nahi), Stock (rate nahi), Challans, Pending Items aur Help.
- **Settings:** shop ka naam, address, GSTIN, support phone/WhatsApp, logo, minimum order, low stock limit, **Policy pages** (Privacy, Terms, About — 4 language mein), app maintenance message, minimum app version.
- **Account Deletion:** customer account delete maange (app ya website se) to request yahan aati hai → **Complete deletion**.
  - **Not verified** likha ho (website se bina code ke aayi request) to pehle customer ko uske registered number par call karke poochein; haan kahe to **Mark as verified**, phir **Complete deletion**. Isse koi doosra kisi aur ka account delete nahi karwa sakta.
  - **Staff login only** likha ho to sirf us staff ka login hatega, dealer ka account chalta rahega. Customer ki personal details aur photos hat jaati hain, purane order/challan GST ke liye naam ke bina rehte hain. **7 din ke andar** zaroor karein (privacy policy mein vaada hai).
- **Activity Log:** kis staff ne kab kya badla, sab yahan likha hota hai.

---

## 12. Dhyaan rakhne wali baatein

- Apna password kisi ko na batayein. Har staff ka apna login hona chahiye.
- Kaam khatam ho to **Logout** (upar profile button → Logout), khaaskar shared computer par.
- Customer ka phone, address ya rate kisi bahar wale ko na bhejein.
- Kuch galat ho jaaye to **Activity Log** mein dekhein kisne kya badla.
- Koi problem ho to screenshot lekar owner ko bhejein.
