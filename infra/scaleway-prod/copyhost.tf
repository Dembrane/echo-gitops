# The machine the database copy runs from: on the production private network, so the restore into
# the new database goes over the private path, which ran about six times faster than the public
# one when rehearsed. Temporary: the copy scripts are in copyhost/, its public address goes into
# the source database's trusted sources for the length of the copy, and it stays until the
# reverse copy is no longer needed (about 10 Jan).

locals {
  copyhost = var.copyhost_enabled ? 1 : 0
}

resource "scaleway_instance_security_group" "copyhost" {
  count                   = local.copyhost
  name                    = "dembrane-prod-copyhost"
  inbound_default_policy  = "drop"
  outbound_default_policy = "accept"
  tags                    = concat(local.tags, ["purpose=switch-2026-12-11"])

  dynamic "inbound_rule" {
    for_each = var.copyhost_ssh_cidrs
    content {
      action   = "accept"
      port     = 22
      protocol = "TCP"
      ip_range = inbound_rule.value
    }
  }

  lifecycle {
    precondition {
      condition     = length(var.copyhost_ssh_cidrs) > 0 && var.copyhost_ssh_public_key != null
      error_message = "copyhost_enabled needs copyhost_ssh_cidrs and copyhost_ssh_public_key."
    }
  }
}

resource "scaleway_instance_ip" "copyhost" {
  count = local.copyhost
  zone  = var.zone
  tags  = concat(local.tags, ["purpose=switch-2026-12-11"])
}

resource "scaleway_instance_server" "copyhost" {
  count             = local.copyhost
  name              = "dembrane-prod-copyhost"
  zone              = var.zone
  type              = var.copyhost_type
  image             = "ubuntu_noble"
  ip_id             = scaleway_instance_ip.copyhost[0].id
  security_group_id = scaleway_instance_security_group.copyhost[0].id
  tags              = concat(local.tags, ["purpose=switch-2026-12-11"])

  root_volume {
    volume_type = "sbs_volume"
    size_in_gb  = 150 # the dump is about a third of the 49 GB database in lz4, plus scratch
  }

  private_network {
    pn_id = scaleway_vpc_private_network.main.id
  }

  # Tools the copy scripts use; the key is the only way in.
  user_data = {
    cloud-init = <<-EOT
      #cloud-config
      ssh_authorized_keys:
        - ${var.copyhost_ssh_public_key}
      packages:
        - postgresql-client-16
        - rclone
        - moreutils
    EOT
  }
}
