#!/usr/bin/env bash
# Makes the first owner login for the admin panel (or another owner later). The panel itself never allows sign-up.
#   sudo bash deploy/vps/scripts/make-owner.sh
source "$(dirname "$0")/common.sh"
need_root

read -rp "Owner's name: " NAME
read -rp "Owner's email: " EMAIL
EMAIL="$(tr '[:upper:]' '[:lower:]' <<<"$EMAIL" | xargs)"
[[ "$EMAIL" =~ ^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$ ]] || die "That email does not look right"
while true; do
  read -rsp "Password (8+ characters, a letter and a number): " PASS; echo
  [[ ${#PASS} -ge 8 && "$PASS" =~ [A-Za-z] && "$PASS" =~ [0-9] ]] && break
  warn "Too weak: at least 8 characters with a letter and a number."
done

key="$(envget SERVICE_ROLE_KEY)"; url="$(svc_url auth 9999)"
body="$(NAME="$NAME" EMAIL="$EMAIL" PASS="$PASS" python3 -c 'import json,os; print(json.dumps({"email":os.environ["EMAIL"],"password":os.environ["PASS"],"email_confirm":True,"user_metadata":{"is_admin":True,"name":os.environ["NAME"]}}))')"
code="$(curl -sS --noproxy "*" -o /tmp/madina-owner.json -w '%{http_code}' -X POST "$url/admin/users" \
  -H "Authorization: Bearer $key" -H "apikey: $key" -H "Content-Type: application/json" -d "$body")"
if [ "$code" != 200 ] && [ "$code" != 201 ]; then
  if grep -q email_exists /tmp/madina-owner.json; then warn "This email already has a login; making it an owner."
  else cat /tmp/madina-owner.json; rm -f /tmp/madina-owner.json; die "Could not create the login"; fi
fi
rm -f /tmp/madina-owner.json

n="$(psql_db -tA -v name="$NAME" -v email="$EMAIL" <<'SQL'
insert into public.admins(auth_user_id, name, email, role)
select id, :'name', email, 'owner' from auth.users where email = :'email'
on conflict do nothing
returning 1;
SQL
)"
if [ -n "$n" ]; then say "Owner login ready: $EMAIL. Open the admin panel and sign in."
else warn "$EMAIL was already in the panel's admin list (nothing changed)."; fi
