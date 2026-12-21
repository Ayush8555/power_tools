# Madina Power Tools

Ordering app for dealers and shops plus the shop's admin panel.

| Folder | What it is |
|---|---|
| `app/` | Customer app — Flutter (Android first, iOS ready). See `app/README.md`. |
| `admin/` | Admin panel — Next.js 15, runs in any browser, works on a phone too. |
| `supabase/` | Database (migrations, demo data, tests), Edge Functions, email templates. |
| `design/` | Theme notes and colours. |

Four languages everywhere: English, हिंदी, తెలుగు and Hinglish. Light and dark mode in the panel.

**Going live:** follow `docs/DEPLOY_GUIDE.md` (step by step, Hinglish).

| Part | Runs on |
|---|---|
| Backend: database, login, files, realtime, Edge Functions | **Your own server (VPS)**, open-source Supabase in Docker (`deploy/vps/`). No supabase.com account. |
| Admin panel | **Vercel** (root directory `admin`, region `bom1` from `admin/vercel.json`). Can also run on the VPS (`PANEL_ON_SERVER='yes'`). |
| Customer app | Phones: Play Store, and a sideload APK before launch. It calls the VPS API directly. |

Two GitHub Actions do the routine work, run from the Actions tab:

| Workflow | Does |
|---|---|
| `VPS deploy` | Logs in to the server with a key that can only run `deploy/vps/update.sh`: pulls `main`, rebuilds the panel, applies new migrations, restarts the functions. Safe to re-run; never loads demo data. |
| `Android release (AAB + APK)` | Runs the app tests and builds the Play Store `app-release.aab` and a sideload APK, signed with the upload key from the repository secrets. |

---

## 1. Server (`deploy/vps/`)

One Ubuntu 22.04/24.04 server (4 GB RAM, 2 CPU, 50 GB disk) and a DNS name pointing at it, for example `api.your-domain`
(what the app and the panel call). Without a domain, setup offers `api.<ip-with-dashes>.sslip.io`, which resolves to the
server and gets a real certificate. Then, on the server:

```bash
git clone https://github.com/Ayush8555/power_tools.git /opt/madina
```

```bash
sudo bash /opt/madina/deploy/vps/setup.sh
```

`setup.sh` installs Docker and a firewall (only 22, 80 and 443 open), asks for the API name, where the panel runs and the Brevo and Firebase keys,
generates every secret (database password, JWT secret, anon and service keys, push secret) into `/opt/madina-data/.env`
(mode 600, never in git), starts the stack, applies all migrations, uploads the catalogue pictures, makes the first owner login,
installs the daily backup and writes the values GitHub and Vercel need to `/opt/madina-data/KEYS_TO_COPY.txt`.

| Service | Image | Role |
|---|---|---|
| `db` | `supabase/postgres` 17 | Postgres with pg_cron and pg_net; the cron jobs below register themselves |
| `auth` | `supabase/gotrue` | Email + password login, 6-digit codes, Brevo SMTP, templates from `supabase/templates/` |
| `rest` | `postgrest/postgrest` | Data API; row-level security does the access control |
| `realtime` | `supabase/realtime` | New orders appear in the panel at once |
| `storage` | `supabase/storage-api` | Buckets `media`, `customer`, `documents` (files on the server's disk) |
| `functions` | `supabase/edge-runtime` | `supabase/functions/*`; `deploy/vps/functions-main` checks the login for `invite-staff` and `doc-url` |
| `admin` | built from `admin/` | Only with `PANEL_ON_SERVER='yes'` (compose profile `panel`); normally the panel is on Vercel |
| `caddy` | `caddy` | HTTPS (Let's Encrypt) and the gateway routes `/auth/v1`, `/rest/v1`, `/storage/v1`, `/realtime/v1`, `/functions/v1` |

| Job | When | Does |
|---|---|---|
| `refresh-trending` | every hour | Updates the "Trending" home section |
| `reminder-pushes` | every 2 min | Queues the push for reminders that just went live |
| `push-queue` | every 2 min | Sends scheduled notifications |
| `purge-stale-signups` | every 5 min | Removes sign-ups whose email code was never entered |
| `daily-summary` | 9:00 AM India | Emails the owner yesterday's sale and the running-out list |

The database reaches the functions at `http://functions:9000` with the shared `PUSH_SECRET` (`private.app_config`, set by the scripts).

| Script (`sudo bash deploy/vps/…`) | Does |
|---|---|
| `update.sh` | Pull `main`, migrate, restart (and rebuild the panel if it runs here). What the `VPS deploy` workflow runs. |
| `scripts/migrate.sh` | Applies new files from `supabase/migrations/` as `postgres`, tracked in `supabase_migrations.schema_migrations` |
| `scripts/make-owner.sh` | Another owner login for the panel |
| `scripts/backup.sh` | Database dump + uploaded files to `/opt/madina-data/backups` (cron 2:30 AM, kept 14 days) |
| `scripts/restore.sh` | Puts a backup back |
| `scripts/sql.sh` | SQL prompt |
| `scripts/dc.sh` | `docker compose` with the right files: `ps`, `logs -f auth`, `restart functions` |

Function secrets (`BREVO_API_KEY`, `MAIL_FROM`, `FIREBASE_SERVICE_ACCOUNT`) live in `/opt/madina-data/.env`; change them with
`scripts/set-key.sh`. The same script sets `PANEL_URL` (Site URL and the `/staff-invite` redirect the login service allows) and
`API_DOMAIN`; a replaced API name moves to `API_OLD_DOMAINS` and keeps answering, so installed apps keep working.

The panel never lets anyone sign up: `setup.sh` (or `scripts/make-owner.sh`) makes the first owner. Add every other admin from the
panel (Admin Users). That page creates the login and shows a temporary password once.

---

## 2. Admin panel (`admin/`)

```bash
cd admin && cp .env.example .env.local
```

Fill in `.env.local`:

| Variable | Where from | Notes |
|---|---|---|
| `NEXT_PUBLIC_SUPABASE_URL` | `https://<api domain>` (or `http://localhost:8000` locally) | |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | `ANON_KEY` in `/opt/madina-data/.env` | Safe in the browser; Row Level Security limits it. |
| `SUPABASE_SERVICE_ROLE_KEY` | `SERVICE_ROLE_KEY` in the same file | **Server only.** Used to add admin users and to remove a deleted customer's login. Never put `NEXT_PUBLIC_` in front of it. |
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

**Deploy:** Vercel, root directory `admin`, with `NEXT_PUBLIC_SUPABASE_URL` = `https://<api name>`, `NEXT_PUBLIC_SUPABASE_ANON_KEY` and
`SUPABASE_SERVICE_ROLE_KEY` (all three printed by `setup.sh`). Or on the VPS itself (`PANEL_ON_SERVER='yes'`,
`deploy/vps/admin.Dockerfile`). Any Node 20+ host also works:

```bash
npm run build && npm start
```

After deploying, set these in the panel:

- Settings → Email alerts → **Admin panel address**, so links in emails open the panel. Staff invite emails also open the panel page
  `/staff-invite` at this address. Tell the server the same address: `sudo bash deploy/vps/scripts/set-key.sh PANEL_URL`.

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
