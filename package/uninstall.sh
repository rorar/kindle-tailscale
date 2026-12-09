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

# KOReader would point to a proxy that no longer exists: put its old
# values back if this package changed them.
if [ -f "$KO_PREV" ] && koreader_installed && ! koreader_running; then
    ko_lua restore "$KO_PREV" >/dev/null 2>&1 && log "koreader proxy restored on uninstall"
fi
remove_scriptlets
rescan_library
unregister_waf
rm -rf "$BIN_DIR" "$DATA_DIR/.staging" "$DATA_DIR/.download.tgz" "$RUN_BIN_DIR"
rm -f "$LOGIN_URL_FILE" "$USB_KEY_FILE"
remove_upstart_job

msg kindle_tailscale_removed_kept_settings
msg to_forget_the_login_delete
exit 0
