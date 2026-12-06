#!/usr/bin/env bash
# Shared environment for every build step. Sourced, never executed directly.
set -euo pipefail

: "${TARGET:?TARGET is required, e.g. aarch64-linux-musl}"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=../versions.env
. "$ROOT_DIR/versions.env"
: "${PHP_VERSION:?PHP_VERSION is required}"
BUILD_ROOT="${BUILD_ROOT:-$ROOT_DIR/build}"
DOWNLOAD_DIR="${DOWNLOAD_DIR:-$ROOT_DIR/downloads}"
MUSL_PREFIX="${MUSL_PREFIX:-$BUILD_ROOT/prefix}"
TOOLCHAIN_DIR="${TOOLCHAIN_DIR:-$BUILD_ROOT/toolchain}"
ZIG_DIR="${ZIG_DIR:-$BUILD_ROOT/tools/zig}"
SOURCE_DIR="${SOURCE_DIR:-$BUILD_ROOT/php-src-$VARIANT}"
LOG_DIR="${LOG_DIR:-$BUILD_ROOT/logs}"
OUTPUT_DIR="${OUTPUT_DIR:-$ROOT_DIR/output}"
MUSL_ARCH="${TARGET%%-linux-musl}"
# Two build variants are produced per target: "cli" bundles the CLI SAPI with
# pthreads (the PocketMine/Zenith recipe), "phpdbg" bundles the phpdbg SAPI.
# pthreads refuses to start under cgi/fpm, so it is only enabled for the CLI.
VARIANT="${VARIANT:-cli}"
case "$VARIANT" in
    cli|phpdbg) ;;
    *) echo "ERROR: VARIANT must be cli or phpdbg, got '$VARIANT'" >&2; exit 2 ;;
esac
JOBS="${JOBS:-$(nproc)}"

# Every script may write reports here; 08 ships the whole directory.
mkdir -p "$OUTPUT_DIR"

die()  { printf 'ERROR: %s\n' "$*" >&2; exit 1; }
log()  { printf '\n==> %s\n' "$*"; }
note() { printf '    %s\n' "$*"; }

fail_log() {
    local name="$1"
    printf '\n--- tail of %s log ---\n' "$name" >&2
    tail -n 80 "$LOG_DIR/$name.log" >&2 || true
    die "$name failed"
}

setup_build_env() {
    export CC="$TOOLCHAIN_DIR/zigcc"
    export CXX="$TOOLCHAIN_DIR/zigcxx"
    export AR="$TOOLCHAIN_DIR/zigar"
    export RANLIB="$TOOLCHAIN_DIR/zigranlib"
    export NM="nm"
    export STRIP="strip"

    export CFLAGS="${CFLAGS:--O2 -fPIC -I$MUSL_PREFIX/include -Wno-error}"
    export CXXFLAGS="${CXXFLAGS:-$CFLAGS}"
    export CPPFLAGS="${CPPFLAGS:--I$MUSL_PREFIX/include}"
    export LDFLAGS="${LDFLAGS:--static -L$MUSL_PREFIX/lib}"

    # pkg-config must never fall back to the host's glibc .pc files.
    export PKG_CONFIG_DIR=
    export PKG_CONFIG_PATH=
    export PKG_CONFIG_LIBDIR="$MUSL_PREFIX/lib/pkgconfig:$MUSL_PREFIX/share/pkgconfig"
    export PKG_CONFIG_SYSROOT_DIR=

    export PATH="$MUSL_PREFIX/bin:$TOOLCHAIN_DIR:$PATH"
}
