#!/bin/bash

echo "Starting Initialization for Backpack-Railway..."

# What runs Xray next to BackPack: XRAY_PANEL=sanaei (the default: the 3x-ui panel, here) or
# rebecca (only rebecca-node, managed by a Rebecca panel on another server).
# A value that is neither stops the container, so a typing mistake never starts the other one.
case "$(printf '%s' "${XRAY_PANEL:-}" | tr -d "[:space:]\"'" | tr '[:upper:]' '[:lower:]')" in
    ''|sanaei|3x-ui|3xui|x-ui|xui) XRAY_PANEL=sanaei ;;
    rebecca|rebecca-node)          XRAY_PANEL=rebecca ;;
    *)  echo "ERROR: XRAY_PANEL is '$XRAY_PANEL'. Set it to sanaei (the default) or rebecca."
        exit 1 ;;
esac
export XRAY_PANEL
echo "Panel: $XRAY_PANEL (variable XRAY_PANEL)"

mkdir -p /etc/x-ui /etc/backpack /etc/supervisor/panel.d
# 3x-ui and the Rebecca node both keep their data here; without a volume it is gone at the
# next deploy.
if ! grep -qs ' /etc/x-ui ' /proc/mounts; then
    echo "WARNING: no volume is mounted at /etc/x-ui - 3x-ui users and settings (or the Rebecca node's files) are LOST at the next deploy."
fi

# supervisord runs the programs of exactly one of the two.
rm -f /etc/supervisor/panel.d/*.conf
cp "/usr/local/share/backpack-railway/panel-$XRAY_PANEL.conf" /etc/supervisor/panel.d/

if [ "$XRAY_PANEL" = rebecca ]; then
    echo "Rebecca node mode: no panel runs here; your Rebecca panel manages this node on port ${REBECCA_NODE_PORT:-62050} (REBECCA_NODE_PORT), through the tunnel or directly (REBECCA_NODE_PUBLIC=true)."
elif [ ! -f "/etc/x-ui/x-ui.db" ]; then
    echo "Creating new database with admin/admin on port 2053..."
    cd /app && ./x-ui setting -username admin -password admin -port 2053
else
    echo "Updating existing database to ensure port is 2053..."
    cd /app && ./x-ui setting -port 2053
fi

# SlipGate: runs next to BackPack, on its own ports, when a domain is set for it (Fly.io only).
if [ -n "${SLIPGATE_DOMAIN:-}" ]; then
    cp /usr/local/share/backpack-railway/panel-slipgate.conf /etc/supervisor/panel.d/
    echo "SLIPGATE_DOMAIN is set - SlipGate tunnels run next to BackPack."
fi

# BackPack's protocol helpers (installed while the image was built): say in the log, with
# one line each, which ones are there and run. Only a report: the build already refuses an image whose
# helpers are missing, so this never stops the container.
/usr/local/bin/helpers.sh verify || echo "WARNING: a BackPack helper is missing or does not run (see [helpers] above): the Connection Test will skip the rows that need it."

# Two small always-on programs can be switched off to save memory: each holds about 25 MB when idle,
# and Railway bills memory by the second (roughly $0.25 per month for each). Both run by default.
#   BACKPACK_WEBUI=false    no BackPack web panel (nothing listens on PANEL_PORT)
#   BACKPACK_MONITOR=false  no watchdog, alerts or Telegram bot (supervisord still restarts a tunnel
#                           whose process exits; only the "running but not connected" case is not healed)
# supervisord.conf reads the result from BACKPACK_WEBUI_AUTOSTART / BACKPACK_MONITOR_AUTOSTART.
onoff() {   # <variable name> <value> -> true or false; a value that is neither keeps the default (on)
    case "$(printf '%s' "$2" | tr -d "[:space:]\"'" | tr '[:upper:]' '[:lower:]')" in
        ''|1|true|yes|on|enable|enabled) echo true ;;
        0|false|no|off|disable|disabled) echo false ;;
        *)  echo "WARNING: $1 is '$2'. Use true or false; keeping it on." >&2; echo true ;;
    esac
}
BACKPACK_WEBUI_AUTOSTART=$(onoff BACKPACK_WEBUI "${BACKPACK_WEBUI:-}")
BACKPACK_MONITOR_AUTOSTART=$(onoff BACKPACK_MONITOR "${BACKPACK_MONITOR:-}")
export BACKPACK_WEBUI_AUTOSTART BACKPACK_MONITOR_AUTOSTART

# BackPack web panel: write its settings (path, password, port) from the PANEL_* variables.
if [ "$BACKPACK_WEBUI_AUTOSTART" = true ]; then
    /usr/local/bin/panel-config.sh
else
    echo "[panel] BackPack web panel is off (BACKPACK_WEBUI=false): nothing listens on its port. PANEL_PASSWORD is not used."
fi
if [ "$BACKPACK_MONITOR_AUTOSTART" = false ]; then
    echo "[monitor] BackPack watchdog is off (BACKPACK_MONITOR=false)."
fi

# The tunnel itself is built by the tunnel-setup program (apply-link.sh) once
# supervisord is up, because it needs supervisord to run the tunnel process.
if [ -n "$TUNNEL_LINK" ]; then
    echo "TUNNEL_LINK is set - the tunnel will be built from it."
else
    echo "TUNNEL_LINK is not set - no tunnel will be created."
fi
if [ -n "$TEST_LINK" ]; then
    echo "TEST_LINK is set - a connection test will run from it."
fi

echo "Services are ready to listen on their native ports."
exec /usr/bin/supervisord -c /etc/supervisor/conf.d/supervisord.conf
