# Bootable image / live ISO

Two artifacts can be produced from this repo:

| Target | Script | What you get |
| --- | --- | --- |
| `make image` (inside ImageBuilder) | `./build.sh` | `out/openwrt-<ver>-x86-64-generic-squashfs-combined-efi.img.gz` — the official bootable disk/USB image with the portal baked in |
| live CD | `./mkiso.sh` (after `build.sh`) | `out/openwrt-captive-portal-live.iso` — a kernel plus an initramfs holding the whole rootfs; boots into RAM, rootfs fully writable for the session |

Both run inside Docker, so the host only needs docker + network access to
`downloads.openwrt.org`.

## Build

```sh
cd iso
./build.sh                  # VERSION=25.12.6 by default
./mkiso.sh                  # optional: live ISO
```

Write the image to a USB stick:

```sh
xz -dc out/openwrt-*-combined-efi.img.gz | sudo dd of=/dev/sdX bs=4M conv=fsync status=progress
```

or burn the ISO with any USB writer.

### Windows (Docker Desktop)

Run the scripts from **Git Bash**, the shell that ships with Git for Windows —
not from `cmd.exe` or PowerShell, which cannot run them. Docker Desktop must be
running and the drive that holds the repo must be shared with it (the default).

```sh
cd /c/Users/<you>/openwrt-captive-portal/iso
./build.sh
./mkiso.sh
```

`build.sh` converts the repo path to the `C:/...` form Docker Desktop expects and
stops Git Bash from rewriting the container-side `/work` paths, so paths with
spaces work. The ImageBuilder is unpacked and run **inside** the container, and
only finished artifacts are copied back to `iso/out/`, which keeps the build off
the (slow) Windows share. The overlay tree is copied into the container before
use, so file modes and line endings are exact even on NTFS — a CRLF checkout
cannot break the scripts inside the image.

The image is `gzip`-compressed; decompress it first and write the raw `.img` with
balenaEtcher or Rufus:

```sh
gunzip -k out/openwrt-*-combined-efi.img.gz   # -> .img
```

(`out/` is git-ignored. Everything else, including the downloaded ImageBuilder,
lives inside the container and is rebuilt on the next run.)

## What is baked in

`build.sh` assembles `overlay/` (git-ignored) from `../portal` plus the static files
in `files/`, and hands it to ImageBuilder as `FILES=`:

```
/usr/sbin/portal            CLI
/www-portal/                client page + admin page + CGI back ends
/usr/lib/portal/urldecode.awk
/etc/init.d/portal          procd service (uhttpd on :8081)
/etc/config/portal          enabled, port 8081, 24 h sessions, no default cap
/etc/uci-defaults/99-portal first boot: dirs, cron, admin password
```

On first boot `/etc/uci-defaults/99-portal` creates a default account `admin` and a
random admin-page password and stores both in `/root/portal-credentials.txt`.

The portal needs `uhttpd`, `firewall4`/`nftables` and busybox only; the build adds
`luci uhttpd curl ca-bundle` on top of the target's default package list.

## Status of the ISO path (read this)

- `./build.sh` is the standard ImageBuilder flow and produces the artifact OpenWrt
  itself ships for x86. It was **not executed in the environment this repo was
  written in**: `downloads.openwrt.org` is blocked there and no Docker/Linux host was
  available, so the Windows/Docker path handling below has been reviewed and
  syntax-checked but never run against Docker Desktop. Run it once on a machine
  with network access and docker before publishing a release.
- `./mkiso.sh` builds a busybox initramfs with the **whole rootfs embedded** as
  `/rootfs.tar.gz`; it unpacks that into a tmpfs and `switch_root`s into it. The
  rootfs has to travel inside the initramfs because the OpenWrt x86 kernel has no
  ISO9660 support built in (it is the `kmod-fs-isofs` module), so an initramfs
  cannot mount the CD it booted from. It relies on `CONFIG_BLK_DEV_INITRD` and
  `CONFIG_RD_GZIP`, both set for x86. This path is **untested** — verify the boot
  in a VM (`qemu-system-x86_64 -m 2048 -cdrom out/openwrt-captive-portal-live.iso`)
  before relying on it.
- A live boot keeps everything in RAM (`RAM_MB`, default 1024). Client data, usage
  counters and accounts are lost on reboot unless you add a persistent overlay.

If the ISO fails to boot, use the `.img.gz` — it is the supported artifact and gives
a normal, persistent OpenWrt with the portal installed.
