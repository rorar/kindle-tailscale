#!/usr/bin/env bash
# run.sh - scenario tests of kindle-tailscale on emulated Kindles
# (eink-emulator, QEMU, Amazon's firmware, a real jailbreak).
#
#   tests/emulator/run.sh                        default: both Paperwhite 4 baselines
#   tests/emulator/run.sh ts_install ts_tun      these scenarios on pw4-5.18.1-jb260
#   tests/emulator/run.sh -m pw5-5.19.2          the scenario set of one row of firmware.tsv
#   tests/emulator/run.sh -m kt4-5.18.1.1.1 ts_tun   (installs first if needed)
#   tests/emulator/run.sh -m KEY --set device    another scenario set
#   tests/emulator/run.sh --list
#   tests/emulator/run.sh --with-optional       default run plus ts_headscale, ts_shortlink
#
# tests/emulator/matrix.py runs the rows of firmware.tsv one after another.
#
# Exit code: 0 if every scenario passed, 1 otherwise, 2 on wrong use.
# Needs the instances from tests/emulator/setup.sh. Every run boots them with
# -snapshot: nothing a run does stays on the disk.
#
# The package is built from the working tree (tracked files and new files
# that are not ignored, with uncommitted changes) in a copy, with
# tools/build.sh. Logs: $KINDLE_EMU_CACHE/logs/kindle-tailscale/<time>/.
#
# The guest has no network (QEMU user net, restrict=on). The pinned
# Tailscale archive is downloaded on the host (checked against the SHA-256
# in package/tailscale.version) and copied to /mnt/us, where install.sh
# takes it. No login, no auth key.

set -uo pipefail
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../.." && pwd)
KINDLE_EMU_CACHE=${KINDLE_EMU_CACHE:-$HOME/.cache/kindle-emu}
LOG_DIR=${EMU_LOG_DIR:-$KINDLE_EMU_CACHE/logs/kindle-tailscale/$(date +%Y%m%d-%H%M%S)}
WORK=$LOG_DIR/work
SUMMARY=$LOG_DIR/summary.txt
# shellcheck source=vm.sh
. "$HERE/vm.sh"
# shellcheck source=harness.sh
. "$HERE/harness.sh"

TS_PKG=/mnt/us/kmc/kpm/packages/kindle-tailscale
TS_BIN=/mnt/us/kindle-tailscale/bin/tailscale
TS_SOCK=/var/run/tailscale/tailscaled.sock
TS_WAF=io.github.rorar.kindletailscale
TS_RUN=/tmp/kindle-tailscale

ALL="env kpkg ts_install ts_userspace ts_tun ts_launcher ts_app ts_render ts_reopen ts_autostart ts_uirestart ts_rootfs ts_upgrade ts_selfupdate ts_uninstall"
# Optional scenarios: not in a scenario set (so not in the nightly matrix);
# --with-optional adds them on the first instance of the run (check-all
# --emu does), or name them. They are skipped with the reason when a host
# tool is missing.
OPTIONAL="ts_headscale ts_kmod ts_shortlink"

# The instances are the rows of firmware.tsv (shared with setup.sh): key,
# model, firmware, URL, SHA-256, MD5, jailbreak, expected TUN result of
# mode=auto, kernel new enough for Go (ok/old), scenario set, priority.
# The TUN column is what the firmware analysis predicts; the run checks it.
#   bundled   no TUN in the kernel, package/kmod/ has tun.ko for this build
#   compatible no TUN in the kernel; a bundled tun.ko of another build fits
#             by vermagic and CRCs (tun_reason compatible)
#   builtin   CONFIG_TUN=y
#   no_match  no TUN in the kernel and no module for this build: proxy mode
#   -         not applicable (kernel too old)
FIRMWARE_TSV=$HERE/firmware.tsv
DEFAULT_MACHINES="pw4-5.18.1-jb260 pw4-5.18.1"

# Scenario sets of the column "set".
set_scenarios() {
    case "$1" in
        full) echo "$ALL" ;;
        install) echo "env kpkg ts_install ts_userspace ts_tun ts_launcher ts_rootfs ts_uninstall" ;;
        device) echo "env ts_install ts_userspace ts_tun ts_app ts_rootfs ts_uninstall" ;;
        oldkernel) echo "env ts_install ts_oldkernel ts_uninstall" ;;
        # the device sets plus the module download with a real login
        # (ts_kmod: podman, and the index of KTS_KMOD_SOURCE)
        kmod) echo "env ts_install ts_userspace ts_tun ts_app ts_kmod ts_rootfs ts_uninstall" ;;
        oldkmod) echo "env ts_install ts_oldkernel ts_kmod ts_uninstall" ;;
        *) return 1 ;;
    esac
}

machine_facts() {
    local line
    line=$(fw_row "$1")
    EXPECT_TUN=$(printf '%s\n' "$line" | cut -f8)
    EXPECT_KERNEL=$(printf '%s\n' "$line" | cut -f9)
    MACHINE_SCENARIOS=$(set_scenarios "$(printf '%s\n' "$line" | cut -f10)")
}

# ---------------------------------------------------------------- packages

tailscale_tgz() {
    local ver sum dir f
    ver=$(sed -n 's/^version=//p' "$WORK/ts/package/tailscale.version")
    sum=$(sed -n 's/^sha256_arm=//p' "$WORK/ts/package/tailscale.version")
    dir=$KINDLE_EMU_CACHE/downloads/tailscale-$ver
    f=$dir/tailscale_${ver}_arm.tgz
    if [ ! -f "$f" ]; then
        mkdir -p "$dir"
        curl -fsSL -o "$f.part" "https://pkgs.tailscale.com/stable/tailscale_${ver}_arm.tgz" || return 1
        mv "$f.part" "$f"
    fi
    [ "$(sha256sum "$f" | cut -d' ' -f1)" = "$sum" ] || { echo "sha256 mismatch: $f" >&2; rm -f "$f"; return 1; }
    echo "$f"
}

prepare_packages() {
    mkdir -p "$WORK"
    TS_KPKG=$(build_tree "$REPO" "$WORK/ts") || { echo "build failed, see $WORK/ts.build.log" >&2; return 1; }
    TS_VER=$(manifest_version "$WORK/ts/package/manifest.json")
    TS_NEXT=$(echo "$TS_VER" | awk -F. '{print $1"."$2"."$3+1}')
    repack "$TS_KPKG" "$WORK/ts-next.kpkg" "$TS_NEXT" || return 1
    make_repo "$WORK/repos/ts-built" t-ts-built "$TS_KPKG"
    make_repo "$WORK/repos/ts-next" t-ts-next "$WORK/ts-next.kpkg"
    # Self-update of the app (app kit 3): versions after ts-next, each in a
    # repository with the versions before it. n2 and n3 change nothing of
    # tailscaled; n4 changes its start logic; bad fails in install.sh; dead
    # has an app server that never answers.
    local v i prev="$TS_KPKG $WORK/ts-next.kpkg" mode base
    for i in 2 3 4 5 6; do
        v=$(echo "$TS_VER" | awk -F. -v n="$i" '{print $1"."$2"."$3+n}')
        case $i in 4) mode=startlogic ;; 5) mode=broken ;; 6) mode=dead ;; *) mode="" ;; esac
        # The failing versions start from n4 (its start logic), so only
        # their failure differs from the version installed before them.
        base=$TS_KPKG
        [ "$i" -ge 5 ] && base=$WORK/kindle-tailscale_$(echo "$TS_VER" | awk -F. '{print $1"."$2"."$3+4}').kpkg
        # shellcheck disable=SC2086 # no MODE: no argument
        repack "$base" "$WORK/kindle-tailscale_$v.kpkg" "$v" $mode || return 1
        # shellcheck disable=SC2086 # prev is a list of files
        make_repo "$WORK/repos/ts-u$i" "t-ts-u$i" $prev "$WORK/kindle-tailscale_$v.kpkg"
        eval "TS_U$i=$v"
        [ -z "$mode" ] || [ "$mode" = startlogic ] && prev="$prev $WORK/kindle-tailscale_$v.kpkg"
    done
    TS_TGZ=$(tailscale_tgz) || return 1
    local rev dirty=""
    rev=$(git -C "$REPO" rev-parse --short HEAD)
    [ -n "$(git -C "$REPO" status --porcelain)" ] && dirty=" + uncommitted changes"
    say "built kindle-tailscale $TS_VER from the working tree ($rev$dirty)"
}

# ts_repo: the repository the scenarios install from: the package exactly
# as tools/build.sh packs it (members without "./", which KPM 0.2.2 needs).
ts_repo() { echo ts-built; }

# guest_kernel_level: ok (Linux 3.2 or newer), old (3.0 or 3.1: experimental,
# Tailscale starts after "launch.sh allow-old-kernel") or too_old (refused).
# The same rule as kernel_level in package/lib.sh.
guest_kernel_level() {
    case "$(vm_ssh 'uname -r')" in
        3.0|3.0.*|3.0-*|3.1|3.1.*|3.1-*) echo old ;;
        [012].*) echo too_old ;;
        *) echo ok ;;
    esac
}

ts_state() { vm_ssh "$TS_BIN --socket=$TS_SOCK status --json --peers=false 2>/dev/null | sed -n 's/.*\"BackendState\": *\"\\([A-Za-z]*\\)\".*/\\1/p'"; }

pkg_set() { vm_ssh "cd /tmp && PKG_DIR=$TS_PKG sh -c '. $TS_PKG/lib.sh && set_setting $1 $2'"; }

app_code() {
    local port=$1 path=$2
    shift 2
    vm_ssh "curl -s -m 30 -o /tmp/app.body -w '%{http_code}' $* 'http://127.0.0.1:$port$path'"
}

session_field() { # FIELD
    vm_ssh "sed -n 's/.*\"$1\": *\"\\{0,1\\}\\([0-9a-f]*\\)\"\\{0,1\\}.*/\\1/p' /var/local/mesquite/kindle-tailscale/session.js"
}

ensure_installed() {
    vm_ssh "test -f $TS_PKG/launch.sh" 2>/dev/null && return 0
    info "package not installed yet: install first"
    vm_put "$TS_TGZ" "/mnt/us/kindle-tailscale/$(basename "$TS_TGZ")"
    kpm_use "$(ts_repo)"
    vm_ssh "cd /tmp; $KPM -y install kindle-tailscale >/dev/null 2>&1; true"
}

# ---------------------------------------------------------------- scenarios

sc_env() {
    g 'head -1 /etc/version.txt; cat /etc/prettyversion.txt 2>/dev/null; cat /proc/version; '"$KPM"' version 2>&1 | tail -1
zcat /proc/config.gz 2>/dev/null | grep -E "CONFIG_TUN[= ]|CONFIG_NETFILTER[= ]|CONFIG_MODULES[= ]"; ls -l /dev/net/tun 2>&1
grep " /mnt/us " /proc/mounts; ls /var/local/kmc/'
    info "KPM in the guest: ${GUEST_KPM:-unknown}; scenarios install from $(ts_repo)"
    check "KPM present (jailbreak)" "test -x $KPM"
    check "/mnt/us executable (jailbreak)" 'grep " /mnt/us " /proc/mounts | grep -qv noexec'
    vm_ssh 'grep " /mnt/us " /proc/mounts | grep -qv noexec' || fact jailbreak "incomplete: /mnt/us is noexec"
    check "sh_integration launcher present" 'test -x /var/local/kmc/bin/sh_integration_launcher'
    check "guest has no Internet (restrict=on)" '! curl -s -m 5 -o /dev/null https://pkgs.tailscale.com/'
}

# The package exactly as tools/build.sh packs it, through the guest's KPM.
sc_kpkg() {
    # The archive on USB storage: install.sh does not try the (offline) download.
    vm_put "$TS_TGZ" "/mnt/us/kindle-tailscale/$(basename "$TS_TGZ")"
    kpm_use ts-built
    g "cd /tmp; $KPM -y install kindle-tailscale 2>&1 | tail -3"
    check "kpkg from tools/build.sh installs with KPM ${GUEST_KPM:-?}" "test -f $TS_PKG/manifest.json"
    vm_ssh "$KPM -y uninstall kindle-tailscale >/dev/null 2>&1; rm -rf /mnt/us/kindle-tailscale; true"
}

sc_ts_install() {
    vm_put "$TS_TGZ" "/mnt/us/kindle-tailscale/$(basename "$TS_TGZ")"
    kpm_use "$(ts_repo)"
    g "cd /tmp; $KPM -y install kindle-tailscale 2>&1 | tail -12"
    check "package unpacked by KPM" "test -f $TS_PKG/launch.sh"
    check "WAF app registered in appreg.db" "sqlite3 /var/local/appreg.db \"select value from properties where handlerId='$TS_WAF' and name='command'\" | grep -q mesquite"
    check "library scriptlet kts-app.sh" 'test -f /mnt/us/documents/kts-app.sh'
    check "settings.txt written" 'grep -q "^mode=" /mnt/us/kindle-tailscale/settings.txt'
    check "root file system still read-only" 'grep " / " /proc/mounts | grep -q " ro,"'
    local level
    level=$(guest_kernel_level)
    fact kernel_level "$level"
    [ "$EXPECT_KERNEL" = old ] && hcheck "kernel below 3.2 as firmware.tsv expects (got $level)" test "$level" != ok
    case "$level" in
        too_old)
            check "install.sh says the kernel is too old" "grep -q 'older than 3.2' /tmp/g.out"
            check "no Tailscale programs installed" "! test -e /mnt/us/kindle-tailscale/bin/tailscaled"
            return ;;
        old)
            check "install.sh warns: experimental on Linux \$(uname -r | cut -d. -f1,2)" "grep -q \"Experimental: this Kindle has Linux \$(uname -r | cut -d. -f1,2)\\. Tailscale is released for Linux 3.2 and newer only\" /tmp/g.out && ! grep -q '{1}' /tmp/g.out"
            check "install.sh names launch.sh allow-old-kernel" "grep -q allow-old-kernel /tmp/g.out"
            check "old_kernel not allowed yet" "! grep -qx old_kernel=allow /mnt/us/kindle-tailscale/settings.txt" ;;
    esac
    local ver
    ver=$(basename "$TS_TGZ" | sed 's/tailscale_\(.*\)_arm.tgz/\1/')
    check "install.sh installed tailscale $ver from USB storage" "$TS_BIN version | head -1 | grep -qx $ver"
    check "tailscaled present" "test -x /mnt/us/kindle-tailscale/bin/tailscaled"
    check "archive removed after install" "! test -e /mnt/us/kindle-tailscale/$(basename "$TS_TGZ")"
}

sc_ts_userspace() {
    ensure_installed
    pkg_set mode userspace
    g "cd /tmp; sh $TS_PKG/launch.sh start"
    check "tailscaled runs" 'pidof tailscaled'
    check "mode file says userspace" "grep -qx userspace $TS_RUN/mode"
    check "HTTP/SOCKS proxy listens on 127.0.0.1:1055" 'netstat -ltn | grep -q "127.0.0.1:1055 "'
    local st
    st=$(ts_state)
    fact userspace_state "$st"
    hcheck "backend reports NeedsLogin without auth (got '$st')" test "$st" = NeedsLogin
    check "launch.sh status shows NeedsLogin" "sh $TS_PKG/launch.sh status 2>&1 | grep -q NeedsLogin"
    check "no tailscale0 interface in userspace mode" '! ip link show tailscale0'
    g "cd /tmp; sh $TS_PKG/launch.sh stop 2>&1"
    check "stop ends tailscaled" '! pidof tailscaled'
}

sc_ts_tun() {
    ensure_installed
    pkg_set mode auto
    g "cd /tmp; sh $TS_PKG/launch.sh start; cat $TS_RUN/tun_reason; tail -5 $TS_RUN/kindle-tailscale.log"
    fact tun_reason "$(vm_ssh "cat $TS_RUN/tun_reason" 2>/dev/null)"
    fact tun_mode "$(vm_ssh "cat $TS_RUN/mode" 2>/dev/null)"
    check "tailscaled runs" 'pidof tailscaled'
    case "$EXPECT_TUN" in
        bundled)
            check "/proc/version equals a bundled kmod/*/proc_version" "for f in $TS_PKG/kmod/*/proc_version; do cmp -s \$f /proc/version && exit 0; done; exit 1"
            check "tun_reason ok: bundled tun.ko loaded" "grep -qx ok $TS_RUN/tun_reason && grep -q '^tun ' /proc/modules"
            ;;
        compatible)
            check "/proc/version differs from every bundled kmod/*/proc_version" "for f in $TS_PKG/kmod/*/proc_version; do cmp -s \$f /proc/version && exit 1; done; exit 0"
            check "tun_reason compatible: bundled tun.ko of another build loaded" "grep -qx compatible $TS_RUN/tun_reason && grep -q '^tun ' /proc/modules"
            ;;
        builtin)
            check "kernel has CONFIG_TUN=y" 'zcat /proc/config.gz | grep -qx CONFIG_TUN=y'
            check "tun_reason builtin, no module loaded" "grep -qx builtin $TS_RUN/tun_reason && ! grep -q '^tun ' /proc/modules"
            ;;
        no_match)
            check "tun_reason no_match (no module for this kernel build)" "grep -qx no_match $TS_RUN/tun_reason"
            check "fell back to userspace mode" "grep -qx userspace $TS_RUN/mode"
            check "proxy listens on 127.0.0.1:1055" 'netstat -ltn | grep -q "127.0.0.1:1055 "'
            local st
            st=$(ts_state)
            hcheck "backend reports NeedsLogin (got '$st')" test "$st" = NeedsLogin
            g "cd /tmp; sh $TS_PKG/launch.sh stop 2>&1"
            check "stop ends tailscaled" '! pidof tailscaled'
            # Information for the module matching (not a check): does the
            # module of the other build load into this kernel?
            g "ko=\$(ls $TS_PKG/kmod/*/tun.ko | head -1); insmod \$ko; echo insmod_exit=\$?; dmesg | tail -3; grep -w tun /proc/misc; true"
            info "$(grep -o 'insmod_exit=[0-9]*' "$SC_LOG" | tail -1) for the bundled tun.ko on this kernel (details in $VM_ROW/ts_tun.log)"
            fact foreign_tun_ko "$(grep -o 'insmod_exit=[0-9]*' "$SC_LOG" | tail -1)"
            # If it loaded: does tailscaled get a working TUN with it?
            if vm_ssh 'grep -q "^tun " /proc/modules'; then
                pkg_set mode tun
                g "cd /tmp; sh $TS_PKG/launch.sh start >/dev/null 2>&1; cat $TS_RUN/mode $TS_RUN/tun_reason; ip link show tailscale0"
                local fm
                fm=$(vm_ssh "cat $TS_RUN/mode; ip link show tailscale0 2>/dev/null | grep -q UP && echo tailscale0_up")
                info "with the foreign module loaded by hand: $(echo $fm)"
                fact foreign_tun_ko_tailscaled "$(echo $fm)"
                g "cd /tmp; sh $TS_PKG/launch.sh stop >/dev/null 2>&1; rmmod tun; true"
                pkg_set mode auto
            fi
            return
            ;;
    esac
    check "tun in /proc/misc and /dev/net/tun" 'grep -qw tun /proc/misc && test -c /dev/net/tun'
    check "mode file says tun" "grep -qx tun $TS_RUN/mode"
    check "tailscale0 is up" 'ip link show tailscale0 | grep -q UP'
    check "iptables ACCEPT for tailscale0" 'iptables -S INPUT | grep -q "tailscale0 -j ACCEPT"'
    # The emulator's network hooks may rewrite resolv.conf after start; the
    # package's DNS keeper puts it back within 30 s.
    vm_wait_guest 45 'head -1 /var/run/resolv.conf | grep -q 100.100.100.100' || true
    check "resolv.conf has 100.100.100.100 first (within 45 s)" 'head -1 /var/run/resolv.conf | grep -q 100.100.100.100'
    g "cd /tmp; sh $TS_PKG/launch.sh stop 2>&1"
    check "stop removes tailscale0" '! ip link show tailscale0'
    check "stop restores resolv.conf" '! grep -q 100.100.100.100 /var/run/resolv.conf'
    check "stop removes iptables rules" '! iptables -S INPUT | grep -q tailscale0'
}

# The tiles "Tailscale Start" and "Tailscale Stop" as the library opens them:
# appmgrd starts the jailbreak's sh_integration launcher with the scriptlet.
# The launcher runs "sh -l SCRIPT 2>&1 | /mnt/us/libkh/bin/fbink -y 5 -r"
# under su and waits for it. The run must end, or the launcher stays open.
sc_ts_launcher() {
    ensure_installed
    vm_ssh "sh $TS_PKG/launch.sh stop >/dev/null 2>&1; true"
    # The tiles Start and Stop are quick actions; show them in the library.
    g "cd /tmp; sh $TS_PKG/launch.sh quick start,stop"
    check "quick actions: kts-start.sh and kts-stop.sh in documents/" 'test -f /mnt/us/documents/kts-start.sh && test -f /mnt/us/documents/kts-stop.sh'
    local mode
    for mode in userspace auto; do
        pkg_set mode "$mode"
        vm_ssh "rm -f $TS_RUN/mode"
        launcher_tap kts-start.sh
        vm_wait_guest 60 "pidof tailscaled && test -s $TS_RUN/mode" || true
        check "mode=$mode: Tailscale Start via the launcher started tailscaled" 'pidof tailscaled'
        info "mode=$mode: runs as $(vm_ssh "cat $TS_RUN/mode" 2>/dev/null)"
        if launcher_wait_done kts-start.sh 40; then
            say "    ok    mode=$mode: the launcher's run of kts-start.sh ended"
        else
            say "    FAIL  mode=$mode: the launcher's run of kts-start.sh still runs 40 s after the start"
            SC_FAILS=$((SC_FAILS + 1))
            g "ps -ef | grep -v grep | grep -e documents/kts -e fbink -e dns-keeper -e launch.sh; for p in \$(pidof sh); do l=\$(ls -l /proc/\$p/fd 2>/dev/null | grep pipe); [ -n \"\$l\" ] && echo \"pid \$p: \$(tr '\\0' ' ' </proc/\$p/cmdline)\" && echo \"\$l\"; done"
        fi
        launcher_tap kts-stop.sh
        vm_wait_guest 60 '! pidof tailscaled' || true
        check "mode=$mode: Tailscale Stop via the launcher stopped tailscaled" '! pidof tailscaled'
        # Leftover runs from the start are killed by the launcher's unload.
        vm_ssh "lipc-set-prop com.lab126.appmgrd stop $LAUNCHER_ID >/dev/null 2>&1; sleep 3; true"
    done
}

sc_ts_app() {
    ensure_installed
    g "cd /tmp; sh $TS_PKG/launch.sh app 2>&1; lipc-get-prop com.lab126.appmgrd activeApp"
    local port tok
    port=$(session_field port)
    tok=$(session_field token)
    hcheck "session.js has port and token" test -n "$port" -a -n "$tok"
    check "tcpsvd listens on 127.0.0.1:$port only" "netstat -ltn | grep -q '127.0.0.1:$port ' && ! netstat -ltn | grep -q '0.0.0.0:$port '"
    hcheck "right token: 200" test "$(app_code "$port" "/api/status?t=$tok")" = 200
    check "status JSON has ok:true and a state" "grep -q '\"ok\":true' /tmp/app.body && grep -q '\"state\":\"' /tmp/app.body"
    hcheck "wrong token: 403" test "$(app_code "$port" "/api/status?t=0000")" = 403
    hcheck "no token: 403" test "$(app_code "$port" "/api/status")" = 403
    hcheck "Origin header: 403" test "$(app_code "$port" "/api/status?t=$tok" -H "'Origin: http://example.com'")" = 403
    hcheck "foreign Host header: 403" test "$(app_code "$port" "/api/status?t=$tok" -H "'Host: evil.example:$port'")" = 403
    hcheck "POST: 405" test "$(app_code "$port" "/api/status?t=$tok" -X POST)" = 405
    hcheck "unknown action: 404" test "$(app_code "$port" "/api/nope?t=$tok")" = 404
    hcheck "shell characters in parameter refused" test "$(app_code "$port" "/api/set?t=$tok&k=hostname&v=a%3Bid")" = 400
}

sc_ts_render() {
    ensure_installed
    grep -q "$TS_WAF" <<<"$(vm_ssh "lipc-get-prop com.lab126.appmgrd activeApp")" || vm_ssh "cd /tmp; sh $TS_PKG/launch.sh app" >/dev/null 2>&1
    vm_wait_guest 60 "ps -ef | grep -v grep | grep -q 'mesquite -l $TS_WAF'"
    check "appmgrd shows the app in front" "lipc-get-prop com.lab126.appmgrd activeApp | grep -qx $TS_WAF"
    check "firmware WebKit (mesquite) runs the page" "ps -ef | grep -v grep | grep -q 'mesquite -l $TS_WAF'"
    sleep 20
    local shot=$LOG_DIR/$VM_ROW/ts-app ink
    vm_screenshot "$shot.ppm"
    vm_screenshot "$shot.png"
    ink=$(python3 -I "$HERE/ink_ratio.py" "$shot.ppm" 2>/dev/null)
    info "dark share of the screen: ${ink:-?} (screenshot $VM_ROW/ts-app.png)"
    hcheck "screen shows content (dark share > 0.01)" python3 -I -c "import sys; sys.exit(0 if float('${ink:-0}') > 0.01 else 1)"
    rm -f "$shot.ppm"
}

# page_clients PORT: the client ports of connections to the app server on
# PORT (netstat keeps closed ones for a minute as TIME_WAIT).
page_clients() {
    vm_ssh "netstat -tn 2>/dev/null | awk '\$4 == \"127.0.0.1:$1\" { print \$5 }' | sort -u"
}

# Finger test of 0.9.1 (Paperwhite 4, 2026-12-13): "No connection to the
# app", also after closing and opening it again. The paused page kept the
# port and token of its first opening, while each opening wrote a new
# session.js and server (the kit's ps did not see mesquite, which runs as
# framework). Open, close and open again five times: every time the page
# must ask the server of the port in session.js (new client connections
# on it), and at the end the settings open (AK_AUTOTEST taps the gear).
sc_ts_reopen() {
    ensure_installed
    local i port before after new shot kept
    vm_ssh "lipc-set-prop com.lab126.appmgrd start app://com.lab126.booklet.home >/dev/null 2>&1; sleep 3; true"
    local l0
    l0=$(vm_ssh "cat $TS_RUN/kindle-tailscale.log 2>/dev/null | wc -l")
    for i in 1 2 3 4 5 6; do
        vm_ssh "cd /tmp; sh $TS_PKG/launch.sh app >/dev/null 2>&1; true"
        port=$(session_field port)
        before=$(page_clients "$port")
        # The page asks every 10 s (2.5 s while Tailscale starts).
        new=""
        local n=0
        while [ "$n" -lt 8 ]; do
            sleep 5
            after=$(page_clients "$port")
            new=$(comm -13 <(printf '%s\n' "$before") <(printf '%s\n' "$after") | grep -c . || true)
            [ "${new:-0}" -gt 0 ] && break
            n=$((n + 1))
        done
        hcheck "opening $i: the page asks the server of session.js (port $port, $new new connections)" test "${new:-0}" -gt 0
        if [ "${new:-0}" -eq 0 ]; then
            g "date; cat /var/local/mesquite/kindle-tailscale/session.js; netstat -tn | grep ':$port '; ps -ef | grep -v grep | grep -e mesquite -e tcpsvd -e app-watch; tail -n 8 $TS_RUN/kindle-tailscale.log; tail -n 30 /var/log/messages | grep -i -e appmgr -e mesquite -e kindletailscale"
        fi
        check "opening $i: the app is in front" "lipc-get-prop com.lab126.appmgrd activeApp | grep -qx $TS_WAF"
        shot=$LOG_DIR/$VM_ROW/ts-reopen-$i
        vm_screenshot "$shot.png"
        # Close: back to the home screen; the watcher ends the session.
        vm_ssh "lipc-set-prop com.lab126.appmgrd start app://com.lab126.booklet.home >/dev/null 2>&1; true"
        vm_wait_guest 20 "! lipc-get-prop com.lab126.appmgrd activeApp | grep -qx $TS_WAF && test ! -e /var/local/mesquite/kindle-tailscale/session.js" || true
        sleep 2
    done
    kept=$(vm_ssh "tail -n +$((${l0:-0} + 1)) $TS_RUN/kindle-tailscale.log | grep -c 'page kept'" || true)
    info "openings that kept the paused page: ${kept:-0} of 6"
    hcheck "the paused page was kept at least four times (the kit sees mesquite)" test "${kept:-0}" -ge 4
    check "no Application Error of the app" "! grep -q 'default_alert_displayed:app_lipc_id=$TS_WAF:' /var/log/messages"
    # The settings: the page loads again with the test hook, which taps the gear.
    vm_ssh "cd /tmp; AK_AUTOTEST=b-settings sh $TS_PKG/launch.sh app >/dev/null 2>&1; true"
    sleep 15
    vm_screenshot "$LOG_DIR/$VM_ROW/ts-reopen-settings.png"
    info "screenshots $VM_ROW/ts-reopen-1..6.png and ts-reopen-settings.png (the settings)"
    vm_ssh "lipc-set-prop com.lab126.appmgrd start app://com.lab126.booklet.home >/dev/null 2>&1; true"
}

sc_ts_autostart() {
    ensure_installed
    g "cd /tmp; sh $TS_PKG/launch.sh autostart-on 2>&1"
    check "job /etc/upstart/kindle-tailscale.conf written" 'grep -q "start on framework_ready" /etc/upstart/kindle-tailscale.conf'
    check "root file system read-only again" 'grep " / " /proc/mounts | grep -q " ro,"'
    check "upstart knows the job" 'initctl list | grep -q "^kindle-tailscale "'
    vm_ssh "sh $TS_PKG/launch.sh stop >/dev/null 2>&1; true"
    local t0
    t0=$(date +%s)
    info "reboot"
    if ! vm_reboot; then
        say "    FAIL  guest came back after reboot"
        SC_FAILS=$((SC_FAILS + 1))
        return
    fi
    vm_wait_guest 180 'pidof tailscaled' || true
    info "framework + tailscaled $(($(date +%s) - t0))s after reboot"
    check "after reboot: framework_ready started the job, tailscaled runs" 'pidof tailscaled'
    vm_wait_guest 30 "grep -q 'tailscaled started' $TS_RUN/kindle-tailscale.log" || true
    check "package log (tmpfs, new since boot) shows the start" "grep -q 'tailscaled started' $TS_RUN/kindle-tailscale.log"
    g "cd /tmp; sh $TS_PKG/launch.sh autostart-off 2>&1"
    check "autostart-off removed the job" '! test -e /etc/upstart/kindle-tailscale.conf'
    check "root file system read-only again" 'grep " / " /proc/mounts | grep -q " ro,"'
}

# A restart of the user interface (the UI watchdog of kindle-devkit, "kdev
# ui-restart", Power > Restart user interface) emits framework_ready
# again, and the autostart job runs "launch.sh autostart-run". Up to
# 0.10.0 that killed and started tailscaled (a new PID, ~20 s without the
# tailnet, seen on a Paperwhite 4). The guest has no tailnet, so its
# tailscaled stays NeedsLogin; for the healthy case a stand-in in front of
# the tailscale command line tool reports "Running" (only the status
# text; tailscaled and the upstart chain are the real ones).
#   1. NeedsLogin (no stand-in): the restart runs the job, and the job
#      starts tailscaled again (the trigger, shown).
#   2. "Running": the restart runs the job, and tailscaled keeps its PID;
#      in TUN mode a DNS keeper that is gone runs again.
ts_ui_restart() {
    vm_ssh "initctl restart lab126_gui >/dev/null 2>&1 || initctl start lab126_gui >/dev/null 2>&1; true"
    sleep 10
    vm_wait_guest 240 "$VM_FRAMEWORK_UP" || true
}
sc_ts_uirestart() {
    ensure_installed
    local mode pid1 pid2 l0 k1 k2
    vm_ssh "cd /tmp; sh $TS_PKG/launch.sh autostart-on >/dev/null 2>&1; true"
    check "autostart job present (start on framework_ready)" 'grep -q "^start on framework_ready" /etc/upstart/kindle-tailscale.conf && initctl list | grep -q "^kindle-tailscale "'
    mode=auto
    [ "$EXPECT_TUN" = no_match ] && mode=userspace
    pkg_set mode "$mode"
    vm_ssh "cd /tmp; sh $TS_PKG/launch.sh stop >/dev/null 2>&1; sh $TS_PKG/launch.sh start >/dev/null 2>&1; true"
    vm_wait_guest 30 'pidof tailscaled' || true
    # 1. NeedsLogin: the job runs and starts tailscaled again.
    pid1=$(vm_ssh 'pidof tailscaled')
    l0=$(vm_ssh "wc -l <$TS_RUN/kindle-tailscale.log")
    info "tailscaled pid $pid1 ($(ts_state)), mode $(vm_ssh "cat $TS_RUN/mode"); restart of lab126_gui"
    ts_ui_restart
    vm_wait_guest 90 "tail -n +$((l0 + 1)) $TS_RUN/kindle-tailscale.log | grep -q 'tailscaled started'" || true
    pid2=$(vm_ssh 'pidof tailscaled')
    g "tail -n +$((l0 + 1)) $TS_RUN/kindle-tailscale.log; grep -e 'kindle-tailscale' -e 'framework_ready' /var/log/messages | tail -n 6"
    hcheck "NeedsLogin: the UI restart ran the autostart job, which started tailscaled again ($pid1 -> $pid2)" test -n "$pid2" -a "$pid1" != "$pid2"
    check "NeedsLogin: the package log says why" "tail -n +$((l0 + 1)) $TS_RUN/kindle-tailscale.log | grep -q 'autostart: tailscaled runs but is NeedsLogin'"
    # 2. Running (stand-in): the PID stays.
    cat >"$WORK/ts-standin.sh" <<'EOS'
#!/bin/sh
# Stand-in for the test: "status" says Running where tailscaled says NeedsLogin.
d=$(dirname "$0")
case " $* " in
    *" status "*) "$d/tailscale.real" "$@" | sed 's/"BackendState": *"NeedsLogin"/"BackendState": "Running"/'; exit 0 ;;
esac
exec "$d/tailscale.real" "$@"
EOS
    vm_ssh "B=/mnt/us/kindle-tailscale/bin; mv \$B/tailscale \$B/tailscale.real"
    vm_put "$WORK/ts-standin.sh" /mnt/us/kindle-tailscale/bin/tailscale
    vm_ssh "chmod 755 /mnt/us/kindle-tailscale/bin/tailscale"
    hcheck "the stand-in reports Running" test "$(ts_state)" = Running
    pid1=$(vm_ssh 'pidof tailscaled')
    k1=$(vm_ssh "cat $TS_RUN/dns.pid 2>/dev/null")
    [ -n "$k1" ] && vm_ssh "kill $k1 2>/dev/null; true"
    l0=$(vm_ssh "wc -l <$TS_RUN/kindle-tailscale.log")
    info "tailscaled pid $pid1 (Running), DNS keeper ${k1:-none} ended; restart of lab126_gui"
    ts_ui_restart
    vm_wait_guest 90 "tail -n +$((l0 + 1)) $TS_RUN/kindle-tailscale.log | grep -q 'autostart: tailscaled already runs'" || true
    pid2=$(vm_ssh 'pidof tailscaled')
    g "tail -n +$((l0 + 1)) $TS_RUN/kindle-tailscale.log"
    check "Running: the UI restart ran the autostart job, which kept tailscaled" "tail -n +$((l0 + 1)) $TS_RUN/kindle-tailscale.log | grep -q 'autostart: tailscaled already runs (Running, pid $pid1); kept'"
    hcheck "Running: tailscaled PID unchanged after the UI restart ($pid1 -> $pid2)" test -n "$pid2" -a "$pid1" = "$pid2"
    check "Running: no new start of tailscaled in the log" "! tail -n +$((l0 + 1)) $TS_RUN/kindle-tailscale.log | grep -q 'tailscaled started'"
    if [ -n "$k1" ]; then
        k2=$(vm_ssh "cat $TS_RUN/dns.pid 2>/dev/null")
        hcheck "TUN: the DNS keeper runs again ($k1 -> $k2)" test -n "$k2" -a "$k1" != "$k2"
        check "TUN: the new DNS keeper is alive" "kill -0 \$(cat $TS_RUN/dns.pid)"
    fi
    vm_ssh "B=/mnt/us/kindle-tailscale/bin; mv -f \$B/tailscale.real \$B/tailscale; cd /tmp; sh $TS_PKG/launch.sh stop >/dev/null 2>&1; sh $TS_PKG/launch.sh autostart-off >/dev/null 2>&1; true"
    check "stand-in removed, autostart off again" '! test -e /mnt/us/kindle-tailscale/bin/tailscale.real && ! test -e /etc/upstart/kindle-tailscale.conf'
}

# The autostart job from a read-only /, like a Kindle whose boot left it
# read-only: / must be read-only again after autostart-on and after
# autostart-off. On firmware whose mntroot greps "ro" in the options
# (5.14 and older, errors=remount-ro) "mntroot ro" does nothing there and
# the app kit remounts / itself; the log must say so.
sc_ts_rootfs() {
    ensure_installed
    vm_ssh "cd /tmp; sh $TS_PKG/launch.sh autostart-off >/dev/null 2>&1; mkdir -p $TS_RUN; : >$TS_RUN/kindle-tailscale.log; mount -o remount,ro /; true"
    g 'grep " / " /proc/mounts; grep -c "grep .ro." /usr/sbin/mntroot'
    check "no autostart job, / read-only before" '! test -e /etc/upstart/kindle-tailscale.conf && grep " / " /proc/mounts | grep -q " ro,"'
    g "cd /tmp; sh $TS_PKG/launch.sh autostart-on 2>&1"
    check "autostart-on wrote the job /etc/upstart/kindle-tailscale.conf" 'grep -q "start on framework_ready" /etc/upstart/kindle-tailscale.conf'
    check "root file system read-only after the job was written" 'grep " / " /proc/mounts | grep -q " ro,"'
    g "cd /tmp; sh $TS_PKG/launch.sh autostart-off 2>&1"
    check "autostart-off removed the job" '! test -e /etc/upstart/kindle-tailscale.conf'
    check "root file system read-only after the job was removed" 'grep " / " /proc/mounts | grep -q " ro,"'
    g "grep 'root file system' $TS_RUN/kindle-tailscale.log"
    if vm_ssh 'grep -q "grep .ro." /usr/sbin/mntroot && grep " / " /proc/mounts | grep -q "errors=remount-ro"'; then
        check "mntroot ro did nothing; the kit remounted / read-only (log, twice)" "[ \$(grep -c 'still writable after mntroot ro: remounted read-only' $TS_RUN/kindle-tailscale.log) = 2 ]"
    else
        check "mntroot ro was enough; the kit did not remount /" "! grep -q 'still writable after mntroot ro' $TS_RUN/kindle-tailscale.log"
    fi
}

sc_ts_upgrade() {
    ensure_installed
    pkg_set hostname kindle-emutest
    vm_ssh "pidof tailscaled >/dev/null || (cd /tmp; sh $TS_PKG/launch.sh start >/dev/null 2>&1); true"
    local before after
    before=$(vm_ssh 'pidof tailscaled')
    hcheck "tailscaled runs before the upgrade" test -n "$before"
    kpm_use ts-next
    g "cd /tmp; $KPM -y install kindle-tailscale 2>&1 | tail -4"
    check "package manifest now $TS_NEXT" "tr -d ' \\n' <$TS_PKG/manifest.json | grep -q '\"version\":\\[$(echo "$TS_NEXT" | tr . ,)\\]'"
    check "programs kept" "test -x /mnt/us/kindle-tailscale/bin/tailscaled"
    check "settings kept (hostname)" 'grep -qx hostname=kindle-emutest /mnt/us/kindle-tailscale/settings.txt'
    vm_wait_guest 30 'pidof tailscaled' || true
    after=$(vm_ssh 'pidof tailscaled')
    hcheck "the upgrade kept tailscaled running (pid $before -> $after; 0.10.0: only changed programs or start logic restart it)" test -n "$after" -a "$after" = "$before"
    check "install.sh upgrade logged that tailscaled keeps running" "grep -q 'tailscaled keeps running (programs and start logic unchanged' $TS_RUN/kindle-tailscale.log"
}

# The update check and self-update of the app kit (kit 3) with the guest's
# KPM, and that an app update does not interrupt Tailscale: while the app
# updates itself, a loop in the guest fetches a page through the HTTP proxy
# of tailscaled every half second (userspace) or watches tailscale0 (TUN);
# tailscaled must keep its PID. A version that changes the start logic
# must restart it (other PID, same mode). A version whose install.sh fails
# and one whose app server does not answer go back to the version before.
ts_set() { vm_ssh "cd /tmp && PKG_DIR=$TS_PKG sh -c '. $TS_PKG/lib.sh && set_setting $1 \"$2\"'"; }
ts_files_sum() {
    vm_ssh "md5sum /mnt/us/kindle-tailscale/settings.txt /etc/upstart/kindle-tailscale.conf /mnt/us/kindle-tailscale/bin/tailscaled 2>/dev/null | cut -d' ' -f1 | tr '\n' ' '"
}

# ts_monitor_start KIND: a loop in the guest that writes one line per half
# second to /tmp/mon.log: "ok" or "FAIL". proxy: a page of a local httpd
# through 127.0.0.1:1055; tun: tailscale0 is up.
ts_monitor_start() {
    vm_ssh "rm -f /tmp/mon.log /tmp/mon.stop; pidof tcpsvd >/dev/null; netstat -ltn | grep -q '127.0.0.1:8099 ' || setsid tcpsvd -E 127.0.0.1 8099 sh -c 'printf \"HTTP/1.0 200 OK\\r\\nContent-Length: 6\\r\\n\\r\\nhello\\n\"' </dev/null >/dev/null 2>&1 &
cat >/tmp/mon.sh <<'EOS'
while [ ! -e /tmp/mon.stop ]; do
  if [ \"\$1\" = tun ]; then
    ip link show tailscale0 2>/dev/null | grep -q UP && r=ok || r=FAIL
  else
    # A stopped proxy refuses at once; the 15 s are for the emulated single
    # core, which stalls for seconds while the app opens or gzip packs the
    # backup (a 2 s and a 5 s limit each failed once there, with the same
    # PID and the direct page answering). The same page without the proxy
    # tells a busy guest (both fail) from a proxy that is gone (only it).
    [ \"\$(curl -s -m 15 http://127.0.0.1:8099/x 2>/dev/null)\" = hello ] && d=ok || d=slow
    # curl exit code: 7 = refused (no proxy: an interruption), 28 = no
    # answer within the time (a stalled guest), 56 = connection reset.
    o=\$(curl -s -m 15 -x http://127.0.0.1:1055 http://127.0.0.1:8099/x 2>/dev/null); c=\$?
    [ \"\$o\" = hello ] && r=ok || r=FAIL\$d-curl\$c
  fi
  echo \"\$(date +%s) \$r \$(pidof tailscaled)\" >>/tmp/mon.log
  usleep 500000 2>/dev/null || sleep 1
done
EOS
setsid sh /tmp/mon.sh $1 </dev/null >/dev/null 2>&1 &"
}
ts_monitor_stop() {
    vm_ssh "touch /tmp/mon.stop; sleep 16; cat /tmp/mon.log >>/tmp/mon.all; echo \"lines \$(wc -l </tmp/mon.log) fail \$(grep -c ' FAIL' /tmp/mon.log) proxyfail \$(grep -c ' FAILok' /tmp/mon.log) refused \$(grep -c -e '-curl7 ' -e '-curl56 ' /tmp/mon.log) timeout \$(grep -c -e '-curl28 ' /tmp/mon.log) pids \$(awk '{print \$3}' /tmp/mon.log | sort -u | tr '\n' ' ')\""
}

# ts_selfupdate_one VERSION: check and install VERSION from the page (the
# caller set update_url), wait for the updater. The caller checks.
ts_selfupdate_one() {
    local port tok
    g "cd /tmp; sh $TS_PKG/launch.sh ak-update check force"
    check "a check finds $1" "grep -qx available /tmp/g.out && grep -qx version=$1 /mnt/us/kindle-tailscale/update/state"
    hcheck "the tile shows available" tile_is kindle-tailscale kts- available
    vm_ssh "cd /tmp; sh $TS_PKG/launch.sh app >/dev/null 2>&1; true"
    sleep 8
    port=$(session_field port)
    tok=$(session_field token)
    hcheck "Install now (update-install) answers 202" test "$(app_code "$port" "/api/update-install?t=$tok")" = 202
    sleep 2
    upd_wait kindle-tailscale 500 || true
    g "cat /mnt/us/kindle-tailscale/update/state; tail -n 14 /mnt/us/kindle-tailscale/update/update.log; grep -e upgrade: -e health: $TS_RUN/kindle-tailscale.log | tail -n 4"
}

ts_installed_is() { vm_ssh "tr -d ' \\n' <$TS_PKG/manifest.json | grep -q '\"version\":\[$(echo "$1" | tr . ,)\]'"; }

sc_ts_selfupdate() {
    ensure_installed
    local pid1 pid2 mon sums kind st v
    vm_ssh "cd /tmp; sh $TS_PKG/launch.sh autostart-on >/dev/null 2>&1; true"
    # The installed version must be the one of this build (ts_upgrade may have run before).
    vm_ssh "cd /tmp; $KPM -y uninstall kindle-tailscale >/dev/null 2>&1; true"
    ensure_installed
    vm_ssh "cd /tmp; sh $TS_PKG/launch.sh autostart-on >/dev/null 2>&1; true"
    local n=2
    for kind in userspace tun; do
        [ "$kind" = tun ] && [ "$EXPECT_TUN" = no_match ] && { info "no TUN on this row: the TUN pass is left out"; continue; }
        [ "$kind" = userspace ] && pkg_set mode userspace || pkg_set mode auto
        vm_ssh "cd /tmp; sh $TS_PKG/launch.sh stop >/dev/null 2>&1; sh $TS_PKG/launch.sh start >/dev/null 2>&1; true"
        vm_wait_guest 30 'pidof tailscaled' || true
        pid1=$(vm_ssh 'pidof tailscaled')
        st=$(vm_ssh "cat $TS_RUN/mode")
        info "$kind: tailscaled pid $pid1, mode $st"
        ts_monitor_start "$([ "$kind" = tun ] && echo tun || echo proxy)"
        sleep 3
        eval "v=\$TS_U$n"
        ts_set update_url "file:///mnt/us/test-repos/ts-u$n/manifest.v2.json"
        sums=$(ts_files_sum)
        ts_selfupdate_one "$v"
        mon=$(ts_monitor_stop)
        g "echo first \$(head -n 1 /tmp/mon.log); echo last \$(tail -n 1 /tmp/mon.log); grep FAIL /tmp/mon.log"
        pid2=$(vm_ssh 'pidof tailscaled')
        info "$kind: monitor during the update: $mon"
        hcheck "$kind: the update to $v installed it" ts_installed_is "$v"
        check "$kind: state updated" "grep -qx state=updated /mnt/us/kindle-tailscale/update/state"
        hcheck "$kind: tailscaled kept its PID through the update ($pid1 -> $pid2)" test -n "$pid2" -a "$pid1" = "$pid2"
        # An interruption: the proxy refused or reset a connection, or
        # tailscale0 was down. A probe that got no answer in 15 s while
        # the guest is busy (KPM, the library scan) is reported, not failed.
        local want=" refused 0 "
        [ "$kind" = tun ] && want=" fail 0 "
        hcheck "$kind: no interruption: the proxy never refused or reset a probe ($mon)" sh -c "echo '$mon' | grep -q '$want' && echo '$mon' | grep -q 'pids $pid1 \$'"
        check "$kind: mode unchanged ($st)" "grep -qx $st $TS_RUN/mode"
        hcheck "$kind: settings, autostart job and programs unchanged" test "$sums" = "$(ts_files_sum)"
        hcheck "$kind: the tile shows updated" tile_is kindle-tailscale kts- updated
        [ "$kind" = tun ] && check "tun: the DNS keeper of the new package runs" "kill -0 \$(cat $TS_RUN/dns.pid)"
        vm_screenshot "$LOG_DIR/$VM_ROW/ts-update-done-$kind.png"
        g "cd /tmp; sh $TS_PKG/launch.sh ak-update dismiss >/dev/null; lipc-set-prop com.lab126.appmgrd start app://com.lab126.booklet.home"
        n=$((n + 1))
    done
    hcheck "the tile is plain again after OK" tile_is kindle-tailscale kts- none
    library_shot "$LOG_DIR/$VM_ROW/ts-library.png"
    # A new start logic: tailscaled must start again, in the same mode.
    pkg_set mode userspace
    vm_ssh "cd /tmp; sh $TS_PKG/launch.sh stop >/dev/null 2>&1; sh $TS_PKG/launch.sh start >/dev/null 2>&1; true"
    pid1=$(vm_ssh 'pidof tailscaled')
    ts_set update_url "file:///mnt/us/test-repos/ts-u4/manifest.v2.json"
    ts_selfupdate_one "$TS_U4"
    pid2=$(vm_ssh 'pidof tailscaled')
    hcheck "start logic changed: $TS_U4 installed" ts_installed_is "$TS_U4"
    hcheck "start logic changed: tailscaled started again ($pid1 -> $pid2)" test -n "$pid2" -a "$pid1" != "$pid2"
    check "start logic changed: still userspace, state updated" "grep -qx userspace $TS_RUN/mode && grep -qx state=updated /mnt/us/kindle-tailscale/update/state && grep -q 'programs or start logic changed' $TS_RUN/kindle-tailscale.log"
    vm_ssh "cd /tmp; sh $TS_PKG/launch.sh ak-update dismiss >/dev/null 2>&1; lipc-set-prop com.lab126.appmgrd start app://com.lab126.booklet.home >/dev/null 2>&1; true"
    # Versions that fail: back to $TS_U4, tailscaled untouched.
    local i reason
    for i in 5 6; do
        eval "v=\$TS_U$i"
        [ $i = 5 ] && reason=install || reason=health
        pid1=$(vm_ssh 'pidof tailscaled')
        ts_set update_url "file:///mnt/us/test-repos/ts-u$i/manifest.v2.json"
        sums=$(ts_files_sum)
        ts_selfupdate_one "$v"
        pid2=$(vm_ssh 'pidof tailscaled')
        hcheck "$v ($reason fails): back to $TS_U4" ts_installed_is "$TS_U4"
        check "$v: state failed, reason $reason, back $TS_U4" "grep -qx state=failed /mnt/us/kindle-tailscale/update/state && grep -qx error=$reason /mnt/us/kindle-tailscale/update/state && grep -qx back=$TS_U4 /mnt/us/kindle-tailscale/update/state"
        hcheck "$v: the tile shows failed" tile_is kindle-tailscale kts- failed
        hcheck "$v: tailscaled kept its PID ($pid1 -> $pid2)" test -n "$pid2" -a "$pid1" = "$pid2"
        hcheck "$v: settings, autostart job and programs unchanged" test "$sums" = "$(ts_files_sum)"
        check "$v: library entry and app page are there" "test -f /mnt/us/documents/kts-app.sh && test -f /var/local/mesquite/kindle-tailscale/index.html"
        vm_screenshot "$LOG_DIR/$VM_ROW/ts-update-failed-$reason.png"
        vm_ssh "lipc-set-prop com.lab126.appmgrd start app://com.lab126.booklet.home >/dev/null 2>&1; true"
    done
    info "screenshots $VM_ROW/ts-update-*.png, ts-library.png"
    vm_ssh "cd /tmp; sh $TS_PKG/launch.sh stop >/dev/null 2>&1; true"
}

# ---------------------------------------------------------------- Headscale

# A real login without a Tailscale account: a throwaway Headscale in a
# rootless podman container on the host (tools/headscale/headscale.sh), made
# reachable in the guest by a reverse SSH tunnel. Optional (needs podman and
# the Headscale image from Docker Hub once).
hs_tool() { HS_NAME=$HS_TEST_NAME HS_PORT=$HS_TEST_PORT bash "$REPO/tools/headscale/headscale.sh" "$@"; }

# app_api ACTION[?QUERY]: GET /api/ACTION of the open app, as its page does;
# prints the HTTP code, the body is in /tmp/app.body of the guest.
app_api() {
    local sep='?'
    case $1 in *\?*) sep='&' ;; esac
    app_code "$(session_field port)" "/api/$1${sep}t=$(session_field token)"
}

# app_job ACTION: start a job of the app (Connect, Disconnect, Sign out) as
# its buttons do; 0 if the server took it (202 Accepted).
app_job() { [ "$(app_api "$1")" = 202 ]; }

# app_field NAME: a field of the last status JSON (/tmp/app.body).
app_field() {
    vm_ssh 'cat /tmp/app.body' | python3 -I -c 'import json, sys
v = json.load(sys.stdin).get(sys.argv[1])
print("" if v is None else str(v).lower() if isinstance(v, bool) else v)' "$1" 2>/dev/null
}

# app_wait SECONDS FIELD VALUE: poll /api/status until FIELD is VALUE.
app_wait() {
    local deadline=$(($(date +%s) + $1))
    while [ "$(date +%s)" -lt "$deadline" ]; do
        app_api status >/dev/null
        [ "$(app_field "$2")" = "$3" ] && return 0
        sleep 3
    done
    return 1
}

hs_free_port() {
    local p
    for p in $(seq 18100 18199); do
        [ -n "$(ss -Hltn "( sport = :$p )" 2>/dev/null)" ] || { echo "$p"; return 0; }
    done
    return 1
}

sc_ts_headscale() {
    ensure_installed
    HS_TEST_NAME=kts-test-$VM_NAME
    HS_TEST_PORT=$(hs_free_port) || { say "    FAIL  no free port 18100-18199"; SC_FAILS=$((SC_FAILS + 1)); return; }
    if ! hs_tool up >>"$SC_LOG" 2>&1; then
        say "    FAIL  Headscale did not start (log $SC_LOG)"
        SC_FAILS=$((SC_FAILS + 1))
        hs_tool down >>"$SC_LOG" 2>&1
        return
    fi
    info "$(hs_tool hs version 2>/dev/null | head -n 1) on 127.0.0.1:$HS_TEST_PORT, user demo"
    hcheck "reverse SSH tunnel into the guest" hs_tool tunnel "$VM_SSH_PORT"
    check "the guest reaches Headscale (127.0.0.1:$HS_TEST_PORT)" "curl -fsS -m 5 http://127.0.0.1:$HS_TEST_PORT/health"
    vm_ssh "cd /tmp; sh $TS_PKG/launch.sh stop >/dev/null 2>&1; true"
    ts_set extra_up_args "--login-server=http://127.0.0.1:$HS_TEST_PORT"
    pkg_set mode auto

    # TUN: the app's Connect (/api/start), the login link, approval, Running.
    vm_ssh "cd /tmp; sh $TS_PKG/launch.sh app >/dev/null 2>&1; true"
    hcheck "app: Connect (/api/start) accepted" app_job start
    local url ip
    app_wait 120 job_running false || true
    url=$(app_field login_url)
    info "login link: $url"
    hcheck "app shows the login link of Headscale" grep -q '^https://login\.tailscale\.com/register/' <<<"$url"
    hcheck "Headscale approves the login" hs_tool approve "$url"
    hcheck "state Running after the login (app status)" app_wait 90 state Running
    ip=$(app_field ip)
    info "tailnet address $ip, mode $(app_field mode)"
    hcheck "address from 100.64.0.0/10" grep -qE '^100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\.' <<<"$ip"
    hcheck "mode tun" test "$(app_field mode)" = tun
    check "tailscale0 has the address" "ip -4 addr show tailscale0 | grep -q 'inet $ip/'"
    hcheck "Headscale lists the node kindle online" python3 -I -c 'import json, sys
nodes = json.loads(sys.stdin.read() or "[]") or []
sys.exit(0 if any(n.get("given_name") == "kindle" and n.get("online") for n in nodes) else 1)' \
        <<<"$(hs_tool hs nodes list -o json 2>/dev/null)"

    # A second node in the same guest (userspace, its own socket, state and
    # port, a pre-auth key): both are in each other's netmap. A ping between
    # them does not work here: the DERP region of the test server points
    # nowhere and Headscale v0.29.8 sends the peers no endpoints of each
    # other (Addrs null), so WireGuard has no path. Peer traffic needs a
    # DERP server reachable through the tunnel (not done yet).
    local key peer=/tmp/kts-hs-peer
    key=$(hs_tool key 2>>"$SC_LOG")
    vm_ssh "rm -rf $peer; mkdir -p $peer; cd $peer
tsd=/var/local/kindle-tailscale-bin/tailscaled; [ -x \$tsd ] || tsd=/mnt/us/kindle-tailscale/bin/tailscaled
setsid \$tsd --tun=userspace-networking --socket=$peer/ts.sock --statedir=$peer --port=41642 </dev/null >$peer/tsd.log 2>&1 &
echo \$! >$peer/pid; sleep 5
$TS_BIN --socket=$peer/ts.sock up --login-server=http://127.0.0.1:$HS_TEST_PORT --auth-key=$key --hostname=kindle-peer --timeout=60s >$peer/up.log 2>&1; true"
    hcheck "second node kindle-peer is Running (pre-auth key)" vm_wait_guest 60 "$TS_BIN --socket=$peer/ts.sock status --json --peers=false | grep -q '\"BackendState\": *\"Running\"'"
    check "kindle has kindle-peer in its netmap" "$TS_BIN --socket=$TS_SOCK status --json | grep -q '\"HostName\": *\"kindle-peer\"'"
    check "kindle-peer has kindle in its netmap" "$TS_BIN --socket=$peer/ts.sock status --json | grep -q '\"HostName\": *\"kindle\"'"
    vm_ssh "kill \$(cat $peer/pid) 2>/dev/null; sleep 2; rm -rf $peer; true"

    # Userspace: Disconnect, the mode, Connect again: the node key stays,
    # no new login.
    hcheck "app: Disconnect (/api/stop) accepted" app_job stop
    app_wait 60 job_running false || true
    pkg_set mode userspace
    hcheck "app: Connect again" app_job start
    hcheck "Running again without a new login" app_wait 90 state Running
    hcheck "mode userspace" test "$(app_field mode)" = userspace
    check "proxy listens on 127.0.0.1:1055" 'netstat -ltn | grep -q "127.0.0.1:1055 "'
    check "no tailscale0 in userspace mode" '! ip link show tailscale0'

    # Clean up: sign out, the settings of before, Headscale removed.
    app_job logout || true
    app_wait 60 job_running false || true
    vm_ssh "cd /tmp; sh $TS_PKG/launch.sh stop >/dev/null 2>&1; lipc-set-prop com.lab126.appmgrd start app://com.lab126.booklet.home >/dev/null 2>&1; true"
    ts_set extra_up_args ""
    pkg_set mode auto
    hs_tool down >>"$SC_LOG" 2>&1
}

# ---------------------------------------------------------------- short link

# The short login link (lib.sh "short link") end to end: the app makes it
# on request, a browser on the host opens it through the Wi-Fi of the guest
# (a QEMU port forward to 10.0.2.15:8765; the caller is 10.0.2.2, in the
# guest's subnet), follows the 302 to Headscale's register page, Headscale
# registers the node, the app holds the login until the account is
# confirmed, then connects. Afterwards the link is dead, no firewall rule is
# left and nothing listens. The link is the fixed address
# http://10.0.2.15:8765/tslogin; other paths get 404. Also: End link, a
# killed controller, expiry,
# the app closing, and the states while Disconnect runs (no "Starting", no
# login link). Optional (needs podman, like ts_headscale).

# sl_wifi_up: the emulator's wifid finds no Internet behind the access point
# Kindle-QEMU and drops the connection and its address after a minute (see
# tools/headscale/README.md). The scenario stops wifid and associates wlan0
# by hand, as a Wi-Fi at home stays connected.
sl_wifi_up() {
    vm_ssh 'stop wifid >/dev/null 2>&1; sleep 2
wpa_cli -i wlan0 select_network 0 >/dev/null 2>&1
n=0; while [ $n -lt 20 ] && ! wpa_cli -i wlan0 status | grep -q wpa_state=COMPLETED; do sleep 1; n=$((n + 1)); done
ip addr flush dev wlan0; ip addr add 10.0.2.15/24 dev wlan0; ip link set wlan0 up
wpa_cli -i wlan0 status | grep -q wpa_state=COMPLETED'
}
sl_wifi_down() { vm_ssh 'ip addr flush dev wlan0; start wifid >/dev/null 2>&1; true'; }

sl_free_port() {
    local p
    for p in $(seq 18700 18799); do
        [ -n "$(ss -Hltn "( sport = :$p )" 2>/dev/null)" ] || { echo "$p"; return 0; }
    done
    return 1
}

# sl_curl PATH: GET of the short link from the host through the guest's
# Wi-Fi; prints "HTTP_CODE REDIRECT" (000: no answer, nothing listens).
# "Nothing listens" is probed with another path than /tslogin: QEMU's port
# forward can hand a request that got no answer to the next listener on
# the port, and a late /tslogin would use up the next link (seen: "used
# from 10.0.2.2" seconds after the next link was made).
sl_curl() { curl -s -o /dev/null -m 10 -w '%{http_code} %{redirect_url}' "http://127.0.0.1:$SL_HOST_PORT/$1"; }

# sl_clean: no firewall rule of the link, no listener, no controller state.
SL_CLEAN='! iptables -S INPUT | grep -q -- "--dport 876[5-8] " && ! netstat -ltn | grep -q ":876[5-8] " && [ ! -e /tmp/kindle-tailscale/shortlink/tcpsvd.pid ] && [ ! -e /tmp/kindle-tailscale/shortlink/ticket ]'

# sl_short FIELD: a field of "short" in the last status (/tmp/app.body).
sl_short() {
    vm_ssh 'cat /tmp/app.body' | python3 -I -c 'import json, sys
print(json.load(sys.stdin).get("short", {}).get(sys.argv[1], ""))' "$1" 2>/dev/null
}

# sl_make: the app's "Create link"; prints the path of the link (tslogin).
sl_make() {
    local l n=0
    app_api shortlink >/dev/null
    # The app server answers after at most 8 s; a busy emulator may need
    # longer, as the page then follows the status.
    while [ "$(sl_short state)" = starting ] && [ "$n" -lt 10 ]; do
        sleep 2; n=$((n + 1)); app_api status >/dev/null
    done
    [ "$(sl_short state)" = ready ] || return 1
    l=$(sl_short link)
    echo "${l##*/}"
}

sl_wait_clean() { vm_wait_guest "${1:-10}" "$SL_CLEAN"; }

# sl_login_url SECONDS: wait until the status has a login link; print it.
sl_login_url() {
    local deadline=$(($(date +%s) + $1)) u=""
    while [ "$(date +%s)" -lt "$deadline" ]; do
        app_api status >/dev/null
        u=$(app_field login_url)
        case $u in http*) break ;; esac
        sleep 3
    done
    echo "$u"
}

sc_ts_shortlink() {
    ensure_installed
    # SL_HS_NAME, SL_HS_PORT: an own Headscale instance (name and port)
    # when other runs use Headscale on this host at the same time.
    HS_TEST_NAME=${SL_HS_NAME:-kts-test-sl-$VM_NAME}
    HS_TEST_PORT=${SL_HS_PORT:-$(hs_free_port)} || { say "    FAIL  no free port 18100-18199"; SC_FAILS=$((SC_FAILS + 1)); return; }
    if ! HS_URL_STYLE=real hs_tool up >>"$SC_LOG" 2>&1; then
        say "    FAIL  Headscale did not start (log $SC_LOG)"
        SC_FAILS=$((SC_FAILS + 1))
        hs_tool down >>"$SC_LOG" 2>&1
        return
    fi
    hcheck "reverse SSH tunnel into the guest" hs_tool tunnel "$VM_SSH_PORT"
    vm_ssh "cd /tmp; sh $TS_PKG/launch.sh stop >/dev/null 2>&1; true"
    ts_set extra_up_args "--login-server=http://127.0.0.1:$HS_TEST_PORT"
    pkg_set mode auto
    SL_HOST_PORT=$(sl_free_port) || { say "    FAIL  no free port 18700-18799"; SC_FAILS=$((SC_FAILS + 1)); hs_tool down >>"$SC_LOG" 2>&1; return; }
    vm_qmp hmp "hostfwd_add wifi tcp:127.0.0.1:$SL_HOST_PORT-:8765" >>"$SC_LOG" 2>&1
    hcheck "Wi-Fi of the guest: wlan0 10.0.2.15/24, associated" sl_wifi_up
    info "the guest's 10.0.2.15:8765 is 127.0.0.1:$SL_HOST_PORT on the host (callers come from 10.0.2.2)"

    vm_ssh "cd /tmp; sh $TS_PKG/launch.sh app >/dev/null 2>&1; true"
    hcheck "app: Connect (/api/start) accepted" app_job start
    app_wait 120 job_running false || true
    local url slpath page
    url=$(sl_login_url 120)
    info "login link: $url"
    hcheck "the app shows the link of the own login server (Headscale, not login.tailscale.com)" grep -q "^http://127\.0\.0\.1:$HS_TEST_PORT/register/" <<<"$url"
    hcheck "status names its host as the target" test "$(app_field login_host)" = "127.0.0.1:$HS_TEST_PORT"

    # End link.
    slpath=$(sl_make)
    hcheck "Create link: ready, the fixed address http://10.0.2.15:8765/tslogin" test "$slpath" = tslogin
    hcheck "the link in the status" test "$(sl_short link)" = "http://10.0.2.15:8765/tslogin"
    check "firewall: one rule, own subnet, Wi-Fi address, port 8765" 'iptables -S INPUT | grep -c -- "--dport 8765 " | grep -qx 1 && iptables -S INPUT | grep -q -- "-A INPUT -s 10.0.2.0/24 -d 10.0.2.15/32 -i wlan0 -p tcp -m tcp --dport 8765 -j ACCEPT"'
    check "the listener is on 10.0.2.15:8765 only (not 0.0.0.0)" 'netstat -ltn | grep -q "10.0.2.15:8765 " && ! netstat -ltn | grep -q "0.0.0.0:8765 "'
    hcheck "another path from the host: 404" test "$(sl_curl zzzzz)" = "404 "
    hcheck "the root path: 404" test "$(sl_curl "")" = "404 "
    local k
    for k in 1 2 3 4 5 6 7 8 9 10 11 12; do sl_curl "wrong$k" >/dev/null; done
    hcheck "12 other paths: the link stays ready (no wrong-code counter)" test "$(vm_ssh 'cat /tmp/kindle-tailscale/shortlink/state')" = ready
    app_api shortlink-close >/dev/null
    hcheck "End link: state closed" test "$(sl_short state)" = closed
    hcheck "End link: rule, listener and ticket gone" sl_wait_clean 10
    hcheck "End link: nothing answers on the port any more" test "$(sl_curl probe | cut -d' ' -f1)" = 000

    # A controller killed with SIGKILL: the next status cleans up.
    slpath=$(sl_make)
    hcheck "killed controller: a link first (ready, /tslogin)" test "$slpath" = tslogin
    [ "$slpath" = tslogin ] || info "short link: state $(sl_short state), reason $(sl_short reason); $(vm_ssh 'grep shortlink /tmp/kindle-tailscale/kindle-tailscale.log | tail -n 4 | tr "\n" ";"')"
    vm_ssh 'kill -9 $(cat /tmp/kindle-tailscale/shortlink/pid)'
    # The open page asks for the status every 2.5 s: it may clean up first.
    app_api status >/dev/null
    hcheck "killed controller: the next status removes rule and listener" sl_wait_clean 10
    check "killed controller: the log says who cleaned up" 'grep -q "shortlink: the controller is gone; cleaning up" /tmp/kindle-tailscale/kindle-tailscale.log'
    hcheck "killed controller: nothing answers on the port any more" test "$(sl_curl probe | cut -d' ' -f1)" = 000

    # Expiry (6 s instead of 300 s).
    vm_ssh "cd /tmp; KTS_SL_TTL=6 setsid sh $TS_PKG/launch.sh shortlink-serve </dev/null >/dev/null 2>&1 &"
    vm_wait_guest 20 'grep -qx ready /tmp/kindle-tailscale/shortlink/state' || true
    slpath=tslogin
    hcheck "expiry: the link answers while it is valid (another path 404)" test "$(sl_curl zzzzz)" = "404 "
    hcheck "expiry: after 6 s state expired" vm_wait_guest 20 'grep -qx expired /tmp/kindle-tailscale/shortlink/state'
    hcheck "expiry: rule and listener gone" sl_wait_clean 10
    hcheck "expiry: nothing answers on the port any more" test "$(sl_curl probe | cut -d' ' -f1)" = 000

    # The app leaves the screen: its server ends, the link with it.
    slpath=$(sl_make)
    hcheck "app closed: the app made a link first (ready, /tslogin)" test "$slpath" = tslogin
    [ "$slpath" = tslogin ] || info "short link: state $(sl_short state), reason $(sl_short reason); $(vm_ssh 'grep shortlink /tmp/kindle-tailscale/kindle-tailscale.log | tail -n 4 | tr "\n" ";"')"
    vm_ssh "lipc-set-prop com.lab126.appmgrd start app://com.lab126.booklet.home >/dev/null 2>&1; true"
    hcheck "app closed: state app" vm_wait_guest 40 'grep -qx app /tmp/kindle-tailscale/shortlink/state'
    [ "$(vm_ssh 'cat /tmp/kindle-tailscale/shortlink/state')" = app ] || info "app closed: state $(vm_ssh 'cat /tmp/kindle-tailscale/shortlink/state'); $(vm_ssh 'grep -E "shortlink|app:" /tmp/kindle-tailscale/kindle-tailscale.log | tail -n 6 | tr "\n" ";"')"
    hcheck "app closed: rule and listener gone" sl_wait_clean 10
    vm_ssh "cd /tmp; sh $TS_PKG/launch.sh app >/dev/null 2>&1; true"
    app_wait 30 state NeedsLogin || true

    # The use: a browser on the host opens the link and lands on the login
    # page of Headscale.
    slpath=$(sl_make)
    info "short link http://10.0.2.15:8765/$slpath (host: 127.0.0.1:$SL_HOST_PORT)"
    page=$(mktemp)
    local got
    got=$(curl -s -L -m 20 -o "$page" -w '%{num_redirects} %{http_code} %{url_effective}' "http://127.0.0.1:$SL_HOST_PORT/$(tr a-z A-Z <<<"$slpath")")
    info "browser: $got"
    hcheck "/TSLOGIN (in capitals): one 302, straight to the login link" test "$got" = "1 200 $url"
    hcheck "the browser shows Headscale's registration of this node" grep -q "${url##*/}" "$page"
    rm -f "$page"
    hcheck "used: /tslogin at once again: no redirect (410, or no answer)" grep -qE '^(410|000) $' <<<"$(sl_curl "$slpath")"
    hcheck "used: rule and listener gone" sl_wait_clean 10
    hcheck "used: nothing answers on the port any more" test "$(sl_curl probe | cut -d' ' -f1)" = 000
    app_api status >/dev/null
    hcheck "used: state used, the login waits for a confirmation" test "$(sl_short state) $(app_field confirm)" = "used pending"
    check "used: tailscaled refuses incoming connections (ShieldsUp)" "$TS_BIN --socket=$TS_SOCK debug prefs | grep -q '\"ShieldsUp\": true'"

    hcheck "Headscale registers the node (user demo)" hs_tool approve "$url"
    hcheck "after the login the Kindle disconnects and asks (confirm ask)" app_wait 60 confirm ask
    hcheck "the account shown is demo" test "$(app_field confirm_login)" = demo
    hcheck "tailscaled is not connected while it asks (Stopped)" test "$(ts_state)" = Stopped
    check "no tailnet DNS while it asks" '! grep -q "^nameserver 100.100.100.100" /var/run/resolv.conf'
    hcheck "Yes, connect (login-confirm v=yes) accepted" app_job "login-confirm?v=yes"
    hcheck "Connected after Yes" app_wait 90 state Running
    check "Yes: incoming connections allowed again, the confirmation gone" "$TS_BIN --socket=$TS_SOCK debug prefs | grep -q '\"ShieldsUp\": false' && [ ! -e /var/local/tailscale/login-confirm ]"
    hcheck "after the login: the link is dead (nothing answers)" test "$(sl_curl probe | cut -d' ' -f1)" = 000
    check "after the login: no firewall rule of the link, nothing listens on 8765" "$SL_CLEAN && ! netstat -ltn | grep -q '10.0.2.15:'"

    # Disconnect: the states the page gets while it runs. Finger test of
    # 2026-12-14: "Starting" and the QR code of the last login for a moment
    # ("tailscaled -cleanup" of launch.sh stop counted as the daemon).
    local p t
    p=$(session_field port)
    t=$(session_field token)
    vm_ssh "rm -f /tmp/sl-states; (i=0; while [ \$i -lt 40 ]; do curl -s -m 5 'http://127.0.0.1:$p/api/status?t=$t' | sed -n 's/.*\"state\":\"\\([A-Za-z]*\\)\",\"ip\".*\"login_url\":\"\\([^\"]*\\)\".*/\\1 url=\\2/p' >>/tmp/sl-states; echo >>/tmp/sl-states; i=\$((i + 1)); done) </dev/null >/dev/null 2>&1 &"
    sleep 2
    hcheck "app: Disconnect (/api/stop) accepted" app_job stop
    app_wait 60 job_running false || true
    vm_wait_guest 120 '[ "$(grep -c . /tmp/sl-states)" -ge 30 ]' || true
    info "states while disconnecting: $(vm_ssh 'grep . /tmp/sl-states | uniq -c | tr -s " " | tr "\n" ";"')"
    check "Disconnect: never Starting, never a login link" '! grep -q "^Starting" /tmp/sl-states && ! grep -q "url=." /tmp/sl-states && grep -q "^Stopped" /tmp/sl-states'
    info "Disconnect: \"Stopping\" seen $(vm_ssh 'grep -c "^Stopping" /tmp/sl-states') times (sampled every 2-3 s; the stop may be faster)"

    # "No, sign out": a login through the short link into an account that
    # is not the user's ends in a sign-out; the Kindle was never connected.
    vm_ssh "cd /tmp; sh $TS_PKG/launch.sh logout >/dev/null 2>&1; true"
    hs_tool hs nodes list -o json 2>/dev/null | python3 -I -c 'import json, sys
for n in json.load(sys.stdin) or []: print(n["id"])' | while read -r id; do hs_tool delete-node "$id" >>"$SC_LOG" 2>&1; done
    hs_tool user other >>"$SC_LOG" 2>&1
    hcheck "app: Connect again" app_job start
    app_wait 120 job_running false || true
    url=$(sl_login_url 120)
    slpath=$(sl_make)
    hcheck "second link: /tslogin answers one 302 to the new login link" test "$(curl -s -o /dev/null -m 10 -w '%{http_code} %{redirect_url}' "http://127.0.0.1:$SL_HOST_PORT/$slpath")" = "302 $url"
    hcheck "someone else registers the node (user other)" hs_tool approve "$url" other
    hcheck "the Kindle asks, account other" app_wait 60 confirm_login other
    hcheck "No, sign out (login-confirm v=no) accepted" app_job "login-confirm?v=no"
    hcheck "No: signed out (NeedsLogin), the confirmation gone" app_wait 60 state NeedsLogin
    check "No: no confirmation left, tailscaled was not connected after the hold" '[ ! -e /var/local/tailscale/login-confirm ] && grep -q "user did not confirm the account other" /tmp/kindle-tailscale/kindle-tailscale.log'

    # Clean up: sign out, the settings of before, Headscale removed.
    vm_ssh "cd /tmp; sh $TS_PKG/launch.sh logout >/dev/null 2>&1; sh $TS_PKG/launch.sh stop >/dev/null 2>&1; rm -f /tmp/sl-states; lipc-set-prop com.lab126.appmgrd start app://com.lab126.booklet.home >/dev/null 2>&1; true"
    ts_set extra_up_args ""
    sl_wifi_down
    vm_qmp hmp "hostfwd_remove wifi tcp:127.0.0.1:$SL_HOST_PORT" >>"$SC_LOG" 2>&1
    hs_tool down >>"$SC_LOG" 2>&1
}

# ---------------------------------------------------------------- module download

# KTS_KMOD_SOURCE: where ts_kmod takes the module index from. A folder on
# the host, or the https:// folder of a published release, for example
#   KTS_KMOD_SOURCE=https://github.com/rorar/kindle-tailscale/releases/download/v0.11.0
# Default: dist/kmod of this checkout if it has an index (written by
# tools/kmod/make-index.sh -o dist/kmod package/kmod kmod), else the release
# of the package version, the folder the app itself reads (the nightly
# checkout has no dist/).
# The host downloads kmod-index.json and every asset it names (the guest has
# no Internet); the guest reads the copy with kmod_url=file:///..., the same
# path as a list on USB storage. The app checks size and SHA-256 itself.
KMOD_GUEST_DIR=/mnt/us/kts-kmod-index
kmod_source() {
    if [ -n "${KTS_KMOD_SOURCE:-}" ]; then echo "$KTS_KMOD_SOURCE"
    elif [ -f "$REPO/dist/kmod/kmod-index.json" ]; then echo "$REPO/dist/kmod"
    else echo "https://github.com/rorar/kindle-tailscale/releases/download/v$TS_VER"
    fi
}

# kmod_stage DIR: the index and its assets into DIR on the host.
kmod_stage() {
    local dir=$1 a src
    src=$(kmod_source)
    rm -rf "$dir"
    mkdir -p "$dir"
    case "$src" in
        https://*)
            curl -fsSL --proto '=https' -o "$dir/kmod-index.json" "$src/kmod-index.json" || return 1 ;;
        *)
            cp "$src/kmod-index.json" "$dir/" || return 1 ;;
    esac
    for a in $(sed -n 's/^ *"asset": *"\(tun-[A-Za-z0-9._+-]*\.ko\)",*$/\1/p' "$dir/kmod-index.json" | sort -u); do
        case "$src" in
            https://*) curl -fsSL --proto '=https' -o "$dir/$a" "$src/$a" || return 1 ;;
            *) cp "$src/$a" "$dir/" || return 1 ;;
        esac
    done
}

# kmod_login_url SECONDS: the login link the app shows, once there is one.
kmod_login_url() {
    local deadline=$(($(date +%s) + $1)) u=""
    while [ -z "$u" ] && [ "$(date +%s)" -lt "$deadline" ]; do
        app_api status >/dev/null
        u=$(app_field login_url)
        [ -n "$u" ] || sleep 3
    done
    echo "$u"
}

# kmod_fetch_job: start the app's kmod-fetch job, again while the server is
# busy (409), for up to 2 minutes.
kmod_fetch_job() {
    local i
    for i in 1 2 3 4 5 6 7 8; do
        app_job kmod-fetch && return 0
        sleep 15
    done
    return 1
}

# kmod_peer_up DIR KEY: log the second node in (again, with a new key, if
# the first "tailscale up" did not reach Running).
kmod_peer_up() {
    vm_ssh "$TS_BIN --socket=$1/ts.sock up --login-server=http://127.0.0.1:$HS_TEST_PORT --auth-key=$2 --hostname=kindle-peer --timeout=90s >>$1/up.log 2>&1; true"
    vm_wait_guest 60 "$TS_BIN --socket=$1/ts.sock status --json --peers=false | grep -q '\"BackendState\": *\"Running\"'"
}

# A Kindle without TUN in the kernel and without a module in the package
# that fits: the app's "Look for a module" (/api/kmod-fetch, shown with
# tun_reason no_match) loads the module index, stores the module, starts
# again in TUN mode; then a real login at a throwaway Headscale and traffic
# over tailscale0 to a second node (ping and HTTP), relayed by the DERP
# server of Headscale through the reverse SSH tunnel (tailscaled with
# TS_DEBUG_USE_DERP_HTTP=1: Headscale's DERP has no TLS here). Optional
# (needs podman); KTS_KMOD_SOURCE chooses the index.
sc_ts_kmod() {
    ensure_installed
    local stage=$WORK/kmod-stage f n level st url ip pip key peer=/tmp/kts-kmod-peer token
    if ! kmod_stage "$stage" >>"$SC_LOG" 2>&1; then
        say "    FAIL  module index from $(kmod_source) not available (log $SC_LOG)"
        SC_FAILS=$((SC_FAILS + 1))
        return
    fi
    n=$(grep -c '"proc_version_sha256"' "$stage/kmod-index.json")
    info "module index: $(kmod_source) ($n entries)"
    fact kmod_source "$(kmod_source)"
    vm_ssh "rm -rf $KMOD_GUEST_DIR; mkdir -p $KMOD_GUEST_DIR"
    for f in "$stage"/*; do vm_put "$f" "$KMOD_GUEST_DIR/$(basename "$f")"; done
    # no module from earlier runs, none loaded
    vm_ssh "cd /tmp; sh $TS_PKG/launch.sh stop >/dev/null 2>&1; rmmod tun 2>/dev/null; rm -rf /var/local/kindle-tailscale/kmod; true"
    level=$(guest_kernel_level)
    fact kernel_level "$level"
    [ "$level" = old ] && vm_ssh "cd /tmp; sh $TS_PKG/launch.sh allow-old-kernel >/dev/null 2>&1; true"
    fact netfilter "$(vm_ssh 'test -e /proc/net/ip_tables_names && echo yes || echo no')"

    HS_TEST_NAME=kts-kmod-$VM_NAME
    HS_TEST_PORT=$(hs_free_port) || { say "    FAIL  no free port 18100-18199"; SC_FAILS=$((SC_FAILS + 1)); return; }
    if ! hs_tool up >>"$SC_LOG" 2>&1; then
        say "    FAIL  Headscale did not start (log $SC_LOG)"
        SC_FAILS=$((SC_FAILS + 1))
        hs_tool down >>"$SC_LOG" 2>&1
        return
    fi
    hcheck "reverse SSH tunnel into the guest" hs_tool tunnel "$VM_SSH_PORT"
    ts_set kmod_url "file://$KMOD_GUEST_DIR"
    ts_set extra_up_args "--login-server=http://127.0.0.1:$HS_TEST_PORT"
    pkg_set mode auto
    pkg_set tun_module auto

    # The app, with the DERP variable for every tailscaled it starts.
    vm_ssh "cd /tmp; TS_DEBUG_USE_DERP_HTTP=1 sh $TS_PKG/launch.sh app >/dev/null 2>&1; true"
    hcheck "app: Connect (/api/start) accepted" app_job start
    app_wait 120 job_running false || true
    app_api status >/dev/null
    st=$(app_field tun_reason)
    info "before the download: tun_reason $st, mode $(app_field mode)"
    fact tun_reason_before "$st"
    case "$st" in
        no_match)
            hcheck "mode userspace before the download (no module fits)" test "$(app_field mode)" = userspace
            # Connect may still run on a slow host: the server answers 409
            # until its job ended.
            app_wait 300 job_running false || true
            hcheck "app: Look for a module (/api/kmod-fetch) accepted" kmod_fetch_job
            app_wait 180 job_running false || true
            app_api status >/dev/null
            info "kmod-fetch: $(app_field job_output | tr '\n' ' ')"
            check "module stored in /var/local/kindle-tailscale/kmod with this /proc/version" "for d in /var/local/kindle-tailscale/kmod/*/; do test -f \$d/tun.ko && cmp -s \$d/proc_version /proc/version && exit 0; done; exit 1"
            fact kmod_stored "$(vm_ssh 'ls /var/local/kindle-tailscale/kmod 2>/dev/null | grep -v "^kernel$" | tr "\n" " "')"
            fact kmod_how "$(vm_ssh "grep -o 'kmod: stored .*' $TS_RUN/kindle-tailscale.log | tail -1")" ;;
        ok|compatible|builtin)
            info "TUN without a download ($st): the download path is not needed here" ;;
        *)
            say "    FAIL  unexpected tun_reason before the download: $st"
            SC_FAILS=$((SC_FAILS + 1)) ;;
    esac
    app_wait 60 job_running false || true
    vm_wait_guest 60 "test -s $TS_RUN/mode" || true
    app_api status >/dev/null
    st=$(app_field tun_reason)
    fact tun_reason_after "$st"
    fact insmod "$(vm_ssh "grep '^tun ' /proc/modules | cut -d' ' -f1-3")"
    hcheck "tun_reason ok, compatible or builtin after the download (got '$st')" grep -qxE 'ok|compatible|builtin' <<<"$st"
    check "tun in /proc/misc and /dev/net/tun opens" 'grep -qw tun /proc/misc && test -c /dev/net/tun && exec 3<>/dev/net/tun'
    check "tailscaled runs in TUN mode" "grep -qx tun $TS_RUN/mode && pidof tailscaled"

    # Login at Headscale, in TUN mode: the login link of the app (after the
    # restart of kmod-fetch, else after one more Connect).
    url=$(kmod_login_url 60)
    if [ -z "$url" ]; then
        app_job start || true
        app_wait 120 job_running false || true
        url=$(kmod_login_url 60)
    fi
    info "login link: $url"
    hcheck "Headscale approves the login" hs_tool approve "$url"
    hcheck "state Running after the login (app status)" app_wait 120 state Running
    ip=$(app_field ip)
    info "tailnet address $ip, mode $(app_field mode)"
    fact tun_login "${ip:-none}"
    hcheck "address from 100.64.0.0/10" grep -qE '^100\.(6[4-9]|[7-9][0-9]|1[01][0-9]|12[0-7])\.' <<<"$ip"
    hcheck "mode tun" test "$(app_field mode)" = tun
    check "tailscale0 has the address" "ip -4 addr show tailscale0 | grep -q 'inet $ip/'"

    # A second node in the guest (userspace, pre-auth key) that answers HTTP
    # on its tailnet address ("tailscale serve" with a text; the firmware's
    # busybox has no httpd). Kindle -> tailscale0 -> DERP on the host -> peer.
    key=$(hs_tool key 2>>"$SC_LOG")
    token=kmod-$RANDOM$RANDOM
    vm_ssh "rm -rf $peer; mkdir -p $peer; cd $peer
tsd=/var/local/kindle-tailscale-bin/tailscaled; [ -x \$tsd ] || tsd=/mnt/us/kindle-tailscale/bin/tailscaled
TS_DEBUG_USE_DERP_HTTP=1 setsid \$tsd --tun=userspace-networking --socket=$peer/ts.sock --statedir=$peer --port=41642 </dev/null >$peer/tsd.log 2>&1 &
echo \$! >$peer/pid; sleep 10; true"
    kmod_peer_up "$peer" "$key" || kmod_peer_up "$peer" "$(hs_tool key 2>>"$SC_LOG")"
    hcheck "second node kindle-peer is Running" vm_wait_guest 60 "$TS_BIN --socket=$peer/ts.sock status --json --peers=false | grep -q '\"BackendState\": *\"Running\"'"
    vm_ssh "$TS_BIN --socket=$peer/ts.sock serve --bg --http=18299 text:$token >$peer/serve.log 2>&1; true"
    g "cat $peer/serve.log; $TS_BIN --socket=$peer/ts.sock serve status"
    pip=$(vm_ssh "$TS_BIN --socket=$peer/ts.sock ip -4" 2>/dev/null | head -n 1)
    info "kindle-peer $pip"
    hcheck "kindle reaches the DERP server of Headscale" vm_wait_guest 60 "$TS_BIN --socket=$TS_SOCK netcheck 2>&1 | grep -q 'Nearest DERP'"
    g "$TS_BIN --socket=$TS_SOCK ping -c 5 --until-direct=false $pip; ping -c 3 -W 5 $pip"
    check "tailscale ping kindle-peer (over DERP)" "$TS_BIN --socket=$TS_SOCK ping -c 5 --until-direct=false $pip | grep -q 'pong from kindle-peer'"
    # A relayed path can drop the first packet while DERP sets up; replies
    # are what counts, the loss is recorded (fact tun_ping).
    check "ICMP ping over tailscale0 to kindle-peer (replies)" "ping -c 5 -W 5 $pip | grep -qE ' [1-5] packets received'"
    # "tailscale serve" answers by host name (Host header), reached by address
    check "HTTP over tailscale0: kindle-peer answers with the token" "curl -fsS -m 30 -H 'Host: kindle-peer:18299' http://$pip:18299/ | grep -qx $token"
    fact tun_ping "$(vm_ssh "ping -c 5 -W 5 $pip | grep -o '[0-9]*% packet loss'")"
    fact tun_http "$(vm_ssh "curl -fsS -m 30 -H 'Host: kindle-peer:18299' http://$pip:18299/ 2>/dev/null | grep -qx $token && echo ok || echo failed")"
    vm_ssh "kill \$(cat $peer/pid) 2>/dev/null; sleep 2; rm -rf $peer; true"

    # Clean up: sign out, the settings of before, Headscale removed.
    app_job logout || true
    app_wait 60 job_running false || true
    vm_ssh "cd /tmp; sh $TS_PKG/launch.sh stop >/dev/null 2>&1; lipc-set-prop com.lab126.appmgrd start app://com.lab126.booklet.home >/dev/null 2>&1; rm -rf $KMOD_GUEST_DIR; true"
    ts_set extra_up_args ""
    ts_set kmod_url ""
    hs_tool down >>"$SC_LOG" 2>&1
}

sc_ts_uninstall() {
    vm_ssh "cd /tmp; test -f $TS_PKG/launch.sh && sh $TS_PKG/launch.sh autostart-on >/dev/null 2>&1; mkdir -p /var/local/tailscale; true"
    g "cd /tmp; $KPM -y uninstall kindle-tailscale 2>&1 | tail -4"
    check "package folder gone" "! test -e $TS_PKG"
    check "tailscaled stopped" '! pidof tailscaled'
    check "programs gone" '! test -e /mnt/us/kindle-tailscale/bin'
    check "autostart job gone" '! test -e /etc/upstart/kindle-tailscale.conf'
    check "app unregistered" "test -z \"\$(sqlite3 /var/local/appreg.db \"select * from properties where handlerId='$TS_WAF'\")\""
    check "app page gone" '! test -e /var/local/mesquite/kindle-tailscale'
    check "scriptlets gone" '! ls /mnt/us/documents/kts-*.sh'
    check "node state folder kept" 'test -d /var/local/tailscale'
    check "settings kept" 'test -f /mnt/us/kindle-tailscale/settings.txt'
    check "root file system read-only" 'grep " / " /proc/mounts | grep -q " ro,"'
}

# Kernel below 3.2 (Go's minimum). Linux 3.0 and 3.1 are experimental:
# launch.sh start refuses until the user allowed it once
# ("launch.sh allow-old-kernel"); after that Tailscale starts in userspace
# mode and reaches NeedsLogin (no login in the emulator). Older kernels stay
# refused, also after allow-old-kernel.
sc_ts_oldkernel() {
    ensure_installed
    local level st
    level=$(guest_kernel_level)
    fact kernel_level "$level"
    vm_ssh "sh $TS_PKG/launch.sh stop >/dev/null 2>&1; true"
    g "cd /tmp; sh $TS_PKG/launch.sh start; echo exit=\$?"
    case "$level" in
        old)
            check "launch.sh start refuses before the user allowed it" "grep -q 'Experimental: this Kindle has Linux' /tmp/g.out && grep -q allow-old-kernel /tmp/g.out && ! grep -qx exit=0 /tmp/g.out && ! pidof tailscaled"
            check "the message says Linux \$(uname -r | cut -d. -f1,2) (no {1} left)" "grep -q \"Linux \$(uname -r | cut -d. -f1,2)\\.\" /tmp/g.out && ! grep -q '{1}' /tmp/g.out"
            g "cd /tmp; sh $TS_PKG/launch.sh allow-old-kernel; echo exit=\$?"
            check "launch.sh allow-old-kernel sets old_kernel=allow" "grep -qx exit=0 /tmp/g.out && grep -q Allowed /tmp/g.out && grep -qx old_kernel=allow /mnt/us/kindle-tailscale/settings.txt"
            pkg_set mode userspace
            g "cd /tmp; sh $TS_PKG/launch.sh start; echo exit=\$?; tail -5 $TS_RUN/kindle-tailscale.log"
            check "after allowing: tailscaled runs" 'pidof tailscaled'
            check "mode file says userspace" "grep -qx userspace $TS_RUN/mode"
            check "HTTP/SOCKS proxy listens on 127.0.0.1:1055" 'netstat -ltn | grep -q "127.0.0.1:1055 "'
            vm_wait_guest 60 "$TS_BIN --socket=$TS_SOCK status --json --peers=false 2>/dev/null | grep -q '\"BackendState\": *\"NeedsLogin\"'" || true
            st=$(ts_state)
            fact old_kernel_backend_state "${st:-none}"
            hcheck "after allowing: backend reports NeedsLogin without auth (got '$st')" test "$st" = NeedsLogin
            check "the log notes the experimental kernel" "grep -q 'experimental, allowed by the user' $TS_RUN/kindle-tailscale.log"
            g "cd /tmp; sh $TS_PKG/launch.sh stop 2>&1"
            check "stop ends tailscaled" '! pidof tailscaled'
            ;;
        too_old)
            check "launch.sh start refuses: needs at least 3.2" "grep -q 'needs at least 3.2' /tmp/g.out && ! pidof tailscaled"
            check "the message names the kernel (no {1} left)" "grep -q \"\$(uname -r)\" /tmp/g.out && ! grep -q '{1}' /tmp/g.out"
            vm_ssh "cd /tmp; sh $TS_PKG/launch.sh allow-old-kernel >/dev/null 2>&1; sh $TS_PKG/launch.sh start >/dev/null 2>&1; true"
            check "still refused after allow-old-kernel" '! pidof tailscaled'
            ;;
        *)
            info "kernel $(vm_ssh 'uname -r') is 3.2 or newer: nothing to test here"
            ;;
    esac
}

# ---------------------------------------------------------------- main

usage() { sed -n '2,24p' "$0"; }

# optional_ready MACHINE SCENARIOS...: the scenarios without the optional
# ones whose host tools are missing; each of those gets a SKIP line.
optional_ready() {
    local m=$1 s out=""
    shift
    for s in "$@"; do
        if { [ "$s" = ts_headscale ] || [ "$s" = ts_kmod ] || [ "$s" = ts_shortlink ]; } && ! command -v podman >/dev/null 2>&1; then
            printf '%-12s %-14s SKIP (needs podman for tools/headscale/headscale.sh)\n' "$m" "$s" | tee -a "$SUMMARY" >&2
            continue
        fi
        out="$out $s"
    done
    echo "$out"
}

main() {
    local machines="" scenarios="" s m optional=0
    while [ $# -gt 0 ]; do
        case "$1" in
            -m|--machine) machines="$machines $2"; shift 2 ;;
            --set) scenarios="$scenarios $(set_scenarios "$2")" || { echo "unknown set: $2" >&2; exit 2; }; shift 2 ;;
            --with-optional) optional=1; shift ;;
            --list)
                echo "scenarios: $ALL ts_oldkernel"
                echo "optional: $OPTIONAL"
                fw_rows | awk -F'\t' '{printf "%-22s tun=%-8s kernel=%-3s set=%s\n", $1, $8, $9, $10}'
                exit 0 ;;
            -h|--help) usage; exit 0 ;;
            -*) usage >&2; exit 2 ;;
            *) scenarios="$scenarios $1"; shift ;;
        esac
    done
    for s in $scenarios; do
        declare -F "sc_$s" >/dev/null || { echo "unknown scenario: $s" >&2; exit 2; }
    done
    [ -n "$machines" ] || { [ -n "$scenarios" ] && machines=pw4-5.18.1-jb260 || machines=$DEFAULT_MACHINES; }
    for m in $machines; do
        [ -n "$(fw_row "$m")" ] || { echo "unknown instance: $m" >&2; exit 2; }
    done
    mkdir -p "$LOG_DIR"
    FAILED=0
    T_START=$(date +%s)
    say "log: $LOG_DIR"
    prepare_packages || { echo "package preparation failed" >&2; exit 1; }
    : >"$SUMMARY"
    trap vm_stop EXIT
    local first=1 list
    for m in $machines; do
        machine_facts "$m"
        list=${scenarios:-$MACHINE_SCENARIOS}
        [ "$optional" = 1 ] && [ "$first" = 1 ] && list="$list $OPTIONAL"
        first=0
        list=$(optional_ready "$m" $list)
        # shellcheck disable=SC2086
        run_machine "$m" $list
    done
    trap - EXIT
    say "total $(($(date +%s) - T_START))s"
    cat "$SUMMARY"
    [ "$FAILED" -eq 0 ]
}

main "$@"
exit $?
