# Router helper scripts (reference)

These are the one-off scripts used while bringing up the reference router
(OpenWrt x86-64 with sing-box/tproxy and DoH). They are **not** required by the
portal and are kept here for reproducibility — read them before running, they
change DNS and failover settings.

| Script | What it does |
| --- | --- |
| `setup-dns-backup.sh` | adds a second https-dns-proxy instance as a backup resolver |
| `fix-dns-backup.sh` | repoints the backup resolver at a working DoH endpoint |
| `clean-dns-state.sh` | stops a manually started backup resolver instance |
| `failover-and-tproxy.sh` | blackholes one resolver to test failure → tproxy behaviour |
| `sing-box-compat.sh` | wrapper for `singbox-manager` 0.3.0 (`paused` → `disabled`) |

Run them on the router as root, one at a time:

```sh
ssh root@192.168.1.1 'sh -s' < scripts/router/setup-dns-backup.sh
```
