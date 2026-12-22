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

- **Admin alerts** (0020, B4). Only database functions write `admin_alerts`; panel users can read them and mark them read, nothing else.
  An alert link must be a path inside the panel (`/orders/…`), checked by a constraint, by the bell and by the email.
- **Owner alert emails** (0020 B2, 0021 C5, C6): at most one email per kind of alert every 10 minutes (`emailed_at`); the bell still shows every alert.
  Alerts raised without a sign-in (the web deletion form) have their own 10-minute bucket, so they cannot use up the email for real alerts.
  The email subject is a fixed text per kind; in the body, web addresses in customer text (firm names) are broken up (`evil[.]example`) so mail apps do not link them.
  The text is NFKC-normalised first, look-alike dots (`。` `．` `․` `·` …) count as dots and zero-width / control characters are removed, so `evil。example`
  and `1.2.3.4` are broken up too (0022, D7).
- **Alert read state is per panel user** (0021, C7): `admin_alert_reads` + `mark_alerts_read()`. Marking alerts read clears them only for that person.
- **Device tokens** are written only through `register_device` (which caps them per login), never directly (0020, B5).
- **Challans** (0020, B3, B7). No challan for a cancelled or completed booking; a booking's challans together can never hold more than was booked
  (or dispatched, once dispatched), so the same goods cannot be billed twice. A manager may still add extra lines that are not in the booking.
  Each challan of a booking carries its share (by value) of the booking's coupon and extra discount, capped so that all challans of a booking together
  never give more than that discount (0021 C3).
  What is still left is worked out from the chosen bookings only; every unit of an earlier challan that lists one of them counts against them
  (a joint challan counts in full, so to send the rest of a joint delivery choose the same bookings together). Challans of one customer are made
  one at a time (advisory lock), so two staff cannot issue the same goods in parallel (0021 C2).
  What is already on a challan is counted per product code, whatever rate it was printed at, and the rest is shared over the booking's lines
  (highest rate first), so changing the rate on a challan line does not free the same goods again (0022, D3).
- **Limits that need the hosting side** (0020, B10). Per-IP limits, a CAPTCHA on sign-up / password reset / `/delete-account`, and GoTrue's
  `email_sent` limit (120 an hour for the whole server; 30 blocked sign-ups in the load test) are set on the login service (`deploy/vps/docker-compose.yml`), not in SQL. Before launch: turn on Supabase Auth CAPTCHA (hCaptcha or Turnstile,
  see `supabase/config.toml`) and the custom SMTP (Brevo) so the shared email limit is not the bottleneck.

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
  - The **owner** asks for the whole firm account. A **staff** member's request removes only their own login; the firm, its owner and its orders stay.
    Every login (owner or staff) has "Delete my account" in the app's profile.
  - Deletion requests change only through the database functions (the panel reads the table; 0019): nobody can mark a request verified or done by editing the row.
- **Deletion from the website** (`/delete-account`, the Play Store link) has three ways, from strongest to weakest:
  1. Sign in with the password, or 2. type the 6-digit code sent to the account's email. Both send a **verified** request (`request_account_deletion('web')`).
  3. Only if the person cannot open that email either: `web_deletion_request(email)` without a login. It is stored **not verified**;
     the panel shows "Not verified" and `complete_deletion` refuses it until a manager calls the account's mobile number and taps "Mark as verified" (`verify_deletion_request`).
  - Limits are per email (one open request, at most 3 a day; repeats get the same answer, so the form never says whether the email exists).
    A request for an email that has an account is always stored and raises an alert. Requests for emails without an account are stored
    only up to 100 an hour and raise no alert, so a flood of made-up emails can neither block a real request nor fill the owner's inbox (0020).
  - Per-IP limits need the hosting edge (Cloudflare / Supabase network restrictions); the database cannot see the caller's IP.
- **Staff of a dealer join only by the owner's invite, and only when they accept it** (0022, D2).
  `invite-staff` stores a one-time token (`staff_invites`, 7 days) and sends the invite email. The link opens the panel page `/staff-invite`
  (the panel address from Settings → Email alerts → Admin panel address; without it GoTrue's Site URL), which shows the firm and asks for a password.
  Only **Join** links the login to the firm (`accept_staff_invite()`, checks the token is unused, for that email and not expired); **No thanks** links nothing.
  If the invited email instead signs up normally in the app, it gets its own account and the open invite is dropped.
  Invited logins that never accept are removed after 7 days. The owner's "My User List" shows open invites as "Invited – waiting to join".
  Sign-up data such as `staff_of` is ignored.
  `invite-staff` answers one generic `invite_failed` for an email it cannot invite (existing login, sign-up in progress, GoTrue error),
  so the owner cannot use it to find out which emails have accounts (0022, D6).
- **A customer row is created only after the email is verified** (trigger on `email_confirmed_at`). Unverified sign-ups cannot hold a phone number,
  create admin requests or fill the Requests page. The phone number is still checked at sign-up (against verified customers) so the app can show the error at once.
- **Upgrading to wholesale** (`apply_wholesale`) stores the firm, GSTIN, address and shop photo as an application. The account changes only when a manager approves;
  Requests → Upgrade shows the applied values.
- **What a dealer's staff login can do** (0020, B8). Staff share the firm's prices, cart rules, discount, coupons and pending items;
  they can book, cancel their firm's pending bookings, see the firm's bookings and challans and raise help requests.
  Only the owner can invite or switch off staff, apply for wholesale or ask to delete the whole firm.
  A staff login the owner switched off can no longer book, but it can still ask to delete itself (Play Store rule), from the app or `/delete-account`.
- **Customer logins and panel logins never mix** (0020, B1). `customer_users` is written only by the sign-up / invite triggers and the deletion function;
  the panel may only switch a login on or off. A trigger refuses to link a panel (admin) login to a firm, and refuses to make an admin of a customer login.
  When a deletion is completed, the panel removes only the logins `deletion_logins()` returns, which never includes an admin login.
- **Unconfirmed sign-ups and the email code** (0020 B9, 0021 C1). GoTrue does not change an unconfirmed user when the same email signs up again;
  it only sends a new code for the old one, so whoever signed up first would keep their password and data. Therefore:
  - Unconfirmed sign-ups that are not linked to anything are removed 20 minutes after the last code was sent (the code is valid 10 minutes;
    a resent code keeps the sign-up alive, 0022 D5):
    by pg_cron every 5 minutes (job `purge-stale-signups`), and also on every sign-up,
    every email confirmation and when the app calls `release_stale_signup(email)` just before `signUp`, so it works without cron too.
    Invited staff logins (`invited_at`) are removed only after 7 days if they never accepted (0022, D2).
  - Right after the email code the app sets the password the person typed (`updateUser`; "same password" is fine) and signs out every other session.
    The same happens after a password reset code and after changing the password in the profile.
  - The app then calls `refresh_my_signup(typed data)`. If the account is fresh (made in the last 30 minutes, nothing booked, no staff, not approved)
    the customer row is rebuilt from what the person typed; if the confirmation made no row (bad data, `is_admin` in the sign-up data), it is made now.
    `is_admin`, `staff_invite` and `staff_of` in that data are ignored, and an account in use or a panel login is never changed.
    At most 10 calls an hour per login (`signup_refreshes`); a bad or taken mobile is answered in the result (`{"error":"mobile_in_use"}`), not as a
    different kind of error, and the app shows the message (0022, D4).
  - The confirmation itself no longer fails when the sign-up data cannot be used (for example a mobile registered meanwhile); it just makes no row.
  - **Confirming the email throws away the earlier password** (0022, D1). A trigger on `auth.users` replaces the password with an unusable one
    (and ends the login's sessions) at the moment a self sign-up's email is confirmed with the code, so a password set by whoever signed up first
    never works, not even in the moment before the app's `updateUser`. It applies only when a confirmation email was sent (`confirmation_sent_at`):
    invited logins, panel admins and logins the server makes already confirmed (`createUser` with `email_confirm`) are not touched, and neither is a
    password reset on a confirmed login. If the app cannot set the password or sign out the other sessions, it signs out on the device and asks the
    person to use "Forgot password".
    "Panel admins" means logins already in `admins`; the `is_admin` flag in sign-up data is chosen by whoever signs up and is never trusted
    here (0023: an `is_admin` pre-registration had kept the attacker's password).
  - The panel adds admins with an already confirmed login (`createUser`); `invite-staff` asks `signup_state(email)` first: a stale unconfirmed sign-up is
    removed, one still in progress or an existing login is refused (GoTrue would otherwise answer OK and keep the old sign-up, 0021 C8).
- **Booking and cancel limits** (0020, B2): per customer at most 10 bookings a minute and 50 a day, and 10 cancellations a day.
- **Coupon guessing** (0020 B11, 0021 C4): after 20 wrong coupon codes in an hour, the customer gets "too many tries" for the rest of that hour.
  Wrong codes count in the cart check and in `place_booking` (which then answers `{"error": "coupon_invalid"}` instead of raising, so the count is kept).
  Both refuse to test a code in a read-only call (PostgREST runs GET in a read-only transaction, where the count could not be written).
- **Same password rule everywhere**: at least 8 characters with a letter and a number (app, panel and `supabase/config.toml`).

## Panel

- **Navigation** follows PRD 7.1 order exactly.
  - On a phone the bottom bar holds Dashboard, Orders, Stock & Prices, Customers and More.
  - Dispatch users see only Orders, Stock, Challans, Pending Items and Help, and the database enforces the same:
    no dashboard or customer summaries, no dealer price lists or price categories, only the shop details from settings,
    and challans only for booked items at the booked rates (managers may add lines or change rates).
  - Dispatch can still read customer names, phones and addresses, because orders and challans need them for delivery.
- **Security headers**: Content-Security-Policy (scripts only from the panel itself, data only from the API server), HSTS, X-Frame-Options, nosniff.
  - Next.js needs `'unsafe-inline'` for its own small inline scripts; no third-party script host is allowed.
  - The PDF renderer compiles a small WebAssembly module that is shipped as a `data:` URL, so the policy has `'wasm-unsafe-eval'`
    (WebAssembly only, not JavaScript `eval`) and `data: blob:` in `connect-src`. Without them challan and report PDFs fail.
  - The Supabase browser client keeps the session in a cookie that JavaScript can read (that is how `@supabase/ssr` works); the CSP is what protects it.
- After sign-in the panel only follows `?next=` to a path on its own site (`lib/safe-next.ts`).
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
- Customer documents (profile photo, shop photo, GST certificate) and dispatch documents live in **private** buckets.
  - The `customer` bucket is private since 0020: the customer reads only their own folder, managers read all of it; the app and the panel show the photos through 1-hour signed links.
  - The app gets a 10-minute signed link from the `doc-url` function, only after `booking_detail` proves the booking is theirs.

## App identity

- Android package and iOS bundle id `in.madinapowertools.app`.
- Email sign-up and password reset use a 6-digit code typed in the app, not a link, so no deep-link scheme is needed. That also works when the email is opened on another device.
- Banners and notifications open screens inside the app through `/product/:id` and `/category/...`.
- The internal code name `ameen` (Dart package, database setting keys) is never shown to users and was kept to avoid a risky rename.
- Release signing keys, `key.properties` and `google-services.json` are git-ignored and never committed.

## Hosting

- **Backend on our own server, panel on Vercel, app on phones.** The shop runs open-source Supabase (Postgres, GoTrue,
  PostgREST, Realtime, Storage, Edge Runtime) in Docker on one VPS (`deploy/vps/`); no supabase.com account. The panel stays on
  Vercel (region `sin1`: the server is in Singapore; set it to the region nearest the VPS) so it deploys itself on every push; it can move onto the VPS with
  `PANEL_ON_SERVER='yes'`. The app and panel code did not change: they talk to `https://<api name>` exactly as they would to a
  Supabase project.
- The API name is built into the app, so it should not change after launch. Until there is a domain, `api.<ip>.sslip.io`
  works with a real certificate; when it changes, the old name stays on the server (`API_OLD_DOMAINS`) so installed apps keep
  working until they update.
- The login service only redirects to `PANEL_URL` and `PANEL_URL/staff-invite`, never to any `*.vercel.app` (a wildcard would
  let another Vercel site receive login links).
- **Caddy instead of Kong** as the gateway: it also gets and renews the HTTPS certificates, and the routes we need are few.
  Like Kong, `/rest/v1` refuses requests without the anon or service key, the table list (OpenAPI) is service-key only, and files
  opened from `/storage/v1` get a sandboxing Content-Security-Policy.
- **No Studio dashboard** on the server: one more open door. `deploy/vps/scripts/sql.sh` gives an SQL prompt over SSH and
  `make-owner.sh` replaces "Add user".
- Migrations run as `postgres` (like the Supabase CLI) and are tracked in the CLI's own table, so a move to a Supabase project
  later stays possible.
- **Secrets only on the server** (`/opt/madina-data/.env`, mode 600). GitHub holds just the anon key (public anyway) and a deploy
  key that can run nothing but `update.sh` (forced command in `authorized_keys`). Vercel holds the service key, because the panel's
  server code needs it to add admin logins and remove deleted customers.
- Daily backup at 2:30 AM (database dump + uploaded files, 14 days on the server). Copies off the server are the owner's job
  (guide, step 13); a server that dies takes its own backups with it.
- Login rate limits that Supabase sets in its dashboard (`email_sent` 120/hour, sign-in and code checks 30 per 5 minutes per IP)
  are set in `deploy/vps/docker-compose.yml`.
  The per-IP ones only work because Caddy hands the caller's address to the login service in `X-Real-IP` (overwriting
  anything the client sent) and `GOTRUE_RATE_LIMIT_HEADER` names it; without that pair GoTrue silently skips them (found in
  the load test: 40 wrong passwords in a row were all answered).
- The panel's live updates reload at most once every 2 seconds (`useThrottled`). Reloading on every booking change, in
  every open tab, was about a third of the database's work in the load test once orders came in fast.
- "Best sellers" on Home comes from an hourly cache (0027), like "Trending". Adding up 90 days of booking lines on every
  Home open grew with the shop's orders; a list that is up to an hour old is fine for this row.
- Security rules call the "who is this" helpers as `(select public.is_admin())`, so Postgres works the answer out once per
  query instead of once per row (0028 rewrote all of them). Counting 3 600 bookings for the panel went from 16.9 ms to
  0.7 ms, and the gap grows with the shop. Write new rules the same way.
- Sized for 50 000 customers with a year of orders (tested: 50 012 customers, 156 000 bookings, 781 000 lines,
  456 000 notifications):
  - Home rows, slides and search first pick product ids from a light list (`_v_visible`), then build the full
    catalogue row (price, first photo, spares) only for the ids they show (0029). Home went from ~36 ms to ~10 ms and
    search from ~12 ms to ~4.5 ms. 12 480 old-vs-new comparisons, every customer type, row, page and search word, gave
    identical results. One change on purpose: rows with equal sales or dates now also sort by code, so "View All"
    pages never show a product twice or skip one at a page edge.
  - Search finds its candidates through one word index over code and all names (`product_search_text`), plus the
    trigram index for "similar name". Ranking and order are unchanged.
  - "My notifications" and the unread count read the customer's own rows by index plus the broadcasts, not every row.
  - Dashboard and sales reports add up each order's sale in one grouped query (0030), not one call per order:
    the 30-day dashboard went from 0.76 s to 0.34 s, a full year from 5.1 s to 1.8 s, a year's sales report from
    ~4 s to ~1.1 s. Same figures (checked on 45 reports and dashboards; only equal values swap places).
  - Push to "all" (0031): the data API returns at most 1000 rows, so an offer reached only the first 1000 customers,
    and the one-by-one sending would have run past the function's time limit. The database now picks the devices,
    `send-push` sends pages of 500, 20 at a time, at most 10 000 per run, and saves its place (`push_after`); the next
    run (cron, every 2 minutes) carries on. A broadcast to 50 000 phones takes about 10 minutes. A row stays "queued"
    while it is being sent; "Don't send" in the panel stops it after the current page.
  - Finding who gets a push used one query with "this customer OR the audience", which Postgres cannot answer by
    index: every order update read all 50 000 customers (10% of database time in the load test). 0032 splits
    personal rows from broadcasts; a personal row now takes 0.5 ms instead of 114 ms. Same devices (618 rows compared).
  - The data API waits up to 30 s for a free database connection (`PGRST_DB_POOL_ACQUISITION_TIMEOUT`, default 10 s).
    All "busy" (504) errors in the load test came in the first 1-2 minutes, when 1000-1200 people opened the app at
    once (as after an offer push); with the longer wait they are served a little later instead of failing.
  - Public catalogue photos (bucket `media`) go through an nginx photo cache (`photocache`, `photo-cache.conf`)
    instead of the storage service every time. The panel names every upload anew, so a photo never changes under one
    address and caching is safe. At 1500 users the storage service went from ~30% of the CPU to ~2%, photos from
    19 ms to 2 ms, and the last 3 "busy" errors disappeared (0 errors at 1500). Private buckets never pass through it.
    The cache lives in its own Docker volume, is not backed up, and can be deleted any time.

## Slow mobile internet

Tested with the customer app in a browser behind a line simulator (only the server traffic is slowed, as on a phone
where the app is installed): fast, 3G (300 ms, 1.6/0.75 Mbit/s), slow 3G (400 ms, 0.4/0.4 Mbit/s) and 2G
(800 ms, 0.24/0.12 Mbit/s), on the 50 000-customer test database.

- Less data on every open (0033): Home and the start-up check carried the privacy policy, terms and "about us" in
  every language (~25 KB compressed of the ~27 KB Home answer). `public_settings(false)` leaves them out; only the
  policy pages ask for them. `public_settings()` with no argument is unchanged for the panel, website and older apps.
- The catalogue's category pictures (seed/) are 300 px WebP instead of 600 px PNG: 838 KB -> 176 KB for all 33,
  ~110 KB -> ~22 KB for the four on Home. The PNGs stay uploaded for anything still pointing at them.
- The app opens from what it saw last: Home (already), the profile, and the maintenance / force-update check now show
  the saved answer at once and refresh behind it. A first open waits at most 6 s for that check.
- No endless spinner: every database call fails after 15 s without an answer, or a 15 s pause in the middle of one,
  and the screen says "Internet is slow" with Retry (`core/data/net.dart`). A slow line that keeps sending is never
  cut. Photo uploads and documents are left without this limit. Reads are retried once, not three times, so a stalled
  line shows its message in ~30 s instead of over a minute.
- A booking whose answer is lost (the line drops after the server saved it): the app looks for a booking made in the
  last 3 minutes with the same total before saying anything. If it is there the customer sees the usual success
  screen; if not, they are asked to check My Bookings before booking again. Tested: exactly one booking every time.

## Known dependency warnings (`npm audit`)

Checked on 20 Dec 2026. `package.json` `overrides` move exceljs's `unzipper` (0.12) and `uuid` (11) to fixed versions, which removed the high-severity warnings.
What is left (5 moderate), with no change planned:

| Package | Comes from | Why it does not affect us |
|---|---|---|
| `archiver`, `archiver-utils`, `zip-stream`, `glob` | `exceljs` (Node build) | The panel imports exceljs's **prebuilt browser bundle** (`exceljs/dist/exceljs.min.js`), so none of these Node packages is in any bundle or runs on the server. The `glob` issue is in its command-line tool only. The only "fix" npm offers is a 2015 version of exceljs. |

Only managers can open the pages that read an uploaded `.xlsx` (Stock & Prices import).

Run `npm audit` again before each release.
