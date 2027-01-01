#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
set -eu
umask 077
die() { echo "$*" >&2; exit 1; }
[ "$#" = 1 ] || die "usage: sh render.sh NEW_DIRECTORY"
out=$1
case "$out" in ''|-*) die "Invalid output directory" ;; esac
src=$(CDPATH= cd "$(dirname "$0")" && pwd)/templates
lan=${LAN_PREFIX:?Specify the first three IPv4 octets of the LAN}
cidr=${WG_CIDR:?Specify the local tunnel IPv4 address and prefix}
wan=${WAN_DEVICES:?Specify space-separated WAN interface names}
case "$lan$cidr" in *[!0-9./]*) die "Invalid network characters";; esac
awk -v lan="$lan" -v cidr="$cidr" '
function valid(s,n,  a,i){
 if (split(s,a,"[.]")!=n) return 0
 for(i=1;i<=n;i++) if(a[i]!~/^(0|[1-9][0-9]?[0-9]?)$/ || a[i]>255) return 0
 return 1
}
BEGIN {
 if (!valid(lan,3) || split(cidr,p,"/")!=2 || !valid(p[1],4) ||
     p[2]!~/^([1-9]|[12][0-9]|3[0-2])$/) exit 1
 if(lan!~/^(10[.]|192[.]168[.]|172[.](1[6-9]|2[0-9]|3[01])[.])/ || index(p[1],lan ".")==1) exit 1
}' || die "Invalid LAN or tunnel address"
set -f
devices=""
for dev in $wan; do
    case "$dev" in *[!a-zA-Z0-9_.-]*|-*|lo|br-lan|wg_us0) die "Invalid WAN name" ;; esac
    [ "${#dev}" -le 15 ] || die "WAN name too long"
    devices="${devices}${devices:+, }\"$dev\""
done
[ -n "$devices" ] || die "WAN list is empty"
re=$(printf '%s' "$lan" | sed 's/[.]/[.]/g')
mkdir "$out" || die "Use a new output directory"
set +f
for f in "$src"/etc/init.d/* "$src"/usr/local/sbin/* "$src"/usr/libexec/rpcd/* "$src"/www/luci-static/resources/view/qinglan/*; do
    dst="$out/${f#"$src"/}"
    mkdir -p "$(dirname "$dst")"
    sed -e "s|@LAN@|$lan|g" -e "s|@LAN_RE@|$re|g" -e "s|@WG_CIDR@|$cidr|g" -e "s|@WAN_SET@|$devices|g" "$f" > "$dst"
    case "$dst" in
        *.js) chmod 644 "$dst" ;;
        */qinglan_l3) chmod 755 "$dst" ;;
        *) sh -n "$dst"; chmod 755 "$dst" ;;
    esac
done
