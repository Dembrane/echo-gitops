#!/usr/bin/env bash
# Maintenance page on or off for dembrane-web on one cluster:
#
#   scripts/maintenance.sh on  do|scaleway
#   scripts/maintenance.sh off do|scaleway
#
# Sets maintenance.enabled as a parameter on the Argo CD app dembrane-web-prod, then syncs only
# the maintenance page and the dembrane-web ingress. A selective sync runs no hooks, so neither
# the migrate job nor the smoke job runs, and nothing else in the app changes. Then it checks the
# three hosts against that cluster's ingress address (not DNS), so it works before and after DNS
# moves: on means 503 with Retry-After everywhere, off means the app answers again.
#
# Off refuses while the API, dashboard or portal has no ready pod, since switching the ingress
# back then shows the ingress's bare 503 instead of the page; FORCE=1 skips that check.
#
# Kubeconfigs: KUBECONFIG_DO (default ~/.kube/prod-argocd.yaml) and KUBECONFIG_SCALEWAY
# (default ~/.kube/scaleway-prod.yaml). Needs kubectl, argocd (runs as argocd --core) and curl.
set -euo pipefail

usage() { echo "usage: $0 on|off do|scaleway" >&2; exit 2; }
[ $# -eq 2 ] || usage
action=$1 cluster=$2
case $action in on|off) ;; *) usage ;; esac
case $cluster in
  do) kubeconfig=${KUBECONFIG_DO:-$HOME/.kube/prod-argocd.yaml} ;;
  scaleway) kubeconfig=${KUBECONFIG_SCALEWAY:-$HOME/.kube/scaleway-prod.yaml} ;;
  *) usage ;;
esac
[ -r "$kubeconfig" ] || { echo "no kubeconfig at $kubeconfig" >&2; exit 1; }

app=dembrane-web-prod
ns=dembrane-web-prod
timeout=${TIMEOUT:-300}

# argocd --core reads the Argo CD namespace from the kubeconfig's current context.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
kubectl --kubeconfig "$kubeconfig" config view --raw --minify >"$work/kubeconfig"
kubectl --kubeconfig "$work/kubeconfig" config set-context --current --namespace=argocd >/dev/null
k() { kubectl --kubeconfig "$work/kubeconfig" "$@"; }
# argocd --core reaches Argo CD's pods through the API server, which can fail for a moment
# while nodes come and go; every call here is safe to repeat.
argo() {
  local try
  for try in 1 2 3 4; do
    KUBECONFIG="$work/kubeconfig" argocd --core "$@" && return 0
    [ "$try" = 4 ] && return 1
    echo "argocd failed, trying again in 15s" >&2
    sleep 15
  done
}
log() { printf '%s %s\n' "$(date -u +%H:%M:%SZ)" "$*"; }

# Hosts in the ingress's rule order (api, dashboard, portal) and the address it is served on.
hosts=$(k -n "$ns" get ingress dembrane-web -o jsonpath='{range .spec.rules[*]}{.host}{" "}{end}')
read -r api_host dashboard_host portal_host <<<"$hosts"
[ -n "${portal_host:-}" ] || { echo "ingress dembrane-web has no api, dashboard and portal hosts" >&2; exit 1; }
address=$(k -n "$ns" get ingress dembrane-web -o jsonpath='{.status.loadBalancer.ingress[0].ip}')

# status and headers of one https request, through this cluster's ingress.
probe() {
  local host=$1 path=$2 resolve=()
  [ -n "$address" ] && resolve=(--resolve "$host:443:$address")
  curl -sS -o "$work/body" -D "$work/headers" -w '%{http_code}' --max-time 10 \
    "${resolve[@]}" "https://$host$path" 2>"$work/curl-error" || true
}

maintenance_answers() {
  local code
  for host in "$dashboard_host" "$portal_host"; do
    code=$(probe "$host" /)
    [ "$code" = 503 ] && grep -qi '^retry-after:' "$work/headers" && grep -q 'privacy@dembrane.com' "$work/body" || return 1
  done
  code=$(probe "$api_host" /health)
  [ "$code" = 503 ] && grep -qi '^retry-after:' "$work/headers" && grep -q '"status":"maintenance"' "$work/body"
}

app_answers() {
  [ "$(probe "$api_host" /health)" = 200 ] || return 1
  [ "$(probe "$dashboard_host" /)" = 200 ] || return 1
  case $(probe "$portal_host" /) in 200|302) ;; *) return 1 ;; esac
}

wait_for() {
  local check=$1 waited=0
  until $check; do
    if [ "$waited" -ge "$timeout" ]; then
      echo "not answering as expected after ${timeout}s; last: $(head -c 300 "$work/curl-error" "$work/body" 2>/dev/null)" >&2
      return 1
    fi
    sleep 5; waited=$((waited + 5))
  done
}

page_resources=(
  ":ConfigMap:$ns/dembrane-web-maintenance"
  ":Service:$ns/dembrane-web-maintenance"
  "apps:Deployment:$ns/dembrane-web-maintenance"
)
ingress_resource="networking.k8s.io:Ingress:$ns/dembrane-web"
sync() { argo app sync "$app" --timeout "$timeout" "$@" >"$work/sync.log" 2>&1 || { cat "$work/sync.log" >&2; return 1; }; }
resource_args() { local r; for r in "$@"; do printf -- '--resource\n%s\n' "$r"; done; }

log "$cluster: maintenance $action for $api_host $dashboard_host $portal_host (ingress ${address:-by DNS})"

if [ "$action" = on ]; then
  argo app set "$app" -p maintenance.enabled=true
  # A selective sync only takes resources Argo CD already compares, so let it render the page.
  argo app get "$app" --hard-refresh >/dev/null
  mapfile -t args < <(resource_args "${page_resources[@]}")
  sync "${args[@]}"
  k -n "$ns" rollout status deployment/dembrane-web-maintenance --timeout="${timeout}s" >/dev/null
  log "page running; switching the ingress"
  sync --resource "$ingress_resource"
  wait_for maintenance_answers
  log "$cluster: maintenance on. Every host answers 503 with Retry-After."
else
  if [ "${FORCE:-0}" != 1 ]; then
    for d in api dashboard portal; do
      ready=$(k -n "$ns" get deployment "dembrane-web-$d" -o jsonpath='{.status.readyReplicas}')
      [ "${ready:-0}" -gt 0 ] || { echo "dembrane-web-$d has no ready pod; start the app first (FORCE=1 to switch anyway)" >&2; exit 1; }
    done
  fi
  argo app unset "$app" -p maintenance.enabled
  argo app get "$app" --hard-refresh >/dev/null
  sync --resource "$ingress_resource"
  wait_for app_answers
  log "app answering; removing the page"
  mapfile -t args < <(resource_args "${page_resources[@]}")
  sync --prune "${args[@]}"
  log "$cluster: maintenance off. The app answers on every host."
fi
