# Madina Power Tools: Live karne ki poori guide (A to Z)

Is guide mein shuru se lekar Play Store tak har step hai. Isi order mein chalo.
Har step ke aage ☐ hai: kaam hone par tick lagate jao.

**Kya chahiye:** ek laptop/computer (Windows ya Mac), Chrome, tumhara GitHub account (Ayush8555), aur ek Gmail.
Kuch bhi install nahi karna padega: app ka build aur database ka setup GitHub khud karega (GitHub Actions se).

**Kitna time:** accounts banane aur settings bharne mein 3–4 ghante. Play Store review mein 2–7 din.

---

## 0. Pehle samjho: kya kahan chalega

| Hissa | Kahan chalega | Kaam |
|---|---|---|
| Database, login, photos | **Supabase** (supabase.com) | Saara data, customer login, email code |
| Server functions | **Supabase** | Notification bhejna, staff invite, owner ko email |
| Admin panel (website) | **Vercel** (vercel.com) | Dukaan ka panel + Privacy / Terms / Delete-account pages |
| Email (code, alerts) | **Brevo** (brevo.com) | Signup code, password reset, owner alerts |
| Push notifications | **Firebase** (Google) | Phone par notification |
| App | **Google Play Store** | Customers download karenge |
| Build + deploy | **GitHub Actions** | AAB + APK banana, database update karna (button dabao, ho jayega) |

### Kharcha

| Cheez | Kharcha | Note |
|---|---|---|
| Google Play Console | $25 (≈ ₹2,100) ek baar | Zaroori |
| Supabase | Free, ya Pro $25/mahina | **Asli business ke liye Pro lo**: free plan mein daily backup nahi hota, aur 7 din koi use na kare to project ruk jata hai |
| Vercel | Free (Hobby), ya Pro $20/mahina | Hobby plan ki shart hai "non-commercial use". Dukaan ke liye sahi tareeka Pro hai; shuru mein testing Hobby par kar sakte ho |
| Brevo | Free (300 email/din) | Shuru ke liye kaafi |
| Firebase | Free | Push notifications free hain |
| Domain (jaise `madinapowertools.in`) | ≈ ₹800/saal | Optional, par email spam mein na jaye isliye **recommended** |

---

## 1. Accounts banao ☐

Har jagah **dukaan ki ek hi Gmail** use karo (jaise `madinapowertools@gmail.com`), taaki sab ek jagah rahe. Password ek notebook/password manager mein likh lo.

1. ☐ **Supabase:** supabase.com → Start your project → GitHub se sign in.
2. ☐ **Vercel:** vercel.com → Sign up → Continue with GitHub.
3. ☐ **Brevo:** brevo.com → Sign up free.
4. ☐ **Firebase:** console.firebase.google.com (Gmail se login).
5. ☐ **Google Play Console:** play.google.com/console → Developer account banao. Pehle Step 11.1 padho (Personal ya Organization).
6. ☐ (Optional) **Domain:** GoDaddy / Hostinger / Namecheap se `madinapowertools.in` jaisa domain.

---

## 2. Supabase project ☐

### 2.1 Project banao
1. supabase.com → **New project**.
2. Name: `madina-power-tools`. Region: **South Asia (Mumbai)**.
3. **Database password**: "Generate a password" dabao, aur ise **copy karke safe jagah rakho**. Ye baad mein GitHub secret `SUPABASE_DB_PASSWORD` banega.
4. Plan: Pro (recommended) ya Free. **Create**. 2 minute rukna.

### 2.2 Ye 5 cheezein copy karke ek notepad mein rakho

| Naam | Kahan milega |
|---|---|
| **Project ref** | Project Settings → General → **Project ID** (20 letters, jaise `abcdefghijklmnopqrst`) |
| **Project URL** | Project Settings → API (Data API) → `https://<project-ref>.supabase.co` |
| **anon key** | Project Settings → API Keys → **Legacy API keys** tab → `anon` `public` |
| **service_role key** | Same jagah → `service_role` `secret` → Reveal. ⚠️ **Ye kisi ko mat dena, app mein kabhi mat daalna.** Sirf Vercel mein jayega |
| **Access token** | Upar right mein apna photo → Account → **Access Tokens** → Generate new token (naam: `github-deploy`) |

### 2.3 Login (Auth) settings
Supabase left menu → **Authentication**:

1. ☐ **Sign In / Providers → Email**:
   - Enable Email provider: **ON**
   - Confirm email: **ON**
   - Secure email change: **ON**
   - Email OTP length: **6**
   - Email OTP expiration: **600** seconds
2. ☐ **Passwords** (Policies / Password security):
   - Minimum length: **8**
   - Password requirements: **Letters and digits**
3. ☐ **Rate limits**: token verifications **30**, sign-ups/sign-ins **30**. (Email ka rate limit custom SMTP lagne ke baad badhta hai, use **30/hour** rakho.)
4. ☐ **Emails → Templates**: GitHub par repo mein `supabase/templates/` folder kholo, har file ka poora text copy karke yahan paste karo:

   | Template | File | Subject |
   |---|---|---|
   | Confirm signup | `confirm_signup.html` | `Your code / आपका कोड / మీ కోడ్` |
   | Reset password | `recovery.html` | `Reset password / पासवर्ड बदलें / పాస్‌వర్డ్ మార్చండి` |
   | Invite user | `invite.html` | `You are invited / आपको जोड़ा गया है` |

5. ☐ **Emails → SMTP Settings**: ye Step 3 (Brevo) ke baad bharna.
6. ☐ **URL Configuration**: ye Step 5 (Vercel) ke baad bharna.
7. **CAPTCHA ko abhi OFF hi rakho.** App mein abhi CAPTCHA nahi bana hai; ON karoge to signup band ho jayega.

---

## 3. Brevo (email) ☐

1. ☐ **Sender / domain verify karo** (Brevo → Senders, Domains & Dedicated IPs):
   - **Domain hai to (best):** Domains → Add domain → jo DNS records (SPF, DKIM, DMARC) Brevo bataye, wo apne domain ke DNS mein daal do → Verify. Sender banao: `orders@madinapowertools.in`.
   - **Domain nahi hai to:** Senders → Add sender → apni Gmail. ⚠️ Gmail sender se email kabhi-kabhi spam mein jati hai.
2. ☐ **SMTP key**: SMTP & API → **SMTP** tab → Generate a new SMTP key. Wahan **Login** (jaise `xxxx@smtp-brevo.com`) aur key dono copy karo.
3. ☐ **API key**: SMTP & API → **API Keys** → Generate (naam `supabase`). `xkeysib-...` jaisa hoga. Ye GitHub secret `BREVO_API_KEY` banega.
4. ☐ Ab Supabase → Authentication → Emails → **SMTP Settings** → Enable custom SMTP:
   - Sender email: `orders@madinapowertools.in` (jo verify kiya)
   - Sender name: `Madina Power Tools`
   - Host: `smtp-relay.brevo.com`, Port: `587`
   - Username: Brevo ka SMTP **Login**, Password: **SMTP key**
   - Save.

---

## 4. Firebase (push notifications) ☐

1. ☐ console.firebase.google.com → **Create a project** → naam `Madina Power Tools` → Google Analytics: off kar sakte ho → Create.
2. ☐ Project ke home par **Android** icon → Android package name: **`in.madinapowertools.app`** (bilkul yahi) → App nickname: Madina → **Register app**.
3. ☐ **Download google-services.json** → save karo. Baaki steps (SDK add) **skip** karo: wo code mein pehle se hai.
4. ☐ ⚙️ Project settings → **Service accounts** → **Generate new private key** → ek `.json` file download hogi. Ye GitHub secret `FIREBASE_SERVICE_ACCOUNT` banegi. ⚠️ Ye bhi secret hai, kisi ko mat dena.
5. ☐ Project settings → **Cloud Messaging**: "Firebase Cloud Messaging API (V1)" **Enabled** hona chahiye (naye project mein hota hai).

---

## 5. GitHub secrets daalo ☐

GitHub → `Ayush8555/power_tools` → **Settings** → **Secrets and variables** → **Actions** → **New repository secret**.
Har secret ka naam **bilkul same** likhna (capital letters). Repo public hai, par secrets kisi ko nahi dikhte.

### Database deploy ke liye

| Secret ka naam | Value |
|---|---|
| `SUPABASE_PROJECT_REF` | Step 2.2 ka Project ref (20 letters) |
| `SUPABASE_ACCESS_TOKEN` | Step 2.2 ka Access token |
| `SUPABASE_DB_PASSWORD` | Step 2.1 ka database password |
| `BREVO_API_KEY` | Step 3.3 ki API key (`xkeysib-...`) |
| `MAIL_FROM` | `Madina Power Tools <orders@madinapowertools.in>` (verified sender) |
| `FIREBASE_SERVICE_ACCOUNT` | Step 4.4 ki `.json` file Notepad mein kholo → **poora text** copy → paste |

### App (AAB) build ke liye

| Secret ka naam | Value |
|---|---|
| `SUPABASE_URL` | Step 2.2 ka Project URL (`https://....supabase.co`) |
| `SUPABASE_ANON_KEY` | Step 2.2 ki **anon** key (service_role **nahi**: galat key daali to build khud ruk jayega) |
| `GOOGLE_SERVICES_JSON` | Step 4.3 ki `google-services.json` Notepad mein kholo → poora text paste |
| `ANDROID_KEY_PASSWORD` | Maine jo `key.properties` file bheji thi, usme `storePassword=` ke baad wala text (sirf password) |
| `UPLOAD_KEYSTORE_BASE64` | `madina-upload.jks` file ka base64 text (neeche dekho kaise) |
| `SENTRY_DSN` | Optional, khaali chhod sakte ho |

**`madina-upload.jks` ka base64 kaise banaye:**

Windows: `madina-upload.jks` wale folder mein Shift + Right click → "Open PowerShell window here" → ye chalao (text clipboard mein copy ho jayega, phir GitHub mein paste karo):

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("$PWD\madina-upload.jks")) | Set-Clipboard
```

Mac: Terminal mein us folder mein jao aur chalao:

```bash
base64 -i madina-upload.jks | pbcopy
```

> `key.properties` mein `storeFile=` ke aage jo path likha hai wo mere computer ka hai, use ignore karo. GitHub ko sirf password chahiye.

---

## 6. Database live par daalo (button dabao) ☐

1. GitHub → repo → **Actions** tab. Pehli baar ho to "I understand my workflows, go ahead and enable them" dabao.
2. Left mein **Supabase deploy** → **Run workflow** → branch `main` → **Run workflow**.
3. 3–5 minute. Hara ✅ aana chahiye. Ye kaam karta hai:
   - pg_cron + pg_net (scheduled jobs) on,
   - saari database migrations (0001 se 0026: tables, security rules, **486 products ka catalogue**, policy pages),
   - 5 server functions deploy,
   - function secrets set, aur database ko functions ka address dena.
4. Last step "Summary" mein `products: 486` dikhna chahiye.

❌ Lal aaye to: us step ko kholo, error copy karke mujhe bhejo.

> Demo data (nakli prices, demo logins) live par **kabhi nahi** jata. Ye sirf local testing ke liye hai.

### 6.1 Pehla owner login banao ☐
1. Supabase → Authentication → **Users** → **Add user** → **Create new user**:
   - Email: owner ki asli email, Password: strong password, **Auto Confirm User: ✓** → Create.
2. Supabase → **SQL Editor** → New query → ye paste karo (email aur naam apna daalo) → **Run**:

```sql
insert into public.admins(auth_user_id, name, email, role)
select id, 'Owner ka naam', email, 'owner' from auth.users where email = 'owner@email.com';
```

"Success. 1 row" aana chahiye.

---

## 7. Admin panel (Vercel) ☐

1. ☐ vercel.com → **Add New… → Project** → GitHub repo `power_tools` → **Import**.
2. ☐ **Root Directory**: Edit → `admin` select karo. Framework: Next.js (khud aa jayega).
3. ☐ **Environment Variables** (3 daalo):

   | Name | Value |
   |---|---|
   | `NEXT_PUBLIC_SUPABASE_URL` | Project URL |
   | `NEXT_PUBLIC_SUPABASE_ANON_KEY` | anon key |
   | `SUPABASE_SERVICE_ROLE_KEY` | service_role key (sirf yahan) |

4. ☐ **Deploy**. 2–3 minute. Panel ka address milega, jaise `https://madina-power-tools.vercel.app`.
5. ☐ (Optional) Apna domain: Vercel → Project → Settings → Domains → `admin.madinapowertools.in` add karo aur jo DNS record bataye wo daalo.

**Ab panel ka address 3 jagah daalo:**

6. ☐ Supabase → Authentication → **URL Configuration**:
   - Site URL: `https://<panel address>`
   - Redirect URLs → Add: `https://<panel address>/staff-invite`
7. ☐ Panel kholo → owner email/password se login → **Settings**:
   - **Shop**: Shop name, GSTIN, Address, **Support phone**, **Support WhatsApp**, Logo. (Privacy Policy aur Terms mein yahi contact dikhta hai, isliye sahi bharna.)
   - **Email alerts**: Owner email, **Admin panel web address** = `https://<panel address>`, Send alert emails ON.
   - **Orders and prices**: Minimum order value, low-stock level, wagaira apne hisaab se.
   - Save.
8. ☐ Ye 3 pages browser mein khol ke dekho (Play Store ko yahi chahiye):
   - `https://<panel address>/privacy`
   - `https://<panel address>/terms`
   - `https://<panel address>/delete-account`

Aage jab bhi code `main` par update hoga, Vercel panel khud dobara deploy kar dega.

---

## 8. Dukaan ka data bharo ☐

1. ☐ **Admin users**: Panel → Admin Users → manager / dispatch staff add karo (panel ek baar temporary password dikhata hai).
2. ☐ **Wholesale prices**: Products / Stock → **Excel export** → Category 1/2/3 ke rate bharo → **Excel import**.
3. ☐ **Stock**: Stock page → Excel import ya ek-ek karke.
4. ☐ Product photos (jo chahiye) upload karo.
5. ☐ Staff ke liye: `docs/STAFF_GUIDE.pdf`.

---

## 9. App banao (AAB + APK) ☐

1. GitHub → **Actions** → **Android release (AAB + APK)** → **Run workflow**:
   - Version: `1.0.0`
   - Build number: `1` (har naye upload par 1 badhao: 2, 3, 4…)
2. 15–20 minute. Ye pehle app ke tests chalata hai, phir AAB aur APK banata hai aur check karta hai ki dono tumhari upload key se signed hain.
3. Hara ✅ hone par run kholo → neeche **Artifacts** → `madina-power-tools-1.0.0-1` download → zip kholo. Isme 2 file hain:
   - **`app-release.aab`**: Play Store par upload karne ke liye.
   - **`madina-power-tools.apk`**: Play Store se pehle **seedha phone par install** karne ke liye.

### APK seedha phone par (Play Store launch se pehle)

1. `madina-power-tools.apk` phone par bhejo (WhatsApp "Document" se, Google Drive, ya USB cable).
2. Phone par file kholo → "Install unknown apps" ki permission maange to us app (File Manager/WhatsApp/Drive) ko **Allow** karo → **Install**.
3. Play Protect warning aaye ("unknown developer") to **More details → Install anyway**. Ye normal hai, kyunki app abhi Play Store par nahi hai.
4. Staff ya customers ko bhi yahi file de sakte ho.

> ⚠️ Jab app Play Store par aa jaaye: Google Play apni key se app sign karta hai, isliye APK wala app aur Play Store wala app alag maane jaate hain. Play Store se install karne se pehle **APK wala app uninstall** karo. Data server par hai, kuch nahi jayega, bas dobara login karna hoga.

---

## 10. Live system ka test (Play Store se pehle) ☐

AAB phone par seedha install nahi hota, par APK hota hai (Step 9). APK se ya Step 11.3 (Internal testing) se apne phone par app lo, phir ye sab check karo:

- ☐ Naya retail signup → **email par 6-digit code aaya** → login hua
- ☐ Product search, price dikha, booking ki
- ☐ Panel mein booking dikhi, **owner ko email alert** aaya
- ☐ Booking confirm → challan banaya → **phone par notification aaya** → challan PDF khula
- ☐ Dealer signup → panel mein approve → app mein wholesale price dikha
- ☐ Forgot password → code aaya → naya password chala
- ☐ Owner (dealer) ne **My User List** se staff add kiya → staff ko email aaya → `/staff-invite` par Join → staff ne firm dekhi
- ☐ Profile photo upload → app aur panel dono mein dikhi
- ☐ Profile → Delete my account → panel → Settings → Account deletion mein request aayi
- ☐ Agle din subah 9 baje owner ko stock summary email aayi

Kuch bhi fail ho to screenshot ke saath mujhe batao.

---

## 11. Google Play Store ☐

### 11.1 Developer account
- **Organization account (recommended):** dukaan ka **D-U-N-S number** chahiye (dnb.com se free, 1–4 hafte). Fayda: seedha Production mein ja sakte ho.
- **Personal account:** jaldi ban jata hai, par Production se pehle **12 testers × 14 din** Closed testing zaroori hai.
- $25 fees + ID verification.

### 11.2 App banao
Play Console → **Create app**:
- App name: `Madina Power Tools`, Language: English (India), App, **Free** → Create.

Ab left menu ke saare form bharo. **Har jawab repo mein ready hai**, bas copy-paste:

| Play Console mein | Repo ki file |
|---|---|
| Main store listing (naam, description, Hindi listing) | `store/play/listing.md` |
| Icon, feature graphic, 8 screenshots | `store/play/graphics/` |
| Privacy policy, App access, Ads, Content rating, Target audience, News, Gov, Financial, Health, **Account deletion** | `store/play/app-content.md` |
| Data safety | `store/play/data-safety.md` |
| Poori checklist | `store/play/README.md` |

Jahan `<admin domain>` likha hai wahan apna panel address daalo (jaise `madina-power-tools.vercel.app`).

**Review ke liye login (App access):** live app mein 2 account banao (`store/play/app-content.md`, section 2): ek retail, ek dealer (dealer ko panel se approve karo). Inka email/password Play Console mein daalo.

### 11.3 Internal testing (pehle apne logon ke saath)
1. Testing → **Internal testing** → Testers tab → email list banao (apni + 2–3 logon ki Gmail).
2. **Create new release** → **Play App Signing**: "Use Google-generated key" (default) → Continue.
3. `app-release.aab` upload → Release notes (`store/play/listing.md` mein hai) → Save → Review → **Start rollout**.
4. Testers tab mein "Copy link" → wo link phone par kholo → app install hogi. Ab Step 10 ka test karo.

### 11.4 Production
- Personal account: pehle **Closed testing** mein 12 testers ko 14 din, phir "Apply for production".
- Organization account: seedha Production → Create new release → same AAB (ya naya build number) → Review → Rollout.
- Google review: 2–7 din.

---

## 12. Baad mein update kaise karein

| Kya badla | Kya karna hai |
|---|---|
| Panel ka code | Kuch nahi: `main` par push hote hi Vercel khud deploy karega |
| Database (nayi migration) | Actions → **Supabase deploy** → Run |
| App | Actions → **Android release (AAB + APK)** → naya Version (jaise `1.0.1`) aur **build number 1 badha ke** → AAB Play Console mein naye release mein upload |
| Purani app band karni ho | Panel → Settings → App → **Minimum app version** |
| Dukaan band / maintenance | Panel → Settings → App → **Maintenance message** |

---

## 13. Safe rakhne wali cheezein 🔒

| Cheez | Kahan rakho | Kho gayi to |
|---|---|---|
| `madina-upload.jks` + password | Google Drive + pendrive (2 jagah) | Play Console support se upload key reset karwani padegi (kuch din lagte hain) |
| Supabase DB password, service_role key | Password manager | Supabase mein reset ho sakta hai |
| Firebase service account JSON | Password manager | Naya generate karo, GitHub secret update, Supabase deploy dobara |

**Kabhi mat karna:** service_role key / jks / passwords kisi ko WhatsApp par bhejna, GitHub code mein daalna, ya app mein daalna.

---

## 14. Kuch galat ho to

| Problem | Kya dekho |
|---|---|
| Signup ka code nahi aaya | Spam folder; Supabase SMTP settings; Brevo mein sender verified hai; Brevo → Logs |
| Notification nahi aaya | Phone par app ki notification permission; `GOOGLE_SERVICES_JSON` aur `FIREBASE_SERVICE_ACCOUNT` **same Firebase project** ke hon; Supabase deploy dobara chalao |
| Owner ko email alert nahi aaya | Panel → Settings → Email alerts → Owner email + "Send alert emails" ON; `MAIL_FROM` verified sender hai |
| Staff invite ka link nahi khula | Supabase Redirect URLs mein `/staff-invite`; Panel → Settings → Admin panel web address |
| AAB build lal | Actions run kholo → lal step → error padho (secret missing / galat password saaf likha aata hai) |
| Play: "Version code 1 has already been used" | Build number badha ke dobara build karo |
| Supabase deploy lal | Lal step ka error copy karke mujhe bhejo |

---

*Technical details (developers ke liye): `README.md`, `app/README.md`, `DECISIONS.md`, `store/play/README.md`.*
