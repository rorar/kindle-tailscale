#!/bin/sh
# uninstall.sh - KPM uninstall hook of kindle-tailscale.
#
# "uninstall.sh upgrade": KPM replaces the package. Programs, settings and
# the autostart job stay. tailscaled keeps running (it runs from a copy in
# /var/local); install.sh starts it again only if its programs or start
# logic changed. The DNS keeper runs from the package folder: it stops here
# and the new package starts its own. During a self-update of the app (app
# kit 3) KPM may run the full uninstall.sh of a new version whose
# install.sh failed: then this script acts like "upgrade", and the updater
# installs the old version again.
# "uninstall.sh": the package is removed. Scriptlets, programs and the
# autostart job go. The node state in /var/local/tailscale stays, so a
# reinstall needs no new login.
#
# KPM stops the removal if this script fails, so it always ends with 0.

PKG_DIR=${PKG_DIR:-$(cd "$(dirname "$0")" && pwd)}
# shellcheck source=package/lib.sh
. "$PKG_DIR/lib.sh"

_mode=${1:-full}
[ "$_mode" != upgrade ] && ak_update_keep_on_uninstall && _mode=upgrade
log "uninstall $_mode"

if [ "$_mode" = upgrade ]; then
    _k=$(cat "$RUN_DIR/dns.pid" 2>/dev/null)
    case "$_k" in ""|*[!0-9]*) ;; *) kill "$_k" 2>/dev/null ;; esac
    rm -f "$RUN_DIR/dns.pid"
    ak_update_busy || stop_app_server
    daemon_pid >/dev/null && log "upgrade: tailscaled keeps running (pid $(daemon_pid))"
    exit 0
fi

if [ -f "$PKG_DIR/launch.sh" ]; then
    sh "$PKG_DIR/launch.sh" stop >/dev/null 2>&1
fi
stop_app_server

# KOReader would point to a proxy that no longer exists: put its old
# values back if this package changed them.
if [ -f "$KO_PREV" ] && koreader_installed && ! koreader_running; then
    ko_lua restore "$KO_PREV" >/dev/null 2>&1 && log "koreader proxy restored on uninstall"
fi
remove_scriptlets kts-
rescan_library
unregister_waf
rm -rf "$BIN_DIR" "$DATA_DIR/.staging" "$DATA_DIR/.download.tgz" "$RUN_BIN_DIR"
rm -f "$LOGIN_URL_FILE" "$USB_KEY_FILE"
ak_remove_upstart_job
ak_update_remove

msg kindle_tailscale_removed_kept_settings
msg to_forget_the_login_delete
exit 0
