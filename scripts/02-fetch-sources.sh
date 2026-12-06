#!/usr/bin/env bash
# Download and verify every pinned source archive.
set -euo pipefail
source "$(dirname "$0")/lib.sh"

mkdir -p "$DOWNLOAD_DIR"

failed=0
while IFS='|' read -r file url sha; do
    [ -z "${file:-}" ] && continue
    dest="$DOWNLOAD_DIR/$file"
    if [ -f "$dest" ] && [ "$(sha256sum "$dest" | cut -d' ' -f1)" = "$sha" ]; then
        note "cached    $file"
        continue
    fi
    rm -f "$dest"
    log "download  $file"
    if ! curl -fL --retry 3 --retry-delay 2 --max-time 900 -o "$dest.part" "$url"; then
        echo "download failed: $url" >&2
        rm -f "$dest.part"
        failed=1
        continue
    fi
    actual="$(sha256sum "$dest.part" | cut -d' ' -f1)"
    if [ "$actual" != "$sha" ]; then
        echo "checksum mismatch for $file" >&2
        echo "  expected $sha" >&2
        echo "  actual   $actual" >&2
        rm -f "$dest.part"
        failed=1
        continue
    fi
    mv "$dest.part" "$dest"
done <<< "$SOURCES"

[ "$failed" -eq 0 ] || die "one or more source downloads failed"
