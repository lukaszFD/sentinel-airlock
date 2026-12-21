# Architecture — Sentinel Airlock

Infrastructure as code for the **ZimaBoard 2** in the home lab: an Incus host for small, always-on edge services. Today it
runs one VM, `ts` — the Tailscale gateway. Same model as `sentinel-engram` and `wazuh-lab`: **OpenTofu** owns the virtual
machines, **Ansible** owns everything inside them, an acceptance test proves the result. Separate project: no code, secrets
or inventory shared with Cyber Sentinel; what it needs from Cyber Sentinel is listed in
[Contract with Cyber Sentinel](#contract-with-cyber-sentinel).

Status: implemented (first version), not deployed yet.

The browser sandbox was first planned here as a second VM. It moved to its own repository, **sentinel-sandbox**: one
disposable VM on each workstation (Fedora laptop, Mac mini M4), opened in a native window, pushing its logs to Cyber
Sentinel. Reasons: no streaming latency, no web viewer to secure, and the most hostile workload no longer sits next to the
tailnet gateway.

## Scope

| In | Out (for now) |
|---|---|
| Debian 13 + Incus on the ZimaBoard | Inline firewall (OPNsense), DHCP |
| VM `ts` — Tailscale subnet router + exit node | Headscale, monitoring |
| Tailscale policy as code (phase 2) | Backup subnet router on the rpi4 |
| Room for further VMs | Browser sandbox (→ sentinel-sandbox) |

## Decisions

| Decision | Why | Rejected |
|---|---|---|
| ZimaBoard behind the TP-Link as an ordinary host | Network stays as it is; no new single point of failure for the house | OPNsense between Funbox and TP-Link |
| Debian 13 + Incus | ~300 MB host overhead, VMs and snapshots from one CLI/API, fits OpenTofu and Ansible, room for more VMs later | Proxmox (heavier), plain libvirt (no API for OpenTofu) |
| Tailscale in a VM, not Docker | Strongest isolation for the gateway to the tailnet; own LAN address (macvlan), so routing without SNAT works | Docker on the Incus host (breaks Incus networking, needs host networking + `NET_ADMIN`) |
| No Docker on the host | See above | — |

## Layout

```mermaid
flowchart LR
    NET((Internet)) --- FB[Orange Funbox]
    FB --- TP["TP-Link<br/>DHCP"]
    TP --- RPI5["rpi5-prod<br/>Cyber Sentinel"]
    TP --- HOST
    subgraph HOST["ZimaBoard 2 — Debian 13 + Incus"]
        TS["VM ts<br/>macvlan, own LAN IP"]
    end
    REMOTE["Remote devices"] -. tailnet .-> TS
    TS -- "subnet route /32" --> RPI5
    TS -- "exit node (MASQUERADE)" --> TP
```

## Host

| | |
|---|---|
| Hardware | ZimaBoard 2, 8 GB RAM, NVMe 512 GB on the PCIe adapter, eMMC unused (rescue / spare) |
| BIOS | VT-x on (Incus VMs need `/dev/kvm`); boot from NVMe |
| Disk | Installed by hand: EFI, `/` 30 GB ext4, one empty partition on the rest of the NVMe for the Incus pool |
| OS | Debian 13 netinst, no desktop, SSH key only, static address outside the TP-Link DHCP pool |
| Incus | Debian 13 repository (6.0 LTS). Pool `default` = btrfs on the free partition. Project `sentinel-airlock` (own images, profiles, volumes) |
| Incus API | `core.https_address` on `<zima-ip>:8443`, reachable only from the control machines. OpenTofu uses a client certificate restricted to the project |
| Firewall | UFW: deny incoming; SSH 22 and the Incus API from the control machines. The `ts` macvlan NIC bypasses the host stack |
| Updates | `unattended-upgrades` (security only) |

| | RAM | vCPU |
|---|---|---|
| Host | ~0.4 GB | — |
| `ts` | 1 GB | 2 (WireGuard crypto for the exit node is CPU-bound) |
| Free | ~6.5 GB | for later VMs |

## VM `ts` — Tailscale gateway

| | |
|---|---|
| Image | Debian 13 `genericcloud`, pinned by release + SHA512, imported by `00_1` as `debian-13-genericcloud-<release>` |
| Network | NIC `macvlan` on the host's LAN interface, fixed MAC; `<ts-ip>` by DHCP reservation in the TP-Link |
| Tailscale | Pinned package (held in dpkg); `--advertise-routes=<rpi5-ip>/32 --advertise-exit-node --snat-subnet-routes=false --advertise-tags=tag:edge --accept-dns=false`; auth key from ansible-vault, used once |
| Routing | `ip_forward`, IPv6 forwarding; UFW route rule `tailscale0` → LAN |
| Exit node NAT | `MASQUERADE` for `100.64.0.0/10` out of the LAN NIC, **except** `<rpi5-ip>/32` (optional `ts_nat_to_rpi5` in `local.yml` NATs that too) |
| Firewall | SSH from the control machines; 41641/udp for direct WireGuard paths |
| On boot | yes |

- `--snat-subnet-routes=false` keeps the real `100.x` client address, so Pi-hole and Cyber Sentinel see which device
  asked. It needs a return route on rpi5: `100.64.0.0/10 via <ts-ip>` (playbook 07).
- The same flag also turns off Tailscale's NAT for exit-node traffic; the router has no route back to `100.64.0.0/10`, so
  `ts` masquerades everything except traffic to rpi5. IPv4 only: IPv6 through the exit node is not handled yet.
- macvlan: the host and `ts` cannot talk to each other. Not needed. If it ever is, move `ts` to the second 2.5 GbE port.
- Tailscale on rpi5 is removed **last**, by hand, after `ts` has run stably. Until then rpi5 is the fallback.
- No backup subnet router while the rpi4 is out of scope.

Tailscale policy (phase 2, `terraform/tailscale/`): template in git, applied with the `tailscale/tailscale` provider and an
OAuth client limited to the policy file. Remote devices reach only `<rpi5-ip>` (DNS, HTTP/S) and the internet through the
exit node; `tag:edge` routes are auto-approved. **First run imports the current policy** — applying replaces the whole
tailnet policy. sentinel-sandbox will add a grant for its log upload to rpi5. Tailnet Lock is switched on by hand.

## Infrastructure as code

| Layer | Tool | Owns |
|---|---|---|
| Host | Ansible `00_1_bootstrap_host.yml` | packages, Incus init, pool, API, project, VM image, OpenTofu client certificate, UFW |
| Incus objects | OpenTofu `terraform/incus/` (`lxc/incus` 1.2.1) | the VMs (CPU, RAM, disk, NIC, cloud-init user and key) |
| Inside the VMs | Ansible `00_main.yml` | sshd, UFW + NAT, packages, forwarding, Tailscale |
| Tailnet policy | OpenTofu `terraform/tailscale/` (phase 2, `tailscale/tailscale` 0.30.0) | policy file |
| Cyber Sentinel side | Ansible `07_cs_integration.yml` (the owner runs it) | return route |
| Proof | Ansible `tests/test_airlock.yml` | read-only acceptance checks |

`./deploy.sh` runs 00_1 → `tofu apply` → 00_main. 07 and the Tailscale policy are separate runs.

Why the project is created by Ansible, not OpenTofu: the OpenTofu certificate is restricted to the project and cannot
create it.

### Configuration

| File | Content | In git |
|---|---|---|
| `host_vars/*/main.yml` | sizing, pinned image release + SHA512, Tailscale version | yes |
| `host_vars/*/local.yml` | site values: addresses, LAN interface, pool partition, SSH user and key, `ts` MAC | **no** |
| `group_vars/all/vault.yml` | Tailscale auth key, OAuth client (phase 2) | **no** (ansible-vault) |
| `.vault_pass` | vault password | **no** |
| `terraform/*/terraform.tfstate` | local state | **no** |
| Incus client cert/key | `incus_client_dir` on the control machine | **no** |

The repo is public: examples use `192.0.2.0/24`, docs use `<zima-ip>`, `<ts-ip>`, `<rpi5-ip>`.

## Contract with Cyber Sentinel

| Item | Cyber Sentinel side |
|---|---|
| Return route | `100.64.0.0/10 via <ts-ip>` (persistent, set by 07) |
| Tailscale | Removed from rpi5 by hand, last step of the rollout |

## Testing

`tests/test_airlock.yml`, read-only, `PASS`/`FAIL` per check, `RESULT: n/N passed`. Write the check first, run it as a
baseline, deploy, run it again, deploy once more for `changed=0` and `tofu plan` with no changes.

| Check | What |
|---|---|
| H1 | Incus pool is btrfs, API listens only on `<zima-ip>:8443` |
| H2 | `ts` running; CPU/RAM as in `main.yml`; starts on boot |
| H3 | Host UFW active, default deny incoming |
| T1 | `tailscale status`: online, route and exit node approved |
| T2 | From `ts`: `<rpi5-ip>:53` answers; `ip_forward` on |
| T3 | rpi5 has the return route via `<ts-ip>` (`-e with_cs=true`) |

## Rollout

1. BIOS: VT-x on, NVMe boot. Debian 13 by hand, static IP, SSH key, empty pool partition.
2. `00_1_bootstrap_host.yml`; `test_airlock.yml` (H1, H3).
3. `terraform/incus`: the `ts` VM.
4. `00_main.yml`. Test from the phone with Tailscale on rpi5 still running. Run 07 for the return route.
5. Tailscale policy (phase 2), then Tailnet Lock.
6. After a stable period: remove Tailscale from rpi5.

## To verify on the first build

- The Debian `genericcloud` qcow2 + generated metadata imports as an Incus VM image and boots with the NoCloud seed.
- Secure boot with that image (`vm_secureboot`, default `true`).
- `ExitNodeOption` in `tailscale status --json` reflects the approved exit node (test T1).
- `tailscale set` accepts the flags used in 04.1 on the pinned version.

## Later

- IPv6 through the exit node.
- Backup subnet router on the rpi4.
- Moving `ts` to the second NIC if the host ever needs to reach it.
- Health check of `ts` from an n8n workflow on rpi5.
