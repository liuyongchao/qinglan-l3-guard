#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Overlay for an existing Qinglan L3 installation. No service restarts.
set -eu
umask 077
cd "$(dirname "$0")"
case "${1:-}" in --check|--install) ;; *) echo 'Usage: sh install.sh --check | --install' >&2; exit 2;; esac
[ -f /etc/openwrt_release ] && [ "$(id -u)" = 0 ] || { echo 'Run as root on OpenWrt' >&2; exit 1; }
for cmd in ucode uci ip wg nft flock xtables-legacy-multi sing-box nslookup; do
    command -v "$cmd" >/dev/null || { echo "Missing: $cmd" >&2; exit 1; }
done
for required in /usr/libexec/rpcd/qinglan_l3 /www/luci-static/resources/view/qinglan/l3_tunnel.js /etc/init.d/l3-tunnel /usr/local/sbin/l3-switch /etc/l3-tunnel/enabled-clients.txt /etc/l3-tunnel/wg_us0.conf /etc/l3-tunnel/sing-box.json; do
    [ -f "$required" ] || { echo "Missing: $required" >&2; exit 1; }
done
ip -4 addr show dev br-lan | grep -Fq "inet ${LAN_PREFIX:?}.1/24 " || { echo 'Check LAN_PREFIX and br-lan' >&2; exit 1; }
xtables-legacy-multi iptables -S >/dev/null
stage=$(mktemp -d /tmp/ql-render.XXXXXX)
trap 'cd /; find "$stage" -type f -exec unlink {} \; ; find "$stage" -depth -type d -exec rmdir {} \;' EXIT
sh render.sh "$stage/out"
"$stage/out/usr/libexec/rpcd/qinglan_l3" list >/dev/null
"$stage/out/usr/local/sbin/l3-members" >/dev/null || { echo 'Fix missing or ambiguous DHCP reservations first' >&2; exit 1; }
[ "$1" = --install ] || { echo 'Preflight OK'; exit 0; }
exec 9>/var/lock/l3-switch.lock
flock -w 15 9
backup=$(mktemp -d /root/ql-before.XXXXXX)
echo "Backup: $backup"
cd "$stage/out"
find . -type f > "$stage/files"
while read -r f; do
    if [ -e "/$f" ]; then
        mkdir -p "$backup/$(dirname "$f")"
        cp -p "/$f" "$backup/$f"
    else
        echo "/$f" >> "$backup/added-files"
    fi
done < "$stage/files"
while read -r f; do
    mkdir -p "/$(dirname "$f")"
    cp -p "$f" "/$f.ql-new"
    mv "/$f.ql-new" "/$f"
done < "$stage/files"
cd /
echo 'Files installed. Follow the activation and verification steps in README.md.'
