# shellcheck shell=bash
# Sourced by the other scripts: connection settings and the PostgreSQL 16 tools on the path.
# shellcheck source=/dev/null
. ~/copy/hosts.env
export PATH=/usr/lib/postgresql/16/bin:$PATH PGSSLMODE=require
src() { PGPASSWORD=$SRC_PASSWORD "$@" -h "$SRC_HOST" -p "$SRC_PORT" -U "$SRC_USER"; }
dst() { PGPASSWORD=$DST_PASSWORD "$@" -h "$DST_HOST" -p "$DST_PORT" -U "$DST_USER"; }
