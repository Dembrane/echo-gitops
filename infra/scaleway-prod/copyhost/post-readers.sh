#!/usr/bin/env bash
# After privileges.sh: takes back the select that Scaleway's readonly privilege gave the two
# read-only logins on every table, then applies the source's own grants and role settings, so
# grafana_obs reads the obs views and agent_reader only its granted columns.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
# shellcheck source=env.sh
. ./env.sh
# shellcheck source=step.sh
. ./step.sh

for s in public dbos drizzle; do
  for r in grafana_obs agent_reader; do
    dst psql -d "$DST_DB" -q -c "REVOKE ALL ON ALL TABLES IN SCHEMA $s FROM $r"
  done
done
step grants_again dst psql -d "$DST_DB" -q -f ~/copy/grants.sql >~/copy/grants2.out 2>&1
step role_settings dst psql -d "$DST_DB" -f roleconf.sql >~/copy/roleconf.out 2>&1
