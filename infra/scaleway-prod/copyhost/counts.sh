#!/usr/bin/env bash
# usage: counts.sh <src|dst> <outfile>. Exact row count per table, four at a time.
cd "$(dirname "$0")" || exit 1
# shellcheck source=env.sh
. ./env.sh
if [ "$1" = src ]; then run() { src psql -d "$SRC_DB" "$@"; }; else run() { dst psql -d "$DST_DB" "$@"; }; fi
run -Atc "select format('%I.%I', schemaname, tablename) from pg_tables where schemaname in ('public','dbos','drizzle') order by 1" |
  while read -r t; do echo "$t|$(run -Atc "select count(*) from $t")"; done | sort >"$2"
