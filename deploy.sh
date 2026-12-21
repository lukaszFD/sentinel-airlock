#!/usr/bin/env bash
# Sentinel Airlock — whole build on the ZimaBoard:
#   1. Ansible 00_1_bootstrap_host.yml  (Incus, pool, API, project, image, firewall)
#   2. OpenTofu terraform/incus         (the VMs)
#   3. Ansible 00_main.yml              (inside the VMs)
# Extra arguments go to both ansible-playbook runs (e.g. -v, --check).
# 07 (Cyber Sentinel side) and terraform/tailscale are separate runs.
set -euo pipefail
cd "$(dirname "$0")"
ANSIBLE_PLAYBOOK=${ANSIBLE_PLAYBOOK:-~/ansible_mac_venv/bin/ansible-playbook}
(cd ansible && $ANSIBLE_PLAYBOOK 00_1_bootstrap_host.yml "$@")
terraform/incus/tf.sh apply -input=false -auto-approve
(cd ansible && $ANSIBLE_PLAYBOOK 00_main.yml "$@")
