# The records that move production's hostnames from DigitalOcean to Scaleway. They do not exist
# until the switch night: dns_enabled stays false, base_domain has no default, and the switch
# needs dns_switch_confirmation spelled out, so a stray variable cannot move traffic.
#
# On the switch night the four A records already exist in Cloudflare (pointing at
# DigitalOcean). Pass their ids in existing_record_ids so the apply imports and changes them
# instead of adding a second record beside each. DNS only: proxied is always false.

locals {
  dns_live = var.dns_enabled && var.dns_switch_confirmation == "point-production-at-scaleway"

  dns_records = {
    for h in var.hosts : "a-${h}" => {
      name    = "${h}.${coalesce(var.base_domain, "unset.invalid")}"
      content = scaleway_lb_ip.ingress.ip_address
    }
  }
}

check "dns_inputs" {
  assert {
    condition     = !var.dns_enabled || (local.dns_live && var.base_domain != null && var.cloudflare_zone_id != null && var.cloudflare_dns_token != null)
    error_message = "dns_enabled needs dns_switch_confirmation = \"point-production-at-scaleway\", base_domain, cloudflare_zone_id and cloudflare_dns_token."
  }
}

import {
  for_each = local.dns_live ? var.existing_record_ids : {}
  to       = cloudflare_dns_record.prod[each.key]
  id       = "${var.cloudflare_zone_id}/${each.value}"
}

resource "cloudflare_dns_record" "prod" {
  for_each = local.dns_live ? local.dns_records : {}

  zone_id = var.cloudflare_zone_id
  name    = each.value.name
  type    = "A"
  content = each.value.content
  ttl     = 300
  proxied = false
}
