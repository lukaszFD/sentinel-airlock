# CLAUDE.md

Guidance for Claude when working in this repository.

## What this is

Sentinel Airlock: the ZimaBoard 2 (Debian 13 + Incus) as an edge host. First VM: `ts` (Tailscale subnet router + exit
node in front of Cyber Sentinel, separate repo `lukaszFD/cyber-sentinel`). The browser sandbox is NOT here: it lives in
the separate repo `sentinel-sandbox`. Design: `ARCHITECTURE.md`.

- **Ansible** `00_1_bootstrap_host.yml` owns the host: Incus, pool, API, project, VM image, OpenTofu client
  certificate, UFW. **OpenTofu** `terraform/incus/` owns the VMs. **Ansible** `00_main.yml` owns everything inside them.
- Site values (addresses, interfaces, users, keys, pool partition, ts MAC) live only in `ansible/host_vars/*/local.yml`
  (gitignored; templates `local.yml.example`). Never write them into committed files — the repo is public.
  Docs use `<zima-ip>`, `<ts-ip>`, `<rpi5-ip>`; examples use `192.0.2.0/24`.

## Layout

- `deploy.sh` — whole build (00_1 → `terraform/incus/tf.sh apply` → 00_main).
- `terraform/incus/` — reads `ansible/host_vars/{zima_host,ts_vm}/{main,local}.yml`. Auth: client cert in
  `incus_client_dir` (outside the repo). State local, gitignored.
- `terraform/tailscale/` — phase 2, replaces the WHOLE tailnet policy: import first, read the plan.
- `ansible/` — run every command from here. 07 runs on rpi5 (owner only).
- `tests/test_airlock.yml` — H1–H3, T1–T3.

## Rules

- Claude may build, deploy and test the ZimaBoard VMs. Wiping the pool or re-initialising Incus: ask first.
- `ts` is the remote-access path to the home network: before replacing it or changing its Tailscale flags, make sure the
  user still has a way in (Tailscale on rpi5 is the fallback until it is removed).
- Playbook 07 and anything against `cs_rpi5` (production, YubiKey SSH): the user runs it; Claude gives the command.
- Applying `terraform/tailscale` changes the live tailnet policy: only with the user, after `plan`.
- Never commit secrets, `.vault_pass`, decrypted vault files, `local.yml`, OpenTofu state or the Incus client key.
  Before every push: `git grep` the tree and the new commits for private addresses, user names and key names.
- Pin container images by tag and digest, the Debian image by release + SHA512, Tailscale and providers by version.
- Playbooks stay idempotent: a second `./deploy.sh` must report `changed=0` and `tofu plan` "No changes".
- Chat with the user in Polish; repo, commits, PRs and docs in English.

## Testing — reliable tests before any merge

Nothing is "ready" until its test passed on the real host: define the check first, run it as a baseline (it must show
the problem), deploy, run it again, deploy once more for idempotency. Record baseline and final results in the PR's
`## Tested`.

## Issues and pull requests

Branch `YYYYMMDD_<english_name>`; PR title `<type>(<area>): <summary>`; body `Closes #N`.
Claude commits locally freely; `git push`, tags and releases only when the user allows it, each time. Claude never
merges or approves PRs.
