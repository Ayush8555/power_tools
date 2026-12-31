# Madina Power Tools: Live karne ki poori guide (A to Z)

Is guide mein shuru se lekar Play Store tak har step hai. Isi order mein chalo.
Har step ke aage ☐ hai: kaam hone par tick lagate jao.

**Teen hisse, teen jagah:**
- **Backend** (database, login, photos, server functions): tumhara apna **server (VPS)**, open-source Supabase se. Supabase.com ka account **nahi** chahiye.
- **Admin panel** (website): **Vercel** par. Abhi `madina-power-tools.vercel.app` jaise free address par; domain lene ke baad wahi Vercel par jod dena.
- **App**: customers ke **phone** par (Play Store se, aur launch se pehle APK se). App ko kisi hosting ki zaroorat nahi: wo seedha server se baat karti hai.
  Laptop / computer ke liye wahi app **web version** mein bhi: ek aur Vercel project (Step 7.4).

**Kya chahiye:** ek laptop/computer (Windows ya Mac), Chrome, tumhara GitHub account (Ayush8555), ek Gmail aur ek VPS. Domain abhi optional hai (Step 2.2).
Server par sirf **2 command** chalani hain; baaki setup script khud karegi. App ka build GitHub khud karega (GitHub Actions se).

**Kitna time:** accounts + server + Vercel setup mein 3–4 ghante. Play Store review mein 2–7 din.

---

## 0. Pehle samjho: kya kahan chalega

| Hissa | Kahan chalega | Kaam |
|---|---|---|
| Database, login, photos | **Tumhara VPS** | Saara data, customer login, email code |
| Server functions | **Tumhara VPS** | Notification bhejna, staff invite, owner ko email |
| HTTPS (🔒 lock) | **Tumhara VPS** (Let's Encrypt, free) | Certificate khud banta aur renew hota hai |
| Backup | **Tumhara VPS** | Roz raat 2:30 baje database + photos ka backup |
| Admin panel (website) | **Vercel** (vercel.com) | Dukaan ka panel + Privacy / Terms / Delete-account pages. `main` par push hote hi khud update |
| Email (code, alerts) | **Brevo** (brevo.com) | Signup code, password reset, owner alerts |
| Push notifications | **Firebase** (Google) | Phone par notification |
| App | **Google Play Store** (+ APK) | Customers download karenge. App server se seedha baat karti hai |
| Build + update | **GitHub Actions** | AAB + APK banana, server update karna (button dabao, ho jayega) |

```
 Customer ki app (phone) ──┐
                           ├──►  https://api.<domain>  =  tumhara VPS  (database, login, photos, functions)
 Admin panel (Vercel) ─────┘
```

### Kharcha

| Cheez | Kharcha | Note |
|---|---|---|
| VPS (4 GB RAM, 2 CPU, 50 GB) | ≈ ₹500–1,500/mahina | Hostinger KVM 2, DigitalOcean, Hetzner, AWS Lightsail jaise. **India (Mumbai) region** lo to app tez chalega |
| Vercel | Free (Hobby) abhi ke liye | Hobby plan ki shart "non-commercial use" hai. Dukaan ka kaam badhe to Pro ($20/mahina) le lena |
| Domain (jaise `madinapowertools.in`) | ≈ ₹800/saal | Abhi optional, par **jaldi lena best** (Step 2.2 padho) |
| Google Play Console | $25 (≈ ₹2,100) ek baar | Zaroori |
| Brevo | Free (300 email/din) | Shuru ke liye kaafi |
| Firebase | Free | Push notifications free hain |

---

## 1. Accounts banao ☐

Har jagah **dukaan ki ek hi Gmail** use karo (jaise `madinapowertools@gmail.com`), taaki sab ek jagah rahe. Password ek notebook/password manager mein likh lo.

1. ☐ **VPS:** kisi bhi company se (Step 2.1 dekho).
2. ☐ **Vercel:** vercel.com → Sign up → **Continue with GitHub** (Ayush8555).
3. ☐ **Brevo:** brevo.com → Sign up free.
4. ☐ **Firebase:** console.firebase.google.com (Gmail se login).
5. ☐ **Google Play Console:** play.google.com/console → Developer account banao. Pehle Step 11.1 padho (Personal ya Organization).
6. ☐ (Abhi ya baad mein) **Domain:** GoDaddy / Hostinger / Namecheap se `madinapowertools.in` jaisa domain.

---

## 2. Server (VPS) aur domain ☐

### 2.1 VPS lo
1. ☐ VPS company ki website par **Ubuntu 24.04** (ya 22.04) wala server lo:
   - RAM **4 GB** ya zyada, CPU **2**, Disk **50 GB** ya zyada.
   - Region: **India / Mumbai** (agar ho).
2. ☐ Server banne ke baad 2 cheezein notepad mein likh lo:
   - Server ka **IP address** (jaise `203.0.113.25`)
   - **root password** (ya jo SSH key unhone di)

### 2.2 Server ka naam (API address)
App aur panel server ko ek **naam** se dhoondhte hain (jaise `api.madinapowertools.in`). Ye naam **app ke andar likha jata hai**, isliye:

**A) Domain hai / abhi le sakte ho (best):** domain company (GoDaddy / Hostinger / Namecheap) → apna domain → **DNS / Manage DNS** → **Add record**:

| Type | Name / Host | Value / Points to | TTL |
|---|---|---|---|
| `A` | `api` | Server ka IP | Default |

DNS lagne mein 5 minute se 1 ghanta lagta hai. Check: computer par Command Prompt / Terminal mein `ping api.madinapowertools.in` → server ka IP dikhna chahiye.

**B) Domain abhi nahi:** kuch mat karo. Setup (Step 5) mein Enter dabane par free naam mil jayega, jaise `api.203-0-113-25.sslip.io` (IP ke dots ki jagah `-`). HTTPS isme bhi chalta hai.

> Baad mein domain loge to server par ek command se naya naam lag jata hai (Step 12), aur **purana naam bhi chalta rehta hai**, taaki jinke phone mein purani app hai unki app band na ho. Bas naye naam ke saath app ka naya build banana padega. Isliye Play Store par app daalne **se pehle** domain le lena sabse achha hai.

Admin panel ke liye DNS abhi **nahi** chahiye: wo Vercel par hai. Domain lene ke baad Step 7.3 dekho.

### 2.3 Server par login karo
- **Windows:** Start → "PowerShell" kholo. **Mac:** Terminal kholo.
- Ye likho (IP apna) aur Enter:

```bash
ssh root@203.0.113.25
```

- Pehli baar "Are you sure you want to continue connecting" pooche to `yes` likho. Phir root password daalo (type karte waqt dikhega nahi, normal hai).
- `root@...:~#` jaisa dikhe to tum server ke andar ho.

> Server company ne `root` ki jagah `ubuntu` jaisa user diya ho to `ssh ubuntu@IP` se login karo, aur aage ki har command se pehle `sudo` lagana.

---

## 3. Brevo (email) ☐

1. ☐ **Sender / domain verify karo** (Brevo → Senders, Domains & Dedicated IPs):
   - **Domain hai to (best):** Domains → Add domain → jo DNS records (SPF, DKIM, DMARC) Brevo bataye, wo apne domain ke DNS mein daal do (Step 2.2 wali jagah) → Verify. Sender banao: `orders@madinapowertools.in`.
   - **Domain abhi nahi:** Senders → Add sender → apni Gmail. ⚠️ Gmail sender se email kabhi-kabhi spam mein jati hai; domain lene ke baad sender badal dena (Step 12).
2. ☐ **SMTP key**: SMTP & API → **SMTP** tab → Generate a new SMTP key. Wahan **Login** (jaise `xxxx@smtp-brevo.com`) aur key dono copy karo.
3. ☐ **API key**: SMTP & API → **API Keys** → Generate (naam `madina-server`). `xkeysib-...` jaisa hoga.

Ye 4 cheezein (SMTP login, SMTP key, sender email, API key) Step 5 mein server setup poochega.

---

## 4. Firebase (push notifications) ☐

1. ☐ console.firebase.google.com → **Create a project** → naam `Madina Power Tools` → Google Analytics: off kar sakte ho → Create.
2. ☐ Project ke home par **Android** icon → Android package name: **`in.madinapowertools.app`** (bilkul yahi) → App nickname: Madina → **Register app**.
3. ☐ **Download google-services.json** → save karo. Baaki steps (SDK add) **skip** karo: wo code mein pehle se hai. Ye GitHub secret `GOOGLE_SERVICES_JSON` banegi (Step 6).
4. ☐ ⚙️ Project settings → **Service accounts** → **Generate new private key** → ek `.json` file download hogi. Ise server setup (Step 5) mein paste karna hai. ⚠️ Ye secret hai, kisi ko mat dena.
5. ☐ Project settings → **Cloud Messaging**: "Firebase Cloud Messaging API (V1)" **Enabled** hona chahiye (naye project mein hota hai).

---

## 5. Server setup (ek baar) ☐

Step 2.3 ki tarah server par login karo, phir ye **2 command** ek-ek karke chalao:

```bash
git clone https://github.com/Ayush8555/power_tools.git /opt/madina
```

```bash
sudo bash /opt/madina/deploy/vps/setup.sh
```

Script kuch sawal poochegi. Jawab type karo aur Enter:

| Sawal | Kya daalna hai |
|---|---|
| API address | `api.madinapowertools.in` (Step 2.2 A). Domain nahi hai to sirf **Enter** (Step 2.2 B) |
| Your email | Apni Gmail (HTTPS certificate ke notice ke liye) |
| Admin panel: vercel or server | Sirf **Enter** (`vercel`) |
| Panel address on Vercel | Sirf **Enter**. Vercel ka asli address Step 7 mein milega |
| Brevo SMTP login | Step 3.2 ka Login (`xxxx@smtp-brevo.com`) |
| Brevo SMTP key | Step 3.2 ki key |
| Sender email | Step 3.1 ka verified sender (`orders@madinapowertools.in`) |
| Brevo API key | Step 3.3 (`xkeysib-...`) |
| Firebase service account | Step 4.4 ki `.json` file Notepad mein kholo → **Ctrl+A, Ctrl+C** → terminal mein **right-click** (paste) → Enter |
| Owner's name / email / password | **Admin panel ka pehla owner login**. Password 8+ characters, letter + number |

Phir 10–15 minute rukna. Script khud ye sab karegi:

- Docker, firewall (sirf 22, 80, 443 khule) aur 2 GB swap,
- saare password aur keys khud banana (sirf server par: `/opt/madina-data/.env`),
- database, login, photos, live updates aur server functions chalu karna,
- saari database migrations (0001 se 0033: tables, security rules, **486 products ka catalogue**, policy pages) aur catalogue ki photos,
- HTTPS certificate (Let's Encrypt),
- roz raat 2:30 baje backup,
- owner login,
- GitHub ke liye deploy key.

Aakhir mein **"All set."** dikhna chahiye. ✅

❌ Lal ✗ aaye to: poora message copy karke mujhe bhejo.

**Check karo:** Chrome mein `https://<API address>/auth/v1/health` kholo (jaise `https://api.madinapowertools.in/auth/v1/health`) → `"name":"GoTrue"` wala text dikhna chahiye, aur address bar mein 🔒.

> "does not answer yet" warning aaye to DNS (Step 2.2) abhi nahi laga. 15–30 minute baad `sudo bash /opt/madina/deploy/vps/update.sh` dobara chalao.

### 5.1 GitHub aur Vercel ke liye values nikaalo ☐
Server par ye chalao:

```bash
sudo cat /opt/madina-data/KEYS_TO_COPY.txt
```

Isme 2 hisse hain:
- **GitHub** ke liye: `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `VPS_HOST`, `VPS_SSH_KEY` (Step 6)
- **Vercel** ke liye: `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY` (Step 7)

Terminal mein mouse se select karte hi copy ho jata hai (Windows PowerShell mein select karke **right-click**).

> ⚠️ `SUPABASE_SERVICE_ROLE_KEY` sabse bada secret hai: sirf Vercel mein daalna, kahin aur nahi. `VPS_SSH_KEY` sirf server update kar sakti hai, server ka control nahi deti; phir bhi kisi ko mat dena.

---

## 6. GitHub secrets daalo ☐

GitHub → `Ayush8555/power_tools` → **Settings** → **Secrets and variables** → **Actions** → **New repository secret**.
Har secret ka naam **bilkul same** likhna (capital letters). Repo public hai, par secrets kisi ko nahi dikhte.

### Server update ke liye

| Secret ka naam | Value |
|---|---|
| `VPS_HOST` | `KEYS_TO_COPY.txt` se (server ka IP) |
| `VPS_SSH_KEY` | `KEYS_TO_COPY.txt` ke aakhir se: `-----BEGIN OPENSSH PRIVATE KEY-----` se `-----END OPENSSH PRIVATE KEY-----` tak **poora**, dono lines samet |

### App (AAB + APK) build ke liye

| Secret ka naam | Value |
|---|---|
| `SUPABASE_URL` | `KEYS_TO_COPY.txt` se (`https://api.madinapowertools.in`) |
| `SUPABASE_ANON_KEY` | `KEYS_TO_COPY.txt` se (anon key; ye public key hai, app mein jaati hai) |
| `GOOGLE_SERVICES_JSON` | Step 4.3 ki `google-services.json` Notepad mein kholo → poora text paste |
| `ANDROID_KEY_PASSWORD` | Maine jo `key.properties` file bheji thi, usme `storePassword=` ke baad wala text (sirf password) |
| `UPLOAD_KEYSTORE_BASE64` | `madina-upload.jks` file ka base64 text (neeche dekho kaise) |
| `SENTRY_DSN` | Optional, khaali chhod sakte ho |

> Naam `SUPABASE_...` isliye hai kyunki server par open-source Supabase hi chal raha hai. Ye supabase.com ka account **nahi** hai.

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

### 6.1 "VPS deploy" button check karo ☐
1. GitHub → repo → **Actions** tab. Pehli baar ho to "I understand my workflows, go ahead and enable them" dabao.
2. Left mein **VPS deploy** → **Run workflow** → branch `main` → **Run workflow**.
3. 5–10 minute. Hara ✅ aana chahiye. Log mein "database changes: 0 new, 33 already there" aur "Done" dikhega.

---

## 7. Admin panel (Vercel) ☐

### 7.1 Vercel par panel daalo
1. ☐ vercel.com → **Add New… → Project** → GitHub repo `power_tools` → **Import**.
2. ☐ **Project Name**: `madina-power-tools`.
3. ☐ **Root Directory**: Edit → `admin` select karo. Framework: Next.js (khud aa jayega).
4. ☐ **Environment Variables**: Step 5.1 ki file ke **Vercel** wale hisse se ye 3 daalo:

   | Name | Value |
   |---|---|
   | `NEXT_PUBLIC_SUPABASE_URL` | `https://api.madinapowertools.in` (jo tumhara API address hai) |
   | `NEXT_PUBLIC_SUPABASE_ANON_KEY` | anon key |
   | `SUPABASE_SERVICE_ROLE_KEY` | service role key (sirf yahan) |

5. ☐ **Deploy**. 2–3 minute. Panel ka address milega, jaise `https://madina-power-tools.vercel.app`. Kholo → owner email/password (Step 5) se login → Dashboard dikhna chahiye. ✅

Aage jab bhi code `main` par push hoga, Vercel panel khud dobara deploy kar dega.

### 7.2 Panel ka address server ko batao ☐
Staff invite email ka link panel par khulta hai, isliye server ko panel ka address pata hona chahiye. Server par:

```bash
sudo bash /opt/madina/deploy/vps/scripts/set-key.sh PANEL_URL
```

Vercel wala address daalo (jaise `https://madina-power-tools.vercel.app`) → Enter.

Phir panel → **Settings**:
- ☐ **Shop**: Shop name, GSTIN, Address, **Support phone**, **Support WhatsApp**, Logo. (Privacy Policy aur Terms mein yahi contact dikhta hai, isliye sahi bharna.)
- ☐ **Email alerts**: Owner email, **Admin panel web address** = Vercel wala address, Send alert emails ON.
- ☐ **Orders and prices**: Minimum order value, low-stock level, wagaira apne hisaab se.
- Save.

Ye 3 pages browser mein khol ke dekho (Play Store ko yahi chahiye):
- `https://<panel address>/privacy`
- `https://<panel address>/terms`
- `https://<panel address>/delete-account`

### 7.3 Baad mein: apna domain panel par jodo
1. Vercel → Project → **Settings → Domains** → `admin.madinapowertools.in` add karo.
2. Vercel jo DNS record bataye (aam taur par `CNAME` `admin` → `cname.vercel-dns.com`) wo domain ke DNS mein daalo.
3. Server par `set-key.sh PANEL_URL` dobara chalao → `https://admin.madinapowertools.in`.
4. Panel → Settings → Email alerts → **Admin panel web address** bhi naya daalo.
5. Play Console mein Privacy policy / Delete account ke link naye address par badal do (purana `vercel.app` wala bhi chalta rahega).

### 7.4 Customer app laptop / computer par (web version) ☐
Wahi customer app browser mein bhi chalti hai: laptop, desktop, tablet. Same login, same cart, same bookings. Ye panel se **alag** Vercel project hai (same repo, folder `app`).

1. ☐ vercel.com → **Add New… → Project** → wahi GitHub repo `power_tools` → **Import**.
2. ☐ **Project Name**: `madina-shop` (address banega `https://madina-shop.vercel.app`; naam pehle se liya ho to koi aur, jaise `madina-power-tools-shop`).
3. ☐ **Root Directory**: Edit → `app` select karo. **Framework Preset**: `Other`. Build / Output / Install wale khaane khaali chhodo: `app/vercel.json` khud sab batata hai.
4. ☐ **Environment Variables** (yahi 2 zaroori):

   | Name | Value |
   |---|---|
   | `SUPABASE_URL` | panel wala hi API address (`NEXT_PUBLIC_SUPABASE_URL` jaisa) |
   | `SUPABASE_ANON_KEY` | panel wali hi anon key (`NEXT_PUBLIC_SUPABASE_ANON_KEY` jaisi) |
   | `SENTRY_DSN` | (optional) app wala Sentry DSN, crash report ke liye |

   ⚠️ Yahan **service role key kabhi mat daalna**. Web app ka code browser mein khulta hai; anon key public hoti hai, service key nahi.
5. ☐ **Deploy**. Pehli baar 3–5 minute lagte hain (Vercel Flutter download karta hai). Address khol ke dekho: loading ke baad Sign in page aana chahiye → customer account se login → Home. ✅

Aage jab `app/` folder mein kuch badlega aur `main` par push hoga, ye khud dobara deploy hoga (sirf panel badle to ye build skip karta hai).

**Customer ko kaise dena hai:** link bhejo (jaise `https://madina-shop.vercel.app`). Chrome / Edge mein address bar ke right side **Install** (⊕ / monitor wala) icon dabane se ye laptop par app ki tarah install ho jaati hai: apna icon, alag window, Start menu / Dock mein.

**Web version mein kya alag hai:**
- QR scan ka button nahi (laptop par camera se scan practical nahi); code ya naam se search karo.
- Push notifications nahi aate; Notifications page mein sab dikhta hai.
- Catalogue PDF seedha download hota hai (Downloads folder); upload kiye hue catalogue naye tab mein khulte hain.
- App update ka message nahi aata: web hamesha latest version kholta hai.

Baad mein apna domain (jaise `shop.madinapowertools.in`) jodna ho to 7.3 jaisa hi: Vercel → is project → Settings → Domains.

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
- ☐ Agle din server par backup bana: `sudo ls -lh /opt/madina-data/backups`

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

Jahan `<admin domain>` likha hai wahan apna panel address daalo (abhi `madina-powertools.vercel.app`, ya domain ke baad `admin.madinapowertools.in`).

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
| Admin panel ka code | Kuch nahi: `main` par push hote hi Vercel khud deploy karega |
| Database / server functions ka code | Actions → **VPS deploy** → Run (5–10 minute) |
| App | Actions → **Android release (AAB + APK)** → naya Version (jaise `1.0.1`) aur **build number 1 badha ke** → AAB Play Console mein naye release mein upload |
| Brevo / Firebase key badli | Server par `sudo bash /opt/madina/deploy/vps/scripts/set-key.sh FIREBASE_SERVICE_ACCOUNT` (JSON paste karo, Enter). Brevo ke liye naam `BREVO_API_KEY`, `SMTP_USER`, `SMTP_PASS`, `SMTP_SENDER_EMAIL` ya `MAIL_FROM` |
| Domain le liya (API ke liye) | DNS mein `A` record `api` → server IP (Step 2.2 A). Phir server par `sudo bash /opt/madina/deploy/vps/scripts/set-key.sh API_DOMAIN` → `api.madinapowertools.in`. Phir GitHub secret `SUPABASE_URL` aur Vercel ka `NEXT_PUBLIC_SUPABASE_URL` naye naam par badlo → Vercel **Redeploy** → app ka naya build (Step 9). Purana naam chalta rehta hai |
| Domain le liya (panel ke liye) | Step 7.3 |
| Naya owner login | `sudo bash /opt/madina/deploy/vps/scripts/make-owner.sh` (manager / dispatch staff panel ke **Admin Users** se) |
| Purani app band karni ho | Panel → Settings → App → **Minimum app version** |
| Dukaan band / maintenance | Panel → Settings → App → **Maintenance message** |
| Server ka Ubuntu update (mahine mein ek baar) | `sudo apt update && sudo apt upgrade -y && sudo reboot`. Reboot ke baad sab khud chalu ho jata hai |

**Firebase key setup ke time skip ki thi?** Upar wali `set-key.sh FIREBASE_SERVICE_ACCOUNT` command chalao. `.env` file kabhi delete mat karna: usme database ka password hai.


### Server kitne log utha sakta hai

2 CPU / 4 GB server par poora load test kiya gaya, **50,000 customers aur saal bhar ke orders (1.5 lakh orders, 4.5 lakh notifications) ke data ke saath**: customers app khol ke products dekhte, search karte, photo download karte, cart mein daalte aur order karte rahe; naye log sign-up karte rahe; 3 staff ka panel live chalta raha aur orders confirm karte rahe.

| Ek saath app chala rahe log | Nateeja |
|---|---|
| 500 tak | Bahut tez, koi error nahi (95% jawab 1/10 second se kam) |
| ~800–1000 | Sab theek, koi error nahi (95% jawab ~⅓ second mein) |
| ~1200 | Koi error nahi (95% jawab 1 second se kam) |
| ~1500 | Koi error nahi; server lagbhag full (CPU ~90%). Sab ek saath kholein (jaise offer push ke baad) to shuru ke minute mein kuch jawab 2–5 second le sakte hain. Is had tak pahuncho to 4 CPU / 8 GB plan lo |

RAM kabhi 2.2 GB se upar nahi gayi; CPU pehle bharta hai. Catalogue ki photos ek photo-cache se jaati hain (pehli baar ke baad seedhe disk se), isliye unka bojh na ke barabar hai. Shared CPU wale VPS par ~600 log ek saath maan ke chalo (ye roz ke hazaaron customers hote hain; 50,000 registered customers mein se ek waqt par itne kam hi hote hain). Bada karne ka time: server par `docker stats --no-stream` mein CPU lagataar 70%+ rahe to agla plan (4 CPU / 8 GB) lo; data wahi rehta hai.

Sabko ek saath offer bhejna (50,000 phone) ~10 minute mein poora hota hai: panel mein us message ka status tab tak "queued" dikhega, phir "sent".

### Dheema internet (2G / 3G)

App ko 4 tarah ki line pe check kiya gaya (tez, 3G, slow 3G, 2G):
- App dobara kholne par Home har line pe ~2 second mein dikhta hai (pichhla dekha hua turant, naya peeche se aata hai).
- 2G par bhi login, search, product, cart aur booking — har kaam 2–5 second mein.
- Line atak jaaye to app hamesha ghoomta nahi rehta: ~30 second mein "Internet dheema hai" aur Retry dikhta hai.
- Booking ke waqt net toot jaaye to app khud dekh leta hai ki booking ban gayi ya nahi — **ek hi booking banti hai**, kabhi do nahi.
- Net bilkul na ho to bhi app khulta hai (pichhla data dikhta hai); booking ke liye net chahiye, ye saaf likha aata hai.

Server wale sudhaar `update.sh` se aa jaate hain; app wale naye app build (AAB/APK, step 9) ke saath phone tak pahunchte hain.

---

## 13. Safe rakhne wali cheezein aur backup 🔒

| Cheez | Kahan rakho | Kho gayi to |
|---|---|---|
| `madina-upload.jks` + password | Google Drive + pendrive (2 jagah) | Play Console support se upload key reset karwani padegi (kuch din lagte hain) |
| Server ki `.env` file (`/opt/madina-data/.env`) | Password manager / pendrive | Isme database password aur saari keys hain. Naye server par restore ke liye **zaroori** |
| Vercel ka `SUPABASE_SERVICE_ROLE_KEY` | Sirf Vercel + server ki `.env` | Leak ho jaye to mujhe batao: server par nayi keys banti hain, phir Vercel, GitHub aur app update |
| Server ka root password | Password manager | VPS company ke panel se reset |
| Firebase service account JSON | Password manager | Naya generate karo, `.env` mein badlo, `update.sh` |

### Backup apne computer par lo (hafte mein ek baar) ☐
Server roz raat 2:30 baje backup banata hai aur 14 din rakhta hai. Par **server hi kharab ho gaya to backup bhi uske saath jayega**, isliye hafte mein ek baar apne computer par copy lo.
Apne computer ke PowerShell / Terminal mein (server ke andar **nahi**):

```bash
scp -r root@203.0.113.25:/opt/madina-data/backups ./madina-backups
```

```bash
scp root@203.0.113.25:/opt/madina-data/.env ./madina-backups/server.env
```

Ye folder Google Drive par bhi daal do.

### Backup se wapas laana (restore)
Server par (file ka naam `ls /opt/madina-data/backups` se dekho):

```bash
sudo bash /opt/madina/deploy/vps/scripts/restore.sh /opt/madina-data/backups/db_2027-01-05_0230.dump /opt/madina-data/backups/files_2027-01-05_0230.tar.gz
```

`YES` likhne par backup ke baad ka sab data hat jayega. **Naya server** ho to: Step 2 aur 5 ki tarah setup karo, par setup se pehle purani `.env` file `/opt/madina-data/.env` par rakh do (`sudo mkdir -p /opt/madina-data` phir `scp` se copy). Phir backup files copy karke restore chalao, aur DNS ko naye IP par badlo.

**Kabhi mat karna:** `.env` / `KEYS_TO_COPY.txt` / jks / passwords kisi ko WhatsApp par bhejna, GitHub code mein daalna, ya app mein daalna.

---

## 14. Kuch galat ho to

Server par logs dekhne ke liye (aakhri 100 line):

```bash
sudo bash /opt/madina/deploy/vps/scripts/dc.sh logs --tail 100 auth
```

`auth` ki jagah: `functions` (notification / email), `db` (database), `caddy` (HTTPS), `storage` (photos).
Sab services ka haal: `sudo bash /opt/madina/deploy/vps/scripts/dc.sh ps` (sab "Up" / "healthy" hone chahiye).

| Problem | Kya dekho |
|---|---|
| App / panel kuch load nahi kar rahe | `https://<API address>/auth/v1/health` khulta hai? `dc.sh ps`; DNS (Step 2.2) sahi IP par hai; `caddy` ke logs; `update.sh` dobara chalao |
| Panel ka page hi nahi khulta | Vercel → Project → **Deployments**: last wala lal to uska log; Environment Variables teeno sahi hain (badalne ke baad **Redeploy**) |
| Panel login par "Failed to fetch" | Vercel ka `NEXT_PUBLIC_SUPABASE_URL` sahi API address hai (`https://` ke saath, aakhir mein `/` nahi) → Redeploy |
| "Not secure" / certificate error | DNS sahi hai na? Port 80 aur 443 VPS company ke firewall mein bhi khule hon. `caddy` logs |
| Signup ka code nahi aaya | Spam folder; Brevo mein sender verified hai; Brevo → Logs; `auth` ke logs; `.env` mein SMTP login/key sahi hai |
| Notification nahi aaya | Phone par app ki notification permission; `GOOGLE_SERVICES_JSON` aur server wali Firebase JSON **same Firebase project** ki hon; `functions` logs |
| Owner ko email alert nahi aaya | Panel → Settings → Email alerts → Owner email + "Send alert emails" ON; `MAIL_FROM` verified sender hai; `functions` logs |
| Staff invite ka link nahi khula | Server par `set-key.sh PANEL_URL` = panel ka asli address; Panel → Settings → Admin panel web address bhi wahi |
| Disk bhar gayi | `df -h`; purane backups `/opt/madina-data/backups` mein; zyada disk wala plan lo |
| AAB build lal | Actions run kholo → lal step → error padho (secret missing / galat password saaf likha aata hai) |
| Play: "Version code 1 has already been used" | Build number badha ke dobara build karo |
| VPS deploy lal | Lal step ka error copy karke mujhe bhejo. "Permission denied (publickey)": `VPS_SSH_KEY` poora paste nahi hua |
| Database ka koi kaam (SQL) | `sudo bash /opt/madina/deploy/vps/scripts/sql.sh` (`\q` se bahar). Sirf mere bataye hue SQL chalana |

---

*Technical details (developers ke liye): `README.md`, `deploy/vps/`, `admin/vercel.json`, `app/README.md`, `DECISIONS.md`, `store/play/README.md`.*
