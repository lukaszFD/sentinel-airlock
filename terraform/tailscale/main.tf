# ============================================================
# Sentinel Airlock — Tailscale policy file (phase 2)
# ============================================================
# The WHOLE tailnet policy is replaced on apply. First run:
#   1. copy the current policy from the admin console and compare it
#      with policy.hujson.tftpl (keep anything you still need),
#   2. ./tf.sh import tailscale_acl.policy acl
#   3. ./tf.sh plan — read the diff before applying.
#
# Site values (rpi5 address) come from host_vars/cs_rpi5/local.yml,
# so the committed template holds no addresses.
# Credentials: OAuth client limited to the policy file scope, read
# from ansible-vault by ./tf.sh into this process's environment.
# ============================================================

locals {
  cs = yamldecode(file("${path.module}/../../ansible/host_vars/cs_rpi5/local.yml"))
}

provider "tailscale" {
  # TAILSCALE_OAUTH_CLIENT_ID / TAILSCALE_OAUTH_CLIENT_SECRET from tf.sh
}

resource "tailscale_acl" "policy" {
  acl = templatefile("${path.module}/policy.hujson.tftpl", {
    rpi5_ip = local.cs.ansible_host
  })

  # Must stay false: an apply without the import above would silently
  # overwrite the policy that is live now.
  overwrite_existing_content = false
  reset_acl_on_destroy       = false
}
