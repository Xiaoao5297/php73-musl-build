#!/usr/bin/env bash
# Compile every enabled SAPI: CLI, CGI, FPM and phpdbg.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
setup_build_env

log "make -j$JOBS"
(
    set -x
    cd "$SOURCE_DIR"
    make -j"$JOBS"
) >"$LOG_DIR/make.log" 2>&1 || fail_log make

for sapi in cli/php cgi/php-cgi fpm/php-fpm phpdbg/phpdbg; do
    [ -x "$SOURCE_DIR/sapi/$sapi" ] || die "sapi/$sapi was not produced"
done
note "built: cli php-cgi php-fpm phpdbg"
