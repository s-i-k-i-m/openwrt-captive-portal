#!/bin/sh
# selftest-admin.sh - exercise the admin and client CGI endpoints against the
# fake root built by selftest.sh (same stubs, no router needed).
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
T=$(mktemp -d)
mk() { mkdir -p "$T/$1"; }
mk bin; mk etc; mk nft; mk keys; mk state

cat > "$T/bin/uci" <<EOF
#!/bin/sh
[ "\$1" = "-q" ] && shift
case "\$1" in
set)
	_k=\${2%%=*}; _v=\${2#*=}
	case "\$_k" in
		portal.settings.admin_salt) echo "\$_v" > "$T/keys/admin_salt" ;;
		portal.settings.admin_hash) echo "\$_v" > "$T/keys/admin_hash" ;;
	esac
	exit 0 ;;
commit) exit 0 ;;
get) ;;
*) exit 0 ;;
esac
case "\$2" in
	portal.settings.enabled) cat "$T/keys/enabled" 2>/dev/null || echo 1 ;;
	portal.settings.port) echo 8081 ;;
	portal.settings.default_quota) cat "$T/keys/default_quota" 2>/dev/null || echo 0 ;;
	portal.settings.admin_salt) cat "$T/keys/admin_salt" 2>/dev/null ;;
	portal.settings.admin_hash) cat "$T/keys/admin_hash" 2>/dev/null ;;
	network.lan.ipaddr) echo 192.168.1.1/24 ;;
	*) exit 1 ;;
esac
EOF
cat > "$T/bin/nft" <<EOF
#!/bin/sh
case "\$*" in
	"list set inet fw4 portal_usage4") cat "$T/keys/nftset" 2>/dev/null ;;
esac
exit 0
EOF
printf '#!/bin/sh\nexit 0\n' > "$T/bin/logger"
printf '#!/bin/sh\nexit 0\n' > "$T/bin/ubus"
chmod +x "$T/bin"/*

sed -e "s#^BASEDIR=/etc/portal#BASEDIR=$T/etc#" \
    -e "s#^INCLUDE=/etc/nftables.d/89-portal.nft#INCLUDE=$T/nft/89-portal.nft#" \
    -e "s#^COUNTERS=/tmp/portal/counters#COUNTERS=$T/keys/counters#" \
    "$HERE/portal" > "$T/portal"
chmod +x "$T/portal"

cp "$HERE/lib/urldecode.awk" "$T/urldecode.awk"
for f in api admin; do
	sed -e "s#^PORTAL=/usr/sbin/portal#PORTAL=$T/portal#" \
	    -e "s#^DECODER=/usr/lib/portal/urldecode.awk#DECODER=$T/urldecode.awk#" \
	    -e "s#^STATE=/tmp/portal#STATE=$T/state#" \
	    -e "s#^PATH=/usr/sbin:/usr/bin:/sbin:/bin#PATH=$T/bin:/usr/sbin:/usr/bin:/sbin:/bin#" \
	    "$HERE/cgi-bin/$f" > "$T/$f.cgi"
	chmod +x "$T/$f.cgi"
done
export PATH="$T/bin:$PATH"

ok() { printf 'ok   %s\n' "$1"; }
bad() { printf 'FAIL %s\n' "$1"; exit 1; }
has() { printf '%s' "$2" | grep -qF "$1"; }

call() { # cgi method qs body cookie
	_b=$3
	printf '%s' "$_b" | {
		REQUEST_METHOD=$2 QUERY_STRING=$1 HTTP_COOKIE=${4:-} REMOTE_ADDR=192.168.1.50 \
		CONTENT_LENGTH=${#_b} sh "$T/$5.cgi"
	} | tr -d '\r'
}

echo "== admin auth"
"$T/portal" adminpass hunter2 >/dev/null
out=$(call "action=state" GET "" "" admin)
has 'auth-required' "$out" || bad "state without login ($out)"
ok "state refused without cookie"

out=$(call "action=login" POST "pass=wrong" "" admin)
has 'bad-password' "$out" || bad "bad password accepted ($out)"
ok "bad admin password refused"

out=$(call "action=login" POST "pass=hunter2" "" admin)
tok=$(printf '%s' "$out" | sed -n 's/.*portal_admin=\([0-9a-f]\{16,64\}\).*/\1/p' | head -1)
[ -n "$tok" ] || bad "no admin cookie ($out)"
has '"ok":true' "$out" || bad "admin login not ok ($out)"
ok "admin login sets cookie"

echo "== admin actions"
out=$(call "action=create" POST "user=reza&pass=rezapw&quota=500MB" "portal_admin=$tok" admin)
has '"ok":true' "$out" || bad "create failed ($out)"
grep -q '^reza:' "$T/etc/users" || bad "user not written"
[ "$(grep '^reza:' "$T/etc/users" | cut -d: -f5)" = "524288000" ] || bad "quota not converted"
ok "create user with 500MB cap"

out=$(call "action=create" POST "user=bad name&pass=x&quota=1GB" "portal_admin=$tok" admin)
has 'invalid-user' "$out" || bad "invalid user accepted ($out)"
out=$(call "action=setquota" POST "user=reza&quota=xyz" "portal_admin=$tok" admin)
has 'invalid-quota' "$out" || bad "bad quota accepted ($out)"
ok "input validation"

out=$(call "action=setquota" POST "user=reza&quota=1GB" "portal_admin=$tok" admin)
has '"ok":true' "$out" || bad "setquota failed ($out)"
ok "quota updated"

printf 'elements = { 192.168.1.50 counter packets 3 bytes 200000 } \n' > "$T/keys/nftset"
"$T/portal" login reza rezapw 192.168.1.50 >/dev/null
"$T/portal" sync >/dev/null
out=$(call "action=state" GET "" "portal_admin=$tok" admin)
has '"name":"reza"' "$out" || bad "user missing in state ($out)"
has '"used":200000' "$out" || bad "usage missing in state ($out)"
ok "state reports usage"

echo "== client portal api"
out=$(call "action=status" GET "" "" api)
has '"logged_in":false' "$out" || bad "status signed-out wrong ($out)"
ok "client status signed out"

out=$(call "action=login" POST "user=reza&pass=nope" "" api)
has 'bad-credentials' "$out" || bad "client bad password accepted ($out)"
ok "client bad password refused"

out=$(call "action=login" POST "user=reza&pass=rezapw" "" api)
has '"used":200000' "$out" || bad "login response lacks usage ($out)"
has '"quota":1073741824' "$out" || bad "login response lacks quota ($out)"
tok2=$(printf '%s' "$out" | sed -n 's/.*portal=\([0-9a-f]\{16,64\}\).*/\1/p' | head -1)
[ -n "$tok2" ] || bad "no client cookie ($out)"
ok "client login returns used/quota/left"

out=$(call "action=status" GET "" "portal=$tok2" api)
has '"logged_in":true' "$out" || bad "client status wrong ($out)"
has '"left":1073541824' "$out" || bad "left value wrong ($out)"
ok "client status shows remaining"

echo "== quota cut-off end to end"
out=$(call "action=setquota" POST "user=reza&quota=1MB" "portal_admin=$tok" admin)
printf 'elements = { 192.168.1.50 counter packets 5 bytes 2000000 } \n' > "$T/keys/nftset"
"$T/portal" sync >/dev/null
out=$(call "action=status" GET "" "portal=$tok2" api)
has '"over":1' "$out" || bad "over flag not reported ($out)"
ok "portal reports over-quota"

out=$(call "action=login" POST "user=reza&pass=rezapw" "" api)
has 'quota-exceeded' "$out" || bad "login not blocked ($out)"
ok "login blocked while over quota"

out=$(call "action=reset" POST "user=reza" "portal_admin=$tok" admin)
has '"ok":true' "$out" || bad "reset failed ($out)"
out=$(call "action=status" GET "" "portal=$tok2" api)
has '"over":0' "$out" || bad "reset did not re-enable ($out)"
ok "admin reset re-enables device"

echo "== gate + delete"
out=$(call "action=gate" POST "on=0" "portal_admin=$tok" admin)
has '"ok":true' "$out" || bad "gate off failed ($out)"
out=$(call "action=gate" POST "on=1" "portal_admin=$tok" admin)
ok "gate toggle"

out=$(call "action=delete" POST "user=reza" "portal_admin=$tok" admin)
has '"ok":true' "$out" || bad "delete failed ($out)"
grep -q '^reza:' "$T/etc/users" && bad "user still present"
ok "delete user"

out=$(call "action=state" GET "" "portal_admin=deadbeef" admin)
has 'auth-required' "$out" || bad "forged cookie accepted ($out)"
ok "forged admin cookie refused"

echo "all CGI checks passed"
rm -rf "$T"
