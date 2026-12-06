#!/usr/bin/env bash
# Download the pinned Zig release for the host arch and generate target wrappers.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

case "$(uname -m)" in
    aarch64|arm64) HOST_ARCH=aarch64 ;;
    x86_64|amd64)  HOST_ARCH=x86_64 ;;
    *) die "unsupported host arch: $(uname -m)" ;;
esac

ZIG_TARBALL_VAR="ZIG_TARBALL_${HOST_ARCH}_linux"
ZIG_SHA256_VAR="ZIG_SHA256_${HOST_ARCH}_linux"
ZIG_URL="${!ZIG_TARBALL_VAR}"
ZIG_SHA256="${!ZIG_SHA256_VAR}"
ZIG_FILE="$DOWNLOAD_DIR/zig-$HOST_ARCH-linux-$ZIG_VERSION.tar.xz"

mkdir -p "$DOWNLOAD_DIR" "$TOOLCHAIN_DIR"

if [ ! -f "$ZIG_FILE" ] || [ "$(sha256sum "$ZIG_FILE" | cut -d' ' -f1)" != "$ZIG_SHA256" ]; then
    log "download zig $ZIG_VERSION ($HOST_ARCH-linux)"
    curl -fL --retry 3 --retry-delay 2 --max-time 900 -o "$ZIG_FILE.part" "$ZIG_URL" \
        || die "cannot download $ZIG_URL"
    actual="$(sha256sum "$ZIG_FILE.part" | cut -d' ' -f1)"
    [ "$actual" = "$ZIG_SHA256" ] || die "zig checksum mismatch: $actual"
    mv "$ZIG_FILE.part" "$ZIG_FILE"
fi

if [ ! -x "$ZIG_DIR/zig" ]; then
    log "unpack zig"
    rm -rf "$ZIG_DIR"
    mkdir -p "$ZIG_DIR"
    tar -xf "$ZIG_FILE" -C "$ZIG_DIR" --strip-components=1
fi

[ "$("$ZIG_DIR/zig" version)" = "$ZIG_VERSION" ] || die "unexpected zig version"
note "zig $ZIG_VERSION at $ZIG_DIR"

log "generate wrappers for $TARGET"

cat > "$TOOLCHAIN_DIR/zigcc" <<EOF
#!/bin/sh
# zig cc wrapper used as \$CC. Rewrites the version probes autoconf uses.
ZIG="$ZIG_DIR/zig"
TARGET="$TARGET"
args=""
for a in "\$@"; do
    case "\$a" in
        -V|-qversion) args="\$args --version" ;;
        *) args="\$args \$a" ;;
    esac
done
exec "\$ZIG" cc -target "\$TARGET" -Wno-error=date-time \$args
EOF

cat > "$TOOLCHAIN_DIR/zigcxx" <<EOF
#!/bin/sh
# zig c++ wrapper used as \$CXX.
ZIG="$ZIG_DIR/zig"
TARGET="$TARGET"
args=""
for a in "\$@"; do
    case "\$a" in
        -V|-qversion) args="\$args --version" ;;
        *) args="\$args \$a" ;;
    esac
done
exec "\$ZIG" c++ -target "\$TARGET" -Wno-error=date-time \$args
EOF

cat > "$TOOLCHAIN_DIR/zigar" <<EOF
#!/bin/sh
exec "$ZIG_DIR/zig" ar "\$@"
EOF

cat > "$TOOLCHAIN_DIR/zigranlib" <<EOF
#!/bin/sh
exec "$ZIG_DIR/zig" ranlib "\$@"
EOF

chmod +x "$TOOLCHAIN_DIR"/zigcc "$TOOLCHAIN_DIR"/zigcxx \
         "$TOOLCHAIN_DIR"/zigar "$TOOLCHAIN_DIR"/zigranlib

"$TOOLCHAIN_DIR/zigcc" --version

# Configure decides cross-compiling by looking at --host, which we deliberately
# do not pass (the wrapper targets another CPU, but probes must still run).
# Prove that the kernel can execute a freshly built ARM binary before the long
# dependency build starts.
if [ "$CROSS_EXEC" = 1 ]; then
    log "check that $TARGET binaries execute"
    probe_dir="$BUILD_ROOT/exec-probe"
    mkdir -p "$probe_dir"
    printf '#include <stdio.h>\nint main(void) { return 42; }\n' > "$probe_dir/probe.c"
    "$TOOLCHAIN_DIR/zigcc" -static -O2 "$probe_dir/probe.c" -o "$probe_dir/probe" \
        || die "cannot compile the $TARGET execution probe"
    file "$probe_dir/probe" | grep -qi 'ARM' \
        || die "execution probe is not an ARM binary"
    set +e
    "$probe_dir/probe"
    probe_rc=$?
    set -e
    [ "$probe_rc" -eq 42 ] \
        || die "$TARGET binaries do not execute here (exit $probe_rc); check qemu-arm/binfmt"
    note "qemu-arm execution works"
fi
