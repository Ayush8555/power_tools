# Madina Power Tools: Live karne ki poori guide (A to Z)

Is guide mein shuru se lekar Play Store tak har step hai. Isi order mein chalo.
Har step ke aage ☐ hai: kaam hone par tick lagate jao.

**Sab kuch tumhare apne server (VPS) par chalega.** Supabase.com ya Vercel ka koi account **nahi** chahiye:
database, login, photos, server functions aur admin panel, sab ek hi server par open-source software se chalte hain.

**Kya chahiye:** ek laptop/computer (Windows ya Mac), Chrome, tumhara GitHub account (Ayush8555), ek Gmail, ek VPS aur ek domain.
Server par sirf **2 command** chalani hain; baaki setup script khud karegi. App ka build GitHub khud karega (GitHub Actions se).

**Kitna time:** accounts + server setup mein 3–4 ghante. Play Store review mein 2–7 din.

---

## 0. Pehle samjho: kya kahan chalega

| Hissa | Kahan chalega | Kaam |
|---|---|---|
| Database, login, photos | **Tumhara VPS** | Saara data, customer login, email code |
| Server functions | **Tumhara VPS** | Notification bhejna, staff invite, owner ko email |
| Admin panel (website) | **Tumhara VPS** | Dukaan ka panel + Privacy / Terms / Delete-account pages |
| HTTPS (🔒 lock) | **Tumhara VPS** (Let's Encrypt, free) | Certificate khud banta aur renew hota hai |
| Backup | **Tumhara VPS** | Roz raat 2:30 baje database + photos ka backup |
| Email (code, alerts) | **Brevo** (brevo.com) | Signup code, password reset, owner alerts |
| Push notifications | **Firebase** (Google) | Phone par notification |
| App | **Google Play Store** | Customers download karenge |
| Build + update | **GitHub Actions** | AAB + APK banana, server update karna (button dabao, ho jayega) |

### Kharcha

| Cheez | Kharcha | Note |
|---|---|---|
| VPS (4 GB RAM, 2 CPU, 50 GB) | ≈ ₹500–1,500/mahina | Hostinger KVM 2, DigitalOcean, Hetzner, AWS Lightsail jaise. **India (Mumbai) region** lo to app tez chalega |
| Domain (jaise `madinapowertools.in`) | ≈ ₹800/saal | **Zaroori**: HTTPS aur app ke liye server ka naam chahiye |
| Google Play Console | $25 (≈ ₹2,100) ek baar | Zaroori |
| Brevo | Free (300 email/din) | Shuru ke liye kaafi |
| Firebase | Free | Push notifications free hain |

---

## 1. Accounts banao ☐

Har jagah **dukaan ki ek hi Gmail** use karo (jaise `madinapowertools@gmail.com`), taaki sab ek jagah rahe. Password ek notebook/password manager mein likh lo.

1. ☐ **VPS:** kisi bhi company se (Step 2.1 dekho).
2. ☐ **Domain:** GoDaddy / Hostinger / Namecheap se `madinapowertools.in` jaisa domain.
3. ☐ **Brevo:** brevo.com → Sign up free.
4. ☐ **Firebase:** console.firebase.google.com (Gmail se login).
5. ☐ **Google Play Console:** play.google.com/console → Developer account banao. Pehle Step 11.1 padho (Personal ya Organization).

---

## 2. Server (VPS) aur domain ☐

### 2.1 VPS lo
1. ☐ VPS company ki website par **Ubuntu 24.04** (ya 22.04) wala server lo:
   - RAM **4 GB** ya zyada, CPU **2**, Disk **50 GB** ya zyada.
   - Region: **India / Mumbai** (agar ho).
2. ☐ Server banne ke baad 2 cheezein notepad mein likh lo:
   - Server ka **IP address** (jaise `203.0.113.25`)
   - **root password** (ya jo SSH key unhone di)

### 2.2 Domain ko server se jodo (DNS)
Domain company (GoDaddy / Hostinger / Namecheap) → apna domain → **DNS / Manage DNS** → **Add record**. Ye **2 record** banao:

| Type | Name / Host | Value / Points to | TTL |
|---|---|---|---|
| `A` | `api` | Server ka IP | Default |
| `A` | `admin` | Server ka IP | Default |

Isse 2 address ban jayenge:

- `api.madinapowertools.in`: app aur panel isi se baat karte hain
- `admin.madinapowertools.in`: admin panel

DNS lagne mein 5 minute se 1 ghanta lagta hai. Check karne ke liye computer par Command Prompt / Terminal mein `ping api.madinapowertools.in` chalao: server ka IP dikhna chahiye.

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
   - Domains → Add domain → jo DNS records (SPF, DKIM, DMARC) Brevo bataye, wo apne domain ke DNS mein daal do (Step 2.2 wali jagah) → Verify.
   - Sender banao: `orders@madinapowertools.in`.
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
| API address | `api.madinapowertools.in` |
| Admin panel address | `admin.madinapowertools.in` |
| Your email | Apni Gmail (HTTPS certificate ke notice ke liye) |
| Brevo SMTP login | Step 3.2 ka Login (`xxxx@smtp-brevo.com`) |
| Brevo SMTP key | Step 3.2 ki key |
| Sender email | Step 3.1 ka verified sender (`orders@madinapowertools.in`) |
| Brevo API key | Step 3.3 (`xkeysib-...`) |
| Firebase service account | Step 4.4 ki `.json` file Notepad mein kholo → **Ctrl+A, Ctrl+C** → terminal mein **right-click** (paste) → Enter |
| Owner's name / email / password | **Admin panel ka pehla owner login**. Password 8+ characters, letter + number |

Phir 10–15 minute rukna. Script khud ye sab karegi:

- Docker, firewall (sirf 22, 80, 443 khule) aur 2 GB swap,
- saare password aur keys khud banana (sirf server par: `/opt/madina-data/.env`),
- database, login, photos, live updates, server functions aur admin panel chalu karna,
- saari database migrations (0001 se 0026: tables, security rules, **486 products ka catalogue**, policy pages) aur catalogue ki photos,
- HTTPS certificate (Let's Encrypt),
- roz raat 2:30 baje backup,
- owner login,
- GitHub ke liye deploy key.

Aakhir mein **"All set."** dikhna chahiye. ✅

❌ Lal ✗ aaye to: poora message copy karke mujhe bhejo.

**Check karo:** Chrome mein `https://admin.madinapowertools.in` kholo → owner email/password se login → Dashboard dikhna chahiye.

> "does not answer yet" warning aaye to DNS (Step 2.2) abhi nahi laga. 15–30 minute baad `sudo bash /opt/madina/deploy/vps/update.sh` dobara chalao.

### 5.1 GitHub ke liye values nikaalo ☐
Server par ye chalao:

```bash
sudo cat /opt/madina-data/GITHUB_SECRETS.txt
```

Isme 4 cheezein hain: `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `VPS_HOST`, `VPS_SSH_KEY`. Inko Step 6 mein GitHub mein daalna hai.
Terminal mein mouse se select karte hi copy ho jata hai (Windows PowerShell mein select karke **right-click**).

> `VPS_SSH_KEY` sirf server update kar sakti hai, server ka control nahi deti. Phir bhi kisi ko mat dena.

---

## 6. GitHub secrets daalo ☐

GitHub → `Ayush8555/power_tools` → **Settings** → **Secrets and variables** → **Actions** → **New repository secret**.
Har secret ka naam **bilkul same** likhna (capital letters). Repo public hai, par secrets kisi ko nahi dikhte.

### Server update ke liye

| Secret ka naam | Value |
|---|---|
| `VPS_HOST` | `GITHUB_SECRETS.txt` se (server ka IP) |
| `VPS_SSH_KEY` | `GITHUB_SECRETS.txt` se: `-----BEGIN OPENSSH PRIVATE KEY-----` se `-----END OPENSSH PRIVATE KEY-----` tak **poora**, dono lines samet |

### App (AAB + APK) build ke liye

| Secret ka naam | Value |
|---|---|
| `SUPABASE_URL` | `GITHUB_SECRETS.txt` se (`https://api.madinapowertools.in`) |
| `SUPABASE_ANON_KEY` | `GITHUB_SECRETS.txt` se (anon key; ye public key hai, app mein jaati hai) |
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
3. 5–10 minute. Hara ✅ aana chahiye. Log mein "database changes: 0 new, 26 already there" aur "Done" dikhega.

---

## 7. Admin panel settings ☐

1. ☐ `https://admin.madinapowertools.in` kholo → owner email/password se login → **Settings**:
   - **Shop**: Shop name, GSTIN, Address, **Support phone**, **Support WhatsApp**, Logo. (Privacy Policy aur Terms mein yahi contact dikhta hai, isliye sahi bharna.)
   - **Email alerts**: Owner email, **Admin panel web address** = `https://admin.madinapowertools.in`, Send alert emails ON.
   - **Orders and prices**: Minimum order value, low-stock level, wagaira apne hisaab se.
   - Save.
2. ☐ Ye 3 pages browser mein khol ke dekho (Play Store ko yahi chahiye):
   - `https://admin.madinapowertools.in/privacy`
   - `https://admin.madinapowertools.in/terms`
   - `https://admin.madinapowertools.in/delete-account`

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

Jahan `<admin domain>` likha hai wahan apna panel address daalo (jaise `admin.madinapowertools.in`).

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
| Panel / database / server functions ka code | Actions → **VPS deploy** → Run (5–10 minute) |
| App | Actions → **Android release (AAB + APK)** → naya Version (jaise `1.0.1`) aur **build number 1 badha ke** → AAB Play Console mein naye release mein upload |
| Brevo / Firebase key badli | Server par `sudo bash /opt/madina/deploy/vps/scripts/set-key.sh FIREBASE_SERVICE_ACCOUNT` (JSON paste karo, Enter). Brevo ke liye naam `BREVO_API_KEY`, `SMTP_USER`, `SMTP_PASS`, `SMTP_SENDER_EMAIL` ya `MAIL_FROM` |
| Naya owner login | `sudo bash /opt/madina/deploy/vps/scripts/make-owner.sh` (manager / dispatch staff panel ke **Admin Users** se) |
| Purani app band karni ho | Panel → Settings → App → **Minimum app version** |
| Dukaan band / maintenance | Panel → Settings → App → **Maintenance message** |
| Server ka Ubuntu update (mahine mein ek baar) | `sudo apt update && sudo apt upgrade -y && sudo reboot`. Reboot ke baad sab khud chalu ho jata hai |

**Firebase key setup ke time skip ki thi?** Upar wali `set-key.sh FIREBASE_SERVICE_ACCOUNT` command chalao. `.env` file kabhi delete mat karna: usme database ka password hai.

---

## 13. Safe rakhne wali cheezein aur backup 🔒

| Cheez | Kahan rakho | Kho gayi to |
|---|---|---|
| `madina-upload.jks` + password | Google Drive + pendrive (2 jagah) | Play Console support se upload key reset karwani padegi (kuch din lagte hain) |
| Server ki `.env` file (`/opt/madina-data/.env`) | Password manager / pendrive | Isme database password aur saari keys hain. Naye server par restore ke liye **zaroori** |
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

**Kabhi mat karna:** `.env` / jks / passwords kisi ko WhatsApp par bhejna, GitHub code mein daalna, ya app mein daalna.

---

## 14. Kuch galat ho to

Server par logs dekhne ke liye (aakhri 100 line):

```bash
sudo bash /opt/madina/deploy/vps/scripts/dc.sh logs --tail 100 auth
```

`auth` ki jagah: `admin` (panel), `functions` (notification / email), `db` (database), `caddy` (HTTPS), `storage` (photos).
Sab services ka haal: `sudo bash /opt/madina/deploy/vps/scripts/dc.sh ps` (sab "Up" / "healthy" hone chahiye).

| Problem | Kya dekho |
|---|---|
| Panel / app khul hi nahi raha | `dc.sh ps`; DNS (Step 2.2) sahi IP par hai; `caddy` ke logs; `update.sh` dobara chalao |
| "Not secure" / certificate error | DNS sahi hai na? Port 80 aur 443 VPS company ke firewall mein bhi khule hon. `caddy` logs |
| Signup ka code nahi aaya | Spam folder; Brevo mein sender verified hai; Brevo → Logs; `auth` ke logs; `.env` mein SMTP login/key sahi hai |
| Notification nahi aaya | Phone par app ki notification permission; `GOOGLE_SERVICES_JSON` aur server wali Firebase JSON **same Firebase project** ki hon; `functions` logs |
| Owner ko email alert nahi aaya | Panel → Settings → Email alerts → Owner email + "Send alert emails" ON; `MAIL_FROM` verified sender hai; `functions` logs |
| Staff invite ka link nahi khula | Panel → Settings → Admin panel web address = `https://admin.<domain>` |
| Disk bhar gayi | `df -h`; purane backups `/opt/madina-data/backups` mein; zyada disk wala plan lo |
| AAB build lal | Actions run kholo → lal step → error padho (secret missing / galat password saaf likha aata hai) |
| Play: "Version code 1 has already been used" | Build number badha ke dobara build karo |
| VPS deploy lal | Lal step ka error copy karke mujhe bhejo. "Permission denied (publickey)": `VPS_SSH_KEY` poora paste nahi hua |
| Database ka koi kaam (SQL) | `sudo bash /opt/madina/deploy/vps/scripts/sql.sh` (`\q` se bahar). Sirf mere bataye hue SQL chalana |

---

*Technical details (developers ke liye): `README.md`, `deploy/vps/`, `app/README.md`, `DECISIONS.md`, `store/play/README.md`.*
