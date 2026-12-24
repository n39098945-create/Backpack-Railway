#!/bin/bash
# All ten SlipGate tunnels, started by start.sh next to BackPack. Variables:
#   SLIPGATE_DOMAIN       your domain, e.g. example.com
#   SLIPGATE_USER         optional (default: user1)
#   SLIPGATE_PASSWORD     optional (default: generated once and kept on the volume)
#   SLIPGATE_DISABLE      optional, tunnels to leave off, e.g. "soar-direct,naive"
#   SLIPGATE_NAIVE_DOMAIN optional (default: the domain itself)
set -euo pipefail
say() { echo "[slipgate] $*"; }
die() { say "ERROR: $*" >&2; exit 1; }

DATA=${SLIPGATE_DATA:-/data}
CONF=/etc/slipgate
# Fly.io delivers UDP only to this address; replies from 0.0.0.0 would carry the wrong source.
LISTEN=${SLIPGATE_LISTEN:-fly-global-services:53}
# sshd has its own loopback address: it is the only thing naive clients may reach on loopback.
SSH_IP=127.0.0.2
SSH_ADDR=$SSH_IP:22
SOCKS_ADDR=127.0.0.1:51080
# Internal ports of NaiveProxy (public 443 and 80): free for your own services inside the machine.
HTTPS_PORT=8444
HTTP_PORT=8081
# Runs what talks to the outside for the users as an ordinary account (the firewall relies on it).
UNPRIV="setpriv --reuid=sgrun --regid=sgrun --clear-groups"
SSH_GROUP=slipgate-ssh
DECOY=https://www.wikipedia.org

clean_domain() { local d; d=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | tr -d '[:space:]'); echo "${d%.}"; }
valid_domain() { [[ $1 =~ ^([a-z0-9-]+\.)+[a-z]{2,}$ ]]; }
DOMAIN=$(clean_domain "${SLIPGATE_DOMAIN:-}")
valid_domain "$DOMAIN" || die "SLIPGATE_DOMAIN is missing or not a domain name."
NAIVE_DOMAIN=$(clean_domain "${SLIPGATE_NAIVE_DOMAIN:-$DOMAIN}")
valid_domain "$NAIVE_DOMAIN" || die "SLIPGATE_NAIVE_DOMAIN is not a domain name."
USER_NAME=${SLIPGATE_USER:-user1}
[[ $USER_NAME =~ ^[a-z][a-z0-9_-]{0,31}$ ]] || die "SLIPGATE_USER: lowercase letters, digits, _ and - only."

# name  subdomain  internal-port
DNS_TUNNELS="dnstt-socks t 5310
dnstt-ssh ts 5311
slipstream-socks s 5312
slipstream-ssh ss 5313
vaydns-socks v 5314
vaydns-ssh vs 5315
soar-direct r 5316
soar-ssh rs 5317"

DISABLE=",$(printf '%s' "${SLIPGATE_DISABLE:-}" | tr '[:upper:] ' '[:lower:],'),"
# "soar-ssh" turns off one tunnel, "soar" turns off both.
enabled() { [[ $DISABLE != *",$1,"* && $DISABLE != *",${1%-*},"* ]]; }

mkdir -p "$DATA" "$CONF" "$DATA/certs" "$DATA/caddy"
chmod 700 "$DATA"
umask 077

# Keys are made once and kept on the volume, so client configs stay valid across deploys.
if [ ! -s "$DATA/server.key" ] || [ ! -s "$DATA/server.pub" ]; then
    say "Creating the DNSTT / VayDNS key pair."
    dnstt-server -gen-key -privkey-file "$DATA/server.key" -pubkey-file "$DATA/server.pub" >/dev/null
fi
PUB=$(tr -d '[:space:]' < "$DATA/server.pub")
[ -s "$DATA/soar.key" ] || head -c 32 /dev/urandom | base64 > "$DATA/soar.key"
# Ed25519 public key of that seed (the fixed prefix makes it a PKCS#8 key openssl can read).
SOAR_PUB=$({ printf '\x30\x2e\x02\x01\x00\x30\x05\x06\x03\x2b\x65\x70\x04\x22\x04\x20'; base64 -d < "$DATA/soar.key"; } \
    | openssl pkey -inform DER -pubout -outform DER | tail -c 32 | base64)
echo "$SOAR_PUB" > "$DATA/soar.pub"
make_cert() {
    [ -s "$DATA/certs/$1.crt" ] && [ -s "$DATA/certs/$1.key" ] && return 0
    openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 3650 \
        -subj "/CN=$1" -addext "subjectAltName=DNS:$1" \
        -keyout "$DATA/certs/$1.key" -out "$DATA/certs/$1.crt" 2>/dev/null
}

PASS=${SLIPGATE_PASSWORD:-}
if [ -z "$PASS" ]; then
    [ -s "$DATA/password" ] || head -c 512 /dev/urandom | tr -dc 'A-Za-z0-9' | cut -c1-24 > "$DATA/password"
    PASS=$(cat "$DATA/password")
fi
[[ $PASS =~ ^[A-Za-z0-9._@-]{8,64}$ ]] || die "SLIPGATE_PASSWORD: 8-64 characters from A-Z a-z 0-9 . _ @ -"
printf '%s:%s\n' "$USER_NAME" "$PASS" > "$DATA/creds"

# ---- config.json (used by the DNS router and to print the client configs) ----
tunnels=()
records=""
first=""
ssh_needed=""
socks_needed=""
commands=()
while read -r tag sub port; do
    enabled "$tag" || continue
    transport=${tag%-*} backend=${tag##*-} d=$sub.$DOMAIN
    [ -n "$first" ] || first=$tag
    records+=" $sub"
    case $backend in
        socks) target=$SOCKS_ADDR; socks_needed=1 ;;
        ssh) target=$SSH_ADDR; ssh_needed=1 ;;
        direct) target="" ;;
    esac
    case $transport in
        dnstt)
            extra="\"dnstt\": {\"mtu\": 1232, \"private_key\": \"$DATA/server.key\", \"public_key\": \"$PUB\"}"
            commands+=("dnstt-server -privkey-file $DATA/server.key -mtu 1232 $d 127.0.0.1:$port $target") ;;
        slipstream)
            make_cert "$d"
            extra="\"slipstream\": {\"cert\": \"$DATA/certs/$d.crt\", \"key\": \"$DATA/certs/$d.key\"}"
            commands+=("slipstream-server --dns-listen-host 127.0.0.1 --dns-listen-port $port --cert $DATA/certs/$d.crt --key $DATA/certs/$d.key --domain $d --target-address $target") ;;
        vaydns)
            extra="\"vaydns\": {\"mtu\": 1232, \"private_key\": \"$DATA/server.key\", \"public_key\": \"$PUB\"}"
            commands+=("vaydns-server -udp 127.0.0.1:$port -privkey-file $DATA/server.key -mtu 1232 -domain $d -upstream $target -idle-timeout 10s -keepalive 2s") ;;
        soar)
            extra="\"soar\": {\"private_key\": \"$DATA/soar.key\", \"public_key\": \"$SOAR_PUB\"}"
            if [ "$backend" = ssh ]; then
                commands+=("$UNPRIV slipgate soar serve --listen 127.0.0.1:$port --zone $d --key-file $DATA/soar.key --backend $target")
            else
                commands+=("$UNPRIV slipgate soar serve --listen 127.0.0.1:$port --zone $d --key-file $DATA/soar.key --allow-ports 53,80,443")
            fi ;;
    esac
    tunnels+=("{\"tag\": \"$tag\", \"transport\": \"$transport\", \"backend\": \"$backend\", \"domain\": \"$d\", \"port\": $port, \"enabled\": true, $extra}")
done <<< "$DNS_TUNNELS"

naive=""
for tag in naive-socks naive-ssh; do
    enabled "$tag" || continue
    naive=1
    [ "$tag" = naive-ssh ] && ssh_needed=1
    tunnels+=("{\"tag\": \"$tag\", \"transport\": \"naive\", \"backend\": \"${tag##*-}\", \"domain\": \"$NAIVE_DOMAIN\", \"enabled\": true, \"naive\": {\"port\": 443}}")
done
[ ${#tunnels[@]} -gt 0 ] || die "every tunnel is disabled."
# naive-socks is Caddy itself; only the SSH tunnels need sshd, only the SOCKS ones the proxy.

cat > "$CONF/config.json" <<JSON
{
  "listen": {"address": "$LISTEN"},
  "tunnels": [$(IFS=,; echo "${tunnels[*]}")],
  "backends": [
    {"tag": "socks", "type": "socks", "address": "$SOCKS_ADDR", "socks": {}},
    {"tag": "ssh", "type": "ssh", "address": "$SSH_ADDR"},
    {"tag": "direct", "type": "direct", "address": ""}
  ],
  "users": [{"username": "$USER_NAME", "password": "$PASS"}],
  "route": {"mode": "multi", "active": "$first", "default": "$first"}
}
JSON

# ---- SSH: a login that can only forward TCP, reachable only through the tunnels ----
if [ -n "$ssh_needed" ]; then
    getent group "$SSH_GROUP" >/dev/null || groupadd "$SSH_GROUP"
    if id "$USER_NAME" >/dev/null 2>&1; then
        grep -qw "$SSH_GROUP" <<<"$(id -nG "$USER_NAME")" || die "SLIPGATE_USER: '$USER_NAME' is a system account, pick another name."
    else
        useradd -M -N -G "$SSH_GROUP" -s /usr/sbin/nologin "$USER_NAME"
    fi
    echo "$USER_NAME:$PASS" | chpasswd
    [ -s "$DATA/ssh_host_ed25519_key" ] || ssh-keygen -q -t ed25519 -N '' -f "$DATA/ssh_host_ed25519_key"
    cat > "$CONF/sshd_config" <<SSHD
ListenAddress $SSH_ADDR
HostKey $DATA/ssh_host_ed25519_key
AllowGroups $SSH_GROUP
PermitRootLogin no
PasswordAuthentication yes
UsePAM yes
AllowTcpForwarding local
AllowAgentForwarding no
X11Forwarding no
PermitTunnel no
ForceCommand /bin/false
MaxStartups 100:30:300
MaxSessions 100
ClientAliveInterval 30
ClientAliveCountMax 10
LogLevel ERROR
SSHD
    mkdir -p /run/sshd && chmod 755 /run/sshd
    commands+=("/usr/sbin/sshd -D -e -f $CONF/sshd_config")
fi
[ -z "$socks_needed" ] || commands+=("$UNPRIV slipgate socks serve --port ${SOCKS_ADDR##*:} --creds-file $DATA/creds")
[ -z "$records" ] || commands+=("slipgate dnsrouter serve")

# ---- NaiveProxy: Caddy on TCP 443 with a real certificate ----
if [ -n "$naive" ]; then
    tls=""
    case $NAIVE_DOMAIN in
        # Nobody can get a public certificate for example.com: self-signed, for testing only.
        example.com|*.example.com) tls="tls internal" ;;
    esac
    cat > "$CONF/Caddyfile" <<CADDY
{
  admin off
  http_port $HTTP_PORT
  https_port $HTTPS_PORT
  skip_install_trust
  storage file_system $DATA/caddy
  log {
    output stderr
    level ERROR
  }
}

:$HTTPS_PORT, $NAIVE_DOMAIN {
  $tls
  route {
    forward_proxy {
      basic_auth $USER_NAME $PASS
      hide_ip
      hide_via
      probe_resistance
      acl {
        allow $SSH_IP/32
      }
    }
    reverse_proxy $DECOY {
      header_up Host {upstream_hostport}
    }
  }
}
CADDY
    chgrp sgrun "$CONF/Caddyfile" && chmod 640 "$CONF/Caddyfile"
    chown -R sgrun:sgrun "$DATA/caddy"
    commands+=("$UNPRIV env HOME=$DATA/caddy caddy-naive run --config $CONF/Caddyfile --adapter caddyfile")
fi

# The unprivileged processes read these (and only these).
chgrp sgrun "$DATA" "$CONF" "$DATA/creds" "$DATA/soar.key"
chmod 750 "$DATA" "$CONF"
chmod 640 "$DATA/creds" "$DATA/soar.key"

# For slipgate/test.sh, which checks the deployment from outside.
echo "$DOMAIN" > "$DATA/domain"
echo "$NAIVE_DOMAIN" > "$DATA/naive_domain"
echo "${SLIPGATE_DISABLE:-}" > "$DATA/disable"

say "DNS records:"
[ -z "$records" ] || { say "  A   ns.$DOMAIN -> this app's dedicated IPv4"; for sub in $records; do say "  NS  $sub.$DOMAIN -> ns.$DOMAIN"; done; }
[ -z "$naive" ] || say "  A   $NAIVE_DOMAIN -> this app's dedicated IPv4   (NaiveProxy)"
# The links are kept in a file (command: slipgate-links) and printed once everything is up, one
# by one: printed in a single burst at the start, the first ones are lost from the platform's log.
# SlipGate fills the SSH host with the machine's private IP; our sshd listens on $SSH_IP only.
slipgate users configs </dev/null 2>&1 | while IFS= read -r line; do
    if [[ $line =~ slipnet://([A-Za-z0-9+/=_-]+) ]]; then
        decoded=$(printf '%s' "${BASH_REMATCH[1]}" | base64 -d)
        line="  slipnet://$(printf '%s' "$decoded" | awk -F'|' -v OFS='|' -v ip="$SSH_IP" '$3 ~ /-ssh$/ {$20=ip} {print}' | tr -d '\n' | base64 -w0)"
    fi
    printf '%s\n' "$line"
done > "$DATA/links.txt" || say "WARNING: could not make the client configs."
# SlipGate lists some links twice: keep one of each, under its name.
awk '/slipnet:\/\// { if (!seen[$0]++) { if (name != "") print name; print } name = ""; next }
     /^ *\[/ { name = $0; next }
     NF' "$DATA/links.txt" > "$DATA/links.tmp" && mv "$DATA/links.tmp" "$DATA/links.txt"
chmod 600 "$DATA/links.txt"
print_links() {
    sleep 30
    say "Client configs (they contain the password). Show them again with: slipgate-links"
    while IFS= read -r line; do
        printf '%s\n' "$line"
        sleep 1
    done < "$DATA/links.txt"
    say "End of client configs: $(grep -c 'slipnet://' "$DATA/links.txt") links."
}

declare -A names
for c in "${commands[@]}"; do
    # shellcheck disable=SC2086 # every part was validated above and has no spaces
    $c &
    names[$!]=${c#"$UNPRIV "}
done
print_links &
disown  # not one of the services watched below
# If any of them stops, stop the container so the platform restarts it.
status=0
trap 'kill $(jobs -p) 2>/dev/null || true' EXIT
wait -n -p stopped || status=$?
die "a process stopped (exit $status): $(cut -d' ' -f1-3 <<<"${names[${stopped:-0}]:-unknown}")"
