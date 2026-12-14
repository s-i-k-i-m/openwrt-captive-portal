#!/bin/sh
# build-image.sh - runs inside the docker image built by ./build.sh
#
# Downloads the official OpenWrt ImageBuilder for x86/64 and produces an image
# with the portal baked in.
#
# /work is a host bind mount. On Windows and macOS it does not carry file modes
# reliably and is slow for many small files, so ImageBuilder is unpacked and run
# in /tmp and only the finished artifacts are copied back.
set -e
VERSION=${VERSION:?set VERSION}
MIRROR=${OPENWRT_MIRROR:-https://downloads.openwrt.org}
WORK=${WORK:-/work}
BUILD=/tmp/portal-build
IB="openwrt-imagebuilder-$VERSION-x86-64.Linux-x86_64"

mkdir -p "$WORK/out"
rm -rf "$BUILD"
mkdir -p "$BUILD"
cd "$BUILD"

echo "-- fetching $MIRROR/releases/$VERSION/targets/x86/64/$IB.tar.zst"
curl -fL --retry 3 -o "$IB.tar.zst" \
	"$MIRROR/releases/$VERSION/targets/x86/64/$IB.tar.zst" || {
	echo "download failed. Mirror unreachable from this host?" >&2
	echo "try: OPENWRT_MIRROR=https://mirror.example.org VERSION=... ./build.sh" >&2
	exit 1
}
tar --zstd -xf "$IB.tar.zst"

# The ImageBuilder fetches opkg packages from downloads.openwrt.org. When that
# host is unreachable (blocked network) but a mirror is, point the image's
# repository list at the same mirror the ImageBuilder came from.
if [ "$MIRROR" != "https://downloads.openwrt.org" ]; then
	echo "-- pointing the package repositories at $MIRROR"
	for f in "$IB/repositories.conf" "$IB/repositories"; do
		[ -f "$f" ] && sed -i "s|https://downloads.openwrt.org|$MIRROR|g" "$f"
	done
fi

# --- overlay: the FILES= tree built by make-overlay.sh, copied off the host
# share so modes are exact and a CRLF checkout cannot leak into the image,
# where it would break sh scripts and nft rules on the router
[ -d "$WORK/overlay" ] || {
	echo "$WORK/overlay is missing; run ./build.sh instead of this script" >&2
	exit 1
}
FILES="$BUILD/files"
mkdir -p "$FILES"
cp -R "$WORK/overlay/." "$FILES/"
find "$FILES" -type f -exec sed -i 's/\r$//' {} +

for f in usr/sbin/portal www-portal/cgi-bin/api www-portal/cgi-bin/admin \
	etc/init.d/portal etc/uci-defaults/99-portal; do
	[ -f "$FILES/$f" ] || {
		echo "overlay is incomplete: $f is missing" >&2
		exit 1
	}
	chmod 755 "$FILES/$f"
done
chmod 644 "$FILES/www-portal/index.html" "$FILES/www-portal/admin/index.html" \
	"$FILES/usr/lib/portal/urldecode.awk"
mkdir -p "$FILES/etc/portal/sessions" "$FILES/etc/portal/usage"
chmod 700 "$FILES/etc/portal" "$FILES/etc/portal/sessions" "$FILES/etc/portal/usage"

cd "$IB"

# keep the target's default packages and add the ones the portal needs
DEF=$(PROFILE=generic make info 2>/dev/null |
	awk '/^Default Packages:/{ sub(/^Default Packages:[ ]*/,""); print; exit }')
[ -n "$DEF" ] || DEF="base-files firewall4 nftables uhttpd dropbear dnsmasq odhcpd-ipv6only"

echo "-- default packages: $DEF"
echo "-- building image"
# PACKAGES has to be a make command-line variable: the ImageBuilder's Makefile
# assigns PACKAGES itself, which overrides an inherited environment variable,
# so "PACKAGES=... make image" would silently build a default image.
PROFILE=generic \
FILES="$FILES" \
	make image PACKAGES="$DEF luci luci-base uhttpd curl ca-bundle"

for f in bin/targets/x86/64/*.img.gz bin/targets/x86/64/*rootfs.tar.gz \
	bin/targets/x86/64/*kernel.bin; do
	if [ -f "$f" ]; then
		cp -f "$f" "$WORK/out/"
	fi
done
ls -lh "$WORK/out"
