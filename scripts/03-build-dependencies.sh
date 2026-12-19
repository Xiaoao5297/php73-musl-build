#!/usr/bin/env bash
# Build every static dependency for the target musl ABI.
#
# Order matters: zlib and openssl first (curl/libxml2/libzip/freetype need them),
# then the C++ chain (snappy -> leveldb), which is linked with Zig's libc++.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
setup_build_env

mkdir -p "$MUSL_PREFIX" "$LOG_DIR" "$BUILD_ROOT/deps"

unpack() { # name tarball -> prints directory
    local name="$1" tarball="$2" dest="$BUILD_ROOT/deps/$1"
    rm -rf "$dest"
    mkdir -p "$dest"
    tar -xf "$DOWNLOAD_DIR/$tarball" -C "$dest" --strip-components=1
    printf '%s\n' "$dest"
}

# The :PATH type matters. jpeg-turbo ships its own GNUInstallDirs copy that
# re-declares CMAKE_INSTALL_LIBDIR as a PATH cache entry; an untyped relative
# -D value then gets resolved against the caller's CWD instead of the prefix,
# so libjpeg.a lands in $PWD/lib. Typed PATH keeps it relative to the prefix.
cmake_build() { # name dir cmake args...
    local name="$1" dir="$2"
    shift 2
    log "$name"
    (
        set -x
        cmake -S "$dir" -B "$dir/build" \
            -DCMAKE_INSTALL_PREFIX="$MUSL_PREFIX" \
            -DCMAKE_INSTALL_LIBDIR:PATH=lib \
            -DCMAKE_BUILD_TYPE=Release \
            -DCMAKE_C_COMPILER="$CC" \
            -DCMAKE_CXX_COMPILER="$CXX" \
            -DCMAKE_AR="$AR" \
            -DCMAKE_RANLIB="$RANLIB" \
            -DCMAKE_POSITION_INDEPENDENT_CODE=ON \
            -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
            -DCMAKE_EXE_LINKER_FLAGS="-static -L$MUSL_PREFIX/lib" \
            "$@"
        cmake --build "$dir/build" -j "$JOBS"
        cmake --install "$dir/build"
    ) >"$LOG_DIR/$name.log" 2>&1 || fail_log "$name"
}

build_zlib() {
    local d
    d="$(unpack zlib zlib-1.2.13.tar.gz)"
    log "zlib"
    (
        set -x
        cd "$d"
        CHOST="$TARGET" ./configure --prefix="$MUSL_PREFIX" --static
        make -j"$JOBS"
        make install
    ) >"$LOG_DIR/zlib.log" 2>&1 || fail_log zlib
}

build_openssl() {
    local d
    d="$(unpack openssl openssl-1.1.1w.tar.gz)"
    log "openssl"
    (
        set -x
        cd "$d"
        perl ./Configure "$OPENSSL_TARGET" \
            --prefix="$MUSL_PREFIX" \
            --openssldir="$MUSL_PREFIX/ssl" \
            no-shared no-tests no-engine no-dso no-async \
            --with-rand-seed=getrandom
        make -j"$JOBS"
        make install_sw
    ) >"$LOG_DIR/openssl.log" 2>&1 || fail_log openssl
}

build_curl() {
    local d
    d="$(unpack curl curl-8.1.2.tar.xz)"
    log "curl"
    (
        set -x
        cd "$d"
        ./configure --prefix="$MUSL_PREFIX" \
            --disable-shared --enable-static \
            --with-openssl="$MUSL_PREFIX" \
            --with-zlib="$MUSL_PREFIX" \
            --without-libpsl --without-brotli --without-zstd --without-nghttp2 \
            --without-libidn2 --without-librtmp --without-gssapi \
            --disable-ldap --disable-ldaps --disable-rtsp \
            --disable-dict --disable-telnet --disable-tftp \
            --disable-pop3 --disable-imap --disable-smtp \
            --disable-gopher --disable-mqtt --disable-manual --disable-docs
        make -j"$JOBS"
        make install
    ) >"$LOG_DIR/curl.log" 2>&1 || fail_log curl
}

build_libxml2() {
    local d
    d="$(unpack libxml2 libxml2-2.9.14.tar.xz)"
    log "libxml2"
    (
        set -x
        cd "$d"
        ./configure --prefix="$MUSL_PREFIX" \
            --disable-shared --enable-static \
            --without-python --without-lzma \
            --with-zlib="$MUSL_PREFIX"
        make -j"$JOBS"
        make install
    ) >"$LOG_DIR/libxml2.log" 2>&1 || fail_log libxml2
}

build_libzip() {
    local d
    d="$(unpack libzip libzip-1.10.1.tar.xz)"
    cmake_build libzip "$d" \
        -DBUILD_SHARED_LIBS=OFF \
        -DBUILD_TOOLS=OFF -DBUILD_REGRESS=OFF -DBUILD_EXAMPLES=OFF -DBUILD_DOC=OFF \
        -DENABLE_OPENSSL=OFF -DENABLE_GNUTLS=OFF -DENABLE_MBEDTLS=OFF \
        -DENABLE_COMMONCRYPTO=OFF -DENABLE_WINDOWS_CRYPTO=OFF \
        -DENABLE_BZIP2=OFF -DENABLE_LZMA=OFF -DENABLE_ZSTD=OFF \
        -DZLIB_LIBRARY="$MUSL_PREFIX/lib/libz.a" \
        -DZLIB_INCLUDE_DIR="$MUSL_PREFIX/include"
}

build_gmp() {
    local d
    local extra=()
    d="$(unpack gmp gmp-6.2.1.tar.xz)"
    log "gmp"
    # gmp's configure picks its assembly paths from config.guess (uname), which
    # reports the aarch64 runner even when the compiler emits ARMv7. Disable
    # assembly for armv7 instead of feeding it the wrong .S files.
    if [ "$MUSL_ARCH" = armv7 ]; then
        extra+=(--disable-assembly)
    fi
    (
        set -x
        cd "$d"
        ./configure --prefix="$MUSL_PREFIX" --disable-shared --enable-static \
            "${extra[@]}"
        make -j"$JOBS"
        make install
    ) >"$LOG_DIR/gmp.log" 2>&1 || fail_log gmp
}

build_libpng() {
    local d
    d="$(unpack libpng libpng-1.6.39.tar.xz)"
    log "libpng"
    (
        set -x
        cd "$d"
        ./configure --prefix="$MUSL_PREFIX" \
            --disable-shared --enable-static \
            --with-zlib-prefix="$MUSL_PREFIX"
        make -j"$JOBS"
        make install
    ) >"$LOG_DIR/libpng.log" 2>&1 || fail_log libpng
}

build_jpeg() {
    local d
    d="$(unpack jpeg-turbo libjpeg-turbo-2.1.5.tar.gz)"
    cmake_build jpeg-turbo "$d" \
        -DENABLE_SHARED=OFF -DENABLE_STATIC=ON \
        -DWITH_SIMD=OFF -DWITH_TURBOJPEG=OFF -DWITH_12BIT=OFF \
        -DWITH_JAVA=OFF -DWITH_FUZZ=OFF \
        -DCMAKE_ASM_COMPILER="$CC"
}

build_webp() {
    local d
    d="$(unpack libwebp libwebp-1.3.2.tar.gz)"
    log "libwebp"
    (
        set -x
        cd "$d"
        ./configure --prefix="$MUSL_PREFIX" \
            --disable-shared --enable-static \
            --disable-libwebpmux --disable-libwebpdemux \
            --disable-sdl --disable-gl --disable-wic
        make -j"$JOBS"
        make install
    ) >"$LOG_DIR/libwebp.log" 2>&1 || fail_log libwebp
}

build_freetype() {
    local d
    d="$(unpack freetype freetype-2.13.0.tar.xz)"
    log "freetype"
    (
        set -x
        cd "$d"
        ./configure --prefix="$MUSL_PREFIX" \
            --disable-shared --enable-static \
            --with-zlib=yes --with-png=yes \
            --with-harfbuzz=no --with-bzip2=no --with-brotli=no
        make -j"$JOBS"
        make install
    ) >"$LOG_DIR/freetype.log" 2>&1 || fail_log freetype

    # freetype 2.13 no longer ships freetype-config, but PHP 7.x's ext/gd
    # only knows how to ask that script for flags.
    log "freetype-config shim"
    cat > "$MUSL_PREFIX/bin/freetype-config" <<EOF
#!/bin/sh
prefix="$MUSL_PREFIX"
case "\$1" in
    --prefix)     echo "\$prefix" ;;
    --cflags)     echo "-I\$prefix/include/freetype2 -I\$prefix/include" ;;
    --libs)       echo "-L\$prefix/lib -lfreetype" ;;
    --version)    echo "2.13.0" ;;
    --ftversion)  echo "2.13.0" ;;
    *) exit 1 ;;
esac
EOF
    chmod +x "$MUSL_PREFIX/bin/freetype-config"
}

build_libyaml() {
    local d
    d="$(unpack libyaml yaml-0.2.5.tar.gz)"
    log "libyaml"
    (
        set -x
        cd "$d"
        ./configure --prefix="$MUSL_PREFIX" --disable-shared --enable-static
        make -j"$JOBS"
        make install
    ) >"$LOG_DIR/libyaml.log" 2>&1 || fail_log libyaml
}

build_snappy() {
    local d
    d="$(unpack snappy snappy-1.1.10.tar.gz)"
    # snappy 1.1.10 appends -Werror whenever clang is detected. Its 2023 code
    # trips -Wsign-compare on clang 21, so keep the warnings but drop -Werror.
    sed -i 's/ -Werror"/ "/' "$d/CMakeLists.txt"

    # Its NEON probe only uses vld1q_dup_u8, which 32-bit ARM has, but the
    # implementation then calls the AArch64-only vqtbl1q_u8. Disable the NEON
    # path on armv7 so the portable V128 fallback is used instead.
    local snappy_defs=()
    if [ "$MUSL_ARCH" = armv7 ]; then
        snappy_defs+=(-DSNAPPY_HAVE_NEON=0)
    fi

    cmake_build snappy "$d" \
        -DBUILD_SHARED_LIBS=OFF \
        -DSNAPPY_BUILD_TESTS=OFF -DSNAPPY_BUILD_BENCHMARKS=OFF \
        -DSNAPPY_INSTALL=ON \
        "${snappy_defs[@]}"
}

build_leveldb() {
    local d
    # pmmp/leveldb adds ZLIB/ZSTD compression support required by Minecraft:
    # Bedrock worlds (LEVELDB_ZLIB_COMPRESSION / LEVELDB_ZLIB_RAW_COMPRESSION).
    d="$(unpack leveldb leveldb-1c7564468b41610da4f498430e795ca4de0931ff.tar.gz)"
    # The only executable target, leveldbutil, is not installed and not needed.
    # Zig's linker driver crashes on it here (static libc++), so drop it.
    sed -i '/add_executable(leveldbutil/,/^)/d; /target_link_libraries(leveldbutil leveldb)/d' \
        "$d/CMakeLists.txt"
    cmake_build leveldb "$d" \
        -DBUILD_SHARED_LIBS=OFF \
        -DLEVELDB_BUILD_TESTS=OFF -DLEVELDB_BUILD_BENCHMARKS=OFF \
        -DLEVELDB_INSTALL=ON \
        -DLEVELDB_SNAPPY=OFF -DLEVELDB_ZSTD=OFF -DLEVELDB_ZLIB=ON \
        -DLEVELDB_TCMALLOC=OFF \
        -DHAVE_CRC32C=0 -DHAVE_CLANG_THREAD_SAFETY=OFF \
        -DZLIB_LIBRARY="$MUSL_PREFIX/lib/libz.a" \
        -DZLIB_INCLUDE_DIR="$MUSL_PREFIX/include"
}

build_sqlite() {
    local d
    d="$(unpack sqlite sqlite-autoconf-3400100.tar.gz)"
    log "sqlite"
    (
        set -x
        cd "$d"
        ./configure --prefix="$MUSL_PREFIX" \
            --disable-shared --enable-static \
            --disable-readline
        # Zig's C driver splits -D arguments that contain spaces, while
        # autoconf emits -DPACKAGE_STRING=\"sqlite\ 3.40.1\" in DEFS. Drop the
        # space so the macro survives as one argument.
        sed -i 's/-DPACKAGE_STRING=\\"sqlite\\ 3\.40\.1\\"/-DPACKAGE_STRING=\\"sqlite-3.40.1\\"/' "$d/Makefile"
        make -j"$JOBS" libsqlite3.la
        make install-libLTLIBRARIES install-includeHEADERS install-pkgconfigDATA
    ) >"$LOG_DIR/sqlite.log" 2>&1 || fail_log sqlite
}

build_zlib
build_openssl
build_curl
build_libxml2
build_sqlite
build_libzip
build_gmp
build_libpng
build_jpeg
build_webp
build_freetype
build_libyaml
build_snappy
build_leveldb

log "installed static libraries"
ls -1 "$MUSL_PREFIX"/lib/*.a
