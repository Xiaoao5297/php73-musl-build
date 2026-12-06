#!/usr/bin/env bash
# Configure PHP 7.3.33 for a fully static, ZTS, musl build of one variant.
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

if [ "$VARIANT" = phpdbg ]; then
    SAPI_FLAGS="--enable-maintainer-zts --enable-phpdbg"
    # pthreads lists phpdbg as "not really supported, needs work"; leave it
    # out so the debugger never hits its MINIT bailout.
    THREADS_FLAG=""
else
    SAPI_FLAGS="--enable-maintainer-zts --enable-cli"
    THREADS_FLAG="--enable-pthreads"
fi

# Keep DWARF in every binary: the release archive strips it, the debug archive
# ships it untouched. DWARF 4 keeps older gdb/objdump builds happy.
export CFLAGS="$CFLAGS -g -gdwarf-4"

log "configure ($VARIANT variant)"
(
    set -x
    cd "$SOURCE_DIR"
    ./configure \
        --prefix="$MUSL_PREFIX" \
        --disable-shared --enable-static \
        $SAPI_FLAGS \
        --enable-bcmath --enable-calendar --enable-ctype \
        --with-curl="$MUSL_PREFIX" \
        --enable-dom --enable-fileinfo --enable-filter --enable-ftp \
        --with-gd \
        --with-webp-dir="$MUSL_PREFIX" \
        --with-jpeg-dir="$MUSL_PREFIX" \
        --with-png-dir="$MUSL_PREFIX" \
        --with-freetype-dir="$MUSL_PREFIX" \
        --with-gmp="$MUSL_PREFIX" \
        --enable-hash --with-iconv --enable-json --enable-mbstring \
        --with-mysqli=mysqlnd --enable-mysqlnd \
        --with-openssl="$MUSL_PREFIX" \
        --enable-pcntl --with-pcre-regex \
        --enable-pdo --with-pdo-mysql=mysqlnd \
        --enable-phar --enable-posix --enable-session --enable-shmop \
        --enable-simplexml --enable-sockets --enable-sysvsem --enable-sysvshm \
        --enable-tokenizer --enable-xml --enable-xmlreader --enable-xmlwriter \
        --enable-zip --with-libzip="$MUSL_PREFIX" --with-zlib="$MUSL_PREFIX" \
        --enable-ds --enable-igbinary \
        --with-yaml="$MUSL_PREFIX" \
        --with-leveldb="$MUSL_PREFIX" \
        $THREADS_FLAG \
        --with-libxml-dir="$MUSL_PREFIX"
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
