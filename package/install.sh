#!/bin/sh
# install.sh - KPM install hook of kindle-tailscale.
#
# KPM runs this file in the package folder after unpacking, with the
# argument "upgrade" on an upgrade. A non-zero exit makes KPM run
# uninstall.sh and delete the package, also during an upgrade. So this
# script ends with 0 after the folders exist, even if a download fails.

PKG_DIR=${PKG_DIR:-$(cd "$(dirname "$0")" && pwd)}
# shellcheck source=package/lib.sh
. "$PKG_DIR/lib.sh"

mkdir -p "$DATA_DIR" "$RUN_DIR" || exit 1
log "install ${1:-new}"

if [ ! -f "$SETTINGS_FILE" ]; then
    cp "$PKG_DIR/settings.default" "$SETTINGS_FILE" 2>/dev/null
fi

install_scriptlets
register_waf || msg note_the_app_page_could

if ! kernel_ok; then
    msg note_kernel_is_older_than "$(sys uname -r)"
    exit 0
fi

if ! mntus_exec_ok; then
    msg note_programs_on_usb_storage
    exit 0
fi

if install_pinned; then
    if [ -f "$RUN_DIR/restart-after-upgrade" ]; then
        rm -f "$RUN_DIR/restart-after-upgrade"
        sh "$PKG_DIR/launch.sh" start >/dev/null 2>&1
        msg tailscale_was_running_before_the
        exit 0
    fi
    msg tailscale_is_ready_open_the "$(pinned_version)"
else
    msg tailscale_programs_are_not_installed
fi
exit 0
