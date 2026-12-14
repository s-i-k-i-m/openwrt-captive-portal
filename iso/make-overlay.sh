#!/bin/sh
# make-overlay.sh - assemble overlay/ (the ImageBuilder FILES= tree) from ../portal
# and the static bits in files/. Generated, not committed.
#
# This runs on the host, which may be Windows: file modes set here are only a
# convenience. build-image.sh re-applies them inside the container, so a
# filesystem that cannot store them (NTFS, FAT, most Windows shares) is fine.
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
SRC=$(cd "$HERE/../portal" && pwd)
DEST="$HERE/overlay"

rm -rf "$DEST"
mkdir -p "$DEST/usr/sbin" "$DEST/www-portal/cgi-bin" "$DEST/www-portal/admin" \
	"$DEST/usr/lib/portal" "$DEST/etc/init.d" "$DEST/etc/portal/sessions" \
	"$DEST/etc/portal/usage"

# portal sources
cp -f "$SRC/portal"              "$DEST/usr/sbin/portal"
cp -f "$SRC/cgi-bin/api"         "$DEST/www-portal/cgi-bin/api"
cp -f "$SRC/cgi-bin/admin"       "$DEST/www-portal/cgi-bin/admin"
cp -f "$SRC/www/index.html"      "$DEST/www-portal/index.html"
cp -f "$SRC/www/admin/index.html" "$DEST/www-portal/admin/index.html"
cp -f "$SRC/lib/urldecode.awk"   "$DEST/usr/lib/portal/urldecode.awk"
cp -f "$SRC/init.d/portal"       "$DEST/etc/init.d/portal"

# static image files (uci defaults, config)
cp -R "$HERE/files/." "$DEST/"

chmod 755 "$DEST/usr/sbin/portal" "$DEST/www-portal/cgi-bin/api" \
	"$DEST/www-portal/cgi-bin/admin" "$DEST/etc/init.d/portal" \
	"$DEST/etc/uci-defaults/99-portal" &&
	chmod 644 "$DEST/www-portal/index.html" "$DEST/www-portal/admin/index.html" \
		"$DEST/usr/lib/portal/urldecode.awk" \
		"$DEST/etc/config/portal" &&
	chmod 700 "$DEST/etc/portal" "$DEST/etc/portal/sessions" "$DEST/etc/portal/usage" ||
	echo "note: could not set file modes on this filesystem; build-image.sh sets them inside the container" >&2

echo "overlay ready: $DEST"
