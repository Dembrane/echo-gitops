#!/usr/bin/env bash
# Builds the four SealedSecrets for sam in namespace `sam` on the Scaleway production cluster:
#   1. sealed-sam-secrets.yaml        (`env` file: Slack tokens, SCW_SECRET_KEY, vendor keys)
#   2. sealed-sam-echo-reader.yaml    (`echo-reader.env` for agent_reader + `echo-ca.crt`)
#   3. sealed-sam-people.yaml         (`people.json`)
#   4. sealed-sam-registry-secret.yaml (docker-registry `scw-registry-secret` in namespace `sam`)
#
# Reads Terraform outputs from ~/.config/dembrane-prod/ (sam.env, database.env, readers.env,
# registry-pull.env, rdb-ca.pem) and operator-supplied Slack/vendor env + people.json from
# ~/.config/agent/scaleway-prod/ (override with AGENT_CONF). Never prints secret values.
#
#   seal-sam.sh --check   verify inputs and cluster sealed-secrets controller; writes nothing
#   seal-sam.sh           generate the four sealed manifests in this directory
set -euo pipefail

NEW_KUBE="${NEW_KUBE:-$HOME/.kube/scaleway-prod.yaml}"
CONF="${CONF:-$HOME/.config/dembrane-prod}"
AGENT_CONF="${AGENT_CONF:-$HOME/.config/agent/scaleway-prod}"
OUT="$(cd "$(dirname "$0")" && pwd)"
NS="${SAM_NAMESPACE:-sam}"

for f in sam.env database.env readers.env registry-pull.env rdb-ca.pem; do
  [[ -r "$CONF/$f" ]] || { echo "missing $CONF/$f: apply infra/scaleway-prod and run seal.sh first" >&2; exit 1; }
done
for f in env people.json; do
  [[ -r "$AGENT_CONF/$f" ]] || { echo "missing $AGENT_CONF/$f: place sam's env file and people.json there (mode 0600)" >&2; exit 1; }
done

knew() { kubectl --kubeconfig "$NEW_KUBE" "$@"; }
val() { grep -m1 "^$2=" "$1" | cut -d= -f2- | tr -d '\n'; }

knew -n kube-system get deploy sealed-secrets >/dev/null
echo "Scaleway cluster sealed-secrets controller and input files are ready"
[[ "${1:-}" == "--check" ]] && exit 0

umask 077
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
cert="$work/cert.pem"
kubeseal --kubeconfig "$NEW_KUBE" --controller-name sealed-secrets --controller-namespace kube-system --fetch-cert >"$cert"

# 1. sam-secrets: operator env file + SCW_SECRET_KEY from Terraform's dembrane-prod-sam key.
mkdir -p "$work/env"
grep -v -e '^SCW_SECRET_KEY=' -e '^SCW_DEFAULT_PROJECT_ID=' "$AGENT_CONF/env" >"$work/env/env" || true
printf 'SCW_SECRET_KEY=%s\n' "$(val "$CONF/sam.env" SCW_SAM_SECRET_KEY)" >>"$work/env/env"
# sam's key is project-scoped; Scaleway's AI endpoint refuses it unless the project is in the address.
printf 'SCW_DEFAULT_PROJECT_ID=%s\n' "$(val "$CONF/sam.env" SCW_DEFAULT_PROJECT_ID)" >>"$work/env/env"
kubectl create secret generic sam-secrets -n "$NS" \
  --from-file=env="$work/env/env" --dry-run=client -o yaml |
  kubeseal --cert "$cert" --format yaml >"$OUT/sealed-sam-secrets.yaml"
echo "wrote sealed-sam-secrets.yaml"

# 2. sam-echo-reader: agent_reader DATABASE_URL on Scaleway RDB private network + RDB CA cert.
db_host="$(val "$CONF/database.env" POSTGRES_HOST)"
db_port="$(val "$CONF/database.env" POSTGRES_PORT)"
db_name="$(val "$CONF/database.env" POSTGRES_DB)"
reader_pw="$(val "$CONF/readers.env" AGENT_READER_PASSWORD)"
mkdir -p "$work/echo"
printf 'DATABASE_URL=postgres://agent_reader:%s@%s:%s/%s?sslmode=verify-full\n' \
  "$reader_pw" "$db_host" "$db_port" "$db_name" >"$work/echo/echo-reader.env"
cp "$CONF/rdb-ca.pem" "$work/echo/echo-ca.crt"
kubectl create secret generic sam-echo-reader -n "$NS" \
  --from-file="$work/echo" --dry-run=client -o yaml |
  kubeseal --cert "$cert" --format yaml >"$OUT/sealed-sam-echo-reader.yaml"
echo "wrote sealed-sam-echo-reader.yaml"

# 3. sam-people: people.json.
kubectl create secret generic sam-people -n "$NS" \
  --from-file=people.json="$AGENT_CONF/people.json" --dry-run=client -o yaml |
  kubeseal --cert "$cert" --format yaml >"$OUT/sealed-sam-people.yaml"
echo "wrote sealed-sam-people.yaml"

# 4. scw-registry-secret in namespace sam: same read-only pull key as dembrane-web-prod.
reg="$(val "$CONF/registry-pull.env" REGISTRY)"
kubectl create secret docker-registry scw-registry-secret -n "$NS" \
  --docker-server="${reg%%/*}" --docker-username=nologin \
  --docker-password="$(val "$CONF/registry-pull.env" REGISTRY_PASSWORD)" --dry-run=client -o yaml |
  kubeseal --cert "$cert" --format yaml >"$OUT/sealed-sam-registry-secret.yaml"
echo "wrote sealed-sam-registry-secret.yaml"

echo "done: four sealed files in $OUT"
