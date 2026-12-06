#!/usr/bin/env bash
# Prove the artifact is what we claim: right machine, fully static, ZTS, extensions working.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

PHP_BIN="$SOURCE_DIR/sapi/cli/php"
[ -x "$PHP_BIN" ] || die "no CLI binary at $PHP_BIN"

case "$MUSL_ARCH" in
    aarch64) EXPECT_MACHINE="AArch64" ;;
    x86_64)  EXPECT_MACHINE="Advanced Micro Devices X86-64" ;;
    *) die "unknown arch: $MUSL_ARCH" ;;
esac

log "ELF"
file "$PHP_BIN"
readelf -h "$PHP_BIN" | grep "Machine:" | tee "$OUTPUT_DIR/elf-header.txt"

grep -q "$EXPECT_MACHINE" "$OUTPUT_DIR/elf-header.txt" \
    || die "wrong ELF machine (expected $EXPECT_MACHINE)"
file "$PHP_BIN" | grep -q "statically linked" || die "binary is not statically linked"

if readelf -l "$PHP_BIN" | grep -q 'INTERP'; then
    die "ELF still contains a program interpreter"
fi
if readelf -d "$PHP_BIN" 2>/dev/null | grep -q '(NEEDED)'; then
    readelf -d "$PHP_BIN" >&2
    die "ELF still has dynamic dependencies"
fi
note "no INTERP, no NEEDED"

log "php -v"
"$PHP_BIN" -n -v | tee "$OUTPUT_DIR/php-v.txt"

log "php -m"
"$PHP_BIN" -n -m | tee "$OUTPUT_DIR/php-m.txt"

log "extension and runtime checks"
"$PHP_BIN" -n "$ROOT_DIR/tests/verify.php" | tee "$OUTPUT_DIR/verify.txt"

log "verification passed"
