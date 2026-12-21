# Sentinel Airlock

Infrastructure as code for the **ZimaBoard 2** in the home lab: an Incus host whose first VM is the Tailscale gateway for
[Cyber Sentinel](https://github.com/lukaszFD/cyber-sentinel). The browser sandbox lives in its own repository,
`sentinel-sandbox` (a disposable VM on each workstation).
Same model as `sentinel-engram` and `wazuh-lab`: **OpenTofu** owns the virtual machines, **Ansible** owns everything inside
them, an acceptance test proves the result. Design: [ARCHITECTURE.md](ARCHITECTURE.md).

| VM | Role |
|---|---|
| `ts` | Tailscale subnet router (`<rpi5-ip>/32`) + exit node, own LAN address (macvlan) |

## Requirements (control machine)

- OpenTofu ≥ 1.8, Ansible (`~/ansible_mac_venv`, as in the other repos) with `community.general`, `community.docker`,
  `ansible.posix`; `openssl`, `ssh-keygen`.
- SSH key whose `.pub` goes to the VMs (cloud-init).

## First build

1. **BIOS:** VT-x on, boot from NVMe.
2. **Debian 13 by hand:** netinst, no desktop, SSH key only, static address outside the router's DHCP pool.
   Partitions: EFI, `/` 30 GB ext4, and one empty partition (no filesystem) on the rest of the NVMe for the Incus pool,
   e.g. `/dev/nvme0n1p3`. eMMC unused.
3. **Site values** (gitignored, never committed):

   ```bash
   cd ansible
   for h in zima_host ts_vm cs_rpi5; do cp host_vars/$h/local.yml.example host_vars/$h/local.yml; done
   # edit: addresses, LAN interface, pool partition, users, keys, ts MAC
   ```

   In the router: DHCP reservation for `ts_hwaddr` → `ts_ip`.
4. **Secrets:**

   ```bash
   umask 077; openssl rand -base64 32 > .vault_pass
   cp group_vars/all/vault.yml.example group_vars/all/vault.yml
   # vault_tailscale_authkey: one-off, tagged tag:edge, pre-approved
   ansible-vault encrypt group_vars/all/vault.yml
   ```

5. **Baseline test** (must fail before the build): `ansible-playbook ../tests/test_airlock.yml`
6. **Build:** `../deploy.sh` — runs `00_1_bootstrap_host.yml` → `terraform/incus/tf.sh apply` → `00_main.yml`.
7. **Test again**, then `../deploy.sh` once more: `changed=0` and `terraform/incus/tf.sh plan` → *No changes*.
8. **Cyber Sentinel side** (owner, YubiKey): `ansible-playbook 07_cs_integration.yml` — return route for tailnet
   clients. Rollout order: [ARCHITECTURE.md → Rollout](ARCHITECTURE.md#rollout).

## Everyday

| What | How |
|---|---|
| Incus CLI from the control machine | `INCUS_CONF=~/.config/sentinel-airlock/incus incus list` |
| Acceptance test | `ansible-playbook ../tests/test_airlock.yml [-e with_cs=true]` |
| Tailscale policy (phase 2) | `terraform/tailscale/tf.sh import tailscale_acl.policy acl`, then `plan` — see `main.tf` |

## Layout

```
deploy.sh                 00_1 host -> tofu apply -> 00_main
terraform/incus/          VMs (ts)
terraform/tailscale/      tailnet policy (phase 2)
ansible/                  00_1 host, 01-04.1 VMs, 07 Cyber Sentinel
tests/test_airlock.yml    acceptance test
```

## License

MIT
