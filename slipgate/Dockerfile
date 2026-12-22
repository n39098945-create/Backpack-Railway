# All SlipGate tunnels as their OWN Fly.io app. It shares nothing with the BackPack image
# in the folder above. https://github.com/anonvector/slipgate (AGPL-3.0)
# Debian, not Alpine: slipstream-server needs glibc and OpenSSL 3.
FROM debian:bookworm-slim

ARG SLIPGATE_VERSION=v1.6.8

RUN apt-get update \
    && apt-get install -y --no-install-recommends ca-certificates curl openssl openssh-server libssl3 \
    && rm -rf /var/lib/apt/lists/* /etc/ssh/ssh_host_* \
    && test "$(dpkg --print-architecture)" = amd64 \
    && B="https://github.com/anonvector/slipgate/releases/download/${SLIPGATE_VERSION}" \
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
    && chmod 0755 slipgate dnstt-server vaydns-server slipstream-server caddy-naive

COPY entrypoint.sh /entrypoint.sh
RUN chmod 0755 /entrypoint.sh
ENTRYPOINT ["/entrypoint.sh"]
