#!/usr/bin/env bash
# Bootstraps the base add-ons on the Scaleway operations cluster (dembrane-ops).
# Repeatable: helm upgrade --install. Uses only ~/.kube/scaleway-ops.yaml.
set -euo pipefail
cd "$(dirname "$0")"

export KUBECONFIG="$HOME/.kube/scaleway-ops.yaml"
INGRESS_IP="${INGRESS_IP:-$(grep '^INGRESS_IP=' "$HOME/.config/dembrane-ops/infra.env" | cut -d= -f2)}"

helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx >/dev/null
helm repo add jetstack https://charts.jetstack.io >/dev/null
helm repo add sealed-secrets https://bitnami.github.io/sealed-secrets >/dev/null
helm repo add argo https://argoproj.github.io/argo-helm >/dev/null
helm repo update >/dev/null

# The ingress and certificates come with a public name for the hub (argocd.dembrane.com). Until
# DNS points there, INGRESS stays unset and the hub has no load balancer to pay for.
#
# !!! A public hub must not let anyone look without signing in. argocd-values.yaml turns on
# anonymous read-only browsing, which is safe only while the UI is reached through the operator
# box's tailnet. With INGRESS=1 this script stops unless anonymous access is off in the values
# and SSO is set up there (dex.enabled: true or an oidc.config); it never makes a public hub
# with anonymous on.
if [ "${INGRESS:-0}" = 1 ]; then
  if grep -Eq '^[[:space:]]*users\.anonymous\.enabled:[[:space:]]*"?true' argocd-values.yaml; then
    echo "refusing INGRESS=1: users.anonymous.enabled is true in argocd-values.yaml (tailnet only)" >&2
    exit 1
  fi
  sso=0
  grep -Eq '^[[:space:]]*oidc\.config:' argocd-values.yaml && sso=1
  awk '/^dex:/{d=1;next} d&&/^[^[:space:]#]/{d=0} d&&/enabled:[[:space:]]*true/{f=1} END{exit !f}' argocd-values.yaml && sso=1
  if [ "$sso" != 1 ]; then
    echo "refusing INGRESS=1: no SSO (dex enabled or oidc.config) in argocd-values.yaml" >&2
    exit 1
  fi
  helm upgrade --install ingress-nginx ingress-nginx/ingress-nginx --version 4.15.1 \
    -n ingress-nginx --create-namespace -f ingress-nginx-values.yaml \
    --set controller.service.loadBalancerIP="$INGRESS_IP" --wait

  helm upgrade --install cert-manager jetstack/cert-manager --version 1.13.1 \
    -n cert-manager --create-namespace --set installCRDs=true --wait
fi

helm upgrade --install sealed-secrets sealed-secrets/sealed-secrets --version 2.17.1 \
  -n kube-system --wait

helm upgrade --install argocd argo/argo-cd --version 7.8.9 \
  -n argocd --create-namespace -f argocd-values.yaml \
  --set server.ingress.enabled="$([ "${INGRESS:-0}" = 1 ] && echo true || echo false)" \
  $([ "${INGRESS:-0}" = 1 ] && echo '--set-string configs.cm.users\.anonymous\.enabled=false') --wait

# Once, before the issuer can answer DNS-01 challenges (Cloudflare token, Zone:DNS:Edit on dembrane.com):
#   kubectl --kubeconfig="$KUBECONFIG" -n cert-manager create secret generic cloudflare-dns-token \
#     --from-literal=api-token=...
if [ "${INGRESS:-0}" = 1 ]; then kubectl apply -f clusterissuer.yaml; fi

cat <<'EOF'

Bootstrap complete. Next steps:
  1. Ensure cert-manager Secret cloudflare-dns-token exists in namespace cert-manager.
  2. Seal and apply monitoring secrets on dembrane-ops (namespace monitoring):
       - monitoring-secrets (grafana-admin-password, slack webhook)
       - prometheus-remote-write-auth (nginx basic-auth htpasswd for prometheus-ingest.dembrane.com)
       - grafana-obs-db, grafana-cloud-sql-sa, grafana-google-sources (if product/GCP dashboards are active)
  3. Register workload clusters with hub Argo CD (see infra/scaleway-ops/README.md).
  4. Apply the hub root Application:
       kubectl --kubeconfig="$HOME/.kube/scaleway-ops.yaml" apply -f ../../../argo/ops/root.yaml
EOF
