#!/usr/bin/env bash
# Puts a backup back (for example on a new server, or after a mistake). Everything changed after that backup is lost.
#   sudo bash deploy/vps/scripts/restore.sh /opt/madina-data/backups/db_2026-12-21_0230.dump [files_2026-12-21_0230.tar.gz]
# On a new server: run setup.sh first with the SAME .env (copy /opt/madina-data/.env from the old server), then this.
source "$(dirname "$0")/common.sh"
need_root
db="${1:-}"; files="${2:-}"
[ -f "$db" ] || die "Give the db_….dump file: sudo bash $0 /opt/madina-data/backups/db_….dump [files_….tar.gz]"
[ -z "$files" ] || [ -f "$files" ] || die "No such file: $files"
read -rp "This replaces ALL current data with the backup. Type YES to go on: " ok
[ "$ok" = YES ] || die "Stopped, nothing changed"

say "Stopping the services (database stays on)"
dc stop admin functions auth rest realtime storage caddy
cp "$db" "$DATA_DIR/backups/_restore.dump"
say "Restoring the database"
# --clean drops each object before making it again; "does not exist" notices on a fresh database are normal
dc exec -T db pg_restore -U supabase_admin -d postgres --clean --if-exists \
  /backups/_restore.dump </dev/null || warn "Some objects gave warnings (usually harmless); check the app after this."
rm -f "$DATA_DIR/backups/_restore.dump"
if [ -n "$files" ]; then
  say "Restoring the files"
  rm -rf "$DATA_DIR/storage.old"; mv "$DATA_DIR/storage" "$DATA_DIR/storage.old"
  tar -C "$DATA_DIR" -xzf "$files"
  rm -rf "$DATA_DIR/storage.old"
fi
dc up -d
wait_healthy db auth storage
psql_c -c "notify pgrst, 'reload schema'"
say "Restored. Open the panel and the app and check a few orders."
