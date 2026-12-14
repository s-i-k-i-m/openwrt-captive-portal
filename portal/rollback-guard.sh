#!/bin/sh
# rollback-guard.sh - safety net while the portal gate is being applied:
# if /tmp/portal-ok is not created within 10 minutes, remove the nft include
# and reload the firewall so the network goes back to open access.
i=0
while [ $i -lt 60 ]; do
	[ -f /tmp/portal-ok ] && exit 0
	sleep 10
	i=$((i + 1))
done
rm -f /etc/nftables.d/89-portal.nft
/etc/init.d/firewall reload
logger -t portal "guard: gate removed after timeout"
