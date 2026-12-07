#!/usr/bin/env bash
# After the restore: the read-only logins, the grants, planner statistics, and the sequence and
# row-count listings to compare with the source (counts.sh and seqs.sh src, then diff).
# Needs ~/copy/readers.env (GRAFANA_DB_PASSWORD, AGENT_READER_PASSWORD), made by
# secrets/scaleway-prod/seal.sh, and ~/copy/grants.sql from grants-from-source.sh.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
# shellcheck source=env.sh
. ./env.sh
# shellcheck source=step.sh
. ./step.sh
# shellcheck source=/dev/null
. ~/copy/readers.env

step extensions dst psql -d "$DST_DB" -Atc "select extname||' '||extversion from pg_extension order by 1" >~/copy/ext_dst.txt 2>&1
step readers dst psql -d "$DST_DB" -q -v grafana_pw="$GRAFANA_DB_PASSWORD" -v agent_pw="$AGENT_READER_PASSWORD" -f readers.sql
step grants dst psql -d "$DST_DB" -q -f ~/copy/grants.sql >~/copy/grants.out 2>&1
step role_settings dst psql -d "$DST_DB" -f roleconf.sql >~/copy/roleconf.out 2>&1
step analyze dst vacuumdb -d "$DST_DB" --analyze-only -j 4 >~/copy/analyze.out 2>&1
step seqs_target bash seqs.sh dst ~/copy/seqs_dst.txt
step counts_target bash counts.sh dst ~/copy/counts_dst.txt
echo POST_DONE >>~/copy/steps.log
