#!/usr/bin/env bash
# Writes ~/copy/grants.sql: the GRANT and REVOKE lines of the source schema, which pg_restore
# --no-acl dropped. Read the file before post.sh applies it: lines naming a role that exists
# only on the source (the provider's admin role) must go.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
# shellcheck source=env.sh
. ./env.sh
{
  echo '\set ON_ERROR_STOP on'
  src pg_dump -d "$SRC_DB" --schema-only --no-owner | grep -E '^(GRANT|REVOKE) '
} >~/copy/grants.sql
wc -l ~/copy/grants.sql
