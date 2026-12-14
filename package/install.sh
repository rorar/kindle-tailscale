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

if [ -f "$SETTINGS_FILE" ]; then
    # Installs before 0.8.0 received Taildrop files in documents/. They keep
    # that folder, also if the line is missing; the app offers the new one.
    [ -n "$(setting taildrop_dir "")" ] || set_setting taildrop_dir "$TAILDROP_OLD_DIR"
else
    install_settings
fi

install_scriptlets kts- "$(ak_quick_selected)"
register_waf || msg note_the_app_page_could
# The library tile shows the app update state (app kit 3); a self-update
# that runs keeps its "running" tile.
ak_update_after_install

# Supported: KPM platform kindlepw2 or kindlehf (KPM checks it) and Linux
# 3.2 or newer. Linux 3.0 and 3.1 are experimental: the programs are
# installed with a warning, and Tailscale starts only after the user allowed
# it once (old_kernel=allow). Older kernels: nothing is downloaded or
# installed; the package stays so that the app can say why (a non-zero exit
# would make KPM remove it without a word).
case "$(kernel_level)" in
    too_old)
        msg note_kernel_is_older_than "$(kernel_short)" "$(sys uname -r)"
        exit 0 ;;
    old)
        msg old_kernel_experimental "$(kernel_short)"
        msg old_kernel_confirm_first ;;
esac

if ! mntus_exec_ok; then
    msg note_programs_on_usb_storage
    exit 0
fi

if install_pinned; then
    if [ -f "$RUN_DIR/restart-after-upgrade" ]; then
        # uninstall.sh of a version before 0.10.0 stopped Tailscale.
        rm -f "$RUN_DIR/restart-after-upgrade"
        sh "$PKG_DIR/launch.sh" start >/dev/null 2>&1
        msg tailscale_was_running_before_the
        exit 0
    fi
    if daemon_pid >/dev/null; then
        # An update of the app does not stop Tailscale (uninstall.sh
        # upgrade); it starts again only if programs or start logic changed.
        sh "$PKG_DIR/launch.sh" upgrade-resume
        exit 0
    fi
    msg tailscale_is_ready_open_the "$(pinned_version)"
else
    msg tailscale_programs_are_not_installed
fi
exit 0
