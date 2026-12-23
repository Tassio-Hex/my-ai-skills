# Field-proven diagnostics and pitfalls: OP Pro 5.x server + MASEP Core

Learned during a lab deployment (OP Pro 5.3.0 dev builds, GVOS 8.0-12 server / 8.0-13 onboard, MASEP 3.6.10 Core, Ubuntu 24.04 VM). Treat every item as a **check to run**, not a fact about the next site. Placeholders: `<server>`, `<client>`, `<db>`, `<core>`, `<vpn>`, `<mgmt-ip>`, `<vpn-endpoint-ip>`, `<tunnel-server-ip>`.

## 1. Fast triage: "the equipment can't talk to the server"

Work through the layers in order and stop at the first failing one:

| Layer | Server-side check | Healthy signal |
|---|---|---|
| VPN | `sudo cat /tmp/openvpn-server/<vpn>.log` (path = `status` directive in the server `.conf`, not necessarily the unit's `--status`) and `journalctl`/`/var/log/openvpn/<vpn>.log` | `CLIENT_LIST` row with a recent `Connected Since` and growing bytes |
| Packets | `sudo tcpdump -ni tun-<vpn> host <device-tunnel-ip>` (bounded, e.g. `timeout 40 … -c 200`) | Requests to `<tunnel-server-ip>:80` |
| HTTP/GVOS | `sudo grep <device-tunnel-ip> /var/log/nginx/access.log` | `web/login → replicator/connect → device/<name> → uploads/downloads`, then **small** downloads plus periodic `synchronize` |
| Application DB | Compare the device record's `updated_at` in each candidate customer DB | Updates in the intended DB |

Endpoint pattern meanings:
- A new `web/login` + `replicator/connect` every ~30–40 s means **the onboard GVOS is crash-looping**. Look at the Core, not the network.
- A repeated ~1 MB `downloads` that never shrinks means the apply never commits.
- Seeing `/gvos/replicator/reload` means a full device-DB bootstrap was served; check its size.
- A 502 burst right after a server boot means GVOS isn't up yet (see §6 ordering).

On the server, `ss -tn | grep <device-tunnel-ip>` often shows **nothing**: the Core reaches JAMS indirectly via GVOS replication over HTTP, not through a persistent JAMS socket.

## 2. Device clock → VPN TLS failure (bootstrap deadlock)

- **Symptom:** on the server, `TLS key negotiation failed`, `TLS handshake failed` and `ECONNREFUSED` to the client port, but **no** `VERIFY ERROR`. On the Core, `VERIFY ERROR: … certificate is not yet valid` and then `Restart pause, 300 second(s)`.
- **Cause seen:** after a reinstall/reset the Core RTC reverted years back. Its only NTP sources were an equipment-LAN host that doesn't answer and `<tunnel-server-ip>`, which is reachable **only through the VPN**, and the VPN needs the correct time first.
- **Check:** `date`, `timedatectl`, `hwclock -r -f /dev/rtc0|rtc1`, `chronyc -n sources` (`^?` with Reach 0 means no source), and the chrony `rtcdevice`.
- **Recovery (approved):** set UTC from a trusted clock with `sudo date -u -s '…'`, then `sudo hwclock -w -f /dev/rtc1` and `-f /dev/rtc0`. Then `sudo systemctl restart openvpn-hexagon-client@<profile>.service`. SIGUSR1 doesn't interrupt the 300 s pause.
- **Prevention:** give the Core a time source it can reach **before** the tunnel (HMCMD `ntpserver`), and make sure that server really serves valid time:
  - `ntpq -c rv` with `stratum=16` / `leap=11` means it serves nothing usable;
  - check that upstreams aren't unreachable, `minsane` isn't blocking the fallback, and `restrict` allows the Core's subnet.
  - A local-clock fallback is unsynchronized; make it a deliberate decision.
- Changing HMCMD `ntpserver` alone doesn't help while the server's ntpd is unsynchronized.

## 3. Server GVOS → wrong customer database

- **Chain:** `/etc/init.d/<server>` (`database=`, `GV_DATABASE`) → `/opt/oas/run/<server>` (symlink to `scripts/gvos`), which **regenerates** `/opt/oas/run/<server>.conf` on each start (`cat <<EOF >`, written in place, no error check) → `gv_main -c run/<server>.conf`.
- **Pitfall:** if the generated file isn't writable by the runtime user (e.g. owned by `oas`, while GVOS runs as the installing user), the GVOS log shows `cannot create /opt/oas/run/<server>.conf: Permission denied`, and GVOS **silently keeps a stale file**. Here that kept another customer's DB, so the device data went to the wrong customer while JAMS used the right one.
- **Check all agree:**
  - `config.jams server=`, init-script `database=`, `run/<server>.conf`, `/opt/oas/clients/<client>/mdm_install.conf`;
  - live `pg_stat_activity` grouped by `datname`;
  - the GVOS startup line `connecting to <db> using schema jams`.
- **Before fixing ownership:** diff the file the generator *would* write against the current one. A hand-made file may contain extras (e.g. `schema=jams`) that regeneration would drop. If the extra is needed, add it to `GV_DATABASE` in the init script first.
- **Fix pattern:** back up → put the extra in `GV_DATABASE` → `chown <runtime-user>` and `chmod 640` (it contains credentials) → restart GVOS once → confirm the file mtime is new, there's no "Permission denied", the content is as expected, and connections go to the intended DB.
- `GvSchemaMap table_map` entries `a=b`: **`a` is the real PostgreSQL table and `b` is the GVOS model name** (verify via row counts, e.g. `workers` full and `employees` empty). So `replicas_oas=replicas` means GVOS uses the `replicas_oas` table.

## 4. Moving a device to another customer database / initial sync loop

- **Symptoms:**
  - The Core GVOS restarts every ~30–40 s: `aborting graceful shutdown`, `gvos: exited with status 137`.
  - Often `Error forcing JAMS to load schema for table <t>: timeout`.
  - The Core JAMS log shows `SQL socket is disconnected`, `Uncaught exception … JAMSException`, `exited with status 134`, and jwatch "unresponsive".
  - On the display: "can't reach GVOS", "initializing adapters", "Cannot read properties of null".
- **Root cause seen:**
  - The Core's `/opt/oas/db/gvos.db` lives on persistent `/data` and **survives reinstall** (the log says `gvos.db is OK`).
  - The device kept the old customer's data. Its device ID was the same in both customer DBs, so no automatic full reload happened.
  - GVOS tried to convert the old data incrementally: thousands of conflicting row updates in one transaction, each with a JAMS notify. The 10 s watchdog kills it and everything rolls back, forever.
- **Prove it:** compare counts, max id and max `updated_at` of a large table (e.g. `boundaries`, `locations`) in the device DB against each customer DB. Use `sudo python3` with `sqlite3`, `?mode=ro`; the BusyBox `sqlite3` CLI may have a version mismatch.
- **Fix (documented bootstrap):**
  1. Check `select count(*) from uploads` on the device (unsent data) and back up `gvos.db` with its `-wal`/`-shm`.
  2. Wait for a fresh `gv_main`, then within ~1–2 s connect to the Core's GVOS prompt (`nc 127.0.0.1 4640`).
  3. Send `replicator reload`.
  4. Expect `/gvos/replicator/reload` (MB-sized) in server nginx, one GVOS restart, then small incremental cycles. Verify that local counts now match the target DB.
- **Don't:**
  - Extend the watchdog: at 120 s the Core grew past 1.2 GB RSS in `GvReplica_primary_keys` on a 1.9 GB device and became unreachable.
  - Delete only `gvos.db`: the GVOS start script restores `gvos_1.db`/`gvos_2.db`, the cleaner's automatic backups. A real reset must move all of them, but `replicator reload` is preferred.
  - Copy another device's DB, or renumber or delete customer rows.

## 5. Onboard (Core) debugging toolkit

- **Logs:**
  - `/opt/oas/logs/gvos.log*` (rotated on every restart, 10 kept; after "language is English" timestamps switch to the scope timezone);
  - `/opt/Jigsaw/Logs/jams.log*` (UTC), `/opt/Jigsaw/Logs/jwatch.log`;
  - `/var/log/messages` (openvpn).
- **Services:** `gvos.service`, `jams.service` (launchers `gvos.run`/`jams.run`), `openvpn-hexagon-client@<profile>.service`. The Core JAMS's SQL backend is the **local `gv_main` on port 1111**, so a GVOS crash crashes JAMS.
- **Live GVOS logging:** `app.log replicator,sqlite,jams,warning,error,stderr` (+ `background,run_loop` for queue issues) at the prompt. It doesn't survive a restart, so send it right after start. It's verbose; bound the capture.
- **Stalls:**
  - `ps -L -o tid,stat,pcpu,wchan,comm -p <pid>`;
  - `sudo gdb -p <pid> -batch -ex 'thread apply all bt 12'` (gdb is present on MASEP 3.6.10). One hot thread with the others in `futex` means lock contention.
  - Breakpoints on `sqlite3_prepare_v2` captured nothing here; use GVOS logging instead.
- **Version truth:** `/opt/Jigsaw/Versions/JAMS` and `JSVersionGit` in `/opt/Jigsaw/Library/Frameworks/JAMS.framework/Resources/Info-gnustep.plist`. The server's `devices.software_version` is the GVOS app label (e.g. "4.0-…"), **not** the JAMS version.
- **Installed HMCMD:** `/etc/hmcmd.conf`; `/etc/hmcmd.d/` holds the role markers.

## 6. Server checks that found real problems

- **Supervisors:** JAMSCluster `startServer/stopServer` can also run `/etc/init.d/<server>` (GVOS), `JAMSGateway` (floating IP via `ifconfig`) and the VPN unit, while those are **also** enabled systemd units or VPN `ExecStartPre` drop-ins. So a JAMS restart can take down GVOS, the floating VPN endpoint IP and the VPN. Map every owner before any stop/start.
- **Ordering:** the GVOS SysV unit's `After=postgresql.service` refers to the wrapper, not `postgresql@16-main`, so GVOS starts before the DB and recovers ~2 min later via its watchdog.
- **PostgreSQL:** `postgresql.conf` may contain `fsync = off` from the installer, masked by `postgresql.auto.conf`. Check both and report the effective value. `pg_hba` `trust` for localhost is a security finding.
- **DNS:** a wildcard search domain made OP Pro names (`ovpn-*`, `jamssql`, `oppro_backend`, `jams_peer`) resolve to a public IP on the server. Check `getent hosts` per name, per host.
- **GVOS shell** binds only to `<mgmt-ip>:4640`, so `telnet 0 4640` / localhost is refused. Version: the prompt shows `<server> <version>>`, or `app.software_version_long`. Command form is `component.method` (`objects all`, `shell.modules`).
- **Health endpoint:** `curl -H 'Host: <vhost>' http://<mgmt-ip>/gvos/object/device/self` for every vhost plus direct `:5001`.
- **Unexpected reboots:** `journalctl --list-boots`. A journal ending without shutdown messages points to a VM host power/reset event.

## 7. VPN (modern `openvpn-server-hxgn@<vpn>`) notes

- Compare the device profile with the server: `awk '/<ca>/,/<\/ca>/' <profile>.ovpn | sed '1d;$d' | openssl x509 -noout -fingerprint -sha256` against `server/ca.crt`. A correct profile plus TLS failure usually means the **clock**, not the certificate.
- The server's default `net30` topology combined with CCD `ifconfig-push <ip> <netmask>` (subnet style) gives the client `peer 255.255.255.0` and a warning. It works by accident; fix it as a planned change (`topology subnet`), never during an incident.
- OpenVPN script QA lessons (5.3 dev builds, then re-tested; behaviour differs per build, so re-test on the installed one):
  - on one build `remove-device` did not revoke or use `crl-verify`, so copied profiles kept connecting; with a real client, `remove-device`, `remove-service` and `remove` cut access on another build, while `remove-all-devices` did not;
  - a `create-device`/`create-certificate` re-run for an existing name printed "already exists" and exit 1 but had already rewritten its CCD IP;
  - `create-all-devices`/`create-all-certificates` ignores existing CCD IPs and can create duplicate IPs (two devices on one IP both connect; only one gets traffic);
  - `.ovpn` profiles are written world-readable;
  - under the caller's `umask 077`, `create` makes a VPN directory the service can't enter.
- Details of the legacy VPN, the helper's two command sets and the tests done are in [legacy-and-modern-vpn.md](./legacy-and-modern-vpn.md).
- Never test destructive VPN commands on the working VPN. Use a disposable service, port and subnet, take checksummed baselines of the protected VPN, and connect a real OpenVPN client from the server with `--dev null --ifconfig-noexec --route-noexec` to prove a profile.

## 8. HMCMD review rules

- Diff the candidate against the **installed** `/etc/hmcmd.conf`, not only against documentation.
- Keep the installed `app` identifiers. Renaming them (e.g. `app-oppro` → `jams-on-core`) may make Apps Update remove or reinstall apps.
- `vpnserver`: the real endpoint comes from the `.ovpn` `remote` plus the `hosts` mapping. A tunnel-internal `vpnserver` worked in practice, so don't change it without evidence.
- `ntpserver` must be reachable **before** the tunnel (see §2). For the display, keep `sl_ntpserver` on the equipment LAN unless it's proven otherwise.
- `posix_timezone` must be a POSIX TZ string (e.g. `<-03>3`), not a zoneinfo name.
- Check package architecture against hardware (e.g. a `core2-32` package on an x86_64 Core needs approval).

## 9. Server artifact swap lessons

- Diff the package's `Services/*` against the live ones before copying. The package can **revert local site fixes** (e.g. a JAMSCluster VPN unit change, a JAMSBroadcaster interface fix, an `OpenVPN` script). Exclude and report them instead of overwriting.
- Staging with `umask 077` and `rsync -a` propagates `0700/0600` into `/opt/Jigsaw`. Extract with the archive's permissions (`tar -p`).
- `Versions/JAMS` must keep its `rsync://…/releases` line. `JAMS.log` is a symlink rotated on every start. Verify running builds with the JAMS prompt `bundles` (port 1110).

- The `JAMSRouter update` exclusions, version-label parsing, GVOS `.deb` side effects (chrony replacing ntpsec, `needrestart` restarting JAMSCluster) and `gv_admin load` behaviour are in [masep4-core-display-update-install-ota.md](./masep4-core-display-update-install-ota.md).

## 10. Access and safety practicalities

- SSH password prompts via askpass may not reach the operator. Use a dedicated key (`ssh-keygen -f ~/.ssh/id_ed25519_<core>`) that the operator adds to the device; never retry passwords blindly (risk of lockout).
- For long privileged sessions, use temporary NOPASSWD sudo with a persistent systemd timer that removes the rule; validate with `visudo -cf`.
- Never print `wl_key`, DB passwords or `.ovpn` key material; redact with `sed` before display.
- Before changing anything on the Core: back up `gvos.db*`, config files with `cp -p`, and record the revert command.
