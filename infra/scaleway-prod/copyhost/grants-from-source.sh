#!/usr/bin/env bash
# Writes ~/copy/grants.sql: the GRANT and REVOKE lines of the source schema, which pg_restore
# --no-acl dropped. Lines for roles that exist only on the source (the provider's admin role,
# postgres, the built-in pg_ roles) and for pg_catalog objects are left out. Read the file
# before post.sh applies it.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
# shellcheck source=env.sh
. ./env.sh
{
  echo '\set ON_ERROR_STOP on'
  src pg_dump -d "$SRC_DB" --schema-only --no-owner | grep -E '^(GRANT|REVOKE) ' | grep -vE 'pg_catalog\.| (TO|FROM) (postgres|doadmin|pg_[a-z_]+)[;, ]'
} >~/copy/grants.sql
wc -l ~/copy/grants.sql
