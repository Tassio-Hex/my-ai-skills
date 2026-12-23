# MASEP 4 Core + Display with an OP Pro 5.3 server: server update, USB install, panel checks, OTA

Learned in one lab (Ubuntu 24.04 VM server, JAMS `0.0.0-dev` build, GVOS 8.1.0-rc7, a MASEP 4.0.4 Core + Display, modern OpenVPN, Core on a Wi-Fi uplink). Everything here is a **method or a check to run**, not a fact about the next site. Placeholders: `<server>`, `<client>`, `<db>`, `<ver>`, `<arch>`, `<machine>`, `<vpn>`, `<core-lan-ip>`, `<display>`. Say "verified" only for what a command or log showed. Items marked *(not established)* were seen but their cause was never proven.

## 1. Updating an existing server with new JAMS + GVOS artifacts

Back up first (DB dumps for every database, `pg_dumpall --globals-only`, `/opt/Jigsaw` config, `/opt/oas` config, `/etc`, the init script) into a private timestamped directory, and record the running state. Do not touch databases that are not the live one.

**JAMS (`JAMSRouter update <ver>`)**
- It reads `/opt/Jigsaw/Versions/JAMS`: line 1 version, line 2 architecture, line 3 release source (`rsync://jamshost/releases`). If line 3 is missing, add it (and keep it, see field-lessons §9).
- It rsyncs `<release-root>/<ver>/<arch>/opt/Jigsaw/` into `/opt/Jigsaw` with `--delete`, excluding `/Clients /Data /Logs /Uploads /Releases /run *.jams *.log *.yml /Services/openvpn/keys /Services/openvpn/openvpn.conf`. It must run as root. A dry run without the `/Clients` exclusion failed with exit 23 (permission denied on VPN client dirs), so dry-run with the full exclusion list.
- A label such as `0.0.0-dev` is parsed as version `0.0` plus patch `0-dev`. To use a custom artifact, stage it under `Releases/0.0/<arch>/opt/Jigsaw/`; `Versions/JAMS` then reads `0.0.0-dev`.
- Before applying, diff the package's `Services/*` against the live ones. Only one file differed here (the manager service name), but a package can revert site fixes (field-lessons §9).

**GVOS (`.deb`)**
- It installs side by side under `/opt/oas/versions/<ver>`; its postinst flips `current` and re-links directories (not `run`, `logs`, `clients`). Its preinst prompts for an MDM customer (answered `none` here).
- The running version is pinned in the init script (`/etc/init.d/<server>`, `version=` line). Change it deliberately and save the original.
- It depends on `chrony`, which conflicts with `ntp`/`ntpsec`: apt planned to remove those and the old GVOS package. Read apt's plan first, get approval, back up, and run `apt-get update` if the plan shows 404s on stale packages.
- After `ntpsec` is gone, chrony must serve time itself or devices lose their time source. Here `/etc/chrony/conf.d/` got `local stratum 9`, `allow <lan>/16`, `allow <tunnel-net>/16`. Verify from a device.
- `needrestart` restarted `JAMSCluster` during the install and left it failed. Recover with `systemctl daemon-reload; systemctl reset-failed JAMSCluster; systemctl start JAMSCluster`, then confirm the VPN and GVOS units. Restarting the GVOS unit also stops JAMSCluster and the VPN (about 1.5 min).

**`gv_admin load`**
- It drops ALL views and functions in the database, reloads them from the JSON templates and migrates the schema. Without a TTY it applies without the review prompt.
- Rehearse on a scratch copy of the database (temporary init script pointing at the copy), diff schema before/after, then apply to live with approval. Here 14 `*_for_shifts` functions that were not in any template disappeared; configurations and phrases grew; tables and views were unchanged. Pass credentials through the init script's `server` argument, never on a command line. Drop the scratch DB and temporary init script afterwards.

## 2. Building the USB stick (Core + Display)

- Layout: `apps-amd64/` Core apps (GVOS, JAMS), `apps-allarch/` Display apps (JSPanel, `ruby-gtk-runtime.sqfs`), `config_files/openvpn/<machine>-<vpn>.ovpn`, `hmcmd_config/<machine>-hmcmd.conf`. **JAMS and GVOS belong to the Core only.**
- The installer searches **every** `apps-*` folder. A second copy of a file (for example the Ruby runtime in a new `apps-arm64`) gives `Mutiple files found for application … ruby-gtk-runtime*.sqfs` and fails the "Apps Update" step. Keep one copy of each.
- The installer writes `site-ConvertedHmcmdConfig.sqfs` to the stick root, and it overrides `hmcmd_config`. Delete it before every retry.
- To enable the Core's OpenVPN client, the hmcmd needs `{"role":"vpn_client","hwtype":"Core","namelist":"<machine>-…","type":"openvpn"}`. Without it no client was enabled; with it `openvpn-hexagon-client@<machine>-<vpn>` came up and the Core got its CCD tunnel IP.
- `app-jspanel` can carry `"hosts":{"sqlhost":"<core-lan-ip>"}` (see §4). Verify it on the Display after install.
- Never overwrite an hmcmd the operator has edited on the stick without showing a diff first: the Wi-Fi key may differ from the server's draft. Check without printing it (length, JSON parse) and mask it.
- Derive every value from this site (see the Core/Display hmcmd guide); never copy the key, IPs or names from another device.

## 3. How to tell the install finished (blank Display)

- A blank Display after the first reboot is normal during the install.
- `/opt/install.log` on the Display lists the steps. `Reconfigure … requested reboot at progress=85` is followed by a reboot.
- `install-status.service` runs `/usr/libexec/install-status.sh`: if `/var/lib/masep-manager/.install/local-install-status` has `status=` other than 0, it exits 1 and `OnFailure=system-menu.service` starts instead of `mining-gui`. `system-menu` is a Chromium kiosk on `127.0.0.1:9099`; it was killed within 70 ms, leaving a blank screen. I read the logic but never saw a stuck status file.
- On one run the Display's `mpkg install … ruby-gtk-runtime.sqfs` failed (`nothing provides ruby needed by activerecord`, no `ruby` binary), and the screen stayed blank. A later reinstall from the same stick completed normally and showed the OP loading screen. *(cause not established)*
- On the Core after a good install, `systemctl --failed` still listed `avengers_pps`, `install-status`, `psplash-start`, `ssd-format`. *(not diagnosed; the journal needs the `systemd-journal` group or sudo)*
- Allow about 5 minutes for the Core to boot. In the first minutes JAMS restarts repeatedly (`jwatch.log`), and the panel may say JAMS is not accessible briefly.

## 4. Panel says "JAMS not accessible"

- `/opt/Jigsaw/Library/ruby/jspanel/main.rb` (`check_connection_state`) pings `jamssql:1111` (central JAMS, over the tunnel) and `sqlhost:1111` (equipment JAMS). Port 1111 is the Core's `gv_main`; `JAMSRun` listens on 1110.
- On the Display `sqlhost` comes from `/etc/hosts.d/299-legacy-hosts` as `127.0.0.1`, so the check pings the Display itself and fails every 5 s ("central accessible, equipment not accessible" in `/opt/Jigsaw/Logs/check_connection_state.log`). The `app-jspanel` `hosts` block in the hmcmd should make `getent hosts sqlhost` return `<core-lan-ip>`.
- **Check on the Display:** `getent hosts sqlhost jamssql`, then `tail /opt/Jigsaw/Logs/check_connection_state.log`. The check loop stops once the startup dialog finishes, so the log going quiet afterwards is normal.
- Prove the Core side with the Core's listening ports (no `ss` on the Core: map `/proc/<pid>/fd` sockets to `/proc/net/tcp`).

## 5. Panel clock wrong and login silently does nothing

- The panel's clock and log timestamps came from the **server's `rotations.timezone`** (`jmineops_<client>.public.rotations`), not from the Display's system clock. The lab row was `America/Hermosillo` / `MST7` while the Display system zone was `America/Sao_Paulo`, so the panel showed UTC-7.
- Symptom: the panel looks normal, a login attempt shows no error and writes nothing to `jspanel.log`. The process was alive.
- Fix applied (operator approved, row backed up first): set `timezone` and `posix_timezone` (`America/Sao_Paulo`, `BRT3`) and `updated_at = now()`; the operator confirmed the clock and login worked afterwards. The exact reason a wrong zone blocks login was not proven (a shift-schedule mismatch is the likely hypothesis).
- The change moves the rotation's shift boundaries (`shift_start` seconds) in UTC for everyone on that database. Ask first, and keep the backup and an undo statement.
- Check with: `select id, timezone, posix_timezone from rotations;` and `timedatectl` on the Display.

## 6. OTA releases

- Layout: `/opt/Jigsaw/Releases/<arch-folder>/<ver>/sqfs_core/` (Core `.sqfs` files plus an executable `install`) and `.../sqfs_display/` (Display `.sqfs` plus `install`). The `install` scripts are copies of the product's `sqfs_install_core` and `sqfs_install_display` (mode 755). The Manager's Software Version must equal `<ver>` exactly.
- The architecture folder is what the device asks for (`releases/x86_64_legacy/<ver>` in the Core log). Do not create fallback folders or symlinks unless asked.
- GVOS and JAMS go in `sqfs_core`; JSPanel goes in `sqfs_display`. Do not put a Core aarch64/other-arch JAMS in `sqfs_display`.
- For twin releases (e.g. `5.3.1` and `5.3.2` with identical payloads), copy rather than move, and compare the two trees by `sha256sum` and permissions.
- Do not run device tests or `JAMSRouter update` when the operator asked for staging only.
- On the device: `/opt/oas/logs/software_update.log` records `owrt-update -y <ver>`, the rsync from `rsync://jamshost/releases` and each installer step. The server's `/var/log/rsyncd.log` shows the files sent to the device's tunnel IP.
- Core installer: removes and reinstalls each package (GVOS, GNUstep libs, JAMS, Orenav), even at the same version. Display installer: rsyncs the JSPanel `.sqfs` to `master:/tmp/ota_update_<ver>` and installs in the background. It installs only the `app-*` files; the `ruby-gtk-runtime.sqfs` placed in `sqfs_display` was transferred but not installed. `owrt-install: installed 0 packages` was printed at the end; its meaning is unknown.
- Verify afterwards: `ps -eo pid,etime,args | grep -E 'gv_main|JAMSRun'` (restarted after the OTA time), the Display screen, and DT replication in nginx. `/opt/Jigsaw/Versions/JAMS` on the Core did not name the version, so use the update log.

## 7. Access practicalities

- The Core login is `hexagon`; the Display (`ssh hexagon@master` from the Core) accepts publickey or password. I cannot type passwords, so the operator adds a dedicated read-only key (command in a code block) or runs commands on the unit and pastes the output.
- A reinstall removed the key from the Core; expect to re-add it after each reinstall.
- The Core's Wi-Fi uplink IP is DHCP and changed on each boot. Read the current address from the server's VPN log (`<machine>/<ip>:<port> Data Channel …`).
- A reused IP triggers "Host key verification failed"; use a throwaway `-o UserKnownHostsFile=` rather than editing the real one.
- `ssh -J` through the Core timed out at the banner exchange. *(not diagnosed; don't rely on it)*
- From Windows PowerShell, pass multi-line scripts as base64 (`echo <b64> | base64 -d | bash`), strip `\r`, and avoid `$$` and `%` in inline text (bash expands `$$`; `find -printf` was mangled).
- Ask the operator what the screen shows before theorising; a blank Display needs the Display's own logs (`/opt/install.log`, `/opt/Jigsaw/Logs/jspanel.log`).
