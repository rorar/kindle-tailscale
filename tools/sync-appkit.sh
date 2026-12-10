#!/bin/sh
# tools/sync-appkit.sh - copy the app kit from kindle-devkit into this repo.
#
#   sh tools/sync-appkit.sh DEVKIT_CHECKOUT [COMMIT]
#   sh tools/sync-appkit.sh --check
#
# The app kit (touch handling, loading screen, dialogs, app server, session,
# settings, texts, autostart and quick actions) lives in the repository
# kindle-devkit, folder package/appkit. kindle-tailscale uses it unchanged.
# This script copies, from COMMIT (default HEAD) of a kindle-devkit
# checkout:
#
#   package/appkit/        -> package/appkit/     (the kit)
#   tools/make-icon.py     -> tools/make-icon.py  (library tile and app icon)
#   tests/kit-web.js       -> tests/kit-web.js    (tests of appkit.js in node)
#
# and writes tools/appkit.sha256: the commit it came from and one SHA-256
# per file. tests/run.sh runs "--check", which fails if a vendored file was
# changed, added or removed. A fix to the kit belongs in kindle-devkit;
# copy it here with this script afterwards.
#
# git archive reads the commit, not the working tree, so local changes in
# the kindle-devkit checkout are not copied.

set -eu

REPO=$(cd "$(dirname "$0")/.." && pwd)
LIST=$REPO/tools/appkit.sha256
FILES="package/appkit tools/make-icon.py tests/kit-web.js"

sha256() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | awk '{print $1}'
    else
        shasum -a 256 "$1" | awk '{print $1}'
    fi
}

# listing prints "SHA256  PATH" for every vendored file, sorted by path.
listing() {
    # shellcheck disable=SC2086 # FILES is a list of paths
    (cd "$REPO" && find $FILES -type f | LC_ALL=C sort) | while read -r f; do
        printf '%s  %s\n' "$(sha256 "$REPO/$f")" "$f"
    done
}

if [ "${1:-}" = --check ]; then
    [ -f "$LIST" ] || { echo "sync-appkit: $LIST missing" >&2; exit 1; }
    if [ "$(grep -v '^#' "$LIST")" = "$(listing)" ]; then
        echo "sync-appkit: vendored kit matches $(sed -n 's/^# commit //p' "$LIST")"
        exit 0
    fi
    echo "sync-appkit: the vendored kit differs from tools/appkit.sha256:" >&2
    listing | diff "$LIST" - 2>/dev/null | grep '^[<>]' | grep -v '^< #' >&2 || true
    exit 1
fi

DEVKIT=${1:?usage: sync-appkit.sh DEVKIT_CHECKOUT [COMMIT] | --check}
COMMIT=$(git -C "$DEVKIT" rev-parse --verify "${2:-HEAD}^{commit}")
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

# shellcheck disable=SC2086 # FILES is a list of paths
git -C "$DEVKIT" archive "$COMMIT" $FILES | tar -x -C "$TMP"
for f in $FILES; do
    [ -e "$TMP/$f" ] || { echo "sync-appkit: $f is not in $COMMIT" >&2; exit 1; }
done

rm -rf "$REPO/package/appkit"
cp -R "$TMP/package/appkit" "$REPO/package/appkit"
cp "$TMP/tools/make-icon.py" "$REPO/tools/make-icon.py"
cp "$TMP/tests/kit-web.js" "$REPO/tests/kit-web.js"

{
    echo "# App kit vendored from kindle-devkit by tools/sync-appkit.sh."
    echo "# commit $COMMIT"
    listing
} >"$LIST"
echo "sync-appkit: copied kindle-devkit $COMMIT"
