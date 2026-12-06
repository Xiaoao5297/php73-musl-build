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
log "apt-get update"
$SUDO apt-get update -qq
log "apt-get install"
$SUDO apt-get install -y --no-install-recommends \
    autoconf \
    automake \
    bison \
    ca-certificates \
    cmake \
    curl \
    file \
    git \
    libtool \
    make \
    patch \
    perl \
    pkg-config \
    re2c \
    xz-utils \
    binutils

note "$(cmake --version | head -1)"
note "$(autoconf --version | head -1)"
note "$(make --version | head -1)"
