#!/usr/bin/env bash
# Prove the artifact is what we claim: right machine, fully static, working.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

export EXPECTED_PHP_VERSION="$PHP_VERSION"

case "$MUSL_ARCH" in
    aarch64) EXPECT_MACHINE="AArch64" ;;
    x86_64)  EXPECT_MACHINE="Advanced Micro Devices X86-64" ;;
    armv7)   EXPECT_MACHINE="ARM" ;;
    *) die "unknown arch: $MUSL_ARCH" ;;
esac

# phpdbg spells its version flag -V; its -v only disables quietness and would
# drop into the interactive debugger.
if [ "$VARIANT" = phpdbg ]; then
    MAIN_BIN="$SOURCE_DIR/sapi/phpdbg/phpdbg"
    MAIN_ARGS=(-n -V)
    MAIN_NAME="phpdbg"
else
    MAIN_BIN="$SOURCE_DIR/sapi/cli/php"
    MAIN_ARGS=(-n -v)
    MAIN_NAME="php"
fi
[ -x "$MAIN_BIN" ] || die "no $MAIN_NAME binary at $MAIN_BIN"

require_static() {
    local bin="$1" name="$2"
    file "$bin" | grep -q "statically linked" || die "$name is not statically linked"
    if readelf -l "$bin" | grep -q 'INTERP'; then
        die "$name contains a program interpreter"
    fi
    if readelf -d "$bin" 2>/dev/null | grep -q '(NEEDED)'; then
        readelf -d "$bin" >&2
        die "$name still has dynamic dependencies"
    fi
}

log "ELF ($VARIANT variant)"
file "$MAIN_BIN" | tee "$OUTPUT_DIR/elf-header.txt"
readelf -h "$MAIN_BIN" | grep "Machine:" | tee -a "$OUTPUT_DIR/elf-header.txt"

grep -q "$EXPECT_MACHINE" "$OUTPUT_DIR/elf-header.txt" \
    || die "wrong ELF machine (expected $EXPECT_MACHINE)"
require_static "$MAIN_BIN" "$MAIN_NAME"
note "no INTERP, no NEEDED"

log "$MAIN_NAME version"
"$MAIN_BIN" "${MAIN_ARGS[@]}" | tee "$OUTPUT_DIR/$MAIN_NAME-version.txt"
grep -q "PHP $PHP_VERSION" "$OUTPUT_DIR/$MAIN_NAME-version.txt" \
    || die "$MAIN_NAME reports the wrong version"

if [ "$VARIANT" = phpdbg ]; then
    log "phpdbg runtime checks"
    set +e
    "$MAIN_BIN" -n -qrr "$ROOT_DIR/tests/phpdbg-check.php" 2>&1 \
        | tee "$OUTPUT_DIR/verify.txt"
    rc=${PIPESTATUS[0]}
    set -e
    [ "$rc" -eq 0 ] || die "phpdbg exited with $rc"
    grep -q "phpdbg checks passed" "$OUTPUT_DIR/verify.txt" \
        || die "phpdbg did not reach the end of the checks"
else
    log "php -m"
    "$MAIN_BIN" -n -m | tee "$OUTPUT_DIR/php-m.txt"

    log "extension and runtime checks"
    "$MAIN_BIN" -n "$ROOT_DIR/tests/verify.php" | tee "$OUTPUT_DIR/verify.txt"
fi

log "verification passed"
