#!/usr/bin/env bash
# Builds the six SealedSecrets of the production cluster on Scaleway into this folder.
#
# Run it only after the cluster exists and sealed-secrets runs in it (infra/scaleway-prod, then
# addons/install.sh): it seals with that cluster's own controller certificate, so a secret sealed
# for DigitalOcean is never reused. Reads, never prints, values from:
#   (a) the live DigitalOcean secrets, with ~/.kube/prod-argocd.yaml: AUTH_SECRET,
#       INVITE_HASH_SECRET and HTTP_PROXY_SECRET stay as they are, or everyone is signed out and
#       every invite link breaks; the other kept keys (GCP_SA_JSON, SendGrid, Mollie, sam, ...) too;
#   (b) the Terraform outputs in ~/.config/dembrane-prod/ (database.env, infra.env, app.env,
#       storage.env, mail.env, registry-pull.env).
# Writes only the sealed files here, and ~/.config/dembrane-prod/readers.env once (the passwords
# of the Grafana and sam read-only logins, which copyhost/post.sh creates in SQL).
#
#   seal.sh --check   only checks that everything it needs is reachable; writes nothing
#   seal.sh           builds the six files
#
# Commit the sealed files. Apply them with kubectl --kubeconfig ~/.kube/scaleway-prod.yaml apply -f.
set -euo pipefail

DO_KUBE="${DO_KUBE:-$HOME/.kube/prod-argocd.yaml}"
NEW_KUBE="${NEW_KUBE:-$HOME/.kube/scaleway-prod.yaml}"
CONF="${CONF:-$HOME/.config/dembrane-prod}"
OUT="$(cd "$(dirname "$0")" && pwd)"
WEB_NS=dembrane-web-prod
MON_NS=monitoring

for f in database.env infra.env app.env storage.env mail.env registry-pull.env; do
  [[ -r "$CONF/$f" ]] || { echo "missing $CONF/$f: apply infra/scaleway-prod first" >&2; exit 1; }
done
kdo() { kubectl --kubeconfig "$DO_KUBE" "$@"; }
knew() { kubectl --kubeconfig "$NEW_KUBE" "$@"; }

# Read one KEY=value line of an env file without sourcing it.
val() { grep -m1 "^$2=" "$CONF/$1" | cut -d= -f2- | tr -d '\n'; }

kdo -n "$WEB_NS" get secret dembrane-web-prod-secrets >/dev/null
kdo -n "$MON_NS" get secret monitoring-secrets grafana-obs-db grafana-cloud-sql-sa grafana-google-sources >/dev/null
knew -n kube-system get deploy sealed-secrets >/dev/null
echo "DigitalOcean secrets and the new cluster's sealed-secrets controller are reachable"
[[ "${1:-}" == "--check" ]] && exit 0

umask 077
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cert="$work/cert.pem"
kubeseal --kubeconfig "$NEW_KUBE" --controller-name sealed-secrets --controller-namespace kube-system --fetch-cert >"$cert"

# A folder of one file per key, so a value with newlines (a PEM, a JSON key) survives.
dump_secret() { # ns name dir [keys to skip...]
  local ns=$1 name=$2 dir=$3 k
  shift 3
  mkdir -p "$dir"
  kdo -n "$ns" get secret "$name" -o json | jq -r '.data | keys[]' | while read -r k; do
    for skip in "$@"; do [[ "$k" == "$skip" ]] && continue 2; done
    kdo -n "$ns" get secret "$name" -o json | jq -r --arg k "$k" '.data[$k]' | base64 -d >"$dir/$k"
  done
}
seal() { # ns name dir outfile
  kubectl create secret generic "$2" -n "$1" --from-file="$3" --dry-run=client -o yaml |
    kubeseal --cert "$cert" --format yaml >"$OUT/$4"
  echo "wrote $4"
}

# 1. The application secret.
d="$work/web"
dump_secret "$WEB_NS" dembrane-web-prod-secrets "$d" DATABASE_URL MIGRATION_DATABASE_URL DATABASE_CA_CERT S3_ACCESS_KEY S3_SECRET_KEY
val database.env APP_DATABASE_URL >"$d/DATABASE_URL"
val database.env DATABASE_URL >"$d/MIGRATION_DATABASE_URL"
# Object storage uses the storage key (default project: the bucket's), models the app key.
val storage.env SCW_STORAGE_ACCESS_KEY >"$d/S3_ACCESS_KEY"
val storage.env SCW_STORAGE_SECRET_KEY >"$d/S3_SECRET_KEY"
# The app key carries model access in the production project.
if [[ -r "$CONF/llm.env" ]]; then val llm.env LLM_API_KEY >"$d/LLM_API_KEY"; else val app.env SCW_APP_SECRET_KEY >"$d/LLM_API_KEY"; fi
val mail.env SCALEWAY_MAIL_SECRET_KEY >"$d/SCALEWAY_MAIL_SECRET_KEY"
ca="$CONF/rdb-ca.pem"
if [[ ! -s "$ca" ]]; then
  id="$(val infra.env DB_INSTANCE_ID)" # region/uuid
  scw rdb instance get-certificate "instance-id=${id##*/}" region=nl-ams >"$ca"
fi
grep -q 'BEGIN CERTIFICATE' "$ca" || { echo "no CA certificate in $ca" >&2; exit 1; }
cp "$ca" "$d/DATABASE_CA_CERT"
seal "$WEB_NS" dembrane-web-prod-secrets "$d" sealed-dembrane-web-prod-secrets.yaml

# 2. The registry pull secret: user nologin, the pull key as password.
reg="$(val registry-pull.env REGISTRY)"
kubectl create secret docker-registry scw-registry-secret -n "$WEB_NS" \
  --docker-server="${reg%%/*}" --docker-username=nologin \
  --docker-password="$(val registry-pull.env REGISTRY_PASSWORD)" --dry-run=client -o yaml |
  kubeseal --cert "$cert" --format yaml >"$OUT/sealed-scw-registry-secret.yaml"
echo "wrote sealed-scw-registry-secret.yaml"

# 3. Monitoring: Grafana's admin password and the alert webhook, as they are.
dump_secret "$MON_NS" monitoring-secrets "$work/mon"
seal "$MON_NS" monitoring-secrets "$work/mon" sealed-monitoring-secrets.yaml

# 4. Grafana's product dashboards: staging and sam stay as they are; production's data source is
#    now the Scaleway database as the read-only login, which copyhost/post.sh creates in SQL.
readers="$CONF/readers.env"
if [[ ! -s "$readers" ]]; then
  {
    echo "GRAFANA_DB_PASSWORD=$(openssl rand -hex 24)"
    echo "AGENT_READER_PASSWORD=$(openssl rand -hex 24)"
  } >"$readers"
  chmod 600 "$readers"
  echo "made $readers (copy it to ~/copy/ on the copy host)"
fi
d="$work/obs"
dump_secret "$MON_NS" grafana-obs-db "$d" OBS_PROD_DB_HOST OBS_PROD_DB_NAME OBS_PROD_DB_USER OBS_PROD_DB_PASSWORD
printf '%s:%s' "$(val database.env POSTGRES_HOST)" "$(val database.env POSTGRES_PORT)" >"$d/OBS_PROD_DB_HOST"
printf '%s' "$(val database.env POSTGRES_DB)" >"$d/OBS_PROD_DB_NAME"
printf '%s' grafana_obs >"$d/OBS_PROD_DB_USER"
val readers.env GRAFANA_DB_PASSWORD >"$d/OBS_PROD_DB_PASSWORD"
seal "$MON_NS" grafana-obs-db "$d" sealed-grafana-obs-db.yaml

# 5 and 6. Staging's Cloud SQL proxy key and the Google log sources: unchanged.
dump_secret "$MON_NS" grafana-cloud-sql-sa "$work/sa"
seal "$MON_NS" grafana-cloud-sql-sa "$work/sa" sealed-grafana-cloud-sql-sa.yaml
dump_secret "$MON_NS" grafana-google-sources "$work/gs"
seal "$MON_NS" grafana-google-sources "$work/gs" sealed-grafana-google-sources.yaml

echo "done: six sealed files in $OUT"
