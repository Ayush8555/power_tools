# Madina Power Tools

Ordering app for dealers and shops plus the shop's admin panel.

| Folder | What it is |
|---|---|
| `app/` | Customer app — Flutter (Android first, iOS ready). See `app/README.md`. |
| `admin/` | Admin panel — Next.js 15, runs in any browser, works on a phone too. |
| `supabase/` | Database (migrations, demo data, tests), Edge Functions, email templates. |
| `design/` | Theme notes and colours. |

Four languages everywhere: English, हिंदी, తెలుగు and Hinglish. Light and dark mode in the panel.

**Going live:** follow `docs/DEPLOY_GUIDE.md` (step by step, Hinglish). Two GitHub Actions do the technical part, run from the Actions tab:

| Workflow | Does |
|---|---|
| `Supabase deploy` | Turns on pg_cron/pg_net, applies the migrations, deploys the Edge Functions, sets their secrets and `private.app_config`. Safe to re-run; never loads demo data. |
| `Android release (AAB)` | Runs the app tests and builds the Play Store `app-release.aab`, signed with the upload key from the repository secrets. |

---

## 1. Supabase project

1. Create a project at supabase.com (region: Mumbai).
2. Install the Supabase CLI, then from the repo root:

```bash
supabase link --project-ref YOUR_PROJECT_REF
```

```bash
supabase db push
```

   Run `supabase db reset --linked` instead if you also want the demo catalogue from `supabase/seed.sql`. It wipes the database, so do it only before going live.

3. In Database → Extensions, turn on **pg_cron** and **pg_net**, then run `supabase db push` again. The jobs below register themselves once both are on.

| Job | When | Does |
|---|---|---|
| `refresh-trending` | every hour | Updates the "Trending" home section |
| `reminder-pushes` | every 2 min | Queues the push for reminders that just went live |
| `push-queue` | every 2 min | Sends scheduled notifications |
| `daily-summary` | 9:00 AM India | Emails the owner yesterday's sale and the running-out list |

### Edge Functions and secrets

```bash
supabase functions deploy send-push low-stock-alert notify-order invite-staff doc-url
```

`supabase/config.toml` already marks which functions check the user's login (`invite-staff`, `doc-url`). The others are called only by the database and check `x-push-secret` instead.

Set the secrets. They live only on Supabase, never in the app or the panel:

```bash
supabase secrets set PUSH_SECRET=$(openssl rand -hex 24) BREVO_API_KEY=xkeysib-xxx MAIL_FROM="Madina Power Tools <orders@your-domain>"
```

```bash
supabase secrets set FIREBASE_SERVICE_ACCOUNT="$(cat firebase-service-account.json)"
```

| Secret | Used for |
|---|---|
| `PUSH_SECRET` | Lets the database call the functions. Any long random text. |
| `FIREBASE_SERVICE_ACCOUNT` | Push notifications (Firebase → Project settings → Service accounts → Generate key). |
| `BREVO_API_KEY`, `MAIL_FROM` | Emails to the owner and to customers (Brevo → SMTP & API → API key; the `MAIL_FROM` address must be a verified Brevo sender). |

Then tell the database where the functions are. Use the same `PUSH_SECRET`. Run this in the SQL editor:

```sql
insert into private.app_config(key, value) values
  ('functions_url', 'https://YOUR_PROJECT_REF.supabase.co/functions/v1'),
  ('push_secret',   'THE_SAME_PUSH_SECRET')
on conflict (key) do update set value = excluded.value;
```

### Auth settings

- Authentication → URL configuration → **Site URL**: the panel address.
  - The app needs no redirect URL: sign-up and password reset use the 6-digit code from the email.
- Authentication → Emails: paste the templates from `supabase/templates/`.
  - Set up custom SMTP with Brevo (`smtp-relay.brevo.com`, port 587, your Brevo login and SMTP key). Without it no sign-up code reaches customers.
- Keep "Confirm email" on.

### First owner login

The panel never lets anyone sign up. Make the first owner once:

1. Authentication → Users → **Add user**. Enter the owner's email and a password, and tick "Auto confirm".
2. SQL editor:

```sql
insert into public.admins(auth_user_id, name, email, role)
select id, 'Owner name', email, 'owner' from auth.users where email = 'owner@your-domain';
```

Add every other admin from the panel (Admin Users). That page creates the login and shows a temporary password once.

---

## 2. Admin panel (`admin/`)

```bash
cd admin && cp .env.example .env.local
```

Fill in `.env.local`:

| Variable | Where from | Notes |
|---|---|---|
| `NEXT_PUBLIC_SUPABASE_URL` | Project settings → API | |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | Project settings → API | Safe in the browser; Row Level Security limits it. |
| `SUPABASE_SERVICE_ROLE_KEY` | Project settings → API | **Server only.** Used to add admin users and to remove a deleted customer's login. Never put `NEXT_PUBLIC_` in front of it. |
| `NEXT_PUBLIC_SENTRY_DSN` | sentry.io | Optional. |

```bash
npm install
```

```bash
npm run dev
```

The panel runs at http://localhost:3000.

Before each release, run these checks:

```bash
npx tsc --noEmit && node scripts/check-i18n.mjs && npm run build
```

**Deploy:** Vercel, with root directory `admin` and the same four variables. Any Node 20+ host also works:

```bash
npm run build && npm start
```

After deploying, set these in the panel:

- Settings → Email alerts → **Admin panel address**, so links in emails open the panel. Staff invite emails also open the panel page
  `/staff-invite` at this address (add `https://<panel address>/staff-invite` to Authentication → URL configuration → Redirect URLs).
- Supabase **Site URL**, to the same address.

Public pages served by the panel, needed for the Play Store listing:

| Page | Address |
|---|---|
| Privacy policy | `/privacy` |
| Terms | `/terms` |
| Account deletion request | `/delete-account` |

Each one takes `?lang=hi`, `te` or `hi-Latn`. Edit their text in Settings → Policy pages.

### Demo data

The demo catalogue comes from `seed.sql`. The demo logins and the pictures need the service key:

```bash
cd admin && npm run seed:demo
```

It creates:

| Login | Role |
|---|---|
| `owner@madina.demo` | owner |
| `manager@madina.demo` | manager |
| `dispatch@madina.demo` | dispatch |
| `retail@madina.demo` | retail customer, active |
| `wholesale@madina.demo` | wholesale customer, approved, Category 1 |
| `newdealer@madina.demo` | wholesale customer, waiting for approval |

The password is printed once. Set `DEMO_PASSWORD` to choose it yourself. The script also uploads `supabase/seed-media/*` to `media/seed/`. **Do not run it on the live project.**

---

## 3. Customer app (`app/`)

See `app/README.md` for building, signing and Firebase.

---

## 4. Database tests

The tests need a local Postgres 15+ and `psql`:

```bash
PGHOST=/tmp PGPORT=5432 PGUSER=postgres bash supabase/tests/run.sh
```

`run.sh` applies every migration on a stub of Supabase's `auth` and `storage` schemas, then runs `flow_test.sql`. That file covers sign-up, approval, prices per category, booking, challans, stock, pending items, coupons, deletion and the role rules.

In `flow_test.sql` the error `stock_qty_changes_only_through_stock_movements` is expected. It proves stock cannot be edited directly.

After that, `security_test.sql` checks, role by role, what each person can and cannot do: visitor without sign-in, signed-in stranger, dealer waiting for approval, retail, wholesale, dispatch, manager, switched-off staff and owner, plus a regression check for every finding of the security review (section 10). Any failure stops the script with `FAIL: …` and a non-zero exit. The last line must be `ALL SECURITY CHECKS PASSED`.

### Over HTTP, against a running stack (local or a test copy, never the live shop)

```bash
API_URL=https://api.your-domain ANON_KEY=... SERVICE_KEY=... node supabase/tests/api_e2e.mjs
```

This signs up a retail customer and a dealer through the auth server (email codes read from Mailpit, `MAILPIT_URL`), books, approves the dealer as the manager, and tries forged tokens, price tampering and role escalation. It ends with `N passed, 0 failed`.

### In the browser (needs Playwright)

```bash
ADMIN_URL=http://localhost:3000 node tests/admin_smoke.cjs   # every panel page as owner, manager and dispatch
APP_URL=http://localhost:8080/ node tests/app_smoke.cjs      # app web build: retail, wholesale and waiting dealer
APP_URL=http://localhost:8080/ node tests/app_signup.cjs     # app web build: retail sign-up with the email code, then a booking (needs Mailpit)
ADMIN_URL=http://localhost:3000 node tests/security_admin.cjs # sign-in redirect, CSV formulas, security headers
```

Both use the demo logins from `admin/scripts/seed-demo.mjs`.

---

## 5. Roles

| | Owner | Manager | Dispatch |
|---|---|---|---|
| Dashboard, reports, activity log | ✓ | ✓ | — |
| Orders, challans, pending items, stock view, help requests | ✓ | ✓ | ✓ (cannot change prices) |
| New requests, customers, products, categories, prices | ✓ | ✓ | — |
| Home & banners, reminders, notifications, coupons, account deletion | ✓ | ✓ | — |
| Admin users, settings | ✓ | — (managers may change only the catalogue margin and coupons on/off) | — |

The database enforces these rules (RLS plus `assert_admin`), not just the menu. See `DECISIONS.md` for the reasons behind them.
