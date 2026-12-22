#!/usr/bin/env bash
# Real test from outside Fly.io: DNS tunnel over UDP/53 straight to the app's IPv4, then a web
# request through it. Needs no domain delegation. Prints no secret (Actions logs can be public).
#   test.sh <ip> <app> <domain>
set -uo pipefail
# CI installs the tool only as `flyctl`; some computers only have `fly`.
FLY=$(command -v flyctl || command -v fly) || { echo "ERROR: flyctl is not installed" >&2; exit 1; }
fly() { "$FLY" "$@"; }
IP=$1 APP=$2 DOMAIN=$3
fail() { echo "FAIL: $*"; exit 1; }
read_file() { fly ssh console --app "$APP" -C "cat $1" 2>/dev/null | tr -d '\r' | grep -v '^Connecting' | tail -n 1; }

for i in $(seq 1 10); do
    PUB=$(read_file /data/server.pub); CREDS=$(read_file /data/creds)
    [[ $PUB =~ ^[0-9a-f]{64}$ && $CREDS == *:* ]] && break
    sleep 6
done
[[ $PUB =~ ^[0-9a-f]{64}$ ]] || fail "could not read the public key from the machine"
[[ $CREDS == *:* ]] || fail "could not read the credentials from the machine"
echo "::add-mask::${CREDS#*:}"
echo "::add-mask::$CREDS"

dnstt-client -udp "$IP:53" -pubkey "$PUB" "t.$DOMAIN" 127.0.0.1:7000 >client.log 2>&1 &
client=$!
trap 'kill $client 2>/dev/null' EXIT
sleep 3

ok=0
for _ in 1 2 3; do
    out=$(curl -sS -m 90 -x "socks5h://$CREDS@127.0.0.1:7000" https://api.ipify.org) && { ok=1; break; }
    sleep 10
done
[ $ok = 1 ] || { tail -n 15 client.log; fail "no answer through the tunnel"; }
echo "PASS: request went through the tunnel; exit address $out"

curl -sS -m 90 -o /dev/null -x "socks5h://${CREDS%%:*}:wrong-password@127.0.0.1:7000" https://api.ipify.org \
    && fail "a wrong password was accepted"
echo "PASS: wrong password refused"

curl -sS -m 180 -x "socks5h://$CREDS@127.0.0.1:7000" -o blob \
    -w 'PASS: downloaded %{size_download} bytes in %{time_total}s\n' \
    'https://speed.cloudflare.com/__down?bytes=200000' || fail "download through the tunnel"

# The path real users take: a public resolver finds this app through your NS record.
if [ "$DOMAIN" = example.com ]; then
    echo "SKIP: domain test (set the variable SLIPGATE_DOMAIN to your own domain)"
    exit 0
fi
kill $client 2>/dev/null; wait $client 2>/dev/null
dnstt-client -udp 8.8.8.8:53 -pubkey "$PUB" "t.$DOMAIN" 127.0.0.1:7000 >client.log 2>&1 &
client=$!
sleep 3
for _ in 1 2 3; do
    curl -sS -m 120 -o /dev/null -x "socks5h://$CREDS@127.0.0.1:7000" https://api.ipify.org \
        && { echo "PASS: works through a public resolver (NS delegation is correct)"; exit 0; }
    sleep 10
done
fail "no answer through a public resolver: check the records  A ns.$DOMAIN -> $IP  and  NS t.$DOMAIN -> ns.$DOMAIN"
