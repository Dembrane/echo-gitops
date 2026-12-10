# Hub Argo CD, staging, main pushes and releases

One Argo CD on the ops cluster (`dembrane-ops`, Scaleway nl-ams-2) runs every environment from
this repository. Staging (`dembrane-staging`, nl-ams-1) is the first spoke. Production
(`dembrane-prod`) still runs its own Argo CD until it moves under the hub ("What is left").

```
Dembrane/echo main ──CI──► rg.nl-ams.scw.cloud/dembrane-staging/<app>:<sha>
        │                          │
        │ CI writes global.imageTag │ a release copies the same digests
        ▼                          ▼
echo-gitops values-staging.yaml   rg.nl-ams.scw.cloud/dembrane-prod/dembrane-web-<app>:<sha>
        │                          │
hub Argo CD (dembrane-ops) ──auto sync──► staging       prod: sync by a person
```

## A push to main

1. `platform.yml` checks the commit and builds each image once (40-build-images). It pushes them
   to the staging namespace, tagged by the full commit sha, with the staging CI key.
2. 60-deploy-staging sets `global.imageTag` in `helm/dembrane-web/values-staging.yaml` and pushes
   that commit here (`.github/scripts/gitops-bump.sh staging`).
3. The hub sees the commit and syncs `staging-echo` by itself: the migrate hook, the
   rollout, then the smoke hook.
4. The job waits until `https://api.staging.dembrane.com/api/health` reports the commit and a
   worker of it is running, then tells #alerts-ci and the PRs (runs of main only).

A push deploys staging while the echo variable `STAGING_DEPLOY_ON_MAIN` is `true`. Any branch can
be put on staging by hand: `gh workflow run platform.yml -R Dembrane/echo --ref <branch> -f
target=staging`. Such a run announces nothing.

## A release

1. Tag `vX.Y.Z` on a main commit that staging has run, then
   `gh workflow run platform.yml -R Dembrane/echo --ref main -f target=prod -f tag=vX.Y.Z`.
2. 65-release-images finds the five images of that commit in the staging namespace and adds the
   version tag to them. Nothing is built. A commit older than the newest 20 on main has aged
   out: run staging for it first.
3. The `prod` environment waits for Sameer's approval.
4. 70-deploy-prod copies each image by digest into production's namespace, sets
   `global.imageTag` in `values-prod.yaml` on `prod-v3` (`GITOPS_PROD_BRANCH`), and announces the
   release as before. Production syncs by hand in Argo CD, as today.

A rehearsal: add `-f dry_run=true` (any branch, any vX.Y.Z that is not yet a git tag). It tags
the staging images, stops at the `release-rehearsal` approval, and after approval only prints
the copies and the commit it would make. It writes nothing to production, this repository,
GitHub Releases, Slack or sam.

## Rolling back

- Staging: set `global.imageTag` in `values-staging.yaml` to an earlier commit (the newest 20
  are kept) and push, or `git revert` the bot's commit. The hub syncs it.
- Production: set `global.imageTag` in `values-prod.yaml` on `prod-v3` to the previous release's
  sha (production's namespace is never pruned) and sync by hand. Migrations only go forward: an
  older image must run on the newer schema, as for every rollback since v3.

## Retention

Dembrane/echo `registry-retention.yml` runs daily and keeps, per image in the staging namespace,
the newest 20 commit tags and the newest 5 version tags (by digest, so a tag shared with a kept
digest stays). It refuses any other namespace. Production's namespace has no retention.

## What it costs (Scaleway list prices, 730 hours a month)

| | | EUR / month |
|---|---|---|
| Ops cluster | 1 x PRO2-XXS (autoscales to 2), reserved ingress IP | 45 |
| Staging cluster | 1 x DEV1-L (autoscales to 2), LB-S load balancer and its IP | 52 |
| Staging database | DB-DEV-S, 20 GB SBS 5K, 7 days of backups | 14 |
| Registry and bucket | a few GB | 1 |
| **Total** | | **about 112** |

Each extra node while autoscaled: PRO2-XXS 41, DEV1-L 31. Google staging and previews cost
about 575 a month. Staging's model calls are billed to the staging project but share the
organisation's rate limits with production, so staging holds Whisper to 60 audio seconds a
minute.

## Environments on the hub

`argo/ops/root.yaml` is the app of apps, the Application `hub`. It reads
`argo/ops/environments/`: one folder per environment with its Argo project (`project.yaml`, which
may deploy only to that environment's cluster) and one app named after the environment
(`app.yaml`). That app holds the environment's apps (`apps/`), so the hub shows each environment
as one row:

- `staging`: the links a person opens (dashboard, portal, API health, files, database);
  - `staging-echo`: the app itself (`helm/dembrane-web` with `values-staging.yaml` and the
    sealed secrets), synced by itself after every push to main;
  - `staging-platform`: what the app stands on (`infra/scaleway-staging/platform`): the front
    door (ingress-nginx), HTTPS certificates (cert-manager), Sealed Secrets, robots.txt and the
    database browser.

- `production`: read-only for now. `production-echo`, `production-monitoring` and
  `production-sam` mirror the production cluster's own Applications (same branches, values and
  release names). The hub's account there may only look (never at Secrets), the project denies
  every sync, and the apps have no sync policy, so production's own Argo CD keeps syncing it.
  Handing production's sync to the hub, and removing that Argo CD, is a separate step.
- `staging-monitoring`: staging's own Prometheus and Loki. Production's Grafana reads them as the
  data sources "staging metrics" and "staging logs" through monitoring.staging.dembrane.com,
  which answers only production's nodes.

Adding an environment is a new folder. Production's apps will not sync by themselves.

A cluster is registered with a `cluster` Secret in namespace `argocd` on the hub, named after the
cluster (`dembrane-staging`) and made from a service account `argocd-manager` (cluster-admin) on
that cluster; see `infra/scaleway-staging/README.md`. The apps name their cluster, never its
address.

## The UI

The hub has no public address. The operator box keeps a `kubectl port-forward` to
`svc/argocd-server` running as the user unit `hub-argocd` and shares it on its tailnet only with
`tailscale serve` (port 8450). Anyone on the tailnet can look without signing in (anonymous
read-only); syncing, deleting or changing anything needs the admin login, password in
`~/.config/dembrane-ops/argocd.env`. Anonymous looking is for the tailnet only:
`infra/scaleway-ops/addons/install.sh` refuses `INGRESS=1` while it is on or while no SSO is
configured, and forces it off whenever it installs an ingress.

What is on it: `hub`, whose tree shows each environment's project and app; `staging`, whose
tree shows `staging-echo` and `staging-platform`, with titled links to the dashboard, portal, API
health, the staging bucket and the database browser. The database browser link names the
operator box's tailnet, so it is set on the hub by hand
(`kubectl -n argocd annotate application staging link.argocd.argoproj.io/database="Database|<url>"`)
and not kept in this repository.

The database browser is pgweb on the staging cluster (namespace `db-browser`), logged in as the
app's own login (rows yes, schema no), forwarded by the user unit `staging-db` and shared with
`tailscale serve` on port 8451.

## What is left to move production under the hub

1. Add `SCW_PROD_REGISTRY_KEY` (the `dembrane-prod-ci` key) as a secret of echo's `prod`
   environment, so only an approved release can write production's images.
2. Bring production's values to main: `values-prod.yaml` and `values-prod-scaleway.yaml` from
   `prod-v3`, and move its two sealed secrets (app and registry pull) to
   `secrets/scaleway-prod/dembrane-web/`. They are sealed for production's own controller and
   move as they are. Set `GITOPS_PROD_BRANCH=main` in echo.
3. Register the production cluster on the hub (Secret named `dembrane-prod`) and add
   `argo/ops/environments/prod/`: a project limited to that cluster and `prod-echo` without
   automated sync. Before `prod-echo` first syncs, delete the production cluster's own
   Application without cascading
   (`argocd --core app delete dembrane-web-prod --cascade=false`), so two Argo CDs never manage
   the same objects. Every production sync stays manual.
4. Monitoring: seal its secrets for the hub and move `argo/ops/appsets/appset-monitoring.yaml`
   into `argo/ops/environments/` (PR previews likewise with `appset-pr-previews.yaml`). Then `argocd.dembrane.com` (ingress, certificate, SSO) once DNS may change.
