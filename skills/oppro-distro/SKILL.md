---
name: oppro-distro
description: Set up, run, configure and debug OpPro Distro, the Docker-based local OP Pro stack (OpPro server running GVOS and JAMS, MCT datastore, Mineops, Emoo/MASEP virtual targets such as DT666, Shell App). Use for src/run init/up/down/cleanup/info, launcher.env or distro.env settings, SETUP_ROOT, image or sqfs overrides, precooked GVOS/JAMS packages, external IPvLAN network to physical trucks, Grafana/Prometheus observability, Shell App or WebGL problems, and preparing WSL2, VirtualBox or native Ubuntu hosts with Docker and JFrog secrets. Also covers field-proven fixes: host user UID 1000 and Emoo permission errors, WSL idle shutdown, Windows access to ports and virtual targets, and gvos 401 "unable to reach gvos" from the trusted subnet. Also covers connecting a real physical device (Core/DT) to the Distro, including why IPvLAN fails on WSL2 mirrored networking, the port-forwarder workaround, a no-VPN hmcmd.conf, and resetting a device's stale local gvos.db when GVOS restarts in a loop.
---

# OpPro Distro

Docs: https://developer.hexagonmining.com/docs/oppro-distro/ (Hexagon internal, Microsoft SSO and MFA).
Repo: https://sources.hexagonmining.com/projects/JS/repos/oppro-distro/
This is a snapshot of the docs from Dec 2026. Image tags and URLs change, so for exact values read the user's own `distro.env` and `launcher.env` and run `src/run info`.

## What it is

A **Distro Launcher** creates and launches a **Solution Setup** on a host (WSL2, a VM or native Linux):
- **Setup data:** configuration, data and logs under `SETUP_ROOT`.
- **Infra components:** MCT datastore (Postgres 14 plus the hexagon-psqlprocs extension) and docker-hoster.
- **App server components:** the OpPro Server image runs both the **GVOS** (`gvserver`) and **JAMS** (`jamshost`) containers, plus **Mineops** (oppro-manager).
- **Virtual equipment:** **Emoo** emulates MASEP virtual targets (Docker containers equal to a physical Core unit). These run Onboard Shell App, the OpPro plugin and the JAMS/GVOS onboard sqfs apps. DT666 is the default truck.
- **Monitoring and testing:** Prometheus, Grafana, node-exporter, cAdvisor, blackbox-exporter, and the automated-testing container.
- **Physical equipment** can also reach the app servers through the external IPvLAN network.

Use case: software-in-the-loop testing for S&S techs, QA and developers, without hardware.

## Standard workflow

1. Prepare the host (see "Host preparation").
2. Install the launcher:
   - Open JFrog `https://hexagonna.jfrog.io/artifactory/minop-opprodistro-generic-staging/`, pick a version folder and the `oppro-distro-launcher-prod-<ver>+<timestamp>.bamboo.<sha>.tar.gz` online launcher.
   - Copy its **File URL**, then run:
   ```bash
   export ARTIFACT_URL="<File URL>"
   sudo mkdir -p ~/oppro-distro && sudo chown -R $USER:$USER ~/oppro-distro
   wget -P ~/oppro-distro "$ARTIFACT_URL"
   cd ~/oppro-distro && tar -xzf oppro-distro-launcher* && rm oppro-distro-launcher*
   cat ~/oppro-distro/buildinfo.env        # installed version and build info
   ```
3. From `~/oppro-distro`, run `src/run init`. This uses the `default` template; the Quickstart requires it.
4. Run `src/run up`.
5. Validate:
   - Start Chrome with `google-chrome --ignore-gpu-blocklist --enable-webgl-draft-extensions`.
   - Open `http://dt666:3000`. It redirects to `/login`, and the Shell App main view is at `/opproduction`.
   - Enter Operator ID `1234` (or `9999` if that fails) and press **return**.
   - Press **PRÓXIMO** on "Pre inicio", then again on "Horometro".
   - The map should show DT666 moving, with a "DT666 - HEXAGON MINING" header, loads, material, destination and speed.
6. Stop with `src/run down`.

Name resolution: the Shell App is at the **virtual target's hostname** (`dt666:3000`). Host port 3000 is published by **Grafana** when observability is on. The Quickstart's "localhost:3000" for the Shell App is misleading, so use `dt666:3000`. Hostnames are probably provided by docker-hoster (`ENABLE_HOSTER=true`). That is an inference, not stated in the docs, so if `dt666` doesn't resolve, check that hoster is enabled and running.

## `src/run` CLI

| Command / option | Meaning |
|---|---|
| `init [-t\|--template TEMPLATE]` | Initialize a setup under the root (default template if omitted) |
| `up` | Start the solution. With `--dry-run` it only pulls images |
| `down` | Stop the solution |
| `cleanup` | Delete the contents of config, data and logs. `--purge` also removes cache artifacts |
| `info` | Show OpPro Distro paths. Run this first when debugging. Absent in at least one feature branch (usage then lists only init, cleanup, up, down), so check `src/run --help` |
| `help` / `--help` | Help. `src/run help` lists the overridable variable names |
| `-o, --override VAR=value ...` | Runtime override of images, installers or packages (several allowed) |
| `--root ROOT` | Setup root (absolute path) |
| `--save-images DIR` | Save docker images to DIR |
| `-f, --force` | Skip confirmations (valid with every operation) |

`cleanup` (especially with `--purge --force`) deletes the user's setup data. Confirm with the user before running it.

`init` also runs a forced cleanup first: it wipes `config`, `data` and `logs` under the setup root (including the database) and recreates them from the template. Without `-f` it asks for confirmation when the root is not empty. `-f` only skips that question, so do not add it for convenience, and let the user run `init` themselves when data may matter.

## Setup root

- Layout: `$SETUP_ROOT/config/` (holds `oppro-distro/launcher.env` and `distro.env`), `$SETUP_ROOT/data/` and `$SETUP_ROOT/logs/`.
- With neither `SETUP_ROOT` nor `--root`, the setup runs in production mode at `~/.oppro-distro-setup`. Development mode uses `./oppro-distro-setup`. VS Code launches typically use the repo-relative `.oppro-distro-setup`.
- `--root` overrides `SETUP_ROOT`. Paths must be absolute. `SETUP_ROOT` does **not** persist across terminals or VS Code restarts.
- A common cause of "my config change did nothing" is running `up` against a different root than the one you edited. Check with `src/run info`.
- The cache is in `/var/cache/oppro-distro`. Downloaded GVOS and JAMS packages live there, and `cleanup --purge` clears it.

## launcher.env (behavior), with template defaults

```ini
SETUP_NAME=oppro-distro
ENABLE_HOSTER=true
ENABLE_MCT_DATASTORE=true
ENABLE_OBSERVABILITY=false          # true -> Grafana on localhost:3000
ENABLE_JAMS_SERVER=true
ENABLE_GVOS_SERVER=true
ENABLE_MINEOPS=true
ENABLE_OPPRO_PRECOOKED=true         # default ON: up builds a precooked OpPro server image from GVOS/JAMS packages
ENABLE_AUTOMATED_TESTING=true
ENABLE_EMOO=true
DOCKER_NETWORK_NAME=oppro-distro_network
ENABLE_EXTERNAL_NETWORK=false
EXTERNAL_NETWORK_NAME=oppro-distro_external_network
EXTERNAL_NETWORK_PARENT=
EXTERNAL_NETWORK_SUBNET=
EXTERNAL_NETWORK_GATEWAY=
GVOS_EXTERNAL_IP_ADDRESS=
JAMS_EXTERNAL_IP_ADDRESS=
EXTERNAL_NETWORK_IP_RANGE=
```

## distro.env (versions), with the Dec 2026 snapshot

- `*_IMAGE` is a Docker image. `*_INSTALLER` is a `.sqfs` installed on a virtual target. `*_PACKAGE` is a server package for the precooked image.
- `OPPRO_SERVER_IMAGE=…/minauto-oppro-server-container/oppro-server:4.0.000-105-rc4`. `JAMS_SERVER_IMAGE` and `GVOS_SERVER_IMAGE` default to `${OPPRO_SERVER_IMAGE}`, so overriding the OpPro server image changes both.
- `VIRTUAL_TARGET_IMAGE=…/ep-masep-docker/masep-hybrid-2.26:2.0.0`, `EMOO_IMAGE=…/emoo/emoo-production:0.12.0`
- `MCT_DATASTORE_IMAGE=…/mct-datastore-production:2.1.0-rc1`, `PSQLPROCS_EXTENSION=…hexagon-psqlprocs-postgresql-14_1.1.0_amd64.deb`
- `MINEOPS_IMAGE=…/oppro-manager-production:1.1.1`, `AUTOMATED_TESTING_IMAGE=…/automated-testing-production:1.1.2`
- `DOCKER_HOSTER_IMAGE` (the reference page wrongly calls it `DOCKER_HOSTER`), plus `PROMETHEUS_IMAGE`, `NODE_EXPORTER_IMAGE`, `CADVISOR_IMAGE`, `GRAFANA_IMAGE` and `BLACKBOX_EXPORTER_IMAGE`.
- Installers:
  - `ONBOARD_SHELL_APP_INSTALLER`: Onboard Shell App 3.2.0
  - `OPPRO_PLUGIN_INSTALLER`: OSA OpPro plugin 5.1.0
  - `JAMS_INSTALLER`: `app-oppro-x86-4.0-009…sqfs`
  - `GVOS_INSTALLER`: `app-oas-x86-6.2-43…sqfs`
- Packages: `JAMS_PACKAGE` is OpPro 4.0 build 005 `x86_64-linux.tar.bz2`. `GVOS_PACKAGE` is `gvos-6.2-48.tar.gz`.
- The reference page doesn't describe these, but they are present in the file: `SECONDARY_VIRTUAL_TARGET_IMAGE=…/masep-x900:3.4.11-…`, `SECONDARY_ONBOARD_SHELL_APP_INSTALLER` and `SAMPLE_PLUGIN_INSTALLER`. They suggest a second virtual target on the MASEP 3.x/x900 platform.

## Common tasks

**Override an image** (runtime only, templates untouched):
- Run `src/run help` for the variable names.
- Then `src/run up -o OPPRO_SERVER_IMAGE=<registry/image:tag>`.

**Override an onboard app (sqfs):**
- Copy the file to `$SETUP_ROOT/data/emoo/sqfs-overrides/`.
- Reference it by the **in-container** path: `src/run up -o ONBOARD_SHELL_APP_INSTALLER=/var/hexagon/emoo/sqfs-overrides/<file>.sqfs`.

**Precooked GVOS and JAMS** (`ENABLE_OPPRO_PRECOOKED=true`, the default):
- `up` checks `/var/cache/oppro-distro` and downloads `GVOS_PACKAGE` and `JAMS_PACKAGE` from JFrog if they're missing. It then builds the server image used by the gvserver and jamshost containers.
- For local packages: `src/run up -o GVOS_PACKAGE=./gvos.tar.gz JAMS_PACKAGE=./jams.tar.bz2`. Relative paths or `$PWD/…` both work.

**Observability:**
- Set `ENABLE_OBSERVABILITY=true` before `up`.
- Grafana is at `localhost:3000` and Prometheus at `localhost:9090`.

**External network (IPvLAN to the physical truck network).** Configure this before the first `up`:
- Run `ip route` and read the values. Example from the docs: `default via 172.20.16.1 dev eth0` and `172.20.16.0/20 dev eth0 … src 172.20.28.69`.
  - `EXTERNAL_NETWORK_PARENT`: the `dev` adapter, for example `eth0`. On a VM this is probably the bridged adapter, eth2 in the docs' layout (an inference).
  - `EXTERNAL_NETWORK_SUBNET`: the CIDR, for example `172.20.16.0/20`.
  - `EXTERNAL_NETWORK_GATEWAY`: the default gateway, for example `172.20.16.1`.
  - The IP addresses must be unused, inside the subnet, and different from the host's own `src` IP (for example 172.20.28.69).
- Set `ENABLE_EXTERNAL_NETWORK=true`.
- **Doc conflict:** the how-to page names one variable `EXTERNAL_NETWORK_IP_ADDRESS` ("for the MMS container"). The actual `launcher.env` template instead has `GVOS_EXTERNAL_IP_ADDRESS`, `JAMS_EXTERNAL_IP_ADDRESS` and `EXTERNAL_NETWORK_IP_RANGE`. Follow the variables present in the user's own `launcher.env`.
- **WSL2 `networkingMode=mirrored`: this does not work for LAN devices.** The container IPs never become visible on the LAN (the device's ARP stays `INCOMPLETE`). See "Connecting a real device" in the field lessons for what to do instead. A VM with a real bridged adapter (the docs' eth2 layout) is the case this feature was designed for, but that was not tested here.
- **Pool size.** Emoo also attaches every virtual target (DT666, DT637, TRK001, ES025) and `automated-testing` to the external network, and they take addresses from `EXTERNAL_NETWORK_IP_RANGE` (it defaults to the whole subnet). Static `GVOS_`/`JAMS_EXTERNAL_IP_ADDRESS` need not be inside the range. Keep the range to a small block of unused addresses that still holds at least 6 usable ones (a `/29`), because a `/31` left no usable address and `automated-testing` failed with "no available IPv4 addresses". Use `ping` and `arp -a` from Windows to confirm the block is unused.
- **Changing the range:** `src/run down` does not remove `oppro-distro_external_network` while the virtual targets are still attached. Remove the targets first (`docker rm -f oppro-distro_<farm>-<TARGET>`, Emoo recreates them on `up`), then `docker network rm oppro-distro_external_network`.
- The Windows host and the distro itself cannot reach IPvLAN addresses (a normal IPvLAN limit). Only other machines on the LAN can, and containers on the same parent.

## Services and ports

| Service | Container | Ports |
|---|---|---|
| Grafana | grafana | 3000 (published) |
| Prometheus | prometheus | 9090 (published) |
| Node Exporter / cAdvisor / Blackbox | node-exporter / cadvisor / blackbox_exporter | 9100 / 9110 / 9115 (published) |
| Mineops | mineops-prodcontainer | 6080 (published) |
| MCT Datastore (Postgres) | mct-datastore-production | 5432 (internal) |
| GVOS Server | gvserver | 4640 TCP shell, 5001 HTTP web, 80 HTTP (internal) |
| JAMS Server | jamshost | 1110 TCP shell, 1111 TCP proto sql (internal) |
| Emoo / virtual targets | emoo-production, e.g. dt666 | Shell App on 3000 at the target hostname |

## Debugging checklist

The docs only cover the WebGL fix and the logs location. The rest of this list is general Docker practice applied to this stack.

1. Run `src/run info` to confirm which root is in use, then inspect `$SETUP_ROOT/config/oppro-distro/*.env`.
2. Check logs in `$SETUP_ROOT/logs/` (from a terminal `~/.oppro-distro-setup/logs/`, from VS Code `.oppro-distro-setup/logs/`).
3. Run `docker ps -a` and `docker logs <container>` using the container names above. `docker network ls` should show `oppro-distro_network` and, if enabled, `oppro-distro_external_network`.
4. Image pull or download failures (401/403 from `hexagonna.jfrog.io`):
   - Re-check `docker login hexagonna.jfrog.io` and `~/.netrc`, which `wget` and package downloads use.
   - Try `src/run up --dry-run` to test pulls only.
5. `permission denied` on the docker socket: the user is not yet in the `docker` group. Reboot, or log out and back in.
6. Shell App blank or 3D errors:
   - Relaunch Chrome with `--ignore-gpu-blocklist --enable-webgl-draft-extensions`.
   - On VirtualBox, enable 3D acceleration and set video memory to at least half of the maximum.
7. `dt666` doesn't resolve, or `localhost:3000` shows Grafana: use the target hostname and check docker-hoster (see "Name resolution").
8. Stale GVOS or JAMS packages: `src/run cleanup --purge` (confirm first) or override with `-o GVOS_PACKAGE=… JAMS_PACKAGE=…`.
9. Faults inside OP Pro, GVOS, JAMS or MASEP themselves (beyond the Distro setup): also load the `oppro-server-ops` skill from the same repository, and use both together.
10. No virtual target containers, or the Shell App never appears: see "Field lessons" (UID 1000, Emoo logs, WSL idle shutdown, gvos 401).

## Field lessons (WSL2 setups, Dec 2026)

Verified on a real WSL2 host unless marked as inference. The repo also has a `.devcontainer/` folder, which the docs snapshot above does not mention.

**Host user must be UID/GID 1000**
- `src/run` hardcodes `DEFAULT_CONTAINER_UID_GID="1000:1000"`. `init` chowns config, data and logs to it, and the containers (Emoo included) run as UID 1000.
- Emoo bind-mounts the host's `~/.docker/config.json` (mode 600) and `~/.netrc`. If the host user is not UID 1000, Emoo cannot read the file. `logs/emoo/server/emoo-setup.log` then shows `UnauthorizedAccessException ... /home/hexagon/.docker/config.json`, and no target container (label `farm-id`) is ever created.
- This happens when a custom rootfs already has another user at UID 1000 (for example `ubuntu`), which pushes `hexagon` to 1002. A clean official Ubuntu image avoids it. Check with `id hexagon`.
- Fix used on an existing distro (back up `/etc/passwd`, `group`, `shadow` and `gshadow` first):
  1. `src/run down`, then `wsl --terminate <distro>` so no user processes remain.
  2. As root (`wsl -d <distro> -u root`): `groupmod -g 1100 <group-holding-1000>`, `usermod -u 1100 <old-user>`, `groupmod -g 1000 hexagon`, `usermod -u 1000 hexagon`.
  3. `find /home/hexagon -xdev -gid <old-gid> -exec chgrp -h 1000 {} +` and `chown -R 1000:1000 /var/cache/oppro-distro`.
  4. Restart the distro and run `src/run up`. Files in the setup root already owned by 1000 become `hexagon`'s automatically.
- Narrower workaround, not the documented layout: `setfacl -m u:1000:r ~/.docker/config.json`.

**WSL stops idle distros**
- WSL shuts a distro down when no `wsl` session is attached, even with containers running. Containers get SIGTERM then are killed, and the daemon restarts on the next call. Symptoms: ports answer only while a command is running, `docker ps` hangs right after a restart, Emoo restarts its large image download every time.
- Evidence: `journalctl -u docker` shows repeated "Starting up" with different dockerd PIDs.
- Workaround that changes no config: keep a session open, for example `wsl -d <distro> -- sleep infinity` in the background. An open Chrome window also holds one. A permanent option is an idle-timeout setting in `%USERPROFILE%\.wslconfig`, which was not tested here.

**Reaching things from Windows (`networkingMode=mirrored`)**
- Published ports (Mineops 6080, automated-testing 6081, JAMS 1110-1111) are reachable at `http://127.0.0.1:<port>`. `localhost` can fail from Windows because it resolves to `::1` first and Docker publishes IPv4 only.
- Virtual targets (DT666 and others) publish no ports. They exist only on the Docker bridge (172.x), and their hostnames come from docker-hoster in the distro's `/etc/hosts`, so Windows cannot reach them.
- Open the Shell App with a browser inside the distro through WSLg (`DISPLAY=:0`). Install Chrome with the commands above, then `wsl -d <distro> -u hexagon -- google-chrome --ignore-gpu-blocklist --enable-webgl-draft-extensions http://dt666:3000`. A small proxy container publishing `dt666:3000` to the host is a possible alternative that was not tried.

**Emoo creates the virtual targets**
- Targets are not compose services. `emoo-production` runs `emoo setup` for each farm under `$SETUP_ROOT/config/emoo/<farm>/emoo-farm.json`. In the default template: `primary` has DT666 and DT637, `secondary` has TRK001, `jspanel` has ES025.
- Containers are named `oppro-distro_<farm>-<TARGET>` with the label `farm-id`. `src/run down` removes leftovers attached to the network.
- The first run pulls the target image from JFrog (a layer of about 478 MB took roughly 20 minutes here) and extracts the sqfs installers. Follow `$SETUP_ROOT/logs/emoo/server/emoo-setup.log`. Targets appear only after this finishes.
- Starting the distro also brings its existing containers back up.

**init, up and the database**
- The default template's `init.sh` downloads `mct-datastore_5_0.tar.gz` from `minop-oppro-generic-archive/database/test_setup_5_0/mct-datastore/` and extracts it into `data/mct-datastore`, only when that folder is empty. The database is `jmineops_bvc`, set in `config/oppro/gvos-server.conf` and `jams-server.conf`. No separate dump is needed. `src/db/loaddb` is only for loading your own dump.
- With `ENABLE_OPPRO_PRECOOKED=true`, `src/run up --dry-run` builds the server image locally, then `docker compose pull` fails for every service with "pull access denied for oppro_server_<hash>". The message suggests a login problem but is not one, because that image only exists locally. Plain `up` works.
- When `up` is piped through `tail`, the reported exit code is `tail`'s.
- Versions differ per branch. One feature branch pointed `distro.env` at OpPro 5.2 installers (GVOS 8.0-13, JAMS 5.2.x) and Emoo 0.11.1 while still using the 4.0 server image, so read `src/distro.env` of the checked-out branch before assuming the 4.0 stack.

**Shell App says it cannot reach gvos (targets get 401)**
- Symptoms: the target's `/data/oas/logs/gvos.log` shows `device <TARGET> does not exist in gvos`, and the `gvserver` nginx log (`/var/log/nginx/access.log`) repeats `GET /gvos/web/login 401` from the target IPs. Network reachability is fine.
- Cause found: the test database has a row in `configurations` (component `web`, property `trusted`, id 2871 in this fixture) with `mobile=localhost,mobile=172.21.0.1/24`. GvWeb trusts only that network. Docker had created `oppro-distro_network` as `172.18.0.0/16`, so the targets were rejected. `mobile` is an internal GVOS identity, not a database user. The repo's compose gives the internal network no fixed subnet (only the external IPvLAN has `ipam`). That the maintainers intended any particular fix is unknown.
- Find it: `docker exec -e PGPASSWORD=jigsaw mct-datastore-production pg_dump -h localhost -U developer -a jmineops_bvc | grep trusted`.
- Fix applied: `UPDATE configurations SET value='mobile=localhost,mobile=<gateway>/<prefix>' WHERE id=2871 AND property='trusted'` through `psql -h localhost -U developer -d jmineops_bvc` in `mct-datastore-production`, then `docker restart gvserver`. Get the subnet with `docker network inspect oppro-distro_network`. Afterwards nginx showed `replicator/connect|uploads|downloads|synchronize` returning 200.
- Caveats: `init` restores the original database, so the fix must be repeated. A recreated network may get another subnet. After the change the server log shows `trusted=mobile=localhost` only, which is unexplained. Pinning the subnet through Docker `default-address-pools` or the compose file was not tried.

**Connecting a real device (Core/DT) to the Distro, no VPN (WSL2 mirrored)**

Verified end to end with one MASEP 3.6.10 Core (app-gvos 8.0-13). The device joined the host's LAN over Wi-Fi and synced with the Distro server. Treat the details as a worked example, not as the only way.

1. **Do not rely on IPvLAN here.** On WSL2 mirrored networking the device could ping the router and the Windows host but not the container addresses (ARP `INCOMPLETE`). Serve the ports on the **Windows host IP** instead.
2. **Forward the ports from the distro.** Only these three are needed. In the stack, `gvserver` listens on `0.0.0.0:80` (nginx, `/gvos`), while its 4640, 5001 and 4680 listen only on the external IP. `jamshost` listens on `0.0.0.0:1110` and `0.0.0.0:1111`. A tiny asyncio forwarder as a systemd service worked and does not touch the iptables rules that Docker manages. No `socat` was installed, and no Windows firewall rule was needed here (verify from the device: `timeout 4 bash -c 'echo > /dev/tcp/<windows-ip>/80'`).
   - `/usr/local/sbin/oppro-forward.py` (listens on 80, 1110, 1111, resolves the container IPs on `oppro-distro_network` every 10 s so a stack recreate is harmless, and logs every OPEN/CLOSE with byte counts to the journal):
     ```python
     import asyncio, subprocess, time
     NET = "oppro-distro_network"
     MAP = {80: "gvserver", 1110: "jamshost", 1111: "jamshost"}
     _cache = {}
     def ip_of(name):
         ts, ip = _cache.get(name, (0, None))
         if ip and time.time() - ts < 10: return ip
         out = subprocess.run(["docker","inspect","-f","{{(index .NetworkSettings.Networks \"%s\").IPAddress}}" % NET, name],
                              capture_output=True, text=True).stdout.strip()
         if out: _cache[name] = (time.time(), out); return out
         return ip
     async def pipe(r, w, tag, stats):
         try:
             while True:
                 b = await r.read(65536)
                 if not b: break
                 stats[tag] = stats.get(tag, 0) + len(b); w.write(b); await w.drain()
         except Exception as e: stats["err_" + tag] = repr(e)
         finally:
             try: w.close()
             except Exception: pass
     def handler(port, name):
         async def h(cr, cw):
             peer = cw.get_extra_info("peername"); t0 = time.time()
             ip = await asyncio.get_event_loop().run_in_executor(None, ip_of, name)
             if not ip: print(f"OPEN {peer} {name}:{port} no-ip", flush=True); cw.close(); return
             try: ur, uw = await asyncio.wait_for(asyncio.open_connection(ip, port), 5)
             except Exception as e: print(f"OPEN {peer} {ip}:{port} CONNECT-FAIL {e!r}", flush=True); cw.close(); return
             print(f"OPEN {peer} -> {ip}:{port}", flush=True); stats = {}
             await asyncio.gather(pipe(cr, uw, "c2s", stats), pipe(ur, cw, "s2c", stats))
             print(f"CLOSE {peer} -> {ip}:{port} after {time.time()-t0:.1f}s {stats}", flush=True)
         return h
     async def main():
         srv = [await asyncio.start_server(handler(p, n), "0.0.0.0", p) for p, n in MAP.items()]
         await asyncio.gather(*(s.serve_forever() for s in srv))
     asyncio.run(main())
     ```
   - `/etc/systemd/system/oppro-forward.service`: `After=docker.service`, `ExecStart=/usr/bin/python3 /usr/local/sbin/oppro-forward.py`, `Restart=always`, `WantedBy=multi-user.target`. Then `systemctl daemon-reload && systemctl enable --now oppro-forward`. Check with `journalctl -u oppro-forward`.
   - Ports 80, 1110 and 1111 must be free on both WSL and Windows (`ss -ltn` in the distro; a refused connection to `<windows-ip>:80` from another machine means Windows has nothing there). The distro still has to stay alive (see "WSL stops idle distros"), or the forwarder dies with it.
   - Side effect: the server sees the device as the Docker gateway (`172.18.0.1`), which the `trusted` subnet fix above already covers. Do not look for the device IP in nginx.
3. **hmcmd.conf without VPN** (MASEP 3.x/5.x format; keep the device's own file format, here LF only and no BOM, because a reserialized copy with BOM and CRLF was rejected by the device):
   - `appserver`, `app_manager_server`, and the `hosts` entries `gvserver`, `jamshost` and `jamssql` all point to the Windows host IP. The device resolves **names**, not one IP: `http://gvserver/gvos` (GVOS), `rsync://jamshost/releases` and `jamssql://jamssql:1111/jmineops` (JAMS). Without the `hosts` entries, the legacy mapping sends all three names to `appserver`.
   - **Keep `ip_address` with the device's own LAN address.** The Confluence parameter page says it is only used by the `wifi_mesh` role, but the installed `/etc/hmcmd.sh` then has `IP_ADDRESS=""` and `/etc/hosts.d/001-hmcmd-hosts` contains only the line "MACHINE or IP_ADDRESS is empty. Is /etc/hmcmd.sh created and filled?", so none of the `hosts` map is applied. Removing it was a mistake.
   - Remove the `vpn_client` component, the `ovpn-*` host and the top-level `vpn_*` fields of an older VPN setup. A fixed Wi-Fi address needs `wl_ipaddr`, `wl_netmask` and `wl_gateway` all set. `ntpserver` must be a time source the device can reach (not verified on this setup: the device's `chronyc tracking` showed reference 0).
   - Verify on the device after installing: `getent hosts gvserver jamshost jamssql`, `cat /etc/hosts.d/001-hmcmd-hosts`, `grep -E '^(IP_ADDRESS|SQLHOST|APP_MANAGER_SERVER)=' /etc/hmcmd.sh`. Do not print `/etc/hmcmd.sh` or `hmcmd.conf` unfiltered: they contain the Wi-Fi key (`WL_WPAPSK`, `wl_key`).
4. **If the device's GVOS restarts every ~40 s and the UI stays loading.** Log pattern in the device's `/data/oas/logs/gvos.log`: `error 'SQL logic error' in: update devices as r set ... name='APP-MDM-CLIENT'` (device id 819), then `Error forcing JAMS to load schema for table devices: timeout`, then `gvos: exited with status 137`. The device JAMS then logs `request timeout` and `SQL socket is disconnected`. Those JAMS errors come from the device's own GVOS: `sqlhost` is `127.0.0.1` on the Core, so the server's JAMS ports 1110/1111 see no device connection at all.
   - Cause: a `/data/oas/db/gvos.db` (about 16 MB) left from an earlier server. A virtual target and a clean device show 0 such errors. Not proven beyond that the reset fixed it.
   - Fix used (needs `sudo`, which the `hexagon` user had without a password on this device): `sudo systemctl stop jams.service gvos.service`, copy `gvos.db`, `gvos.db-wal`, `gvos.db-shm` to `/data/oas/db-backup-<date>` and compare the SHA-256, remove the three files from `/data/oas/db/`, then `sudo systemctl start gvos.service jams.service`. Afterwards: 1 GVOS start, 0 SQL errors, `replicator/synchronize` from the device every 5 s in the server nginx log, and the device DB filled back to about 13 MB. Undo by stopping both services and copying the three files back.
5. **Device-side map.** A Core has two parts: the Core (the `slave` apps `app-oppro` and `app-gvos`, JAMS and GVOS, `/opt/Jigsaw` and `/opt/oas`) and the Display (`master`, the Shell App and OSA plugins, no `/opt/Jigsaw`). If `/opt/Jigsaw` is missing, you are on the Display (the Core is `192.168.200.45` from there). `/opt/Jigsaw/Services/jams` on the Core is only a launcher script: it rewrites `/tmp/config.jams` (`[host <name>]` plus the `[replicator remote=jamssql://jamssql:1111/jmineops; local=sqlite...]` line) on every start, so edits to `/tmp/config.jams` do not persist. The server's `jamshost` has no such file; its config is `/opt/Jigsaw/Services/config.jams` (owned by root, regenerated by `up`).
6. **Working with the device over SSH from Windows.** Use a dedicated key (`ssh-keygen -t ed25519 -f ~/.ssh/id_ed25519_<core> -N ""`) and have the operator append the public key to the device's `~/.ssh/authorized_keys`; do not try passwords. Remove that line afterwards. Piping a script from PowerShell 5.1 to `ssh ... 'bash -s'` prepends a UTF-8 BOM (put a harmless `:` line first) and CRLF (strip `` `r``). Do not use `tr -d "\r"` in the remote command: the remote shell passes `r`, which deletes every letter `r`. Use `-o BatchMode=yes -o IdentitiesOnly=yes -i <key>`.
7. **Not covered / not verified:** device software update through `rsync://jamshost/releases` (nothing listens on 873 in the Distro), a protosimulator for JAMS (no bundle or file with that name exists in the 4.0.000-105 JAMS release or on the device; installed protocol bundles are `JProtoHub`, `JProtoOMS`, `JProtoPSWD`), and whether the UI finished loading (the user reported it working).

**Handy places**
- `gvserver`: `/opt/oas/logs/gvserver.log`, `/opt/oas/run/gvserver.conf`, nginx logs in `/var/log/nginx`.
- Target: `/data/oas/logs/gvos.log`, `/opt/onboard-shell-app/logs/bff.log`. Check `gvos.service`, `jams.service` and `shell-app-bff.service` with `docker exec <target> systemctl status ...`.
- Run `wsl` commands that use Linux paths from PowerShell. Git Bash rewrites `/mnt/c/...` to `C:/Program Files/Git/...`. Put multi-line commands in a script file, because `hexagon` may need a password for `sudo` and `wsl -u root` avoids that.

## Host preparation

Choose WSL2, a VirtualBox VM or native Ubuntu. Every path finishes with **Docker and secrets** and then **Bitbucket SSH**.

**Ubuntu version conflict in the docs:** the VM and native guides say Ubuntu 20.04, but the Docker guide requires 22.04 or later, and its pinned packages are `~ubuntu.24.04~noble` builds. The VM screenshots also show an "Ubuntu 24.04" VM. Recommend **Ubuntu 24.04** unless the user has a reason to use another version.

**WSL2** (admin PowerShell):
- Turn on these Windows features, then reboot: **Hyper-V**, **Virtual Machine Platform**, **Windows Hypervisor Platform** and **Windows Subsystem for Linux**.
- `wsl.exe --update`
- `wsl --set-default-version 2`
- `wsl --install -d Ubuntu-24.04`. The docs use the username `hexagon` and password `hexagon`.
  - To choose the name and disk location (WSL 2.4.4+, tested on 2.6.1): `wsl --install -d Ubuntu-24.04 --name <name> --location <dir> --no-launch`. Keep names free of dots (use `distro40`, not `distro4.0`).
  - Create `hexagon` as the first normal user so its UID/GID is **1000**. See "Field lessons" below for why this is required.
  - A PowerShell function (not an alias) in `$PROFILE` can open the distro, for example `function distro40 { wsl -d distro40 @args }`. PowerShell reads names such as `4` or `40d` as numbers and never tab-completes them, so the name must start with a letter.
- Open it with `wsl -d Ubuntu` (or `-d Ubuntu-24.04`).
- Add this to `/etc/wsl.conf`:
  ```ini
  [boot]
  systemd=true
  ```
- Then `exit`, `wsl --shutdown`, and start WSL again.

**VirtualBox VM:**
- Use the ISO from the docs: `ubuntu-20.04.6-desktop-amd64.iso` (but see the version note above).
- Unattended install: user and password `hexagon`, hostname set to the VM name, Install Guest Additions ticked.
- At least 6 CPUs, 16 GB RAM, and a dynamically allocated disk of at least 100 GB.
- After the install, stop the VM and set the network adapters:
  - Adapter 1: NAT (eth0, internet).
  - Adapter 2: Host-only (eth1, host to VM).
  - Adapter 3: Bridged (eth2, external network).
- Display: video memory at least half of the maximum, with 3D acceleration on.
- To add sudo: `su -`, `usermod -aG sudo hexagon`, `groups hexagon` (should list sudo), `exit`. Then power-cycle from the VirtualBox UI, because the user has no sudo until after the reboot.
- Set Devices > Shared Clipboard > Bidirectional.

**Native Ubuntu:**
- Interactive installer with the defaults, wired connection, skip the installer update.
- Choose "Erase disk and install Ubuntu".
- Username and password `hexagon`.

**Docker and secrets:**
```bash
for pkg in docker.io docker-doc docker-compose podman-docker containerd runc; do sudo apt-get remove -y $pkg; done
sudo apt-get update && sudo apt-get install -y ca-certificates curl gnupg
sudo install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg
sudo chmod a+r /etc/apt/keyrings/docker.gpg
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo $VERSION_CODENAME) stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null
sudo apt-get update
sudo apt-get install -y docker-ce=5:28.1.1-1~ubuntu.24.04~noble docker-ce-cli=5:28.1.1-1~ubuntu.24.04~noble \
  containerd.io=1.7.27-1 docker-buildx-plugin=0.23.0-1~ubuntu.24.04~noble docker-compose-plugin=2.35.1-1~ubuntu.24.04~noble
sudo apt-mark hold docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo groupadd docker; sudo usermod -aG docker $USER
sudo reboot
```

Secrets: the user copies their Artifactory API key from JFrog and runs:
```bash
docker login -u "$YOUREMAIL" -p "$ARTIFACTORY_API_KEY" hexagonna.jfrog.io
echo "machine hexagonna.jfrog.io login $YOUREMAIL password $ARTIFACTORY_API_KEY" > ~/.netrc
```
Then `sudo apt install acl -y`.

Never ask for, type, print or store the user's API key. Give them the commands and let them run them.

**Bitbucket SSH:**
- `mkdir -p ~/.ssh && cd ~/.ssh && ssh-keygen -C "<their email>"`
- Add the contents of `~/.ssh/id_rsa.pub` at https://sources.hexagonmining.com/plugins/servlet/ssh/account/keys/add

**VS Code** (the recommended editor for Distro and the automated tests):
- Download the `.deb` from https://code.visualstudio.com/Download.
- `cd ~/Downloads && sudo apt-get install ./code_*.deb`

**Chrome** (for validation):
```bash
sudo apt update
wget -O- https://dl.google.com/linux/linux_signing_key.pub | gpg --dearmor | sudo tee /etc/apt/keyrings/google-chrome.gpg > /dev/null
echo "deb [arch=amd64 signed-by=/etc/apt/keyrings/google-chrome.gpg] http://dl.google.com/linux/chrome/deb/ stable main" | sudo tee /etc/apt/sources.list.d/google-chrome.list
sudo apt update && sudo apt install google-chrome-stable
```

## Contributing

- Set up the host as above.
- Clone with `git clone ssh://git@ssh.sources.hexagonmining.com/js/oppro-distro.git`.
- Build an online launcher with `dev/pack.sh`.

## Glossary

- **MASEP:** Multiple Application Supported Embedded Platform. A shared onboard platform for Hexagon Mining apps (Confluence: CC "2. MASEP Platform").
- **Virtual target:** a Docker container emulating a physical Core unit running MASEP.
- **Emoo:** the Linux app that emulates MASEP virtual targets.
- **GVOS:** formerly Guardvant Object Server. It replicates ORM data objects between server and clients.
- **JAMS:** not defined in the docs. Here it is the server component (`jamshost`) and the OpPro onboard app (`app-oppro-x86` sqfs).
- **OP Pro:** fleet management system: data collector, database and real-time mine-operation solver.
- **MCT:** Mining Core Technologies, the tools supporting services built on the Matrix SDK.
- **Setup template:** an environment definition used by `init` (`default`).
- **Setup root:** the folder holding a setup's config, data and logs.
- **SIL:** Software-in-the-Loop.
