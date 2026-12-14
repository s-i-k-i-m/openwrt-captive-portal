#!/bin/sh
set -u
echo "===== FAILOVER TEST: blackhole 5053 (simulates 1.1.1.1 blocked)"
nft add table inet fbtest
nft 'add chain inet fbtest output { type filter hook output priority -50 ; }'
nft add rule inet fbtest output ip daddr 127.0.0.1 udp dport 5053 drop
nft add rule inet fbtest output ip daddr 127.0.0.1 tcp dport 5053 drop
sleep 1
echo -n "www.youtube.com via backup => "
nslookup -type=A www.youtube.com 127.0.0.1 2>/dev/null | awk '/^Address: /{print $2}' | tail -2 | tr '\n' ' '
echo
echo -n "i.ytimg.com via backup => "
nslookup -type=A i.ytimg.com 127.0.0.1 2>/dev/null | awk '/^Address: /{print $2}' | tail -2 | tr '\n' ' '
echo
nft delete table inet fbtest
echo "blackhole removed"

echo "===== ENABLE TPROXY"
uci set singbox-manager.transparent.default_mode='tproxy'
uci commit singbox-manager
ubus call singbox.manager reload >/dev/null 2>&1
sleep 12
ubus call singbox.manager status 2>&1 | grep -E "manager_paused|\"running\"|sing_box_pid|tproxy_enabled|dns_hijack|nftables_include"
echo "== listeners"
netstat -lnp 2>/dev/null | grep -E "2080|7893|9090"
echo "== inbounds"
grep -nE '"type": "(tproxy|mixed|redirect)"|"listen_port"|"network"' /var/run/sing-box/config.json | head -20
echo "== nft include"
cat /etc/nftables.d/90-singbox-manager.nft 2>/dev/null
echo "== nft tables"
nft list tables 2>/dev/null
