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

# Extension releases differ by PHP series:
# - pthreads 3.2.1dev rejects PHP < 7.2, so 7.0/7.1 use krakjoe/pthreads 3.1.6;
#   PHP 8.0 requires the PocketMine fork pmmp/pthreads 4.2.1.
# - yaml 2.2.4 requires PHP >= 7.1, so 7.0 uses yaml 2.0.4.
# - ds 1.4.0 officially requires PHP >= 7.3, so 7.0/7.1 use ds 1.3.0.
case "$PHP_SERIES" in
    8.*)
        PTHREADS_SRC="$ROOT_DIR/extensions/pthreads-4.2.1"
        DS_SRC="$ROOT_DIR/extensions/ds"
        YAML_SRC="$ROOT_DIR/extensions/yaml"
        ;;
    7.0)
        PTHREADS_SRC="$ROOT_DIR/extensions/pthreads-3.1.6"
        DS_SRC="$ROOT_DIR/extensions/ds-1.3.0"
        YAML_SRC="$ROOT_DIR/extensions/yaml-2.0.4"
        ;;
    7.1)
        PTHREADS_SRC="$ROOT_DIR/extensions/pthreads-3.1.6"
        DS_SRC="$ROOT_DIR/extensions/ds-1.3.0"
        YAML_SRC="$ROOT_DIR/extensions/yaml"
        ;;
    7.2|7.3)
        PTHREADS_SRC="$ROOT_DIR/extensions/pthreads"
        DS_SRC="$ROOT_DIR/extensions/ds"
        YAML_SRC="$ROOT_DIR/extensions/yaml"
        ;;
    *)
        die "unsupported PHP series: $PHP_SERIES"
        ;;
esac
for d in "$PTHREADS_SRC" "$DS_SRC" "$YAML_SRC" "$ROOT_DIR/extensions/igbinary" "$ROOT_DIR/extensions/leveldb"; do
    [ -d "$d" ] || die "missing extension source at $d"
done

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
    case "$name" in
        pthreads) src="$PTHREADS_SRC" ;;
        ds)       src="$DS_SRC" ;;
        yaml)     src="$YAML_SRC" ;;
    esac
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
