#!/usr/bin/env bash
# Run on the operator's machine (not the copy host) after post.sh: gives the SQL-made logins
# grafana_obs and agent_reader the CONNECT right, which Scaleway grants only through its own
# privilege API. The readonly privilege also grants select on every public table, which
# post-readers.sh takes away again.
# Needs the dembrane-prod-operator key in the environment and ~/.config/dembrane-prod/infra.env.
set -euo pipefail
id="$(grep '^DB_INSTANCE_ID=' "$HOME/.config/dembrane-prod/infra.env" | cut -d= -f2-)"
for u in grafana_obs agent_reader; do
  scw rdb privilege set "instance-id=${id##*/}" database-name=dembrane "user-name=$u" permission=readonly region=nl-ams
done
