#!/bin/sh
# tests/check-i18n.sh - check the language files in package/i18n.
#
#   1. Every language file has _name and _flag, and a flag image exists.
#   2. Every key of en.txt exists in every other language file, and the
#      placeholders {1}, {2} ... are the same.
#   3. Every key used in the scripts (msg KEY) and in app.js (t("KEY"))
#      exists in en.txt.
# A missing translation is an error, so a new language is complete or
# visibly incomplete.

REPO=$(cd "$(dirname "$0")/.." && pwd)
DIR=$REPO/package/i18n
FAIL=0
fail() { echo "FAIL $1"; FAIL=$((FAIL + 1)); }

keys() { sed -n 's/^\([A-Za-z0-9_.-]*\)=.*/\1/p' "$1" | sort; }
text() { sed -n "s/^$2=//p" "$1" | head -n 1; }
holders() { printf '%s' "$1" | grep -o '{[0-9]}' | sort | tr -d '\n'; }

for f in "$DIR"/*.txt; do
    c=${f##*/}
    c=${c%.txt}
    [ -n "$(text "$f" _name)" ] || fail "$c: _name missing"
    flag=$(text "$f" _flag)
    [ -f "$REPO/package/app/waf/flags/$flag.svg" ] || fail "$c: flag image flags/$flag.svg missing"
    [ "$c" = en ] && continue
    for k in $(keys "$DIR/en.txt"); do
        case "$k" in _*) continue ;; esac
        t=$(text "$f" "$k")
        if [ -z "$t" ]; then
            fail "$c: key $k missing"
        elif [ "$(holders "$t")" != "$(holders "$(text "$DIR/en.txt" "$k")")" ]; then
            fail "$c: key $k has other placeholders than en"
        fi
    done
    for k in $(keys "$f"); do
        [ -n "$(text "$DIR/en.txt" "$k")" ] || fail "$c: key $k is not in en.txt"
    done
done

for k in $(grep -ho '\bmsg [a-z0-9_]*' "$REPO"/package/*.sh "$REPO"/package/app/*.sh | sed 's/^msg //' | sort -u); do
    [ -n "$(text "$DIR/en.txt" "$k")" ] || fail "script key $k is not in en.txt"
done
for k in $(grep -o '\bt("[A-Za-z0-9_.]*")' "$REPO/package/app/waf/app.js" | sed 's/^t("//; s/")$//' | sort -u); do
    [ -n "$(text "$DIR/en.txt" "app.$k")" ] || fail "app key app.$k is not in en.txt"
done

echo "check-i18n: $FAIL problem(s)"
[ "$FAIL" -eq 0 ]
