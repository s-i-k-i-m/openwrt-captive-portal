#!/bin/sh
set -u
Q="?dns=q80BAAABAAAAAAAAA3d3dwdleGFtcGxlA2NvbQAAAQAB"

echo "== doh.sb addresses"
IPS=$(nslookup doh.sb 127.0.0.1 2>/dev/null | awk '/^Address: /{print $2}' | grep -v ':')
echo "$IPS"

WORKING=""
for ip in $IPS; do
	code=$(curl -sS -m 6 -o /dev/null -w "%{http_code}" --resolve "doh.sb:443:$ip" "https://doh.sb/dns-query$Q" 2>/dev/null)
	echo "  $ip => $code"
	[ "$code" = "200" ] && [ -z "$WORKING" ] && WORKING="$ip"
done

if [ -z "$WORKING" ]; then
	echo "NO WORKING IP for doh.sb"
	exit 1
fi
echo "pinning doh.sb -> $WORKING"
sed -i '/doh\.sb/d' /etc/hosts
echo "$WORKING doh.sb" >> /etc/hosts

# second resolver instance (backup) on 5054
if ! uci show https-dns-proxy | grep -q "listen_port='5054'"; then
	uci add https-dns-proxy https-dns-proxy >/dev/null
	IDX=$(uci show https-dns-proxy | grep -o '@https-dns-proxy\[[0-9]*\]' | tail -1)
	uci set "$IDX.resolver_url='https://doh.sb/dns-query'"
	uci set "$IDX.bootstrap_dns='1.1.1.1,1.0.0.1'"
	uci set "$IDX.listen_port='5054'"
	uci set "$IDX.listen_addr='127.0.0.1'"
	uci set "$IDX.force_dns='0'"
	uci commit https-dns-proxy
fi

uci show https-dns-proxy

/etc/init.d/https-dns-proxy restart >/dev/null 2>&1
sleep 4
echo "== listeners"
netstat -lnp 2>/dev/null | grep -E "5053|5054"
