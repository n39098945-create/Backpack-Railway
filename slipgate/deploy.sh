#!/usr/bin/env bash
# Creates (once) and deploys the SlipGate app: one machine, one volume, one dedicated IPv4.
# DNS tunnels use UDP 53, NaiveProxy uses TCP 443.
# The dedicated IPv4 is billed monthly. To remove everything: fly apps destroy <app>
set -euo pipefail
# CI installs the tool only as `flyctl`; some computers only have `fly`.
FLY=$(command -v flyctl || command -v fly) || { echo "ERROR: flyctl is not installed" >&2; exit 1; }
fly() { "$FLY" "$@"; }
cd "$(dirname "$0")"
die() { echo "ERROR: $*" >&2; exit 1; }
APP=${SLIPGATE_APP_NAME:?set SLIPGATE_APP_NAME}
REGION=${FLY_REGION:-fra}
: "${SLIPGATE_DOMAIN:?set SLIPGATE_DOMAIN}"

fly status --app "$APP" >/dev/null 2>&1 || fly apps create "$APP" --org "${FLY_ORG:-personal}"
grep -qw slipgate_data <<<"$(fly volumes list --app "$APP")" \
    || fly volumes create slipgate_data --app "$APP" --region "$REGION" --size 1 --yes

dedicated_ip() {
    fly ips list --app "$APP" --json | python3 -c '
import json, sys
for ip in json.load(sys.stdin) or []:
    d = {k.lower(): v for k, v in ip.items()}
    if str(d.get("type", "")).lower() == "v4":
        print(d.get("address", "")); break'
}
IP=$(dedicated_ip)
if [ -z "$IP" ]; then
    fly ips allocate-v4 --app "$APP" --yes
    IP=$(dedicated_ip)
fi
[ -n "$IP" ] || die "no dedicated IPv4 on $APP"

if [ -n "${SLIPGATE_PASSWORD:-}" ]; then
    fly secrets set --stage --app "$APP" "SLIPGATE_PASSWORD=$SLIPGATE_PASSWORD" >/dev/null
fi
sed -e "s|^app = .*|app = \"$APP\"|" -e "s|^primary_region = .*|primary_region = \"$REGION\"|" fly.toml > fly.deploy.toml
trap 'rm -f fly.deploy.toml' EXIT
fly deploy --config fly.deploy.toml --app "$APP" --remote-only --ha=false \
    --env "SLIPGATE=${SLIPGATE:-true}" --env "SLIPGATE_DOMAIN=$SLIPGATE_DOMAIN" \
    --env "SLIPGATE_DISABLE=${SLIPGATE_DISABLE:-}" --env "SLIPGATE_NAIVE_DOMAIN=${SLIPGATE_NAIVE_DOMAIN:-}"
echo "Dedicated IPv4: $IP"
[ -z "${GITHUB_OUTPUT:-}" ] || echo "ip=$IP" >> "$GITHUB_OUTPUT"
