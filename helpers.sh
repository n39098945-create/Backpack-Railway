#!/bin/sh
# Installs and checks BackPack's optional protocol helpers (NaiveProxy, sing-box, Xray) in this image.
#
#   helpers.sh install   download, check and install all three (build time)
#   helpers.sh verify    check that it is all there AND runs (build time, and again at every start)
#
# With them the Connection Test's Naive / HTTP2, XHTTP / TLS and REALITY / Vision rows are not "Skipped".
#
# BackPack's own install.sh can do exactly this, but this image never
# runs install.sh: the Dockerfile puts the release binary at /usr/local/bin/backpack by itself. So the
# same step lives here, with the same pinned releases, checksums and directories as install.sh and
# internal/helpers/helpers.go of BackPack v2.0.0:
#
#   /usr/local/lib/backpack/helpers/<tool>/<version>-<arch>/<tool>     (sing-box also has libcronet.so)
#
# That is the path BackPack looks at (it runs a helper only from there). When a newer BackPack pins other
# releases, the build prints a WARNING below; BackPack then fetches its own copy the first time it needs
# one; then copy the new pins from that release's install.sh into this file.
#
# Xray is a static binary. NaiveProxy and sing-box are built against glibc, which this Alpine (musl)
# image does not have: the Dockerfile copies a glibc runtime into it first (stage "glibc"), and `verify`
# really runs each binary, so a missing runtime fails the build instead of showing up later as "Skipped".
#
# Test hooks: HELPERS_ROOT (default /usr/local/lib/backpack/helpers), BACKPACK_BIN (default /usr/local/bin/backpack).

set -eu

ROOT=${HELPERS_ROOT:-/usr/local/lib/backpack/helpers}
BACKPACK_BIN=${BACKPACK_BIN:-/usr/local/bin/backpack}
LOG='[helpers]'
bad=0

say()  { printf '%s %s\n' "$LOG" "$*"; }
warn() { printf '%s WARNING: %s\n' "$LOG" "$*" >&2; }
die()  { printf '%s ERROR: %s\n' "$LOG" "$*" >&2; exit 1; }
fail() { printf '%s ERROR: %s\n' "$LOG" "$*" >&2; bad=1; }

# All helpers are always installed.
TOOLS='naive sing-box xray'

case "$(uname -m)" in
    x86_64|amd64)  ARCH=amd64 ;;
    aarch64|arm64) ARCH=arm64 ;;
    *) die "the pinned helpers exist for Linux amd64 and arm64 only (this is $(uname -m))" ;;
esac
# --- the pinned releases (same as BackPack v2.0.0 install.sh) -----------------------------------------
# Sets: SHA VERSION EXPECT REPO ASSET MEMBER EXTRA KIND VERARG
spec() {
    tool=$1
    case "$ARCH" in
        amd64) ZIPARCH=64;        NAIVEARCH=x64 ;;
        arm64) ZIPARCH=arm64-v8a; NAIVEARCH=arm64 ;;
    esac
    case "$tool/$ARCH" in
        naive/amd64)    SHA=80214dfea1767f6ecf63a3a79dc9f48b203460f51abc609357fff48dd5844c7d ;;
        naive/arm64)    SHA=8f4d917fa39a5d8cf1c17fc12ffd99ba84c015b62b43461d09cc074ca4114d8d ;;
        sing-box/amd64) SHA=a684484d7477d1437282ee411f4d131d0340aaad60a7868841ebd5d87dd8a0c6 ;;
        sing-box/arm64) SHA=b43a1fb1bda131c6653576741ce527eb2bdeab7c9308ca90ee8b972abb7e4a7f ;;
        xray/amd64)     SHA=23cd9af937744d97776ee35ecad4972cf4b2109d1e0fe6be9930467608f7c8ae ;;
        xray/arm64)     SHA=4d30283ae614e3057f730f67cd088a42be6fdf91f8639d82cb69e48cde80413c ;;
        *) die "unknown helper '$tool'" ;;
    esac
    EXTRA=''
    case "$tool" in
        naive)
            VERSION=v154.0.8037.49-5; EXPECT=154.0.8037.49; REPO=klzgrad/naiveproxy
            STEM="naiveproxy-$VERSION-linux-$NAIVEARCH"
            ASSET="$STEM.tar.xz"; MEMBER="$STEM/naive"; KIND=xz; VERARG=--version ;;
        sing-box)
            VERSION=v1.14.2; EXPECT=1.14.2; REPO=SagerNet/sing-box
            STEM="sing-box-${VERSION#v}-linux-$ARCH"
            ASSET="$STEM.tar.gz"; MEMBER="$STEM/sing-box"; EXTRA="$STEM/libcronet.so"; KIND=gz; VERARG=version ;;
        xray)
            VERSION=v26.3.27; EXPECT=26.3.27; REPO=XTLS/Xray-core
            ASSET="Xray-linux-$ZIPARCH.zip"; MEMBER=xray; KIND=zip; VERARG=version ;;
    esac
}

# --- install ---------------------------------------------------------------------------------------
install_one() {
    tool=$1
    spec "$tool"
    dir="$ROOT/$tool/$VERSION-$ARCH"
    if [ -x "$dir/$tool" ]; then
        say "$tool $VERSION is already installed in $dir"
        return 0
    fi
    rm -rf "$dir"
    mkdir -p "$ROOT/$tool"
    stage=$(mktemp -d "$ROOT/$tool/.stage.XXXXXX")

    say "downloading $ASSET ($REPO $VERSION)"
    curl -fsSL --retry 5 --retry-delay 3 --retry-all-errors --connect-timeout 30 --max-time 900 \
        -o "$stage/archive" "https://github.com/$REPO/releases/download/$VERSION/$ASSET" \
        || die "could not download https://github.com/$REPO/releases/download/$VERSION/$ASSET"
    actual=$(sha256sum "$stage/archive" | cut -d' ' -f1)
    [ "$actual" = "$SHA" ] || die "CHECKSUM MISMATCH for $ASSET: expected $SHA, got $actual"

    mkdir "$stage/ex" "$stage/payload"
    case "$KIND" in
        zip) unzip -p "$stage/archive" "$MEMBER" > "$stage/payload/$tool" \
                 || die "could not unpack $MEMBER from $ASSET" ;;
        xz)  xz -dc "$stage/archive" | tar -x -C "$stage/ex" -f - "$MEMBER" \
                 || die "could not unpack $MEMBER from $ASSET"
             mv "$stage/ex/$MEMBER" "$stage/payload/$tool" ;;
        gz)  tar -x -z -C "$stage/ex" -f "$stage/archive" "$MEMBER" "$EXTRA" \
                 || die "could not unpack $MEMBER and $EXTRA from $ASSET"
             mv "$stage/ex/$MEMBER" "$stage/payload/$tool"
             mv "$stage/ex/$EXTRA" "$stage/payload/libcronet.so" ;;
    esac
    [ -s "$stage/payload/$tool" ] || die "$tool is missing or empty in $ASSET"
    chmod 0755 "$stage/payload" "$stage/payload/$tool"
    if [ -n "$EXTRA" ]; then
        [ -s "$stage/payload/libcronet.so" ] || die "libcronet.so is missing or empty in $ASSET"
        chmod 0644 "$stage/payload/libcronet.so"
    fi
    # Archives carry the uid of whoever packed them; the helpers belong to root, like everything BackPack runs.
    chown -R 0:0 "$stage/payload" 2>/dev/null || true
    mv "$stage/payload" "$dir"
    rm -rf "$stage"
    say "installed $tool $VERSION in $dir"
}

# --- verify ----------------------------------------------------------------------------------------
verify_one() {
    tool=$1
    spec "$tool"
    dir="$ROOT/$tool/$VERSION-$ARCH"
    bin="$dir/$tool"
    if [ ! -d "$dir" ]; then
        fail "$tool $VERSION: directory $dir does not exist"; return 0
    fi
    if [ ! -f "$bin" ] || [ -L "$bin" ] || [ ! -s "$bin" ] || [ ! -x "$bin" ]; then
        fail "$tool $VERSION: $bin is not an executable, non-empty file"; return 0
    fi
    if [ -n "$EXTRA" ] && [ ! -s "$dir/libcronet.so" ]; then
        fail "$tool $VERSION: $dir/libcronet.so is missing"; return 0
    fi
    # Really run it: this is what catches a glibc runtime that is missing or incomplete.
    if ! out=$("$bin" $VERARG 2>&1); then
        hint=''
        if [ "$tool" != xray ]; then
            hint=" ($tool is built for glibc: is /lib64/ld-linux-x86-64.so.2 or /lib/ld-linux-aarch64.so.1 here, and the libraries next to it in /lib/*-linux-gnu?)"
        fi
        fail "$tool $VERSION: $bin does not run$hint: $(printf '%s' "$out" | head -n 1)"
        return 0
    fi
    case "$out" in
        *"$EXPECT"*) say "OK  $tool $VERSION  $bin" ;;
        *) fail "$tool: $bin reports '$(printf '%s' "$out" | head -n 1)', not version $EXPECT"; return 0 ;;
    esac
    # BackPack only looks in <tool>/<ITS pinned version>-<arch>/. The pin is a plain string inside its binary,
    # so a BackPack release that moved to another helper version can be told apart here. Not fatal: BackPack
    # then fetches its own copy when a test first needs it - but the Connection Test may skip that row.
    if [ -r "$BACKPACK_BIN" ] && ! grep -qF "$VERSION" "$BACKPACK_BIN"; then
        warn "$BACKPACK_BIN does not mention $tool $VERSION: this BackPack release probably pins another version,"
        warn "so it will not find the copy above. Copy the new pins from that release's install.sh into the top of helpers.sh."
    fi
}

case "${1:-}" in
    install)
        trap 'rm -rf "$ROOT"/*/.stage.* 2>/dev/null || true' EXIT
        say "installing $TOOLS for $ARCH"
        for t in $TOOLS; do install_one "$t"; done
        ;;
    verify)
        [ -d "$ROOT" ] || die "the helpers directory $ROOT does not exist - nothing was installed"
        for t in $TOOLS; do verify_one "$t"; done
        [ "$bad" = 0 ] || die "not every helper is installed and working (see the errors above)"
        say "every requested helper is installed and runs ($TOOLS)"
        ;;
    *)
        echo "usage: helpers.sh install|verify" >&2
        exit 2
        ;;
esac
