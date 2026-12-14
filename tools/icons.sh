#!/bin/sh
# tools/icons.sh - make all icons of kindle-tailscale with tools/make-icon.py:
# the app tile and app.png from tools/icons/tailscale.svg, and one tile per
# quick action from tools/icons/qa-*.svg with the app symbol as a small
# badge at the bottom right, and the app tile with each update badge
# (package/scriptlets/badges/STATE.icon, one "# Icon:" line each; app kit
# 3). The "# Icon:" lines of package/scriptlets/ are written in place.
#
#   sh tools/icons.sh [OUT_DIR]
#
# With OUT_DIR the scriptlets and app.png are written there instead (the
# test compares them with the committed files). Needs Python 3 with Pillow,
# rsvg-convert and the font DejaVu Serif Bold (see docs/en/development.md).

set -eu
REPO=$(cd "$(dirname "$0")/.." && pwd)
OUT=${1:-}
ICONS=$REPO/tools/icons
MI="python3 -I $REPO/tools/make-icon.py"
SCR=$REPO/package/scriptlets
APP_PNG=$REPO/package/app/waf/icons/app.png
BADGES=$SCR/badges
if [ -n "$OUT" ]; then
    mkdir -p "$OUT/badges"
    cp "$SCR"/kts-*.sh "$OUT/"
    SCR=$OUT
    APP_PNG=$OUT/app.png
    BADGES=$OUT/badges
fi
mkdir -p "$BADGES"

$MI --symbol "$ICONS/tailscale.svg" --name "Tailscale" --scriptlet "$SCR/kts-app.sh" --square "$APP_PNG"
# The app tile with each update badge (app kit 3): one "# Icon:" line each.
for st in available running failed updated attention; do
    $MI --symbol "$ICONS/tailscale.svg" --name "Tailscale" --status "$st" --icon-line "$BADGES/$st.icon"
done
# Quick actions: NAME LABEL (short; the library list shows the full name of
# the entry, "Tailscale Start" and so on).
while read -r q label; do
    $MI --symbol "$ICONS/qa-$q.svg" --name "$label" --badge "$ICONS/tailscale.svg" --scriptlet "$SCR/kts-$q.sh"
done <<'LIST'
start Start
stop Stop
status Status
taildrop Taildrop
update Update
autostart-on Autostart on
autostart-off Autostart off
LIST
