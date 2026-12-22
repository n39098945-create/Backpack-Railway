#!/bin/bash
# Variables:
#   SLIPGATE          true to run
#   SLIPGATE_DOMAIN   your domain, e.g. example.com (the tunnel uses t.<domain>)
#   SLIPGATE_USER     optional (default: user1)
#   SLIPGATE_PASSWORD optional (default: generated once and kept on the volume)
set -euo pipefail
say() { echo "[slipgate] $*"; }
die() { say "ERROR: $*" >&2; exit 1; }

DATA=${SLIPGATE_DATA:-/data}
CONF=/etc/slipgate
# Fly.io delivers UDP only to this address; replies from 0.0.0.0 would carry the wrong source.
LISTEN=${SLIPGATE_LISTEN:-fly-global-services:53}

case "${SLIPGATE:-}" in
    true|1|yes|on) ;;
    *) say "SLIPGATE is not true - nothing runs."; exec sleep infinity ;;
esac
DOMAIN=$(printf '%s' "${SLIPGATE_DOMAIN:-}" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]')
DOMAIN=${DOMAIN%.}
[[ $DOMAIN =~ ^([a-z0-9-]+\.)+[a-z]{2,}$ ]] || die "SLIPGATE_DOMAIN is missing or not a domain name."
USER_NAME=${SLIPGATE_USER:-user1}
[[ $USER_NAME =~ ^[a-z][a-z0-9_-]{0,31}$ ]] || die "SLIPGATE_USER: lowercase letters, digits, _ and - only."

mkdir -p "$DATA" "$CONF"
chmod 700 "$DATA"
umask 077
if [ ! -s "$DATA/server.key" ] || [ ! -s "$DATA/server.pub" ]; then
    say "Creating the server key pair (kept on the volume)."
    dnstt-server -gen-key -privkey-file "$DATA/server.key" -pubkey-file "$DATA/server.pub" >/dev/null
fi
PUB=$(tr -d '[:space:]' < "$DATA/server.pub")

PASS=${SLIPGATE_PASSWORD:-}
if [ -z "$PASS" ]; then
    [ -s "$DATA/password" ] || head -c 512 /dev/urandom | tr -dc 'A-Za-z0-9' | cut -c1-24 > "$DATA/password"
    PASS=$(cat "$DATA/password")
fi
[[ $PASS =~ ^[A-Za-z0-9._@-]{8,64}$ ]] || die "SLIPGATE_PASSWORD: 8-64 characters from A-Z a-z 0-9 . _ @ -"
printf '%s:%s\n' "$USER_NAME" "$PASS" > "$DATA/creds"

cat > "$CONF/config.json" <<JSON
{
  "listen": {"address": "$LISTEN"},
  "tunnels": [{
    "tag": "dnstt", "transport": "dnstt", "backend": "socks", "domain": "t.$DOMAIN",
    "port": 5310, "enabled": true,
    "dnstt": {"mtu": 1232, "private_key": "$DATA/server.key", "public_key": "$PUB"}
  }],
  "backends": [{"tag": "socks", "type": "socks", "address": "127.0.0.1:1080", "socks": {}}],
  "users": [{"username": "$USER_NAME", "password": "$PASS"}],
  "route": {"mode": "single", "active": "dnstt", "default": "dnstt"}
}
JSON

say "DNS records:  A  ns.$DOMAIN -> this app's dedicated IPv4   |   NS  t.$DOMAIN -> ns.$DOMAIN"
say "Client configs (they contain the password):"
slipgate users configs </dev/null || say "WARNING: could not print the client configs."

slipgate socks serve --creds-file "$DATA/creds" &
dnstt-server -privkey-file "$DATA/server.key" -mtu 1232 "t.$DOMAIN" 127.0.0.1:5310 127.0.0.1:1080 &
slipgate dnsrouter serve &
# If any of the three stops, stop the container so the platform restarts it.
wait -n || true
die "a process stopped."
