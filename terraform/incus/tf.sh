#!/usr/bin/env bash
# ============================================================
# Sentinel Airlock — run OpenTofu for the Incus objects
# ============================================================
# Usage: terraform/incus/tf.sh init | plan | apply | ...
# No secret is read here: OpenTofu authenticates with the client
# certificate in incus_client_dir (host_vars/zima_host/local.yml),
# trusted by 00_1_bootstrap_host.yml and restricted to the project.
# Runs `tofu init` on the first call.
# ============================================================
set -euo pipefail
cd "$(dirname "$0")"
[ -d .terraform ] || tofu init -input=false
exec tofu "$@"
