#!/usr/bin/env bash
# Unpack PHP, apply the musl patches, graft in the PECL extensions, rebuild configure.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
setup_build_env

log "unpack php-$PHP_VERSION"
PHP_SERIES="${PHP_VERSION%.*}"
rm -rf "$SOURCE_DIR"
mkdir -p "$SOURCE_DIR"
tar -xf "$DOWNLOAD_DIR/php-$PHP_VERSION.tar.xz" -C "$SOURCE_DIR" --strip-components=1

log "apply php patches ($PHP_VERSION)"
PATCH_DIR="$ROOT_DIR/patches/php/$PHP_SERIES"
[ -d "$PATCH_DIR" ] || die "no patch directory for PHP $PHP_VERSION at $PATCH_DIR"
for p in "$PATCH_DIR"/*.patch; do
    note "$(basename "$p")"
    patch -d "$SOURCE_DIR" -p1 --batch --forward < "$p" \
        || die "patch failed: $(basename "$p")"
done

# PHP 7.x uses krakjoe/pthreads 3.2.1dev; PHP 8.0 requires the PocketMine
# fork pmmp/pthreads 4.2.1, which is the only branch with PHP 8 support.
case "$PHP_SERIES" in
    8.*) PTHREADS_SRC="$ROOT_DIR/extensions/pthreads-4.2.1" ;;
    *)   PTHREADS_SRC="$ROOT_DIR/extensions/pthreads" ;;
esac
[ -d "$PTHREADS_SRC" ] || die "missing pthreads source at $PTHREADS_SRC"

log "graft extensions into ext/ ($VARIANT variant)"
for name in ds igbinary yaml leveldb pthreads; do
    if [ "$name" = pthreads ] && [ "$VARIANT" = phpdbg ]; then
        # pthreads only whitelists cli/phpdbg and is "not really supported"
        # under phpdbg; the debugger build leaves it out so that phpdbg is
        # usable without a thread module that can abort it at MINIT.
        note "pthreads skipped (variant phpdbg)"
        continue
    fi
    src="$ROOT_DIR/extensions/$name"
    if [ "$name" = pthreads ]; then
        src="$PTHREADS_SRC"
    fi
    rm -rf "$SOURCE_DIR/ext/$name"
    cp -R "$src" "$SOURCE_DIR/ext/$name"
    find "$SOURCE_DIR/ext/$name" \
        \( -name '*.o' -o -name '*.lo' -o -name '.libs' -o -name '.deps' \) \
        -prune -exec rm -rf {} +
    note "$name -> $(du -sh "$SOURCE_DIR/ext/$name" | cut -f1)"
done

log "buildconf --force"
(
    set -x
    cd "$SOURCE_DIR"
    ./buildconf --force
) >"$LOG_DIR/buildconf.log" 2>&1 || fail_log buildconf

[ -x "$SOURCE_DIR/configure" ] || die "buildconf did not produce configure"
