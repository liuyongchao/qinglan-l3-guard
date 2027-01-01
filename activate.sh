#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
set -eu
cd /etc/l3-tunnel
for f in wg_us0.conf sing-box.json; do
    if [ ! -s "$f" ] || grep -Eq '<[A-Z_]+>|203\.0\.113\.|198\.51\.100\.' "$f"; then
        echo "Configure /etc/l3-tunnel/$f first" >&2
        exit 1
    fi
done
chmod 600 wg_us0.conf sing-box.json
sing-box check -c /etc/l3-tunnel/sing-box.json
/usr/local/sbin/l3-members >/dev/null
/usr/local/sbin/l3-guard test
dnsmasq --test -C /etc/l3-tunnel/direct-dnsmasq.conf
for svc in l3-guard l3-events l3-tunnel l3-direct-dns; do
    /etc/init.d/"$svc" restart
    /etc/init.d/"$svc" enable
done
if [ "${ENABLE_THEME:-0}" = 1 ]; then
    uci set /etc/config/luci.main.mediaurlbase=/luci-static/qinglan
fi
for f in /tmp/luci-indexcache* /tmp/luci-modulecache*; do
    if [ -f "$f" ]; then rm "$f"; fi
done
/etc/init.d/rpcd restart
/usr/local/sbin/l3-dual audit
/usr/local/sbin/l3-health test
echo 'Check the tunnel handshake and client routing in LuCI.'
