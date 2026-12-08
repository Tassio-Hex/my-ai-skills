---
name: oppro-distro
description: Set up, run, configure and debug OpPro Distro, the Docker-based local OP Pro stack (OpPro server running GVOS and JAMS, MCT datastore, Mineops, Emoo/MASEP virtual targets such as DT666, Shell App). Use for src/run init/up/down/cleanup/info, launcher.env or distro.env settings, SETUP_ROOT, image or sqfs overrides, precooked GVOS/JAMS packages, external IPvLAN network to physical trucks, Grafana/Prometheus observability, Shell App or WebGL problems, and preparing WSL2, VirtualBox or native Ubuntu hosts with Docker and JFrog secrets.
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
| `info` | Show OpPro Distro paths. Run this first when debugging |
| `help` / `--help` | Help. `src/run help` lists the overridable variable names |
| `-o, --override VAR=value ...` | Runtime override of images, installers or packages (several allowed) |
| `--root ROOT` | Setup root (absolute path) |
| `--save-images DIR` | Save docker images to DIR |
| `-f, --force` | Skip confirmations (valid with every operation) |

`cleanup` (especially with `--purge --force`) deletes the user's setup data. Confirm with the user before running it.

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
9. Faults inside OP Pro, GVOS, JAMS or MASEP themselves (beyond the Distro setup): also load the `configure-troubleshoot-oppro` skill from the same repository, and use both together.

## Host preparation

Choose WSL2, a VirtualBox VM or native Ubuntu. Every path finishes with **Docker and secrets** and then **Bitbucket SSH**.

**Ubuntu version conflict in the docs:** the VM and native guides say Ubuntu 20.04, but the Docker guide requires 22.04 or later, and its pinned packages are `~ubuntu.24.04~noble` builds. The VM screenshots also show an "Ubuntu 24.04" VM. Recommend **Ubuntu 24.04** unless the user has a reason to use another version.

**WSL2** (admin PowerShell):
- Turn on these Windows features, then reboot: **Hyper-V**, **Virtual Machine Platform**, **Windows Hypervisor Platform** and **Windows Subsystem for Linux**.
- `wsl.exe --update`
- `wsl --set-default-version 2`
- `wsl --install -d Ubuntu-24.04`. The docs use the username `hexagon` and password `hexagon`.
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
