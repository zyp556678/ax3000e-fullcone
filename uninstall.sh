#!/bin/sh
# Remove the firewall include and stop FULLCONENAT. Files stay in /data.

DST=/data/ax3000e-fullcone
uci -q delete firewall.ax3000e_fullcone 2>/dev/null || true
uci commit firewall
if [ -f /etc/nginx/conf.d/ax3000e-fullcone.conf ]; then
	rm -f /etc/nginx/conf.d/ax3000e-fullcone.conf
	/usr/sbin/nginx -t >/dev/null 2>&1 && /usr/sbin/nginx -s reload >/dev/null 2>&1 || true
fi
if [ -x "$DST/ax3000e-fullcone.sh" ]; then
	"$DST/ax3000e-fullcone.sh" stop
fi
/etc/init.d/firewall reload
echo "ax3000e-fullcone: uninstalled (files kept in $DST)"
