# SlipGate (DNSTT / NoizDNS) as its OWN Fly.io app. It shares nothing with the BackPack image
# in the folder above. https://github.com/anonvector/slipgate (AGPL-3.0)
FROM alpine:3.22

ARG SLIPGATE_VERSION=v1.6.8

RUN apk add --no-cache bash ca-certificates curl \
    && case "$(uname -m)" in x86_64) A=amd64 ;; *) echo "only amd64 is pinned here"; exit 1 ;; esac \
    && B="https://github.com/anonvector/slipgate/releases/download/${SLIPGATE_VERSION}" \
    && curl -fsSL -o /usr/local/bin/slipgate "$B/slipgate-linux-$A" \
    && curl -fsSL -o /usr/local/bin/dnstt-server "$B/dnstt-server-linux-$A" \
    && echo "fa92109a566b62d31e1af17984281abc6b30e16af42d06fef472e9badf936fc5  /usr/local/bin/slipgate" | sha256sum -c - \
    && echo "c5e627b03e1e79329450833adcd52cf907d8102fd9d2498a2ffbdee1d69ff02f  /usr/local/bin/dnstt-server" | sha256sum -c - \
    && chmod 0755 /usr/local/bin/slipgate /usr/local/bin/dnstt-server \
    && apk del curl

COPY entrypoint.sh /entrypoint.sh
RUN chmod 0755 /entrypoint.sh
ENTRYPOINT ["/entrypoint.sh"]
