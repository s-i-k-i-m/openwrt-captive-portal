#!/bin/sh
# sing-box compatibility wrapper for singbox-manager 0.3.0
#
# 1) The manager emits the legacy inbound field "sniff": true, removed in
#    sing-box 1.13; strip it (sniffing is a route rule action now).
# 2) The manager keeps route_rule / ruleset sections in UCI (geoip-ir,
#    geosite-ir, "Iran IPs direct", "Iran sites direct") but drops them from
#    the generated config, so those direct rules are re-injected here.
REAL=/usr/bin/sing-box
HEAD=/tmp/sing-box-route-head.$$

prev=""
cfg=""
for a in "$@"; do
	if [ "$prev" = "c" ]; then
		cfg="$a"
		break
	fi
	case "$a" in
		-c|--config) prev="c" ;;
	esac
done

if [ -n "$cfg" ] && [ -f "$cfg" ]; then
	sed -i '/"sniff": true,/d' "$cfg" 2>/dev/null

	if ! grep -q '"tag": "geosite-ir"' "$cfg" 2>/dev/null; then
		cat > "$HEAD" <<'EOF'
    "rule_set": [
      {"tag": "geoip-ir", "type": "local", "format": "binary", "path": "/etc/singbox-manager/rulesets/geoip-ir.srs"},
      {"tag": "geosite-ir", "type": "local", "format": "binary", "path": "/etc/singbox-manager/rulesets/geosite-ir.srs"}
    ],
    "rules": [
      {"action": "sniff"},
      {"rule_set": ["geosite-ir"], "outbound": "direct"},
      {"rule_set": ["geoip-ir"], "outbound": "direct"}
    ],
EOF
		sed -i '/^  "route": {$/r '"$HEAD" "$cfg" 2>/dev/null
	elif ! grep -q '"action": "sniff"' "$cfg" 2>/dev/null; then
		sed -i '/^    "rules": \[$/a\      {"action": "sniff"},' "$cfg" 2>/dev/null
	fi

	rm -f "$HEAD"
fi

exec "$REAL" "$@"
