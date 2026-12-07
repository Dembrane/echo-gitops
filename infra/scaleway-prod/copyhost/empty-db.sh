#!/usr/bin/env bash
# Empties the production database after the dry run, so the night starts from nothing: drops the
# schemas the restore filled and recreates an empty public schema. Logins stay. Typed
# confirmation. Never run it after the switch.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
# shellcheck source=env.sh
. ./env.sh
read -r -p "Type EMPTY PRODUCTION DATABASE to continue: " typed
[ "$typed" = "EMPTY PRODUCTION DATABASE" ] || { echo "not confirmed, nothing changed" >&2; exit 1; }
dst psql -d "$DST_DB" -v ON_ERROR_STOP=1 -c "DROP SCHEMA IF EXISTS public, dbos, drizzle, obs CASCADE; CREATE SCHEMA public;"
