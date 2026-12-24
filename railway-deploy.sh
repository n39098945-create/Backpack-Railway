#!/usr/bin/env bash
# Deploys this project to Railway in one go: finds or creates the project, the service and its
# volume, sets the variables, uploads and builds this folder, and gives the service a domain.
# Safe to run again: what exists is reused, and a variable you leave empty keeps its value.
#
# The GitHub Action in .github/workflows/railway-deploy.yml runs this script; you can also run it
# yourself:  RAILWAY_API_TOKEN=... TUNNEL_LINK='backpack://...' bash railway-deploy.sh
#
# Needs the Railway CLI (npm i -g @railway/cli), python3, and RAILWAY_API_TOKEN: an ACCOUNT token
# (railway.com -> Account Settings -> Tokens, "No workspace"). A project token is not enough.
#
# Settings, all through environment variables (the README explains each one):
#   TUNNEL_LINK, TEST_LINK, PANEL_PASSWORD, PANEL_PORT, XRAY_PANEL, BACKPACK_WEBUI,
#   BACKPACK_MONITOR, REBECCA_NODE_BUNDLE, REBECCA_NODE_PORT, REBECCA_NODE_PUBLIC,
#   REBECCA_NODE_TO_MASTER, REBECCA_CONTROL_BOOTSTRAP   set on the service
#   RAILWAY_PROJECT     project name (default: backpack-<repository owner>)
#   RAILWAY_SERVICE     service name (default: backpack)
#   RAILWAY_WORKSPACE   workspace name or ID; needed only to CREATE a project when you have several
#   DOMAIN_PORT         7777 (BackPack panel) or 2053 (3x-ui). Default: 7777 for a new domain,
#                       an existing domain is left as it is.
#
# SlipGate is not available on Railway (its DNS tunnels need public UDP).

set -euo pipefail

say() { printf '%s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 1; }

cd "$(dirname "$0")"

RW=$(command -v railway || true)
[ -n "$RW" ] || die "the Railway CLI is not installed: npm i -g @railway/cli"
command -v python3 >/dev/null 2>&1 || die "python3 is not installed."
[ -n "${RAILWAY_API_TOKEN:-}" ] || die "RAILWAY_API_TOKEN is empty (an account token: Account Settings -> Tokens)."
# The CLI would prefer a project token over the account token.
unset RAILWAY_TOKEN

lower() { printf '%s' "$1" | tr -d "[:space:]\"'" | tr '[:upper:]' '[:lower:]'; }
valid_port() { [[ $1 =~ ^[0-9]{1,5}$ ]] && [ "$1" -ge 1 ] && [ "$1" -le 65535 ]; }

case "$(lower "${XRAY_PANEL:-}")" in
    '') ;;
    sanaei|3x-ui|3xui|x-ui|xui) XRAY_PANEL=sanaei ;;
    rebecca|rebecca-node) XRAY_PANEL=rebecca ;;
    *) die "XRAY_PANEL is '$XRAY_PANEL'. Use sanaei or rebecca." ;;
esac
for name in PANEL_PORT REBECCA_NODE_PORT DOMAIN_PORT; do
    [ -z "${!name:-}" ] || valid_port "${!name}" || die "$name must be a number from 1 to 65535."
done
PUBLIC=no
case "$(lower "${REBECCA_NODE_PUBLIC:-}")" in true|1|yes|on) PUBLIC=yes ;; esac

PROJECT=${RAILWAY_PROJECT:-}
if [ -z "$PROJECT" ] && [ -n "${GITHUB_REPOSITORY_OWNER:-}" ]; then
    PROJECT="backpack-$(lower "$GITHUB_REPOSITORY_OWNER")"
fi
[ -n "$PROJECT" ] || die "RAILWAY_PROJECT is not set."
SERVICE=${RAILWAY_SERVICE:-backpack}

# Reads the JSON on stdin with a small Python program; arguments are passed to it.
json() { python3 -I -c 'import json, sys
data = json.load(sys.stdin)
exec(sys.argv[1])' "$@"; }

# --- 1. the project --------------------------------------------------------------------------
projects=$("$RW" list --json) || die "Railway did not accept the token. It must be an account token."
ids=$(json 'for p in data:
    if p.get("name") == sys.argv[2] and not p.get("deletedAt"): print(p["id"])' "$PROJECT" <<<"$projects")
if [ -z "$ids" ]; then
    say "Creating project $PROJECT ..."
    args=(init --name "$PROJECT" --json)
    [ -z "${RAILWAY_WORKSPACE:-}" ] || args+=(--workspace "$RAILWAY_WORKSPACE")
    created=$("$RW" "${args[@]}") || die "Could not create the project. With several workspaces, set RAILWAY_WORKSPACE."
    PROJECT_ID=$(json 'print(data["id"])' <<<"$created")
else
    [ "$(wc -l <<<"$ids")" -eq 1 ] || die "Several projects are called $PROJECT. Rename one, or set RAILWAY_PROJECT."
    PROJECT_ID=$ids
    say "Project $PROJECT already exists."
fi
"$RW" link --project "$PROJECT_ID" --environment production --json >/dev/null \
    || die "Could not open the 'production' environment of $PROJECT."

# --- 2. the service --------------------------------------------------------------------------
service_id() {
    "$RW" service list --json | json 'print(next((s["id"] for s in data if s["name"] == sys.argv[2]), ""))' "$SERVICE"
}
SERVICE_ID=$(service_id)
if [ -z "$SERVICE_ID" ]; then
    say "Creating service $SERVICE ..."
    "$RW" add --service "$SERVICE" --json >/dev/null
    SERVICE_ID=$(service_id)
    [ -n "$SERVICE_ID" ] || die "The service was not created."
else
    say "Service $SERVICE already exists."
fi

# Only the NAMES are read back: the values hold secrets and are never printed.
present=$("$RW" variable list --service "$SERVICE_ID" --json | json 'print("\n".join(data))')
has() { grep -qx "$1" <<<"$present"; }

if [ -z "${TUNNEL_LINK:-}${TEST_LINK:-}" ] && ! has TUNNEL_LINK && ! has TEST_LINK && [ "$PUBLIC" = no ]; then
    die "TUNNEL_LINK is empty. Put your BackPack Setup Link (backpack://...) in it (or a Connection Test link in TEST_LINK)."
fi

# --- 3. the volume that keeps the panel's data ---------------------------------------------------
volumes=$("$RW" volume --service "$SERVICE_ID" list --json)
mounted=$(json 'print(next((v["mountPath"] for v in data.get("volumes", [])
    if v.get("serviceName") == sys.argv[2] and not v.get("isPendingDeletion")), ""))' "$SERVICE" <<<"$volumes")
if [ -z "$mounted" ]; then
    say "Creating a volume on /etc/x-ui ..."
    "$RW" volume --service "$SERVICE_ID" add --mount-path /etc/x-ui --json >/dev/null \
        || die "Could not create the volume (your plan may have reached its volume limit)."
elif [ "$mounted" != /etc/x-ui ]; then
    die "The service has a volume on $mounted; it must be on /etc/x-ui. Change it in Railway and run this again."
else
    say "Volume on /etc/x-ui already exists."
fi

# --- 4. variables --------------------------------------------------------------------------------
set_var() {  # <name> <value>; the value goes through stdin, never the command line
    printf '%s' "$2" | "$RW" variable set "$1" --stdin --service "$SERVICE_ID" --skip-deploys >/dev/null \
        || die "Could not set $1."
}
set_names=()
for name in TUNNEL_LINK TEST_LINK PANEL_PASSWORD PANEL_PORT XRAY_PANEL BACKPACK_WEBUI BACKPACK_MONITOR \
            REBECCA_NODE_PORT REBECCA_NODE_BUNDLE REBECCA_NODE_PUBLIC REBECCA_NODE_TO_MASTER \
            REBECCA_CONTROL_BOOTSTRAP; do
    [ -n "${!name:-}" ] || continue
    set_var "$name" "${!name}"
    set_names+=("$name")
done
# Time to save unread traffic figures when the old deployment is stopped.
has RAILWAY_DEPLOYMENT_DRAINING_SECONDS || set_var RAILWAY_DEPLOYMENT_DRAINING_SECONDS 30
say "Variables set: $(IFS=,; printf '%s' "${set_names[*]:-none (the earlier values are kept)}")"
if [ -z "${PANEL_PASSWORD:-}" ] && ! has PANEL_PASSWORD; then
    say "NOTE: PANEL_PASSWORD is not set. The BackPack panel gets a random password at every start, printed in the logs."
fi

# --- 5. domain (before the deploy, so the container starts with it) ------------------------------
domains=$("$RW" domain list --service "$SERVICE_ID" --json)
current=$(json 'd = data.get("domains", [])
print(d[0]["domain"] if d else "")' <<<"$domains")
if [ -z "$current" ]; then
    say "Creating a domain ..."
    "$RW" domain --service "$SERVICE_ID" --port "${DOMAIN_PORT:-${PANEL_PORT:-7777}}" --json >/dev/null \
        || die "Could not create the domain."
elif [ -n "${DOMAIN_PORT:-}" ]; then
    say "Pointing $current at port $DOMAIN_PORT ..."
    "$RW" domain update "$current" --port "$DOMAIN_PORT" --service "$SERVICE_ID" --json >/dev/null \
        || die "Could not change the domain's port."
fi

# A TCP proxy for the Rebecca node, when the panel connects to it directly.
if [ "$PUBLIC" = yes ]; then
    node_port=${REBECCA_NODE_PORT:-62050}
    proxies=$("$RW" tcp-proxy --service "$SERVICE_ID" list --json)
    have=$(json 'print(" ".join(str(p["applicationPort"]) for p in data.get("proxies", [])))' <<<"$proxies")
    if [ -z "$have" ]; then
        say "Creating a TCP proxy for the node port $node_port ..."
        "$RW" tcp-proxy --service "$SERVICE_ID" create --port "$node_port" >/dev/null
    elif ! grep -qw "$node_port" <<<"$have"; then
        die "The service already has a TCP proxy for port $have. Delete it in Railway, or set REBECCA_NODE_PORT to it."
    fi
fi

# --- 6. build and deploy -------------------------------------------------------------------------
say "Deploying ..."
"$RW" up --ci --service "$SERVICE_ID" || die "The deployment failed (see the log above)."

url=$("$RW" domain list --service "$SERVICE_ID" --json | json 'd = data.get("domains", [])
print(d[0]["domain"] if d else "")')
url=${url#https://}
say ""
say "Done."
say "  Address    : https://$url/"
say "  It shows the port the domain points at: the BackPack panel answers only at https://$url/<path>/"
say "  Panel path : in the deploy logs, the line '[panel] web panel on port ... under /<path>/'"
say "  Logs       : Railway -> project $PROJECT -> service $SERVICE -> Deployments -> View Logs"
