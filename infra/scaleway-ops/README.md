# infra/scaleway-ops/

Terraform for the Scaleway Operations cluster (`dembrane-ops`, `nl-ams`). It has its own
Scaleway project (`dembrane-ops`, created by `infra/scaleway-operators/`), its own remote state
(bucket `dembrane-ops-tfstate`, key `ops/terraform.tfstate`), and its own VPC/private network,
completely separate from `infra/scaleway-prod/`.

It runs:
- **Hub Argo CD** (`argocd.dembrane.com`) managing workload clusters (`dembrane-prod`, future
  `dembrane-staging`, and PR previews) via sliced ApplicationSets in `argo/ops/`.
- **Central Grafana + Alertmanager + Prometheus remote-write receiver + Blackbox probes**
  (`grafana.dembrane.com`, `prometheus-ingest.dembrane.com`), so if production goes down,
  observability, alerting, and deployment control stay up.

## Estimated monthly cost (`nl-ams-2`)

| Component | Sizing | Est. EUR/mo |
|---|---|---|
| Kapsule control plane | Shared (free) | 0.00 |
| Worker pool (`PRO2-XXS`) | 1 × (2 vCPU, 8 GB RAM) | 40.95 |
| Ingress Load Balancer (`LB-S`) | 1 × `nl-ams-2` | 16.79 |
| Block Storage (`sbs_5k`) | ~45 GiB (30 GiB Prometheus + 5 GiB Grafana + 10 GiB misc) | ~4.30 |
| **Total baseline** | **2 vCPU, 8 GB RAM (1 node, autoscales to 2)** | **~EUR 62/mo** |

Scaling to 2 × `PRO2-XXS` during spikes brings the ceiling to ~EUR 103/mo. Placing ops in
`nl-ams-2` on production-grade `PRO2-XXS` isolates it from production's AZ (`nl-ams-1`) and
avoids colliding with production's `PRO2-XS` quota.

## Prerequisites

The `dembrane-ops` project, its operator key and the state bucket already exist (10 Dec 2026).
The project and the operator are in `infra/scaleway-operators/` (its own state, applied with the
organisation key `eu-dembrane-operator`), which writes the key to
`~/.config/dembrane-ops/operator.env`. The state bucket `dembrane-ops-tfstate` (fr-par,
versioned) was made once with `scw object bucket create`.

## Plan and apply

Always write plan files to `/tmp` (never inside this public repository):

```sh
set -a; source ~/.config/dembrane-ops/operator.env; set +a
export AWS_ACCESS_KEY_ID=$SCW_ACCESS_KEY AWS_SECRET_ACCESS_KEY=$SCW_SECRET_KEY
export TF_VAR_project_id=$SCW_DEFAULT_PROJECT_ID

terraform init
terraform plan -out=/tmp/dembrane-ops.tfplan   # verify 0 to destroy
terraform apply /tmp/dembrane-ops.tfplan
```

Outputs are written to `~/.kube/scaleway-ops.yaml` and `~/.config/dembrane-ops/infra.env`
(mode `0600`).

## Bootstrap add-ons and hub Argo CD

```sh
./addons/install.sh
```

Then:
1. Create the Cloudflare DNS-01 secret in `cert-manager` (`cloudflare-dns-token`).
2. Point DNS for `argocd.dembrane.com`, `prometheus-ingest.dembrane.com` (and later
   `grafana.dembrane.com`, once central Grafana is verified) to `terraform output -raw ingress_ip`.
3. Register workload clusters with hub Argo CD and add cluster labels used by the ApplicationSets:
   ```sh
   # Example for dembrane-prod (after tonight's cutover has settled):
   argocd cluster add <prod-context> \
     --name dembrane-prod \
     --label dembrane.com/env=prod \
     --label dembrane.com/role=workload \
     --label dembrane.com/cloud=scaleway
   ```
   Wait to apply `argo/ops/root.yaml` until the workload cluster secrets are sealed and
   `helm/dembrane-web` is consolidated onto `main`.
