#!/bin/sh
# mkiso-in-container.sh - builds out/openwrt-captive-portal-live.iso
#
# The ISO carries a kernel and one initramfs. The rootfs travels *inside* the
# initramfs as /rootfs.tar.gz, so booting needs no CD-ROM filesystem driver and
# no disk probing: the OpenWrt x86 kernel has no ISO9660 support built in (it is
# the separate kmod-fs-isofs module), so mounting the CD from an initramfs
# cannot work.
#
# The initramfs unpacks the rootfs into a tmpfs and switch_roots into it, which
# is what makes /etc (and the generated nftables include) writable at runtime.
# Everything is lost on reboot.
#
# /work is a host bind mount (slow on Windows and macOS), so the ISO is
# assembled in /tmp and only the finished file is copied back.
set -e
WORK=${WORK:-/work}
OUT="$WORK/out"
B=/tmp/iso-build
RAM_MB=${RAM_MB:-1024}
# static busybox for the initramfs: /bin/busybox on Debian/Ubuntu images,
# /usr/bin/busybox on Arch, busybox-static on Alpine
BUSYBOX=${BUSYBOX:-/bin/busybox}
[ -x "$BUSYBOX" ] || BUSYBOX=/usr/bin/busybox
[ -x "$BUSYBOX" ] || BUSYBOX=/bin/busybox.static
[ -x "$BUSYBOX" ] || {
	echo "no static busybox found; set BUSYBOX=/path/to/busybox" >&2
	exit 1
}

KERNEL=
for f in "$OUT"/*kernel.bin; do
	if [ -f "$f" ]; then
		KERNEL=$f
		break
	fi
done
ROOTFS=
for f in "$OUT"/*rootfs.tar.gz; do
	if [ -f "$f" ]; then
		ROOTFS=$f
		break
	fi
done
[ -n "$KERNEL" ] && [ -n "$ROOTFS" ] || {
	echo "need out/*kernel.bin and out/*rootfs.tar.gz; run ./build.sh first" >&2
	exit 1
}

rm -rf "$B"
mkdir -p "$B/isoroot/boot/grub" "$B/initramfs/bin"

echo "-- building initramfs from $(basename "$KERNEL") and $(basename "$ROOTFS")"
cp -f "$BUSYBOX" "$B/initramfs/bin/busybox"
chmod 755 "$B/initramfs/bin/busybox"
cp -f "$ROOTFS" "$B/initramfs/rootfs.tar.gz"

cat > "$B/initramfs/init" <<'INIT'
#!/bin/busybox sh
/bin/busybox --install -s /bin
mkdir -p /proc /sys /dev /tmp /newroot
mount -t proc     proc     /proc
mount -t sysfs    sysfs    /sys
mount -t devtmpfs devtmpfs /dev 2>/dev/null || mdev -s

mount -t tmpfs -o size=RAM_SIZE tmpfs /newroot || exec /bin/sh
tar xzf /rootfs.tar.gz -C /newroot || exec /bin/sh

# hand the existing pseudo-filesystems to the new root; OpenWrt's preinit
# mounts its own if these moves do not apply
mkdir -p /newroot/proc /newroot/sys /newroot/dev
mount --move /proc /newroot/proc 2>/dev/null
mount --move /sys  /newroot/sys 2>/dev/null
mount --move /dev  /newroot/dev 2>/dev/null

exec switch_root /newroot /sbin/init
INIT
sed -i "s/RAM_SIZE/${RAM_MB}m/" "$B/initramfs/init"
chmod 755 "$B/initramfs/init"

echo "-- packing initrd.img"
( cd "$B/initramfs" && find . | cpio -o -H newc | gzip -9 ) > "$B/isoroot/boot/initrd.img"
[ "$(wc -c < "$B/isoroot/boot/initrd.img")" -gt "$(wc -c < "$ROOTFS")" ] || {
	echo "initrd.img is smaller than the rootfs; the cpio step failed" >&2
	exit 1
}

cp -f "$KERNEL" "$B/isoroot/boot/vmlinuz"
cat > "$B/isoroot/boot/grub/grub.cfg" <<'GRUB'
set timeout=5
set default=0

# also talk on the first serial port, so the ISO can be booted headless
serial --unit=0 --speed=115200
terminal_input console serial
terminal_output console serial

menuentry "OpenWrt Captive Portal (live, RAM)" {
	linux /boot/vmlinuz rdinit=/init console=tty0 console=ttyS0,115200 loglevel=7
	initrd /boot/initrd.img
}
GRUB

echo "-- building ISO"
grub-mkrescue -o "$B/openwrt-captive-portal-live.iso" "$B/isoroot" >/dev/null || {
	echo "grub-mkrescue failed" >&2
	exit 1
}

mkdir -p "$OUT"
cp -f "$B/openwrt-captive-portal-live.iso" "$OUT/openwrt-captive-portal-live.iso"
ls -lh "$OUT/openwrt-captive-portal-live.iso"
