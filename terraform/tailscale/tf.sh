#!/usr/bin/env bash
# ============================================================
# Sentinel Airlock — run OpenTofu for the Tailscale policy (phase 2)
# ============================================================
# Usage: terraform/tailscale/tf.sh init | import | plan | apply
# The OAuth client (scope: policy_file) is read from ansible-vault
# (group_vars/all/vault.yml) into this process's environment only;
# it is never written or printed.
# ============================================================
set -euo pipefail
cd "$(dirname "$0")"
VENV=${ANSIBLE_VENV:-~/ansible_mac_venv}
PY="$VENV/bin/python"
PLAIN=$("$VENV/bin/ansible-vault" view --vault-password-file ../../ansible/.vault_pass ../../ansible/group_vars/all/vault.yml)
TAILSCALE_OAUTH_CLIENT_ID=$(printf '%s' "$PLAIN" | "$PY" -c 'import sys,yaml;print(yaml.safe_load(sys.stdin)["vault_tailscale_oauth_client_id"])')
TAILSCALE_OAUTH_CLIENT_SECRET=$(printf '%s' "$PLAIN" | "$PY" -c 'import sys,yaml;print(yaml.safe_load(sys.stdin)["vault_tailscale_oauth_client_secret"])')
unset PLAIN
export TAILSCALE_OAUTH_CLIENT_ID TAILSCALE_OAUTH_CLIENT_SECRET
[ -d .terraform ] || tofu init -input=false
exec tofu "$@"
