#!/usr/bin/env bash
# Package the CLI into the release tarball.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

ARTIFACT_NAME="${ARTIFACT_NAME:-php-$PHP_VERSION-zts-linux-$MUSL_ARCH-musl-static}"
STAGE_ROOT="$BUILD_ROOT/stage"
STAGE="$STAGE_ROOT/$ARTIFACT_NAME"
PHP_BIN="$SOURCE_DIR/sapi/cli/php"

mkdir -p "$OUTPUT_DIR"
rm -rf "$STAGE"
mkdir -p "$STAGE"

log "strip and copy binary"
cp "$PHP_BIN" "$STAGE/php"
size_before="$(stat -c %s "$STAGE/php")"
strip "$STAGE/php"
size_after="$(stat -c %s "$STAGE/php")"
note "size: $size_before -> $size_after bytes"

"$STAGE/php" -n -r 'exit(PHP_VERSION === "7.3.33" && PHP_ZTS === 1 ? 0 : 1);' \
    || die "stripped binary failed its smoke test"

cp "$SOURCE_DIR/LICENSE" "$STAGE/LICENSE"

cat > "$STAGE/BUILD-INFO.txt" <<EOF
PHP $PHP_VERSION, ZTS, statically linked against musl.
Target: $TARGET
Built with Zig $ZIG_VERSION (zig cc / zig c++).
Bundled extensions: ds igbinary yaml leveldb pthreads
plus the extensions listed in \`./php -n -m\`.

This is a Linux/musl binary, not an Android/Bionic build. It runs on
aarch64/x86_64 Linux and on Termux/Android (tested for aarch64).
EOF

log "create tarball"
tar -cJf "$OUTPUT_DIR/$ARTIFACT_NAME.tar.xz" -C "$STAGE_ROOT" "$ARTIFACT_NAME"
sha256sum "$OUTPUT_DIR/$ARTIFACT_NAME.tar.xz" \
    | sed "s|$OUTPUT_DIR/||" > "$OUTPUT_DIR/$ARTIFACT_NAME.tar.xz.sha256"

log "output"
ls -lh "$OUTPUT_DIR"
cat "$OUTPUT_DIR/$ARTIFACT_NAME.tar.xz.sha256"
