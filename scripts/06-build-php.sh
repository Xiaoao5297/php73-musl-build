#!/usr/bin/env bash
# Compile the CLI.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
setup_build_env

log "make -j$JOBS"
(
    set -x
    cd "$SOURCE_DIR"
    make -j"$JOBS"
) >"$LOG_DIR/make.log" 2>&1 || fail_log make

[ -x "$SOURCE_DIR/sapi/cli/php" ] || die "sapi/cli/php was not produced"
