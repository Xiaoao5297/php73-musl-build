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
SOURCE_DIR="${SOURCE_DIR:-$BUILD_ROOT/php-src-$PHP_VERSION-$VARIANT}"
LOG_DIR="${LOG_DIR:-$BUILD_ROOT/logs}"
OUTPUT_DIR="${OUTPUT_DIR:-$ROOT_DIR/output}"
# Map the Zig target to the name used in artifacts and to the naming that
# OpenSSL's Configure expects. armv7 is the 32-bit hard-float ABI that matches
# Android's armeabi-v7a (Zig target arm-linux-musleabihf).
case "$TARGET" in
    aarch64-linux-musl)   MUSL_ARCH=aarch64; OPENSSL_TARGET=linux-aarch64 ;;
    x86_64-linux-musl)    MUSL_ARCH=x86_64;  OPENSSL_TARGET=linux-x86_64 ;;
    arm-linux-musleabihf) MUSL_ARCH=armv7;   OPENSSL_TARGET=linux-armv4 ;;
    *) echo "ERROR: unsupported TARGET '$TARGET'" >&2; exit 2 ;;
esac
# 32-bit ARM binaries cannot run on an aarch64 runner without qemu-arm, so the
# build relies on binfmt_misc for configure's run-time probes.
CROSS_EXEC=0
case "$TARGET" in arm-*) CROSS_EXEC=1 ;; esac
# Two build variants are produced per target: "cli" bundles the CLI SAPI with
# pthreads (the PocketMine/Zenith recipe), "phpdbg" bundles the phpdbg SAPI.
# pthreads refuses to start under cgi/fpm, so it is only enabled for the CLI.
VARIANT="${VARIANT:-cli}"
case "$VARIANT" in
    cli|phpdbg) ;;
    *) echo "ERROR: VARIANT must be cli or phpdbg, got '$VARIANT'" >&2; exit 2 ;;
esac
JOBS="${JOBS:-$(nproc)}"

# GNU strip from the host's binutils is not guaranteed to know every ELF
# machine (an arm64 binutils may lack the 32-bit ARM backend). llvm-strip is
# multi-target, so prefer it whenever it is installed; fall back to strip for
# native targets, where the host backend always matches. Resolve lazily, since
# 00 may install LLVM after this file is sourced.
strip_tool() {
    if command -v llvm-strip >/dev/null 2>&1; then
        llvm-strip "$@"
    elif compgen -G "/usr/lib/llvm-*/bin/llvm-strip" >/dev/null 2>&1; then
        "$(ls -1 /usr/lib/llvm-*/bin/llvm-strip | sort -V | tail -n 1)" "$@"
    else
        strip "$@"
    fi
}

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
