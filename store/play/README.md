# Google Play release kit — Madina Power Tools

Everything needed to put the customer app on Google Play, and the checks already done on the build.

| File | What it is |
|---|---|
| `LAUNCH_CHECKLIST.md` | Step-by-step launch checklist (Hinglish): everything to do and fill, in order |
| `listing.md` | Store listing text (English + Hindi), category, contact fields |
| `app-content.md` | Answers for every card on Policy › App content (ads, rating, audience, access, deletion, permissions…) |
| `data-safety.md` | The Data safety form, field by field |
| `graphics/` | 512 px icon, 1024 × 500 feature graphic, 8 phone screenshots (1080 × 1920) |

Public pages Google needs (served by the admin panel, no sign-in):

| Page | URL |
|---|---|
| Privacy policy | `https://madina-powertools.vercel.app/privacy` (also `?lang=hi`, `?lang=te`, `?lang=hi-Latn`) |
| Terms of use | `https://madina-powertools.vercel.app/terms` |
| Delete account (web) | `https://madina-powertools.vercel.app/delete-account` |

---

## 1. Pre-launch checks already run on the release build

Build: `flutter build appbundle --release` → `app/build/app/outputs/bundle/release/app-release.aab`

| Play requirement | Result |
|---|---|
| Android App Bundle (AAB), not APK | ✅ |
| Package name | ✅ `in.madinapowertools.app` (fixed: it had stray backticks that Play would refuse) |
| Target API level (new apps from 31 Aug 2026: API 36) | ✅ targetSdk 36, compileSdk 37, minSdk 24 |
| Signed with an upload key, not the debug key | ✅ RSA 4096 upload key. A release build now **stops** if `android/key.properties` is missing, so a debug-signed bundle can never be uploaded |
| 64-bit native code | ✅ arm64-v8a and x86_64 present |
| 16 KB memory page size (required for 64-bit since Nov 2025) | ✅ every 64-bit `.so` has LOAD alignment ≥ 0x4000 |
| Download size | ✅ about 18 MB per phone (Play splits the 80 MB bundle by phone type) |
| Permissions | ✅ only INTERNET, CAMERA (QR scan), POST_NOTIFICATIONS, plus normal ones added by Firebase (network state, wake lock, vibrate, C2DM). No storage, media, location, contacts, SMS or phone |
| Advertising ID | ✅ removed from the merged manifest |
| Photo access | ✅ system photo picker only, so no "Photo and video permissions" declaration |
| Exported components | ✅ only the launcher activity and Firebase/profile receivers, each guarded by a system permission |
| Cleartext HTTP | ✅ disabled; `allowBackup` off |
| Debuggable | ✅ no |
| Privacy policy in the app and on the web | ✅ sign-up screen, sign-in screen, Profile, and public web page |
| Consent at sign-up | ✅ "I agree to the Terms and Privacy Policy" checkbox is required |
| Account deletion in the app **and** on the web | ✅ Profile › Delete my account, and `/delete-account` |
| Login for reviewers | ➡️ create two review logins before submitting (`app-content.md` §2) |
| Data safety form matches the app | ✅ `data-safety.md`, checked against the merged manifest and SDKs (Firebase Messaging, Sentry, ML Kit barcode, Supabase) |
| Content rating | ✅ answers in `app-content.md` §4 → Everyone / 3+ |
| Target audience | ✅ 18+ only, not for children |
| Store listing limits | ✅ name 18/30, short description 69/80, full description < 4000 |
| Graphics sizes | ✅ icon 512², feature 1024 × 500, screenshots 9:16 within 320–3840 px |

## 2. What only the owner can do (in this order)

1. **Developer account.** Make it an **Organization** account in the shop's name (needs a free D-U-N-S number for the business). A *personal* account created after Nov 2023 must first run a closed test with **at least 12 testers for 14 days** before Google allows a production release; an organization account skips that.
2. **Live server first.** The app must point at the live server before the final build:
   `app/env.json` → `SUPABASE_URL` = `https://<api domain>`, `SUPABASE_ANON_KEY` = live anon key, `SENTRY_DSN` (optional).
3. **Firebase** (push notifications): Firebase console → Android app with package `in.madinapowertools.app` → put `google-services.json` in `app/android/app/`. Without it the app works but no push.
4. **Final build:**
   ```bash
   cd app && flutter build appbundle --release --dart-define-from-file=env.json
   ```
5. **Play Console:** Create app → name *Madina Power Tools*, default language English (India), App, Free.
6. Fill **App content** (`app-content.md`), **Data safety** (`data-safety.md`) and **Store listing** (`listing.md` + `graphics/`).
7. **Release › Testing › Internal testing:** upload the AAB, add your own email as tester, install from the Play link on a real phone, and run the checks in §3.
8. Opt in to **Play App Signing** (default). Keep the upload key and its password safe (see §4).
9. **Production:** create a release with the same AAB, countries: India, and send for review (usually 1–7 days for a new app).

## 3. Phone checks before production (10 minutes, on a real Android phone)

- [ ] Sign up a new retail account: email code arrives, account opens.
- [ ] Prices are shown; add to cart; place booking.
- [ ] In the admin panel confirm → pack → dispatch: the phone gets a notification for each step.
- [ ] Booking detail shows dispatch details and the challan PDF opens and shares.
- [ ] Scan a product QR label with the Scan button (camera permission prompt appears only then).
- [ ] Profile photo upload works.
- [ ] Switch language to Hindi and Telugu: nothing is cut off.
- [ ] Profile › Privacy Policy and Terms open.
- [ ] Profile › Delete my account sends the request; it appears in the admin panel under Account deletion.
- [ ] A new account still waiting for approval can also delete itself (Delete my account on the waiting screen).
- [ ] Turn on airplane mode: the app shows the offline message instead of crashing.

## 4. The upload key

The upload key (`madina-upload.jks`) and `key.properties` were created for this build and given to the owner separately. They are **not** in the repository (git-ignored), and must never be committed.

- Keep two copies (e.g. a pen drive and a password-protected cloud folder), with the password stored in a password manager.
- To build on another computer: copy `madina-upload.jks` there and put its path in `app/android/key.properties` (`storeFile=`), with `storePassword`, `keyPassword` and `keyAlias=upload`.
- If the upload key is ever lost, Play App Signing lets the owner request an upload-key reset from Play Console; the app itself is not lost.

## 5. Every later update

1. Raise the version in `app/pubspec.yaml` (`version: 1.0.1+2`: the number after `+` must always go up).
2. Build the AAB again, upload it to Internal testing, check, then promote to Production.
3. If the update collects new data or adds an SDK, update **Data safety** and the privacy policy (Settings › Policy pages) first.
4. To force old versions to update, raise **Minimum app version** in the admin panel Settings.
