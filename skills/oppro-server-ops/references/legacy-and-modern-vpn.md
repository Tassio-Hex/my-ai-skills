# OP Pro 4.0 helper: legacy VPN and modern VPN (what was tested and how)

Learned while validating the OP Pro 4.0 / Ubuntu 24.04 OpenVPN helper (`/opt/Jigsaw/Services/openvpn/OpenVPN`, linked as `/etc/init.d/OpenVPN`) with a legacy and a modern VPN running in parallel. These are **checks and recorded behaviours of the builds tested**, not facts about the next site. Re-run `help` / `help-legacy` and read the helper on the target before relying on any item. Placeholders: `<client>`, `<vpn>`, `<device>`, `<legacy-net>`.

## 1. Source of truth and who decides what

- Use the Confluence installation guide for the exact legacy steps and the "old configuration process" page for details. **Do only what the guide says**; if something is unclear, write an exact question for Rovo (the Atlassian connector only reads Confluence/Jira) instead of assuming or working around.
- The operator decides which VPN a device uses. A legacy 32-bit Core + DisplayX device was meant to use the **legacy** VPN; assuming it would use the modern one was wrong.
- Never put real addresses, certificate names or secrets of a site into this skill or into a shared report.

## 2. Helper command sets

- `help` (modern): `create`, `remove`, `create-certificate`, `remove-certificate`, `create-all-certificates`, `remove-all-certificates`, `start|stop|restart`, `remove-legacy-vpn`, `create-service`, `remove-service`. Older builds named the certificate methods `create-device`, `remove-device`, `create-all-devices`, `remove-all-devices`; check which names the installed build has.
- `help-legacy`: `CAinit`, `key`, `server`, `client`, `makeclients`, `writekeys`, `start`, `restart`, `stop`, `getkeys`, `getconfig`, `hubconfig`.
- `start|restart` run `new_vpn_restart_services` (every `openvpn-server-hxgn@*` unit), `kill_legacy_vpn` and launch the legacy daemon. So a legacy start/restart, and `remove-legacy-vpn`, **also restart the modern VPN**; a device was without a tunnel for about 2 minutes. Warn the operator before running them on a live server.
- The legacy binary is searched in `/sbin`, `/usr/sbin`, `/opt/local/sbin/openvpn2`, `/opt/local/sbin/openvpn`. The legacy log (`Logs/OpenVPN.log`) is truncated on every start.

## 3. Creating a legacy VPN (what the run showed)

- Order that worked: `CAinit` → `server` → `start` → `key <device>` → `makeclients` → `writekeys`, run per `<client>`.
- The legacy daemon runs as user/group `nobody`; the group did not exist on the tested server and had to be created (`groupadd nobody`) as the guide says.
- `server` writes the shared `Services/openvpn/openvpn.conf` unless `$ssldir/openvpn.conf` exists. Back up the live file first and compare its hash before and after.
- `makeclients` needs `Tools/dump_hosts` (ruby at `/opt/local/bin`) and writes `ifconfig-push <devices.address> <gateway>` for every device from the database. It **does not validate** that the address belongs to the legacy network. A device that kept a modern-VPN address must be re-addressed (single-row UPDATE with a backup of the old row and operator approval), then `makeclients` and `writekeys` again.
- `writekeys` regenerates `setup.sqfs`/`config.sqfs` for the client; extra `vpnserver.conf` lines from the guide (Wi-Fi, root password, timezone) are secrets or site data: never print them.
- Legacy server settings seen: OpenVPN 2.1.1 with OpenSSL 0.9.8 libraries under `/opt/local`, `comp-lzo`, pushes route and `redirect-gateway`. Acceptance of this old stack on Ubuntu 24.04 is a question for the owners; it was not decided here.

## 4. Device on the legacy VPN (Core 32-bit + DisplayX)

- The Core runs the legacy client **itself**. In the hmcmd: `mqtt_broker localhost`, **no `vpn_client` component**, `vpnserver` = the legacy daemon's endpoint, `appserver`/`app_manager_server` = the legacy server tunnel address, `vpn_network` = the legacy tunnel network, `ip_address` = the device's address in that network. The Display no longer runs the modern client.
- Use `route-nopull` semantics: the pushed route and `redirect-gateway` are rejected on the Core ("cannot be used in this context") and the default route stays on the uplink. That is the intended result, not an error.
- Stick: `setup.sqfs` in the root, `hmcmd_config/<device>-hmcmd.conf`, `apps/`, `apps-allarch/`. A `site-*.sqfs` on the stick made the installer ignore `hmcmd_config` and `setup.sqfs`. Check that the **right** stick is in the Display (a different stick carried another hmcmd with another address).
- Check after install (all were true in the field): client connected, replication `POST /gvos/replicator/*` returning 200 from the device's tunnel IP, 0% loss on a 60-ping run, no decrypt/verify/replay/inactivity errors in the logs, auto-reconnect after a full power-cycle (under 1 minute) and after a helper `restart` (about 2 minutes, `keepalive 10 120`).
- Reaching the Core from a PC: `ssh jigsaw@<core-ip>` (not `hexagon@`). To reach the Display behind the tunnel, use a local port forward through the server; nested `ProxyCommand` timed out and `-J` failed host-key verification.

## 5. What each helper method did when tested

Legacy (all passed): `CAinit`, `server`, `start`, `restart`, `key`, `makeclients`, `writekeys`, `getkeys` (tar with CA, cert, key), `getconfig` (printed only `IP_ADDRESS`), `hubconfig` (tar, with warnings `[: =: unexpected operator` and `cp: cannot stat ./Data/hosts.db`), `remove-legacy-vpn` (on a throwaway legacy client with a decoy `/opt/local/sbin/openvpn2`: client folder removed, decoy renamed `openvpn2.legacy`, both VPNs restarted).

Modern (all passed on a disposable service with its own port and subnet): `create`, `create-service` (refuses an existing name), `remove-service`, `create-certificate` (auto IP), `create-all-certificates` (from a small database), `remove-certificate`, `remove-all-certificates`, `remove` (makes a backup tar first).

Synthetic clients (network namespace, `--route-nopull` for the legacy one): TLS ok, tunnel address assigned, ping without loss, DF packet of 1372 bytes ok, server ports reachable through the tunnel.

## 6. Recorded behaviours worth knowing (builds tested; confirm on the target)

- The modern server certificate lifetime was fixed by the easy-rsa default (825 days) whatever validity was asked for.
- `remove`'s backup tar was world-readable and held the CA/server private keys.
- `remove-legacy-vpn` did not check that its backup succeeded: with a failed backup it still ran `rm -rf` and exited 0. Its "remove the binary" path (answering yes to both prompts) was not exercised.
- Modern configs contain `comp-lzo` and `client-to-client`.
- The ticket workarounds (`OPENSSL_CONF`, `openssl-legacy`, a 2048-bit DH) were not found in the helper code.
- Removal and revocation, from tests with a **real OpenVPN client** (certificate of a device, not the physical equipment) on **earlier builds**: `remove-certificate`, `remove-service` and `remove` cut access (server log `certificate revoked`, other devices unaffected); `remove-all-certificates` (then `remove-all-devices`) deleted files but did not revoke, and the device kept connecting even after a service restart. Revocation needs both `easyrsa revoke` + CRL **and** `crl-verify` in the server config. Re-verify on the installed build; do not assume it is fixed or broken.
- Input and overwrite behaviours reported by the developers (removed devices still connecting without a CRL, overwriting devices and addresses, duplicate IPs from `create-all-certificates`, weak error messages for a wrong database, empty or unknown names, `create-service` of a nonexistent service, `.ovpn` readable by others, `remove-legacy-vpn` deleting before checking): the first two were confirmed, the rest were not retested.
- Not verified: multi-hour stability, a real ticket/activity change on the Display screen, the physical equipment on the modern VPN with the new helper.

## 7. How to test helpers without touching the live VPN

- Use a disposable client or service name, its own port and its own tunnel subnet; take a hash baseline of the live VPN config and PID before, and compare after.
- Clients: run OpenVPN 2.x in a network namespace, or on the server with `--ifconfig-noexec --route-noexec`. Test files must not contain keys afterwards; delete them and the namespace/veth.
- Remember CA index entries (`index.txt`) of test certificates stay behind when there is no revocation; mention them in the report.
- Server `sudo` was temporary (a rule file plus a systemd timer that removes it, about 3 hours); re-enable it only with the operator.
- Report only what a command or log showed; label the rest as not verified.
