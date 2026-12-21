#!/usr/bin/env bash
# Daily backup (setup.sh puts it in cron at 2:30 AM): the whole database + all uploaded files.
# Kept in /opt/madina-data/backups for 14 days. Copy one to your laptop now and then (see the guide, "Backup").
#   sudo bash deploy/vps/scripts/backup.sh
source "$(dirname "$0")/common.sh"
need_root
KEEP_DAYS="${KEEP_DAYS:-14}"
stamp="$(date +%Y-%m-%d_%H%M)"
dir="$DATA_DIR/backups"; mkdir -p "$dir"

say "Database → $dir/db_$stamp.dump"
dc exec -T db pg_dump -U supabase_admin -d postgres -Fc -f "/backups/db_$stamp.dump" </dev/null
say "Files → $dir/files_$stamp.tar.gz"
tar -C "$DATA_DIR" -czf "$dir/files_$stamp.tar.gz" storage

chmod 600 "$dir"/*_"$stamp".*
find "$dir" -name 'db_*.dump' -mtime +"$KEEP_DAYS" -delete
find "$dir" -name 'files_*.tar.gz' -mtime +"$KEEP_DAYS" -delete
ls -lh "$dir" | tail -n +2
