#!/usr/bin/env bash
# usage: seqs.sh <src|dst> <outfile>. Last value of every sequence, to compare source and target.
cd "$(dirname "$0")" || exit 1
# shellcheck source=env.sh
. ./env.sh
if [ "$1" = src ]; then run() { src psql -d "$SRC_DB" "$@"; }; else run() { dst psql -d "$DST_DB" "$@"; }; fi
run -AtF'|' -c "select schemaname||'.'||sequencename, coalesce(last_value::text,'null') from pg_sequences where schemaname in ('public','dbos','drizzle') order by 1" | sort >"$2"
