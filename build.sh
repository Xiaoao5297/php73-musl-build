#!/usr/bin/env bash
# One-click build for the static ZTS musl PHP binaries.
#
# Usage:
#   ./build.sh <version> [architecture]
#   ./build.sh [architecture] <version>
#   ./build.sh --version <version> [--arch <architecture>]
#
# Version is required. Architecture is optional; when omitted, the current
# machine architecture is used. Both the "cli" (with pthreads) and "phpdbg"
# (without pthreads) variants are built and packaged.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SUPPORTED_VERSIONS="$(grep -E '^[[:space:]]+[0-9]+\.[0-9]+\.[0-9]+\)' "$ROOT_DIR/versions.env" \
    | sed -E 's/^[[:space:]]+([0-9.]+)\).*/\1/' | tr '\n' ' ' | sed 's/ $//')"

usage() {
    cat <<EOF
用法:
  ./build.sh <版本> [架构]
  ./build.sh [架构] <版本>
  ./build.sh --version <版本> [--arch <架构>]

参数:
  版本    必填，支持的版本: $SUPPORTED_VERSIONS
  架构    可选，支持: x86_64、aarch64、armv7（也可直接写完整目标名）
          省略时自动使用当前机器架构: $(detect_target 2>/dev/null || echo "未知 ($(uname -m))")

示例:
  ./build.sh 8.0.30
  ./build.sh 8.0.30 aarch64
  ./build.sh armv7 8.0.30
  ./build.sh --version 7.3.33 --arch x86_64

说明:
  每个架构和版本会依次构建 cli（含 pthreads）与 phpdbg（不含 pthreads）两个变体，
  最终压缩包输出到 output/ 目录。
EOF
}

die_usage() {
    printf 'ERROR: %s\n\n' "$*" >&2
    usage >&2
    exit 1
}

is_supported_version() {
    case " $SUPPORTED_VERSIONS " in
        *" $1 "*) return 0 ;;
        *) return 1 ;;
    esac
}

detect_target() {
    case "$(uname -m)" in
        x86_64|amd64)      printf '%s\n' x86_64-linux-musl ;;
        aarch64|arm64)     printf '%s\n' aarch64-linux-musl ;;
        armv7l|armv7|armv8l|arm) printf '%s\n' arm-linux-musleabihf ;;
        *) return 1 ;;
    esac
}

normalize_target() {
    case "$1" in
        x86_64|x86-64|amd64|x86_64-linux-musl)
            printf '%s\n' x86_64-linux-musl ;;
        aarch64|arm64|aarch64-linux-musl)
            printf '%s\n' aarch64-linux-musl ;;
        armv7|armv7l|arm|armhf|arm-linux-musleabihf)
            printf '%s\n' arm-linux-musleabihf ;;
        *) return 1 ;;
    esac
}

version=""
arch=""
positionals=()

while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help)
            usage
            exit 0
            ;;
        -v|--version)
            [ $# -ge 2 ] || die_usage "选项 $1 缺少版本参数"
            version="$2"
            shift 2
            ;;
        --version=*)
            version="${1#*=}"
            shift
            ;;
        -a|--arch)
            [ $# -ge 2 ] || die_usage "选项 $1 缺少架构参数"
            arch="$2"
            shift 2
            ;;
        --arch=*)
            arch="${1#*=}"
            shift
            ;;
        --)
            shift
            while [ $# -gt 0 ]; do
                positionals+=("$1")
                shift
            done
            ;;
        -*)
            die_usage "未知选项: $1"
            ;;
        *)
            positionals+=("$1")
            shift
            ;;
    esac
done

for arg in "${positionals[@]}"; do
    [ -n "$arg" ] || continue
    if [ -z "$version" ] && is_supported_version "$arg"; then
        version="$arg"
    elif [ -z "$arch" ] && normalize_target "$arg" >/dev/null 2>&1; then
        arch="$(normalize_target "$arg")"
    elif [ -z "$version" ]; then
        die_usage "不支持的 PHP 版本或参数: $arg（支持: $SUPPORTED_VERSIONS）"
    else
        die_usage "未知或重复的参数: $arg"
    fi
done

if [ -z "$version" ]; then
    die_usage "必须指定要编译的 PHP 版本（支持: $SUPPORTED_VERSIONS）"
fi

if ! is_supported_version "$version"; then
    die_usage "不支持的 PHP 版本: $version（支持: $SUPPORTED_VERSIONS）"
fi

if [ -z "$arch" ]; then
    arch="$(detect_target)" || die_usage "无法自动识别当前机器架构: $(uname -m)"
fi

if ! normalize_target "$arch" >/dev/null 2>&1; then
    die_usage "不支持的架构: $arch（支持: x86_64、aarch64、armv7）"
fi
arch="$(normalize_target "$arch")"

export TARGET="$arch"
export PHP_VERSION="$version"

log() { printf '\n==> %s\n' "$*"; }

log "PHP $PHP_VERSION / $TARGET"
if [ "$TARGET" != "$(detect_target 2>/dev/null || true)" ]; then
    printf '    Note: target differs from host (%s); cross-architecture runtime probes need qemu/binfmt.\n' "$(uname -m)"
fi

cd "$ROOT_DIR"

log "install host tools"
bash "$ROOT_DIR/scripts/00-install-tools.sh"

log "set up Zig toolchain"
bash "$ROOT_DIR/scripts/01-setup-zig.sh"

log "fetch source archives"
bash "$ROOT_DIR/scripts/02-fetch-sources.sh"

log "build static dependencies"
bash "$ROOT_DIR/scripts/03-build-dependencies.sh"

for variant in cli phpdbg; do
    export VARIANT="$variant"
    log "build PHP $PHP_VERSION / $TARGET / $variant"
    for script in \
        04-prepare-php.sh \
        05-configure-php.sh \
        06-build-php.sh \
        07-verify-php.sh \
        08-package.sh; do
        log "run scripts/$script ($variant)"
        bash "$ROOT_DIR/scripts/$script"
    done
done

output_dir="${OUTPUT_DIR:-$ROOT_DIR/output}"
log "build complete"
printf 'Packages written to %s:\n' "$output_dir"
if compgen -G "$output_dir/*.tar.xz" >/dev/null; then
    ls -lh "$output_dir"/*.tar.xz
fi
