#!/usr/bin/env bash
# Changes one key in the server settings (/opt/madina-data/.env) and restarts what uses it.
#   sudo bash deploy/vps/scripts/set-key.sh FIREBASE_SERVICE_ACCOUNT   (then paste the whole .json file, Enter)
#   sudo bash deploy/vps/scripts/set-key.sh BREVO_API_KEY
#   sudo bash deploy/vps/scripts/set-key.sh PANEL_URL      admin panel address (Vercel, or your domain on Vercel)
#   sudo bash deploy/vps/scripts/set-key.sh API_DOMAIN     new API name (e.g. after buying a domain); the old name keeps working
# Allowed: FIREBASE_SERVICE_ACCOUNT BREVO_API_KEY MAIL_FROM SMTP_USER SMTP_PASS SMTP_SENDER_EMAIL PANEL_URL API_DOMAIN
source "$(dirname "$0")/common.sh"
need_root
KEY="${1:-}"
case "$KEY" in
  FIREBASE_SERVICE_ACCOUNT|BREVO_API_KEY|MAIL_FROM|SMTP_USER|SMTP_PASS|SMTP_SENDER_EMAIL|PANEL_URL|API_DOMAIN) ;;
  *) die "Which key? One of: FIREBASE_SERVICE_ACCOUNT BREVO_API_KEY MAIL_FROM SMTP_USER SMTP_PASS SMTP_SENDER_EMAIL PANEL_URL API_DOMAIN" ;;
esac
if [ "$KEY" = FIREBASE_SERVICE_ACCOUNT ]; then
  echo "Paste the whole Firebase service account .json file, then press Enter:"
  VALUE="$(python3 -c '
import json, sys
buf = ""
for line in sys.stdin:
    buf += line
    try:
        d = json.loads(buf)
    except ValueError:
        continue
    assert d.get("type") == "service_account" and d.get("private_key"), "not a Firebase service account file"
    print(json.dumps(d, separators=(",", ":"))); break
')" || die "That was not the Firebase service account JSON"
else
  read -rp "New value for $KEY: " VALUE
fi
[ -n "$VALUE" ] || die "Empty value, nothing changed"
if [ "$KEY" = PANEL_URL ]; then
  VALUE="${VALUE%/}"; [[ "$VALUE" == https://* ]] || VALUE="https://$VALUE"
  [[ "$VALUE" =~ ^https://[A-Za-z0-9.-]+$ ]] || die "Give just the address, like https://madina-power-tools.vercel.app"
fi
if [ "$KEY" = API_DOMAIN ]; then
  VALUE="${VALUE#https://}"; VALUE="${VALUE%%/*}"
  [[ "$VALUE" =~ ^[A-Za-z0-9.-]+\.[A-Za-z]{2,}$ ]] || die "Give just the name, like api.madinapowertools.in"
  OLD="$(envget API_DOMAIN)"
fi
[[ "$VALUE" != *"'"* ]] || die "Please do not use the ' character"
cp "$ENV_FILE" "$ENV_FILE.bak"
KEY="$KEY" VALUE="$VALUE" python3 - "$ENV_FILE" <<'PY'
import os, sys
p = sys.argv[1]; k = os.environ["KEY"]; v = os.environ["VALUE"]
lines = open(p).read().splitlines()
out, done = [], False
for l in lines:
    if l.startswith(k + "="):
        out.append(f"{k}='{v}'"); done = True
    else:
        out.append(l)
if not done: out.append(f"{k}='{v}'")
open(p, "w").write("\n".join(out) + "\n")
PY
chmod 600 "$ENV_FILE" "$ENV_FILE.bak"

if [ "$KEY" = API_DOMAIN ]; then
  # apps already on phones still call the old name: keep answering it
  if [ -n "$OLD" ] && [ "$OLD" != "$VALUE" ]; then
    olds="$(envget API_OLD_DOMAINS)"; olds="$(echo "$olds $OLD" | tr ' ' '\n' | grep -vx "$VALUE" | grep . | sort -u | tr '\n' ' ' | xargs)"
    KEY=API_OLD_DOMAINS VALUE="$olds" python3 - "$ENV_FILE" <<'PY'
import os, sys
p = sys.argv[1]; k = os.environ["KEY"]; v = os.environ["VALUE"]
lines = [l for l in open(p).read().splitlines() if not l.startswith(k + "=")] + [f"{k}='{v}'"]
open(p, "w").write("\n".join(lines) + "\n")
PY
  fi
  NO_PULL=1 bash "$KIT/update.sh"
  say "New API address: https://$VALUE (the old one still works)."
  warn "Now: GitHub secret SUPABASE_URL and Vercel NEXT_PUBLIC_SUPABASE_URL = https://$VALUE, redeploy Vercel, build a new app."
  exit 0
fi

dc up -d auth functions >/dev/null
if [ "$KEY" = PANEL_URL ]; then write_panel_site; reload_caddy; fi
say "$KEY saved; login and functions restarted with it."
[ "$KEY" = PANEL_URL ] && echo "Also set it in the panel: Settings → Email alerts → Admin panel web address = $VALUE"
true
