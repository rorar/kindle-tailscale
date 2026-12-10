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
AK_DEFAULTS="hostname=kindle mode=auto tun_dns=on proxy=127.0.0.1:1055 ssh=off taildrop_dir=/mnt/us/taildrop taildrop_note=show kmod_url= no_logs=off lang=auto quick_actions=off auto_update=weekly onboarding=new expiry_note=show extra_up_args="

# The quick actions: one scriptlet each, package/scriptlets/kts-<name>.sh.
AK_QUICK_ACTIONS="start stop status taildrop update autostart-on autostart-off"

# The middle comment lines of the autostart job. With these lines the kit
# writes byte for byte the job of kindle-tailscale 0.7 and earlier, so
# existing jobs stay valid (tests/fixtures/kts-autostart.conf).
AK_AUTOSTART_NOTE='# Written by the scriptlet "Tailscale Autostart on". Remove it with
# "Tailscale Autostart off". Emergency stop: create the file'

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
            # the one-time note about the Taildrop folder of old installs
            case "$2" in show|done) ;; *) return 1 ;; esac ;;
        kmod_url)
            # where the module index is; empty: the release of this version
            valid_kmod_url "$2" || return 1 ;;
        extra_up_args)
            case "$2" in *[!A-Za-z0-9=._,:/\ -]*) return 1 ;; esac ;;
        auto_update)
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

# valid_taildrop_dir PATH returns 0 for a folder below /mnt/us with only
# A-Z a-z 0-9 . _ - / in its name and without "..".
valid_taildrop_dir() {
    case "$1" in
        /mnt/us/?*) ;;
        *) return 1 ;;
    esac
    case "$1" in *[!A-Za-z0-9._/-]*|*..*|*//*) return 1 ;; esac
    [ "${#1}" -le 200 ]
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
kernel_ok() {
    _rel=$(sys uname -r 2>/dev/null)
    _maj=${_rel%%.*}
    _rest=${_rel#*.}
    _min=${_rest%%[!0-9]*}
    case "$_maj$_min" in ""|*[!0-9]*) return 1 ;; esac
    [ "$_maj" -gt "$MIN_KERNEL_MAJOR" ] && return 0
    [ "$_maj" -eq "$MIN_KERNEL_MAJOR" ] && [ "$_min" -ge "$MIN_KERNEL_MINOR" ]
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

# require_runtime prints a message and returns 1 if this Kindle cannot run
# Tailscale.
require_runtime() {
    if ! kernel_ok; then
        msg kernel_is_too_old_tailscale "$(sys uname -r)"
        msg see_docs_compatibility
        return 1
    fi
    if ! binaries_ok; then
        msg tailscale_programs_are_missing_open
        return 1
    fi
    return 0
}

# ---------------------------------------------------------------- processes

# daemon_pid prints the PID of the running tailscaled. If the PID file is
# stale (for example after two starts at the same time), it takes the
# running tailscaled and repairs the file.
daemon_pid() {
    _p=$(cat "$RUN_DIR/tailscaled.pid" 2>/dev/null)
    if [ -n "$_p" ] && kill -0 "$_p" 2>/dev/null; then
        echo "$_p"
        return 0
    fi
    _p=$(sys pidof tailscaled 2>/dev/null | awk '{print $1}')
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
# load_bundled_tun (launch.sh) looks for a tun.ko for exactly this kernel
# build in the package (kmod/<name>/) and in KMOD_DL_DIR, where
# do_kmod_fetch stores modules from the module index of a release. It
# records why TUN works or not in TUN_REASON_FILE:
#   ok             a tun module is loaded (the one of the package, or one that
#                  was loaded before; /proc/modules lists it)
#   builtin        the system has TUN: in the kernel, or modprobe loaded it
#   no_match       no module for this /proc/version
#   checksum       a module for this kernel has a wrong SHA-256
#   insmod_failed  insmod refused the module
#   not_tried      mode=userspace, or tailscaled did not start since boot

KMOD_DL_DIR=$KT_ROOT/var/local/kindle-tailscale/kmod
TUN_REASON_FILE=$RUN_DIR/tun_reason
KMOD_RELEASES_URL=${KTS_KMOD_RELEASES_URL:-https://github.com/rorar/kindle-tailscale/releases/download}

set_tun_reason() {
    mkdir -p "$RUN_DIR" 2>/dev/null
    echo "$1" >"$TUN_REASON_FILE"
}

# tun_reason prints the reason of the last TUN attempt, or not_tried.
tun_reason() {
    _tr=$(cat "$TUN_REASON_FILE" 2>/dev/null)
    case "$_tr" in
        ok|builtin|no_match|checksum|insmod_failed|not_tried) echo "$_tr" ;;
        *) echo not_tried ;;
    esac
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
fetch() {
    case "$1" in
        file:///*) cp "${1#file://}" "$2" 2>/dev/null; return ;;
    esac
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --retry 2 -o "$2" "$1"
    else
        wget -q -O "$2" "$1"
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

# archive_current moves the programs in use to VERSIONS_DIR/<version>.
archive_current() {
    [ -f "$TS" ] && [ -f "$TSD" ] || return 0
    _cv=$(current_version)
    [ -n "$_cv" ] || { rm -f "$TS" "$TSD"; return 0; }
    mkdir -p "$VERSIONS_DIR/$_cv" || return 1
    mv -f "$TS" "$VERSIONS_DIR/$_cv/tailscale" &&
        mv -f "$TSD" "$VERSIONS_DIR/$_cv/tailscaled"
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
