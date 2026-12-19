#!/usr/bin/env bash
# Applies stub + migrations + seed to a scratch Postgres database and runs the business-rule flow.
# Usage: PGHOST=/tmp PGPORT=5499 PGUSER=postgres supabase/tests/run.sh
set -euo pipefail
cd "$(dirname "$0")/.."
psql -q -c "drop database if exists ameen_test" -c "create database ameen_test"
args=(-q -v ON_ERROR_STOP=1 -d ameen_test -f tests/supabase_stub.sql)
for f in migrations/*.sql; do args+=(-f "$f"); done
psql "${args[@]}" -f seed.sql >/dev/null
psql -q -d ameen_test -f tests/flow_test.sql
psql -q -d ameen_test -f tests/security_test.sql
