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
    log "prepare qemu-arm binfmt handler"

    # /proc/sys/fs/binfmt_misc is not always mounted on the hosted runners.
    if [ ! -e /proc/sys/fs/binfmt_misc/register ]; then
        $SUDO modprobe binfmt_misc 2>/dev/null || true
        $SUDO mount -t binfmt_misc binfmt_misc /proc/sys/fs/binfmt_misc 2>/dev/null || true
    fi
    $SUDO systemctl restart systemd-binfmt 2>/dev/null || true

    if [ ! -e /proc/sys/fs/binfmt_misc/qemu-arm ]; then
        # binfmt-support ships /usr/share/binfmts/qemu-arm; importing all
        # definitions is what its own postinst does.
        $SUDO update-binfmts --import 2>/dev/null || true
        $SUDO update-binfmts --enable qemu-arm 2>/dev/null || true
    fi

    if [ ! -e /proc/sys/fs/binfmt_misc/qemu-arm ]; then
        # Last resort: register the ELF32 ARM EABI handler by hand (magic and
        # mask are the ones Debian's qemu-arm definition uses).
        {
            printf ':qemu-arm:M::'
            printf '\x7fELF\x01\x01\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x00\x28\x00'
            printf ':'
            printf '\xff\xff\xff\xff\xff\xff\xff\x00\xff\xff\xff\xff\xff\xff\xff\xff\xfe\xff\xff\xff'
            printf ':/usr/bin/qemu-arm-static:F\n'
        } | $SUDO tee /proc/sys/fs/binfmt_misc/register >/dev/null 2>&1 || true
    fi

    if [ ! -e /proc/sys/fs/binfmt_misc/qemu-arm ]; then
        $SUDO ls /proc/sys/fs/binfmt_misc/ || true
        ls -l /usr/bin/qemu-arm-static 2>/dev/null || true
        $SUDO update-binfmts --display qemu-arm 2>&1 | head -20 || true
        die "qemu-arm binfmt handler is not registered"
    fi
    note "qemu-arm binfmt handler ready"
fi

note "$(cmake --version | head -1)"
note "$(autoconf --version | head -1)"
note "$(make --version | head -1)"
note "strip backend: $(strip_tool --version 2>/dev/null | head -1)"
