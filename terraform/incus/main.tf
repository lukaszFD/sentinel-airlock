# ============================================================
# Sentinel Airlock — Incus objects on the ZimaBoard (OpenTofu, lxc/incus)
# ============================================================
# OpenTofu owns what lives INSIDE the Incus project: the VMs (CPU,
# RAM, disk, NIC, cloud-init user and key). Ansible owns the rest:
#   - 00_1_bootstrap_host.yml: Incus itself, storage pool, API, the
#     project, the VM image, the client certificate, firewall
#   - 00_main.yml: everything inside the VMs
#
# Settings come from the Ansible host_vars (yamldecode): main.yml
# (sizing, pinned image; committed) merged with local.yml (site
# values; gitignored) for zima_host and ts_vm.
#
# Credentials: an Incus client certificate restricted to the project,
# created and trusted by 00_1_bootstrap_host.yml in incus_client_dir
# on this machine (outside the repo). Nothing secret is read here.
# ============================================================

locals {
  hv = "${path.module}/../../ansible/host_vars"
  host = merge(
    yamldecode(file("${local.hv}/zima_host/main.yml")),
    yamldecode(file("${local.hv}/zima_host/local.yml")),
  )
  ts = merge(
    yamldecode(file("${local.hv}/ts_vm/main.yml")),
    yamldecode(file("${local.hv}/ts_vm/local.yml")),
  )

  project = local.host.incus_project
  pool    = local.host.incus_pool_name
  # Imported by 00_1_bootstrap_host.yml from the pinned Debian release.
  image = "debian-13-genericcloud-${local.host.debian_release}"

  # Minimal cloud-init: one admin user with the SSH key, nothing else.
  # Everything after first boot is Ansible's job.
  user_data = { for k, vm in { ts = local.ts } : k => join("\n", [
    "#cloud-config",
    yamlencode({
      hostname        = vm.vm_name
      ssh_pwauth      = false
      disable_root    = true
      package_update  = false
      package_upgrade = false
      users = [{
        name                = vm.vm_user
        groups              = ["sudo"]
        shell               = "/bin/bash"
        sudo                = "ALL=(ALL) NOPASSWD:ALL"
        lock_passwd         = true
        ssh_authorized_keys = [trimspace(file(pathexpand("${vm.vm_ssh_key_file}.pub")))]
      }]
    }),
  ]) }

  # Optional static address (ts_gateway set in local.yml): the VM sets
  # ts_ip itself instead of relying on a DHCP reservation in the router.
  network_config = { for k, vm in { ts = local.ts } : k => (
    try(vm.ts_gateway, "") == "" ? null : yamlencode({
      version = 2
      ethernets = {
        lan = {
          match       = { macaddress = vm.ts_hwaddr }
          dhcp4       = false
          addresses   = ["${vm.ts_ip}/${try(vm.ts_prefix, 24)}"]
          routes      = [{ to = "default", via = vm.ts_gateway }]
          nameservers = { addresses = try(vm.ts_dns, [vm.ts_gateway]) }
        }
      }
    })
  ) }
}

provider "incus" {
  # Client config dir written by 00_1_bootstrap_host.yml: config.yml
  # (remote + project), client.crt/key, servercerts/<remote>.crt.
  config_dir                   = pathexpand(local.host.incus_client_dir)
  default_remote               = local.host.incus_remote_name
  generate_client_certificates = false
  accept_remote_certificate    = false
}
