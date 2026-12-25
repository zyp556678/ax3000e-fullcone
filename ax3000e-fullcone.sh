#!/bin/sh
# AX3000E Full Cone NAT hook for the stock Xiaomi firmware (fw3 / iptables).
# Installed as a fw3 include: runs after every firewall (re)load.

BASE=${AX3000E_FULLCONE_DIR:-/data/ax3000e-fullcone}
KO="$BASE/xt_FULLCONENAT.ko"
XTABLES_DIR="$BASE/xtables"
IPT="/usr/sbin/iptables -w 10"
WEB_CONF="/etc/nginx/conf.d/ax3000e-fullcone.conf"
WEB_SRC="$BASE/web/nginx.conf"

export XTABLES_LIBDIR="$XTABLES_DIR"

is_loaded() {
	grep -q '^xt_FULLCONENAT ' /proc/modules 2>/dev/null
}

wan_if() {
	local dev
	if [ -n "$WAN_IF" ]; then
		echo "$WAN_IF"
		return
	fi
	if [ -s "$BASE/wan_if" ]; then
		dev=$(cat "$BASE/wan_if")
		if [ -n "$dev" ]; then echo "$dev"; return; fi
	fi
	dev=$(/sbin/ip route show default 2>/dev/null | sed -n 's/.* dev \([^ ]*\).*/\1/p' | head -n 1)
	[ -n "$dev" ] || dev=$(uci -q get network.wan.ifname 2>/dev/null)
	[ -n "$dev" ] || dev=pppoe-wan
	echo "$dev"
}

ensure_web() {
	# /etc is a ramfs: put the nginx vhost back after every boot, without a router reboot.
	[ -f "$WEB_SRC" ] || return 0
	if [ -f "$WEB_CONF" ] && cmp -s "$WEB_SRC" "$WEB_CONF"; then
		return 0
	fi
	cp "$WEB_SRC" "$WEB_CONF" || return 1
	chmod 644 "$WEB_CONF"
	if /usr/sbin/nginx -t >/dev/null 2>&1; then
		/usr/sbin/nginx -s reload >/dev/null 2>&1 || true
	else
		echo "ax3000e-fullcone: nginx config test failed; UI not installed" >&2
		rm -f "$WEB_CONF"
		return 1
	fi
}

remove_rules() {
	local chain n i
	for chain in POSTROUTING PREROUTING; do
		i=0
		while [ "$i" -lt 20 ]; do
			n=$($IPT -t nat -L "$chain" --line-numbers -n 2>/dev/null | awk '/FULLCONENAT/ {print $1; exit}')
			[ -n "$n" ] || break
			$IPT -t nat -D "$chain" "$n" 2>/dev/null || break
			i=$((i + 1))
		done
	done
}

start() {
	if [ ! -f "$KO" ]; then
		echo "ax3000e-fullcone: missing $KO" >&2
		return 1
	fi
	if ! is_loaded; then
		/sbin/insmod "$KO" || {
			echo "ax3000e-fullcone: insmod failed" >&2
			return 1
		}
	fi

	local wan
	wan=$(wan_if)
	remove_rules
	# Must be the first rule in nat/POSTROUTING: fw3's catch-all MASQUERADE
	# sits later in zone_wan_postrouting and would otherwise match first.
	# -p udp is required by xt_FULLCONENAT (it only handles UDP).
	$IPT -t nat -I POSTROUTING 1 -p udp -o "$wan" -j FULLCONENAT || return 1
	# The upstream module also requires a PREROUTING rule to restore the
	# full-cone mapping for inbound packets: without it the result is still
	# port-restricted.
	$IPT -t nat -I PREROUTING 1 -p udp -i "$wan" -j FULLCONENAT || return 1
	ensure_web || true
	echo "ax3000e-fullcone: FULLCONENAT active on $wan (POSTROUTING + PREROUTING)"
	return 0
}

stop() {
	remove_rules
	is_loaded && /sbin/rmmod xt_FULLCONENAT 2>/dev/null
	return 0
}

status() {
	if is_loaded; then
		echo "module: xt_FULLCONENAT loaded"
	else
		echo "module: xt_FULLCONENAT NOT loaded"
	fi
	echo "wan: $(wan_if)"
	$IPT -t nat -L POSTROUTING -v -n --line-numbers 2>/dev/null | sed -n '1,8p'
	$IPT -t nat -L PREROUTING -v -n --line-numbers 2>/dev/null | sed -n '1,8p'
	[ -r /proc/xt_fullconenat ] && sed -n '1,8p' /proc/xt_fullconenat
}

case "${1:-start}" in
	start|reload|apply) start ;;
	stop) stop ;;
	status) status ;;
	web-setup) ensure_web ;;
	*) echo "usage: $0 {start|stop|status}" >&2; exit 2 ;;
esac
