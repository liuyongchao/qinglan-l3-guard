#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
set -eu
umask 077
root=$(CDPATH= cd "$(dirname "$0")" && pwd)
die() { echo "$*" >&2; exit 1; }
stage() {
    sh "$root/render.sh" "$1"
    cp -R "$root/assets/." "$1/"
    chmod 755 "$1/usr/libexec/luci-theme-qinglan/register"
    mkdir -p "$1/etc/l3-tunnel"
    cp "$root"/examples/*.example "$1/etc/l3-tunnel/"
    reverse=$(printf '%s' "$LAN_PREFIX" | awk -F '[.]' '{print $3 "." $2 "." $1}')
    sed "s/1[.]168[.]192[.]in-addr/$reverse.in-addr/" "$root/examples/direct-dnsmasq.conf" > "$1/etc/l3-tunnel/direct-dnsmasq.conf"
    for f in enabled-clients.txt direct-clients.txt bypass-ips.txt chnroute.txt direct-guard-nftset.conf; do
        : > "$1/etc/l3-tunnel/$f"
    done
}
case "${1:-}" in
    --stage) [ "$#" = 2 ] || die 'Specify a new staging directory'; stage "$2"; exit ;;
    --check|--install) ;;
    *) die 'Usage: sh install.sh --check | --install | --stage NEW_DIRECTORY' ;;
esac
[ -f /etc/openwrt_release ] && [ "$(id -u)" = 0 ] || die 'Run on OpenWrt as root'
[ -f /etc/config/luci ] && [ -x /etc/init.d/rpcd ] || die 'Install LuCI first'
for cmd in ucode uci ip nft fw4 flock wg xtables-legacy-multi sing-box nslookup dnsmasq mkfifo; do
    command -v "$cmd" >/dev/null || die "Missing: $cmd"
done
ip -4 addr show dev br-lan | grep -Fq "inet ${LAN_PREFIX:?}.1/24 " || die 'Check LAN_PREFIX and br-lan'
xtables-legacy-multi iptables -S >/dev/null
nft list chain inet fw4 forward_lan >/dev/null
work=$(mktemp -d /tmp/ql-render.XXXXXX)
trap 'cd /; find "$work" -type f -exec rm {} \; ; find "$work" -depth -type d -exec rmdir {} \;' EXIT
stage "$work/out"
cd "$work/out"
./usr/libexec/rpcd/qinglan_l3 list >/dev/null
if [ -f /etc/l3-tunnel/enabled-clients.txt ]; then
    ./usr/local/sbin/l3-members >/dev/null || die 'Missing or ambiguous DHCP reservations'
fi
[ "$1" = --install ] || { echo 'Preflight OK'; exit 0; }
exec 9>/var/lock/l3-switch.lock
flock -w 15 9
backup=$(mktemp -d /root/ql-before.XXXXXX)
echo "Backup: $backup"
cp -p /etc/config/luci "$backup/luci.before"
find . -type f > "$work/files"
while read -r f; do
    target="/${f#./}"
    case "$target" in /etc/l3-tunnel/*) [ ! -e "$target" ] || continue ;; esac
    if [ -e "$target" ]; then
        mkdir -p "$backup/$(dirname "$f")"
        cp -p "$target" "$backup/$f"
    else
        echo "$target" >> "$backup/added-files"
    fi
done < "$work/files"
mkdir -p /etc/l3-tunnel
while read -r f; do
    target="/${f#./}"
    case "$target" in /etc/l3-tunnel/*) [ ! -e "$target" ] || continue ;; esac
    (umask 022; mkdir -p "$(dirname "$target")")
    cp "$f" "$target.ql-new"
    case "$target" in
        /etc/l3-tunnel/*) chmod 600 "$target.ql-new" ;;
        /etc/init.d/*|/usr/local/sbin/*|/usr/libexec/*) chmod 755 "$target.ql-new" ;;
        *) chmod 644 "$target.ql-new" ;;
    esac
    mv "$target.ql-new" "$target"
done < "$work/files"
/bin/sh /usr/libexec/luci-theme-qinglan/register
echo 'Files installed. Configure /etc/l3-tunnel and run sh activate.sh as documented.'
