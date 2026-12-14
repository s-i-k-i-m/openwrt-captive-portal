#!/bin/sh
# install.sh - install or upgrade the login portal on the router
#
#   ./install.sh            install/upgrade, keep existing accounts
#   ./install.sh <name>     also create account <name> if it does not exist yet
#
# Router defaults can be overridden:  ROUTER=root@192.168.1.1 KEY=~/.ssh/key ./install.sh
set -e

ROUTER=${ROUTER:-root@192.168.1.1}
KEY=${KEY:-$HOME/.ssh/id_ed25519_router}
SSHOPT="-i $KEY -o BatchMode=yes -o StrictHostKeyChecking=no"
NEWUSER=$1

HERE=$(cd "$(dirname "$0")" && pwd)

# files are pushed over the ssh channel itself: this router has no sftp-server,
# so scp fails there. Works on plain LAN with no internet.
put() {
	ssh $SSHOPT "$ROUTER" "cat > /tmp/pstage/$2" < "$HERE/$1"
}

echo "== staging files on $ROUTER"
ssh $SSHOPT "$ROUTER" 'rm -rf /tmp/pstage; mkdir -p /tmp/pstage'
put portal               portal
put cgi-bin/api          api
put cgi-bin/admin        admin.cgi
put www/index.html       index.html
put www/admin/index.html admin.html
put init.d/portal        portal.init
put lib/urldecode.awk    urldecode.awk

echo "== installing"
ssh $SSHOPT "$ROUTER" "sh -s '$NEWUSER'" <<'REMOTE'
set -e
NEWUSER=$1

mkdir -p /www-portal/cgi-bin /www-portal/admin /usr/lib/portal /etc/portal/sessions /etc/portal/usage
chmod 700 /etc/portal /etc/portal/sessions /etc/portal/usage

cp -f /tmp/pstage/portal            /usr/sbin/portal
cp -f /tmp/pstage/api               /www-portal/cgi-bin/api
cp -f /tmp/pstage/admin.cgi         /www-portal/cgi-bin/admin
cp -f /tmp/pstage/index.html        /www-portal/index.html
cp -f /tmp/pstage/admin.html        /www-portal/admin/index.html
cp -f /tmp/pstage/portal.init       /etc/init.d/portal
cp -f /tmp/pstage/urldecode.awk     /usr/lib/portal/urldecode.awk
chmod 755 /usr/sbin/portal /www-portal/cgi-bin/api /www-portal/cgi-bin/admin /etc/init.d/portal
chmod 644 /www-portal/index.html /www-portal/admin/index.html /usr/lib/portal/urldecode.awk
rm -rf /tmp/pstage

if [ ! -f /etc/config/portal ]; then
	cat > /etc/config/portal <<'EOF'
config portal 'settings'
	option enabled '1'
	option port '8081'
	option session_hours '24'
	option default_quota '0'
	option drop_on_disconnect '1'
EOF
fi
# defaults for installs that predate the quota feature
uci -q get portal.settings.default_quota >/dev/null 2>&1 || uci set portal.settings.default_quota='0'
uci -q get portal.settings.session_hours  >/dev/null 2>&1 || uci set portal.settings.session_hours='24'
# a session ends when its device leaves, so reconnecting shows the portal again
uci -q get portal.settings.drop_on_disconnect >/dev/null 2>&1 || uci set portal.settings.drop_on_disconnect='1'
uci commit portal

if ! crontab -l 2>/dev/null | grep -q '/usr/sbin/portal sync'; then
	{ crontab -l 2>/dev/null; echo '* * * * * /usr/sbin/portal sync >/dev/null 2>&1'; } | crontab -
fi

/etc/init.d/portal enable >/dev/null 2>&1 || true
/etc/init.d/portal restart

if [ -n "$NEWUSER" ] && ! grep -q "^$NEWUSER:" /etc/portal/users 2>/dev/null; then
	/usr/sbin/portal useradd "$NEWUSER"
fi

# admin page password: generated once, printed only here
if ! uci -q get portal.settings.admin_hash >/dev/null 2>&1; then
	ADMINPW=$(tr -d '-' < /proc/sys/kernel/random/uuid | cut -c1-10)
	/usr/sbin/portal adminpass "$ADMINPW"
	echo "admin password: $ADMINPW"
fi

/usr/sbin/portal reload
/usr/sbin/portal status
REMOTE
