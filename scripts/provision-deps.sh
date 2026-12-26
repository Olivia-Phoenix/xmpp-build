#!/usr/bin/env bash
# Provision the pinned mbedTLS 3.6.4 and Expat 2.7.1 static libraries for the
# Linux/WSL CMake presets into $HOME/.local/xmpp-deps using Clang 18 and Ninja.
set -euo pipefail

usage() {
    cat <<'EOF'
Usage: provision-deps.sh [--force]

Downloads and builds pinned mbedTLS 3.6.4 and Expat 2.7.1 (Release, static)
with /usr/bin/clang-18 and Ninja, installing into $HOME/.local/xmpp-deps.
Downloads, sources and build trees live under $HOME/.cache/xmpp-build.

  --force   rebuild even when both dependency CMake config files exist
EOF
}

force=0
while [ $# -gt 0 ]; do
    case "$1" in
        --force)
            force=1
            ;;
        *)
            echo "error: unknown argument: $1" >&2
            usage >&2
            exit 2
            ;;
    esac
    shift
done

CACHE="$HOME/.cache/xmpp-build"
PREFIX="$HOME/.local/xmpp-deps"
CC=/usr/bin/clang-18
DOWNLOADS="$CACHE/downloads"
SRC="$CACHE/src"
BUILD="$CACHE/build"

MBEDTLS_VERSION=3.6.4
MBEDTLS_ARCHIVE="mbedtls-$MBEDTLS_VERSION.tar.bz2"
MBEDTLS_URL="https://github.com/Mbed-TLS/mbedtls/releases/download/mbedtls-$MBEDTLS_VERSION/$MBEDTLS_ARCHIVE"
MBEDTLS_SHA256=ec35b18a6c593cf98c3e30db8b98ff93e8940a8c4e690e66b41dfc011d678110

EXPAT_VERSION=2.7.1
EXPAT_ARCHIVE="expat-$EXPAT_VERSION.tar.gz"
EXPAT_URL="https://github.com/libexpat/libexpat/releases/download/R_2_7_1/$EXPAT_ARCHIVE"
EXPAT_SHA256=0cce2e6e69b327fc607b8ff264f4b66bdf71ead55a87ffd5f3143f535f15cfa2

MBEDTLS_CONFIG="$PREFIX/lib/cmake/MbedTLS/MbedTLSConfig.cmake"
EXPAT_CONFIG="$PREFIX/lib/cmake/expat-$EXPAT_VERSION/expat-config.cmake"

if [ "$force" -eq 0 ] && [ -f "$MBEDTLS_CONFIG" ] && [ -f "$EXPAT_CONFIG" ]; then
    echo "xmpp-deps already provisioned at $PREFIX (use --force to rebuild)"
    exit 0
fi

if [ ! -x "$CC" ]; then
    echo "error: Clang 18 not found at $CC" >&2
    exit 1
fi

download_verified() {
    local url="$1" dest="$2" sha="$3"
    local name tmp actual
    name=$(basename "$dest")
    mkdir -p "$(dirname "$dest")"

    if [ -f "$dest" ]; then
        actual=$(sha256sum "$dest" | awk '{print $1}')
        if [ "$actual" = "$sha" ]; then
            echo "using cached $name"
            return 0
        fi
        echo "cached $name has wrong SHA-256; re-downloading"
    fi

    tmp=$(mktemp "$(dirname "$dest")/.$name.XXXXXX")
    if ! curl --fail --location --retry 3 --silent --show-error --output "$tmp" "$url"; then
        rm -f "$tmp"
        echo "error: download failed: $url" >&2
        return 1
    fi
    actual=$(sha256sum "$tmp" | awk '{print $1}')
    if [ "$actual" != "$sha" ]; then
        rm -f "$tmp"
        echo "error: SHA-256 mismatch for $name: expected $sha, got $actual" >&2
        return 1
    fi
    mv -f "$tmp" "$dest"
    echo "downloaded and verified $name"
}

extract_fresh() {
    local archive="$1" dest="$2"
    rm -rf "$dest"
    mkdir -p "$dest"
    tar -xf "$archive" -C "$dest" --strip-components=1
}

mkdir -p "$DOWNLOADS" "$SRC" "$BUILD" "$PREFIX"

download_verified "$MBEDTLS_URL" "$DOWNLOADS/$MBEDTLS_ARCHIVE" "$MBEDTLS_SHA256"
download_verified "$EXPAT_URL" "$DOWNLOADS/$EXPAT_ARCHIVE" "$EXPAT_SHA256"

MBEDTLS_SRC="$SRC/mbedtls-$MBEDTLS_VERSION"
EXPAT_SRC="$SRC/expat-$EXPAT_VERSION"
MBEDTLS_BUILD="$BUILD/mbedtls"
EXPAT_BUILD="$BUILD/expat"

extract_fresh "$DOWNLOADS/$MBEDTLS_ARCHIVE" "$MBEDTLS_SRC"
extract_fresh "$DOWNLOADS/$EXPAT_ARCHIVE" "$EXPAT_SRC"

echo "configuring mbedTLS $MBEDTLS_VERSION"
rm -rf "$MBEDTLS_BUILD"
cmake -S "$MBEDTLS_SRC" -B "$MBEDTLS_BUILD" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_C_COMPILER="$CC" \
    -DENABLE_PROGRAMS=OFF \
    -DENABLE_TESTING=OFF \
    -DUSE_SHARED_MBEDTLS_LIBRARY=OFF \
    -DCMAKE_INSTALL_PREFIX="$PREFIX"
cmake --build "$MBEDTLS_BUILD" -j"$(nproc)"
cmake --install "$MBEDTLS_BUILD"

echo "configuring Expat $EXPAT_VERSION"
rm -rf "$EXPAT_BUILD"
cmake -S "$EXPAT_SRC" -B "$EXPAT_BUILD" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_C_COMPILER="$CC" \
    -DEXPAT_BUILD_TOOLS=OFF \
    -DEXPAT_BUILD_TESTS=OFF \
    -DEXPAT_BUILD_EXAMPLES=OFF \
    -DEXPAT_BUILD_DOCS=OFF \
    -DEXPAT_SHARED_LIBS=OFF \
    -DCMAKE_INSTALL_PREFIX="$PREFIX"
cmake --build "$EXPAT_BUILD" -j"$(nproc)"
cmake --install "$EXPAT_BUILD"

if [ ! -f "$MBEDTLS_CONFIG" ] || [ ! -f "$EXPAT_CONFIG" ]; then
    echo "error: provisioning failed: expected CMake config files under $PREFIX" >&2
    exit 1
fi

echo "xmpp-deps installed at $PREFIX"
