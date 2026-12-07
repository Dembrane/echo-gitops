#!/usr/bin/env bash
# Moves production's hostnames between DigitalOcean and Scaleway in Cloudflare, in either
# direction. DNS is not in Terraform: the records exist today and flip once, so a state would
# only get in the way (a later apply must never touch them).
#
#   dns-switch.sh to-scaleway      [--apply]
#   dns-switch.sh to-digitalocean  [--apply]
#
# Without --apply it only lists the records and prints what it would change. With --apply it
# asks for the direction typed back, saves the records before and after, sets the A records to
# TTL 60, and checks each name with dig.
#
# Needs CLOUDFLARE_DNS_TOKEN (DNS edit on dembrane.com), curl, jq, dig. The Scaleway address is
# INGRESS_IP, or the INGRESS_IP line of ~/.config/dembrane-prod/infra.env. The way back uses
# the DigitalOcean address saved by to-scaleway, or DO_IP.
set -euo pipefail

HOSTS=(api dashboard portal directus grafana)
DOMAIN="${DOMAIN:-dembrane.com}"
ZONE_NAME="$DOMAIN"
TTL=60
STATE_DIR="${STATE_DIR:-$HOME/.config/dembrane-prod/dns}"
CF="https://api.cloudflare.com/client/v4"

direction="${1:-}"
apply=false
[[ "${2:-}" == "--apply" ]] && apply=true
case "$direction" in to-scaleway | to-digitalocean) ;; *)
  echo "usage: $0 to-scaleway|to-digitalocean [--apply]" >&2
  exit 2
  ;;
esac
: "${CLOUDFLARE_DNS_TOKEN:?set CLOUDFLARE_DNS_TOKEN}"

cf() { curl -fsS -H "Authorization: Bearer $CLOUDFLARE_DNS_TOKEN" -H "Content-Type: application/json" "$@"; }

zone_id="$(cf "$CF/zones?name=$ZONE_NAME" | jq -r '.result[0].id')"
[[ -n "$zone_id" && "$zone_id" != null ]] || { echo "zone $ZONE_NAME not found" >&2; exit 1; }

# Current A records of the five hosts, as JSON lines.
list() {
  for h in "${HOSTS[@]}"; do
    cf "$CF/zones/$zone_id/dns_records?type=A&name=$h.$DOMAIN" | jq -c '.result[] | {id, name, content, ttl, proxied}'
  done
}

mkdir -p "$STATE_DIR"
stamp="$(date +%Y%m%d-%H%M%S)"
current="$(list)"
echo "Records now:"
echo "$current" | jq -r '"  \(.name)  \(.content)  ttl \(.ttl)  proxied \(.proxied)"'

for h in "${HOSTS[@]}"; do
  n="$(echo "$current" | jq -r --arg n "$h.$DOMAIN" 'select(.name==$n) | .id' | wc -l)"
  [[ "$n" == 1 ]] || { echo "expected exactly one A record for $h.$DOMAIN, found $n: stop and fix by hand" >&2; exit 1; }
done

if [[ "$direction" == to-scaleway ]]; then
  target="${INGRESS_IP:-$(grep '^INGRESS_IP=' "$HOME/.config/dembrane-prod/infra.env" 2>/dev/null | cut -d= -f2 || true)}"
  [[ -n "$target" ]] || { echo "no Scaleway address: set INGRESS_IP" >&2; exit 1; }
else
  target="${DO_IP:-}"
  if [[ -z "$target" ]]; then
    saved="$(ls -1 "$STATE_DIR"/before-to-scaleway-*.jsonl 2>/dev/null | tail -1 || true)"
    [[ -n "$saved" ]] || { echo "no DigitalOcean address: set DO_IP or run to-scaleway first" >&2; exit 1; }
    target="$(jq -r 'select(.name=="api.'"$DOMAIN"'") | .content' "$saved")"
  fi
fi
echo
echo "Would set all five A records to $target, ttl $TTL (direction: $direction)."

if ! $apply; then
  echo "Dry run: nothing changed. Add --apply to do it."
  exit 0
fi

echo "$current" >"$STATE_DIR/before-$direction-$stamp.jsonl"
echo "Saved to $STATE_DIR/before-$direction-$stamp.jsonl"
read -r -p "Type the direction ($direction) to continue: " typed
[[ "$typed" == "$direction" ]] || { echo "not confirmed, nothing changed" >&2; exit 1; }

echo "$current" | jq -c . | while read -r rec; do
  id="$(jq -r .id <<<"$rec")"
  name="$(jq -r .name <<<"$rec")"
  cf -X PATCH "$CF/zones/$zone_id/dns_records/$id" \
    --data "$(jq -nc --arg c "$target" --argjson t "$TTL" '{content:$c, ttl:$t}')" >/dev/null
  echo "set $name -> $target"
done

list >"$STATE_DIR/after-$direction-$stamp.jsonl"
echo "Saved to $STATE_DIR/after-$direction-$stamp.jsonl"

fail=0
for h in "${HOSTS[@]}"; do
  got="$(dig +short @1.1.1.1 "$h.$DOMAIN" A | tail -1)"
  if [[ "$got" == "$target" ]]; then echo "ok   $h.$DOMAIN $got"; else echo "WAIT $h.$DOMAIN answers '$got', want $target"; fail=1; fi
done
exit $fail
