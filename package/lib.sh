# shellcheck shell=sh disable=SC2034
# (SC2034: the path variables are used by the scripts that source this file.)
# lib.sh - shared functions for kindle-tailscale.
#
# Sourced by install.sh, uninstall.sh and launch.sh. POSIX sh only, so the
# scripts run on every busybox ash that KPM supports.
#
# All absolute paths start with ${KT_ROOT}. KT_ROOT is empty on the Kindle;
# the tests set it to a temporary directory.

KT_ROOT=${KT_ROOT:-}

# ---------------------------------------------------------------- app kit
#
# The shared part of the app (system tool hook, texts, settings, JSON, WAF
# page, app session, autostart, quick actions) is the app kit in appkit/,
# copied unchanged from kindle-devkit (tools/sync-appkit.sh). This file sets
# the kit's AK_* names and adds everything that is Tailscale.

AK_APP=kindle-tailscale
AK_WAF_ID=io.github.rorar.kindletailscale
PKG_DIR=${PKG_DIR:-$KT_ROOT/mnt/us/kmc/kpm/packages/$AK_APP}

# Defaults of all settings. settings.default in the package uses the same
# values, except taildrop_dir: installs before 0.8.0 have
# /mnt/us/documents in their settings.txt and keep it.
AK_DEFAULTS="hostname=kindle mode=auto tun_dns=on proxy=127.0.0.1:1055 ssh=off taildrop_dir=/mnt/us/taildrop taildrop_note=show kmod_url= tun_module=auto old_kernel=ask no_logs=off lang=auto quick_actions=off auto_update=weekly onboarding=new expiry_note=show extra_up_args="

# The quick actions: one scriptlet each, package/scriptlets/kts-<name>.sh.
AK_QUICK_ACTIONS="start stop status taildrop update autostart-on autostart-off"

# The middle comment lines of the autostart job. With these lines the kit
# writes byte for byte the job of kindle-tailscale 0.7 and earlier, so
# existing jobs stay valid (tests/fixtures/kts-autostart.conf).
AK_AUTOSTART_NOTE='# Written by the scriptlet "Tailscale Autostart on". Remove it with
# "Tailscale Autostart off". Emergency stop: create the file'

# Updates of the app (app kit 3): the KPM repository of the releases, and
# the prefix of the library entries (the update badge goes on kts-app.sh).
AK_UPDATE_URL=${AK_UPDATE_URL:-https://github.com/rorar/kindle-tailscale/releases/latest/download/manifest.v2.json}
AK_SCRIPTLET_PREFIX=kts-

# shellcheck source=package/appkit/appkit.sh
. "$PKG_DIR/appkit/appkit.sh"

PKG_ID=$AK_APP
DATA_DIR=$AK_DATA_DIR
RUN_DIR=$AK_RUN_DIR
LOG_DIR=$AK_RUN_DIR
SETTINGS_FILE=$AK_SETTINGS_FILE
UPSTART_JOB=$AK_UPSTART_JOB
KILL_SWITCH=$AK_NO_AUTOSTART
WAF_ID=$AK_WAF_ID
BIN_DIR=$DATA_DIR/bin
USB_KEY_FILE=$DATA_DIR/auth.key
LOGIN_URL_FILE=$DATA_DIR/login-url.txt
STATE_DIR=$KT_ROOT/var/local/tailscale
STATE_KEY_FILE=$STATE_DIR/auth.key
SOCKET=$KT_ROOT/var/run/tailscale/tailscaled.sock

# The Taildrop folder of installs before 0.8.0, and the one of new installs.
TAILDROP_OLD_DIR=/mnt/us/documents
TAILDROP_NEW_DIR=/mnt/us/taildrop

TS=$BIN_DIR/tailscale
TSD=$BIN_DIR/tailscaled

# ts runs the tailscale command line tool against our tailscaled.
ts() {
    "$TS" --socket="$SOCKET" "$@"
}


PKGS_URL=${KTS_PKGS_URL:-https://pkgs.tailscale.com/stable}
MIN_KERNEL_MAJOR=3
MIN_KERNEL_MINOR=2
MIN_FREE_KB=174080 # 170 MB for archive, staging copy and .bak files

# ---------------------------------------------------------------- settings

# app_valid_setting NAME VALUE returns 0 if VALUE is safe and allowed for
# NAME. The kit checks lang and quick_actions itself and calls this hook
# for the other names in AK_DEFAULTS.
app_valid_setting() {
    case "$1" in
        hostname)
            case "$2" in
                ""|-*|*-|*[!A-Za-z0-9-]*) return 1 ;;
            esac
            [ "${#2}" -le 63 ] || return 1 ;;
        mode)
            case "$2" in auto|userspace|tun) ;; *) return 1 ;; esac ;;
        tun_dns|ssh|no_logs)
            case "$2" in on|off) ;; *) return 1 ;; esac ;;
        proxy)
            case "$2" in
                127.0.0.1:*|localhost:*) ;;
                *) return 1 ;;
            esac
            _port=${2##*:}
            case "$_port" in ""|*[!0-9]*) return 1 ;; esac
            [ "$_port" -ge 1 ] && [ "$_port" -le 65535 ] || return 1 ;;
        taildrop_dir)
            valid_taildrop_dir "$2" || return 1 ;;
        taildrop_note)
            # the note about the Taildrop folder: show (installs before
            # 0.8.0, folder documents/), done (answered), again (asked for
            # with "Show hints again": shows for every folder)
            case "$2" in show|done|again) ;; *) return 1 ;; esac ;;
        kmod_url)
            # where the module index is; empty: the release of this version
            valid_kmod_url "$2" || return 1 ;;
        tun_module)
            # which tun.ko this package may load: its own (auto), the
            # user's (custom), or none (off)
            case "$2" in auto|custom|off) ;; *) return 1 ;; esac ;;
        old_kernel)
            # Linux 3.0 and 3.1: start only after the user allowed it once
            case "$2" in ask|allow) ;; *) return 1 ;; esac ;;
        extra_up_args)
            case "$2" in *[!A-Za-z0-9=._,:/\ -]*) return 1 ;; esac ;;
        auto_update)
            # the Tailscale programs (not the app: update_auto of the kit)
            case "$2" in off|weekly) ;; *) return 1 ;; esac ;;
        onboarding)
            case "$2" in new|done) ;; *) return 1 ;; esac ;;
        expiry_note)
            # the expiry date whose note the user closed, or "show"
            case "$2" in show|[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;; *) return 1 ;; esac ;;
        *) return 1 ;;
    esac
    return 0
}

# valid_taildrop_dir PATH returns 0 for a folder below /mnt/us whose
# parts follow the rules of the kit's folder names (ak_valid_name): any
# UTF-8 text with spaces and umlauts, but no control characters, none of
# \ : * ? " < > | (FAT), no part that starts with "." or a space or ends
# with "." or a space (so no "." or ".."), no "//"; one "/" at the end is
# ignored; at most 512 bytes. It must also stay in /mnt/us on disk
# (taildrop_dir_inside). Before 0.9.1 only A-Z a-z 0-9 . _ - / passed.
valid_taildrop_dir() {
    valid_taildrop_text "$1" && taildrop_dir_inside "${1%/}"
}

# valid_taildrop_text PATH: the text rules of valid_taildrop_dir.
valid_taildrop_text() {
    case "$1" in /mnt/us/?*) ;; *) return 1 ;; esac
    [ "$(printf '%s' "$1" | wc -c)" -le 512 ] || return 1
    case "$1" in
        *["$_ak_cc"]*|*//*) return 1 ;;
        *\\*|*:*|*\**|*\?*|*\"*|*\<*|*\>*|*\|*) return 1 ;;
    esac
    _td_rest=${1#/mnt/us/}
    _td_rest=${_td_rest%/}
    [ -n "$_td_rest" ] || return 1
    while [ -n "$_td_rest" ]; do
        _td_seg=${_td_rest%%/*}
        case "$_td_seg" in ""|.*|" "*|*.|*" ") return 1 ;; esac
        case "$_td_rest" in */*) _td_rest=${_td_rest#*/} ;; *) _td_rest="" ;; esac
    done
    return 0
}

# taildrop_dir_inside PATH returns 0 if PATH stays in /mnt/us on disk: the
# part that exists resolves (symbolic links too, ak_resolve) to a folder in
# /mnt/us, and no part that is missing yet is a link or a file.
taildrop_dir_inside() {
    _td_p=$1
    while [ ! -d "$KT_ROOT$_td_p" ]; do
        { [ -L "$KT_ROOT$_td_p" ] || [ -e "$KT_ROOT$_td_p" ]; } && return 1
        _td_p=${_td_p%/*}
        case "$_td_p" in "$AK_US_ROOT"|"$AK_US_ROOT"/*) ;; *) return 1 ;; esac
    done
    ak_resolve "$_td_p"
}

# hints_reset shows the notes of the app again that the user closed: the
# note about the Taildrop folder (for every folder, taildrop_note=again)
# and the key expiry note. "Show hints again" in the app's settings and
# "launch.sh hints-reset".
hints_reset() {
    set_setting taildrop_note again && set_setting expiry_note show || return 1
    log "hints shown again"
}

# valid_kmod_url URL returns 0 for an empty value, or an https:// or
# file:/// address without spaces, quotes or shell characters.
valid_kmod_url() {
    case "$1" in
        "") return 0 ;;
        https://?*|file:///?*) ;;
        *) return 1 ;;
    esac
    case "$1" in *[!A-Za-z0-9._~:/%+-]*|*..*) return 1 ;; esac
    [ "${#1}" -le 300 ]
}

# taildrop_in_library returns 0 if the Taildrop folder is in documents/,
# where the Kindle library looks for books.
taildrop_in_library() {
    case "$(get taildrop_dir)" in
        "$TAILDROP_OLD_DIR"|"$TAILDROP_OLD_DIR"/*) return 0 ;;
    esac
    return 1
}

# ---------------------------------------------------------------- checks

# kernel_ok returns 0 if the kernel is new enough for Go 1.24 (Linux 3.2).
# Supported Kindles: KPM platform kindlepw2 or kindlehf (manifest.json;
# KPM refuses the others) and Linux 3.2 or newer.
kernel_ok() {
    _rel=$(sys uname -r 2>/dev/null)
    _maj=${_rel%%.*}
    _rest=${_rel#*.}
    _min=${_rest%%[!0-9]*}
    case "$_maj$_min" in ""|*[!0-9]*) return 1 ;; esac
    [ "$_maj" -gt "$MIN_KERNEL_MAJOR" ] && return 0
    [ "$_maj" -eq "$MIN_KERNEL_MAJOR" ] && [ "$_min" -ge "$MIN_KERNEL_MINOR" ]
}

# kernel_level prints ok (Linux 3.2 or newer), old (3.0 and 3.1: the
# Paperwhite 2 and 3, Kindle 7th gen., Voyage and Oasis 1 with 3.0.35;
# below the documented minimum of Go, so only experimental) or too_old
# (older than 3.0, or unknown).
kernel_level() {
    if kernel_ok; then echo ok; return; fi
    _kl=$(sys uname -r 2>/dev/null)
    case "$_kl" in 3.0|3.0.*|3.0-*|3.1|3.1.*|3.1-*) echo old ;; *) echo too_old ;; esac
}

# kernel_usable returns 0 if Tailscale may start on this kernel: Linux 3.2
# or newer, or 3.0/3.1 after the user allowed it (old_kernel=allow).
kernel_usable() {
    case "$(kernel_level)" in
        ok) return 0 ;;
        old) [ "$(get old_kernel)" = allow ] ;;
        *) return 1 ;;
    esac
}

# mntus_exec_ok returns 0 if programs on /mnt/us can run.
# The jailbreak hotfix allows this with the /MNTUS_EXEC flag.
mntus_exec_ok() {
    mkdir -p "$DATA_DIR" 2>/dev/null || return 1
    _probe=$DATA_DIR/.exec-probe
    printf '#!/bin/sh\nexit 0\n' >"$_probe" 2>/dev/null || return 1
    chmod 755 "$_probe" 2>/dev/null
    "$_probe" 2>/dev/null
    _rc=$?
    rm -f "$_probe"
    return $_rc
}

# free_kb DIR prints the free space of DIR in KB.
free_kb() {
    sys df -k "$1" 2>/dev/null | awk 'NR>1 {v=$(NF-2)} END {print v+0}'
}

# binaries_ok returns 0 if both Tailscale programs are present and run.
binaries_ok() {
    [ -f "$TS" ] && [ -f "$TSD" ] && "$TS" version >/dev/null 2>&1
}

# kernel_short prints major.minor of the kernel, e.g. 3.0.
kernel_short() {
    sys uname -r 2>/dev/null | sed -n 's/^\([0-9]*\.[0-9]*\).*/\1/p'
}

# require_runtime prints a message and returns 1 if this Kindle cannot run
# Tailscale.
require_runtime() {
    case "$(kernel_level)" in
        too_old)
            msg kernel_is_too_old_tailscale "$(kernel_short)" "$(sys uname -r)"
            msg see_docs_compatibility
            return 1 ;;
        old)
            if [ "$(get old_kernel)" != allow ]; then
                msg old_kernel_experimental "$(kernel_short)"
                msg old_kernel_confirm_first
                return 1
            fi
            log "kernel $(sys uname -r): experimental, allowed by the user" ;;
    esac
    if ! binaries_ok; then
        msg tailscale_programs_are_missing_open
        return 1
    fi
    return 0
}

# ---------------------------------------------------------------- processes

# daemon_pid prints the PID of the running tailscaled. If the PID file is
# stale (for example after two starts at the same time), it takes the
# running tailscaled and repairs the file. With Tailscale SSH on, the
# daemon starts children of the same program ("tailscaled be-child
# ssh-monitor", and for a moment a plain fork before that); pidof lists
# them too. A child of a tailscaled is never the daemon, nor is a process
# that ended between pidof and the look at it, nor "tailscaled -cleanup"
# of "launch.sh stop" (the app showed "Starting" for it, 2026-12-14).
daemon_pid() {
    _p=$(cat "$RUN_DIR/tailscaled.pid" 2>/dev/null)
    if [ -n "$_p" ] && kill -0 "$_p" 2>/dev/null; then
        echo "$_p"
        return 0
    fi
    _p=""
    _da=" $(sys pidof tailscaled 2>/dev/null) "
    for _dp in $_da; do
        _dpp=$(sed -n 's/^PPid:[[:space:]]*//p' "/proc/$_dp/status" 2>/dev/null)
        [ -n "$_dpp" ] && case "$_da" in *" $_dpp "*) continue ;; esac
        case " $(tr '\000' ' ' <"/proc/$_dp/cmdline" 2>/dev/null)" in
            " "|*" be-child "*|*" -cleanup "*) ;;  # ended meanwhile, a helper, or the cleanup of "launch.sh stop"
            *) _p=$_dp; break ;;
        esac
    done
    if [ -n "$_p" ] && kill -0 "$_p" 2>/dev/null; then
        mkdir -p "$RUN_DIR" 2>/dev/null
        echo "$_p" >"$RUN_DIR/tailscaled.pid"
        echo "$_p"
        return 0
    fi
    return 1
}

# current_mode prints tun or userspace for the running tailscaled.
current_mode() {
    _m=$(cat "$RUN_DIR/mode" 2>/dev/null)
    if [ -z "$_m" ]; then
        if ts status --json --peers=false 2>/dev/null | grep -q '"TUN"[[:space:]]*:[[:space:]]*true'; then
            _m=tun
        else
            _m=userspace
        fi
        echo "$_m" >"$RUN_DIR/mode" 2>/dev/null
    fi
    echo "$_m"
}

# ---------------------------------------------------------------- app updates
#
# An update of the app (KPM, by hand or the kit's self-update) does not stop
# tailscaled: it runs from its copy in /var/local, not from the package
# folder. install.sh upgrade starts it again only when the programs or the
# start logic changed: start_daemon writes TSD_STAMP_FILE, a checksum of
# both, and install.sh compares it with the one of the new package
# (launch.sh upgrade-resume). The mode (TUN, userspace, proxy) stays.

TSD_STAMP_FILE=$RUN_DIR/tsd.stamp
# The functions that decide how tailscaled starts and what it gets.
TSD_START_FUNCS="start_daemon kill_daemon firewall_open firewall_close tun_ready load_tun_module kmod_dirs kmod_insmod kmod_sha_ok ko_fits crcs_fit run_copy up_args netfilter_present system_tun"

# tsd_stamp prints a checksum of the programs (size and time of tailscale
# and tailscaled), the tun modules of the package (their SHA-256 files) and
# the text of TSD_START_FUNCS in launch.sh and lib.sh.
tsd_stamp() {
    {
        file_stamp "$TSD"
        file_stamp "$TS"
        cat "$PKG_DIR"/kmod/*/sha256 2>/dev/null
        awk -v want=" $TSD_START_FUNCS " '
            /^[a-z_][a-z0-9_]*\(\) \{/ { n = $1; sub(/\(\).*/, "", n); on = (index(want, " " n " ") > 0) }
            on { print }
            /^\}/ { on = 0 }' "$PKG_DIR/launch.sh" "$PKG_DIR/lib.sh"
    } | md5sum | cut -d' ' -f1
}

# Hooks of the kit's self-update (appkit/update.sh).

# app_update_busy: an update of the Tailscale programs runs.
app_update_busy() {
    if [ -d "$RUN_DIR/update.lock" ]; then echo "Tailscale programs update"; return 0; fi
    return 1
}

# app_update_snapshot: tailscaled before the update (PID, mode, state).
app_update_snapshot() {
    _us_p=$(daemon_pid)
    echo "pid=$_us_p"
    echo "mode=$([ -n "$_us_p" ] && cat "$RUN_DIR/mode" 2>/dev/null)"
    echo "state=$([ -n "$_us_p" ] && backend_state)"
    echo "stamp=$(cat "$TSD_STAMP_FILE" 2>/dev/null)"
}

# app_update_health SNAPSHOT: a tailscaled that ran before the update runs
# after it, in the same mode, and is Running again if it was (45 s at
# most). Whether it kept its PID is only logged: a changed program or start
# logic restarts it on purpose.
app_update_health() {
    _uh_p=$(sed -n 's/^pid=//p' "$1" 2>/dev/null)
    [ -n "$_uh_p" ] || return 0
    _uh_m=$(sed -n 's/^mode=//p' "$1")
    _uh_s=$(sed -n 's/^state=//p' "$1")
    _uh_w=0
    while :; do
        _uh_now=$(daemon_pid)
        if [ -n "$_uh_now" ] && [ "$(cat "$RUN_DIR/mode" 2>/dev/null)" = "$_uh_m" ] &&
            { [ "$_uh_s" != Running ] || [ "$(backend_state)" = Running ]; }; then
            if [ "$_uh_now" = "$_uh_p" ]; then
                log "health: tailscaled kept running (pid $_uh_p, $_uh_m)"
            else
                log "health: tailscaled runs again (pid $_uh_p -> $_uh_now, $_uh_m)"
            fi
            return 0
        fi
        [ "$_uh_w" -ge "${KTS_HEALTH_WAIT:-45}" ] && break
        sleep 3
        _uh_w=$((_uh_w + 3))
    done
    log "health: tailscaled is not as before (pid ${_uh_now:-none}, mode $(cat "$RUN_DIR/mode" 2>/dev/null), state $(backend_state))"
    return 1
}

# ---------------------------------------------------------------- run copy
#
# tailscaled must not run from /mnt/us: when a USB cable is plugged in, the
# Kindle takes the USB storage away and the running program gets SIGBUS
# (seen on a Paperwhite 4). So it runs from a copy in /var/local, which
# stays mounted. The copy is refreshed when the program in BIN_DIR changes.

RUN_BIN_DIR=$KT_ROOT/var/local/kindle-tailscale-bin
RUN_TSD=$RUN_BIN_DIR/tailscaled
RUN_MARGIN_KB=20480

# file_stamp FILE prints size and modification time of FILE.
file_stamp() {
    [ -f "$1" ] || return 1
    echo "$(wc -c <"$1" | tr -d ' ') $(date -r "$1" +%s 2>/dev/null)"
}

# run_copy prints the path of the tailscaled to start: the copy in
# /var/local if possible, else the original on /mnt/us.
run_copy() {
    _want=$(file_stamp "$TSD")
    if [ -x "$RUN_TSD" ] && [ "$(cat "$RUN_BIN_DIR/stamp" 2>/dev/null)" = "$_want" ]; then
        echo "$RUN_TSD"
        return 0
    fi
    _need=$(( $(wc -c <"$TSD" | tr -d ' ') / 1024 + RUN_MARGIN_KB ))
    rm -f "$RUN_TSD"
    if [ "$(free_kb "$KT_ROOT/var/local")" -ge "$_need" ] && mkdir -p "$RUN_BIN_DIR" &&
        cp "$TSD" "$RUN_TSD.new" && chmod 755 "$RUN_TSD.new" && mv -f "$RUN_TSD.new" "$RUN_TSD"; then
        echo "$_want" >"$RUN_BIN_DIR/stamp"
        log "run copy of tailscaled refreshed"
        echo "$RUN_TSD"
        return 0
    fi
    rm -f "$RUN_TSD.new"
    log "no space for a run copy in /var/local; tailscaled runs from USB storage"
    echo "$TSD"
}

# backend_state prints the BackendState of tailscaled, e.g. Running.
backend_state() {
    ts status --json 2>/dev/null |
        sed -n 's/.*"BackendState"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1
}

# self_status prints "tailscale status --json --peers=false" once; the
# helpers below read BackendState, the IPv4 address, the tag and the key
# expiry from it (each start of the tailscale program takes about 0.25 s
# on a Paperwhite 4; the app's status asked six times, about 4 s).
self_status() {
    ts status --json --peers=false 2>/dev/null
}

# state_of, ip4_of, tagged_of, expiry_of JSON: fields of self_status.
state_of() {
    printf '%s\n' "$1" | sed -n 's/.*"BackendState"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1
}
ip4_of() {
    printf '%s\n' "$1" | awk '/"TailscaleIPs"/ { f = 1; next }
        f && /\]/ { exit }
        f && match($0, /[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+/) { print substr($0, RSTART, RLENGTH); exit }'
}
tagged_of() {
    printf '%s\n' "$1" | grep -q '"tag:'
}
expiry_of() {
    printf '%s\n' "$1" | sed -n 's/.*"KeyExpiry"[[:space:]]*:[[:space:]]*"\([0-9T:.Z+-]*\)".*/\1/p' | head -n 1
}

# ts_version_cached prints the first line of "tailscale version" and
# returns 0 if both programs are present and it runs (as binaries_ok). The
# answer is kept in $RUN_DIR/tsver for the same two files (inode, size and
# time in "ls -lin"), so the app's status starts the program only after a
# change.
ts_version_cached() {
    [ -f "$TS" ] && [ -f "$TSD" ] || return 1
    # Two fixed paths; ls -lin is the fingerprint (find -printf is not in busybox).
    # shellcheck disable=SC2012
    _tk=$(ls -lin "$TS" "$TSD" 2>/dev/null | tr -s ' ' | tr '\n' '|')
    if [ -f "$RUN_DIR/tsver" ] && [ "$(head -n 1 "$RUN_DIR/tsver")" = "$_tk" ]; then
        sed -n 2p "$RUN_DIR/tsver"
        return 0
    fi
    _tv=$("$TS" version 2>/dev/null) || return 1
    _tv=$(printf '%s\n' "$_tv" | head -n 1)
    mkdir -p "$RUN_DIR" &&
        printf '%s\n%s\n' "$_tk" "$_tv" >"$RUN_DIR/tsver.$$" &&
        mv -f "$RUN_DIR/tsver.$$" "$RUN_DIR/tsver"
    printf '%s\n' "$_tv"
}

# self_tagged returns 0 if this Kindle has an ACL tag in the tailnet.
# Taildrop does not work with tagged devices.
self_tagged() {
    ts status --json --peers=false 2>/dev/null | grep -q '"tag:'
}

# key_expiry prints the date when the node key of this Kindle expires, or
# nothing if key expiry is off (always off for tagged devices).
key_expiry() {
    ts status --json --peers=false 2>/dev/null |
        sed -n 's/.*"KeyExpiry"[[:space:]]*:[[:space:]]*"\([0-9T:.Z+-]*\)".*/\1/p' | head -n 1
}

# wait_backend SECONDS waits until tailscaled answers on its socket.
wait_backend() {
    _n=0
    while [ "$_n" -lt "$1" ]; do
        [ -n "$(backend_state)" ] && return 0
        sleep 1
        _n=$((_n + 1))
    done
    return 1
}

# ---------------------------------------------------------------- TUN module
#
# tun_ready (below) makes /dev/net/tun usable before tailscaled starts in
# TUN mode. It asks the system first and loads a module of its own only if
# the system has no TUN:
#
#   1. TUN is there already: /proc/misc lists "tun" (in the kernel, or a
#      module that is loaded).
#   2. The kernel has TUN built in: CONFIG_TUN=y in /proc/config.gz.
#   3. The system has its own module: tun.ko below /lib/modules/<release>/
#      (Amazon may ship one, or the user patched the firmware); modprobe or
#      insmod loads it from there.
#   4. Only then, and only if the setting tun_module allows it, a tun.ko of
#      this package: auto = the modules of the package (kmod/<name>/) and the
#      ones that do_kmod_fetch downloaded (KMOD_DL_DIR/<name>/); custom = the
#      file the user chose in the app (KMOD_CUSTOM_DIR); off = none.
#
# A module of this package matches if its proc_version is exactly
# /proc/version (fast path), or if it fits the running kernel: the same
# vermagic as the modules of the system, and the same CRC for every symbol
# that tun.ko imports and the modules of the system also import
# (module_layout must be among them). The kernel itself checks vermagic and
# every CRC again at insmod and refuses a module that does not fit. insmod
# loads it into memory only.
#
# The result goes to TUN_REASON_FILE:
#   builtin         TUN is in the kernel
#   system_module   the system's own tun module is loaded
#   ok              a module of this package for exactly this kernel build
#   compatible      a module of this package for another build of the same
#                   kernel (vermagic and CRCs match)
#   custom          the user's own tun.ko
#   off             tun_module=off and the system has no TUN
#   custom_missing  tun_module=custom, but no own module is stored
#   no_match        no module fits this kernel
#   checksum        a module has a wrong SHA-256
#   insmod_failed   insmod refused the module
#   not_tried       mode=userspace, or tailscaled did not start since boot

KMOD_DL_DIR=$KT_ROOT/var/local/kindle-tailscale/kmod
KMOD_CUSTOM_DIR=$KMOD_DL_DIR/custom
TUN_REASON_FILE=$RUN_DIR/tun_reason
# which module this package loaded since boot (RUN_DIR is in RAM, like the
# module): package NAME, or custom
TUN_LOADED_FILE=$RUN_DIR/tun_loaded
KMOD_RELEASES_URL=${KTS_KMOD_RELEASES_URL:-https://github.com/rorar/kindle-tailscale/releases/download}
# largest tun.ko this package copies or loads (the PW4 module has 36 KB)
KMOD_MAX_BYTES=4194304

set_tun_reason() {
    mkdir -p "$RUN_DIR" 2>/dev/null
    echo "$1" >"$TUN_REASON_FILE"
}

# tun_reason prints the reason of the last TUN attempt, or not_tried.
tun_reason() {
    _tr=$(cat "$TUN_REASON_FILE" 2>/dev/null)
    case "$_tr" in
        builtin|system_module|ok|compatible|custom|off|custom_missing|no_match|checksum|insmod_failed|not_tried) echo "$_tr" ;;
        *) echo not_tried ;;
    esac
}

# tun_loaded returns 0 if TUN is usable in the kernel: /proc/misc lists it.
tun_loaded() {
    grep -qw tun "$KT_ROOT/proc/misc" 2>/dev/null
}

# tun_module_loaded returns 0 if tun is a loaded module (/proc/modules).
tun_module_loaded() {
    grep -q "^tun " "$KT_ROOT/proc/modules" 2>/dev/null
}

kernel_release() {
    sys uname -r 2>/dev/null
}

# tun_builtin_config returns 0 if /proc/config.gz says CONFIG_TUN=y.
tun_builtin_config() {
    [ -f "$KT_ROOT/proc/config.gz" ] || return 1
    zcat "$KT_ROOT/proc/config.gz" 2>/dev/null | grep -qx "CONFIG_TUN=y"
}

# system_tun_ko prints the path of the system's own tun module below
# /lib/modules/<release>/, if there is one.
system_tun_ko() {
    _st_rel=$(kernel_release)
    [ -n "$_st_rel" ] && [ -d "$KT_ROOT/lib/modules/$_st_rel" ] || return 1
    _st_ko=$(find "$KT_ROOT/lib/modules/$_st_rel" -name "tun.ko" -type f 2>/dev/null | head -n 1)
    [ -n "$_st_ko" ] || return 1
    echo "$_st_ko"
}

# system_tun prints how the system provides TUN without a module of this
# package: builtin, loaded (a tun module is loaded, not by this package),
# ours (loaded by this package since boot), module (a tun.ko below
# /lib/modules), or none. It changes nothing.
system_tun() {
    if tun_loaded; then
        if ! tun_module_loaded; then echo builtin
        elif [ -s "$TUN_LOADED_FILE" ]; then echo ours
        else echo loaded
        fi
    elif tun_builtin_config; then echo builtin
    elif system_tun_ko >/dev/null; then echo module
    else echo none
    fi
}

# ---- kernel modules: ELF, vermagic, symbol CRCs (busybox od, tail, head, awk)

# ko_bytes FILE OFFSET COUNT prints COUNT bytes of FILE from OFFSET as
# decimal numbers.
ko_bytes() {
    tail -c +"$(($2 + 1))" "$1" 2>/dev/null | head -c "$3" | od -An -v -tu1
}

# ko_is_elf FILE returns 0 for a 32-bit little-endian ARM relocatable ELF
# file (a kernel module for the Kindle), at most KMOD_MAX_BYTES.
ko_is_elf() {
    [ -f "$1" ] || return 1
    _ke_size=$(wc -c <"$1" | tr -d ' ')
    [ "$_ke_size" -ge 52 ] && [ "$_ke_size" -le "$KMOD_MAX_BYTES" ] || return 1
    [ "$(ko_bytes "$1" 0 20 | tr -s ' \n' ' ' | sed 's/^ //;s/ $//')" = "127 69 76 70 1 1 1 0 0 0 0 0 0 0 0 0 1 0 40 0" ]
}

# ko_vermagic FILE prints the vermagic of a module without the space at
# the end, e.g. "4.1.15-lab126 SMP preempt mod_unload modversions ARMv7 p2v8".
ko_vermagic() {
    tr '\0' '\n' <"$1" 2>/dev/null | sed -n 's/^vermagic=//p' | head -n 1 | tr -cd 'A-Za-z0-9._+ -' | sed 's/^ *//;s/ *$//'
}

# ko_versions FILE prints "NAME 0xCRC" for every symbol in the __versions
# section of a module: the symbols it imports with the CRC of the kernel it
# was built for. Nothing for a module without that section.
ko_versions() {
    ko_is_elf "$1" || return 1
    # ELF header: e_shoff (32), e_shentsize (46), e_shnum (48), e_shstrndx (50)
    # shellcheck disable=SC2046 # the numbers become the positional parameters
    set -- "$1" $(ko_bytes "$1" 32 20)
    _kv_shoff=$(($2 + $3 * 256 + $4 * 65536 + $5 * 16777216))
    _kv_ent=$((${16} + ${17} * 256))
    _kv_num=$((${18} + ${19} * 256))
    _kv_str=$((${20} + ${21} * 256))
    [ "$_kv_ent" -ge 40 ] && [ "$_kv_num" -gt 0 ] && [ "$_kv_num" -lt 1000 ] && [ "$_kv_str" -lt "$_kv_num" ] || return 1
    # section table: one line "name_offset offset size" per section
    _kv_tab=$(ko_bytes "$1" "$_kv_shoff" $((_kv_num * _kv_ent)) | awk -v es="$_kv_ent" '
        { for (i = 1; i <= NF; i++) b[n++] = $i }
        function le(p) { return b[p] + b[p + 1] * 256 + b[p + 2] * 65536 + b[p + 3] * 16777216 }
        END { for (s = 0; s * es + 24 <= n; s++) { o = s * es; print le(o), le(o + 16), le(o + 20) } }')
    # shellcheck disable=SC2046 # the numbers become the positional parameters
    set -- "$1" $(echo "$_kv_tab" | sed -n "$((_kv_str + 1))p")
    [ $# -eq 4 ] && [ "$4" -le 65536 ] || return 1
    # the section names; the line number of "__versions" in the table
    _kv_line=$(ko_bytes "$1" "$3" "$4" | awk -v tab="$_kv_tab" '
        { for (i = 1; i <= NF; i++) b[n++] = $i }
        END {
            m = split(tab, t, "\n")
            for (s = 1; s <= m; s++) {
                split(t[s], f, " "); name = ""
                for (p = f[1]; p < n && b[p] != 0; p++) name = name sprintf("%c", b[p])
                if (name == "__versions") { print s; exit }
            }
        }')
    [ -n "$_kv_line" ] || return 0
    # shellcheck disable=SC2046 # the numbers become the positional parameters
    set -- "$1" $(echo "$_kv_tab" | sed -n "${_kv_line}p")
    [ $# -eq 4 ] && [ "$4" -le 1048576 ] || return 1
    ko_bytes "$1" "$3" "$4" | awk '
        { for (i = 1; i <= NF; i++) b[n++] = $i }
        END {
            for (o = 0; o + 64 <= n; o += 64) {
                # two halves: busybox awk prints at most 0x7fffffff with %x
                name = ""
                for (p = o + 4; p < o + 64 && b[p] != 0; p++) name = name sprintf("%c", b[p])
                if (name ~ /^[A-Za-z0-9_.]+$/)
                    printf "%s 0x%04x%04x\n", name, b[o + 2] + b[o + 3] * 256, b[o] + b[o + 1] * 256
            }
        }'
}

# kernel_modinfo writes, once per boot, what the modules of the system say
# about the running kernel: RUN_DIR/kernel.vermagic (their vermagic) and
# RUN_DIR/kernel.crcs ("NAME 0xCRC" for every symbol they import; a symbol
# with two different CRCs is left out). The Kindle has no other source: its
# /proc/kallsyms lists no __crc_ symbols. Both files stay empty on a system
# without modules.
kernel_modinfo() {
    _km_rel=$(kernel_release)
    _km_pv=$(cat "$KT_ROOT/proc/version" 2>/dev/null)
    [ -f "$RUN_DIR/kernel.crcs" ] && [ "$(cat "$RUN_DIR/kernel.release" 2>/dev/null)" = "$_km_rel" ] && return 0
    mkdir -p "$RUN_DIR" 2>/dev/null
    # A copy in /var/local saves the work after a restart: the CRCs change
    # only with the kernel build, that is with /proc/version.
    if [ -n "$_km_pv" ] && [ -f "$KMOD_DL_DIR/kernel/crcs" ] &&
        [ "$(cat "$KMOD_DL_DIR/kernel/proc_version" 2>/dev/null)" = "$_km_pv" ]; then
        cp "$KMOD_DL_DIR/kernel/crcs" "$RUN_DIR/kernel.crcs" &&
            cp "$KMOD_DL_DIR/kernel/vermagic" "$RUN_DIR/kernel.vermagic" &&
            echo "$_km_rel" >"$RUN_DIR/kernel.release" && return 0
    fi
    : >"$RUN_DIR/kernel.vermagic"
    : >"$RUN_DIR/kernel.crcs.all"
    if [ -n "$_km_rel" ] && [ -d "$KT_ROOT/lib/modules/$_km_rel" ]; then
        # the 40 smallest modules: enough symbols, little work
        find "$KT_ROOT/lib/modules/$_km_rel" -name "*.ko" -type f 2>/dev/null | while IFS= read -r _km_ko; do
            echo "$(wc -c <"$_km_ko" | tr -d ' ') $_km_ko"
        done | sort -n | head -n 40 | while read -r _km_size _km_ko; do
            [ -s "$RUN_DIR/kernel.vermagic" ] || ko_vermagic "$_km_ko" >"$RUN_DIR/kernel.vermagic"
            ko_versions "$_km_ko" >>"$RUN_DIR/kernel.crcs.all" 2>/dev/null
        done
    fi
    sort -u "$RUN_DIR/kernel.crcs.all" | awk '{ c[$1]++; v[$1] = $2 } END { for (s in c) if (c[s] == 1) print s, v[s] }' |
        sort >"$RUN_DIR/kernel.crcs"
    rm -f "$RUN_DIR/kernel.crcs.all"
    echo "$_km_rel" >"$RUN_DIR/kernel.release"
    if [ -n "$_km_pv" ] && [ -s "$RUN_DIR/kernel.crcs" ] && mkdir -p "$KMOD_DL_DIR/kernel" 2>/dev/null; then
        cp "$RUN_DIR/kernel.crcs" "$KMOD_DL_DIR/kernel/crcs" 2>/dev/null
        cp "$RUN_DIR/kernel.vermagic" "$KMOD_DL_DIR/kernel/vermagic" 2>/dev/null
        echo "$_km_pv" >"$KMOD_DL_DIR/kernel/proc_version"
    fi
}

# ko_fits FILE [VERMAGIC CRCFILE] checks if a module fits the running kernel
# (or the given vermagic and "NAME 0xCRC" list). It prints one word and
# returns 0 only for "ok":
#   ok        same vermagic; every import that the system's modules also
#             import has the same CRC, module_layout among them (or the
#             system has no modules to compare; then insmod checks)
#   notelf    not a kernel module for this Kindle
#   vermagic  built for another kernel version or configuration
#   crc       built for another build of this kernel (a CRC differs)
ko_fits() {
    if ! ko_is_elf "$1"; then echo notelf; return 1; fi
    if [ $# -ge 3 ]; then
        _kf_want=$2
        _kf_crcs=$3
    else
        kernel_modinfo
        _kf_want=$(cat "$RUN_DIR/kernel.vermagic" 2>/dev/null)
        _kf_crcs=$RUN_DIR/kernel.crcs
    fi
    _kf_have=$(ko_vermagic "$1")
    if [ -z "$_kf_have" ]; then echo notelf; return 1; fi
    if [ -n "$_kf_want" ]; then
        [ "$_kf_have" = "$_kf_want" ] || { echo vermagic; return 1; }
    else
        # no module of the system to compare with: the release at least
        [ "${_kf_have%% *}" = "$(kernel_release)" ] || { echo vermagic; return 1; }
    fi
    ko_versions "$1" >"$RUN_DIR/ko.$$.crcs" 2>/dev/null
    crcs_fit "$RUN_DIR/ko.$$.crcs" "$_kf_crcs"
    _kf_rc=$?
    rm -f "$RUN_DIR/ko.$$.crcs"
    return $_kf_rc
}

# crcs_fit MODULE_CRCS KERNEL_CRCS compares two "NAME 0xCRC" lists: ok if
# every common name has the same CRC and module_layout is common, or if the
# kernel list is empty. Prints ok or crc.
crcs_fit() {
    if [ ! -s "$2" ]; then echo ok; return 0; fi
    _cf=$(awk 'NR == FNR { k[$1] = $2; next }
               ($1 in k) { if (k[$1] != $2) bad = 1; if ($1 == "module_layout") layout = 1 }
               END { print (bad || !layout) ? "crc" : "ok" }' "$2" "$1")
    echo "$_cf"
    [ "$_cf" = ok ]
}

# kmod_dirs prints the module folders that tun_module allows, one per
# line: auto = the folders of the package and the downloaded ones; custom =
# the folder of the user's module; off = none.
kmod_dirs() {
    case "$(get tun_module)" in
        off) ;;
        custom) [ -f "$KMOD_CUSTOM_DIR/tun.ko" ] && echo "$KMOD_CUSTOM_DIR" ;;
        *)
            for _kd in "$PKG_DIR"/kmod/* "$KMOD_DL_DIR"/*; do
                case "${_kd##*/}" in custom|kernel|*.new) continue ;; esac
                [ -f "$_kd/tun.ko" ] && [ -f "$_kd/proc_version" ] && echo "$_kd"
            done ;;
    esac
}

# kmod_sha_ok DIR returns 0 if DIR/tun.ko has the SHA-256 in DIR/sha256.
kmod_sha_ok() {
    [ "$(sha256_of "$1/tun.ko")" = "$(tr -d ' \r\n' <"$1/sha256" 2>/dev/null)" ]
}

# kmod_insmod DIR REASON loads DIR/tun.ko and records REASON.
kmod_insmod() {
    if sys insmod "$1/tun.ko" >/dev/null 2>&1; then
        log "loaded tun.ko from $1 ($2)"
        if [ "$1" = "$KMOD_CUSTOM_DIR" ]; then echo custom; else echo "package ${1##*/}"; fi >"$TUN_LOADED_FILE"
        set_tun_reason "$2"
        return 0
    fi
    log "insmod failed for $1: $(sys dmesg 2>/dev/null | grep "tun:" | tail -n 1)"
    return 1
}

# load_tun_module loads a tun.ko of this package that tun_module allows:
# first one built for exactly this kernel (its proc_version is
# /proc/version), then one that fits (ko_fits: vermagic and CRCs). The
# reason goes to TUN_REASON_FILE.
load_tun_module() {
    _lm_mode=$(get tun_module)
    if [ "$_lm_mode" = off ]; then
        log "tun_module=off: no tun.ko of this package"
        set_tun_reason off
        return 1
    fi
    _lm_pv=$(cat "$KT_ROOT/proc/version" 2>/dev/null)
    _lm_dirs=$(kmod_dirs)
    if [ -z "$_lm_dirs" ]; then
        if [ "$_lm_mode" = custom ]; then _lm_why=custom_missing; else _lm_why=no_match; fi
        log "no tun.ko to try ($_lm_why)"
        set_tun_reason "$_lm_why"
        return 1
    fi
    _lm_why=no_match
    _lm_ok=""
    for _lm_pass in exact fits; do
        for _lm_d in $_lm_dirs; do
            if [ "$_lm_pass" = exact ]; then
                [ -n "$_lm_pv" ] && [ "$(cat "$_lm_d/proc_version" 2>/dev/null)" = "$_lm_pv" ] || continue
                _lm_ok="$_lm_ok $_lm_d"
            else
                case " $_lm_ok " in *" $_lm_d "*) continue ;; esac
            fi
            if ! kmod_sha_ok "$_lm_d"; then
                log "tun.ko checksum wrong in $_lm_d"
                _lm_why=checksum
                continue
            fi
            if [ "$_lm_pass" = fits ]; then
                _lm_fit=$(ko_fits "$_lm_d/tun.ko")
                [ "$_lm_fit" = ok ] || { log "tun.ko in $_lm_d does not fit this kernel ($_lm_fit)"; continue; }
                _lm_reason=compatible
            else
                _lm_reason=ok
            fi
            [ "$_lm_d" = "$KMOD_CUSTOM_DIR" ] && _lm_reason=custom
            kmod_insmod "$_lm_d" "$_lm_reason" && return 0
            _lm_why=insmod_failed
        done
    done
    [ "$_lm_why" = no_match ] && log "no tun.ko fits this kernel"
    set_tun_reason "$_lm_why"
    return 1
}

# tun_ready makes /dev/net/tun usable: the system's TUN first, then a
# module of this package (see the top of this section). Returns 0 if TUN
# can be used.
tun_ready() {
    _tr_want=$(get tun_module)
    # A module that this package loaded earlier and that the setting no
    # longer allows is removed; rmmod works only while nothing uses it.
    if tun_module_loaded && [ -s "$TUN_LOADED_FILE" ]; then
        case "$_tr_want:$(cat "$TUN_LOADED_FILE")" in
            off:*|custom:package*|auto:custom)
                if sys rmmod tun >/dev/null 2>&1; then
                    log "removed the tun module of this package (tun_module=$_tr_want)"
                    rm -f "$TUN_LOADED_FILE"
                fi ;;
        esac
    fi
    if tun_loaded; then
        if ! tun_module_loaded; then
            set_tun_reason builtin
        elif [ -s "$TUN_LOADED_FILE" ]; then
            # loaded by this package earlier since boot: keep its reason
            case "$(tun_reason)" in ok|compatible|custom) ;; *) set_tun_reason ok ;; esac
        else
            # kindle-tailscale 0.8 loaded its module without TUN_LOADED_FILE
            # and wrote the reason ok; anything else is the system's module
            case "$(tun_reason)" in
                ok|compatible|custom) echo "package" >"$TUN_LOADED_FILE" ;;
                *) set_tun_reason system_module ;;
            esac
        fi
    elif tun_builtin_config; then
        set_tun_reason builtin
    elif _tr_ko=$(system_tun_ko) && { sys modprobe tun >/dev/null 2>&1 || sys insmod "$_tr_ko" >/dev/null 2>&1; } && tun_loaded; then
        log "loaded the system's tun module $_tr_ko"
        set_tun_reason system_module
    else
        load_tun_module
    fi
    if [ ! -c "$KT_ROOT/dev/net/tun" ]; then
        mkdir -p "$KT_ROOT/dev/net" 2>/dev/null
        sys mknod "$KT_ROOT/dev/net/tun" c 10 200 2>/dev/null
    fi
    tun_loaded && [ -c "$KT_ROOT/dev/net/tun" ] && [ -r "$KT_ROOT/dev/net/tun" ] && [ -w "$KT_ROOT/dev/net/tun" ]
}

# kmod_custom_store FILE SHOWN stores the user's own tun.ko FILE (SHOWN:
# its path as the user sees it, below /mnt/us): only a kernel module whose
# vermagic and CRCs fit this kernel (ko_fits). It goes to KMOD_CUSTOM_DIR
# with its SHA-256, the /proc/version of this Kindle, its vermagic and its
# path, and tun_module becomes custom. Prints ok or the reason (missing,
# notelf, vermagic, crc, failed).
kmod_custom_store() {
    _kc_src=$1
    if [ ! -f "$_kc_src" ] || [ -L "$_kc_src" ]; then echo missing; return 1; fi
    _kc_fit=$(ko_fits "$_kc_src")
    if [ "$_kc_fit" != ok ]; then echo "$_kc_fit"; return 1; fi
    _kc_new=$KMOD_CUSTOM_DIR.new
    rm -rf "$_kc_new"
    if mkdir -p "$_kc_new" && cp "$_kc_src" "$_kc_new/tun.ko" &&
        sha256_of "$_kc_new/tun.ko" >"$_kc_new/sha256" &&
        cat "$KT_ROOT/proc/version" >"$_kc_new/proc_version" &&
        ko_vermagic "$_kc_new/tun.ko" >"$_kc_new/vermagic" &&
        echo "$2" >"$_kc_new/source" &&
        [ "$(sha256_of "$_kc_src")" = "$(cat "$_kc_new/sha256")" ] &&
        rm -rf "$KMOD_CUSTOM_DIR" && mv "$_kc_new" "$KMOD_CUSTOM_DIR" &&
        set_setting tun_module custom; then
        log "kmod: own tun.ko stored from $2"
        echo ok
        return 0
    fi
    rm -rf "$_kc_new"
    echo failed
    return 1
}

# netfilter_present returns 0 if the kernel has iptables (Kindle 8 with
# Linux 3.10 has no netfilter at all: then there is no firewall to open).
netfilter_present() {
    [ -n "${KT_STUBS:-}" ] && [ -x "$KT_STUBS/iptables" ] && [ ! -e "$KT_ROOT/proc/net/no_netfilter" ] && return 0
    command -v iptables >/dev/null 2>&1 || return 1
    [ -e "$KT_ROOT/proc/net/ip_tables_names" ] && return 0
    sys iptables -L INPUT -n >/dev/null 2>&1
}

# kmod_base_url prints the folder of the module index: the setting
# kmod_url, else the release of the installed package version.
kmod_base_url() {
    _ku=$(get kmod_url)
    if [ -n "$_ku" ]; then echo "${_ku%/}"; else echo "$KMOD_RELEASES_URL/v$(package_version)"; fi
}

# ---------------------------------------------------------------- downloads

sha256_of() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | awk '{print $1}'
    elif command -v busybox >/dev/null 2>&1; then
        busybox sha256sum "$1" | awk '{print $1}'
    elif command -v openssl >/dev/null 2>&1; then
        openssl dgst -sha256 "$1" | awk '{print $NF}'
    fi
}

# fetch URL FILE downloads URL to FILE. file:///PATH copies PATH (tests,
# or an index on USB storage).
#
# The download program gets no stdout: when a time limit (run_limited)
# ends the caller inside $(...), a download that still waits (a name that
# never resolves, as in the emulator without network) must not keep the
# pipe open, or the caller waits for it after all. A connection gets 20 s
# (curl: name lookup included); a slow transfer of the 33 MB archive is
# not limited.
fetch() {
    case "$1" in
        file:///*) cp "${1#file://}" "$2" 2>/dev/null; return ;;
    esac
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --retry 2 --connect-timeout 20 -o "$2" "$1" </dev/null >/dev/null
    else
        wget -q -T 20 -O "$2" "$1" </dev/null >/dev/null
    fi
}

# pinned_version and pinned_sha256 read tailscale.version from the package.
pinned_version() {
    sed -n 's/^version=//p' "$PKG_DIR/tailscale.version" | tr -d '\r'
}
pinned_sha256() {
    sed -n 's/^sha256_arm=//p' "$PKG_DIR/tailscale.version" | tr -d '\r'
}

# install_from_tgz TGZ SHA256 checks TGZ against SHA256 and installs its
# programs. The old programs stay as .bak files.
install_from_tgz() {
    _tgz=$1
    _want=$2
    _got=$(sha256_of "$_tgz")
    if [ -z "$_want" ] || [ "$_got" != "$_want" ]; then
        log "checksum mismatch for $_tgz"
        msg checksum_wrong_nothing_was_changed
        return 1
    fi
    _stage=$DATA_DIR/.staging
    rm -rf "$_stage"
    mkdir -p "$_stage" || return 1
    if ! tar -xzf "$_tgz" -C "$_stage" 2>/dev/null; then
        rm -rf "$_stage"
        msg archive_is_damaged
        return 1
    fi
    _new_ts=$(find "$_stage" -type f -name tailscale | head -n 1)
    _new_tsd=$(find "$_stage" -type f -name tailscaled | head -n 1)
    if [ -z "$_new_ts" ] || [ -z "$_new_tsd" ]; then
        rm -rf "$_stage"
        msg archive_has_no_tailscale_programs
        return 1
    fi
    install_pair "$_new_ts" "$_new_tsd"
    _rc=$?
    rm -rf "$_stage"
    return $_rc
}

# ---------------------------------------------------------------- versions
#
# The programs in use are in BIN_DIR. Older versions are kept in
# VERSIONS_DIR/<version>/ for a rollback; KEEP_VERSIONS of them stay.

VERSIONS_DIR=$DATA_DIR/versions
KEEP_VERSIONS=2
# SHA-256 of the programs in use, written when they are installed (version,
# tailscale, tailscaled); a kept version keeps its file in VERSIONS_DIR.
PROG_SUMS=$BIN_DIR/programs.sha256
UPDATE_LOG=$STATE_DIR/update.log
UPDATE_STAMP=$STATE_DIR/update.checked

# version_of TS prints the version of a tailscale program, or nothing.
version_of() {
    "$1" version 2>/dev/null | head -n 1 | sed -n 's/^\([0-9][0-9.]*\).*/\1/p'
}

current_version() {
    version_of "$TS"
}

# version_gt A B returns 0 if version A is newer than B (numeric parts).
version_gt() {
    _a=$1.
    _b=$2.
    while [ -n "$_a" ] || [ -n "$_b" ]; do
        _x=${_a%%.*}
        _y=${_b%%.*}
        _a=${_a#*.}
        _b=${_b#*.}
        [ "${_x:-0}" -gt "${_y:-0}" ] && return 0
        [ "${_x:-0}" -lt "${_y:-0}" ] && return 1
        [ "$_a" = "$_x" ] && _a=""
        [ "$_b" = "$_y" ] && _b=""
    done
    return 1
}

# valid_version V returns 0 for a plain version like 1.106.4.
valid_version() {
    case "$1" in
        ""|.*|*.|*..*|*[!0-9.]*) return 1 ;;
    esac
    return 0
}

# kept_versions prints the versions in VERSIONS_DIR, newest first.
kept_versions() {
    for _d in "$VERSIONS_DIR"/*; do
        [ -f "$_d/tailscale" ] && [ -f "$_d/tailscaled" ] && echo "${_d##*/}"
    done | sort -t. -k1,1nr -k2,2nr -k3,3nr
}

update_log() {
    mkdir -p "$STATE_DIR"
    roll_log "$UPDATE_LOG"
    echo "$(date '+%Y-%m-%d %H:%M') $1" >>"$UPDATE_LOG"
    log "update: $1"
}

# archive_current moves the programs in use (and their SHA-256 record) to
# VERSIONS_DIR/<version>.
archive_current() {
    [ -f "$TS" ] && [ -f "$TSD" ] || return 0
    _cv=$(current_version)
    [ -n "$_cv" ] || { rm -f "$TS" "$TSD" "$PROG_SUMS"; return 0; }
    mkdir -p "$VERSIONS_DIR/$_cv" || return 1
    mv -f "$TS" "$VERSIONS_DIR/$_cv/tailscale" &&
        mv -f "$TSD" "$VERSIONS_DIR/$_cv/tailscaled" || return 1
    if [ -f "$PROG_SUMS" ]; then mv -f "$PROG_SUMS" "$VERSIONS_DIR/$_cv/programs.sha256"; fi
    return 0
}

# programs_record writes PROG_SUMS for the programs in use: their version
# and the SHA-256 of both files.
programs_record() {
    _rv=$(version_of "$TS")
    [ -n "$_rv" ] || return 1
    printf 'version %s\ntailscale %s\ntailscaled %s\n' "$_rv" "$(sha256_of "$TS")" "$(sha256_of "$TSD")" >"$PROG_SUMS.new" &&
        mv -f "$PROG_SUMS.new" "$PROG_SUMS"
}

# programs_state prints ok, missing (no programs) or broken: a program is
# missing, does not run, reports another version than at its install, or
# its SHA-256 differs from the one recorded at the install (PROG_SUMS).
# Hashing both programs (about 70 MB) takes about 1 s in the emulator of a
# Paperwhite 4; the answer is kept in RUN_DIR/progcheck for the same files
# (inode, size and time) and the same app session (AK_TOKEN), so the app
# hashes at most once per opening. Programs installed before 0.12.1 have no
# record yet: if they run, they are taken as they are and recorded now.
programs_state() {
    if [ ! -f "$TS" ] && [ ! -f "$TSD" ]; then echo missing; return 0; fi
    if [ ! -f "$TS" ] || [ ! -f "$TSD" ]; then echo broken; return 0; fi
    # shellcheck disable=SC2012 # two fixed paths; ls -lin is the fingerprint
    _pk="$(ls -lin "$TS" "$TSD" 2>/dev/null | tr -s ' ' | tr '\n' '|')${AK_TOKEN:-}"
    if [ -f "$RUN_DIR/progcheck" ] && [ "$(head -n 1 "$RUN_DIR/progcheck")" = "$_pk" ]; then
        sed -n 2p "$RUN_DIR/progcheck"
        return 0
    fi
    _ps=ok
    _pv=$(version_of "$TS")
    if [ -z "$_pv" ] || ! "$TSD" --version >/dev/null 2>&1; then
        _ps=broken
    elif [ -f "$PROG_SUMS" ]; then
        if [ "$(sed -n 's/^version //p' "$PROG_SUMS")" != "$_pv" ] ||
            [ "$(sed -n 's/^tailscale //p' "$PROG_SUMS")" != "$(sha256_of "$TS")" ] ||
            [ "$(sed -n 's/^tailscaled //p' "$PROG_SUMS")" != "$(sha256_of "$TSD")" ]; then
            _ps=broken
        fi
    else
        programs_record
    fi
    [ "$_ps" = ok ] || log "programs: damaged (version ${_pv:-none})"
    mkdir -p "$RUN_DIR"
    printf '%s\n%s\n' "$_pk" "$_ps" >"$RUN_DIR/progcheck"
    echo "$_ps"
}

# prune_versions keeps the KEEP_VERSIONS newest versions and deletes the rest.
prune_versions() {
    _cv=$(current_version)
    _k=0
    for _v in $(kept_versions); do
        if [ "$_v" = "$_cv" ]; then
            rm -rf "${VERSIONS_DIR:?}/$_v"
            continue
        fi
        _k=$((_k + 1))
        [ "$_k" -gt "$KEEP_VERSIONS" ] && rm -rf "${VERSIONS_DIR:?}/$_v"
    done
    rm -f "$BIN_DIR"/*.bak
}

# install_pair TS TSD makes two new programs the programs in use. It checks
# first that they run on this Kindle. The old ones go to VERSIONS_DIR.
install_pair() {
    mkdir -p "$BIN_DIR" || return 1
    rm -f "$BIN_DIR/tailscale.new" "$BIN_DIR/tailscaled.new"
    if ! cp "$1" "$BIN_DIR/tailscale.new" || ! cp "$2" "$BIN_DIR/tailscaled.new"; then
        rm -f "$BIN_DIR/tailscale.new" "$BIN_DIR/tailscaled.new"
        return 1
    fi
    chmod 755 "$BIN_DIR/tailscale.new" "$BIN_DIR/tailscaled.new" 2>/dev/null
    if [ -z "$(version_of "$BIN_DIR/tailscale.new")" ]; then
        rm -f "$BIN_DIR/tailscale.new" "$BIN_DIR/tailscaled.new"
        log "new programs do not run"
        return 1
    fi
    archive_current || return 1
    mv -f "$BIN_DIR/tailscale.new" "$TS" && mv -f "$BIN_DIR/tailscaled.new" "$TSD" || return 1
    programs_record
    log "installed $(current_version)"
    return 0
}

# restore_version V makes the kept version V the programs in use.
restore_version() {
    [ -f "$VERSIONS_DIR/$1/tailscale" ] && [ -f "$VERSIONS_DIR/$1/tailscaled" ] || return 1
    _from=$VERSIONS_DIR/.restore.$$
    rm -rf "$_from"
    mv "$VERSIONS_DIR/$1" "$_from" || return 1
    if archive_current; then
        mv -f "$_from/tailscale" "$TS" && mv -f "$_from/tailscaled" "$TSD"
        _rc=$?
        # the record from its install, so a kept version is checked too
        if [ "$_rc" = 0 ] && [ -f "$_from/programs.sha256" ]; then mv -f "$_from/programs.sha256" "$PROG_SUMS"
        elif [ "$_rc" = 0 ]; then programs_record; fi
    else
        _rc=1
    fi
    rm -rf "$_from"
    return $_rc
}

# adopt_existing copies programs of the pinned version from older Tailscale
# setups, so no download is needed.
adopt_existing() {
    _want=$(pinned_version)
    for _d in "$KT_ROOT/mnt/us/extensions/tailscale/bin" \
              "$KT_ROOT/mnt/us/tailscale/bin" \
              "$KT_ROOT/mnt/us/koreader/plugins/tailscale.koplugin/bin"; do
        [ -f "$_d/tailscale" ] && [ -f "$_d/tailscaled" ] || continue
        _have=$("$_d/tailscale" version 2>/dev/null | head -n 1)
        [ "$_have" = "$_want" ] || continue
        if install_pair "$_d/tailscale" "$_d/tailscaled"; then
            log "adopted programs from $_d"
            return 0
        fi
    done
    return 1
}

# install_pinned installs the pinned version: already present, adopted, from
# an archive on USB storage, or downloaded.
install_pinned() {
    _ver=$(pinned_version)
    if binaries_ok && [ "$("$TS" version 2>/dev/null | head -n 1)" = "$_ver" ]; then
        return 0
    fi
    adopt_existing && return 0
    _local=$DATA_DIR/tailscale_${_ver}_arm.tgz
    if [ -f "$_local" ]; then
        install_from_tgz "$_local" "$(pinned_sha256)" && rm -f "$_local" && return 0
    fi
    download_and_install "$_ver" "$(pinned_sha256)"
}

# download_and_install VERSION SHA256 downloads one release. An empty SHA256
# means: read the checksum that Tailscale publishes next to the archive.
download_and_install() {
    _ver=$1
    _sum=$2
    if [ "$(free_kb "$KT_ROOT/mnt/us")" -lt "$MIN_FREE_KB" ]; then
        msg not_enough_free_space_170
        return 1
    fi
    _tgz=$DATA_DIR/.download.tgz
    msg downloading_tailscale_about_33_mb "$_ver"
    if [ -z "$_sum" ]; then
        if ! fetch "$PKGS_URL/tailscale_${_ver}_arm.tgz.sha256" "$_tgz.sha256"; then
            msg download_failed_check_wi_fi
            return 1
        fi
        _sum=$(awk 'NR==1 {print tolower($1)}' "$_tgz.sha256")
        rm -f "$_tgz.sha256"
        case "$_sum" in *[!0-9a-f]*|"") _sum="" ;; esac
        [ ${#_sum} -eq 64 ] || _sum=""
    fi
    if ! fetch "$PKGS_URL/tailscale_${_ver}_arm.tgz" "$_tgz"; then
        rm -f "$_tgz"
        msg download_failed_check_wi_fi
        return 1
    fi
    install_from_tgz "$_tgz" "$_sum"
    _rc=$?
    rm -f "$_tgz"
    return $_rc
}

# latest_version prints the newest stable version on pkgs.tailscale.com and
# remembers it in RUN_DIR for latest_version_cached.
latest_version() {
    _json=$RUN_DIR/.versions.json
    mkdir -p "$RUN_DIR"
    fetch "$PKGS_URL/?mode=json" "$_json" || { rm -f "$_json"; return 1; }
    _lv=$(sed -n 's/.*"TarballsVersion"[[:space:]]*:[[:space:]]*"\([0-9.]*\)".*/\1/p' "$_json" | head -n 1)
    rm -f "$_json"
    valid_version "$_lv" || return 1
    echo "$_lv" >"$RUN_DIR/latest-version"
    echo "$_lv"
}

latest_version_cached() {
    cat "$RUN_DIR/latest-version" 2>/dev/null || latest_version
}

# remote_versions prints recent stable Tailscale versions, newest first,
# from the GitHub releases of tailscale/tailscale. Stable versions have an
# even minor number. The list is cached for one hour.
remote_versions() {
    _cache=$RUN_DIR/remote-versions
    if [ -f "$_cache" ] && [ -n "$(find "$_cache" -mmin -60 2>/dev/null)" ]; then
        cat "$_cache"
        return 0
    fi
    _json=$RUN_DIR/.releases.json
    mkdir -p "$RUN_DIR"
    fetch "https://api.github.com/repos/tailscale/tailscale/releases?per_page=12" "$_json" || { rm -f "$_json"; return 1; }
    tr ',' '\n' <"$_json" | sed -n 's/.*"tag_name"[[:space:]]*:[[:space:]]*"v\([0-9.]*\)".*/\1/p' |
        awk -F. '$2 % 2 == 0' | head -n 8 >"$_cache"
    rm -f "$_json"
    cat "$_cache"
}

# ---------------------------------------------------------------- KOReader

KO_DIR=$KT_ROOT/mnt/us/koreader
KO_SETTINGS=$KO_DIR/settings.reader.lua
KO_BACKUP_DIR=$DATA_DIR/koreader-backup
KO_PREV=$KO_BACKUP_DIR/proxy.prev
KO_KEEP_BACKUPS=5

koreader_installed() {
    [ -x "$KO_DIR/luajit" ] && [ -f "$KO_DIR/frontend/dump.lua" ]
}

koreader_running() {
    sys ps w 2>/dev/null | grep -q "[r]eader\.lua"
}

# ko_lua ARGS runs app/koreader-proxy.lua with KOReader's luajit in the
# KOReader folder.
ko_lua() {
    (cd "$KO_DIR" && ./luajit "$PKG_DIR/app/koreader-proxy.lua" "$KO_SETTINGS" "$@")
}

# koreader_proxy_state prints one word: missing, running, on, off or other.
# on: the proxy of this package is set and turned on. other: another proxy.
koreader_proxy_state() {
    koreader_installed || { echo missing; return; }
    _ks=$(ko_lua status 2>/dev/null)
    _en=$(echo "$_ks" | sed -n 's/^enabled=//p')
    _px=$(echo "$_ks" | sed -n 's/^proxy=s://p')
    if [ "$_en" = true ] && [ "$_px" = "http://$(get proxy)" ]; then
        echo on
    elif [ "$_en" = true ]; then
        echo other
    else
        echo off
    fi
}

# koreader_backup copies the KOReader settings file with a time stamp and
# keeps the newest KO_KEEP_BACKUPS copies.
koreader_backup() {
    [ -f "$KO_SETTINGS" ] || return 0
    mkdir -p "$KO_BACKUP_DIR" || return 1
    cp -p "$KO_SETTINGS" "$KO_BACKUP_DIR/settings.reader.lua.$(date +%Y%m%d-%H%M%S)" || return 1
    for _f in "$KO_BACKUP_DIR"/settings.reader.lua.*; do
        [ -f "$_f" ] && echo "$_f"
    done | sort -r | tail -n +$((KO_KEEP_BACKUPS + 1)) | while read -r _old; do rm -f "$_old"; done
}

# valid_probe_url URL returns 0 for a plain http or https URL without
# spaces, quotes or shell characters.
valid_probe_url() {
    case "$1" in
        http://?*|https://?*) ;;
        *) return 1 ;;
    esac
    case "$1" in *[!A-Za-z0-9._~:/?#@!\&*+,=%-]*) return 1 ;; esac
    [ "${#1}" -le 300 ]
}

# probe URL prints the HTTP status code of URL, fetched through the local
# Tailscale proxy. 000 means: not reached.
probe() {
    valid_probe_url "$1" || { echo 000; return 1; }
    _code=$(curl -s -o /dev/null -m 15 -x "http://$(get proxy)" -w '%{http_code}' "$1" 2>/dev/null)
    echo "${_code:-000}"
}

# ---------------------------------------------------------------- login links
#
# tailscale up prints the login link of the control server: Tailscale
# (login.tailscale.com) or the server of --login-server in extra_up_args
# (Headscale, for example). Only links to these servers are shown, made
# into a short link or followed.

# login_server prints the URL of --login-server in extra_up_args, or nothing.
login_server() {
    get extra_up_args | awk '{ for (i = 1; i <= NF; i++) {
        if ($i ~ /^--login-server=/) { sub(/^--login-server=/, "", $i); print $i; exit }
        if ($i == "--login-server" && i < NF) { print $(i + 1); exit } } }'
}

# login_origins prints the origins (scheme://host[:port]) a login link may
# point to, one per line: login.tailscale.com, and the configured login
# server, if there is one.
login_origins() {
    echo https://login.tailscale.com
    _lsv=$(login_server)
    case "$_lsv" in http://?*|https://?*) ;; *) return 0 ;; esac
    _lso=${_lsv#*://}
    _lso=${_lso%%/*}
    case "$_lso" in ""|*[!A-Za-z0-9.:-]*) return 0 ;; esac
    echo "${_lsv%%://*}://$_lso"
}

# valid_login_url URL returns 0 if URL is a login link to one of the
# login_origins: the origin, "/", then only A-Z a-z 0-9 / _ . ~ -, at most
# 300 bytes.
valid_login_url() {
    [ "${#1}" -le 300 ] || return 1
    for _lvo in $(login_origins); do
        case "$1" in
            "$_lvo"/?*)
                case "${1#"$_lvo"/}" in *[!A-Za-z0-9/_.~-]*) return 1 ;; esac
                return 0 ;;
        esac
    done
    return 1
}

# login_host_of URL prints host[:port] of a URL (the target that the app
# shows next to a login link).
login_host_of() {
    _lh=${1#*://}
    echo "${_lh%%/*}"
}

# ---------------------------------------------------------------- short link
#
# For a login without a phone camera: on request, the app makes a short
# link in the Wi-Fi, the fixed address http://<Wi-Fi address>:8765/tslogin
# (SL_PATH; the next free port up to 8768 if 8765 is taken), that leads
# once to the login link (302); every other path gets 404. The controller
# (launch.sh shortlink-serve) runs a listener on the Wi-Fi address only
# (busybox tcpsvd with app/shortlink-http.sh) and opens the port in the
# firewall for the own subnet only. Everything ends after SL_TTL seconds,
# after the first use, when the app closes, when the login is done, or on
# "End link". A controller that was killed is cleaned up by
# shortlink_reap (status, start, stop, every request). The state is in
# tmpfs, the firewall rule in memory: a restart leaves nothing.
#
# The address has no secret: the login itself (the user signs in to the
# own Tailscale account) and the confirmation on the Kindle protect it.
# A used link puts the Kindle into "confirm the account" (LOGIN_CONFIRM_FILE,
# kept across restarts): someone in the same Wi-Fi who opens the link first
# can log the Kindle into their own account only. Until the user confirms
# the account on the Kindle, tailscaled refuses incoming connections
# (--shields-up), the tailnet DNS is not used, and a connection is ended
# at once (login_confirm_hold): the Kindle is in no tailnet the user did
# not see.

SL_DIR=$RUN_DIR/shortlink
LOGIN_CONFIRM_FILE=$STATE_DIR/login-confirm
SL_PORT=${KTS_SL_PORT:-8765}
SL_TTL=${KTS_SL_TTL:-300}
SL_IF=${KTS_SL_IF:-wlan0}
# the one path that leads to the login (any case, with or without a "/")
SL_PATH=tslogin

# valid_ipv4 IP returns 0 for four numbers 0-255.
valid_ipv4() {
    echo "$1" | awk -F. 'NF != 4 { exit 1 } { for (i = 1; i <= 4; i++) if ($i !~ /^[0-9]+$/ || $i > 255 || length($i) > 3) exit 1 }'
}

# ip_net IP PREFIX prints the network address (octet by octet: busybox ash
# on a Kindle computes with 32-bit signed numbers).
ip_net() {
    echo "$1" | awk -F. -v p="$2" '{ o = ""
        for (i = 1; i <= 4; i++) { b = p - (i - 1) * 8
            if (b >= 8) v = $i; else if (b <= 0) v = 0; else { k = 2 ^ (8 - b); v = $i - $i % k }
            o = o (i > 1 ? "." : "") v }
        print o }'
}

# ip_in_net IP NET PREFIX returns 0 if IP is in NET/PREFIX.
ip_in_net() {
    valid_ipv4 "$1" && [ "$(ip_net "$1" "$3")" = "$2" ]
}

# mask_prefix 255.255.255.0 prints 24.
mask_prefix() {
    echo "$1" | awk -F. '{ n = 0; for (i = 1; i <= 4; i++) { v = $i; while (v > 0) { n += v % 2; v = int(v / 2) } } print n }'
}

# private_ipv4 IP returns 0 for an address of a home or office network
# (10/8, 172.16/12, 192.168/16).
private_ipv4() {
    case "$1" in
        10.*|192.168.*) return 0 ;;
        172.*) _pa=${1#172.}; _pa=${_pa%%.*}; [ "$_pa" -ge 16 ] && [ "$_pa" -le 31 ] ;;
        *) return 1 ;;
    esac
}

# wifi_addr prints "IP PREFIX" of the Wi-Fi interface (SL_IF), or returns
# 1 if it has no private IPv4 address in a network of /16 to /30.
wifi_addr() {
    _wa=$(sys ip -4 -o addr show dev "$SL_IF" 2>/dev/null |
        sed -n 's/.* inet \([0-9.]*\)\/\([0-9]*\).*/\1 \2/p' | head -n 1)
    if [ -z "$_wa" ]; then
        _wi=$(sys ifconfig "$SL_IF" 2>/dev/null)
        _wip=$(printf '%s\n' "$_wi" | sed -n 's/.*inet addr: *\([0-9.]*\).*/\1/p' | head -n 1)
        _wm=$(printf '%s\n' "$_wi" | sed -n 's/.*Mask: *\([0-9.]*\).*/\1/p' | head -n 1)
        [ -n "$_wip" ] && valid_ipv4 "$_wm" && _wa="$_wip $(mask_prefix "$_wm")"
    fi
    _wip=${_wa% *}
    _wp=${_wa#* }
    valid_ipv4 "$_wip" && private_ipv4 "$_wip" || return 1
    case "$_wp" in ""|*[!0-9]*) return 1 ;; esac
    [ "$_wp" -ge 16 ] && [ "$_wp" -le 30 ] || return 1
    echo "$_wip $_wp"
}

# sl_get NAME prints a value of the short link (SL_DIR/NAME).
sl_get() { head -n 1 "$SL_DIR/$1" 2>/dev/null; }

# sl_rule -I|-D|-C IF NET PREFIX IP PORT: the firewall rule of the short
# link: TCP to IP:PORT on IF, only from NET/PREFIX.
sl_rule() {
    sys iptables "$1" INPUT -i "$2" -p tcp -s "$3/$4" -d "$5" --dport "$6" -j ACCEPT 2>/dev/null
}

# sl_unfirewall removes the rule of the short link as often as it is there.
sl_unfirewall() {
    [ "$(sl_get rule)" = 1 ] || return 0
    _sun=0
    while sl_rule -D "$SL_IF" "$(sl_get net)" "$(sl_get prefix)" "$(sl_get ip)" "$(sl_get port)" && [ "$_sun" -lt 10 ]; do
        _sun=$((_sun + 1))
    done
    rm -f "$SL_DIR/rule"
    log "shortlink: firewall rule removed"
}

# sl_pid_ok FILE returns 0 if the PID in FILE runs.
sl_pid_ok() {
    _spo=$(head -n 1 "$1" 2>/dev/null)
    case "$_spo" in ""|*[!0-9]*) return 1 ;; esac
    kill -0 "$_spo" 2>/dev/null
}

# stopping_now returns 0 while "launch.sh stop" ends tailscaled: the PID in
# RUN_DIR/stopping runs, and it is launch.sh (PIDs are used again).
stopping_now() {
    sl_pid_ok "$RUN_DIR/stopping" || return 1
    case "$(tr '\000' ' ' <"/proc/$(head -n 1 "$RUN_DIR/stopping")/cmdline" 2>/dev/null)" in
        *launch.sh*) return 0 ;;
    esac
    return 1
}

# sl_alive returns 0 while the controller of the short link runs.
sl_alive() { sl_pid_ok "$SL_DIR/pid"; }

# sl_listener_stop ends the listener and removes the firewall rule; the
# result STATE (expired, used, closed, login, wifi, error) stays for the
# app. Safe to call more than once and from any process. The file "ticket"
# exists while the link may still be used: the first request to SL_PATH
# takes it (mv), so the link leads to the login once.
sl_listener_stop() {
    [ -d "$SL_DIR" ] || return 0
    if sl_pid_ok "$SL_DIR/tcpsvd.pid"; then
        kill "$(sl_get tcpsvd.pid)" 2>/dev/null
        log "shortlink: listener ended ($1)"
    fi
    rm -f "$SL_DIR/tcpsvd.pid"
    sl_unfirewall
    case "$(sl_get state)" in starting|ready) echo "$1" >"$SL_DIR/state" ;; esac
    rm -f "$SL_DIR/ticket"
}

# shortlink_reap cleans up after a controller that ended without doing it
# (killed with SIGKILL, for example): listener, firewall rule, ticket.
shortlink_reap() {
    [ -d "$SL_DIR" ] || return 0
    sl_alive && return 0
    [ -f "$SL_DIR/tcpsvd.pid" ] || [ -f "$SL_DIR/rule" ] || [ -f "$SL_DIR/ticket" ] || return 0
    log "shortlink: the controller is gone; cleaning up"
    sl_listener_stop closed
}

# shortlink_close [REASON] asks the controller to end the link (Close link,
# stop, sign out) and cleans up itself if it does not within 3 s.
shortlink_close() {
    [ -d "$SL_DIR" ] || return 0
    sl_alive || { shortlink_reap; return 0; }
    case "$(sl_get state)" in starting|ready) ;; *) return 0 ;; esac
    echo "${1:-closed}" >"$SL_DIR/close"
    _scn=0
    while [ -f "$SL_DIR/tcpsvd.pid" ] && [ "$_scn" -lt 6 ]; do
        sys usleep 500000 2>/dev/null || sleep 1
        _scn=$((_scn + 1))
    done
    sl_listener_stop "${1:-closed}"
}

# shortlink_fields prints the field "short" of the app status: state,
# link, id (the end time of this link: the page tells two links at the
# same address apart), seconds left, target host of the link.
shortlink_fields() {
    _sfs=$(sl_get state)
    _sfl=""
    _sfleft=0
    if [ "$_sfs" = ready ]; then
        _sfl="http://$(sl_get ip):$(sl_get port)/$SL_PATH"
        _sfleft=$(($(sl_get expires) - $(date +%s)))
        [ "$_sfleft" -ge 0 ] || _sfleft=0
    fi
    printf '"short":{"state":%s,"link":%s,"id":%s,"left":%s,"host":%s,"reason":%s}' \
        "$(json_str "$_sfs")" "$(json_str "$_sfl")" \
        "$(json_str "$([ "$_sfs" = ready ] && sl_get expires)")" "$_sfleft" \
        "$(json_str "$(sl_get host)")" "$(json_str "$(sl_get reason)")"
}

# ---------------------------------------------------------------- account confirmation

# login_confirm_state prints "" (nothing to confirm), "pending" (a short
# link was used, the login is not done yet) or "ask" (logged in; the app
# asks whether the account is the user's).
login_confirm_state() {
    [ -f "$LOGIN_CONFIRM_FILE" ] || return 0
    if grep -q '^held=1' "$LOGIN_CONFIRM_FILE"; then echo ask; else echo pending; fi
}

# login_confirm_field NAME prints login or tailnet of the held login.
login_confirm_field() {
    sed -n "s/^$1=//p" "$LOGIN_CONFIRM_FILE" 2>/dev/null | head -n 1
}

# login_dns_off: while a login waits for the confirmation, the Kindle does
# not ask the tailnet's resolver (100.100.100.100, set by dns_apply in
# launch.sh when TUN started): the Wi-Fi resolver file comes back.
login_dns_off() {
    _ldr=$KT_ROOT/var/run/resolv.conf
    [ -f "$RUN_DIR/resolv.wifi" ] && grep -q "^nameserver 100\.100\.100\.100" "$_ldr" 2>/dev/null || return 0
    cat "$RUN_DIR/resolv.wifi" >"$_ldr" && rm -f "$RUN_DIR/resolv.wifi"
    log "dns: wifi resolver restored (login waits for confirmation)"
}

# login_confirm_start marks that the login link went over the Wi-Fi: from
# now on the login waits for the user's confirmation, and tailscaled
# accepts no incoming connections.
login_confirm_start() {
    mkdir -p "$STATE_DIR"
    [ -f "$LOGIN_CONFIRM_FILE" ] || echo "since=$(date +%s)" >"$LOGIN_CONFIRM_FILE"
    chmod 600 "$LOGIN_CONFIRM_FILE" 2>/dev/null
    run_limited 15 ts set --shields-up=true </dev/null >/dev/null 2>&1
    login_dns_off
    log "login: confirmation needed (login link went over the Wi-Fi), shields up"
}

# json_text_field JSON KEY prints the first string value of "KEY" in JSON
# (letters, digits and . _ @ + - only: the names shown on the screen).
json_text_field() {
    printf '%s\n' "$1" | sed -n "s/.*\"$2\"[[:space:]]*:[[:space:]]*\"\\([A-Za-z0-9._@+ -]*\\)\".*/\\1/p" | head -n 1
}

# login_confirm_hold: while a confirmation is due and tailscaled reached
# Running, note the account and the tailnet and disconnect at once
# (tailscale down keeps the login). Returns 0 if it disconnected.
login_confirm_hold() {
    [ -f "$LOGIN_CONFIRM_FILE" ] || return 1
    _lch=$(self_status)
    [ "$(state_of "$_lch")" = Running ] || return 1
    run_limited 20 ts down </dev/null >/dev/null 2>&1
    login_dns_off
    # The login name of the own user: the entry of "User" with the UserID
    # of Self. The JSON of status --json lists it after "User": {.
    _lcu=$(printf '%s\n' "$_lch" | sed -n 's/.*"UserID"[[:space:]]*:[[:space:]]*\([0-9]*\).*/\1/p' | head -n 1)
    _lcl=$(printf '%s\n' "$_lch" | awk -v id="$_lcu" '
        /"User"[[:space:]]*:/ { u = 1 }
        u && $0 ~ "\"ID\"[[:space:]]*:[[:space:]]*" id "[,}]?[[:space:]]*$" { m = 1 }
        u && m && /"LoginName"/ { sub(/.*"LoginName"[[:space:]]*:[[:space:]]*"/, ""); sub(/".*/, ""); print; exit }')
    case "$_lcl" in *[!A-Za-z0-9._@+-]*) _lcl="" ;; esac
    _lct=$(printf '%s\n' "$_lch" | awk '/"CurrentTailnet"/ { c = 1 } c && /"Name"/ { sub(/.*"Name"[[:space:]]*:[[:space:]]*"/, ""); sub(/".*/, ""); print; exit }')
    case "$_lct" in *[!A-Za-z0-9._@+-]*) _lct="" ;; esac
    {
        grep '^since=' "$LOGIN_CONFIRM_FILE"
        echo "held=1"
        echo "login=$_lcl"
        echo "tailnet=$_lct"
        echo "dns=$(json_text_field "$_lch" MagicDNSSuffix)"
    } >"$LOGIN_CONFIRM_FILE.new" && mv -f "$LOGIN_CONFIRM_FILE.new" "$LOGIN_CONFIRM_FILE"
    rm -f "$LOGIN_URL_FILE"
    log "login: logged in as ${_lcl:-?} (tailnet ${_lct:-?}); disconnected until the user confirms"
    return 0
}
