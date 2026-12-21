# ============================================================
# VMs: ts (Tailscale gateway)
# ============================================================

# ------------------------------------------------------------
# VM ts — subnet router + exit node
# ------------------------------------------------------------
# NIC macvlan on the host's LAN interface: own LAN address (DHCP
# reservation in the router for the fixed MAC below, or a static
# address when ts_gateway is set in local.yml), so routing without SNAT
# works. macvlan: host and ts cannot talk to each other (not needed).
# Rebuilding is cheap: ts re-registers with a new auth key (04.1).
resource "incus_instance" "ts" {
  project     = local.project
  name        = local.ts.vm_name
  type        = "virtual-machine"
  image       = local.image
  description = "Tailscale subnet router + exit node. Managed by OpenTofu + Ansible."
  running     = true

  config = merge({
    "limits.cpu"           = tostring(local.ts.vm_cpus)
    "limits.memory"        = local.ts.vm_memory
    "boot.autostart"       = "true"
    "security.secureboot"  = tostring(local.ts.vm_secureboot)
    "cloud-init.user-data" = local.user_data.ts
    }, local.network_config.ts == null ? {} : {
    "cloud-init.network-config" = local.network_config.ts
  })

  device {
    name = "root"
    type = "disk"
    properties = {
      path = "/"
      pool = local.pool
      size = local.ts.vm_disk_size
    }
  }

  device {
    name = "eth0"
    type = "nic"
    properties = {
      nictype = "macvlan"
      parent  = local.host.zima_lan_iface
      hwaddr  = local.ts.ts_hwaddr
    }
  }

  # NoCloud seed: the Debian cloud image has no incus-agent.
  device {
    name = "cloud-init"
    type = "disk"
    properties = {
      source = "cloud-init:config"
    }
  }
}

output "instances" {
  value = {
    ts = { name = incus_instance.ts.name, status = incus_instance.ts.status }
  }
}
