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
# Written with nft's own "meta skuid": Fly.io's kernel lacks the module behind `iptables -m owner`.
firewall() {  # <ip|ip6> <verdict> [rule for the tunnel SSH server]
    nft -f - <<NFT
table $1 slipgate
delete table $1 slipgate
table $1 slipgate {
    chain output {
        type filter hook output priority 0; policy accept;
        oifname != "lo" accept
        meta l4proto != tcp accept
        tcp flags & (fin | syn | rst | ack) != syn accept
        ${3:-}
        meta skuid != 0 $2
    }
}
NFT
}
# "reject" answers at once; "drop" is there for a kernel without the reject module.
for family in ip ip6; do
    ssh_rule=""
    [ "$family" = ip6 ] || ssh_rule="ip daddr 127.0.0.2 tcp dport 22 accept"
    firewall "$family" "reject with tcp reset" "$ssh_rule" || firewall "$family" drop "$ssh_rule" \
        || die "the $family firewall could not be set up, so SlipGate is not started."
done
echo "[slipgate] firewall ready: tunnel users cannot reach the services of this machine."

exec env -i PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin \
    $(env | grep -E '^SLIPGATE_[A-Z_]+=[^[:space:]]*$' || true) SLIPGATE=true \
    chroot "$ROOT" /entrypoint.sh
