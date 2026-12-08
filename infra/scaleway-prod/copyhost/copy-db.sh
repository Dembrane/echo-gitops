#!/usr/bin/env bash
# Dump the source database and restore it into the production database, over the private
# network. Run on dembrane-prod-copyhost, after the app is stopped on the source (the switch) or
# against a fork (the dry run). Then run post.sh.
set -uo pipefail
cd "$(dirname "$0")" || exit 1
# shellcheck source=env.sh
. ./env.sh
# shellcheck source=step.sh
. ./step.sh

rm -rf ~/copy/dump
step dump src pg_dump -d "$SRC_DB" -Fd -j 4 -Z lz4 --verbose -f ~/copy/dump 2> >(ts "%FT%TZ" >~/copy/dump.log)
du -sb ~/copy/dump >>~/copy/steps.log
# --no-owner --no-acl: ownership and grants are set by post.sh, because the source's roles do
# not exist here.
step restore dst pg_restore -d "$DST_DB" -j 8 --no-owner --no-acl --verbose ~/copy/dump 2> >(ts "%FT%TZ" >~/copy/restore.log)
echo RESTORE_DONE >>~/copy/steps.log
