#!/usr/bin/env bash
# Opens the database's SQL prompt (what the Supabase "SQL Editor" did). Type \q to leave.
#   sudo bash deploy/vps/scripts/sql.sh
source "$(dirname "$0")/common.sh"
need_root
dc exec db psql -U postgres -h localhost -d postgres
