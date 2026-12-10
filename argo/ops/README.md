# argo/ops/ — Hub Argo CD on `dembrane-ops`

Hub-and-spoke GitOps control plane following the Octopus "30 Argo CD Anti-Patterns"
guidelines:

1. **No branch-per-environment (`prod-v3` retired):** Every ApplicationSet tracks
   `targetRevision: HEAD` on `main`. Environments are separated strictly by Helm values
   overlays (`values-prod.yaml` + `values-prod-scaleway.yaml`, `values-staging.yaml` +
   `values-staging-scaleway.yaml`).
2. **Sliced ApplicationSets with dedicated AppProjects:**
   - `platform-workloads` (`appset-platform-workloads.yaml`) -> core `dembrane-web` workloads
   - `monitoring` (`appset-monitoring.yaml`) -> hub Grafana/Alertmanager/Prometheus on
     `dembrane-ops`, plus lean Prometheus/Loki spokes on each workload cluster
   - `cluster-addons` (`appset-cluster-addons.yaml`) -> shared `ClusterIssuer` and cluster add-ons
   - `pr-previews` (`appset-pr-previews.yaml`) -> ephemeral PR preview namespaces on opt-in clusters
3. **Declarative Git-only config & PR-based immutable commit-SHA promotion:**
   - No manual Argo CD UI parameter overrides.
   - CI builds an image tagged with the immutable Git commit SHA, opens a PR updating
     `values-staging-scaleway.yaml` on `main`; auto-sync + self-heal deploys staging.
   - Promoting to production is a PR copying that exact SHA into `values-prod-scaleway.yaml`
     on `main`.
4. **Blast-radius guardrails:**
   - `dembrane-ops-root` sets `prune: false` so deleting a manifest never cascades across all
     ApplicationSets.
   - Production, monitoring, and add-on ApplicationSets set `preserveResourcesOnDeletion: true`.
   - `ignoreDifferences` excludes HPA-owned `/spec/replicas` so `selfHeal` never fights autoscaling.

## Cluster labels contract

When registering a workload cluster with hub Argo CD (`argocd cluster add`), attach:

| Label | Example values | Used by |
|---|---|---|
| `dembrane.com/role` | `workload` | `platform-workloads`, `monitoring-spokes` |
| `dembrane.com/env` | `prod`, `staging` | Namespace + values overlay selection |
| `dembrane.com/cloud` | `scaleway` | Cloud-specific values overlay selection |
| `dembrane.com/managed-addons` | `"true"` (optional) | `cluster-addons` |
| `dembrane.com/pr-previews` | `"true"` (optional, staging only) | `pr-previews` |
