#!/bin/sh
set -u
uci set https-dns-proxy.@https-dns-proxy[1].resolver_url='https://doh.sb/dns-query'
uci set https-dns-proxy.@https-dns-proxy[1].bootstrap_dns='45.11.45.11,1.1.1.1'
uci set https-dns-proxy.@https-dns-proxy[1].listen_port='5054'
uci set https-dns-proxy.@https-dns-proxy[1].listen_addr='127.0.0.1'
uci set https-dns-proxy.@https-dns-proxy[1].force_dns='0'
uci commit https-dns-proxy
/etc/init.d/https-dns-proxy restart >/dev/null 2>&1
sleep 4
echo "== backup cmdline"
ps w | grep 5054 | grep -v grep
echo "== 5054 UDP test (primary disabled)"
uci set https-dns-proxy.@https-dns-proxy[0].enabled='0'
uci commit https-dns-proxy
/etc/init.d/https-dns-proxy restart >/dev/null 2>&1
/etc/init.d/dnsmasq restart >/dev/null 2>&1
sleep 5
netstat -lnp 2>/dev/null | grep -E "5053|5054"
echo -n "youtube via dnsmasq(backup only): "
nslookup -type=A www.youtube.com 127.0.0.1 2>/dev/null | awk '/^Address: /{print $2}' | tail -3 | tr '\n' ' '
echo
echo -n "example.com: "
nslookup -type=A example.com 127.0.0.1 2>/dev/null | awk '/^Address: /{print $2}' | tail -2 | tr '\n' ' '
echo
echo "== restoring primary"
uci set https-dns-proxy.@https-dns-proxy[0].enabled='1'
uci commit https-dns-proxy
/etc/init.d/https-dns-proxy restart >/dev/null 2>&1
/etc/init.d/dnsmasq restart >/dev/null 2>&1
sleep 5
netstat -lnp 2>/dev/null | grep -E "5053|5054"
echo -n "youtube normal: "
nslookup -type=A www.youtube.com 127.0.0.1 2>/dev/null | awk '/^Address: /{print $2}' | tail -3 | tr '\n' ' '
echo
