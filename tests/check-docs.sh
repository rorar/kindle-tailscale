#!/bin/sh
# tests/check-docs.sh - check that the documents name only things that exist.
#
# Checks in README*.md and docs/**/*.md:
#   1. Every bold name "Tailscale ..." is a scriptlet name.
#   2. Every `name=value` in backticks uses a setting from settings.default.
#   3. Every file name of the package in backticks exists.

REPO=$(cd "$(dirname "$0")/.." && pwd)
FAIL=0

NAMES=$( (sed -n 's/^# Name: //p' "$REPO"/package/scriptlets/*.sh; echo "Tailscale Install") | sort -u)
SETTINGS=$(sed -n 's/^\([a-z_]*\)=.*/\1/p' "$REPO/package/settings.default" | sort -u)
DOCS=$(find "$REPO" -maxdepth 1 -name 'README*.md'; find "$REPO/docs" -name '*.md' ! -name plan.md)

for doc in $DOCS; do
    rel=${doc#"$REPO"/}
    grep -o '\*\*Tailscale [A-Za-z ]*\*\*' "$doc" | sed 's/\*\*//g' | sort -u | while read -r n; do
        echo "$NAMES" | grep -qx "$n" || { echo "FAIL $rel: unknown scriptlet \"$n\""; echo x >>"$REPO/.check-docs.fail"; }
    done
    grep -o '`[a-z_][a-z_]*=[^`]*`' "$doc" | sed 's/`//g; s/=.*//' | sort -u | while read -r s; do
        [ "$s" = name ] || echo "$SETTINGS" | grep -qx "$s" || { echo "FAIL $rel: unknown setting \"$s\""; echo x >>"$REPO/.check-docs.fail"; }
    done
    grep -o '`[a-z-][a-z-]*\.sh`\|`manifest\.json`\|`tailscale\.version`\|`settings\.default`' "$doc" | sed 's/`//g' | sort -u | while read -r f; do
        [ -e "$REPO/package/$f" ] || [ -e "$REPO/package/appkit/$f" ] || [ -e "$REPO/tools/$f" ] || [ -e "$REPO/tests/$f" ] ||
            [ -e "$REPO/package/scriptlets/$f" ] || [ "$f" = kts-install.sh ] || [ "$f" = emergency.sh ] ||
            { echo "FAIL $rel: unknown file \"$f\""; echo x >>"$REPO/.check-docs.fail"; }
    done
done

if [ -f "$REPO/.check-docs.fail" ]; then
    FAIL=$(wc -l <"$REPO/.check-docs.fail")
    rm -f "$REPO/.check-docs.fail"
fi
echo "check-docs: $FAIL problem(s)"
[ "$FAIL" -eq 0 ]
