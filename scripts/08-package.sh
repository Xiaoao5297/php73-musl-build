#!/usr/bin/env bash
# Package one variant per target, twice: a stripped release archive and an
# unstripped debug archive with the DWARF data the compiler emitted.
#
#   <name>-cli.tar.xz / <name>-cli-debug.tar.xz
#   <name>-phpdbg.tar.xz / <name>-phpdbg-debug.tar.xz
set -euo pipefail
source "$(dirname "$0")/lib.sh"

ARTIFACT_NAME="${ARTIFACT_NAME:-php-$PHP_VERSION-zts-linux-$MUSL_ARCH-musl-static}"
PACKAGE_BASE="$ARTIFACT_NAME-$VARIANT"
STAGE_ROOT="$BUILD_ROOT/stage"
PHP_SERIES="${PHP_VERSION%.*}"
rm -rf "$STAGE_ROOT"

if [ "$VARIANT" = phpdbg ]; then
    SRC_BIN="$SOURCE_DIR/sapi/phpdbg/phpdbg"
    BIN_NAME="phpdbg"
    SMOKE=("$SRC_BIN" -n -V)
else
    SRC_BIN="$SOURCE_DIR/sapi/cli/php"
    BIN_NAME="php"
    SMOKE=("$SRC_BIN" -n -r "exit(PHP_VERSION === '$PHP_VERSION' && PHP_ZTS === 1 ? 0 : 1);")
fi
[ -x "$SRC_BIN" ] || die "missing $SRC_BIN"

write_meta() {
    local dir="$1" debug="$2"
    local extensions_line="ds igbinary yaml leveldb"
    local thread_ext="pthreads"
    local thread_classes="Thread, Worker, Pool"
    local extra_note=""
    if [ "$PHP_SERIES" = "5.6" ]; then
        extensions_line="igbinary yaml leveldb"
        extra_note=$'\nPHP 5.6 omits ds (no PHP 5-compatible release) and openssl\n(PHP 5.6 ext/openssl cannot build against OpenSSL 1.1).'
    fi
    case "$PHP_SERIES" in
        8.1|8.2|8.3)
            thread_ext="pmmpthread"
            thread_classes="pmmp\\thread\\Thread, Worker, Pool"
            ;;
    esac
    cp "$SOURCE_DIR/LICENSE" "$dir/LICENSE"
    cat > "$dir/BUILD-INFO.txt" <<EOF
PHP $PHP_VERSION, ZTS, statically linked against musl.
Target: $TARGET
Variant: $VARIANT
Debug symbols: $([ "$debug" = 1 ] && echo "present (unstripped, DWARF 4, -O2)" || echo "stripped")
Built with Zig $ZIG_VERSION (zig cc, libc++).

Bundled extensions: $extensions_line
$([ "$VARIANT" = cli ] && echo "plus $thread_ext ($thread_classes)")
$([ "$VARIANT" = phpdbg ] && echo "$thread_ext is intentionally absent: phpdbg is built as a debugger without it")
$extra_note
This is a Linux/musl binary, not an Android/Bionic build. It runs on
$MUSL_ARCH Linux and on Termux/Android (tested for aarch64).
EOF
}

package_one() {
    local debug="$1" suffix="" dir out
    [ "$debug" = 1 ] && suffix="-debug"
    dir="$STAGE_ROOT/$PACKAGE_BASE$suffix"
    out="$PACKAGE_BASE$suffix"

    mkdir -p "$dir"
    cp "$SRC_BIN" "$dir/$BIN_NAME"
    if [ "$debug" = 0 ]; then
        local before
        before="$(stat -c %s "$dir/$BIN_NAME")"
        strip_tool "$dir/$BIN_NAME"
        note "$out: $before -> $(stat -c %s "$dir/$BIN_NAME") bytes (stripped)"
    else
        note "$out: $(stat -c %s "$dir/$BIN_NAME") bytes (unstripped)"
    fi
    write_meta "$dir" "$debug"

    tar -cJf "$OUTPUT_DIR/$out.tar.xz" -C "$STAGE_ROOT" "$(basename "$dir")"
    sha256sum "$OUTPUT_DIR/$out.tar.xz" \
        | sed "s|$OUTPUT_DIR/||" > "$OUTPUT_DIR/$out.tar.xz.sha256"
    ls -l "$OUTPUT_DIR/$out.tar.xz"
}

log "smoke test $BIN_NAME"
"${SMOKE[@]}" >/dev/null || die "$BIN_NAME failed its pre-packaging smoke test"

log "package $PACKAGE_BASE"
package_one 0
package_one 1

log "output"
ls -lh "$OUTPUT_DIR"
cat "$OUTPUT_DIR"/*.sha256
