#!/bin/sh
# Install the AX3000E stock-firmware Full Cone NAT hook.
# Run on the router:  sh /tmp/ax3000e-fullcone-plugin/install.sh

set -e
SRC=$(cd "$(dirname "$0")" && pwd)
DST=/data/ax3000e-fullcone

mkdir -p "$DST/xtables"
cp "$SRC/ax3000e-fullcone.sh" "$DST/ax3000e-fullcone.sh"
cp "$SRC/xt_FULLCONENAT.ko" "$DST/xt_FULLCONENAT.ko"
cp "$SRC/xtables/libipt_FULLCONENAT.so" "$DST/xtables/libipt_FULLCONENAT.so"
mkdir -p "$DST/web/public"
cp "$SRC/web/index.html" "$DST/web/public/index.html"
cp "$SRC/web/fullcone.html" "$DST/web/public/fullcone.html"
cp "$SRC/web/api.lua" "$DST/web/api.lua"
cp "$SRC/web/nginx.conf" "$DST/web/nginx.conf"
if [ -s "$DST/web/.token" ]; then
    :
elif [ -s "$SRC/web/.token" ]; then
    cp "$SRC/web/.token" "$DST/web/.token"
else
    head -c 32 /dev/urandom | md5sum | cut -d' ' -f1 > "$DST/web/.token"
fi
cp "$SRC/uninstall.sh" "$DST/uninstall.sh"
cp "$SRC/README.md" "$SRC/SOURCE.md" "$SRC/VERIFICATION.md" "$SRC/VERSION" "$SRC/SSH.md" "$DST/"
chmod 755 "$DST/ax3000e-fullcone.sh" "$DST/uninstall.sh" "$DST/web/api.lua"
chmod 600 "$DST/web/.token"
[ -f "$DST/firewall.config.before" ] || cp /etc/config/firewall "$DST/firewall.config.before"

# Persist the WAN interface name for early boot use.
/sbin/ip route show default 2>/dev/null | sed -n 's/.* dev \([^ ]*\).*/\1/p' | head -n 1 > "$DST/wan_if"
[ -s "$DST/wan_if" ] || echo pppoe-wan > "$DST/wan_if"

# fw3 include: run this script after every firewall reload.
uci -q delete firewall.ax3000e_fullcone 2>/dev/null || true
uci set firewall.ax3000e_fullcone=include
uci set firewall.ax3000e_fullcone.type='script'
uci set firewall.ax3000e_fullcone.path="$DST/ax3000e-fullcone.sh"
uci set firewall.ax3000e_fullcone.enabled='1'
uci set firewall.ax3000e_fullcone.reload='1'
uci commit firewall

# Integrated persistent SSH (auto_ssh): restore SSH after every boot/firewall reload.
SSH_SRC="$SRC/third_party/lemoeo-AX6S/auto_ssh.sh"
SSH_DIR=/data/auto_ssh
if [ -f "$SSH_SRC" ]; then
    mkdir -p "$SSH_DIR"
    cp "$SSH_SRC" "$SSH_DIR/auto_ssh.sh"
    chmod 755 "$SSH_DIR/auto_ssh.sh"
    sh "$SSH_DIR/auto_ssh.sh" install
    uci -q set firewall.auto_ssh.reload='1'
    uci commit firewall
fi

/etc/init.d/firewall reload
sleep 2
"$DST/ax3000e-fullcone.sh" status
echo
echo "Web UI: http://192.168.31.1/ax3000e-fullcone/"
