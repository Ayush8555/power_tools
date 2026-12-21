#!/usr/bin/env bash
# Changes one key in the server settings (/opt/madina-data/.env) and restarts what uses it.
#   sudo bash deploy/vps/scripts/set-key.sh FIREBASE_SERVICE_ACCOUNT   (then paste the whole .json file, Enter)
#   sudo bash deploy/vps/scripts/set-key.sh BREVO_API_KEY
# Allowed: FIREBASE_SERVICE_ACCOUNT BREVO_API_KEY MAIL_FROM SMTP_USER SMTP_PASS SMTP_SENDER_EMAIL
source "$(dirname "$0")/common.sh"
need_root
KEY="${1:-}"
case "$KEY" in
  FIREBASE_SERVICE_ACCOUNT|BREVO_API_KEY|MAIL_FROM|SMTP_USER|SMTP_PASS|SMTP_SENDER_EMAIL) ;;
  *) die "Which key? One of: FIREBASE_SERVICE_ACCOUNT BREVO_API_KEY MAIL_FROM SMTP_USER SMTP_PASS SMTP_SENDER_EMAIL" ;;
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
dc up -d auth functions >/dev/null
say "$KEY saved; login and functions restarted with it."
