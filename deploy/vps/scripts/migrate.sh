#!/usr/bin/env bash
# Applies new database changes from supabase/migrations (0001, 0002, …) in order. Each runs once, in one
# transaction, as the "postgres" role (the same role the Supabase CLI uses). Safe to run again: done ones are skipped.
# Uses the same bookkeeping table as the Supabase CLI (supabase_migrations.schema_migrations).
source "$(dirname "$0")/common.sh"
need_root

psql_c -c "create schema if not exists supabase_migrations;
  create table if not exists supabase_migrations.schema_migrations (version text primary key, statements text[], name text);
  grant usage on schema supabase_migrations to postgres; grant all on supabase_migrations.schema_migrations to postgres;"

done_list="$(psql_c -tAc "select version from supabase_migrations.schema_migrations")"
applied=0
for f in "$REPO"/supabase/migrations/*.sql; do
  file="$(basename "$f")"; version="${file%%_*}"; name="${file#*_}"; name="${name%.sql}"
  grep -qx "$version" <<<"$done_list" && continue
  echo "  applying $file"
  if ! dc exec -T -e PGOPTIONS="-c client_min_messages=warning" db psql -h localhost -U postgres -d postgres -v ON_ERROR_STOP=1 -q --single-transaction -f "/migrations/$file" </dev/null >/dev/null; then
    die "Migration $file failed (nothing from it was kept). Copy the error above and send it to the developer."
  fi
  psql_c -c "insert into supabase_migrations.schema_migrations(version, name) values ('$version', '$name')"
  applied=$((applied + 1))
done
psql_c -c "notify pgrst, 'reload schema'"
echo "  database changes: $applied new, $(grep -c . <<<"$done_list" || true) already there"
