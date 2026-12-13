#!/bin/sh
# tests/check-i18n.sh - check the language files in package/i18n and the
# texts of the app kit in package/appkit/i18n.
#
#   1. Every language file has _name and _flag, and a flag image exists.
#   2. Every key of en.txt exists in every other language file, and the
#      placeholders {1}, {2} ... and the links [words](name) (AK.linkText)
#      are the same. The same for the kit files.
#   3. Every key used in the scripts (msg KEY) and in app.js (t("KEY"))
#      exists in en.txt; every kt("KEY") of appkit.js in the kit's en.txt.
#   4. Every language of the app has a language file of the kit.
# A missing translation is an error, so a new language is complete or
# visibly incomplete.

REPO=$(cd "$(dirname "$0")/.." && pwd)
DIR=$REPO/package/i18n
KIT=$REPO/package/appkit/i18n
FAIL=0
fail() { echo "FAIL $1"; FAIL=$((FAIL + 1)); }

keys() { sed -n 's/^\([A-Za-z0-9_.-]*\)=.*/\1/p' "$1" | sort; }
text() { sed -n "s/^$2=//p" "$1" | head -n 1; }
holders() { printf '%s' "$1" | grep -o '{[0-9]}' | sort | tr -d '\n'; }
# linknames TEXT: the names of the links "[words](name)", sorted.
linknames() { printf '%s' "$1" | grep -o '\]([a-z0-9_-]*)' | sort | tr -d '\n'; }

for f in "$DIR"/*.txt; do
    c=${f##*/}
    c=${c%.txt}
    [ -n "$(text "$f" _name)" ] || fail "$c: _name missing"
    flag=$(text "$f" _flag)
    [ -f "$REPO/package/appkit/web/flags/$flag.svg" ] || fail "$c: flag image flags/$flag.svg missing"
    [ "$c" = en ] && continue
    for k in $(keys "$DIR/en.txt"); do
        case "$k" in _*) continue ;; esac
        t=$(text "$f" "$k")
        if [ -z "$t" ]; then
            fail "$c: key $k missing"
        elif [ "$(holders "$t")" != "$(holders "$(text "$DIR/en.txt" "$k")")" ]; then
            fail "$c: key $k has other placeholders than en"
        elif [ "$(linknames "$t")" != "$(linknames "$(text "$DIR/en.txt" "$k")")" ]; then
            fail "$c: key $k has other links than en"
        fi
    done
    for k in $(keys "$f"); do
        [ -n "$(text "$DIR/en.txt" "$k")" ] || fail "$c: key $k is not in en.txt"
    done
done

for f in "$DIR"/*.txt; do
    c=${f##*/}
    [ -f "$KIT/$c" ] || fail "kit: no language file appkit/i18n/$c for ${c%.txt}"
done
for f in "$KIT"/*.txt; do
    c=${f##*/}
    c=${c%.txt}
    [ "$c" = en ] && continue
    for k in $(keys "$KIT/en.txt"); do
        t=$(text "$f" "$k")
        if [ -z "$t" ]; then
            fail "kit $c: key $k missing"
        elif [ "$(holders "$t")" != "$(holders "$(text "$KIT/en.txt" "$k")")" ]; then
            fail "kit $c: key $k has other placeholders than en"
        elif [ "$(linknames "$t")" != "$(linknames "$(text "$KIT/en.txt" "$k")")" ]; then
            fail "kit $c: key $k has other links than en"
        fi
    done
done
for k in $(grep -o '\bkt("[A-Za-z0-9_.]*"' "$REPO/package/appkit/web/appkit.js" | sed 's/^kt("//; s/"$//' | sort -u); do
    [ -n "$(text "$KIT/en.txt" "kit.$k")" ] || fail "kit key kit.$k is not in appkit/i18n/en.txt"
done

for k in $(grep -ho '\bmsg [a-z0-9_]*' "$REPO"/package/*.sh "$REPO"/package/app/*.sh | sed 's/^msg //' | sort -u); do
    [ -n "$(text "$DIR/en.txt" "$k")" ] || fail "script key $k is not in en.txt"
done
for k in $(grep -o '\bt("[A-Za-z0-9_.]*"[,)]' "$REPO/package/app/waf/app.js" | sed 's/^t("//; s/"[,)]$//' | sort -u); do
    [ -n "$(text "$DIR/en.txt" "app.$k")" ] || fail "app key app.$k is not in en.txt"
done

echo "check-i18n: $FAIL problem(s)"
[ "$FAIL" -eq 0 ]
