#!/usr/bin/env bash
# Install host-side tools. Runs on Ubuntu 24.04 (x86_64 or aarch64).
set -euo pipefail
source "$(dirname "$0")/lib.sh"

if [ "$(id -u)" = "0" ]; then
    SUDO=""
else
    SUDO="sudo"
fi

export DEBIAN_FRONTEND=noninteractive

PACKAGES=(
    autoconf
    automake
    bison
    ca-certificates
    cmake
    curl
    file
    git
    libtool
    make
    patch
    perl
    pkg-config
    re2c
    xz-utils
    binutils
)
# 32-bit ARM has no native runner on GitHub, so configure's run-time probes
# are executed through qemu-arm via binfmt_misc.
if [ "$CROSS_EXEC" = 1 ]; then
    PACKAGES+=(qemu-user-static binfmt-support llvm)
fi

log "apt-get update"
$SUDO apt-get update -qq
log "apt-get install"
$SUDO apt-get install -y --no-install-recommends "${PACKAGES[@]}"

if [ "$CROSS_EXEC" = 1 ]; then
    log "enable qemu-arm binfmt handler"
    $SUDO systemctl restart systemd-binfmt 2>/dev/null || true
    if [ ! -e /proc/sys/fs/binfmt_misc/qemu-arm ]; then
        $SUDO update-binfmts --import qemu-arm 2>/dev/null || true
        $SUDO update-binfmts --enable qemu-arm 2>/dev/null || true
    fi
    [ -e /proc/sys/fs/binfmt_misc/qemu-arm ] \
        || die "qemu-arm binfmt handler is not registered"
    note "qemu-arm binfmt handler ready"
fi

note "$(cmake --version | head -1)"
note "$(autoconf --version | head -1)"
note "$(make --version | head -1)"
note "strip backend: $(strip_tool --version 2>/dev/null | head -1)"
