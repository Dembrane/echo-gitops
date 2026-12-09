# infra/scaleway-prod/

Terraform for production on Scaleway (nl-ams). It has its own state (bucket `dembrane-prod-tfstate`,
key `prod/terraform.tfstate`) and its own resources, apart from `infra/scaleway/` (the EU
instance), so an apply in one never reads or changes the other. A state holds only the resources of
its own environment.

It creates the VPC and private network, the Kapsule cluster `dembrane-prod` (PRO2-XS, 3 to 4 nodes,
automatic upgrades off until about 10 Jan), PostgreSQL 16 with a standby (`db-pro2-xs`,
`max_connections` 300, encrypted at rest, 14 days of backups), the ingress load balancer address, the
registry namespace `dembrane-prod` with its pull and CI push keys (`registry.tf`), and the app's
runtime key (`iam.tf`). It imports the existing uploads bucket `dembrane-prod-uploads` and the email
domain `dembrane.com` from the legacy project, with the send-only key `dembrane-prod-mail`
(`mail.tf`). Nothing is recreated.

## Projects

`project_id` has no default: it is the project `dembrane-prod`, created by `infra/scaleway-org/` with
the operator application `dembrane-prod-operator` (full product access on it, plus Object Storage
and Transactional Email on the legacy project). It is a plain variable, not a read of the org state,
so this root never needs read access to the state that holds the organisation's IAM:
`export TF_VAR_project_id=$(terraform -chdir=../scaleway-org output -raw prod_project_id)`.
`legacy_project_id` (default `c581992c-8cce-4c75-acef-2b2a1cc0aea9`) holds the bucket and the email
domain.

If the new project and key are not ready by Tue 8 Dec 10:00, set `project_id` to the legacy id and
apply into the shared project; that then stays for the cluster and the database.

## State

```sh
export SCW_ACCESS_KEY=... SCW_SECRET_KEY=...        # dembrane-prod-operator key
STATE_BUCKET=dembrane-prod-tfstate SCW_DEFAULT_PROJECT_ID=<project_id> ../scaleway/bootstrap-state.sh
```

## Run

```sh
export SCW_ACCESS_KEY=... SCW_SECRET_KEY=...
export AWS_ACCESS_KEY_ID=$SCW_ACCESS_KEY AWS_SECRET_ACCESS_KEY=$SCW_SECRET_KEY   # s3 backend
export TF_VAR_project_id=<project_id>
terraform init && terraform plan -out=/tmp/dembrane-prod.tfplan
```

Read every plan for `0 to destroy` before applying; `prevent_destroy` stops a destroy of the
cluster, database, address and bucket, but the line is the check. The first plan shows the bucket and
the email domain as imports, the bucket updated in place (CORS and tags), and nothing destroyed.
Then `terraform apply /tmp/dembrane-prod.tfplan`.

Credentials and the kubeconfig are written outside the repo, mode 600: `~/.config/dembrane-prod/`
and `~/.kube/scaleway-prod.yaml`.

## After the apply

- `addons/install.sh` installs ingress-nginx, cert-manager, sealed-secrets and Argo CD at the
  versions DigitalOcean production runs. The `letsencrypt-prod` issuer uses DNS-01 through
  Cloudflare, so certificates are issued before DNS moves. Create the Secret
  `cloudflare-dns-token` first (see `install.sh`).
- The database copy runs from a temporary host on the production private network,
  `dembrane-prod-copyhost` (`copyhost.tf`, off unless `copyhost_enabled = true`, with
  `copyhost_ssh_public_key` and `copyhost_ssh_cidrs`). Copy `copyhost/` to it. The order is
  `copy-db.sh`, `grants-from-source.sh`, `post.sh` (which also creates the Grafana and sam read-only
  logins in SQL), `privileges.sh` on the operator's machine (Scaleway grants CONNECT only through its
  own API), `post-readers.sh` (takes back the select that privilege gives on every table),
  `counts.sh` and `seqs.sh` on both sides and a diff, and `audio-delta.sh`.
  `empty-db.sh` clears the database after the dry run. Add the host's address
  (`terraform output copyhost_public_ip`) to the source database's trusted sources for the copy.
- Never sync the web app before the restore: the migrate job must not run on an empty database.

## DNS

Not in Terraform. `dns-switch.sh to-scaleway` and `to-digitalocean` move `api`, `dashboard`, `portal`,
`directus` and `grafana` at the switch, save the records before and after, set TTL 60 and check with
`dig`. It is a dry run unless `--apply` is given, and then asks for the direction typed back.
Until the switch, all five names stay on DigitalOcean.
