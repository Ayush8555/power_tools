# Madina Power Tools — customer app

Flutter app for dealers (wholesale) and shops (retail): browse, see your own prices, order, follow dispatch, pending items, help.
Languages: English, हिंदी, తెలుగు, Hinglish. Android 6.0+ (minSdk 23); the iOS project is ready but not yet released.

## Run

```bash
cp env.example.json env.json
```

Fill in `SUPABASE_URL` and `SUPABASE_ANON_KEY` (on the server: `sudo cat /opt/madina-data/KEYS_TO_COPY.txt`, see `deploy/vps/`). `SENTRY_DSN` is optional.
`env.json` is git-ignored. Never put the service role key here: the app has only the anon key, and Row Level Security decides what it may read.

```bash
flutter pub get
```

```bash
flutter run --dart-define-from-file=env.json
```

Without these keys the app stops at start with a message saying exactly that.

## Push notifications (Firebase)

1. Firebase console → add an Android app with package `in.madinapowertools.app`.
2. Download `google-services.json` to `android/app/` (git-ignored). The Gradle build applies the plugin only when the file is there.
3. For iOS later: `GoogleService-Info.plist` goes in `ios/Runner/` (git-ignored); enable Push and Background Modes in Xcode.
4. The server key side is the `FIREBASE_SERVICE_ACCOUNT` secret on Supabase (see the main README). The app never holds it.

## Release build (Play Store)

The full Play Store kit (listing, Data safety, App content answers, graphics, checklist) is in `store/play/`.
Needs Android SDK platform 37 and build-tools 37 (compileSdk 37, targetSdk 36).


The upload key for Madina Power Tools already exists (`madina-upload.jks`, given to the owner; never in git). Point `android/key.properties` at it. Only for a brand-new app, create one:

```bash
keytool -genkey -v -keystore android/app/upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Create `android/key.properties` (git-ignored):

```properties
storePassword=...
keyPassword=...
keyAlias=upload
storeFile=upload.jks
```

```bash
flutter build appbundle --release --dart-define-from-file=env.json   # a release build stops if key.properties is missing
```

Upload `build/app/outputs/bundle/release/app-release.aab`. Raise `version:` in `pubspec.yaml` (`1.0.1+2` → name + build number) for every upload.
To force old versions to update, set **Settings → App → Minimum app version** in the panel.

Play Store listing needs these links (served by the admin panel):
privacy policy `https://<panel>/privacy`, account deletion `https://<panel>/delete-account`.

## Web version (laptop / browser)

The same app runs in a browser as an installable web app (PWA). Deployed as its own Vercel project with
Root Directory `app`: `vercel.json` runs `tool/vercel_build.sh`, which fetches Flutter, then
`flutter build web` with `SUPABASE_URL` / `SUPABASE_ANON_KEY` (and optional `SENTRY_DSN`) from the
project's environment variables. Steps for the owner: `docs/DEPLOY_GUIDE.md` §7.4.

Local: `flutter run -d chrome --dart-define-from-file=env.json`, or `flutter build web` and serve `build/web`.

On the web (`kIsWeb`): no QR scanner, no push / permission screen, no forced-update gate, clean URLs
(`/product/<id>` can be opened or reloaded directly), mouse drag scrolls lists and sliders, and uploaded
catalogue PDFs open in a new tab.

## Translations

Text lives in `lib/l10n/app_*.arb` (en is the template; `hi_Latn` is Hinglish). After editing:

```bash
flutter gen-l10n
```

`test/l10n_test.dart` fails if any language misses a key or a placeholder.

## Tests

```bash
flutter test
```

`test/preview_test.dart` renders the main screens with demo data (light, dark and Hindi) and compares them with `test/goldens/`. After an intended design change:

```bash
flutter test --update-goldens test/preview_test.dart
```

## Layout

```
lib/
  core/        theme, router, Supabase data layer (api.dart, models.dart), shared widgets
  features/    auth, home, products (catalogue, categories, search, detail), cart, bookings (incl. pending items),
               notifications, profile, misc (help, policy pages, force update, maintenance)
  l10n/        translations
```
