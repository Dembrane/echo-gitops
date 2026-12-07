# infra/scaleway-prod/

Terraform for production on Scaleway (project `eu-dembrane-web-prod`, nl-ams). It has its own state
(bucket `dembrane-prod-tfstate`, key `prod/terraform.tfstate`) and its own resources, apart from
`infra/scaleway/` (the EU instance), so an apply in one never reads or changes the other.

It creates the VPC and private network, the Kapsule cluster `dembrane-prod` (PRO2-XS, 2 to 6 nodes),
PostgreSQL 16 with a standby (`db-pro2-xxs`, `is_ha_cluster = true`, 14 days of backups), the
ingress load balancer address, and the app's runtime key. It imports the existing uploads bucket
`dembrane-prod-uploads` and never recreates it. Production email and the image registry come from
their own changes to `infra/scaleway/`.

## State

```sh
export SCW_ACCESS_KEY=... SCW_SECRET_KEY=...        # operator key for project eu-dembrane-web-prod
STATE_BUCKET=dembrane-prod-tfstate ../scaleway/bootstrap-state.sh
```

## Run

```sh
export SCW_ACCESS_KEY=... SCW_SECRET_KEY=...
export AWS_ACCESS_KEY_ID=$SCW_ACCESS_KEY AWS_SECRET_ACCESS_KEY=$SCW_SECRET_KEY   # s3 backend
terraform init && terraform plan -out=tfplan && terraform apply tfplan
```

Credentials and the kubeconfig are written outside the repo, mode 600: `~/.config/dembrane-prod/`
and `~/.kube/prod.yaml`. The plan shows the uploads bucket as an import with its CORS rules
updated to the production origins; it shows no change to the objects.

## Cluster add-ons

`addons/install.sh` installs ingress-nginx, cert-manager, sealed-secrets and Argo CD at the
versions DigitalOcean production runs. The `letsencrypt-prod` issuer uses DNS-01 through
Cloudflare, so certificates for the production hostnames are issued before DNS moves. Create the
`cloudflare-dns-token` Secret first (see the comment in `install.sh`). The Argo CD applications
for production then deploy as usual with their ingresses on the `letsencrypt-prod` issuer.

## DNS

Off. `dns_enabled` is false, `base_domain` has no default, and the records are made only when
`dns_enabled = true`, `dns_switch_confirmation = "point-production-at-scaleway"`,
`base_domain = "dembrane.com"`, `cloudflare_zone_id`, `cloudflare_dns_token` and the ids of the four
existing A records in `existing_record_ids` are all given. That is the switch night, and nothing
before it. `terraform output dns_records_at_switch` lists what would change.
