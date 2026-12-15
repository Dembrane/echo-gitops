# infra/scaleway/

Terraform for the EU production instance on Scaleway (project `eu-dembrane-web-prod`, nl-ams; models and email in fr-par):
VPC and private network, a Kapsule cluster (Cilium, one autoscaling pool), managed PostgreSQL 16
(HA, backups on, private network), a private uploads bucket with CORS, a private container
registry, a Transactional Email domain, a reserved IP for the ingress load balancer, and the
Cloudflare records for `*.eu.dembrane.com`.

`edge.tf` puts Scaleway Edge Services in front of the ingress load balancers: one pipeline per
entry in `edge_sites`, each a WAF (OWASP CRS, log-only, paranoia 1) with a managed certificate.
A site serves traffic only once its hostnames are CNAMEs to its entry in
`terraform output edge_endpoints`; that DNS change is separate, and the certificate is issued
after it. The default is the EU site. Production is a second entry with its own `fqdns` and the
`lb_id` (`zone/uuid`) of its cluster's ingress load balancer, and needs `edge_plan =
"professional"`, since the starter plan holds one pipeline.

## State

State lives in the Object Storage bucket `dembrane-eu-tfstate` (versioned, private, `use_lockfile`).
Create that one bucket first; everything else is Terraform:

```sh
export SCW_ACCESS_KEY=... SCW_SECRET_KEY=...
./scaleway/bootstrap-state.sh
```

## Run

```sh
export SCW_ACCESS_KEY=... SCW_SECRET_KEY=...
export AWS_ACCESS_KEY_ID=$SCW_ACCESS_KEY AWS_SECRET_ACCESS_KEY=$SCW_SECRET_KEY   # s3 backend
cd scaleway && terraform init && terraform plan -out=tfplan
```

DNS is off unless `TF_VAR_dns_enabled=true`, with `TF_VAR_cloudflare_dns_token` and
`TF_VAR_cloudflare_zone_id` set. Only names under `eu.dembrane.com` are managed, all DNS only.
`terraform output dns_records` lists them whether or not they are created.

Credentials (database URL and password, addresses) and the kubeconfig are written outside the
repo, mode 600: `~/.config/dembrane-eu/` and `~/.kube/eu-prod.yaml`.

The provider is pinned exactly (2.83.0 broke plan on Postgres state); read release notes before
bumping it.

## Cluster add-ons

`infra/scaleway/addons/install.sh` installs ingress-nginx, cert-manager, sealed-secrets and Argo CD at
the versions the DigitalOcean production cluster runs. It uses `~/.kube/eu-prod.yaml` only.
