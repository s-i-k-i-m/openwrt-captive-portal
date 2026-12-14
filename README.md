# OpenWrt Captive Portal with Data Quotas

A self-contained login portal for OpenWrt (fw4 / nftables). Every client may join the
LAN and get a DHCP lease, but **internet access is only granted after signing in**.
Each account can have a **data cap**; usage is metered per device, and a device is
**cut off automatically** when its account runs out of quota. Both a client page and an
admin page are served from the router itself — no external services, no cloud, no
JavaScript frameworks.

```
client ──> DHCP ──> [portal: 8081] ──login──> nftables set ──> sing-box / WAN ──> internet
             │            ▲                          │
             └── blocked ─┴── until login / while over quota ┘
```

## Features

- **Open network, closed internet.** Clients always get an IP; only signed-in
  devices (by IPv4 and MAC) are allowed past the router. DHCP, DNS and the local
  subnet stay reachable so the login page always loads.
- **Per-device metering.** Two nftables counters per address (upload in
  `prerouting`, download in `forward`) are sampled once a minute and billed to the
  account of the session that owns the device.
- **Data caps.** Per account: `50GB`, `500MB`, `0` = unlimited. When the cap is
  reached the device loses internet within a minute, the session is flagged
  `over`, and a new login is refused with `quota-exceeded` until the admin raises
  the cap or resets the usage.
- **Remaining quota is visible** on the client page (used / remaining / time left).
- **Admin page** at `/admin/` on the same server: create users, set caps, reset
  usage, change passwords, kick a device, toggle the gate.
- **Persian (RTL) UI** out of the box, inline CSS/JS only — works on a router with
  no internet access.
- **No scp / no sftp needed.** Installation runs over plain SSH (`cat > file`) or
  from a single self-contained script you can carry on a USB stick.
- **Crash-safe rules.** The nftables include is validated in a throw-away table
  before it replaces the live one; a bad rule set never reaches the firewall.

## Layout

| Path | What it is |
| --- | --- |
| `portal/portal` | CLI: accounts, caps, metering, sessions, nft rules |
| `portal/cgi-bin/api` | client JSON API (`status`, `login`, `logout`) |
| `portal/cgi-bin/admin` | admin JSON API (setup, caps, reset, kick, gate) |
| `portal/www/` | client page (`index.html`) and admin page (`admin/index.html`) |
| `portal/init.d/portal` | procd service: uhttpd instance on `:8081` + boot-time rules |
| `portal/lib/urldecode.awk` | percent-decoder that works with busybox awk |
| `portal/install.sh` | install/upgrade over SSH |
| `portal/make-usb-installer.sh` | builds `portal-install.sh`, one file for a USB stick |
| `portal/selftest*.sh` | logic and CGI tests against stubbed `uci`/`nft` |
| `iso/` | Docker build that turns this into a bootable x86-64 image / live ISO |
| `scripts/router/` | helper scripts used while building this on the reference router |

## Install on a running OpenWrt

```sh
# from this repo, with ssh access to the router
cd portal && ./install.sh

# or as a single file (copy to USB, plug into the router)
sh make-usb-installer.sh          # -> portal-install.sh
sh /mnt/sda1/portal-install.sh    # on the router
```

The installer prints the admin password once:

```
admin password: 1a2b3c4d5e
```

Then:

- client page — `http://192.168.1.1:8081/`
- admin page — `http://192.168.1.1:8081/admin/`

## Command line

```sh
portal useradd <name> [password] [quota]   # quota: 50GB, 500MB, 0 = unlimited
portal passwd  <name> <password>
portal userdel <name>
portal users                               # used / cap / remaining / sessions
portal quota   <name> <value|0>
portal reset   <name|all>
portal traffic                             # sample counters now, print table
portal devices                             # per-device usage
portal sessions                            # who is online, time left
portal kick    <name|mac|token>
portal state                               # machine-readable (admin page)
portal adminpass <password>
portal enable | disable                    # gate on/off
portal reload                              # regenerate rules + reload firewall
portal status
```

## How it works

1. `portal reload` (and `portal boot` at startup) renders
   `/etc/nftables.d/89-portal.nft`, validates it with `nft -c`, then reloads the
   firewall (existing portal chains are removed first so fw4 never fails with
   *"chain already exists with a different declaration"*).
2. `portal_pre` (prerouting, priority −160) lets DHCP, DNS, the LAN and the portal
   itself through, and drops everything else from `br-lan`, marking the connection
   so `portal_out` also blocks router-originated traffic for that client.
3. `portal_count` / `portal_count_fwd` (priority −159) update the counter set
   `portal_usage4` with upload and download bytes per address.
4. `portal sync` (cron, every minute) turns counter deltas into
   `/etc/portal/usage/{users,devices}`, then cuts off accounts over their cap.
5. Logging in adds the client's IP and MAC to `portal_auth4` / `portal_auth_mac`
   with a timeout equal to the remaining session time.

Details and threat model: [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).
HTTP API: [`docs/API.md`](docs/API.md).

## Tests

```sh
make test     # sh -n on every script + both stub-based test suites
```

The suites stub `uci` and `nft` and run the real CLI/CGI code against a throw-away
root, covering: cap storage, metering deltas, counter resets after a firewall
reload, over-quota cut-off, login refusal, reset, admin auth, and forgotten-cookie
handling.

## Bootable image / ISO

`iso/` builds an x86-64 OpenWrt image with this portal baked in, using the official
ImageBuilder in Docker:

```sh
cd iso && ./build.sh            # -> out/openwrt-*.img.gz  (write with dd/balenaEtcher)
./mkiso.sh                      # -> out/openwrt-captive-portal-live.iso (live CD/USB)
```

OpenWrt does not ship ISOs for x86; the image above is the officially supported
bootable artifact. `mkiso.sh` additionally wraps the built rootfs into a live ISO
that boots entirely into RAM. Read [`iso/README.md`](iso/README.md) before using it.

## License

MIT — see [LICENSE](LICENSE).

نسخهٔ فارسی: [README.fa.md](README.fa.md)
