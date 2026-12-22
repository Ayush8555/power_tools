#!/usr/bin/env bash
# Brings the server up to the latest code on GitHub (main): server functions, database changes (and the admin
# panel, only if it runs on this server; on Vercel it updates itself on every push to main).
# Safe to run any time; data is never deleted. GitHub: Actions → "VPS deploy" runs exactly this over SSH.
#   sudo bash /opt/madina/deploy/vps/update.sh
source "$(dirname "$0")/scripts/common.sh"
need_root
[ -f "$ENV_FILE" ] || die "No $ENV_FILE yet: run setup.sh first"

if [ -z "${MADINA_PULLED:-}" ] && [ -z "${NO_PULL:-}" ]; then
  say "Getting the latest code from GitHub"
  git -C "$REPO" fetch --quiet origin main
  git -C "$REPO" reset --quiet --hard origin/main
  git -C "$REPO" log -1 --format='  now at %h  %s'
  MADINA_PULLED=1 exec bash "$REPO/deploy/vps/update.sh"   # run the new copy of this script
fi

mkdir -p "$DATA_DIR"/{db,storage,deno-cache,backups,caddy/data,caddy/config,caddy/panel}
upgrade_env
write_panel_site

if panel_here; then
  say "Building the admin panel (3–6 minutes)"
  dc build --quiet admin
fi

say "Starting everything"
dc up -d --remove-orphans
services=(db auth storage photocache rest realtime functions caddy); panel_here && services+=(admin)
wait_healthy "${services[@]}"
reload_caddy
wait_tables

say "Database changes"
bash "$KIT/scripts/migrate.sh" </dev/null
link_functions

say "Catalogue pictures"
upload_seed_media

dc restart functions photocache >/dev/null    # pick up new function code and photo cache settings
docker image prune -f >/dev/null 2>&1 || true

api="$(envget API_DOMAIN)"; panel="$(envget PANEL_URL)"
if curl -fsS -m 20 --noproxy "*" -o /dev/null "https://$api/auth/v1/health"; then
  say "Done. API: https://$api   Admin panel: $panel"
else
  warn "Everything runs, but https://$api does not answer yet. If this is the first install, check that the DNS"
  warn "record for $api points at this server, then wait a few minutes (the HTTPS certificate comes by itself)."
fi
