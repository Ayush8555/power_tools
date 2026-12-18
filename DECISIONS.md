# Decisions

These are the choices made where the PRD left room, or where the obvious way had a problem. Each entry gives the reason.

## Data and security

- **The database is the guard, not the screens.**
  - Every table has Row Level Security. Every admin function begins with `assert_admin('any'|'manager'|'owner')`.
  - Hiding a menu item is only for comfort; a manager calling an owner-only function gets `not_allowed` from Postgres.
- **Customers never see price category names.**
  - The customer app reads its prices through `my_profile()` and the product functions; it never reads `customers` or `price_categories` directly.
  - The panel repeats this on the Price Categories page.
- **Stock changes only through `stock_movements`.**
  - A trigger rejects any direct update of `products.stock_qty`, so every change has a reason, a person and a time.
  - The test suite ends by proving this (`stock_qty_changes_only_through_stock_movements`).
- **Reads go through views; changes go through functions.**
  - Views: `admin_*_view`, `admin_reminder_stats`.
  - Functions: `admin_save_prices`, `admin_add_stock`, `reply_ticket`, `complete_deletion` and the others.
  - A change that touches several tables (booking → items → stock → pending) happens in one transaction, and one audit entry names the admin.
- **Audit log.**
  - A trigger writes one row per change on customers, products, prices, stock movements, categories, home sections, catalogues, settings, admins and broadcast notifications.
  - `row_id` comes from the row's `id` if it has one, so the key/value `settings` table is logged too.
- **Admin role changes.**
  - Only an owner may change anyone's role, active switch or login link (trigger `guard_admin_update`).
  - The last active owner cannot be demoted or switched off (`last_owner`), so the shop can never lock itself out.
- **Managers and settings.**
  - Settings are owner-only, with two exceptions that managers use daily: `catalogue_margin_pct` (Home & Banners → Catalogues) and `coupons_enabled` (Coupons).
  - This is a separate RLS policy that allows only those keys.
- **The service role key stays on the server.**
  - The panel uses it in two server actions only: adding an admin user, and removing the login of a deleted customer.
  - It is never `NEXT_PUBLIC_`, and the Flutter app never has it.
  - The Edge Functions that the database calls check a shared `PUSH_SECRET` header; they do not use JWT.

## Admin users

- **Adding an admin** uses a server action (`auth.admin.createUser`) with a temporary password, shown to the owner **once**.
  - An email invite would need working SMTP on day one and a public sign-up page for admins; this way needs neither.
  - The new admin can change the password from "Forgot password".
- Every admin login carries `{"is_admin": true}` in its metadata, so the sign-up trigger never creates a customer for it.

## Customers and accounts

- **Retail goes live at once; wholesale always waits for approval** (PRD 8.1).
  - A wholesaler who is approved must have a price category; a check constraint enforces it.
- **Deleting an account**:
  - The app's request (or the web form at `/delete-account`) creates an admin alert.
  - An admin completes it from Account Deletion. `complete_deletion` blanks the personal fields and keeps bookings and challans for tax records.
  - The panel then **soft-deletes** the auth login, so the email can sign up again later.
- **Web deletion requests** (`web_deletion_request(email)`) work without a login, as Play Store requires.
  - They are rate-limited to 20 per hour, and a repeat for the same email is ignored.
  - The answer never says whether the email exists.

## Panel

- **Navigation** follows PRD 7.1 order exactly.
  - On a phone the bottom bar holds Dashboard, Orders, Stock & Prices, Customers and More.
  - Dispatch users see only Orders, Stock, Challans, Pending Items and Help.
- **One look everywhere**:
  - Workshop Kraft colours and Big Shoulders for headings, IBM Plex Sans for text, JetBrains Mono for codes, Mukta (Hindi) and Hind Guntur (Telugu).
  - Cards have thin lines, no shadows and no gradients.
  - No emoji in the UI; the illustrations are drawn for this shop, not taken from stock.
- **Big touch targets** (44 px minimum) and plain words ("Running out of stock", not "Low inventory threshold"). The staff are not computer people.
- **Every list shows the empty state and the error in words**, with what to do next. Database error codes map to sentences in `lib/errors.ts`.
- **Product codes** are 5-digit numbers. A new product gets the highest code + 1, and the admin can change it.
- **Saving is explicit.**
  - Forms with unsaved changes warn before leaving the page.
  - A failed save never loses what was typed.

## PDFs and print

- **Challans, catalogues and reports are generated as English PDFs** (`@react-pdf/renderer`).
  - Devanagari and Telugu shaping in react-pdf is not reliable, and a wrong letter on a tax document is worse than English.
  - Customer names are printed as typed.
- **For a Hindi copy**, the panel's own print view (`Print order`) uses the browser's text engine, which shapes Hindi and Telugu correctly.
- The PDF code (~450 kB) loads only when someone clicks a PDF button (`lib/challan-lazy.ts`).

## Languages

- en, hi, te and Hinglish (`hi-Latn`) in both the app and the panel; every key is checked by `admin/scripts/check-i18n.mjs`.
- The panel keeps the chosen language in a cookie. The public pages (`/privacy`, `/terms`, `/delete-account`) take `?lang=` so the app can link to the right one.
- Customer-facing text that admins type (banners, reminders, notifications, category names, policy pages) has a box per language.
  - An empty box falls back to English, and the preview shows exactly what each language will see.

## Images

- Product and category pictures are **our own illustrations** for now (`supabase/seed-media/`). The photos in the reference recording carry another brand's logo.
  - The shop will replace them with real photos from the Products page.
  - Uploads are cropped in the browser, resized to WebP (product photos 800 px with a 300 px thumbnail, banners up to 1600 px) and stored in the public `media` bucket.
- Customer documents (shop photo, GST certificate) and dispatch documents live in **private** buckets.
  - The app gets a 10-minute signed link from the `doc-url` function, only after `booking_detail` proves the booking is theirs.

## App identity

- Android package and iOS bundle id `in.madinapowertools.app`.
- Email sign-up and password reset use a 6-digit code typed in the app, not a link, so no deep-link scheme is needed. That also works when the email is opened on another device.
- Banners and notifications open screens inside the app through `/product/:id` and `/category/...`.
- The internal code name `ameen` (Dart package, database setting keys) is never shown to users and was kept to avoid a risky rename.
- Release signing keys, `key.properties` and `google-services.json` are git-ignored and never committed.

## Known dependency warnings (`npm audit`)

Checked on 18 Dec 2026, with no change planned:

| Package | Comes from | Why it does not affect us |
|---|---|---|
| `unzipper`, `archiver`, `glob`, `uuid` | `exceljs` | Used only in the browser to read and write Excel files the admin picks. The "zip slip" issue writes files to disk, which a browser cannot do. The only "fix" npm offers is a 2015 version of exceljs. |
| `postcss` | the copy nested inside `next` | Runs only at build time on our own CSS. It goes away with the next Next.js major version; we will upgrade then, not with `--force`. |

Run `npm audit` again before each release.
