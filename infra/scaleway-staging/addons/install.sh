#!/usr/bin/env bash
# Bootstraps the base add-ons on the staging cluster (dembrane-staging), as production's are:
# ingress-nginx on the reserved address, cert-manager with an HTTP-01 issuer, Sealed Secrets.
# Argo CD runs on the hub (dembrane-ops), not here. Repeatable. Uses only ~/.kube/scaleway-staging.yaml.
set -euo pipefail
cd "$(dirname "$0")"

export KUBECONFIG="$HOME/.kube/scaleway-staging.yaml"
INGRESS_IP="${INGRESS_IP:-$(grep '^INGRESS_IP=' "$HOME/.config/dembrane-staging/infra.env" | cut -d= -f2)}"

helm repo add ingress-nginx https://kubernetes.github.io/ingress-nginx >/dev/null
helm repo add jetstack https://charts.jetstack.io >/dev/null
helm repo add sealed-secrets https://bitnami.github.io/sealed-secrets >/dev/null
helm repo update >/dev/null

helm upgrade --install ingress-nginx ingress-nginx/ingress-nginx --version 4.15.1 \
  -n ingress-nginx --create-namespace -f ingress-nginx-values.yaml \
  --set controller.service.loadBalancerIP="$INGRESS_IP" --wait

helm upgrade --install cert-manager jetstack/cert-manager --version 1.13.1 \
  -n cert-manager --create-namespace --set installCRDs=true --wait

helm upgrade --install sealed-secrets sealed-secrets/sealed-secrets --version 2.17.1 \
  -n kube-system --wait

kubectl apply -f clusterissuer.yaml
