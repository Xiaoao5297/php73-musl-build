#!/usr/bin/env bash
# Produce two archives per target:
#   <name>-cli.tar.xz  the CLI binary only (drop-in for PocketMine/Zenith)
#   <name>-all.tar.xz  every SAPI produced by the build (CLI, CGI, FPM, phpdbg)
set -euo pipefail
source "$(dirname "$0")/lib.sh"

ARTIFACT_NAME="${ARTIFACT_NAME:-php-$PHP_VERSION-zts-linux-$MUSL_ARCH-musl-static}"
STAGE_ROOT="$BUILD_ROOT/stage"
rm -rf "$STAGE_ROOT"

strip_binary() {
    local src="$1" dest="$2" label="$3"
    cp "$src" "$dest"
    local before
    before="$(stat -c %s "$dest")"
    strip "$dest"
    note "$label size: $before -> $(stat -c %s "$dest") bytes"
}

write_meta() {
    local dir="$1" layout="$2"
    cp "$SOURCE_DIR/LICENSE" "$dir/LICENSE"
    cat > "$dir/BUILD-INFO.txt" <<EOF
PHP $PHP_VERSION, ZTS, statically linked against musl.
Target: $TARGET
Built with Zig $ZIG_VERSION (zig cc / zig c++, libc++).
Bundled extensions: ds igbinary yaml leveldb pthreads
plus the extensions listed in \`./php -n -m\`.
Layout: $layout

This is a Linux/musl binary, not an Android/Bionic build. It runs on
$MUSL_ARCH Linux and on Termux/Android (tested for aarch64).
EOF
}

tarball() {
    local dir="$1" out="$2"
    tar -cJf "$OUTPUT_DIR/$out.tar.xz" -C "$STAGE_ROOT" "$(basename "$dir")"
    sha256sum "$OUTPUT_DIR/$out.tar.xz" \
        | sed "s|$OUTPUT_DIR/||" > "$OUTPUT_DIR/$out.tar.xz.sha256"
}

# --- CLI only -------------------------------------------------------------
CLI_NAME="$ARTIFACT_NAME-cli"
CLI_STAGE="$STAGE_ROOT/$CLI_NAME"
mkdir -p "$CLI_STAGE"
log "stage $CLI_NAME"
strip_binary "$SOURCE_DIR/sapi/cli/php" "$CLI_STAGE/php" "cli"
"$CLI_STAGE/php" -n -r 'exit(PHP_VERSION === "7.3.33" && PHP_ZTS === 1 ? 0 : 1);' \
    || die "stripped CLI failed its smoke test"
write_meta "$CLI_STAGE" "php (CLI only)"
tarball "$CLI_STAGE" "$CLI_NAME"

# --- every SAPI -----------------------------------------------------------
ALL_NAME="$ARTIFACT_NAME-all"
ALL_STAGE="$STAGE_ROOT/$ALL_NAME"
mkdir -p "$ALL_STAGE/etc/php-fpm.d"
log "stage $ALL_NAME"

strip_binary "$SOURCE_DIR/sapi/cli/php"    "$ALL_STAGE/php"     "cli"
strip_binary "$SOURCE_DIR/sapi/cgi/php-cgi" "$ALL_STAGE/php-cgi" "cgi"
strip_binary "$SOURCE_DIR/sapi/fpm/php-fpm" "$ALL_STAGE/php-fpm" "fpm"
strip_binary "$SOURCE_DIR/sapi/phpdbg/phpdbg" "$ALL_STAGE/phpdbg" "phpdbg"

for bin in php php-cgi php-fpm phpdbg; do
    "$ALL_STAGE/$bin" -n -v >/dev/null || die "stripped $bin failed to run"
done

cp "$SOURCE_DIR/php.ini-production" "$SOURCE_DIR/php.ini-development" "$ALL_STAGE/"

# FPM configuration templates, when the build generated them.
if [ -f "$SOURCE_DIR/sapi/fpm/php-fpm.conf" ]; then
    cp "$SOURCE_DIR/sapi/fpm/php-fpm.conf" "$ALL_STAGE/etc/php-fpm.conf.default"
fi
if [ -f "$SOURCE_DIR/sapi/fpm/php-fpm.d/www.conf" ]; then
    cp "$SOURCE_DIR/sapi/fpm/php-fpm.d/www.conf" "$ALL_STAGE/etc/php-fpm.d/www.conf.default"
fi

write_meta "$ALL_STAGE" "php php-cgi php-fpm phpdbg (+ php.ini-*, etc/)"
tarball "$ALL_STAGE" "$ALL_NAME"

log "output"
ls -lh "$OUTPUT_DIR"
cat "$OUTPUT_DIR"/*.sha256
