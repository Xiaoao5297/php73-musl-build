#!/usr/bin/env bash
# Download and verify every pinned source archive.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

mkdir -p "$DOWNLOAD_DIR"

ATTEMPTS=3
failed=0
while IFS='|' read -r file url sha; do
    [ -z "${file:-}" ] && continue
    dest="$DOWNLOAD_DIR/$file"
    if [ -f "$dest" ] && [ "$(sha256sum "$dest" | cut -d' ' -f1)" = "$sha" ]; then
        note "cached    $file"
        continue
    fi
    rm -f "$dest"

    ok=0
    try=1
    while [ "$try" -le "$ATTEMPTS" ]; do
        log "download  $file (attempt $try/$ATTEMPTS)"
        if ! curl -fL --retry 3 --retry-all-errors --retry-delay 2 --max-time 900 \
                -o "$dest.part" "$url"; then
            echo "download failed: $url (attempt $try/$ATTEMPTS)" >&2
            rm -f "$dest.part"
            try=$((try + 1))
            sleep 2
            continue
        fi

        actual="$(sha256sum "$dest.part" | cut -d' ' -f1)"
        if [ "$actual" != "$sha" ]; then
            # Mirrors under load sometimes answer with a short HTML notice and
            # HTTP 200, which curl cannot detect. Keep the size for diagnosis.
            size="$(stat -c %s "$dest.part" 2>/dev/null || echo '?')"
            echo "checksum mismatch for $file (got $size bytes, attempt $try/$ATTEMPTS)" >&2
            echo "  expected $sha" >&2
            echo "  actual   $actual" >&2
            rm -f "$dest.part"
            try=$((try + 1))
            sleep 2
            continue
        fi

        mv "$dest.part" "$dest"
        ok=1
        break
    done

    [ "$ok" -eq 1 ] || failed=1
done <<< "$SOURCES"

[ "$failed" -eq 0 ] || die "one or more source downloads failed"
