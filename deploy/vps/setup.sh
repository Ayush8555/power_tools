#!/usr/bin/env bash
# First install on a new Ubuntu server (22.04 or 24.04, 4 GB RAM or more). Asks a few questions, then sets up everything:
# Docker, firewall, database, login, files, server functions, HTTPS, daily backup, the first owner login.
# The admin panel runs on Vercel (default); answer "server" to run it here as well.
#   git clone https://github.com/Ayush8555/power_tools.git /opt/madina
#   sudo bash /opt/madina/deploy/vps/setup.sh
# Running it again is safe: it keeps the existing passwords and keys (/opt/madina-data/.env).
source "$(dirname "$0")/scripts/common.sh"
need_root

ask() { # ask VAR "question" [default]
  local v; read -rp "$2${3:+ [$3]}: " v; v="${v:-${3:-}}"
  [ -n "$v" ] || die "This is needed: $2"
  [[ "$v" != *"'"* ]] || die "Please do not use the ' character"
  printf -v "$1" '%s' "$v"
}
rand() { openssl rand -hex "$1"; }
b64url() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }
jwt() { # jwt <role> <secret>: a key that never expires in practice (10 years), as Supabase makes them
  local now h p s; now="$(date +%s)"
  h="$(printf '{"alg":"HS256","typ":"JWT"}' | b64url)"
  p="$(printf '{"role":"%s","iss":"supabase","iat":%s,"exp":%s}' "$1" "$now" "$((now + 315360000))" | b64url)"
  s="$(printf '%s.%s' "$h" "$p" | openssl dgst -sha256 -hmac "$2" -binary | b64url)"
  printf '%s.%s.%s' "$h" "$p" "$s"
}

# ------------------------------------------------------------------ 1. server basics
if [ -z "${SKIP_SYSTEM:-}" ]; then
  say "Server basics: time zone, packages, Docker, firewall"
  timedatectl set-timezone Asia/Kolkata 2>/dev/null || true
  export DEBIAN_FRONTEND=noninteractive
  # A new server installs its own security updates for the first minutes: wait for them instead of failing
  echo 'DPkg::Lock::Timeout "900";' > /etc/apt/apt.conf.d/90madina-wait-for-lock
  apt-get update -qq
  apt-get install -y -qq git curl openssl python3 ufw ca-certificates cron openssh-client >/dev/null
  command -v docker >/dev/null || curl -fsSL https://get.docker.com | sh
  systemctl enable --now docker cron >/dev/null 2>&1 || true
  # a little swap so building the admin panel never runs out of memory
  if [ "$(swapon --noheadings | wc -l)" = 0 ] && [ ! -f /swapfile ]; then
    fallocate -l 2G /swapfile && chmod 600 /swapfile && mkswap /swapfile >/dev/null && swapon /swapfile
    echo '/swapfile none swap sw 0 0' >> /etc/fstab
  fi
  ufw allow OpenSSH >/dev/null; ufw allow 80/tcp >/dev/null; ufw allow 443 >/dev/null
  ufw --force enable >/dev/null
fi

# ------------------------------------------------------------------ 2. settings and secrets
mkdir -p "$DATA_DIR"; chmod 700 "$DATA_DIR"
if [ -f "$ENV_FILE" ]; then
  say "Using the existing settings in $ENV_FILE"
else
  say "A few questions (the answers stay on this server only)"
  ip="$(curl -fsS -m 10 https://api.ipify.org 2>/dev/null || hostname -I | awk '{print $1}')"
  echo "API address: the name the app and the panel use to reach this server. With your own domain, first make a DNS"
  echo "'A' record 'api' pointing at $ip (guide, step 2). No domain yet? Press Enter for a free name that already points here."
  ask API_DOMAIN   "API address, e.g. api.madinapowertools.in" "api.${ip//./-}.sslip.io"
  ask ACME_EMAIL   "Your email (for the free HTTPS certificate notices)"
  echo; echo "Admin panel: on Vercel (recommended) or on this server?"
  ask PANEL_WHERE  "Type vercel or server" "vercel"
  case "$PANEL_WHERE" in
    vercel|Vercel|VERCEL)
      PANEL_ON_SERVER=no
      echo "The panel's Vercel address. Not made yet? Press Enter; after Vercel gives you the address, run"
      echo "  sudo bash $KIT/scripts/set-key.sh PANEL_URL   (guide, step 7)"
      ask PANEL_URL "Panel address on Vercel" "https://madina-power-tools.vercel.app" ;;
    server|Server|SERVER)
      PANEL_ON_SERVER=yes
      echo "Make a DNS 'A' record 'admin' pointing at $ip first."
      ask PANEL_HOST "Panel address, e.g. admin.madinapowertools.in"
      PANEL_URL="https://${PANEL_HOST#https://}" ;;
    *) die "Please type vercel or server" ;;
  esac
  PANEL_URL="${PANEL_URL%/}"
  [[ "$PANEL_URL" =~ ^https://[A-Za-z0-9.-]+$ ]] || die "The panel address must look like https://name.vercel.app"
  echo; echo "Brevo email (Brevo → SMTP & API). Sign-up codes and password resets go out through this."
  ask SMTP_USER    "Brevo SMTP login (like xxxx@smtp-brevo.com)"
  ask SMTP_PASS    "Brevo SMTP key"
  ask SMTP_SENDER_EMAIL "Sender email verified in Brevo, e.g. orders@madinapowertools.in"
  ask BREVO_API_KEY "Brevo API key (xkeysib-…)"
  echo; echo "Firebase service account (push notifications): open the .json file from Firebase in Notepad,"
  echo "copy ALL of it and paste it here, then press Enter. (Type skip to add it later.)"
  FIREBASE_SERVICE_ACCOUNT="$(python3 -c '
import json, sys
buf = ""
for line in sys.stdin:
    if not buf.strip() and line.strip().lower() == "skip": break
    if not buf.strip() and not line.strip(): continue
    buf += line
    try:
        d = json.loads(buf)
    except ValueError:
        continue
    assert d.get("type") == "service_account" and d.get("private_key"), "not a Firebase service account file"
    print(json.dumps(d, separators=(",", ":"))); break
')" || die "That was not the Firebase service account JSON"
  [ -n "$FIREBASE_SERVICE_ACCOUNT" ] || warn "No Firebase key: push notifications stay off until you add it (guide, step 12)."

  JWT_SECRET="$(rand 32)"
  umask 077
  cat > "$ENV_FILE" <<ENV
# Madina Power Tools server settings. SECRET: never share, never put in GitHub. Back it up (guide, step 13).
DATA_DIR='$DATA_DIR'
API_DOMAIN='$API_DOMAIN'
API_OLD_DOMAINS=''
ACME_EMAIL='$ACME_EMAIL'
PANEL_URL='$PANEL_URL'
PANEL_ON_SERVER='$PANEL_ON_SERVER'

POSTGRES_PASSWORD='$(rand 24)'
JWT_SECRET='$JWT_SECRET'
ANON_KEY='$(jwt anon "$JWT_SECRET")'
SERVICE_ROLE_KEY='$(jwt service_role "$JWT_SECRET")'
SECRET_KEY_BASE='$(rand 48)'
REALTIME_ENC_KEY='$(rand 8)'
PUSH_SECRET='$(rand 24)'

SMTP_HOST='smtp-relay.brevo.com'
SMTP_PORT='587'
SMTP_USER='$SMTP_USER'
SMTP_PASS='$SMTP_PASS'
SMTP_SENDER_EMAIL='$SMTP_SENDER_EMAIL'
SMTP_SENDER_NAME='Madina Power Tools'
BREVO_API_KEY='$BREVO_API_KEY'
MAIL_FROM='Madina Power Tools <$SMTP_SENDER_EMAIL>'
FIREBASE_SERVICE_ACCOUNT='$FIREBASE_SERVICE_ACCOUNT'
ENV
  umask 022
  say "Settings saved in $ENV_FILE"
fi
grep -q "^DATA_DIR='$DATA_DIR'" "$ENV_FILE" || die "$ENV_FILE belongs to another data folder"

# ------------------------------------------------------------------ 3. start everything
NO_PULL=1 bash "$KIT/update.sh"

# ------------------------------------------------------------------ 4. daily backup at 2:30 AM
cat > /etc/cron.d/madina-backup <<CRON
30 2 * * * root DATA_DIR=$DATA_DIR bash $KIT/scripts/backup.sh >> /var/log/madina-backup.log 2>&1
CRON
chmod 644 /etc/cron.d/madina-backup

# ------------------------------------------------------------------ 5. first owner login
if [ "$(psql_c -tAc "select count(*) from public.admins where role = 'owner'")" = 0 ]; then
  say "First owner login for the admin panel"
  bash "$KIT/scripts/make-owner.sh"
fi

# ------------------------------------------------------------------ 6. key for GitHub's "VPS deploy" button
# This key can do one thing only: run update.sh (forced command). It cannot open a shell on the server.
key=/root/.ssh/madina_deploy
if [ ! -f "$key" ]; then
  mkdir -p /root/.ssh && chmod 700 /root/.ssh
  ssh-keygen -q -t ed25519 -N '' -C madina-github-deploy -f "$key"
  printf 'command="bash %s/update.sh",no-port-forwarding,no-X11-forwarding,no-agent-forwarding,no-pty %s\n' \
    "$KIT" "$(cat "$key.pub")" >> /root/.ssh/authorized_keys
  chmod 600 /root/.ssh/authorized_keys
fi

# ------------------------------------------------------------------ 7. what to copy into GitHub and Vercel
summary="$DATA_DIR/KEYS_TO_COPY.txt"
rm -f "$DATA_DIR/GITHUB_SECRETS.txt"
umask 077
{
  echo "SECRET FILE: only for GitHub and Vercel, never send it to anyone."
  echo
  echo "=== GitHub → Settings → Secrets and variables → Actions (guide, step 6) ==="
  echo "SUPABASE_URL      = https://$(envget API_DOMAIN)"
  echo "SUPABASE_ANON_KEY = $(envget ANON_KEY)"
  echo "VPS_HOST          = $(curl -fsS -m 10 https://api.ipify.org 2>/dev/null || hostname -I | awk '{print $1}')"
  echo "VPS_SSH_KEY       = the whole key at the end of this file, BEGIN and END lines included"
  echo
  if ! panel_here; then
    echo "=== Vercel → Project → Settings → Environment Variables (guide, step 7) ==="
    echo "NEXT_PUBLIC_SUPABASE_URL      = https://$(envget API_DOMAIN)"
    echo "NEXT_PUBLIC_SUPABASE_ANON_KEY = $(envget ANON_KEY)"
    echo "SUPABASE_SERVICE_ROLE_KEY     = $(envget SERVICE_ROLE_KEY)"
    echo
  fi
  echo "=== VPS_SSH_KEY ==="
  cat "$key"
} > "$summary"
umask 022
say "All set."
echo "API:          https://$(envget API_DOMAIN)"
echo "Admin panel:  $(envget PANEL_URL)$(panel_here || echo '  (on Vercel: guide, step 7)')"
echo "Keys to copy into GitHub and Vercel: sudo cat $summary"
