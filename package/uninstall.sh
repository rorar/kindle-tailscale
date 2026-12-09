#!/bin/sh
# uninstall.sh - KPM uninstall hook of kindle-tailscale.
#
# "uninstall.sh upgrade": KPM replaces the package. Programs, settings and
# the autostart job stay.
# "uninstall.sh": the package is removed. Scriptlets, programs and the
# autostart job go. The node state in /var/local/tailscale stays, so a
# reinstall needs no new login.
#
# KPM stops the removal if this script fails, so it always ends with 0.

PKG_DIR=${PKG_DIR:-$(cd "$(dirname "$0")" && pwd)}
# shellcheck source=package/lib.sh
. "$PKG_DIR/lib.sh"

log "uninstall ${1:-full}"

if [ "${1:-}" = upgrade ] && daemon_pid >/dev/null; then
    # install.sh upgrade starts Tailscale again.
    mkdir -p "$RUN_DIR" && touch "$RUN_DIR/restart-after-upgrade"
fi
if [ -f "$PKG_DIR/launch.sh" ]; then
    sh "$PKG_DIR/launch.sh" stop >/dev/null 2>&1
fi
_p=$(cat "$RUN_DIR/app-server.pid" 2>/dev/null)
[ -n "$_p" ] && kill "$_p" 2>/dev/null
rm -f "$RUN_DIR/app-server.pid"

if [ "${1:-}" = upgrade ]; then
    exit 0
fi

remove_scriptlets
rescan_library
unregister_waf
rm -rf "$BIN_DIR" "$DATA_DIR/.staging" "$DATA_DIR/.download.tgz"
rm -f "$LOGIN_URL_FILE" "$USB_KEY_FILE"
remove_upstart_job

say "kindle-tailscale removed. Kept: settings.txt and the login in /var/local/tailscale." \
    "kindle-tailscale entfernt. Behalten: settings.txt und die Anmeldung in /var/local/tailscale."
say "To forget the login: delete /var/local/tailscale over SSH." \
    "Anmeldung vergessen: /var/local/tailscale per SSH löschen."
exit 0
