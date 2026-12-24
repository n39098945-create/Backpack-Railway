#!/bin/bash
# Prepares the chroot SlipGate runs in and the firewall that keeps its users away from the other
# programs of this container, then starts slipgate/entrypoint.sh inside it.
set -euo pipefail
ROOT=/opt/slipgate
die() { echo "[slipgate] ERROR: $*" >&2; sleep 60; exit 1; }
[ -x "$ROOT/usr/local/bin/slipgate" ] || die "SlipGate is only built for amd64."

# Keys and the generated password live on the same volume as the panel.
mkdir -p /etc/x-ui/slipgate "$ROOT/data" "$ROOT/proc" "$ROOT/dev"
mountpoint -q "$ROOT/data" || mount -o bind /etc/x-ui/slipgate "$ROOT/data" || die "cannot mount the data folder (SlipGate runs on Fly.io only)."
mountpoint -q "$ROOT/proc" || mount -t proc proc "$ROOT/proc" || die "cannot mount /proc."
mountpoint -q "$ROOT/dev" || mount -o rbind /dev "$ROOT/dev" || die "cannot mount /dev."
cp /etc/hosts /etc/resolv.conf "$ROOT/etc/"

# SlipGate's SSH, SOCKS, SOAR and NaiveProxy users must not reach the panels on this machine.
# None of those processes is root; they may open one local connection only: the tunnel SSH server.
firewall() {
    local ipt=$1
    $ipt -N SLIPGATE 2>/dev/null || $ipt -F SLIPGATE || return 1
    if [ "${ipt%%6*}" = "$ipt" ]; then $ipt -A SLIPGATE -p tcp -d 127.0.0.2 --dport 22 -j RETURN || return 1; fi
    $ipt -A SLIPGATE -m owner ! --uid-owner 0 -j REJECT || return 1
    $ipt -C OUTPUT -o lo -p tcp --syn -j SLIPGATE 2>/dev/null || $ipt -A OUTPUT -o lo -p tcp --syn -j SLIPGATE
}
firewall iptables || firewall iptables-legacy || die "the firewall could not be set up, so SlipGate is not started."
firewall ip6tables || firewall ip6tables-legacy || die "the IPv6 firewall could not be set up, so SlipGate is not started."

exec env -i PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    $(env | grep -E '^SLIPGATE_[A-Z_]+=[^[:space:]]*$' || true) SLIPGATE=true \
    chroot "$ROOT" /entrypoint.sh
