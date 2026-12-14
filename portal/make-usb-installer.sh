#!/bin/sh
# make-usb-installer.sh - build portal-install.sh: one file that carries every
# portal source file and installs them on the router (no ssh, no scp needed).
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${1:-$HERE/portal-install.sh}

emit() { # source, staged name (heredoc delimiter is derived from it)
	printf "cat > \"\$S/%s\" <<'__%s__'\n" "$2" "$2"
	cat "$HERE/$1"
	printf '__%s__\n' "$2"
}

{
	cat <<'HEAD'
#!/bin/sh
# portal-install.sh - installs/upgrades the login portal (with data quotas and the
# admin page) on OpenWrt. Self-contained: everything is inside this file.
#
#   on the router:   sh /mnt/sda1/portal-install.sh
#   check only:      ROOT=/tmp/x SKIP=1 sh './portal-install.sh'
#
# After it finishes:
#   client login : http://<router>:8081/
#   admin page   : http://<router>:8081/admin/   (password printed at the end)
set -e
ROOT=${ROOT:-}
SKIP=${SKIP:-0}
S=$(mktemp -d 2>/dev/null || echo /tmp/portal-inst.$$)
mkdir -p "$S/admin"

HEAD

	emit portal              portal
	emit cgi-bin/api         api
	emit cgi-bin/admin       admin-cgi
	emit lib/urldecode.awk   urldecode.awk
	emit www/index.html      index.html
	emit www/admin/index.html admin.html
	emit init.d/portal       portal.init

	cat <<'TAIL'

echo "== installing"
mkdir -p "$ROOT/www-portal/cgi-bin" "$ROOT/www-portal/admin" \
	"$ROOT/usr/sbin" "$ROOT/usr/lib/portal" "$ROOT/etc/init.d" \
	"$ROOT/etc/portal/sessions" "$ROOT/etc/portal/usage"
chmod 700 "$ROOT/etc/portal" "$ROOT/etc/portal/sessions" "$ROOT/etc/portal/usage" 2>/dev/null || true

cp -f "$S/portal"         "$ROOT/usr/sbin/portal"
cp -f "$S/api"            "$ROOT/www-portal/cgi-bin/api"
cp -f "$S/admin-cgi"      "$ROOT/www-portal/cgi-bin/admin"
cp -f "$S/urldecode.awk"  "$ROOT/usr/lib/portal/urldecode.awk"
cp -f "$S/index.html"     "$ROOT/www-portal/index.html"
cp -f "$S/admin.html"     "$ROOT/www-portal/admin/index.html"
cp -f "$S/portal.init"    "$ROOT/etc/init.d/portal"
chmod 755 "$ROOT/usr/sbin/portal" "$ROOT/www-portal/cgi-bin/api" \
	"$ROOT/www-portal/cgi-bin/admin" "$ROOT/etc/init.d/portal"
chmod 644 "$ROOT/www-portal/index.html" "$ROOT/www-portal/admin/index.html" \
	"$ROOT/usr/lib/portal/urldecode.awk"
rm -rf "$S"

if [ "$SKIP" != "0" ]; then
	echo "files placed under '$ROOT' (SKIP set: no service, cron or uci changes)"
	exit 0
fi

if [ ! -f /etc/config/portal ]; then
	cat > /etc/config/portal <<'EOF'
config portal 'settings'
	option enabled '1'
	option port '8081'
	option session_hours '24'
	option default_quota '0'
EOF
fi
uci -q get portal.settings.default_quota >/dev/null 2>&1 || uci set portal.settings.default_quota='0'
uci -q get portal.settings.session_hours  >/dev/null 2>&1 || uci set portal.settings.session_hours='24'
uci commit portal

if ! crontab -l 2>/dev/null | grep -q '/usr/sbin/portal sync'; then
	{ crontab -l 2>/dev/null; echo '* * * * * /usr/sbin/portal sync >/dev/null 2>&1'; } | crontab -
fi

/etc/init.d/portal enable >/dev/null 2>&1 || true
/etc/init.d/portal restart

if ! uci -q get portal.settings.admin_hash >/dev/null 2>&1; then
	ADMINPW=$(printf '%s%s' "$(date +%s)" "$$" | sha256sum | cut -c1-8)
	/usr/sbin/portal adminpass "$ADMINPW"
	echo ""
	echo "  admin password: $ADMINPW"
	echo "  change it with: portal adminpass <new-password>"
	echo ""
fi

/usr/sbin/portal reload
/usr/sbin/portal status
echo "done. admin page: http://$(uci -q get network.lan.ipaddr | cut -d/ -f1):$(uci -q get portal.settings.port)/admin/"
TAIL
} > "$OUT"

chmod +x "$OUT"
echo "wrote $OUT ($(wc -l < "$OUT") lines, $(wc -c < "$OUT") bytes)"
