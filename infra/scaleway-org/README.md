# infra/scaleway-org/

The organisation's Scaleway projects and the operator identity of production, in a state of their
own (bucket `dembrane-org-tfstate`, key `org/terraform.tfstate`), so a change here never shares a
state with the EU instance or production.

It creates the projects `dembrane-prod` and `dembrane-staging` and the application
`dembrane-prod-operator` with a key. Its policy exists only with `operator_rights_enabled = true`:
full product access on `dembrane-prod`, Object Storage and Transactional Email on the legacy
project, and IAM management in the organisation (production's root creates its own applications).

```sh
export SCW_ACCESS_KEY=... SCW_SECRET_KEY=...   # an organisation owner's key
STATE_BUCKET=dembrane-org-tfstate ../scaleway/bootstrap-state.sh
export AWS_ACCESS_KEY_ID=$SCW_ACCESS_KEY AWS_SECRET_ACCESS_KEY=$SCW_SECRET_KEY
terraform init && terraform plan -out=tfplan   # read: 0 to destroy
terraform apply tfplan
terraform output -raw prod_project_id          # TF_VAR_project_id for infra/scaleway-prod
```

The operator key lands in `~/.config/dembrane-org/prod-operator.env`, mode 600. To give it rights,
apply once more with `-var operator_rights_enabled=true`.
