#!/usr/bin/env bash
# Compile the SAPIs enabled for this variant.
set -euo pipefail
source "$(dirname "$0")/lib.sh"
setup_build_env

log "make -j$JOBS"
(
    set -x
    cd "$SOURCE_DIR"
    make -j"$JOBS"
) >"$LOG_DIR/make.log" 2>&1 || fail_log make

if [ "$VARIANT" = all ]; then
    sapis="cli/php cgi/php-cgi fpm/php-fpm phpdbg/phpdbg"
else
    sapis="cli/php"
fi
for sapi in $sapis; do
    [ -x "$SOURCE_DIR/sapi/$sapi" ] || die "sapi/$sapi was not produced"
done
note "built: $sapis"
