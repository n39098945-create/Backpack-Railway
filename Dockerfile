# Stage 1 - a glibc runtime, nothing else. BackPack's NaiveProxy and sing-box helpers are built for glibc,
# and the image below is Alpine (musl): without these files they fail with "No such file or directory"
# (the missing loader), and the Connection Test shows their rows as Skipped. Only six small files are
# taken (about 3.6 MB); they go to the places glibc looks in, which musl never uses.
FROM debian:bookworm-slim AS glibc
RUN set -eux; \
    case "$(dpkg --print-architecture)" in \
      amd64) M=x86_64-linux-gnu;  LD_DIR=/lib64; LD=ld-linux-x86-64.so.2 ;; \
      arm64) M=aarch64-linux-gnu; LD_DIR=/lib;   LD=ld-linux-aarch64.so.1 ;; \
      *) echo "unsupported architecture: $(dpkg --print-architecture)"; exit 1 ;; \
    esac; \
    mkdir -p "/out/usr/lib/$M" "/out$LD_DIR"; \
    for f in "$LD" libc.so.6 libm.so.6 libdl.so.2 libpthread.so.0 libgcc_s.so.1; do \
      cp -L "/lib/$M/$f" "/out/usr/lib/$M/$f"; \
    done; \
    cp -L "/lib/$M/$LD" "/out$LD_DIR/$LD"

# SlipGate (optional, Fly.io only: its DNS tunnels need UDP 53). https://github.com/anonvector/slipgate
# (AGPL-3.0). Its programs need a Debian userland (slipstream-server: glibc and OpenSSL 3), so it is
# built as one here and runs chrooted in /opt/slipgate, in the same container and app as BackPack.
FROM debian:bookworm-slim AS slipgate

ARG SLIPGATE_VERSION=v1.6.8

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl openssl openssh-server libssl3 \
    && useradd -r -M -U -s /usr/sbin/nologin sgrun \
    && mkdir -p /data \
    && if [ "$(dpkg --print-architecture)" = amd64 ]; then \
       B="https://github.com/anonvector/slipgate/releases/download/${SLIPGATE_VERSION}" \
    && cd /usr/local/bin \
    && for f in slipgate dnstt-server vaydns-server slipstream-server caddy-naive; do \
           curl -fsSL -o "$f" "$B/$f-linux-amd64" || exit 1; \
       done \
    && printf '%s  %s\n' \
           fa92109a566b62d31e1af17984281abc6b30e16af42d06fef472e9badf936fc5 slipgate \
           c5e627b03e1e79329450833adcd52cf907d8102fd9d2498a2ffbdee1d69ff02f dnstt-server \
           9a6efbd0764ea1f9da199b1b16eb6f536c2a53700d4d5255bd8ea20203737b7e vaydns-server \
           d0254a986e7841cc1555fec459db6df562dd24c1186af6656c20a4a90d9e11ef slipstream-server \
           88099ffd284666727b1d3e8224320e9190e1171932f9c3a5e871dc2f67380fef caddy-naive \
           | sha256sum -c - \
    && chmod 0755 slipgate dnstt-server vaydns-server slipstream-server caddy-naive; \
    fi \
    # Only what runs is kept: no download tool, package lists, manuals or translations
    && apt-get purge -y --auto-remove curl \
    && rm -rf /var/lib/apt/lists/* /var/cache/apt/* /var/log/apt /etc/ssh/ssh_host_* \
              /usr/share/doc/* /usr/share/man/* /usr/share/info/* /usr/share/locale/*

COPY slipgate/entrypoint.sh /entrypoint.sh
RUN chmod 0755 /entrypoint.sh

# The image that runs.
FROM ghcr.io/mhsanaei/3x-ui:latest

# The base image brings the Sanaei panel (3x-ui). The Rebecca node is added below, and the
# variable XRAY_PANEL picks at start which of the two runs.

# Only what runs here: supervisor runs every process, gawk is what the log colouring in
# fake_journalctl.sh is written for. bash and curl are already in the base image. xz unpacks
# NaiveProxy's release archive (helpers.sh).
# Everything else this image used to install (git, jq, wget, sqlite, libc6-compat) is gone:
# BackPack is now a static release binary, not a cloned repository.
# iproute2 (ip, tc, ss) and iputils-ping replace Alpine's busybox applets, which BackPack's
# Connection Test needs the real ones of: the GRE row runs `ip link add ... type gre key N`, the
# L3 rows (xDi, SNI) run `tc qdisc replace` and set the queue length, and the path checks use
# `ss` and `ping -M do`. They only matter where the host grants CAP_NET_ADMIN and /dev/net/tun.
RUN apk add --no-cache supervisor bash curl gawk xz iproute2 iproute2-tc iproute2-ss iputils-ping nftables \
    && mkdir -p /etc/supervisor/conf.d /etc/supervisor/custom.d /etc/supervisor/panel.d /etc/systemd/system /etc/backpack /var/log \
    # BackPack calls sudo; there is nobody to elevate to in a container
    && printf '#!/bin/bash\nexec "$@"\n' > /usr/bin/sudo && chmod +x /usr/bin/sudo \
    # Unit files for the web panel and the monitor. They run as programs of supervisord.conf;
    # these files exist because BackPack treats a missing unit as "service not installed".
    && for s in webui monitor; do \
         printf '[Service]\nExecStart=/usr/local/bin/backpack --%s\nRestart=always\n' "$s" \
           > "/etc/systemd/system/backpack-$s.service"; \
       done

# BackPack: official static release binary, verified against the published SHA256SUMS.
# It must live at /usr/local/bin/backpack, because the tunnel unit it writes runs
# "/usr/local/bin/backpack -c /etc/backpack/<name>.toml".
# Always the latest release.
RUN set -eux; \
    case "$(uname -m)" in \
      x86_64|amd64)  ARCH=amd64 ;; \
      aarch64|arm64) ARCH=arm64 ;; \
      *) echo "unsupported architecture: $(uname -m)"; exit 1 ;; \
    esac; \
    BASE="https://github.com/AminMGMT/BackPack/releases/latest/download"; \
    ASSET="backpack_linux_${ARCH}.tar.gz"; \
    cd /tmp; \
    curl -fsSL -o "$ASSET" "$BASE/$ASSET"; \
    curl -fsSL -o SHA256SUMS "$BASE/SHA256SUMS"; \
    grep -E "[[:space:]]\*?${ASSET}\$" SHA256SUMS | sha256sum -c -; \
    tar -xzf "$ASSET" backpack; \
    install -m 0755 backpack /usr/local/bin/backpack; \
    rm -f "$ASSET" SHA256SUMS backpack

# BackPack's protocol helpers: NaiveProxy + sing-box (Native / HTTP2) and Xray (XHTTP, REALITY / Vision).
# Without them the Connection Test shows those rows as Skipped. BackPack's own installer installs them
# when asked to; this image never runs that installer (the binary above is put
# in place directly, and the installer refuses NaiveProxy on musl), so helpers.sh does the same step:
# the same pinned releases, SHA256 checks and directories,
#     /usr/local/lib/backpack/helpers/<tool>/<version>-<arch>/<tool>
# which is the only place BackPack looks. A missing or broken helper fails the build.
COPY --from=glibc /out/ /
COPY helpers.sh /usr/local/bin/helpers.sh
RUN set -eux; \
    chmod 0755 /usr/local/bin/helpers.sh; \
    /usr/local/bin/helpers.sh install; \
    /usr/local/bin/helpers.sh verify

# Rebecca node (XRAY_PANEL=rebecca): rebecca-node, which a Rebecca panel on another server
# manages, and the Xray it runs. Both are pinned, and rebecca.sha256 holds the checksum of every
# file downloaded here: to move to another version, change it here and put the new checksums in
# that file.
ARG REBECCA_NODE_VERSION=v1.10.0
ARG REBECCA_XRAY_VERSION=v26.11.9
COPY rebecca.sha256 /tmp/rebecca/rebecca.sha256
RUN set -eux; \
    case "$(uname -m)" in \
      x86_64|amd64)  ARCH=amd64; XRAY_ASSET=Xray-linux-64.zip ;; \
      aarch64|arm64) ARCH=arm64; XRAY_ASSET=Xray-linux-arm64-v8a.zip ;; \
      *) echo "unsupported architecture: $(uname -m)"; exit 1 ;; \
    esac; \
    NODE_ASSET="rebecca-node-${REBECCA_NODE_VERSION}-linux-${ARCH}"; \
    cd /tmp/rebecca; \
    curl -fsSL -o "$NODE_ASSET" "https://github.com/rebeccapanel/rebecca-node/releases/download/${REBECCA_NODE_VERSION}/${NODE_ASSET}"; \
    curl -fsSL -o "$XRAY_ASSET" "https://github.com/XTLS/Xray-core/releases/download/${REBECCA_XRAY_VERSION}/${XRAY_ASSET}"; \
    for asset in "$NODE_ASSET" "$XRAY_ASSET"; do \
      line=$(grep -E "[[:space:]]${asset}\$" rebecca.sha256) || { echo "rebecca.sha256 has no checksum for ${asset}"; exit 1; }; \
      echo "$line" | sha256sum -c -; \
    done; \
    mkdir -p /opt/rebecca/node /opt/rebecca/xray; \
    install -m 0755 "$NODE_ASSET" /opt/rebecca/node/rebecca-node; \
    echo "${REBECCA_NODE_VERSION#v}" > /opt/rebecca/node/VERSION; \
    unzip -q "$XRAY_ASSET" xray geoip.dat geosite.dat -d /opt/rebecca/xray; \
    chmod 0755 /opt/rebecca/xray/xray; \
    # The node's data goes into the volume that already keeps 3x-ui's database
    ln -s /etc/x-ui/rebecca-node /var/lib/rebecca-node; \
    # Fail the build, not the deploy, if something here cannot run on this image
    /opt/rebecca/xray/xray version; \
    python3 -c 'import json, re, ssl, subprocess'; \
    cd /; rm -rf /tmp/rebecca

COPY --from=slipgate / /opt/slipgate
COPY slipgate/start.sh /usr/local/bin/slipgate-start.sh
COPY --chmod=0755 slipgate/links.sh /usr/local/bin/slipgate-links
COPY slipgate/panel-slipgate.conf /usr/local/share/backpack-railway/
COPY fake_systemctl.sh /usr/bin/systemctl
COPY fake_journalctl.sh /usr/bin/journalctl
COPY apply-link.sh /usr/local/bin/apply-link.sh
COPY conn-test.sh /usr/local/bin/conn-test.sh
COPY panel-config.sh /usr/local/bin/panel-config.sh
COPY rebecca-node.py /usr/local/bin/rebecca-node.py
# The command the Rebecca panel's "Restart service" / "Update service" buttons make the node run
# (the node looks for `rebecca-node` in PATH and /usr/local/bin). The node itself is in /opt/rebecca/node.
COPY rebecca-node-cli.sh /usr/local/bin/rebecca-node
COPY panel-sanaei.conf panel-rebecca.conf /usr/local/share/backpack-railway/
COPY supervisord.conf /etc/supervisor/conf.d/supervisord.conf
COPY entrypoint.sh /entrypoint.sh

# fake_systemctl.sh calls a bare `supervisorctl`, which only finds its socket through a
# config in one of its default locations - point /etc/supervisord.conf at ours.
RUN chmod +x /usr/bin/systemctl /usr/bin/journalctl /usr/local/bin/apply-link.sh /usr/local/bin/conn-test.sh \
             /usr/local/bin/panel-config.sh /usr/local/bin/rebecca-node.py /usr/local/bin/rebecca-node /usr/local/bin/slipgate-start.sh /entrypoint.sh \
    && ln -sf /etc/supervisor/conf.d/supervisord.conf /etc/supervisord.conf

# Ports for the platform: 2053 = 3x-ui panel (not used by the Rebecca node), 7777 = BackPack web panel
EXPOSE 2053 7777

ENTRYPOINT ["/entrypoint.sh"]