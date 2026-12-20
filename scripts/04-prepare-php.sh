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
if [ -d "$PATCH_DIR" ]; then
    for p in "$PATCH_DIR"/*.patch; do
        [ -e "$p" ] || continue
        note "$(basename "$p")"
        patch -d "$SOURCE_DIR" -p1 --batch --forward < "$p" \
            || die "patch failed: $(basename "$p")"
    done
else
    note "no patches for PHP $PHP_VERSION"
fi

# Extension releases differ by PHP series:
# - pthreads 3.2.1dev rejects PHP < 7.2, so 7.0 uses krakjoe/pthreads 3.1.6,
#   7.1 uses the last 3.1.7dev snapshot before the 7.2+ guard, and 5.6 uses
#   krakjoe/pthreads 2.0.10; PHP 7.4 uses pmmp/pthreads 4.0.0 (requires
#   PHP >= 7.4), PHP 8.0 requires the PocketMine fork pmmp/pthreads 4.2.1,
#   and PHP 8.1+ requires pmmpthread 6.x.
# - yaml 2.2.4 requires PHP >= 7.1, so 7.0 uses yaml 2.0.4 and 5.6 uses
#   yaml 1.3.2; PHP 8.1+ uses yaml 2.3.0.
# - ds 1.4.0 officially requires PHP >= 7.3, so 7.0/7.1 use ds 1.3.0 and
#   PHP 5.6 has no compatible ds release (ds is omitted there); PHP 8.1+ uses
#   ds 1.6.0 (keeps Ds\Vector; ds 2.x redesigns the API).
# - igbinary 3.2.16 and pmmp/php-leveldb require PHP >= 7.0, so 5.6 uses
#   igbinary 2.0.8 and leveldb 0.1.5.
THREAD_NAME=pthreads
case "$PHP_SERIES" in
    8.0)
        PTHREADS_SRC="$ROOT_DIR/extensions/pthreads-4.2.1"
        DS_SRC="$ROOT_DIR/extensions/ds"
        YAML_SRC="$ROOT_DIR/extensions/yaml"
        IGBINARY_SRC="$ROOT_DIR/extensions/igbinary"
        LEVELDB_SRC="$ROOT_DIR/extensions/leveldb"
        ;;
    8.1|8.2|8.3)
        PTHREADS_SRC="$ROOT_DIR/extensions/pmmpthread-6.3.0"
        THREAD_NAME=pmmpthread
        DS_SRC="$ROOT_DIR/extensions/ds-1.6.0"
        YAML_SRC="$ROOT_DIR/extensions/yaml-2.3.0"
        IGBINARY_SRC="$ROOT_DIR/extensions/igbinary"
        LEVELDB_SRC="$ROOT_DIR/extensions/leveldb"
        ;;
    7.0)
        PTHREADS_SRC="$ROOT_DIR/extensions/pthreads-3.1.6"
        DS_SRC="$ROOT_DIR/extensions/ds-1.3.0"
        YAML_SRC="$ROOT_DIR/extensions/yaml-2.0.4"
        IGBINARY_SRC="$ROOT_DIR/extensions/igbinary"
        LEVELDB_SRC="$ROOT_DIR/extensions/leveldb"
        ;;
    7.1)
        PTHREADS_SRC="$ROOT_DIR/extensions/pthreads-3.1.7dev"
        DS_SRC="$ROOT_DIR/extensions/ds-1.3.0"
        YAML_SRC="$ROOT_DIR/extensions/yaml"
        IGBINARY_SRC="$ROOT_DIR/extensions/igbinary"
        LEVELDB_SRC="$ROOT_DIR/extensions/leveldb"
        ;;
    7.2|7.3)
        PTHREADS_SRC="$ROOT_DIR/extensions/pthreads"
        DS_SRC="$ROOT_DIR/extensions/ds"
        YAML_SRC="$ROOT_DIR/extensions/yaml"
        IGBINARY_SRC="$ROOT_DIR/extensions/igbinary"
        LEVELDB_SRC="$ROOT_DIR/extensions/leveldb"
        ;;
    7.4)
        PTHREADS_SRC="$ROOT_DIR/extensions/pthreads-4.0.0"
        DS_SRC="$ROOT_DIR/extensions/ds"
        YAML_SRC="$ROOT_DIR/extensions/yaml"
        IGBINARY_SRC="$ROOT_DIR/extensions/igbinary"
        LEVELDB_SRC="$ROOT_DIR/extensions/leveldb"
        ;;
    5.6)
        PTHREADS_SRC="$ROOT_DIR/extensions/pthreads-2.0.10"
        DS_SRC=""
        YAML_SRC="$ROOT_DIR/extensions/yaml-1.3.2"
        IGBINARY_SRC="$ROOT_DIR/extensions/igbinary-2.0.8"
        LEVELDB_SRC="$ROOT_DIR/extensions/leveldb-0.1.5"
        ;;
    *)
        die "unsupported PHP series: $PHP_SERIES"
        ;;
esac
required_ext_dirs=("$PTHREADS_SRC" "$YAML_SRC" "$IGBINARY_SRC" "$LEVELDB_SRC")
if [ -n "$DS_SRC" ]; then
    required_ext_dirs+=("$DS_SRC")
fi
for d in "${required_ext_dirs[@]}"; do
    [ -d "$d" ] || die "missing extension source at $d"
done

log "graft extensions into ext/ ($VARIANT variant)"
for name in ds igbinary yaml leveldb "$THREAD_NAME"; do
    if [ "$name" = ds ] && [ -z "$DS_SRC" ]; then
        note "ds skipped (no PHP 5.6-compatible release)"
        continue
    fi
    if [ "$name" = "$THREAD_NAME" ] && [ "$VARIANT" = phpdbg ]; then
        # pthreads/pmmpthread only whitelist cli/phpdbg and are "not really
        # supported" under phpdbg; the debugger build leaves the thread
        # module out so that phpdbg is usable without a thread extension that
        # can abort it at MINIT.
        note "$THREAD_NAME skipped (variant phpdbg)"
        continue
    fi
    src="$ROOT_DIR/extensions/$name"
    case "$name" in
        pthreads|pmmpthread) src="$PTHREADS_SRC" ;;
        ds)       src="$DS_SRC" ;;
        yaml)     src="$YAML_SRC" ;;
        igbinary) src="$IGBINARY_SRC" ;;
        leveldb)  src="$LEVELDB_SRC" ;;
    esac
    rm -rf "$SOURCE_DIR/ext/$name"
    cp -R "$src" "$SOURCE_DIR/ext/$name"
    find "$SOURCE_DIR/ext/$name" \
        \( -name '*.o' -o -name '*.lo' -o -name '.libs' -o -name '.deps' \) \
        -prune -exec rm -rf {} +
    note "$name -> $(du -sh "$SOURCE_DIR/ext/$name" | cut -f1)"
done

if [ "$PHP_SERIES" = "5.6" ]; then
    # PHP 5.6 ships a configure newer than its bundled config.m4 files, so
    # buildconf alone would leave the stale release configure in place.
    rm -f "$SOURCE_DIR/configure" "$SOURCE_DIR/main/php_config.h.in"
fi

log "buildconf --force"
(
    set -x
    cd "$SOURCE_DIR"
    ./buildconf --force
) >"$LOG_DIR/buildconf.log" 2>&1 || fail_log buildconf

[ -x "$SOURCE_DIR/configure" ] || die "buildconf did not produce configure"
