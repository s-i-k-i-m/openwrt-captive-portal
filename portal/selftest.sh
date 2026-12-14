#!/bin/sh
# selftest.sh - run the portal CLI against a throw-away fake root so the usage
# accounting / quota enforcement can be checked without a router.
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
T=$(mktemp -d)
mk() { mkdir -p "$T/$1"; }

mk bin; mk etc; mk nft; mk keys

# ---- stubs -------------------------------------------------------------
cat > "$T/bin/uci" <<EOF
#!/bin/sh
# uci -q get portal.settings.X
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
echo "\$*" >> "$T/keys/nft.log"
exit 0
EOF
printf '#!/bin/sh\nexit 0\n' > "$T/bin/logger"
printf '#!/bin/sh\nexit 0\n' > "$T/bin/ubus"
chmod +x "$T/bin"/*

# ---- portal copy with local paths --------------------------------------
sed -e "s#^BASEDIR=/etc/portal#BASEDIR=$T/etc#" \
    -e "s#^INCLUDE=/etc/nftables.d/89-portal.nft#INCLUDE=$T/nft/89-portal.nft#" \
    -e "s#^COUNTERS=/tmp/portal/counters#COUNTERS=$T/keys/counters#" \
    "$HERE/portal" > "$T/portal"
chmod +x "$T/portal"
P="$T/portal"
export PATH="$T/bin:$PATH"

ok() { printf 'ok   %s\n' "$1"; }
bad() { printf 'FAIL %s\n' "$1"; exit 1; }
has() { printf '%s' "$2" | grep -qF "$1"; }

echo "== accounts"
"$P" useradd ted secret 2GB >/dev/null
"$P" useradd ali other >/dev/null
line=$(grep '^ted:' "$T/etc/users")
[ "$(printf '%s' "$line" | cut -d: -f5)" = "2147483648" ] || bad "quota not stored ($line)"
ok "quota stored in users db"

"$P" useradd ted newsecret >/dev/null
[ "$(grep '^ted:' "$T/etc/users" | cut -d: -f5)" = "2147483648" ] || bad "quota lost on password change"
[ "$(grep -c '^ted:' "$T/etc/users")" = "1" ] || bad "duplicate user line"
ok "password change keeps quota"

echo "== usage metering"
printf 'ted 10:f6:0a:a7:c5:60 192.168.1.50 %s\n' "$(( $(date +%s) + 3600 ))" > "$T/etc/sessions/tok1"
printf 'elements = { 192.168.1.50 counter packets 12 bytes 1048576 }\n' > "$T/keys/nftset"
"$P" traffic >/dev/null
[ "$(awk '$1=="ted"{print $2}' "$T/etc/usage/users")" = "1048576" ] || bad "usage not billed"
[ "$(awk '$1=="10:f6:0a:a7:c5:60"{print $3}' "$T/etc/usage/devices")" = "1048576" ] || bad "device usage not billed"
ok "upload counted to user and device"

printf 'elements = { 192.168.1.50 counter packets 20 bytes 3145728 }\n' > "$T/keys/nftset"
"$P" traffic >/dev/null
[ "$(awk '$1=="ted"{print $2}' "$T/etc/usage/users")" = "3145728" ] || bad "delta not accumulated"
ok "second sample bills only the delta"

printf 'elements = { 192.168.1.50 counter packets 1 bytes 4096 }\n' > "$T/keys/nftset"
"$P" traffic >/dev/null
[ "$(awk '$1=="ted"{print $2}' "$T/etc/usage/users")" = "3149824" ] || bad "counter reset mishandled"
ok "counter reset after reload handled"

echo "== state output"
"$P" state | grep -q '^user|ted|3149824|2147483648|' || bad "state line wrong"
ok "state lines"

echo "== quota enforcement"
"$P" quota ted 1MB >/dev/null
: > "$T/keys/nft.log"
printf 'elements = { 192.168.1.50 counter packets 1 bytes 4096 }\n' > "$T/keys/nftset"
"$P" sync >/dev/null
[ "$(cut -d' ' -f5 "$T/etc/sessions/tok1")" = "over" ] || bad "session not marked over"
grep -q 'delete element inet fw4 portal_auth4' "$T/keys/nft.log" || bad "auth not withdrawn"
ok "over-quota session cut off"

"$P" users | grep -q '^ted.*0B' || bad "left column wrong"
ok "left column shows 0B"

echo "== login refused while over quota"
if "$P" login ted newsecret 192.168.1.50 >/dev/null 2>&1; then bad "login allowed over quota"; fi
ok "login refused (exit $?)"

echo "== admin password"
"$P" adminpass hunter2 >/dev/null
"$P" admincheck hunter2 || bad "admincheck rejects good password"
if "$P" admincheck wrong >/dev/null 2>&1; then bad "admincheck accepts bad password"; fi
ok "admin password hash"

echo "== reset"
"$P" reset ted >/dev/null
[ "$(awk '$1=="ted"{print $2}' "$T/etc/usage/users")" = "0" ] || bad "usage not reset"
[ -z "$(cut -d' ' -f5 "$T/etc/sessions/tok1")" ] || bad "over flag not cleared"
ok "reset clears usage and re-enables session"

echo "== delete"
"$P" userdel ali >/dev/null
grep -q '^ali:' "$T/etc/users" && bad "user not deleted"
ok "user deleted"

echo "== usage table"
"$P" devices
"$P" sessions
echo "all portal logic checks passed"
rm -rf "$T"
