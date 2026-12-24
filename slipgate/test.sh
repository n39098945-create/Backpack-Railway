#!/usr/bin/env bash
# Real test from outside Fly.io: every tunnel, straight to the app's IPv4 (no domain delegation
# needed), with a web request through it. Prints no secret (Actions logs can be public).
#   test.sh <ip> <app> [domain]     (domain and disabled tunnels default to what the app runs with)
# Clients on PATH: dnstt-client, vaydns-client, slipstream-client, soarfwd, sshpass.
set -uo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
# CI installs the tool only as `flyctl`; some computers only have `fly`.
FLY=$(command -v flyctl || command -v fly) || { echo "ERROR: flyctl is not installed" >&2; exit 1; }
fly() { "$FLY" "$@"; }
IP=$1 APP=$2 DOMAIN=${3:-}
DNS_PORT=${SLIPGATE_TEST_DNS_PORT:-53}
# What is fetched through the tunnels (overridable for a test without internet access).
URL=${SLIPGATE_TEST_URL:-https://api.ipify.org}
BIG_URL=${SLIPGATE_TEST_BIG_URL:-https://speed.cloudflare.com/__down?bytes=200000}
URL_HOST=${URL#*://}
URL_HOST=${URL_HOST%%/*}
fail() { echo "FAIL: $*"; exit 1; }
read_file() { fly ssh console --app "$APP" -C "cat $1" 2>/dev/null | tr -d '\r' | grep -v '^Connecting' | tail -n 1; }

for _ in $(seq 1 10); do
    PUB=$(read_file /etc/x-ui/slipgate/server.pub); SOAR_PUB=$(read_file /etc/x-ui/slipgate/soar.pub); CREDS=$(read_file /etc/x-ui/slipgate/creds)
    [[ $PUB =~ ^[0-9a-f]{64}$ && $SOAR_PUB == *= && $CREDS == *:* ]] && break
    sleep 6
done
[[ $PUB =~ ^[0-9a-f]{64}$ && $SOAR_PUB == *= && $CREDS == *:* ]] || {
    # Say why, from the machine itself. Only SlipGate's own lines: none of them holds a password.
    echo "--- SlipGate lines of the app's log ---"
    fly logs --app "$APP" --no-tail 2>&1 | grep -E '\[slipgate\]|iptables|ip6tables|mount:|spawned: .slipgate|exited: slipgate|slipgate entered' \
        | grep -v 'slipnet://' | tail -n 30
    echo "--- files in /etc/x-ui/slipgate ---"
    fly ssh console --app "$APP" -C "ls /etc/x-ui/slipgate" 2>&1 | tail -n 15
    echo "--- program status ---"
    fly ssh console --app "$APP" -C "supervisorctl status" 2>&1 | tail -n 10
    fail "could not read the keys and credentials from the machine"
}
echo "::add-mask::${CREDS#*:}"
echo "::add-mask::$CREDS"
USER_NAME=${CREDS%%:*}
PASS=${CREDS#*:}

DOMAIN=${DOMAIN:-$(read_file /etc/x-ui/slipgate/domain)}
NAIVE_DOMAIN=${SLIPGATE_NAIVE_DOMAIN:-$(read_file /etc/x-ui/slipgate/naive_domain)}
SLIPGATE_DISABLE=${SLIPGATE_DISABLE:-$(read_file /etc/x-ui/slipgate/disable)}
[ -n "$DOMAIN" ] || fail "could not read the domain from the machine"
NAIVE_DOMAIN=${NAIVE_DOMAIN:-$DOMAIN}

work=$(mktemp -d)
pids=()
stop() {
    if [ ${#pids[@]} -gt 0 ]; then
        kill "${pids[@]}" 2>/dev/null; sleep 1; kill -9 "${pids[@]}" 2>/dev/null; wait "${pids[@]}" 2>/dev/null
    fi
    pids=()
}
trap 'stop; rm -rf "$work"' EXIT
DISABLE=",$(printf '%s' "${SLIPGATE_DISABLE:-}" | tr '[:upper:] ' '[:lower:],'),"
enabled() { [[ $DISABLE != *",$1,"* && $DISABLE != *",${1%-*},"* ]]; }
SSH_OPTS=(-o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR
          -o PubkeyAuthentication=no -o NumberOfPasswordPrompts=1 -o ConnectTimeout=60
          -o ExitOnForwardFailure=yes)

# web <curl options...>: a small request, then a 200000-byte download, through the tunnel.
web() {
    local out
    for _ in 1 2 3; do
        out=$(curl -sS --noproxy '' -m 90 "$@" "$URL" 2>"$work/curl.log") && break
        out=""; sleep 5
    done
    [ -n "$out" ] || return 1
    size=$(curl -sS --noproxy '' -m 180 "$@" -o /dev/null -w '%{size_download}' "$BIG_URL" 2>>"$work/curl.log")
    [ "$size" = 200000 ] || return 1
    echo "      answer ${out:0:40}, 200000 bytes downloaded"
}

# dns_over_tcp <local port>: asks for the address of example.com, three tries.
dns_over_tcp() {
    python3 - "$1" <<'PY'
import socket, struct, sys, time
query = struct.pack(">HHHHHH", 0x1234, 0x0100, 1, 0, 0, 0) + b"\x07example\x03com\x00" + struct.pack(">HH", 1, 1)
for attempt in range(3):
    try:
        with socket.create_connection(("127.0.0.1", int(sys.argv[1])), timeout=90) as s:
            s.sendall(struct.pack(">H", len(query)) + query)
            data = s.recv(512)
            if len(data) > 4 and data[2:4] == b"\x12\x34":
                sys.exit(0)
    except OSError as error:
        print("dns:", error, file=sys.stderr)
    time.sleep(5)
sys.exit(1)
PY
}

# client <tag> <resolver>: local port 7000 leads into the tunnel.
client() {
    local tag=$1 r=$2 d
    case $tag in
        dnstt-socks) d=t ;; dnstt-ssh) d=ts ;; slipstream-socks) d=s ;; slipstream-ssh) d=ss ;;
        vaydns-socks) d=v ;; vaydns-ssh) d=vs ;; soar-direct) d=r ;; soar-ssh) d=rs ;;
    esac
    d=$d.$DOMAIN
    case $tag in
        dnstt-*) dnstt-client -udp "$r" -pubkey "$PUB" "$d" 127.0.0.1:7000 >"$work/client.log" 2>&1 & ;;
        vaydns-*) vaydns-client -udp "$r" -pubkey "$PUB" -domain "$d" -listen 127.0.0.1:7000 >"$work/client.log" 2>&1 & ;;
        slipstream-*) slipstream-client --resolver "$r" --domain "$d" --tcp-listen-port 7000 >"$work/client.log" 2>&1 & ;;
        soar-direct) soarfwd -zone "$d" -pubkey "$SOAR_PUB" -resolver "$r" -target "$URL_HOST:443" >"$work/client.log" 2>&1 & ;;
        soar-ssh) soarfwd -zone "$d" -pubkey "$SOAR_PUB" -resolver "$r" -target 127.0.0.2:22 >"$work/client.log" 2>&1 & ;;
    esac
    pids+=($!)
    sleep 3
}

# ssh_web <ssh options...>: log in, open a SOCKS port over SSH, use it.
ssh_web() {
    SSHPASS=$PASS sshpass -e ssh "${SSH_OPTS[@]}" -N -D 127.0.0.1:1081 "$@" >"$work/ssh.log" 2>&1 &
    pids+=($!)
    for _ in $(seq 1 60); do
        (: </dev/tcp/127.0.0.1/1081) 2>/dev/null && break
        sleep 1
    done
    web -x socks5h://127.0.0.1:1081
}

# one <tag> <resolver>
one() {
    local tag=$1 ip
    case $tag in
        dnstt-socks|slipstream-socks|vaydns-socks)
            client "$tag" "$2"
            web -x "socks5h://$CREDS@127.0.0.1:7000" || return 1
            ! curl -sS --noproxy '' -m 30 -o /dev/null -x "socks5h://$USER_NAME:wrong-password@127.0.0.1:7000" "$URL" 2>/dev/null \
                || { echo "      a wrong password was accepted"; return 1; } ;;
        soar-direct)
            client "$tag" "$2"
            ip=""
            for _ in 1 2 3; do
                ip=$(curl -sS --noproxy '' -m 90 --connect-to ${URL_HOST}:443:127.0.0.1:7000 "$URL" 2>"$work/curl.log") && break
                sleep 5
            done
            [ -n "$ip" ] || return 1
            echo "      exit address $ip"
            # The phone app looks names up with DNS over TCP through the same tunnel.
            soarfwd -zone "r.$DOMAIN" -pubkey "$SOAR_PUB" -resolver "$2" -target 8.8.8.8:53 -listen 127.0.0.1:7001 >>"$work/client.log" 2>&1 &
            pids+=($!)
            sleep 3
            dns_over_tcp 7001 2>>"$work/curl.log" || { echo "      DNS over TCP does not pass"; return 1; }
            echo "      DNS over TCP answered" ;;
        dnstt-ssh|slipstream-ssh|vaydns-ssh|soar-ssh)
            client "$tag" "$2"
            ssh_web -p 7000 "$USER_NAME@127.0.0.1" || return 1 ;;
        naive-socks)
            web --proxy "https://$CREDS@$NAIVE_DOMAIN:443" --resolve "$NAIVE_DOMAIN:443:$IP" "${NAIVE_CURL[@]}" || return 1
            ! curl -sS --noproxy '' -m 30 -o /dev/null --proxy "https://$USER_NAME:wrong-password@$NAIVE_DOMAIN:443" \
                --resolve "$NAIVE_DOMAIN:443:$IP" "${NAIVE_CURL[@]}" "$URL" 2>/dev/null \
                || { echo "      a wrong password was accepted"; return 1; } ;;
        naive-ssh)
            export NAIVE_AUTH=$CREDS
            ssh_web -o "ProxyCommand=python3 $HERE/test/connect.py $IP $NAIVE_DOMAIN $NAIVE_INSECURE %h %p" "$USER_NAME@127.0.0.2" || return 1 ;;
    esac
}

case $NAIVE_DOMAIN in
    example.com|*.example.com) NAIVE_INSECURE=1 NAIVE_CURL=(--proxy-insecure) ;;  # self-signed test certificate
    *) NAIVE_INSECURE=0 NAIVE_CURL=() ;;
esac

failed=()
run() {  # run <label> <tag> <resolver>
    if one "$2" "$3"; then
        echo "PASS: $1"
    else
        echo "FAIL: $1"
        for f in client.log ssh.log curl.log; do [ -s "$work/$f" ] && sed "s/$PASS/***/g; s/^/      $f: /" "$work/$f" | tail -n 6; done
        failed+=("$1")
    fi
    stop
    rm -f "$work"/*.log
}

# NaiveProxy needs a certificate, which a real domain only gets once its A record points here.
naive_ready() {
    [ "$NAIVE_INSECURE" = 1 ] && return 0
    grep -qx "$IP" <<<"$(getent ahostsv4 "$NAIVE_DOMAIN" | awk '{print $1}')" || return 1
    for _ in $(seq 1 18); do
        curl -sS --noproxy '*' -m 10 -o /dev/null --resolve "$NAIVE_DOMAIN:443:$IP" "https://$NAIVE_DOMAIN/" 2>/dev/null && return 0
        sleep 5
    done
    return 0  # let the tunnel test show the error
}

DNS="dnstt-socks dnstt-ssh slipstream-socks slipstream-ssh vaydns-socks vaydns-ssh soar-direct soar-ssh"
for tag in $DNS; do
    enabled "$tag" && run "$tag" "$tag" "$IP:$DNS_PORT"
done
for tag in naive-socks naive-ssh; do
    enabled "$tag" || continue
    if naive_ready; then run "$tag" "$tag" ""
    else echo "SKIP: $tag (add the record  A $NAIVE_DOMAIN -> $IP, then run again)"; fi
done

# The path real users take: a public resolver finds this app through your NS records.
if [ "$DOMAIN" = example.com ]; then
    echo "SKIP: domain test (give your own domain to check the DNS records)"
else
    for tag in $DNS; do
        enabled "$tag" && run "$tag through public resolver 8.8.8.8" "$tag" 8.8.8.8:53
    done
fi
[ ${#failed[@]} -eq 0 ] || fail "${#failed[@]} failed: ${failed[*]}"
echo "All tunnels that were tested passed."
