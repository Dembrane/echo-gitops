# Edge Services in front of the ingress load balancers: a web application firewall run by an EU
# provider, so the security layer adds no subprocessor outside the EU.
#
# One pipeline per entry in var.edge_sites. Stages: hostnames -> TLS -> WAF -> load balancer. No
# cache stage: every response is per user, and cached responses would skip the WAF.
#
# Traffic reaches a pipeline only once its hostnames are CNAMEs to its endpoint (output
# edge_endpoints). Until then it changes nothing for users. The managed certificate is issued
# after that DNS change, so moving the hostnames is its own change, done per site.

resource "scaleway_edge_services_plan" "main" {
  # starter: one pipeline, one backend, 5M inspected requests a month.
  # professional: ten pipelines, needed once a second site (production) is added.
  name = var.edge_plan

  lifecycle {
    precondition {
      condition     = var.edge_plan != "starter" || length(var.edge_sites) <= 1
      error_message = "The starter plan holds one pipeline; use professional for more than one site."
    }
  }
}

# A site without lb_id is the load balancer of this cluster's ingress-nginx Service, found
# through the reserved address it holds. A site on another cluster passes its load balancer id
# (zone/uuid) and that cluster's zone.
locals {
  edge_sites = {
    for name, s in var.edge_sites : name => {
      lb_id = coalesce(s.lb_id, "${var.zone}/${scaleway_lb_ip.ingress.lb_id}")
      zone  = coalesce(s.zone, var.zone)
      fqdns = s.fqdns
    }
  }
}

resource "scaleway_edge_services_pipeline" "site" {
  for_each    = local.edge_sites
  name        = "dembrane-${each.key}"
  description = "WAF in front of the ${each.key} ingress load balancer"
  depends_on  = [scaleway_edge_services_plan.main]
}

data "scaleway_lb_frontends" "site" {
  for_each = local.edge_sites
  lb_id    = each.value.lb_id
  zone     = each.value.zone
}

resource "scaleway_edge_services_backend_stage" "site" {
  for_each    = local.edge_sites
  pipeline_id = scaleway_edge_services_pipeline.site[each.key].id

  lb_backend_config {
    lb_config {
      id          = each.value.lb_id
      frontend_id = one([for f in data.scaleway_lb_frontends.site[each.key].frontends : f.id if f.inbound_port == 443])
      zone        = each.value.zone
      # ingress-nginx terminates TLS with its own certificates. No domain_name: the edge passes
      # the request's Host on, so one backend serves every app hostname of the site.
      is_ssl = true
      # Live updates are server-sent events. The edge drops websocket upgrades unless this is
      # on, so a later websocket use would otherwise fail only behind the edge.
      has_websocket = true
    }
  }
}

resource "scaleway_edge_services_waf_stage" "site" {
  for_each         = local.edge_sites
  pipeline_id      = scaleway_edge_services_pipeline.site[each.key].id
  backend_stage_id = scaleway_edge_services_backend_stage.site[each.key].id
  # log_only: matches are logged to Cockpit and still passed. Blocking waits until the logs show
  # which rules our own traffic trips (exclusion_rules by CRS id).
  mode           = var.edge_waf_mode
  paranoia_level = var.edge_waf_paranoia_level
}

resource "scaleway_edge_services_tls_stage" "site" {
  for_each            = local.edge_sites
  pipeline_id         = scaleway_edge_services_pipeline.site[each.key].id
  waf_stage_id        = scaleway_edge_services_waf_stage.site[each.key].id
  managed_certificate = true
}

resource "scaleway_edge_services_dns_stage" "site" {
  for_each     = local.edge_sites
  pipeline_id  = scaleway_edge_services_pipeline.site[each.key].id
  tls_stage_id = scaleway_edge_services_tls_stage.site[each.key].id
  fqdns        = each.value.fqdns
}

resource "scaleway_edge_services_head_stage" "site" {
  for_each      = local.edge_sites
  pipeline_id   = scaleway_edge_services_pipeline.site[each.key].id
  head_stage_id = scaleway_edge_services_dns_stage.site[each.key].id
}
