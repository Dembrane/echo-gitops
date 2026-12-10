#!/usr/bin/env bash
# A way into staging's database that needs nothing but a Scaleway IAM key with rights on the
# dembrane-staging project (the staging operator key, ~/.config/dembrane-staging/operator.env).
# Everything else comes from the Scaleway API with that key: the cluster's kubeconfig, the
# database's private address, and a temporary database login made for this session and deleted
# when it ends. The database has no public endpoint, so the connection runs through a pod in the
# staging cluster, over the private network.
#
#   db.sh                 psql in the cluster, read-only login
#   db.sh --write         the same with a login that may change rows (not the schema)
#   db.sh --forward       forward the database to localhost:15432 for a local psql or GUI;
#                         prints the connection string; Ctrl-C ends it and deletes the login
#
# Production would work the same way, read-only by default, with the production operator key
# and project; it is not wired here.
set -euo pipefail

MODE=psql PERMISSION=readonly
for a in "$@"; do
  case "$a" in
    --write) PERMISSION=readwrite ;;
    --forward) MODE=forward ;;
    -h | --help) sed -n '2,15p' "$0"; exit 0 ;;
    *) echo "unknown argument: $a" >&2; exit 2 ;;
  esac
done

if [ -z "${SCW_SECRET_KEY:-}" ]; then
  set -a; . "$HOME/.config/dembrane-staging/operator.env"; set +a
fi
export SCW_DEFAULT_REGION=nl-ams
for t in scw kubectl jq openssl; do command -v $t >/dev/null || { echo "needs $t" >&2; exit 1; }; done

work=$(mktemp -d); chmod 700 "$work"
user="ops_$(whoami | tr -cd 'a-z0-9' | cut -c1-12)_$(date +%m%d%H%M)"
pod="db-session-$(date +%s)"
instance='' kube="$work/kubeconfig"

cleanup() {
  set +e
  [ -f "$kube" ] && KUBECONFIG="$kube" kubectl -n db-browser delete pod "$pod" --ignore-not-found --wait=false >/dev/null 2>&1
  # The grant has to go first: a login with privileges cannot be dropped.
  if [ -n "$instance" ]; then
    scw rdb privilege set instance-id="$instance" database-name=dembrane user-name="$user" permission=none >/dev/null 2>&1
    if scw rdb user delete instance-id="$instance" name="$user" >/dev/null 2>&1; then echo "login $user deleted" >&2
    else echo "could not delete login $user: remove it with scw rdb user delete" >&2; fi
  fi
  rm -rf "$work"
}
trap cleanup EXIT INT TERM

cluster=$(scw k8s cluster list name=dembrane-staging -o json | jq -r '.[] | select(.name=="dembrane-staging") | .id')
[ -n "$cluster" ] || { echo "no cluster dembrane-staging for this key" >&2; exit 1; }
scw k8s kubeconfig get "$cluster" > "$kube" 2>/dev/null
chmod 600 "$kube"

instance=$(scw rdb instance list name=dembrane-staging -o json | jq -r '.[] | select(.name=="dembrane-staging") | .id')
[ -n "$instance" ] || { echo "no database dembrane-staging for this key" >&2; exit 1; }
read -r host port < <(scw rdb instance get "$instance" -o json |
  jq -r '.endpoints[] | select(.private_network != null) | "\(.ip) \(.port)"' | head -1)
[ -n "${host:-}" ] || { echo "the database has no private endpoint" >&2; exit 1; }

# A new login for this session only: Scaleway makes it and grants it on the app's database.
# Scaleway wants upper and lower case, a digit and a symbol in every password.
pass="Dm-7$(openssl rand -hex 22)"
scw rdb user create instance-id="$instance" name="$user" password="$pass" is-admin=false >/dev/null
scw rdb privilege set instance-id="$instance" database-name=dembrane user-name="$user" permission="$PERMISSION" >/dev/null
echo "login $user ($PERMISSION) made through the Scaleway API" >&2

export KUBECONFIG="$kube"
if [ "$MODE" = psql ]; then
  # -t only with a terminal, so a query can also be piped in: echo "select 1" | db.sh
  kubectl -n db-browser run "$pod" --rm "$([ -t 0 ] && echo -it || echo -i)" --restart=Never --image=postgres:16 \
    --env="PGPASSWORD=$pass" --env="PGSSLMODE=require" -- \
    psql -h "$host" -p "$port" -U "$user" dembrane
else
  kubectl -n db-browser run "$pod" --restart=Never --image=alpine/socat:1.8.0.3 -- \
    "TCP-LISTEN:5432,fork,reuseaddr" "TCP:$host:$port" >/dev/null
  kubectl -n db-browser wait --for=condition=Ready "pod/$pod" --timeout=90s >/dev/null
  echo "postgresql://$user:$pass@127.0.0.1:15432/dembrane?sslmode=require" >&2
  echo "Ctrl-C ends the session and deletes the login." >&2
  kubectl -n db-browser port-forward "pod/$pod" 15432:5432
fi
