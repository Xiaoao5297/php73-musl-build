#!/usr/bin/env bash
# Configure PHP for a fully static, ZTS, musl build of one variant.
#
# The argument list is the one that produced the known-good aarch64 CLI
# binary, with every path redirected to $MUSL_PREFIX (the original used a
# bionic prefix for --with-freetype-dir, which is not reproducible on a Linux
# runner). "cli" builds the CLI SAPI with pthreads; "phpdbg" builds the
# phpdbg SAPI without pthreads (its phpdbg support is marked "needs work"
# upstream).
set -euo pipefail
source "$(dirname "$0")/lib.sh"
setup_build_env

log "pkg-config sanity check"
{
    pkg-config --debug --exists libcurl || true
    pkg-config --libs --static libcurl || true
} >"$LOG_DIR/pkg-config-curl.log" 2>&1
if grep -qE '(-L/usr/lib|/usr/lib/[a-z0-9_]+-linux-gnu)' "$LOG_DIR/pkg-config-curl.log"; then
    grep -nE '(-L/usr/lib|/usr/lib/[a-z0-9_]+-linux-gnu)' "$LOG_DIR/pkg-config-curl.log" >&2
    die "pkg-config resolved host paths for libcurl"
fi

PHP_SERIES="${PHP_VERSION%.*}"
CONFIGURE_ARGS=(
    --prefix="$MUSL_PREFIX"
    --disable-shared --enable-static
)

if [ "$PHP_SERIES" = "7.4" ]; then
    # PHP 7.4 already uses pkg-config for curl/zlib/openssl/GD/libxml/zip/
    # sqlite3 (so the PHP 7.3 --with-*-dir switches are gone), but still
    # uses --enable-maintainer-zts and has no --disable-opcache-jit.
    # SQLite is external (built by step 03); oniguruma is not shipped, so
    # mbregex is disabled as in the PHP 8.x builds.
    if [ "$VARIANT" = phpdbg ]; then
        CONFIGURE_ARGS+=(--enable-maintainer-zts --enable-phpdbg)
    else
        CONFIGURE_ARGS+=(--enable-maintainer-zts --enable-cli --enable-pthreads)
    fi
    CONFIGURE_ARGS+=(
        --disable-cgi --disable-opcache
        --enable-bcmath --enable-calendar --enable-ctype
        --with-curl="$MUSL_PREFIX"
        --enable-dom --enable-fileinfo --enable-filter --enable-ftp
        --enable-gd --with-webp --with-jpeg --with-freetype
        --with-gmp="$MUSL_PREFIX"
        --with-iconv --enable-mbstring --disable-mbregex
        --with-mysqli=mysqlnd --enable-mysqlnd
        --with-openssl="$MUSL_PREFIX"
        --enable-pcntl
        --enable-pdo --with-pdo-mysql=mysqlnd
        --enable-phar --enable-posix --enable-session --enable-shmop
        --enable-simplexml --enable-sockets --enable-sysvsem --enable-sysvshm
        --enable-tokenizer --enable-xml --enable-xmlreader --enable-xmlwriter
        --with-zip --with-zlib="$MUSL_PREFIX"
        --enable-ds --enable-igbinary
        --with-yaml="$MUSL_PREFIX"
        --with-leveldb="$MUSL_PREFIX"
        --with-libxml
    )
elif [ "$PHP_SERIES" = "8.0" ] || [ "$PHP_SERIES" = "8.1" ] || [ "$PHP_SERIES" = "8.2" ] || [ "$PHP_SERIES" = "8.3" ]; then
    # PHP 8.x renamed/changed several configure switches:
    #   --enable-maintainer-zts -> --enable-zts
    #   --with-gd / --with-*-dir -> --enable-gd / --with-webp --with-jpeg --with-freetype
    #   --enable-zip --with-libzip -> --with-zip (pkg-config)
    #   --with-libxml-dir -> --with-libxml (pkg-config)
    #   --with-pcre-regex / --enable-json / --enable-hash were removed
    # PHP 8.1+ uses pmmpthread 6.x (--enable-pmmpthread) instead of pthreads.
    # mbstring's mbregex now needs external oniguruma, which this build does
    # not ship, so disable it as the reference PocketMine build does.
    if [ "$VARIANT" = phpdbg ]; then
        CONFIGURE_ARGS+=(--enable-zts --enable-phpdbg)
    elif [ "$PHP_SERIES" = "8.0" ]; then
        CONFIGURE_ARGS+=(--enable-zts --enable-cli --enable-pthreads)
    else
        CONFIGURE_ARGS+=(--enable-zts --enable-cli --enable-pmmpthread)
    fi
    CONFIGURE_ARGS+=(
        --disable-cgi --disable-opcache --disable-opcache-jit
        --enable-bcmath --enable-calendar --enable-ctype
        --with-curl="$MUSL_PREFIX"
        --enable-dom --enable-fileinfo --enable-filter --enable-ftp
        --enable-gd --with-webp --with-jpeg --with-freetype
        --with-gmp="$MUSL_PREFIX"
        --with-iconv --enable-mbstring --disable-mbregex
        --with-mysqli=mysqlnd --enable-mysqlnd
        --with-openssl="$MUSL_PREFIX"
        --enable-pcntl
        --enable-pdo --with-pdo-mysql=mysqlnd
        --enable-phar --enable-posix --enable-session --enable-shmop
        --enable-simplexml --enable-sockets --enable-sysvsem --enable-sysvshm
        --enable-tokenizer --enable-xml --enable-xmlreader --enable-xmlwriter
        --with-zip --with-zlib="$MUSL_PREFIX"
        --enable-ds --enable-igbinary
        --with-yaml="$MUSL_PREFIX"
        --with-leveldb="$MUSL_PREFIX"
        --with-libxml
    )
elif [ "$PHP_SERIES" = "5.6" ]; then
    # PHP 5.6 differences from the PHP 7.x recipe:
    # - ext/openssl does not support OpenSSL 1.1 (EVP_MD_CTX is opaque), so
    #   omit --with-openssl; libcurl still links OpenSSL statically.
    # - GD has no WebP directory option in 5.6.
    # - ds has no PHP 5-compatible release.
    # - ext/gd and ext/zip look for zlib via --with-zlib-dir.
    if [ "$VARIANT" = phpdbg ]; then
        CONFIGURE_ARGS+=(--enable-maintainer-zts --enable-phpdbg)
    else
        CONFIGURE_ARGS+=(--enable-maintainer-zts --enable-cli --enable-pthreads)
    fi
    CONFIGURE_ARGS+=(
        --enable-bcmath --enable-calendar --enable-ctype
        --with-curl="$MUSL_PREFIX"
        --enable-dom --enable-fileinfo --enable-filter --enable-ftp
        --with-gd
        --with-jpeg-dir="$MUSL_PREFIX"
        --with-png-dir="$MUSL_PREFIX"
        --with-freetype-dir="$MUSL_PREFIX"
        --with-zlib-dir="$MUSL_PREFIX"
        --with-gmp="$MUSL_PREFIX"
        --enable-hash --with-iconv --enable-json --enable-mbstring
        --with-mysqli=mysqlnd --enable-mysqlnd
        --enable-pcntl --with-pcre-regex
        --enable-pdo --with-pdo-mysql=mysqlnd
        --enable-phar --enable-posix --enable-session --enable-shmop
        --enable-simplexml --enable-sockets --enable-sysvsem --enable-sysvshm
        --enable-tokenizer --enable-xml --enable-xmlreader --enable-xmlwriter
        --enable-zip --with-libzip="$MUSL_PREFIX" --with-zlib="$MUSL_PREFIX"
        --enable-igbinary
        --with-yaml="$MUSL_PREFIX"
        --with-leveldb="$MUSL_PREFIX"
        --with-libxml-dir="$MUSL_PREFIX"
    )
else
    if [ "$VARIANT" = phpdbg ]; then
        CONFIGURE_ARGS+=(--enable-maintainer-zts --enable-phpdbg)
        # pthreads lists phpdbg as "not really supported, needs work"; leave it
        # out so the debugger never hits its MINIT bailout.
    else
        CONFIGURE_ARGS+=(--enable-maintainer-zts --enable-cli --enable-pthreads)
    fi
    CONFIGURE_ARGS+=(
        --enable-bcmath --enable-calendar --enable-ctype
        --with-curl="$MUSL_PREFIX"
        --enable-dom --enable-fileinfo --enable-filter --enable-ftp
        --with-gd
        --with-webp-dir="$MUSL_PREFIX"
        --with-jpeg-dir="$MUSL_PREFIX"
        --with-png-dir="$MUSL_PREFIX"
        --with-freetype-dir="$MUSL_PREFIX"
        --with-gmp="$MUSL_PREFIX"
        --enable-hash --with-iconv --enable-json --enable-mbstring
        --with-mysqli=mysqlnd --enable-mysqlnd
        --with-openssl="$MUSL_PREFIX"
        --enable-pcntl --with-pcre-regex
        --enable-pdo --with-pdo-mysql=mysqlnd
        --enable-phar --enable-posix --enable-session --enable-shmop
        --enable-simplexml --enable-sockets --enable-sysvsem --enable-sysvshm
        --enable-tokenizer --enable-xml --enable-xmlreader --enable-xmlwriter
        --enable-zip --with-libzip="$MUSL_PREFIX" --with-zlib="$MUSL_PREFIX"
        --enable-ds --enable-igbinary
        --with-yaml="$MUSL_PREFIX"
        --with-leveldb="$MUSL_PREFIX"
        --with-libxml-dir="$MUSL_PREFIX"
    )
fi

# Clang 16+ promotes incompatible function pointer types to a hard error.
# Legacy PHP (5.6/7.0/7.1) has several such callbacks; keep them warnings.
case "$PHP_SERIES" in
    5.6|7.0|7.1)
        export CFLAGS="$CFLAGS -Wno-incompatible-function-pointer-types -Wno-implicit-int -Wno-int-conversion -Wno-conditional-type-mismatch"
        ;;
esac

# Keep DWARF in every binary: the release archive strips it, the debug archive
# ships it untouched. DWARF 4 keeps older gdb/objdump builds happy.
export CFLAGS="$CFLAGS -g -gdwarf-4"

# PHP 8.1+ selects its fiber assembly from host_cpu. When cross-building
# armv7 on an aarch64 runner, config.guess reports aarch64 and PHP picks
# make_arm64_aapcs_elf_gas.S, which the armv7 assembler rejects. Passing the
# same arm build/host triple keeps autoconf in native-probe mode (runtime
# checks still run through binfmt/qemu) while selecting the arm32 asm files.
if [ "${CROSS_EXEC:-0}" = 1 ]; then
    case "$PHP_SERIES" in
        8.1|8.2|8.3)
            CONFIGURE_ARGS+=(--build=arm-unknown-linux-gnu --host=arm-unknown-linux-gnu)
            ;;
    esac
fi

log "configure ($VARIANT variant)"
(
    set -x
    cd "$SOURCE_DIR"
    ./configure "${CONFIGURE_ARGS[@]}"
) >"$LOG_DIR/configure.log" 2>&1 || fail_log configure

MAKEFILE="$SOURCE_DIR/Makefile"
[ -f "$MAKEFILE" ] || die "configure produced no Makefile"

log "check for glibc contamination"
if grep -nE -- '-I/usr/include|-L/usr/lib|-I/usr/local/include|-L/usr/local/lib' "$MAKEFILE" >"$LOG_DIR/contamination.log"; then
    cat "$LOG_DIR/contamination.log" >&2
    die "host include/lib paths leaked into the Makefile"
fi

log "normalise EXTRA_LIBS for static linking"
# The recorded build carried a hand-edited EXTRA_LIBS. A clean configure does
# not add the C++ runtime (leveldb/snappy) or libwebp's sharpyuv companion
# library, and static archives are order sensitive. Group them and append the
# missing libraries once.
sed -i 's/ -lstdc++//g' "$MAKEFILE"
if ! grep -q -- '-Wl,--start-group' "$MAKEFILE"; then
    sed -i 's|^EXTRA_LIBS = |EXTRA_LIBS = -Wl,--start-group |' "$MAKEFILE"
    sed -i '/^EXTRA_LIBS = / s|$| -lsnappy -lsharpyuv -lc++ -lc++abi -Wl,--end-group|' "$MAKEFILE"
fi
grep -n '^EXTRA_LIBS = ' "$MAKEFILE"

log "configure summary"
grep -E '^  (PHP Version|Thread Safety|Zend Extension Build)' "$LOG_DIR/configure.log" || true
