# Shared by the VPS scripts. Not run by itself.
set -euo pipefail

KIT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"     # deploy/vps
REPO="$(cd "$KIT/../.." && pwd)"
DATA_DIR="${DATA_DIR:-/opt/madina-data}"
ENV_FILE="$DATA_DIR/.env"

say()  { printf '\n\033[1;32m▶ %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m! %s\033[0m\n' "$*"; }
die()  { printf '\033[1;31m✗ %s\033[0m\n' "$*" >&2; exit 1; }

need_root() { [ "$(id -u)" = 0 ] || die "Run with sudo: sudo bash $0"; }

panel_here() { [ "$(envget PANEL_ON_SERVER)" = yes ]; }   # admin panel on this server too (default: on Vercel)

dc() { # MADINA_COMPOSE_EXTRA: an extra compose file (local testing only)
  local prof=(); [ -f "$ENV_FILE" ] && panel_here && prof=(--profile panel)
  docker compose --project-directory "$KIT" -f "$KIT/docker-compose.yml" ${MADINA_COMPOSE_EXTRA:+-f "$MADINA_COMPOSE_EXTRA"} \
    --env-file "$ENV_FILE" "${prof[@]}" "$@"
}

envget() { # value of KEY in the .env (single-quoted values)
  local line; line="$(grep -m1 "^$1=" "$ENV_FILE" || true)"
  line="${line#*=}"; line="${line#\'}"; printf '%s' "${line%\'}"
}

psql_db() { dc exec -T db psql -U supabase_admin -d postgres -v ON_ERROR_STOP=1 -q "$@"; }   # SQL from stdin
psql_c() { psql_db "$@" </dev/null; }   # SQL in -c: never swallows what the user types

wait_healthy() { # wait until every service that has a health check reports healthy
  local s tries=90
  for s in "$@"; do
    printf '  waiting for %s' "$s"
    for _ in $(seq $tries); do
      local st; st="$(docker inspect -f '{{if .State.Health}}{{.State.Health.Status}}{{else}}{{.State.Status}}{{end}}' "$(dc ps -q "$s")" 2>/dev/null || true)"
      if [ "$st" = healthy ] || [ "$st" = running ]; then echo ' ✓'; continue 2; fi
      printf '.'; sleep 2
    done
    echo; dc logs --tail 40 "$s"; die "$s did not start"
  done
}

wait_tables() { # storage and auth create their own tables on first start; migrations need them
  for _ in $(seq 90); do
    if psql_c -tAc "select to_regclass('storage.buckets') is not null and to_regclass('auth.users') is not null" 2>/dev/null | grep -q t; then return 0; fi
    sleep 2
  done
  die "The login (auth) and file (storage) services did not set up their tables"
}

# Tell the database where the server functions are and the shared secret it sends them (0008 kick_push / call_function).
link_functions() {
  local secret; secret="$(envget PUSH_SECRET)"
  psql_c -c "insert into private.app_config(key, value) values ('functions_url', 'http://functions:9000'), ('push_secret', \$s\$${secret}\$s\$) on conflict (key) do update set value = excluded.value;"
}

svc_url() { # http://<container ip>:<port> of a service, reachable from this server only
  local ip; ip="$(docker inspect -f '{{range .NetworkSettings.Networks}}{{.IPAddress}}{{end}}' "$(dc ps -q "$1")")"
  [ -n "$ip" ] || die "$1 is not running"
  printf 'http://%s:%s' "$ip" "$2"
}

# Category pictures the catalogue points at: media/seed/*.webp (0033; small for slow phone lines) and the
# original *.png (0015)
upload_seed_media() {
  local url key f n=0 type; url="$(svc_url storage 5000)"; key="$(envget SERVICE_ROLE_KEY)"
  for f in "$REPO"/supabase/seed-media/*.png "$REPO"/supabase/seed-media/*.webp; do
    [ -f "$f" ] || continue
    case "$f" in *.webp) type=image/webp ;; *) type=image/png ;; esac
    curl -fsS --noproxy "*" -o /dev/null -X POST "$url/object/media/seed/$(basename "$f")" \
      -H "Authorization: Bearer $key" -H "apikey: $key" -H "x-upsert: true" -H "Content-Type: $type" \
      --data-binary "@$f" || die "Could not upload $(basename "$f")"
    n=$((n + 1))
  done
  echo "  $n catalogue pictures in place"
}

# The panel's site in Caddy, only when the panel runs on this server (PANEL_URL's host name gets the HTTPS certificate)
write_panel_site() {
  local dir="$DATA_DIR/caddy/panel" host; mkdir -p "$dir"
  if panel_here; then
    host="$(envget PANEL_URL)"; host="${host#https://}"; host="${host%%/*}"
    printf '%s {\n\tencode zstd gzip\n\theader -Server\n\treverse_proxy admin:3000\n}\n' "$host" > "$dir/panel.caddy"
  else
    rm -f "$dir/panel.caddy"
    # a panel container from an earlier setup with PANEL_ON_SERVER=yes is no longer needed
    docker rm -f $(docker ps -aq --filter label=com.docker.compose.project=madina --filter label=com.docker.compose.service=admin) >/dev/null 2>&1 || true
  fi
}

reload_caddy() { dc exec -T caddy caddy reload --config /etc/caddy/Caddyfile </dev/null >/dev/null 2>&1 || dc restart caddy >/dev/null; }

# .env from the first version of this kit (panel always on the server, ADMIN_DOMAIN) → PANEL_URL + PANEL_ON_SERVER
upgrade_env() {
  grep -q '^PANEL_URL=' "$ENV_FILE" && return 0
  local old; old="$(envget ADMIN_DOMAIN)"
  printf "PANEL_URL='https://%s'\nPANEL_ON_SERVER='yes'\n" "${old:-localhost}" >> "$ENV_FILE"
}
