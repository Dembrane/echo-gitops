# infra/scaleway-staging/

Staging on Scaleway: production's shape at the smallest sizes, in the `dembrane-staging`
project. Its own state (bucket `dembrane-staging-tfstate`, key `staging/terraform.tfstate`),
network, Kapsule cluster (1 to 2 x DEV1-L, nl-ams-1), PostgreSQL 16 (DB-DEV-S, private network
only), bucket `dembrane-staging-uploads` and registry namespace `dembrane-staging`. The keys the
app, CI and image pulls use are made in `infra/scaleway-operators/`, so this root needs no IAM
rights. The app is deployed by the hub Argo CD (`argo/ops/README.md`).

## Plan and apply

```sh
set -a; source ~/.config/dembrane-staging/operator.env; set +a
export AWS_ACCESS_KEY_ID=$SCW_ACCESS_KEY AWS_SECRET_ACCESS_KEY=$SCW_SECRET_KEY
export TF_VAR_project_id=$SCW_DEFAULT_PROJECT_ID
terraform init
terraform plan -out=/tmp/dembrane-staging.tfplan
terraform apply /tmp/dembrane-staging.tfplan
```

It writes `~/.kube/scaleway-staging.yaml` and, in `~/.config/dembrane-staging/`, `infra.env` and
`database.env` (mode 600). The state holds those passwords, so its bucket answers only the
operator and the organisation owner (`state-policy.tf`); source
`~/.config/dembrane-staging/state-policy.env` too, or the plan stops for `state_principals`.

## After the first apply

1. The hub's `staging-platform` app installs ingress-nginx on the reserved address,
   cert-manager with the HTTP-01 issuer, Sealed Secrets, robots.txt and the database browser
   from `platform/` (kustomize with Helm charts). The load balancer passes each visitor's
   address with PROXY protocol v2 and nginx reads it; snippet annotations are off; every
   response says `X-Robots-Tag: noindex, nofollow`.
2. DNS: `api`, `dashboard` and `portal.staging.dembrane.com` are A records to
   `terraform output -raw ingress_ip` (the `*.staging` wildcard still serves the docs site).
3. Secrets: `secrets/scaleway-staging/dembrane-web/` (and `platform/sealed-db-browser.yaml`), sealed with this cluster's controller
   (`kubeseal --controller-namespace kube-system --controller-name sealed-secrets`). Keys as in
   `secrets/dembrane-web-eu-secrets.keys.md`, without the mail key: staging sends no email.
4. Register the cluster on the hub: a service account `argocd-manager` bound to cluster-admin
   with a token Secret, then a Secret `cluster-dembrane-staging` in `argocd` on the hub
   (`argo/ops/README.md`, "Environments on the hub").

## The data

Seeded on 10 Dec 2026 from Google staging's `echo` database (exported to the data disk of the
Linux box), loaded through a pod in the cluster, row counts checked table by table. Before the
first start every queued or pending workflow was cancelled and every published project webhook
set to draft. No mail key and no Mollie key are in the secret, and webhooks, billing jobs, the
offer messages and analytics are off in `values-staging.yaml`.

## Getting into the database

`./db.sh` needs only a Scaleway IAM key with rights on the staging project (the staging
operator key in `~/.config/dembrane-staging/operator.env`). With it, it asks the Scaleway API for
the cluster's kubeconfig and the database's private address, makes a login for this session
only, connects through a pod in the cluster (the database has no public endpoint) and deletes
the login when the session ends.

- `./db.sh`: psql, read-only.
- `./db.sh --write`: psql with a login that may change rows, not the schema.
- `./db.sh --forward`: the database on localhost:15432 for a local psql or GUI.
- `echo "select ..." | ./db.sh`: one query, no terminal needed.

The web view (pgweb, `platform/db-browser.yaml`) is on the operator box's tailnet, linked from
the hub's `staging` app.

