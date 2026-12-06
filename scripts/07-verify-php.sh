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
file "$PHP_BIN"
readelf -h "$PHP_BIN" | grep "Machine:" | tee "$OUTPUT_DIR/elf-header.txt"

grep -q "$EXPECT_MACHINE" "$OUTPUT_DIR/elf-header.txt" \
    || die "wrong ELF machine (expected $EXPECT_MACHINE)"
require_static "$PHP_BIN" "CLI"
note "no INTERP, no NEEDED"

log "php -v"
"$PHP_BIN" -n -v | tee "$OUTPUT_DIR/php-v.txt"

log "php -m"
"$PHP_BIN" -n -m | tee "$OUTPUT_DIR/php-m.txt"

if [ "$VARIANT" = all ]; then
    log "extension and runtime checks (without pthreads)"
    "$PHP_BIN" -n "$ROOT_DIR/tests/verify.php" --no-pthreads | tee "$OUTPUT_DIR/verify.txt"
else
    log "extension and runtime checks"
    "$PHP_BIN" -n "$ROOT_DIR/tests/verify.php" | tee "$OUTPUT_DIR/verify.txt"
fi

if [ "$VARIANT" = all ]; then
    log "other SAPIs"
    : > "$OUTPUT_DIR/sapi-versions.txt"
    for entry in "php-cgi:$SOURCE_DIR/sapi/cgi/php-cgi:-n:-v" \
                 "php-fpm:$SOURCE_DIR/sapi/fpm/php-fpm:-n:-v" \
                 "phpdbg:$SOURCE_DIR/sapi/phpdbg/phpdbg:-n:-V"; do
        name="${entry%%:*}"
        rest="${entry#*:}"
        bin="${rest%%:*}"
        rest="${rest#*:}"
        # phpdbg spells its version flag -V; its -v only disables quietness
        # and would drop into the interactive debugger.
        opt1="${rest%%:*}"
        opt2="${rest#*:}"

        [ -x "$bin" ] || die "missing $bin"
        require_static "$bin" "$name"

        # Keep each SAPI's output separate so a failure shows which binary
        # broke and why; "set +e" is needed to observe the exit status.
        set +e
        "$bin" "$opt1" "$opt2" > "$OUTPUT_DIR/$name-version.txt" 2>&1
        rc=$?
        set -e
        note "$name: exit $rc"
        cat "$OUTPUT_DIR/$name-version.txt"
        cat "$OUTPUT_DIR/$name-version.txt" >> "$OUTPUT_DIR/sapi-versions.txt"

        if [ "$rc" -ne 0 ]; then
            echo "::error title=$name::exit status $rc"
            die "$name failed to run"
        fi
        grep -q "PHP $PHP_VERSION" "$OUTPUT_DIR/$name-version.txt" \
            || die "$name reports the wrong version"
        if grep -qi "not supported by pthreads" "$OUTPUT_DIR/$name-version.txt"; then
            die "$name still contains pthreads"
        fi
    done
fi

log "verification passed"
