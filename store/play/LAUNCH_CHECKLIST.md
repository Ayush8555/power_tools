# Play Store launch: poori checklist (order me karo)

Har step ke aage ☐ hai. Jo ho jaye uspe tick lagate jao.
Detail wale jawab isi folder ki files me hain: `listing.md`, `app-content.md`, `data-safety.md`, `graphics/`.

Public pages (bina login, Vercel par live):

| Kya | URL |
|---|---|
| Privacy policy | https://madina-powertools.vercel.app/privacy |
| Terms | https://madina-powertools.vercel.app/terms |
| Account delete (web) | https://madina-powertools.vercel.app/delete-account |

---

## A. Play Console kholne se PEHLE (server, panel, app)

1. ☐ **Server update.** GitHub → Actions → **VPS deploy** → Run workflow.
   Ya server par: `sudo bash /opt/madina/deploy/vps/update.sh`.
   Isse database ke naye badlaav lagte hain, jaise policy me ML Kit aur Support email ka field.
2. ☐ **Panel → Settings → Shop** me asli details bharo:
   - Shop name, asli address, GSTIN
   - Support phone aur Support WhatsApp (abhi `+910000000000` hai, ye nakli number hai)
   - **Support email**: shop ka public email. Yahi Play listing me bhi jayega.
   - Logo
3. ☐ **Panel → Settings → Policy pages**: text check karo. Address, naam aur email sahi hone chahiye.
   Phir incognito browser me `/privacy` kholo: "Last updated: 23 December 2026" aur "Google ML Kit" dikhna chahiye.
4. ☐ **Asli catalogue**: kam se kam kuch categories aur products photo aur price ke saath daalo.
   Reviewer ko khaali app dikhi to reject ho sakta hai.
5. ☐ **Purani leaked keys badlo**: Brevo SMTP/API key, Supabase anon aur service_role key, VPS SSH key.
   Keys badalne ke baad GitHub Secrets aur Vercel env bhi update karo.
6. ☐ **Reviewer ke liye 2 accounts** (live system par):
   - Retail: app me sign up karo, apne control wale email se, strong password ke saath.
   - Dealer: dusra sign up, phir panel me New Requests › Approve.
   - In dono accounts ko kabhi delete mat karna.
7. ☐ **Nayi AAB banao**: GitHub → Actions → **Android release (AAB + APK)** → version `1.0.0`, build number pichhle se 1 zyada.
   AAB file Artifacts se download karo.
8. ☐ **Upload key ka backup**: keystore (`.jks`) aur uska password 2 safe jagah rakho, jaise pen drive aur Google Drive.
   Ye kho gaya to app update nahi kar paoge.
9. ☐ **APK apne phone par chala kar dekho** (10 minute). Checks `README.md` §3 me hain:
   - sign up aur email code
   - booking
   - notification
   - QR scan
   - Hindi aur Telugu
   - Delete account
   - airplane mode

## B. Play Console account

10. ☐ https://play.google.com/console par developer account banao ($25, ek baar).
    Identity verify karo (PAN ya Aadhaar, ya organisation ke liye D-U-N-S).
11. ☐ **Account type check karo:**
    - **Personal account** hai to production se pehle **Closed testing** zaroori hai: **12 testers, lagatar 14 din**. Uske baad hi "Apply for production" khulta hai.
    - Organisation account hai to ye shart nahi hai.

## C. Create app

12. ☐ **Create app**:
    - App name: `Madina Power Tools`
    - Default language: English (India)
    - App
    - Free
    - Policies wale dono box tick karo

## D. App content (Policy › App content): har card bharo

| # | Card | Kya bharna hai |
|---|---|---|
| 13 ☐ | Privacy policy | `https://madina-powertools.vercel.app/privacy` |
| 14 ☐ | App access | "All or some functionality is restricted". Dono reviewer logins aur instructions daalo (text `app-content.md` §2 me hai). |
| 15 ☐ | Ads | **No** |
| 16 ☐ | Content rating | Email: shop ka email. Category: **All other app types**. Saare sawaalon ka jawab **No**. Rating aayegi: Everyone / 3+. |
| 17 ☐ | Target audience | Sirf **18 and over**. Appeal to children: **No**. |
| 18 ☐ | News app | **No** |
| 19 ☐ | COVID-19 apps | **No / not applicable** |
| 20 ☐ | Data safety | Poora form `data-safety.md` se, step 1 → 2 → 3. Delete URL: `https://madina-powertools.vercel.app/delete-account` |
| 21 ☐ | Government apps | **No** |
| 22 ☐ | Financial features | **My app doesn't provide any financial features** |
| 23 ☐ | Health | **My app does not have any health features** |
| 24 ☐ | Account deletion | Users create accounts in app: **Yes**. URL: `https://madina-powertools.vercel.app/delete-account` |
| 25 ☐ | Advertising ID | **No** (app AD_ID use nahi karta) |

## E. Store listing (Grow users › Store presence › Main store listing)

26. ☐ App name, short description, full description: `listing.md` se copy karo, English.
27. ☐ Hindi translation add karo (hi-IN): `listing.md` ka Hindi hissa.
28. ☐ Graphics (`graphics/` folder):
    - App icon: `icon_512.png` (512×512, 32-bit)
    - Feature graphic: `feature_graphic_1024x500.png`
    - Phone screenshots: `phone_01_home.png` … `phone_08_signin.png`, isi order me
29. ☐ **Store settings**:
    - Category: **Shopping**
    - Tags: Shopping, Tools & home improvement
    - Contact email: shop ka public email
    - Phone: optional
    - Website: optional, khaali chhod sakte ho
30. ☐ Privacy policy URL (agar yahan bhi maange): `https://madina-powertools.vercel.app/privacy`

## F. Testing aur release

31. ☐ **Internal testing**: AAB upload karo, apna email tester me daalo, Play link se install karo, ek baar sab check karo.
32. ☐ **Closed testing** (personal account ho to zaroori):
    - 12+ testers ke Gmail list me daalo.
    - Sabko opt-in link bhejo. Sab install karein aur **14 din** tak app rakhein.
    - Beech me 1–2 update bhi daal sakte ho.
33. ☐ **Countries**: India.
34. ☐ **Play App Signing**: default ON rehne do.
35. ☐ **Production**: Production → Create release → AAB → release notes (`listing.md`) → **Send for review**.
    Naye app ka review 1–7 din leta hai.

## G. Review ke baad

36. ☐ Play Console ke Inbox aur email par nazar rakho. Rejection aaye to uska reason copy karke developer ko bhejo.
37. ☐ Har update me build number 1 badhao.
    Naya SDK ya naya data aaye to pehle Data safety aur privacy policy update karo.

---

### Jaldi reject hone ki aam wajah, aur hamari taiyaari

| Wajah | Status |
|---|---|
| Privacy policy URL khule nahi ya khaali ho | ✅ Public hai. Server band ho tab bhi text dikhta hai. |
| Account delete na ho sake (app aur web dono me chahiye) | ✅ Profile, Waiting screen, aur `/delete-account` |
| Reviewer login na kar paye | ☐ Step 6 aur 14 dhyan se karo. Login ke baad code nahi maangna chahiye. |
| Nakli ya demo contact details | ☐ Step 2 |
| Data safety aur policy match na karein | ✅ Dono me same SDK: Supabase, Firebase, Sentry, ML Kit, Brevo |
| Target API purana ho | ✅ targetSdk 36 |
| Bekaar permissions | ✅ Sirf Internet, Camera (QR), Notifications |
