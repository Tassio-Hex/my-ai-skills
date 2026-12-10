# OP Pro 4.0 server + Core/Display device: how to build the hmcmd and install it

Field-verified on one device family (legacy 2.26 32-bit Core + MASEP 4 Display, JAMS 4.0, GVOS 6.2, Ubuntu 24.04 server, standalone). Everything here is a **method**: every value in an hmcmd must be derived from the server, the network and the VPN being configured, never copied from another device or site. A reference hmcmd (another equipment) shows the *shape* only. Other hardware/platform combinations may differ; verify before relying on this.

Primary source: the Confluence guide "OP Pro 4.0 Installation on Ubuntu 24.04" (re-read it each time). **Do only what the guide says; test; if it fails, stop and decide with the operator.** Do not invent fixes (see "Mistakes not to repeat").

## 1. Roles of the two units

- **Ask the operator which VPN the device uses and which unit is master; do not assume either.** Two designs were used:
  - **Modern VPN design:** the Display is master and the Core a slave. The Display (MASEP 64-bit) runs the modern OpenVPN client and holds the tunnel; the Core reaches the server through the Display.
  - **Legacy VPN design (legacy 32-bit Core + DisplayX, see [legacy-and-modern-vpn.md](./legacy-and-modern-vpn.md)):** the Core runs the legacy client itself, `mqtt_broker localhost`, no `vpn_client` component, and the Display does not run the modern client. This was the operator's requirement for that device and it worked.
- Whether a legacy Core's OpenVPN 2.1 can talk to the modern server was not tested here; do not state it either way.
- Names resolve per host: on the Core, `master` is the Display; on the Display, `oppro_backend` is the Core's GVOS. Always confirm with `hostname` and `ip a` which machine you are on before drawing conclusions, especially behind a ProxyCommand jump (the name resolves on the jump host).

## 2. Where each hmcmd value comes from

Never type a value you cannot trace to one of these sources.

| Field (meaning) | Derive it from |
| --- | --- |
| `machine` | The equipment identity as it exists on the server (`devices` table / the VPN device name). Must match the VPN certificate name. |
| `ip_address` | The device's **tunnel address** assigned by the VPN server (CCD entry for that device), not a LAN address. |
| `appserver`, `app_manager_server`, `vpnserver` | The server's **tunnel-side address** (the VPN server's own tunnel IP), as the guide describes. Confirm on the server (`ip a` on the tun interface). |
| `vpn_protocol`, `vpn_port` | The effective server VPN instance (`ss -lunp`/`ss -ltnp`, unit config), and what the `.ovpn` `remote` line says. |
| `vpn_network`, `vpn_netmask` | The server VPN's tunnel network (from the server config), not the LAN. |
| `ntpserver` | A time source the Core can reach **before** the tunnel (see field-lessons §2: a source only reachable through the VPN is a bootstrap deadlock). |
| `sl_ntpserver` | A time source on the equipment's own LAN (Core–Display network). |
| `hosts` | Name→address entries that must exist on the units, e.g. the VPN endpoint name used in the `.ovpn` `remote`. Keep minimal. Do **not** add overrides such as `oppro_backend`; the platform already maps it. |
| gateways (`eth_gateway`, `sl_gateway`) | The **actual** gateway of the Core–Display network in the intended topology (the unit that owns the uplink). Read the role script to see what each is used for, then check the live routes on both units. |
| `mqtt_broker` | The broker host the units use. `localhost` means "this unit is the broker/master"; for the standard slave Core use the master's name. Read the role scripts: it also decides whether the Core installs the VPN route and how the wifi role behaves. |
| Wi-Fi/uplink keys (`wl_*`) | The real uplink network the equipment will use. The key is a secret: never print it, never write it in the skill, mask it in logs. |
| Applications list | The exact packages and versions the operator approved for that equipment and hardware architecture; every listed package must exist on the stick. |
| `openvpn` component | `machine`/endpoint = the address the `.ovpn` `remote` points to; `namelist` = the profile name (must match the profile file on the stick); `type`, `hwtype` (which unit runs it) and `role` are mandatory. |

## 3. Component rules (found by failure and by reading the platform)

- **Every component needs `hwtype` and `role`.** A missing pair makes the installer's `equipmentupdate` call return HTTP 500 and the install aborts before doing anything.
- Role scripts live on the Display at `/usr/src/masep-manager/server/bash_scripts/roles/<role>`. Their first lines (`#hmcmd:` header) list the parameters in order (and `root:` ones come from the top level). **Check every component against its header** before building the stick: mandatory keys present, no assumptions about optional keys, and note keys the script ignores.
- Role behaviour verified:
  - `vpn_client` (Display): copies `/var/lib/masep-manager/<machine>/openvpn/<machine>-<vpn>.ovpn` to `/etc/openvpn/client/` and enables `openvpn-hexagon-client@<machine>-<vpn>`. Requires `namelist` and `type`.
  - `common` (Core): sets the default gateway to the configured gateway unless the Core is the gateway; writes `/etc/network/if-up.d/vpnroute` (route to the tunnel network via the master) **only when `mqtt_broker` is not `localhost`**.
  - `wifi_router`: reads `mqtt_broker` and decides "master mode" by a script function; a `master_mode` key in the component is ignored. In non-master mode it skips the VPN port-forward.
  - `external_router`: IP forwarding plus `tun0` MASQUERADE, but it also rebuilds the bridge and restarts networkd. Not used without approval.
  - `netswitch` (4G failover) and `lp_position_provider` are unrelated to connectivity.
- The wifi uplink role and `ntpserver` can be the same host; the Core's clock must be right before the tunnel is up.

## 4. USB stick layout and validation

- `hmcmd_config/<machine>-hmcmd.conf`
- `config_files/openvpn/<machine>-<vpn>.ovpn` (client profile; contains a private key: protect it)
- `apps/` : the **Core** application squashfs files (a Core app placed elsewhere fails with "No app … found")
- `apps-allarch/` : the **Display** apps
- The Display converts the hmcmd into a site package (`site-*.sqfs`) on each install; installation messages go to `/opt/install.log`.

Validate before installing: JSON parses; each component has `hwtype` and `role`; each role's `#hmcmd:` header is satisfied; every application version in the file exists on the stick; the `.ovpn` `remote` matches the server's endpoint/protocol/port; certificate/CCD for the device exist on the server.

## 5. Install and test routine

1. Install once from the stick. Do not power-cycle or restart anything while it runs or right after.
2. **Wait about 5 minutes after the install finishes.** The Core's JAMS only started ~5 minutes after boot in the field; commands sent earlier returned HTTP 400.
3. Then verify in layers:
   1. Display: VPN client unit active, tunnel interface up, tunnel server reachable.
   2. Core: `vpnroute` exists and the route to the tunnel network goes **via the Display**; Mosquitto, GVOS (`gv_main`) and JAMS (`JAMSRun`) running.
   3. Core → server path: ping the server's tunnel address from the **Core**. If it fails while the Display works, the Display lacks NAT/forwarding for the Core's source (see 6).
   4. Server: `POST /gvos/replicator/uploads` and `downloads` from the device's tunnel IP every ~5 s with HTTP 200 in the server's `oppro.access.log`; `devices.software_version` for the device matches the installed release.
   5. UI: shell app loads, a worker logs in, an activity change works.
4. If it fails, change **one** thing and re-test; do not stack theories.

## 6. Open problem (modern-VPN design only; unresolved at time of writing)

This applies to the Display-as-master design with the modern VPN. The legacy design in section 1 did not hit it. The Core's source address is not reachable from the server through the tunnel. In the standard roles, nothing creates `tun0` NAT on the Display except `external_router` (which rebuilds the bridge). A non-persistent `iptables -t nat -A POSTROUTING -o tun0 -j MASQUERADE` on the Display made replication work but is lost on every Display reboot. Do not present it as the standard solution; get operator approval, record it as temporary, and look for the supported mechanism in the guide or with the platform owners.

## 7. Mistakes not to repeat

1. **Assuming which unit is master or which VPN a device uses.** A device was first built for the modern VPN with the Display as master, but the operator wanted it on the legacy VPN (Core with `mqtt_broker localhost`). Always ask for the intended VPN and topology first.
2. **Copying values from a reference hmcmd** instead of deriving them from this site's server/network/VPN.
3. **Inventing fixes not in the guide** (editing server `trusted` configuration rows, adding a Mosquitto websocket listener on the server, overriding `oppro_backend` in `hosts`). Each failed to help and had to be reverted. Change only what the guide or the role scripts require.
4. **Wrong gateways** chosen without reading the role scripts and the live routes.
5. **Missing `hwtype`/`role`** on a component, giving an installer 500.
6. **Core apps in the wrong folder** on the stick.
7. **Stating a theory as fact.** Say "verified" only for what a command or log showed; label the rest as hypothesis, and test.
8. **Misreading which host a command ran on.** Confirm with `hostname`/`ip a`.
9. **Power-cycling during an install or boot** (the Display NAT and any manual route are lost; Core SSH is refused while it boots).
10. **Judging a result too early.** Wait out the Core's boot (about 5 minutes) before concluding something is broken.
11. **Leaving experiments behind** (a legacy OpenVPN client on the Core, extra server listeners). Record every temporary change and revert it.
12. **Stale server records.** A device's server-side `software_version` can be old and block the device; back up the row before updating it, and correct only with approval.
