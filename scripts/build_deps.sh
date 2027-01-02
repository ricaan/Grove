#!/usr/bin/env bash
# Builds OpenSSL and libtorrent from their official source for macOS 14 or later, in .deps/.
# Homebrew's own builds only run on the macOS version they were made for.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
OPENSSL_VERSION=4.1.1
OPENSSL_SHA=cb6a1080edd2f71fd0cf785d57df479fe67998aa166151f407cb50e50db8fc62
LIBTORRENT_VERSION=2.1.3
LIBTORRENT_SHA=de05681acc564651211b4351af7d633a7a225587f0604611d657729dec299ae6
BOOST_DIR="$(brew --prefix boost)"
JOBS="${JOBS:-$(( $(sysctl -n hw.ncpu) * 2 / 3 ))}"
export MACOSX_DEPLOYMENT_TARGET=14.0

# The projects cannot be built in a path with spaces.
WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT
PREFIX="$WORK_DIR/prefix"
cd "$WORK_DIR"

fetch() { # name url sha256
    curl -fsSL -o "$1.tar.gz" "$2"
    echo "$3  $1.tar.gz" | shasum -a 256 -c -
    mkdir "$1" && tar -xzf "$1.tar.gz" -C "$1" --strip-components 1
}
fetch openssl "https://github.com/openssl/openssl/releases/download/openssl-$OPENSSL_VERSION/openssl-$OPENSSL_VERSION.tar.gz" "$OPENSSL_SHA"
fetch libtorrent "https://github.com/arvidn/libtorrent/releases/download/v$LIBTORRENT_VERSION/libtorrent-rasterbar-$LIBTORRENT_VERSION.tar.gz" "$LIBTORRENT_SHA"

echo "Building OpenSSL $OPENSSL_VERSION..."
# /etc/ssl holds the certificates that come with macOS, needed to check HTTPS trackers.
(cd openssl && ./Configure darwin64-arm64-cc no-shared no-tests no-apps no-docs no-module \
    --prefix="$PREFIX" --libdir=lib --openssldir=/etc/ssl > configure.log \
    && make -s -j "$JOBS" > build.log 2>&1 && make -s install_dev > install.log 2>&1) \
    || { tail -30 openssl/*.log; exit 1; }

echo "Building libtorrent $LIBTORRENT_VERSION..."
# No WebTorrent: WebRTC opens its own connections, which ignore "Use only this connection",
# and asks a Google server for your address.
cmake -S libtorrent -B lt-build -G Ninja -Wno-dev \
    -DCMAKE_BUILD_TYPE=Release -DCMAKE_CXX_STANDARD=17 -DBUILD_SHARED_LIBS=OFF -Dwebtorrent=OFF \
    -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=14.0 \
    -DCMAKE_INSTALL_PREFIX="$PREFIX" -DCMAKE_INSTALL_LIBDIR=lib \
    -DOPENSSL_ROOT_DIR="$PREFIX" -DOPENSSL_USE_STATIC_LIBS=ON \
    -DBoost_INCLUDE_DIR="$BOOST_DIR/include" -DBOOST_ROOT="$BOOST_DIR" > cmake.log 2>&1 \
    && cmake --build lt-build -j "$JOBS" > lt.log 2>&1 && cmake --install lt-build > /dev/null \
    || { tail -40 cmake.log lt.log; exit 1; }

cp libtorrent/LICENSE "$PREFIX/LICENSE-libtorrent"
cp openssl/LICENSE.txt "$PREFIX/LICENSE-openssl"
rm -rf "$ROOT_DIR/.deps"
ditto "$PREFIX" "$ROOT_DIR/.deps"
echo "Done: $ROOT_DIR/.deps"
