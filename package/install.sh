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

if ! kernel_ok; then
    say "Note: kernel $(sys uname -r) is older than 3.2. Tailscale will not run on this Kindle." \
        "Hinweis: Kernel $(sys uname -r) ist älter als 3.2. Tailscale läuft auf diesem Kindle nicht."
    exit 0
fi

if ! mntus_exec_ok; then
    say "Note: programs on USB storage cannot run. The jailbreak hotfix is missing." \
        "Hinweis: Programme im USB-Speicher können nicht laufen. Der Jailbreak-Hotfix fehlt."
    exit 0
fi

if install_pinned; then
    say "Tailscale $(pinned_version) is ready. Tap: Tailscale Start" \
        "Tailscale $(pinned_version) ist bereit. Tippe: Tailscale Start"
else
    say "Tailscale programs are not installed yet. Tap: Tailscale Update" \
        "Tailscale-Programme fehlen noch. Tippe: Tailscale Update"
fi
exit 0
