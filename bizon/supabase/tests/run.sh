#!/usr/bin/env bash
# Applies every migration to a THROWAWAY plain-Postgres database, then runs the RLS/function tests.
# Usage:  supabase/tests/run.sh "postgresql://postgres@localhost:5432"      (server URL, no database name)
# It drops and recreates a database called bizon_test. Never point it at a real project.
set -euo pipefail
SERVER="${1:?usage: run.sh postgresql://user@host:port}"
DIR="$(cd "$(dirname "$0")" && pwd)"
DB=bizon_test
psql "$SERVER/postgres" -q -v ON_ERROR_STOP=1 -c "drop database if exists $DB" -c "create database $DB"
P="psql $SERVER/$DB -q -v ON_ERROR_STOP=1"
$P -f "$DIR/00_supabase_stub.sql" >/dev/null
for f in "$DIR"/../migrations/*.sql; do $P -f "$f" >/dev/null; done
echo "migrations applied"
$P -f "$DIR/10_rls_and_functions.sql" 2>&1 | grep -E "NOTICE|ERROR|FAIL" | sed 's/^psql:[^ ]* //'
echo "done (any line starting with ERROR means a failed check)"
