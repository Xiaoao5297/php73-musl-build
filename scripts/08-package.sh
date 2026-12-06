#!/usr/bin/env bash
# Package the binaries produced by the configured variant:
#   <name>-cli  php only (pthreads included, for PocketMine/Zenith)
#   <name>-all  php, php-cgi, php-fpm, phpdbg (pthreads deliberately absent)
set -euo pipefail
source "$(dirname "$0")/lib.sh"

ARTIFACT_NAME="${ARTIFACT_NAME:-php-$PHP_VERSION-zts-linux-$MUSL_ARCH-musl-static-$VARIANT}"
STAGE_DIR="$BUILD_ROOT/stage/$ARTIFACT_NAME"
rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR"

strip_binary() {
    local src="$1" dest="$2" label="$3"
    cp "$src" "$dest"
    local before
    before="$(stat -c %s "$dest")"
    strip "$dest"
    note "$label size: $before -> $(stat -c %s "$dest") bytes"
}

log "stage $ARTIFACT_NAME"
if [ "$VARIANT" = all ]; then
    mkdir -p "$STAGE_DIR/etc/php-fpm.d"
    strip_binary "$SOURCE_DIR/sapi/cli/php"     "$STAGE_DIR/php"     "cli"
    strip_binary "$SOURCE_DIR/sapi/cgi/php-cgi" "$STAGE_DIR/php-cgi" "cgi"
    strip_binary "$SOURCE_DIR/sapi/fpm/php-fpm" "$STAGE_DIR/php-fpm" "fpm"
    strip_binary "$SOURCE_DIR/sapi/phpdbg/phpdbg" "$STAGE_DIR/phpdbg" "phpdbg"

    for bin in php php-cgi php-fpm; do
        "$STAGE_DIR/$bin" -v >/dev/null 2>&1 || die "stripped $bin failed to run"
    done
    "$STAGE_DIR/phpdbg" -V >/dev/null 2>&1 || die "stripped phpdbg failed to run"

    cp "$SOURCE_DIR/php.ini-production" "$SOURCE_DIR/php.ini-development" "$STAGE_DIR/"
    if [ -f "$SOURCE_DIR/sapi/fpm/php-fpm.conf" ]; then
        cp "$SOURCE_DIR/sapi/fpm/php-fpm.conf" "$STAGE_DIR/etc/php-fpm.conf.default"
    fi
    if [ -f "$SOURCE_DIR/sapi/fpm/php-fpm.d/www.conf" ]; then
        cp "$SOURCE_DIR/sapi/fpm/php-fpm.d/www.conf" "$STAGE_DIR/etc/php-fpm.d/www.conf.default"
    fi
    LAYOUT="php php-cgi php-fpm phpdbg (+ php.ini-*, etc/)"
    THREADS_NOTE="pthreads is intentionally absent: its module rejects the cgi/fpm SAPIs.
Use the -cli archive when you need pthreads."
else
    strip_binary "$SOURCE_DIR/sapi/cli/php" "$STAGE_DIR/php" "cli"
    "$STAGE_DIR/php" -n -r 'exit(PHP_VERSION === "7.3.33" && PHP_ZTS === 1 ? 0 : 1);' \
        || die "stripped CLI failed its smoke test"
    LAYOUT="php (CLI only)"
    THREADS_NOTE="pthreads, ds, igbinary, yaml and leveldb are compiled in."
fi

cp "$SOURCE_DIR/LICENSE" "$STAGE_DIR/LICENSE"
cat > "$STAGE_DIR/BUILD-INFO.txt" <<EOF
PHP $PHP_VERSION, ZTS, statically linked against musl.
Target: $TARGET
Variant: $VARIANT
Built with Zig $ZIG_VERSION (zig cc / zig c++, libc++).
Layout: $LAYOUT

$THREADS_NOTE

This is a Linux/musl binary, not an Android/Bionic build. It runs on
$MUSL_ARCH Linux and on Termux/Android (tested for aarch64).
EOF

tar -cJf "$OUTPUT_DIR/$ARTIFACT_NAME.tar.xz" -C "$BUILD_ROOT/stage" "$ARTIFACT_NAME"
sha256sum "$OUTPUT_DIR/$ARTIFACT_NAME.tar.xz" \
    | sed "s|$OUTPUT_DIR/||" > "$OUTPUT_DIR/$ARTIFACT_NAME.tar.xz.sha256"

log "output"
ls -lh "$OUTPUT_DIR"
cat "$OUTPUT_DIR"/*.sha256
