#!/bin/sh
set -u
# stop the manually started backup instance
for p in $(ps w | awk '/https-dns-proxy/ && /doh\.sb/ && !/awk/ {print $1}'); do
	kill "$p" 2>/dev/null
done
sleep 1

uci set https-dns-proxy.@https-dns-proxy[0].enabled='1'
uci set https-dns-proxy.@https-dns-proxy[1].enabled='1'
uci commit https-dns-proxy
/etc/init.d/https-dns-proxy restart >/dev/null 2>&1
sleep 5

# force dnsmasq to use only the local DoH proxies
uci set dhcp.@dnsmasq[0].noresolv='1'
uci set dhcp.@dnsmasq[0].logqueries='0'
uci -q delete dhcp.@dnsmasq[0].resolvfile
uci commit dhcp
/etc/init.d/dnsmasq restart >/dev/null 2>&1
sleep 4

echo "== instances"
ps w | grep https-dns-proxy | grep -v grep
echo "== runtime dnsmasq upstreams"
grep -E "^server=|^no-resolv|^resolv-file" /var/etc/dnsmasq.conf.*
echo "== uci"
uci show dhcp | grep -E "noresolv|server"
echo "== resolve"
for d in www.youtube.com i.ytimg.com www.instagram.com x.com; do
	echo -n "$d => "
	nslookup -type=A "$d" 127.0.0.1 2>/dev/null | awk '/^Address: /{print $2}' | tail -2 | tr '\n' ' '
	echo
done
