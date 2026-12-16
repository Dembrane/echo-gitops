# Scaleway switch: the way back to DigitalOcean

Production moves from DigitalOcean (`dbr-echo-prod-k8s-cluster`, Argo CD app `dembrane-web-prod`,
`helm/dembrane-web/values-prod.yaml`) to Scaleway in Amsterdam in the night of Thu 10 to
Fri 11 Dec 2026, 00:00 to 05:00 CET. This file is the way back: what stays on DigitalOcean, at
which point going back costs what, and the commands. The forward steps are in the switch runbook.

## What stays on DigitalOcean

For 30 days after the switch, until about 10 Jan 2027, nothing on DigitalOcean is deleted,
resized or synced:

- The cluster, its ingress load balancer and its address, the node pools.
- The Argo CD app `dembrane-web-prod`, automated sync off, reading `values-prod.yaml` alone.
  Production on Scaleway layers `values-prod-scaleway.yaml` on the same file, so each release's
  image tag lands in both and the DigitalOcean app can run the release Scaleway runs.
- The managed Postgres, the Spaces bucket, the registry `registry.digitalocean.com/dbr-cr`: the
  release job keeps pushing there (Dembrane/echo `70-deploy-prod`).
- SendGrid and its DNS records: on the way back production sends through SendGrid again.

## Stages of the night

| Stage | What exists only on Scaleway | Going back costs |
|---|---|---|
| 1. Before writes stop (00:00) | nothing | nothing: do not start |
| 2. Writes stopped, copy running or done, DNS not moved | nothing (the DigitalOcean database was only read) | Back up, below; minutes |
| 3. DNS moved, maintenance still on, smoke test done | the smoke test's rows (QA account only) | Back up plus DNS back; minutes, the QA rows are dropped |
| 4. Open again (first customer write on Scaleway) | customer rows and new files | Reverse copy, below: a new downtime of about the forward one |

The point of no return for a free way back is stage 4. After it, fixing forward is the default;
go back only when Scaleway cannot serve customers and no fix is in sight.

## Rules

- **One operator.** Every command against either cluster comes from one session.
- **Never two writers.** The DigitalOcean app runs only while Scaleway's is at zero, and the
  other way round: two running at once would split customers' data over two databases.
- **Stop.** Go back at stage 2 or 3 when the app on Scaleway does not pass the smoke test and
  one attempt does not find the cause, or when it has not passed by 04:00. At 04:00 the answer
  is going back, without a further attempt.
- **Zero before one.** Whichever side starts, the other side shows no app pods first
  (`kubectl -n dembrane-web-prod get pods` on its own kubeconfig; only `dembrane-web-maintenance`
  may run). On the way forward that is the
  DigitalOcean workers before Scaleway's workers start.
- **Silence the alerts of the side that stops.** The DigitalOcean Alertmanager pages for a
  stopped app all night; silence it before scaling down, and lift the silence when it runs again.

## Back up (stages 2 and 3)

1. Scaleway's app to zero, so nothing writes there. Turn its sync policy off first: with
   self-heal on, Argo CD puts the four workers back, and they send email and run billing timers
   beside DigitalOcean's.
   ```sh
   export KUBECONFIG=~/.kube/scaleway-prod.yaml
   argocd --core app set dembrane-web-prod --sync-policy none
   # Everything but the maintenance page, which keeps answering while the app is stopped.
   kubectl -n dembrane-web-prod scale deployment -l 'app.kubernetes.io/component!=maintenance' --replicas=0
   kubectl -n dembrane-web-prod get pods   # must list only dembrane-web-maintenance, if on
   ```
2. DNS (stage 3 only): `api`, `dashboard`, `portal`, `directus` and `grafana` under dembrane.com
   back to the DigitalOcean ingress address 206.189.240.151, TTL 60 s, with the same script as
   the way forward, which saves the records before and after and checks with `dig`:
   ```sh
   export CLOUDFLARE_DNS_TOKEN=...
   DO_IP=206.189.240.151 infra/scaleway-prod/dns-switch.sh to-digitalocean --apply
   ```
   If they were CNAMEs to the edge, replace each CNAME with that A record first.
3. The DigitalOcean app back. The API, media, dashboard and portal run under an HPA, which does
   nothing at zero replicas, and the chart leaves their count to the HPA, so a sync does not
   bring them back; scale them by hand to the HPA minimums of `values-prod.yaml`:
   ```sh
   export KUBECONFIG=~/.kube/prod-argocd.yaml
   kubectl -n dembrane-web-prod scale deployment dembrane-web-api --replicas=3
   kubectl -n dembrane-web-prod scale deployment dembrane-web-media dembrane-web-dashboard dembrane-web-portal --replicas=2
   kubectl -n dembrane-web-prod scale deployment dembrane-web-worker --replicas=4
   kubectl -n dembrane-web-prod get deploy,hpa
   curl -s https://api.dembrane.com/health
   ```
4. Maintenance off (`scripts/maintenance.sh off do`), then the QA walk.

## Reverse copy (stage 4)

Not rehearsed. The same tools as the forward copy, the other way:

1. Stop writes on Scaleway: maintenance on (`scripts/maintenance.sh on scaleway`), Scaleway's app
   to zero (Back up, step 1).
2. Dump the Scaleway database and restore it over the DigitalOcean one (replace, not merge:
   the DigitalOcean copy is the state of the switch night and Scaleway's is newer in every
   row). Then grants, sequences and row counts as in the forward copy.
3. Copy the objects written to the Scaleway bucket since the switch to the Spaces bucket, then
   compare counts and sizes.
4. Back up, steps 2 to 4.

## Checks before the night

Run on Fri 4 Dec 2026, read only:

- DNS: `api`, `dashboard`, `portal` and `directus` are A records with TTL 60 s, so a change in
  either direction reaches resolvers within about a minute. `grafana` has 300 s: set it to 60 s
  before the night, since the script moves it with the others.
- The DigitalOcean app differs from `prod-v3` only by the setting the next release brings
  (`argocd --core app diff dembrane-web-prod`): it is in a known state and syncable.
- The DigitalOcean certificates renew on 9 Dec and are then valid until about 9 Mar 2027. After
  DNS moves, cert-manager there can no longer renew, so the way back stays open on valid
  certificates for longer than the 30 days. Check on 10 Dec that the renewal happened
  (`kubectl -n dembrane-web-prod get certificates`); if not, the current ones end on 8 Jan.
- The release production runs is already in Scaleway's EU registry namespace. Once the
  production namespace exists, copy it there before the night (the release job does it for
  every later release).

Run again on Thu 10 Dec before 00:00, and save the five A records and the DigitalOcean replica
counts next to the private cutover files.
